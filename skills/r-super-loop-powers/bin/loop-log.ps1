#Requires -Version 5.1
<#
  loop-log.ps1 -- the orchestrator's bookkeeping in ONE call:
    call-log.md line   -Who <role> -Purpose <text> [-Phase <phase>]
    state.md fields    -SetPhase / -SetIntensity / -SetMilestone / -SetCheckpoint /
                       -SetOwner / -SetGate / -SetWait / -SetCodexRun / -Set 'key=value' /
                       -Clear 'key,key' (back to "-")
                       ("updated:" is refreshed whenever a field changes)
    resume marker      -Mark  (writes <goal-dir>/resume-pending after a dry build of
                       the resume packet; see resume-packet.ps1)
  Nothing is written when a requested field does not exist in state.md.
  Line endings follow the file (CRLF if it has any, else LF). UTF-8 without BOM.
  One named parameter per field because `powershell -File` cannot pass several
  values to one array parameter.
  Every state change and every call-log line also leaves one small file in <goal-dir>\events\
  (events\<yyyyMMddHHmmss>-<8 digits>.json) for the loop metrics; the call-log and state.md output
  and their contents are not changed by it.
  A goal whose state.md has "- eval-contract: 1" is checked before anything is written: the new phase
  milestone-implementation / parallel needs a complete evaluation plan (eval-plan.ps1 -Stage plan), and the
  contract line cannot be removed or changed. A refused call writes nothing at all.
  Saved as UTF-8 with BOM: the state.md keys are Japanese.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GoalDir,
    [string]$Who = '',
    [string]$Purpose = '',
    [string]$Phase = '',
    [string]$SetPhase,
    [string]$SetIntensity,
    [string]$SetMilestone,
    [string]$SetCheckpoint,
    [string]$SetOwner,
    [string]$SetGate,
    [string]$SetWait,
    [string]$SetCodexRun,
    [string]$Set = '',
    # Comma-separated state.md keys to reset to "-" (none). A lone "-" cannot be passed
    # as a value through `powershell -File` (it is swallowed as "read from stdin").
    [string]$Clear = '',
    [switch]$Mark
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
. (Join-Path $PSScriptRoot 'codex-common.ps1')
. (Join-Path $PSScriptRoot 'eval-common.ps1')
$Roles = @('fable', 'codex-techpm', 'codex-review', 'codex-grareco', 'codex-scout', 'codex-surveyor', 'sonnet-builder', 'haiku')

function Stop-Failed([string]$Reason, [string]$Next) {
    Write-Kv 'STATUS' 'FAILED'
    Write-Kv 'REASON' $Reason
    if ($Next) { Write-Kv 'NEXT' $Next }
    exit 1
}

function Stop-Refused([string]$Reason, [string]$Next) {
    Write-Kv 'STATUS' 'REFUSED'
    Write-Kv 'REASON' $Reason
    if ($Next) { Write-Kv 'NEXT' $Next }
    exit 1
}

# True when design.md (next to the goal dir) has a history row for this goal and tag.
function Test-DesignRow([string]$GoalDir, [string]$Slug, [string]$Tag) {
    $design = Join-Path (Split-Path -Parent $GoalDir) 'design.md'
    if (-not (Test-Path -LiteralPath $design -PathType Leaf)) { return $false }
    $text = Read-TextFile $design
    $re = '(?m)^\|[^|]*\|\s*' + [regex]::Escape($Slug) + '\s*\|\s*' + [regex]::Escape($Tag) + '\s*\|'
    return [regex]::IsMatch($text, $re)
}

function Get-Field([string]$Text, [string]$Key) {
    $m = [regex]::Match($Text, '(?m)^\s*-\s*' + [regex]::Escape($Key) + ':[ \t]*([^\r\n]*)')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return ''
}

# Replace the value of "- <key>: ..." (the whole rest of the line). $null when absent.
function Set-Field([string]$Text, [string]$Key, [string]$Value) {
    $m = [regex]::Match($Text, '(?m)^(\s*-\s*' + [regex]::Escape($Key) + ':)[ \t]*[^\r\n]*')
    if (-not $m.Success) { return $null }
    return $Text.Substring(0, $m.Index) + $m.Groups[1].Value + ' ' + $Value + $Text.Substring($m.Index + $m.Length)
}

# What kind of wait the "待ち" value is: none / parallel (並行中: ...) / human (人間: ...) / unknown.
function Get-WaitKind([string]$Wait) {
    $w = $Wait.Trim()
    if (-not $w -or $w -eq '-') { return 'none' }
    if ($w.StartsWith('並行中')) { return 'parallel' }
    if ($w -match '^人間[:：]') { return 'human' }
    return 'unknown'
}

# One small JSON file per state change / call, for the loop metrics. A failure here never fails the call.
function Write-LoopEvent([string]$Kind, $Changes, [string]$EvWho, [string]$EvPurpose, [string]$AfterState) {
    try {
        $dir = Join-Path $GoalDir 'events'
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $stamp = Get-Date -Format 'yyyyMMddHHmmss'
        do {
            $id = $stamp + '-' + ('{0:D8}' -f (Get-Random -Minimum 0 -Maximum 100000000))
            $file = Join-Path $dir ($id + '.json')
        } while (Test-Path -LiteralPath $file)
        $ev = [ordered]@{
            id = $id; at = (Get-Date).ToString('o'); kind = $Kind; changes = $Changes
            who = $EvWho; purpose = $EvPurpose
            phase = (Get-Field $AfterState 'phase'); milestone = (Get-Field $AfterState 'milestone')
            checkpoint = (Get-Field $AfterState '次のCheckpoint'); waitKind = (Get-WaitKind (Get-Field $AfterState '待ち'))
        }
        Write-TextFile $file ($ev | ConvertTo-Json -Depth 6)
    } catch {
        Write-Kv 'WARN' 'event file was not written'
    }
}

if (-not (Test-Path -LiteralPath $GoalDir -PathType Container)) { Stop-Failed "GoalDir does not exist: $GoalDir" '' }
$GoalDir = (Resolve-Path -LiteralPath $GoalDir).Path

# Named -Set* parameters -> state.md keys.
$map = [ordered]@{
    SetPhase = 'phase'; SetIntensity = '強度'; SetMilestone = 'milestone'; SetCheckpoint = '次のCheckpoint'
    SetOwner = '担当'; SetGate = '次のゲート'; SetWait = '待ち'; SetCodexRun = 'codex-run'
}
$updates = [ordered]@{}
foreach ($p in $map.Keys) {
    if ($PSBoundParameters.ContainsKey($p)) { $updates[$map[$p]] = [string]$PSBoundParameters[$p] }
}
if ($Set) {
    $i = $Set.IndexOf('=')
    if ($i -lt 1) { Stop-Failed "bad -Set '$Set' (expected key=value)" '' }
    $updates[$Set.Substring(0, $i).Trim()] = $Set.Substring($i + 1)
}
if ($Clear) {
    foreach ($k in ($Clear -split ',')) { if ($k.Trim()) { $updates[$k.Trim()] = '-' } }
}
# An empty value also means "none": state.md writes "-" for that.
foreach ($k in @($updates.Keys)) { if (-not ([string]$updates[$k]).Trim()) { $updates[$k] = '-' } }
if (-not $Who -and $updates.Count -eq 0 -and -not $Mark) { Stop-Failed 'nothing to do' 'pass -Who/-Purpose, one or more -Set* fields, and/or -Mark' }
if ($Who -and ($Roles -notcontains $Who)) { Stop-Failed "unknown -Who '$Who'" ('use one of: ' + ($Roles -join ', ')) }
if ($Who -and -not $Purpose) { Stop-Failed '-Who needs -Purpose' '' }

$stateFile = Join-Path $GoalDir 'state.md'
$stateText = Read-TextFile $stateFile
if (-not $stateText.Trim()) { Stop-Failed "state.md not found or empty: $stateFile" '' }
$now = Get-Date -Format 'yyyy-MM-dd HH:mm'

# 0. design.md gate -- three transitions need a history row (checked against the state before this call).
$gateTag = ''
$gateArg = ''
if ($updates['担当'] -eq 'hearing-fable') {
    $gateTag = 'A-0'; $gateArg = 'A-0'
} elseif ((Get-Field $stateText 'phase') -eq 'learning' -and @('milestone-implementation', 'done', 'parallel') -contains $updates['phase']) {
    $gateTag = 'CP:' + (Get-Field $stateText 'milestone'); $gateArg = 'CP'
}
if ($gateTag) {
    $slug = Split-Path -Leaf $GoalDir
    if (-not (Test-DesignRow $GoalDir $slug $gateTag)) {
        $projectRootG = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $GoalDir))
        Stop-Refused "design.md has no row for '$slug' / '$gateTag'" "run design-doc.ps1 -GoalDir `"$GoalDir`" -WorkDir `"$projectRootG`" -Milestone $gateArg"
    }
}

# 1. state.md -- validate every key and build the whole new text in memory before writing anything.
$newState = $stateText
foreach ($key in $updates.Keys) {
    $r = Set-Field $newState $key $updates[$key]
    if ($null -eq $r) { Stop-Failed "state.md has no field '$key'" 'nothing was written; valid fields: phase / 強度 / milestone / 次のCheckpoint / 担当 / 次のゲート / 待ち / codex-run (or any "- key:" line via -Set)' }
    $newState = $r
}
if ($updates.Count -gt 0) {
    $r = Set-Field $newState 'updated' $now
    if ($null -eq $r) { Stop-Failed "state.md has no field 'updated'" '' }
    $newState = $r

    # 1b. evaluation gate -- the contract is looked at before AND after the update, so a call that
    # switches the contract off (-Clear / -Set) cannot slip past the plan check. Whatever the way the phase
    # is set (-SetPhase, -Set 'phase=...', -Clear phase), the final value is what is checked.
    $contractBefore = Test-EvalContractText $stateText
    $contractAfter = Test-EvalContractText $newState
    if ($contractBefore -and -not $contractAfter) {
        Stop-Refused 'eval-contract cannot be removed or changed once the goal has it (the evaluation checks would be skipped)' 'keep "- eval-contract: 1" in state.md; nothing was written'
    }
    if (($contractBefore -or $contractAfter) -and $updates.Contains('phase')) {
        $newPhase = Get-Field $newState 'phase'
        if (@('milestone-implementation', 'parallel') -contains $newPhase) {
            $evalErrs = @(Get-EvalPlanErrors $GoalDir 'plan' '')
            if ($evalErrs.Count -gt 0) {
                Stop-Refused ('the evaluation plan is incomplete: ' + ((@($evalErrs | Select-Object -First 5)) -join '; ')) "run eval-plan.ps1 -GoalDir `"$GoalDir`" -Stage plan; nothing was written"
            }
        }
        # Finalization of a goal under the contract needs a valid acceptance record for the current checkpoint.
        # A conditional-auto record is judged again by acceptance-check.ps1 (a hand-written "ACCEPT" is not enough)
        # and needs the post report in human-report.md.
        if ($newPhase -eq 'finalization') {
            $cp = Get-Field $newState '次のCheckpoint'
            if (-not $cp -or $cp -eq '-') { $cp = Get-Field $newState 'milestone' }
            if (-not $cp -or $cp -eq '-') { Stop-Refused 'finalization needs the current checkpoint (state.md 次のCheckpoint / milestone)' 'nothing was written' }
            $accScript = Join-Path $PSScriptRoot 'acceptance-check.ps1'
            if (-not (Test-Path -LiteralPath $accScript -PathType Leaf)) { Stop-Refused 'acceptance-check.ps1 not found: the acceptance record cannot be verified' 'nothing was written' }
            $projectRootA = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $GoalDir))
            $hostExeA = if ([System.Environment]::OSVersion.Platform -ne 'Win32NT') { (Get-Process -Id $PID).Path } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
            if (-not (Test-Path -LiteralPath $hostExeA)) { $hostExeA = 'powershell' }
            $accOut = & $hostExeA -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $accScript -GoalDir $GoalDir -WorkDir $projectRootA -Checkpoint $cp -VerifyAccept 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0 -or $accOut -notmatch '(?m)^ACCEPT_RECORD: valid\r?$') {
                $why = @($accOut -split "`r?`n" | Where-Object { $_ -match '^(PROBLEM|REASON): ' } | Select-Object -First 4) -join '; '
                Stop-Refused ("milestones/$cp/acceptance.md has no valid ACCEPT record: " + $why) 'record the acceptance (human: machine field with answerRef; conditional-auto: acceptance-check.ps1 -RecordAuto); nothing was written'
            }
            $accRec = Read-EvalAcceptanceRecord $GoalDir $cp
            if ($accRec.Mode -ceq 'conditional-auto') {
                $reportText = Read-TextFile (Join-Path (Join-Path (Join-Path $GoalDir 'milestones') $cp) 'human-report.md')
                if (-not (Test-EvalPostReport $reportText)) {
                    Stop-Refused "human-report.md of $cp has no post report section (what was finalized / the AI check results / how to revert with git revert)" 'write the post report first (templates/human-review-report.md); nothing was written'
                }
            }
        }
    }

    Write-TextFile $stateFile $newState
    # stdout stays ASCII: the console code page differs between Bash and PowerShell
    # hosts, and the values are in the file anyway.
    $setNames = @()
    foreach ($p in $map.Keys) { if ($PSBoundParameters.ContainsKey($p)) { $setNames += $p } }
    if ($Set) { $setNames += 'Set' }
    if ($Clear) { $setNames += 'Clear' }
    Write-Kv 'SET' (('{0} field(s): ' -f $updates.Count) + ($setNames -join ', '))
    Write-Kv 'UPDATED' $now
}

# 2. call-log.md -- the phase is the one the call happened in (state.md before this update).
if ($Who) {
    if (-not $Phase) { $Phase = Get-Field $stateText 'phase' }
    $logFile = Join-Path $GoalDir 'call-log.md'
    $logText = Read-TextFile $logFile
    $nl = "`n"
    if ($logText.Contains("`r`n") -or ((-not $logText) -and $stateText.Contains("`r`n"))) { $nl = "`r`n" }
    $ptag = Get-ParallelTag $stateText
    if ($ptag) { $Purpose = "$Purpose [$ptag]" }
    $line = "$now | $Who | $Phase | $Purpose"
    if (-not $logText) { $logText = "# call-log — $(Split-Path -Leaf $GoalDir)$nl$nl" }
    elseif (-not $logText.EndsWith("`n")) { $logText += $nl }
    Write-TextFile $logFile ($logText + $line + $nl)
    Write-Kv 'LOGGED' ("$now | $Who | $Phase")
}

# 2b. events -- one file per state change and one per call, whether or not the goal has an eval-contract.
if ($updates.Count -gt 0) {
    $changes = [ordered]@{}
    foreach ($key in $updates.Keys) { $changes[$key] = @((Get-Field $stateText $key), ([string]$updates[$key]).Trim()) }
    Write-LoopEvent 'state' $changes $Who $Purpose $newState
}
if ($Who) {
    Write-LoopEvent 'call' ([ordered]@{}) $Who $Purpose $newState
}

# 3. marker -- only after a dry build proves the packet can be made from these files.
if ($Mark) {
    $packet = Join-Path $PSScriptRoot 'resume-packet.ps1'
    $hostExe = if ([System.Environment]::OSVersion.Platform -ne 'Win32NT') { (Get-Process -Id $PID).Path } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
    if (-not (Test-Path -LiteralPath $hostExe)) { $hostExe = 'powershell' }
    # Build the injectable form too, so the hook's size warning shows up here, at mark time.
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('rslp-mark-' + [guid]::NewGuid().ToString('N') + '.md')
    $out = & $hostExe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $packet -GoalDir $GoalDir -OutFile $tmp -MaxChars 9500 2>&1 | Out-String
    $code = $LASTEXITCODE
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    if ($code -ne 0) { Stop-Failed ('resume packet could not be built: ' + $out.Trim()) 'fix the goal files (state.md must exist); no marker was written' }
    foreach ($line in ($out -split "`r?`n")) {
        if ($line -match '^CHARS: (\d+)') { Write-Kv 'INJECT_CHARS' $Matches[1] }
        elseif ($line -match '^WARN: ') { Write-Output $line }
    }
    $projectRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $GoalDir))
    $marker = Join-Path $GoalDir 'resume-pending'
    Write-TextFile $marker ('created: ' + (Get-Date).ToString('o') + "`ncwd: $projectRoot`n")
    Write-Kv 'MARKED' $marker
    Write-Kv 'NEXT' 'End the turn now and ask the human to run /clear, then send a short "continue" message. The SessionStart hook injects the packet.'
}
Write-Kv 'STATUS' 'OK'
exit 0

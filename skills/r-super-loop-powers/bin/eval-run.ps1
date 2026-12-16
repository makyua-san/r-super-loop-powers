#Requires -Version 5.1
<#
  eval-run.ps1 -- Opus runs the evaluation plan's criteria for one milestone and scores them.
    eval-run.ps1 -GoalDir <dir> -WorkDir <root> -Milestone <n>-<name> [-Probe] [-IncludeHoldout] [-BudgetSec 570]

  - Every criterion `command` runs in its own Windows PowerShell 5.1 child process (-NoProfile -NonInteractive
    -EncodedCommand, WorkDir as the working directory, stdout and stderr saved separately) with its timeoutSec.
    Exit code 0 is required; expect=exit0 needs nothing more, any other expect must appear (plain substring,
    not a regex) in the output. The whole run has a budget (default 570 s); items that did not get to run are
    recorded as not-run and make the run incomplete.
  - Records: eval-runs/<milestone>/<run>.json (a counted trial) and the saved outputs. Running again on the
    same artifact (same fingerprint and same criteriaHash) is a recheck: no new run number, the old result is
    kept, and the measurement goes to eval-runs/<milestone>/checks/<id>.json with counted=false.
  - Score = pass rate of the milestone's criteria x 100. A run that could not be fully measured (timeout,
    command that cannot start, budget, needs-human, artifact changed during the run) is "incomplete": no score.
  - -Probe runs the milestone environments' probe commands and saves evidence
    (eval-runs/<milestone>/probes/<envId>-<stamp>.json = envId / probeHash / at / exitCode / outputPath).
    It is not a trial and never edits eval-plan.md: Opus copies a successful evidence path into probeRef.
  - -IncludeHoldout also runs the holdout checks of this milestone (separate record, not in the score).
  - An environment with needsHuman: true is never prepared, probed or used by this script: STATUS INCOMPLETE,
    reason needs-human.
  stdout is KV lines (STATUS: OK | INCOMPLETE | REFUSED | FAILED). Exit 0 only for STATUS: OK.
  ASCII only; the Japanese "no record" text is built from code points.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GoalDir,
    [Parameter(Mandatory = $true)][string]$WorkDir,
    [Parameter(Mandatory = $true)][string]$Milestone,
    [switch]$Probe,
    [switch]$IncludeHoldout,
    [int]$BudgetSec = 570
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
. (Join-Path $PSScriptRoot 'codex-common.ps1')
. (Join-Path $PSScriptRoot 'eval-common.ps1')

# "kiroku nashi" (no record) in Japanese
$NoRecord = -join ([char]0x8A18, [char]0x9332, [char]0x306A, [char]0x3057)
$ProbeTimeoutSec = 60
$Budget = [System.Diagnostics.Stopwatch]::StartNew()
$RslpNonWin = [System.Environment]::OSVersion.Platform -ne 'Win32NT'
if ($RslpNonWin) {
    # R1: off Windows, run the items with the pwsh that runs this script
    $PsExe = (Get-Process -Id $PID).Path
} else {
    $PsExe = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $PsExe)) { $PsExe = 'powershell.exe' }
}

function Stop-Eval([string]$Status, [string]$Reason, [string]$Next, [string[]]$Extra = @()) {
    Write-Kv 'STATUS' $Status
    Write-Kv 'REASON' $Reason
    Write-Kv 'SCORE' $NoRecord
    foreach ($x in $Extra) { Write-Output $x }
    if ($Next) { Write-Kv 'NEXT' $Next }
    exit 1
}

function Get-RelToGoal([string]$Full) {
    # R5: compare with '/' on both sides (same result on Windows)
    $base = ($GoalDir -replace '\\', '/').TrimEnd('/') + '/'
    $f = $Full -replace '\\', '/'
    if ($f.StartsWith($base)) { return $f.Substring($base.Length) }
    return $Full
}

function Get-SafeName([string]$Text) { return ($Text -replace '[^A-Za-z0-9._-]', '_') }

function Get-Remaining { return [Math]::Max(0.0, $BudgetSec - $Budget.Elapsed.TotalSeconds) }

# Runs one command in a child Windows PowerShell. Returns @{ Status; Exit; Reason; ElapsedSec; OutRel; ErrRel; Text }.
# Status: passed | failed | timeout | not-run | error.
function Invoke-EvalItem([string]$Command, [string]$Expect, [int]$TimeoutSec, [string]$OutDir, [string]$BaseName) {
    $res = @{ Status = 'error'; Exit = $null; Reason = ''; ElapsedSec = 0.0; OutRel = ''; ErrRel = ''; Text = '' }
    $remaining = Get-Remaining
    if ($remaining -lt 1) { $res.Status = 'not-run'; $res.Reason = 'budget-exhausted'; return $res }
    $effective = [Math]::Min([double]$TimeoutSec, $remaining)
    if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
    $outF = Join-Path $OutDir ($BaseName + '.stdout.txt')
    $errF = Join-Path $OutDir ($BaseName + '.stderr.txt')
    $res.OutRel = Get-RelToGoal $outF
    $res.ErrRel = Get-RelToGoal $errF
    $script = @(
        '$ErrorActionPreference = ''Continue''',
        '$ProgressPreference = ''SilentlyContinue''',
        'try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }',
        'try {',
        $Command,
        '$__evalOk = $?',
        '} catch [System.Management.Automation.CommandNotFoundException] {',
        '[Console]::Error.WriteLine(''EVAL-RUN-NOT-FOUND: '' + $_.Exception.Message); exit 127',
        '} catch {',
        '[Console]::Error.WriteLine(''EVAL-RUN-ERROR: '' + $_.Exception.Message); exit 1',
        '}',
        'if ($__evalOk) { exit 0 }',
        'if (($LASTEXITCODE -is [int]) -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE }',
        'exit 1'
    ) -join "`n"
    $enc = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($script))
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $p = $null
    try {
        $spArgs = @{
            FilePath = $PsExe
            ArgumentList = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc)
            WorkingDirectory = $WorkDir; PassThru = $true
            RedirectStandardOutput = $outF; RedirectStandardError = $errF
        }
        # R3: -WindowStyle throws off Windows (RslpNonWin)
        if (-not $RslpNonWin) { $spArgs['WindowStyle'] = 'Hidden' }
        $p = Start-Process @spArgs
        $p = Register-ProcessHandle $p
    } catch {
        $res.Status = 'error'; $res.Reason = 'start-failed: ' + $_.Exception.Message
        return $res
    }
    $done = $false
    try { $done = $p.WaitForExit([int]([Math]::Ceiling($effective * 1000))) } catch { $done = $false }
    if (-not $done) {
        Stop-ProcessTree $p.Id
        try { $null = $p.WaitForExit(5000) } catch { }
        $res.Status = 'timeout'
        $res.Reason = 'timeout after ' + [Math]::Round($effective, 1) + 's'
        $res.ElapsedSec = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
        $res.Text = (Read-TextFile $outF)
        return $res
    }
    $code = Get-ProcessExitCode $p
    $res.ElapsedSec = [Math]::Round($sw.Elapsed.TotalSeconds, 1)
    $stdout = Read-TextFile $outF
    $stderr = Read-TextFile $errF
    $res.Text = $stdout
    if ($null -eq $code) { $res.Status = 'error'; $res.Reason = 'exit-code-unreadable'; return $res }
    $res.Exit = $code
    if ($code -eq 127 -and $stderr.Contains('EVAL-RUN-NOT-FOUND')) { $res.Status = 'error'; $res.Reason = 'command-not-found'; return $res }
    if ($code -ne 0) { $res.Status = 'failed'; $res.Reason = "exit $code"; return $res }
    if ($Expect -eq 'exit0') { $res.Status = 'passed'; return $res }
    if (($stdout + "`n" + $stderr).Contains($Expect)) { $res.Status = 'passed'; return $res }
    $res.Status = 'failed'
    $res.Reason = 'expected text not found in the output'
    return $res
}

function New-NotRunItem([string]$Reason) {
    return @{ Status = 'not-run'; Exit = $null; Reason = $Reason; ElapsedSec = 0.0; OutRel = ''; ErrRel = ''; Text = '' }
}

function ConvertTo-Short([string]$Text, [int]$Max = 200) {
    $t = ($Text -replace '\s+', ' ').Trim()
    if ($t.Length -gt $Max) { return $t.Substring(0, $Max) + '...' }
    return $t
}

function Write-JsonFile([string]$Path, $Obj) {
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Write-TextFile $Path (($Obj | ConvertTo-Json -Depth 12) + "`n")
}

function Get-Stamp { return (Get-Date).ToString('yyyyMMddHHmmss') }
function Get-Now { return (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz') }

try {
    # ---- inputs ---------------------------------------------------------------------------------
    if (-not (Test-Path -LiteralPath $GoalDir -PathType Container)) { Stop-Eval 'FAILED' "GoalDir does not exist: $GoalDir" '' }
    if (-not (Test-Path -LiteralPath $WorkDir -PathType Container)) { Stop-Eval 'FAILED' "WorkDir does not exist: $WorkDir" '' }
    $GoalDir = (Resolve-Path -LiteralPath $GoalDir).Path
    $WorkDir = (Resolve-Path -LiteralPath $WorkDir).Path

    if (-not (Test-EvalContract $GoalDir)) {
        Write-Kv 'SKIPPED' 'no eval-contract'
        Write-Kv 'STATUS' 'OK'
        exit 0
    }

    $errs = @(Get-EvalPlanErrors $GoalDir 'plan' $Milestone)
    if ($errs.Count -gt 0) {
        Stop-Eval 'INCOMPLETE' ("the evaluation plan has {0} problem(s)" -f $errs.Count) 'fix eval-plan.md (bin/eval-plan.ps1 -Stage plan shows every problem), then run again' @($errs | ForEach-Object { 'MISSING: ' + $_ })
    }
    $plan = (Read-EvalPlan $GoalDir).Plan
    $items = Get-EvalMilestoneItems $plan $Milestone
    if (-not $items.Found) { Stop-Eval 'FAILED' "milestone '$Milestone' is not in the evaluation plan" '' }
    if (@($items.Criteria).Count -eq 0) { Stop-Eval 'FAILED' "milestone '$Milestone' has no criteria in the evaluation plan" 'add the criteria to eval-plan.md' }

    $needsHumanEnvs = @($items.Environment | Where-Object { (Get-EvalProp $_ 'needsHuman') -eq $true })
    $msDir = Get-EvalRunsDir $GoalDir $Milestone

    # ---- -Probe ---------------------------------------------------------------------------------
    if ($Probe) {
        $anyBad = $false
        $anyIncomplete = $false
        foreach ($v in @($items.Environment)) {
            $envId = [string](Get-EvalProp $v 'id')
            $probeCmd = [string](Get-EvalProp $v 'probe')
            $stamp = Get-Stamp
            $base = (Get-SafeName $envId) + '-' + $stamp
            $evFile = Join-Path (Join-Path $msDir 'probes') ($base + '.json')
            if ((Get-EvalProp $v 'needsHuman') -eq $true) {
                $anyIncomplete = $true
                Write-JsonFile $evFile ([ordered]@{ envId = $envId; probeHash = (Get-StringHashHex $probeCmd); at = (Get-Now); exitCode = $null; outputPath = ''; status = 'not-run'; reason = 'needs-human' })
                Write-Kv 'PROBE' "$envId not-run (needs-human: AI proposes only, a human confirms and runs it)"
                continue
            }
            $r = Invoke-EvalItem $probeCmd 'exit0' $ProbeTimeoutSec (Join-Path (Join-Path $msDir 'probes') 'out') $base
            $evObj = [ordered]@{ envId = $envId; probeHash = (Get-StringHashHex $probeCmd); at = (Get-Now); exitCode = $r.Exit; outputPath = $r.OutRel; status = $r.Status; reason = $r.Reason }
            Write-JsonFile $evFile $evObj
            Write-Kv 'PROBE' ("{0} {1} exit={2}" -f $envId, $r.Status, $r.Exit)
            Write-Kv 'EVIDENCE' (Get-RelToGoal $evFile)
            if ($r.Status -ne 'passed') { if (@('failed') -contains $r.Status) { $anyBad = $true } else { $anyIncomplete = $true } }
        }
        if ($anyIncomplete) { Write-Kv 'STATUS' 'INCOMPLETE'; Write-Kv 'REASON' 'a probe could not be completed (needs-human, timeout, not-run or start error)'; exit 1 }
        if ($anyBad) { Write-Kv 'STATUS' 'FAILED'; Write-Kv 'REASON' 'a probe failed'; exit 1 }
        Write-Kv 'NEXT' 'copy each EVIDENCE path into that environment''s probeRef in eval-plan.md and set status ready (this script never edits the plan)'
        Write-Kv 'STATUS' 'OK'
        exit 0
    }

    # ---- fingerprint and series -----------------------------------------------------------------
    $criteriaHash = Get-EvalCriteriaHash $plan $GoalDir $Milestone
    $preFp = $null
    try { $preFp = Get-ArtifactFingerprint $WorkDir } catch { Stop-Eval 'INCOMPLETE' ('fingerprint-unavailable: ' + $_.Exception.Message) 'make WorkDir a readable git work tree' }

    $allRuns = @(Get-EvalRuns $GoalDir $Milestone)
    $latest = $null
    if ($allRuns.Count -gt 0) { $latest = $allRuns[$allRuns.Count - 1] }
    $seriesRuns = @($allRuns | Where-Object { [string]$_.criteriaHash -eq $criteriaHash })

    $isRecheck = ($null -ne $latest -and [string]$latest.criteriaHash -eq $criteriaHash -and [string]$latest.fingerprint -eq $preFp -and [string]$latest.verdict -ne 'incomplete')

    $resumedFrom = $null
    if (-not $isRecheck -and $null -ne $latest -and [string]$latest.criteriaHash -eq $criteriaHash -and @('plateau', 'max-trials') -contains [string]$latest.verdict) {
        if (Test-EvalResumePermitted $GoalDir $latest) {
            $resumedFrom = [ordered]@{ run = [int]$latest.run; reason = [string]$latest.verdict; criteriaHash = $criteriaHash }
        } else {
            Stop-Eval 'REFUSED' ("stopped at run {0} ({1}); resuming needs a decision" -f $latest.run, $latest.verdict) ('record the stop and go to B-4; to resume, add to decisions.md a json fence {"evalResume":[{"milestone":"' + $Milestone + '","run":' + $latest.run + ',"reason":"' + $latest.verdict + '","criteriaHash":"' + $criteriaHash + '","decisionRef":"<B-4 decision>"}]} (one use)') @(
                "STOPPED_RUN: $($latest.run)", "STOP_REASON: $($latest.verdict)", "CRITERIA_HASH: $criteriaHash", "TRIAL: $($latest.trial)", "VERDICT: $($latest.verdict)")
        }
    }

    $isCheck = $isRecheck
    $runNo = 1
    if ($null -ne $latest) { $runNo = [int]$latest.run + 1 }
    if ($isCheck) { $runNo = [int]$latest.run }
    $checkId = (Get-Stamp) + '-' + ('{0:x8}' -f (Get-Random -Maximum ([int]::MaxValue)))
    if ($isCheck) { $tag = 'check-' + $checkId } else { $tag = 'run-' + $runNo }
    $outDir = Join-Path (Join-Path $msDir 'outputs') $tag

    # ---- run the criteria -----------------------------------------------------------------------
    $results = New-Object System.Collections.ArrayList
    foreach ($c in @($items.Criteria)) {
        $cid = [string](Get-EvalProp $c 'id')
        if ($needsHumanEnvs.Count -gt 0) { $r = New-NotRunItem 'needs-human' }
        else { $r = Invoke-EvalItem ([string](Get-EvalProp $c 'command')) ([string](Get-EvalProp $c 'expect')) ([int](Get-EvalProp $c 'timeoutSec')) $outDir (Get-SafeName $cid) }
        [void]$results.Add([ordered]@{
                id = $cid; required = [bool](Get-EvalProp $c 'required'); exit = $r.Exit; passed = ($r.Status -eq 'passed'); status = $r.Status
                reason = $r.Reason; outputPath = $r.OutRel; stderrPath = $r.ErrRel; elapsedSec = $r.ElapsedSec
            })
    }

    # ---- holdout (separate record, never in the score) ------------------------------------------
    $holdoutResults = New-Object System.Collections.ArrayList
    if ($IncludeHoldout) {
        foreach ($hh in @($items.Holdout)) {
            $hid = [string](Get-EvalProp $hh 'id')
            $hcrit = [string](Get-EvalProp $hh 'criterion')
            $hpath = [string](Get-EvalProp $hh 'path')
            $crit = @($items.Criteria | Where-Object { [string](Get-EvalProp $_ 'id') -eq $hcrit }) | Select-Object -First 1
            $timeout = [int](Get-EvalProp $crit 'timeoutSec')
            $full = $null
            $badPath = $false
            if ([System.IO.Path]::IsPathRooted($hpath) -or $hpath -notmatch '\.ps1$') { $badPath = $true }
            else {
                $full = [System.IO.Path]::GetFullPath((Join-Path $GoalDir $hpath))
                # R5: compare with '/' on both sides (same result on Windows)
                $goalKey = ($GoalDir -replace '\\', '/').TrimEnd('/') + '/'
                if (-not ($full -replace '\\', '/').StartsWith($goalKey) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) { $badPath = $true }
            }
            if ($needsHumanEnvs.Count -gt 0) { $r = New-NotRunItem 'needs-human' }
            elseif ($badPath) { $r = @{ Status = 'error'; Exit = $null; Reason = 'holdout path must be an existing .ps1 under the goal dir'; ElapsedSec = 0.0; OutRel = ''; ErrRel = ''; Text = '' } }
            else { $r = Invoke-EvalItem ("& '" + ($full -replace "'", "''") + "'") 'exit0' $timeout $outDir ('holdout-' + (Get-SafeName $hid)) }
            $actual = if ($null -ne $r.Exit) { "exit $($r.Exit)" } else { $r.Status }
            if ($r.Text) { $actual += '; output: ' + (ConvertTo-Short $r.Text) }
            if ($r.Reason) { $actual += '; ' + $r.Reason }
            [void]$holdoutResults.Add([ordered]@{
                    id = $hid; criterion = $hcrit; path = $hpath; exit = $r.Exit; passed = ($r.Status -eq 'passed'); status = $r.Status
                    outputPath = $r.OutRel; elapsedSec = $r.ElapsedSec
                    input = ('run ' + $hpath + ' as a child PowerShell in WorkDir'); expected = ("exit 0 within {0}s (the timeout of criterion {1})" -f $timeout, $hcrit); actual = $actual
                })
        }
    }

    $postFp = $null
    $postErr = ''
    try { $postFp = Get-ArtifactFingerprint $WorkDir } catch { $postErr = $_.Exception.Message }
    $artifactChanged = ($null -eq $postFp -or $postFp -ne $preFp)

    # ---- score and verdict ----------------------------------------------------------------------
    $total = $results.Count
    $passedN = @($results | Where-Object { $_.passed }).Count
    $reqTotal = @($results | Where-Object { $_.required }).Count
    $reqPassed = @($results | Where-Object { $_.required -and $_.passed }).Count
    $optFailed = @($results | Where-Object { -not $_.required -and $_.status -eq 'failed' }).Count
    $incItems = @($results | Where-Object { @('timeout', 'not-run', 'error') -contains $_.status })
    $incReasons = New-Object System.Collections.Generic.List[string]
    foreach ($x in $incItems) {
        $why = $x.status
        if ($x.reason -eq 'needs-human') { $why = 'needs-human' } elseif ($x.reason -eq 'budget-exhausted') { $why = 'budget-exhausted' }
        if (-not $incReasons.Contains($why)) { $incReasons.Add($why) }
    }
    $incCount = $incItems.Count
    if ($artifactChanged) { $incCount++; $incReasons.Add('artifact-changed-during-eval') }
    $score = $null
    if ($incCount -eq 0 -and $total -gt 0) { $score = [Math]::Round(100.0 * $passedN / $total, 1) }

    $cur = [ordered]@{ score = $score; requiredPassed = $reqPassed; requiredTotal = $reqTotal; incompleteCount = $incCount }
    if ($isCheck) {
        $hist = @($seriesRuns | Select-Object -First ([Math]::Max(0, $seriesRuns.Count - 1))) + @($cur)
    } else {
        $hist = @($seriesRuns) + @($cur)
    }
    $measured = Get-StopVerdict $hist (Get-EvalProp $plan 'stop')
    $completeBefore = @($seriesRuns | Where-Object { (Get-EvalCount $_ 'incompleteCount') -eq 0 }).Count
    if ($isCheck) { $trial = Get-EvalCount $latest 'trial'; $verdict = [string]$latest.verdict }
    else {
        $trial = $completeBefore
        if ($incCount -eq 0) { $trial++ }
        $verdict = $measured
    }

    # holdout summary
    $hTotal = $holdoutResults.Count
    $hPassed = @($holdoutResults | Where-Object { $_.passed }).Count
    $hFailed = @($holdoutResults | Where-Object { $_.status -eq 'failed' }).Count
    $hNotRun = @($holdoutResults | Where-Object { @('not-run', 'timeout', 'error') -contains $_.status }).Count
    $requiredIds = @($items.Criteria | Where-Object { (Get-EvalProp $_ 'required') -eq $true } | ForEach-Object { [string](Get-EvalProp $_ 'id') })
    $blocks = $false
    foreach ($hh in @($items.Holdout)) {
        if ($requiredIds -notcontains [string](Get-EvalProp $hh 'criterion')) { continue }
        $hr = @($holdoutResults | Where-Object { $_.id -eq [string](Get-EvalProp $hh 'id') }) | Select-Object -First 1
        if ($null -eq $hr -or -not $hr.passed) { $blocks = $true }
    }
    $holdoutSummary = [ordered]@{ included = [bool]$IncludeHoldout; total = $hTotal; passed = $hPassed; failed = $hFailed; notRun = $hNotRun; blocksAcceptance = $blocks }

    # ---- record ---------------------------------------------------------------------------------
    $rec = [ordered]@{
        run = $runNo; at = (Get-Now); milestone = $Milestone; counted = (-not $isCheck)
        fingerprint = $preFp; criteriaHash = $criteriaHash
        results = [object[]]$results.ToArray(); score = $score
        requiredPassed = $reqPassed; requiredTotal = $reqTotal; optionalFailed = $optFailed; incompleteCount = $incCount
        incompleteReasons = [string[]]$incReasons.ToArray()
        trial = $trial; verdict = $verdict
        holdoutResults = [object[]]$holdoutResults.ToArray(); holdoutSummary = $holdoutSummary
    }
    if ($artifactChanged -and $postErr) { $rec['fingerprintError'] = $postErr }
    if ($isCheck) {
        $rec['kind'] = 'check'; $rec['checkId'] = $checkId; $rec['measuredVerdict'] = $measured
        $recFile = Join-Path (Join-Path $msDir 'checks') ($checkId + '.json')
    } else {
        if ($seriesRuns.Count -eq 0 -and $allRuns.Count -gt 0) {
            $rec['previousSeries'] = [ordered]@{ criteriaHash = [string]$latest.criteriaHash; trials = (Get-EvalCount $latest 'trial'); verdict = [string]$latest.verdict }
        }
        if ($null -ne $resumedFrom) { $rec['resumedFrom'] = $resumedFrom }
        $recFile = Join-Path $msDir ("$runNo.json")
        if (Test-Path -LiteralPath $recFile) { Stop-Eval 'FAILED' "run record already exists (another eval-run is running?): $recFile" '' }
    }
    Write-JsonFile $recFile $rec

    # ---- report ---------------------------------------------------------------------------------
    $effective = if ($isCheck) { $measured } else { $verdict }
    if ($effective -eq 'pass') { $status = 'OK' } elseif ($effective -eq 'incomplete') { $status = 'INCOMPLETE' } else { $status = 'FAILED' }
    Write-Kv 'STATUS' $status
    if ($null -ne $score) { Write-Kv 'SCORE' ([string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0}', $score)) } else { Write-Kv 'SCORE' $NoRecord }
    Write-Kv 'REQUIRED' "$reqPassed/$reqTotal"
    Write-Kv 'TRIAL' $trial
    Write-Kv 'VERDICT' $verdict
    if ($isCheck) {
        Write-Kv 'RECHECK' 'true (same artifact and criteria: not a new trial, the earlier result is kept)'
        Write-Kv 'RUN_FILE' (Get-RelToGoal (Join-Path $msDir ("$runNo.json")))
        Write-Kv 'CHECK_FILE' (Get-RelToGoal $recFile)
        Write-Kv 'MEASURED_VERDICT' $measured
    } else {
        Write-Kv 'RUN_FILE' (Get-RelToGoal $recFile)
    }
    Write-Kv 'CRITERIA_HASH' $criteriaHash
    if ($incReasons.Count -gt 0) { Write-Kv 'REASON' ('incomplete: ' + ($incReasons -join ', ')) }
    if ($null -ne $rec['previousSeries']) { Write-Kv 'SERIES_CHANGED' ("previous criteriaHash {0} ended with {1} trial(s), verdict {2}" -f $rec['previousSeries'].criteriaHash, $rec['previousSeries'].trials, $rec['previousSeries'].verdict) }
    if ($IncludeHoldout) {
        Write-Kv 'HOLDOUT' "$hPassed/$hTotal passed"
        Write-Kv 'HOLDOUT_BLOCKS_ACCEPTANCE' ($blocks.ToString().ToLower())
    }
    if (@('plateau', 'max-trials') -contains $verdict) { Write-Kv 'NEXT' "stopped ($verdict): keep the stop record and go to B-4; resuming needs a decisions.md record naming this run" }
    elseif ($verdict -eq 'continue') { Write-Kv 'NEXT' 'fix the failing criteria and run again (a changed artifact is a new trial)' }
    exit $(if ($status -eq 'OK') { 0 } else { 1 })
} catch {
    Write-Kv 'STATUS' 'FAILED'
    Write-Kv 'REASON' ('eval-run error: ' + $_.Exception.Message)
    Write-Kv 'SCORE' $NoRecord
    exit 1
}

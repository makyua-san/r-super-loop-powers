#Requires -Version 5.1
# End-to-end flow of the evaluation contract in a throw-away project (temp dir): start refused without an evaluation plan ->
# plan placed -> eval-run pass -> gate machine field -> acceptance-check -Check AUTO -> -RecordAuto -> finalization allowed.
# A second goal has a humanReview item and stays HUMAN. -RecordAuto, a finalizing commit and a merge are never run in this
# repository itself: everything happens in the temp dir. No real model or external service is called. ASCII only.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$bin = Join-Path $root 'skills\r-super-loop-powers\bin'
$logScript = Join-Path $bin 'loop-log.ps1'
$accScript = Join-Path $bin 'acceptance-check.ps1'
$runScript = Join-Path $bin 'eval-run.ps1'
$template = Join-Path $root 'skills\r-super-loop-powers\templates\eval-plan.md'
$script:failures = 0
$fence = '`' * 3
$utf8 = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
function Check([string]$Name, [bool]$Cond, [string]$Detail) {
    if ($Cond) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name`n$Detail"; $script:failures++ }
}
function W([string]$Path, [string]$Text) {
    $d = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, $utf8)
}
function Get-Text([string]$Path) { if (Test-Path -LiteralPath $Path) { return [IO.File]::ReadAllText($Path, $utf8) } return '' }
. (Join-Path $bin 'eval-common.ps1')
function U([int[]]$Codes) { return (-join ($Codes | ForEach-Object { [char]$_ })) }
$KIntensity = U @(0x5F37, 0x5EA6)
$KNextCp = (U @(0x6B21, 0x306E)) + 'Checkpoint'
$KWait = U @(0x5F85, 0x3061)
$KOps = U @(0x64CD, 0x4F5C, 0x8A18, 0x9332)
$KPost = U @(0x4E8B, 0x5F8C, 0x5831, 0x544A)
$KDone = U @(0x78BA, 0x5B9A, 0x3057, 0x305F, 0x5185, 0x5BB9)
$KResult = U @(0x78BA, 0x8A8D, 0x7D50, 0x679C)
$KRevert = U @(0x623B, 0x3057, 0x65B9)
function Get-Kv([string]$Out, [string]$Key) {
    $m = [regex]::Match($Out, '(?m)^' + [regex]::Escape($Key) + ': (.*?)\r?$')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}
function Run-Ps([string]$File, [string[]]$A) {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $File @A 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}

$tplText = [IO.File]::ReadAllText($template, $utf8)
$sampleJson = [regex]::Match($tplText, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$').Groups[1].Value
$t = Join-Path ([IO.Path]::GetTempPath()) ('evf-' + [guid]::NewGuid().ToString('N'))
$M = '1-one'

function New-Project([string]$Name) {
    $repo = Join-Path $t $Name
    New-Item -ItemType Directory -Path $repo -Force | Out-Null
    git -C $repo init -q 2>$null
    git -C $repo config user.email t@example.com
    git -C $repo config user.name t
    git -C $repo config core.autocrlf false
    W (Join-Path $repo 'a.txt') "a`n"
    git -C $repo add -A 2>$null
    git -C $repo commit -q -m init 2>$null
    $goal = Join-Path $repo 'docs\r-super-loop-powers\g1'
    W (Join-Path $goal 'state.md') ("# state - g1`n- phase: goal-definition`n- ${KIntensity}: MVP`n- milestone: $M`n- ${KNextCp}: $M`n- owner: x`n- ${KWait}: -`n- eval-contract: 1`n- updated: 2026-12-11 10:00`n")
    W (Join-Path $goal 'goal-frame.md') "## criteria`n1. a`n"
    return @{ Repo = $repo; Goal = $goal }
}
function Save-FlowPlan($P, [string[]]$Review) {
    $plan = $sampleJson | ConvertFrom-Json
    $plan.acceptance = 'conditional'
    $plan.milestones = [pscustomobject]@{ $M = [pscustomobject]@{ criteria = @('C1'); environment = @('E1'); operations = @() } }
    $plan.humanReview = [pscustomobject]@{ $M = @($Review) }
    $plan.criteria[0].command = 'exit 0'
    W (Join-Path $P.Goal 'eval-plan.md') ("# plan`n`n$fence" + "json`n" + ($plan | ConvertTo-Json -Depth 12) + "`n$fence`n")
}
function Write-FlowGate($P) {
    $rel = "eval-runs/$M/1.json"
    $hs = [ordered]@{ $rel = (Get-FileHashHex (Join-Path $P.Goal "eval-runs\$M\1.json")) }
    $o = [ordered]@{ verdict = 'PASS'; agreementDiff = 'none'; irreversible = 'none'; checkpoint = $M; agreementVersion = 1; evidence = @($rel); evidenceHashes = $hs }
    W (Join-Path $P.Goal "milestones\$M\gate-decision.md") ("# gate decision`n`nLegend: PASS | REVISE.`n`n$fence" + "json`n" + ($o | ConvertTo-Json -Depth 6) + "`n$fence`n")
}
function Invoke-Log($P, [string[]]$A) { return (Run-Ps $logScript (@('-GoalDir', $P.Goal) + $A)) }
function Invoke-AccF($P, [string[]]$A) { return (Run-Ps $accScript (@('-GoalDir', $P.Goal, '-WorkDir', $P.Repo) + $A)) }

# ===== flow 1: no human review item -> AUTO ===================================================================
$p = New-Project 'p1'
$stateBefore = Get-Text (Join-Path $p.Goal 'state.md')
$r = Invoke-Log $p @('-SetPhase', 'milestone-implementation')
Check 'flow-start-refused-without-plan' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-Text (Join-Path $p.Goal 'state.md')) -eq $stateBefore) $r.Out
Save-FlowPlan $p @()
$r = Invoke-AccF $p @('-Snapshot', '-Version', '1')
Check 'flow-agreement-snapshot' ($r.Code -eq 0 -and (Test-Path (Join-Path $p.Goal 'agreement\1\hashes.json'))) $r.Out
$r = Invoke-Log $p @('-SetPhase', 'milestone-implementation')
Check 'flow-start-allowed-with-plan' ($r.Code -eq 0 -and (Get-Kv $r.Out 'STATUS') -eq 'OK' -and (Get-Text (Join-Path $p.Goal 'state.md')) -match '(?m)^- phase: milestone-implementation\r?$') $r.Out
W (Join-Path $p.Repo 'b.txt') "implemented`n"
$r = Run-Ps $runScript @('-GoalDir', $p.Goal, '-WorkDir', $p.Repo, '-Milestone', $M)
Check 'flow-eval-run-pass' ($r.Code -eq 0 -and (Get-Kv $r.Out 'VERDICT') -eq 'pass' -and (Get-Kv $r.Out 'SCORE') -eq '100') $r.Out
W (Join-Path $p.Goal "milestones\$M\submission.md") "# submission`n`n## $KOps`n- none outside the builder`n"
Write-FlowGate $p
$r = Invoke-AccF $p @('-Checkpoint', $M, '-Check')
Check 'flow-check-auto' ($r.Code -eq 0 -and (Get-Kv $r.Out 'ROUTE') -eq 'AUTO' -and (Get-Kv $r.Out 'STATUS') -eq 'OK') $r.Out
$r = Invoke-Log $p @('-SetPhase', 'finalization')
Check 'flow-finalization-refused-before-record' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-Text (Join-Path $p.Goal 'state.md')) -notmatch 'phase: finalization') $r.Out
$r = Invoke-AccF $p @('-Checkpoint', $M, '-RecordAuto')
Check 'flow-record-auto' ($r.Code -eq 0 -and (Test-Path (Join-Path $p.Goal "milestones\$M\acceptance.md"))) $r.Out
$stBefore = Get-Text (Join-Path $p.Goal 'state.md')
$r = Invoke-Log $p @('-SetPhase', 'finalization')
Check 'finalize-auto-needs-post-report' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and $r.Out -match 'post report' -and (Get-Text (Join-Path $p.Goal 'state.md')) -eq $stBefore) $r.Out
$r = Invoke-Log $p @('-Set', 'phase=finalization')
Check 'finalize-auto-needs-post-report-via-set' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-Text (Join-Path $p.Goal 'state.md')) -eq $stBefore) $r.Out
W (Join-Path $p.Goal "milestones\$M\human-report.md") "# report`n`n## $KPost`n- ${KDone}: milestone $M`n- AI ${KResult}: see the table`n- ${KRevert}: git revert <SHA>`n"
$r = Invoke-Log $p @('-SetPhase', 'finalization')
Check 'flow-finalization-allowed' ($r.Code -eq 0 -and (Get-Kv $r.Out 'STATUS') -eq 'OK' -and (Get-Text (Join-Path $p.Goal 'state.md')) -match '(?m)^- phase: finalization\r?$') $r.Out

# the record stops being valid once the artifact changes (the check at B-10 time)
$p1b = $p
W (Join-Path $p.Goal 'state.md') ((Get-Text (Join-Path $p.Goal 'state.md')) -replace 'phase: finalization', 'phase: human-acceptance')
W (Join-Path $p.Repo 'c.txt') "changed after the record`n"
$r = Invoke-Log $p @('-SetPhase', 'finalization')
Check 'flow-finalization-refused-when-record-stale' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED') $r.Out
Remove-Item -LiteralPath (Join-Path $p.Repo 'c.txt') -Force

# ===== flow 2: a humanReview item -> HUMAN ====================================================================
$q = New-Project 'p2'
Save-FlowPlan $q @('check the wording of the report')
$null = Invoke-AccF $q @('-Snapshot', '-Version', '1')
$null = Invoke-Log $q @('-SetPhase', 'milestone-implementation')
W (Join-Path $q.Repo 'b.txt') "implemented`n"
$null = Run-Ps $runScript @('-GoalDir', $q.Goal, '-WorkDir', $q.Repo, '-Milestone', $M)
W (Join-Path $q.Goal "milestones\$M\submission.md") "# submission`n`n## $KOps`n- none outside the builder`n"
Write-FlowGate $q
$r = Invoke-AccF $q @('-Checkpoint', $M, '-Check')
Check 'flow-human-review-is-human' ($r.Code -eq 0 -and (Get-Kv $r.Out 'ROUTE') -eq 'HUMAN' -and (Get-Kv $r.Out 'COND_HUMAN_REVIEW') -match 'for a human to review' -and (Get-Kv $r.Out 'STATUS') -eq 'OK') $r.Out
$r = Invoke-AccF $q @('-Checkpoint', $M, '-RecordAuto')
Check 'flow-human-record-auto-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and -not (Test-Path (Join-Path $q.Goal "milestones\$M\acceptance.md"))) $r.Out
$r = Invoke-Log $q @('-SetPhase', 'finalization')
Check 'flow-human-finalization-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED') $r.Out
W (Join-Path $q.Goal "milestones\$M\acceptance.md") "# acceptance`n`nACCEPT`n"
$r = Invoke-Log $q @('-SetPhase', 'finalization')
Check 'flow-human-hand-written-accept-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED') $r.Out
$hum = [ordered]@{ decision = 'ACCEPT'; mode = 'human'; checkpoint = $M; scope = @($M); agreementVersion = 1; evidence = @("eval-runs/$M/1.json"); gate = [ordered]@{ $M = 'milestones/1-one/gate-decision.md' }; requestIds = @("$M#1"); findings = @(); answerRef = 'hearing-log round 30'; at = '2026-12-12' }
W (Join-Path $q.Goal "milestones\$M\acceptance.md") ("# acceptance`n`nACCEPT (human)`n`n$fence" + "json`n" + ($hum | ConvertTo-Json -Depth 5) + "`n$fence`n")
$r = Invoke-Log $q @('-SetPhase', 'finalization')
Check 'flow-human-accept-record-allowed' ($r.Code -eq 0 -and (Get-Kv $r.Out 'STATUS') -eq 'OK' -and (Get-Text (Join-Path $q.Goal 'state.md')) -match '(?m)^- phase: finalization\r?$') $r.Out

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

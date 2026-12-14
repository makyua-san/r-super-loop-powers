#Requires -Version 5.1
# Tests for bin/eval-plan.ps1 and bin/eval-common.ps1 (the evaluation plan: shape, ids, evidence, contract).
# The plan is only read here: no prepare / probe / command from a plan is ever executed.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script = Join-Path $root 'skills\r-super-loop-powers\bin\eval-plan.ps1'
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
function Invoke-Plan([string]$Goal, [string[]]$Extra) {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script -GoalDir $Goal @Extra 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
function Test-Incomplete($R, [string]$Pattern) {
    return ($R.Code -ne 0 -and $R.Out -match '(?m)^STATUS: INCOMPLETE\r?$' -and ($Pattern -eq '' -or $R.Out -match $Pattern))
}
function Test-Ok($R) { return ($R.Code -eq 0 -and $R.Out -match '(?m)^STATUS: OK\r?$') }

# The sample of the template, as a JSON text and as a fresh object.
$tplText = [IO.File]::ReadAllText($template, $utf8)
$m = [regex]::Match($tplText, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$')
$sampleJson = $m.Groups[1].Value
function Get-Sha([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    return (($sha.ComputeHash($utf8.GetBytes($Text)) | ForEach-Object { $_.ToString('x2') }) -join '')
}
function Get-RoundWord { return (-join ([char[]]@(0x30E9, 0x30A6, 0x30F3, 0x30C9))) }
function New-Plan { return ($sampleJson | ConvertFrom-Json) }
function ConvertTo-PlanText($Plan) { return ($Plan | ConvertTo-Json -Depth 12) }

$t = Join-Path ([IO.Path]::GetTempPath()) ('evp-' + [guid]::NewGuid().ToString('N'))
$script:n = 0
# A goal folder; -NoContract leaves "eval-contract: 1" out; the plan text goes in a single json fence.
function New-Goal([string]$PlanJson, [switch]$NoContract, [switch]$NoPlanFile, [string]$RawPlanFile = $null) {
    $script:n++
    $g = Join-Path $t ("g$($script:n)\docs\r-super-loop-powers\g$($script:n)")
    $st = "# state - g`n- phase: goal-definition`n- milestone: -`n"
    if (-not $NoContract) { $st += "- eval-contract: 1`n" }
    $st += "- updated: 2026-12-10 10:00`n"
    W (Join-Path $g 'state.md') $st
    if ($RawPlanFile) { W (Join-Path $g 'eval-plan.md') $RawPlanFile }
    elseif (-not $NoPlanFile) { W (Join-Path $g 'eval-plan.md') ("# plan`n`n$fence" + "json`n$PlanJson`n$fence`n") }
    return $g
}

# --- the sample in the template ---------------------------------------------------
Check 'sample-found' ($sampleJson.Trim().StartsWith('{')) 'no json fence in templates/eval-plan.md'
$g = New-Goal $sampleJson
$r = Invoke-Plan $g @('-Stage', 'plan')
Check 'plan-ok' (Test-Ok $r) $r.Out
Check 'plan-ok-ascii-output' (($r.Out -replace '[\x00-\x7F]', '') -eq '') 'stdout must stay ASCII'

# --- missing keys ------------------------------------------------------------------
foreach ($k in @('assumptions', 'criteria', 'environment', 'stop', 'humanReview')) {
    $p = New-Plan; $p.PSObject.Properties.Remove($k)
    $r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
    Check "missing-$k" (Test-Incomplete $r ("(?m)^MISSING: $k")) $r.Out
}
foreach ($k in @('mock', 'milestones', 'acceptance', 'schemaVersion')) {
    $p = New-Plan; $p.PSObject.Properties.Remove($k)
    $r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
    Check "missing-$k" (Test-Incomplete $r ("(?m)^MISSING: $k")) $r.Out
}

# --- empty arrays do not slip through ----------------------------------------------
$p = New-Plan; $p.criteria = @()
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'empty-criteria' (Test-Incomplete $r '(?m)^MISSING: criteria') $r.Out
$p = New-Plan; $p.criteria[0].required = $false
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'no-required-criterion' (Test-Incomplete $r 'required') $r.Out
$p = New-Plan; $p.assumptions = @()
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'empty-assumptions' (Test-Incomplete $r '(?m)^MISSING: assumptions') $r.Out
$p = New-Plan; $p.environment = @()
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'empty-environment' (Test-Incomplete $r '(?m)^MISSING: environment') $r.Out
$p = New-Plan; $p.milestones = (New-Object psobject)
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'empty-milestones' (Test-Incomplete $r '(?m)^MISSING: milestones') $r.Out
$p = New-Plan; $p.milestones.'1-count-lines'.criteria = @()
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'empty-milestone-criteria' (Test-Incomplete $r 'milestones\.1-count-lines\.criteria') $r.Out
$p = New-Plan; $p.milestones.'1-count-lines'.environment = @()
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'empty-milestone-environment' (Test-Incomplete $r 'milestones\.1-count-lines\.environment') $r.Out
# humanReview: an explicit [] is allowed (and is not the same as a missing key)
$p = New-Plan; $p.humanReview = [pscustomobject]@{ '1-count-lines' = @() }
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'humanReview-empty-array-ok' (Test-Ok $r) $r.Out
$p = New-Plan; $p.humanReview = [pscustomobject]@{ '1-count-lines' = 'check it' }
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'humanReview-not-array' (Test-Incomplete $r 'humanReview') $r.Out

# --- types and values --------------------------------------------------------------
$p = New-Plan; $p.criteria[0].required = 'true'
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'required-must-be-bool' (Test-Incomplete $r 'required') $r.Out
$p = New-Plan; $p.environment[0].needsHuman = 'false'
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'needsHuman-must-be-bool' (Test-Incomplete $r 'needsHuman') $r.Out
$p = New-Plan; $p.criteria[0].timeoutSec = 601
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'timeout-over-10min' (Test-Incomplete $r 'timeoutSec') $r.Out
$p = New-Plan; $p.criteria[0].timeoutSec = 600
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'timeout-600-ok' (Test-Ok $r) $r.Out
$p = New-Plan; $p.criteria[0].timeoutSec = '60'
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'timeout-not-integer' (Test-Incomplete $r 'timeoutSec') $r.Out
$p = New-Plan; $p.criteria[0].timeoutSec = 0
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'timeout-zero' (Test-Incomplete $r 'timeoutSec') $r.Out
$p = New-Plan; $p.acceptance = 'sometimes'
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'acceptance-value' (Test-Incomplete $r 'acceptance') $r.Out
$p = New-Plan; $p.stop.maxTrials = 0
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'stop-values' (Test-Incomplete $r 'stop\.maxTrials') $r.Out

# --- placeholders, ids ---------------------------------------------------------------
$p = New-Plan; $p.criteria[0].command = '<コマンド>'
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'placeholder-rejected' (Test-Incomplete $r 'placeholder') $r.Out
$p = New-Plan; $p.milestones.'1-count-lines'.criteria = @('C1', 'C9')
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'unknown-id' (Test-Incomplete $r "unknown criteria id 'C9'") $r.Out
$p = New-Plan; $p.milestones.'1-count-lines'.environment = @('E9')
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'unknown-environment-id' (Test-Incomplete $r "unknown environment id 'E9'") $r.Out
$p = New-Plan; $p.criteria = @($p.criteria[0], ($p.criteria[0] | ConvertTo-Json | ConvertFrom-Json))
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'duplicate-id' (Test-Incomplete $r "duplicate id 'C1'") $r.Out
$p = New-Plan; $p.assumptions[0].evidence = ''
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'assumption-needs-evidence' (Test-Incomplete $r 'assumptions\[0\]\.evidence') $r.Out
$p = New-Plan; $p.assumptions[0].checkedAt = ''
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'assumption-needs-checkedAt' (Test-Incomplete $r 'assumptions\[0\]\.checkedAt') $r.Out

# --- mock ----------------------------------------------------------------------------
$p = New-Plan; $p.mock.reason = ''
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'mock-na-needs-reason' (Test-Incomplete $r 'mock\.reason') $r.Out
$p = New-Plan; $p.mock.status = 'required'; $p.mock.target = 'the report layout'; $p.mock.artifacts = @([pscustomobject]@{ path = 'mock/report.txt'; sha256 = (Get-Sha 'mock v1') }); $p.mock.reason = ''
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'mock-required-ok-at-plan-stage' (Test-Ok $r) $r.Out

# --- the implementation stage: ready environment + probe evidence + confirmed mock ----
function Add-Evidence([string]$Goal, $Plan, [string]$EnvId, [hashtable]$Over) {
    $env = @($Plan.environment | Where-Object { $_.id -eq $EnvId })[0]
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hash = (($sha.ComputeHash($utf8.GetBytes([string]$env.probe)) | ForEach-Object { $_.ToString('x2') }) -join '')
    W (Join-Path $Goal "eval-runs\probe-$EnvId.out.txt") "5`n"
    $ev = [ordered]@{ envId = $EnvId; probeHash = $hash; at = '2026-12-10T10:00:00+09:00'; exitCode = 0; outputPath = "eval-runs/probe-$EnvId.out.txt" }
    if ($Over) { foreach ($k in $Over.Keys) { $ev[$k] = $Over[$k] } }
    W (Join-Path $Goal "eval-runs\probe-$EnvId.json") ($ev | ConvertTo-Json)
}
$r = Invoke-Plan (New-Goal $sampleJson) @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'impl-needs-ready' (Test-Incomplete $r "environment 'E1'") $r.Out
$r = Invoke-Plan (New-Goal $sampleJson) @('-Stage', 'plan', '-Milestone', '1-count-lines')
Check 'impl-needs-ready-plan-stage-ok' (Test-Ok $r) $r.Out

$p = New-Plan; $p.environment[0].status = 'ready'; $p.environment[0].probeRef = 'eval-runs/probe-E1.json'
$g = New-Goal (ConvertTo-PlanText $p)
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'ready-without-evidence-file' (Test-Incomplete $r 'probeRef file not found') $r.Out
Add-Evidence $g $p 'E1' $null
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'ready-with-evidence-ok' (Test-Ok $r) $r.Out
$r = Invoke-Plan $g @('-Stage', 'implementation')
Check 'impl-needs-milestone' (Test-Incomplete $r 'milestone') $r.Out
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '9-nothing')
Check 'impl-unknown-milestone' (Test-Incomplete $r "'9-nothing' is not in milestones") $r.Out
Add-Evidence $g $p 'E1' @{ probeHash = 'deadbeef' }
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'evidence-hash-mismatch' (Test-Incomplete $r 'probeHash') $r.Out
Add-Evidence $g $p 'E1' @{ exitCode = 1 }
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'evidence-exit-nonzero' (Test-Incomplete $r 'exitCode') $r.Out
Add-Evidence $g $p 'E1' @{ envId = 'E2' }
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'evidence-other-environment' (Test-Incomplete $r 'envId') $r.Out
Add-Evidence $g $p 'E1' $null
Remove-Item -LiteralPath (Join-Path $g 'eval-runs\probe-E1.out.txt') -Force
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'evidence-output-missing' (Test-Incomplete $r 'output file not found') $r.Out
$p2 = New-Plan; $p2.environment[0].status = 'ready'
$g = New-Goal (ConvertTo-PlanText $p2)
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'ready-needs-probeRef' (Test-Incomplete $r 'probeRef') $r.Out

$p = New-Plan; $p.environment[0].status = 'ready'; $p.environment[0].probeRef = 'eval-runs/probe-E1.json'
$p.mock.status = 'required'; $p.mock.target = 'the report layout'; $p.mock.confirmedRef = ''
$p.mock.artifacts = @([pscustomobject]@{ path = 'mock/report.txt'; sha256 = (Get-Sha 'mock v1') })
$g = New-Goal (ConvertTo-PlanText $p)
Add-Evidence $g $p 'E1' $null
W (Join-Path $g 'mock\report.txt') 'mock v1'
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-required-unconfirmed' (Test-Incomplete $r 'mock\.confirmedRef') $r.Out
$p.mock.confirmedRef = 'hearing-log round 3'
$g = New-Goal (ConvertTo-PlanText $p)
Add-Evidence $g $p 'E1' $null
W (Join-Path $g 'mock\report.txt') 'mock v1'
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmedRef-without-round' (Test-Incomplete $r 'mock\.confirmedRef: no round heading') $r.Out
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 2 - x`n`n- a`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmedRef-other-round' (Test-Incomplete $r 'mock\.confirmedRef: no round heading') $r.Out
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- a`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmation-without-fingerprint-stale' (Test-Incomplete $r 'mock-confirmation-stale') $r.Out
$shaV1 = Get-Sha 'mock v1'
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- confirmed mock/report.txt $($shaV1.ToUpperInvariant())`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-required-confirmed-ok' (Test-Ok $r) $r.Out
# a round number inside prose (not a heading) is not a round
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`nsee round 3 later`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmedRef-prose-only' (Test-Incomplete $r 'mock\.confirmedRef: no round heading') $r.Out
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- confirmed $shaV1`n"
# the mock changed after the human confirmed it
W (Join-Path $g 'mock\report.txt') 'mock v2'
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-artifact-changed' (Test-Incomplete $r 'mock-artifact-changed') $r.Out
Check 'mock-artifact-changed-plan-stage-ok' (Test-Ok (Invoke-Plan $g @('-Stage', 'plan'))) 'the plan stage does not read the files'
Remove-Item -LiteralPath (Join-Path $g 'mock\report.txt') -Force
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-artifact-missing' (Test-Incomplete $r 'mock file not found') $r.Out

# the mock was fixed after the confirmation: only the sha256 is rewritten, confirmedRef stays on the old round
$shaV2 = Get-Sha 'mock v2'
$pf = New-Plan; $pf.environment[0].status = 'ready'; $pf.environment[0].probeRef = 'eval-runs/probe-E1.json'
$pf.mock.status = 'required'; $pf.mock.target = 'the report layout'; $pf.mock.confirmedRef = 'hearing-log round 3'
$pf.mock.artifacts = @([pscustomobject]@{ path = 'mock/report.txt'; sha256 = $shaV2 })
$g = New-Goal (ConvertTo-PlanText $pf)
Add-Evidence $g $pf 'E1' $null
W (Join-Path $g 'mock\report.txt') 'mock v2'
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- confirmed mock/report.txt $shaV1`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmation-stale-sha-rewritten-only' (Test-Incomplete $r 'mock-confirmation-stale') $r.Out
# (d) the new fingerprint is only in another round, not in the round confirmedRef points at
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- confirmed $shaV1`n`n## $(Get-RoundWord) 4 - y`n`n- confirmed $shaV2`n`n## $(Get-RoundWord) 5 - z`n`n- later`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmation-fingerprint-in-other-round' (Test-Incomplete $r 'mock-confirmation-stale') $r.Out
# a fingerprint under a later heading of the same round (### sub-heading) still counts
$pf.mock.confirmedRef = 'hearing-log round 4'
$g2 = New-Goal (ConvertTo-PlanText $pf)
Add-Evidence $g2 $pf 'E1' $null
W (Join-Path $g2 'mock\report.txt') 'mock v2'
W (Join-Path $g2 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- confirmed $shaV1`n`n## $(Get-RoundWord) 4 - y`n`n### sub`n- confirmed $shaV2`n"
$r = Invoke-Plan $g2 @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmation-new-round-ok' (Test-Ok $r) $r.Out
# a new round with the new fingerprint and confirmedRef pointing at it passes
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n`n- confirmed $shaV1`n`n## $(Get-RoundWord) 4 - y`n`n- confirmed $shaV2`n"
$pf.mock.confirmedRef = 'hearing-log round 4'
W (Join-Path $g 'eval-plan.md') ("# plan`n`n$fence" + "json`n$(ConvertTo-PlanText $pf)`n$fence`n")
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-confirmation-new-round-points-ok' (Test-Ok $r) $r.Out
# a bare path string has no hash of the confirmed version
$p3 = New-Plan; $p3.environment[0].status = 'ready'; $p3.environment[0].probeRef = 'eval-runs/probe-E1.json'
$p3.mock.status = 'required'; $p3.mock.target = 'the report layout'; $p3.mock.artifacts = @('mock/report.txt'); $p3.mock.confirmedRef = 'hearing-log round 3'
$g = New-Goal (ConvertTo-PlanText $p3)
Add-Evidence $g $p3 'E1' $null
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n"
W (Join-Path $g 'mock\report.txt') 'mock v1'
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-artifact-bare-path-rejected' (Test-Incomplete $r 'mock\.artifacts\[0\]') $r.Out
# object element without sha256 / empty artifacts
$p4 = New-Plan; $p4.mock.status = 'required'; $p4.mock.target = 'x'; $p4.mock.artifacts = @([pscustomobject]@{ path = 'mock/report.txt' })
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p4)) @('-Stage', 'plan')
Check 'mock-artifact-needs-sha256' (Test-Incomplete $r 'mock\.artifacts\[0\]\.sha256') $r.Out
$p5 = New-Plan; $p5.environment[0].status = 'ready'; $p5.environment[0].probeRef = 'eval-runs/probe-E1.json'
$p5.mock.status = 'required'; $p5.mock.target = 'x'; $p5.mock.artifacts = @(); $p5.mock.confirmedRef = 'hearing-log round 3'
$g = New-Goal (ConvertTo-PlanText $p5)
Add-Evidence $g $p5 'E1' $null
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 3 - x`n"
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-required-needs-artifact' (Test-Incomplete $r 'mock\.artifacts') $r.Out
# not-applicable with a reason still passes at the implementation stage (no screen, no mock needed)
$p6 = New-Plan; $p6.environment[0].status = 'ready'; $p6.environment[0].probeRef = 'eval-runs/probe-E1.json'
$g = New-Goal (ConvertTo-PlanText $p6)
Add-Evidence $g $p6 'E1' $null
$r = Invoke-Plan $g @('-Stage', 'implementation', '-Milestone', '1-count-lines')
Check 'mock-not-applicable-ok-at-implementation' (Test-Ok $r) $r.Out

# --- the contract -------------------------------------------------------------------
$r = Invoke-Plan (New-Goal '{}' -NoContract -NoPlanFile) @('-Stage', 'plan')
Check 'no-contract-skipped' ((Test-Ok $r) -and $r.Out -match '(?m)^SKIPPED: ') $r.Out
$r = Invoke-Plan (New-Goal '{}' -NoContract -NoPlanFile) @('-Stage', 'implementation', '-Milestone', '1-x')
Check 'no-contract-skipped-implementation' ((Test-Ok $r) -and $r.Out -match '(?m)^SKIPPED: ') $r.Out
$r = Invoke-Plan (New-Goal '{}' -NoPlanFile) @('-Stage', 'plan')
Check 'contract-without-plan' (Test-Incomplete $r 'eval-plan\.md') $r.Out

# --- fences, JSON, BOM ---------------------------------------------------------------
$two = "# plan`n`n$fence" + "json`n$sampleJson`n$fence`n`ntext`n`n$fence" + "json`n$sampleJson`n$fence`n"
$r = Invoke-Plan (New-Goal '' -RawPlanFile $two) @('-Stage', 'plan')
Check 'plan-two-fences' (Test-Incomplete $r 'more than one') $r.Out
$r = Invoke-Plan (New-Goal '{ "schemaVersion": 1, ' ) @('-Stage', 'plan')
Check 'plan-broken-json' (Test-Incomplete $r 'not valid JSON') $r.Out
$r = Invoke-Plan (New-Goal '' -RawPlanFile "# plan`nno fence here`n") @('-Stage', 'plan')
Check 'plan-no-fence' (Test-Incomplete $r 'no json fence') $r.Out
$r = Invoke-Plan (New-Goal '[1, 2]') @('-Stage', 'plan')
Check 'plan-not-an-object' (Test-Incomplete $r 'not a JSON object') $r.Out
$g = New-Goal $sampleJson
$bom = New-Object System.Text.UTF8Encoding($true)
[IO.File]::WriteAllText((Join-Path $g 'eval-plan.md'), ("# plan`r`n`r`n$fence" + "json`r`n$sampleJson`r`n$fence`r`n"), $bom)
$r = Invoke-Plan $g @('-Stage', 'plan')
Check 'plan-bom' (Test-Ok $r) $r.Out

# --- the plan's own commands are never run ----------------------------------------------
$marker = Join-Path $t 'marker-ran.txt'
$p = New-Plan
$p.criteria[0].command = "powershell -NoProfile -Command `"Set-Content '$marker' x`""
$p.environment[0].prepare = "powershell -NoProfile -Command `"Set-Content '$marker' x`""
$p.environment[0].probe = "powershell -NoProfile -Command `"Set-Content '$marker' x`""
$r = Invoke-Plan (New-Goal (ConvertTo-PlanText $p)) @('-Stage', 'plan')
Check 'commands-not-executed' ((Test-Ok $r) -and -not (Test-Path -LiteralPath $marker)) $r.Out

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

#Requires -Version 5.1
# Tests for bin/acceptance-check.ps1 and the M3 helpers of bin/eval-common.ps1 (gate verdict, scope, agreement hashes,
# acceptance record). The subject is a throw-away git repository in the temp dir with small PowerShell commands; the real
# eval-run.ps1 produces the run records. No real model or external service is called. ASCII only (Japanese words are built
# from code points).
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$bin = Join-Path $root 'skills\r-super-loop-powers\bin'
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
$KHigh = U @(0x9AD8, 0x4FE1, 0x983C)
$KOps = U @(0x64CD, 0x4F5C, 0x8A18, 0x9332)

$tplText = [IO.File]::ReadAllText($template, $utf8)
$sampleJson = [regex]::Match($tplText, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$').Groups[1].Value
$t = Join-Path ([IO.Path]::GetTempPath()) ('acc-' + [guid]::NewGuid().ToString('N'))
$script:n = 0

function Get-Kv([string]$Out, [string]$Key) {
    $m = [regex]::Match($Out, '(?m)^' + [regex]::Escape($Key) + ': (.*?)\r?$')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}
function Invoke-Acc($Fx, [string[]]$Extra) {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $accScript -GoalDir $Fx.Goal -WorkDir $Fx.Repo @Extra 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
function Invoke-Chk($Fx, [string]$Cp = '') {
    if (-not $Cp) { $Cp = $Fx.Cp }
    return (Invoke-Acc $Fx @('-Checkpoint', $Cp, '-Check'))
}
function Invoke-Eval($Fx, [string]$M, [string[]]$Extra = @()) {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $runScript -GoalDir $Fx.Goal -WorkDir $Fx.Repo -Milestone $M @Extra 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
function Get-Plan($Fx) {
    $txt = Get-Text (Join-Path $Fx.Goal 'eval-plan.md')
    return ([regex]::Match($txt, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$').Groups[1].Value | ConvertFrom-Json)
}
function Save-Plan($Fx, $Plan) {
    W (Join-Path $Fx.Goal 'eval-plan.md') ("# plan`n`n$fence" + "json`n" + ($Plan | ConvertTo-Json -Depth 12) + "`n$fence`n")
}
function Crit([string]$Id, [bool]$Required, [string]$Cmd) {
    return [pscustomobject]@{ id = $Id; frameCriterion = '1'; required = $Required; command = $Cmd; expect = 'exit0'; timeoutSec = 60 }
}
function Get-LatestRunNo($Fx, [string]$M) {
    $d = Join-Path $Fx.Goal "eval-runs\$M"
    $nums = @(Get-ChildItem -LiteralPath $d -File -Filter '*.json' | Where-Object { $_.BaseName -match '^\d+$' } | ForEach-Object { [int]$_.BaseName })
    return ($nums | Measure-Object -Maximum).Maximum
}

# Writes the gate decision files of every milestone of the scope. $Over: a hashtable of machine-field overrides
# (verdict / agreementDiff / irreversible / checkpoint / agreementVersion / evidence); $PerMs: milestone -> hashtable.
function Write-Gates($Fx, $Over = @{}, $PerMs = @{}, [string[]]$Skip = @()) {
    $ev = @($Fx.Scope | ForEach-Object { "eval-runs/$_/$(Get-LatestRunNo $Fx $_).json" })
    $hs = [ordered]@{}
    foreach ($e in $ev) { $hs[$e] = Get-FileHashHex (Join-Path $Fx.Goal ($e -replace '/', '\')) }
    foreach ($m in $Fx.Scope) {
        if ($Skip -contains $m) { continue }
        $o = [ordered]@{ verdict = 'PASS'; agreementDiff = 'none'; irreversible = 'none'; checkpoint = $Fx.Cp; agreementVersion = 1; evidence = $ev; evidenceHashes = $hs }
        foreach ($k in @($Over.Keys)) { $o[$k] = $Over[$k] }
        if ($PerMs.ContainsKey($m)) { foreach ($k in @($PerMs[$m].Keys)) { $o[$k] = $PerMs[$m][$k] } }
        W (Join-Path $Fx.Goal "milestones\$m\gate-decision.md") ("# gate decision - $m`n`nLegend: verdict PASS | REVISE; agreementDiff: none | present.`n`n$fence" + "json`n" + ($o | ConvertTo-Json -Depth 6) + "`n$fence`n")
    }
}
function Copy-Fx($Fx) {
    $script:n++
    $dest = Join-Path $t "c$($script:n)"
    Copy-Item -LiteralPath $Fx.Repo -Destination $dest -Recurse -Force
    return @{ Repo = $dest; Goal = (Join-Path $dest 'docs\r-super-loop-powers\g1'); Scope = $Fx.Scope; Cp = $Fx.Cp }
}

# A repo with a goal that went through A-8 (snapshot 1), implementation (an untracked artifact change, eval-run per
# milestone), submissions with an operation record and PASS gates.
function New-Acc($Milestones = @('1-one', '2-two'), [string]$Cp = '2-two', $HumanReview = $null, $Criteria = $null, [string]$Holdout = 'none',
    [bool]$HoldoutRun = $true, [string]$Acceptance = 'conditional', [string]$Intensity = 'MVP', [switch]$NoBaseRef, [switch]$NoContract,
    [switch]$NoSubmission, $Operations = @()) {
    $script:n++
    $repo = Join-Path $t "r$($script:n)"
    New-Item -ItemType Directory -Path $repo -Force | Out-Null
    git -C $repo init -q 2>$null
    git -C $repo config user.email t@example.com
    git -C $repo config user.name t
    git -C $repo config core.autocrlf false
    W (Join-Path $repo 'a.txt') "a`n"
    git -C $repo add -A 2>$null
    git -C $repo commit -q -m init 2>$null
    $goal = Join-Path $repo 'docs\r-super-loop-powers\g1'
    $st = "# state - g1`n- phase: human-acceptance`n- ${KIntensity}: $Intensity`n- milestone: $Cp`n- ${KNextCp}: $Cp`n"
    if (-not $NoContract) { $st += "- eval-contract: 1`n" }
    W (Join-Path $goal 'state.md') ($st + "- updated: 2026-12-11 10:00`n")
    W (Join-Path $goal 'goal-frame.md') "## criteria`n1. a`n"
    $fx = @{ Repo = $repo; Goal = $goal; Cp = $Cp; Scope = @() }
    $plan = $sampleJson | ConvertFrom-Json
    $plan.acceptance = $Acceptance
    if (-not $Criteria) { $Criteria = @((Crit 'C1' $true 'exit 0')) }
    $plan.criteria = @($Criteria)
    $ids = @($Criteria | ForEach-Object { $_.id })
    $ms = [ordered]@{}
    foreach ($m in $Milestones) { $ms[$m] = [pscustomobject]@{ criteria = $ids; environment = @('E1'); operations = @($Operations) } }
    $plan.milestones = [pscustomobject]$ms
    if ($null -eq $HumanReview) { $HumanReview = [ordered]@{ $Cp = @() } }
    $plan.humanReview = [pscustomobject]$HumanReview
    if ($Holdout -ne 'none') {
        $plan | Add-Member -NotePropertyName holdout -NotePropertyValue @([pscustomobject]@{ id = 'H1'; path = 'evaluation/holdout/h1.ps1'; criterion = 'C1' })
        W (Join-Path $goal 'evaluation\holdout\h1.ps1') $(if ($Holdout -eq 'pass') { "exit 0`n" } else { "exit 1`n" })
    }
    Save-Plan $fx $plan
    if ($NoContract) { return $fx }
    if ($NoBaseRef) { $null = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $accScript -GoalDir $goal -Snapshot -Version 1 2>&1 }
    else { $null = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $accScript -GoalDir $goal -WorkDir $repo -Snapshot -Version 1 2>&1 }
    # implementation after the agreement
    W (Join-Path $repo 'b.txt') "implemented`n"
    $scope = @($Milestones | Where-Object { $true })
    $fx.Scope = @(Get-EvalCheckpointScope $plan $Cp | ForEach-Object { $_.Scope })
    foreach ($m in $fx.Scope) {
        $extra = @()
        if ($Holdout -ne 'none' -and $HoldoutRun) { $extra = @('-IncludeHoldout') }
        $null = Invoke-Eval $fx $m $extra
        if (-not $NoSubmission) { W (Join-Path $goal "milestones\$m\submission.md") "# submission $m`n`n## $KOps`n- none outside the builder`n" }
    }
    Write-Gates $fx
    return $fx
}

function Test-Auto($r) { return ($r.Code -eq 0 -and (Get-Kv $r.Out 'ROUTE') -eq 'AUTO' -and (Get-Kv $r.Out 'STATUS') -eq 'OK') }
function Test-Human($r) { return ($r.Code -eq 0 -and (Get-Kv $r.Out 'ROUTE') -eq 'HUMAN' -and (Get-Kv $r.Out 'STATUS') -eq 'OK') }

# --- pure: Read-GateVerdict ---------------------------------------------------------------------------------
$gf = Join-Path $t 'gate-unit.md'
W $gf ("# gate`nverdict: PASS`n$fence" + "json`n{ `"verdict`": `"PASS`", `"agreementDiff`": `"none`", `"irreversible`": `"none`", `"checkpoint`": `"2-two`", `"agreementVersion`": 1, `"evidence`": [`"eval-runs/2-two/1.json`"], `"evidenceHashes`": { `"eval-runs/2-two/1.json`": `"abc`" } }`n$fence`n")
$g = Read-GateVerdict $gf
Check 'gate-read-ok' ($g.Ok -and $g.Verdict -eq 'PASS' -and $g.AgreementDiff -eq 'none' -and $g.Irreversible -eq 'none' -and $g.Checkpoint -eq '2-two' -and $g.AgreementVersion -eq 1 -and @($g.Evidence).Count -eq 1) ($g | ConvertTo-Json)
W $gf ("# gate`n$fence" + "json`n{ `"verdict`": `"PASS`", `"agreementDiff`": `"none`", `"irreversible`": `"none`", `"checkpoint`": `"2-two`", `"evidence`": [] }`n$fence`n`nlater text`n$fence" + "json`n{ `"verdict`": `n$fence`n")
$g = Read-GateVerdict $gf
Check 'legend-last-fence-broken-no-fallback' (-not $g.Ok -and $g.Verdict -eq '') ($g | ConvertTo-Json)
W $gf ("# gate`n$fence" + "json`n{ `"verdict`": `"PASS`" }`n$fence`n`n$fence" + "json`n{ `"verdict`": `"PASS`"")
Check 'gate-unclosed-fence-unknown' (-not (Read-GateVerdict $gf).Ok) 'a file that ends inside a fence is unknown'
W $gf "# gate`n`nPASS. agreementDiff: none. irreversible: none.`n"
Check 'gate-prose-only-unknown' (-not (Read-GateVerdict $gf).Ok) 'prose is never read'
W $gf ("# gate`n$fence" + "json`n{ `"verdict`": `"PASS|REVISE|REPLAN|BLOCKED`", `"agreementDiff`": `"none|present|unknown`", `"irreversible`": `"none|present|unknown`", `"checkpoint`": `"<name>`", `"evidence`": [] }`n$fence`n")
$g = Read-GateVerdict $gf
Check 'gate-legend-values-are-not-pass' ($g.Ok -and $g.Verdict -eq '' -and $g.AgreementDiff -eq '' -and $g.Irreversible -eq '') ($g | ConvertTo-Json)
W $gf ("# gate`n$fence" + "json`n{ `"verdict`": `"PASS`" }`n$fence`n`n$fence" + "json`n{ `"verdict`": `"REVISE`" }`n$fence`n`n$fence" + "text`nlegend PASS`n$fence`n")
$g = Read-GateVerdict $gf
Check 'gate-last-json-fence-wins' ($g.Ok -and $g.Verdict -eq 'REVISE') ($g | ConvertTo-Json)

# --- pure: scope and canonical hashes -----------------------------------------------------------------------
$pl = $sampleJson | ConvertFrom-Json
$pl.milestones = [pscustomobject][ordered]@{ '1-a' = [pscustomobject]@{}; '2-b' = [pscustomobject]@{}; '3-c' = [pscustomobject]@{}; '4-d' = [pscustomobject]@{} }
$pl.humanReview = [pscustomobject][ordered]@{ '2-b' = @(); '4-d' = @() }
$sc = Get-EvalCheckpointScope $pl '4-d'
Check 'scope-after-previous-checkpoint' ($sc.Ok -and (@($sc.Scope) -join ',') -eq '3-c,4-d' -and $sc.Previous -eq '2-b') ($sc | ConvertTo-Json)
$sc = Get-EvalCheckpointScope $pl '2-b'
Check 'scope-first-checkpoint-from-start' ($sc.Ok -and (@($sc.Scope) -join ',') -eq '1-a,2-b') ($sc | ConvertTo-Json)
Check 'scope-unknown-checkpoint-refused' (-not (Get-EvalCheckpointScope $pl '3-c').Ok -and -not (Get-EvalCheckpointScope $pl '').Ok) 'a milestone that is not a humanReview key is not a checkpoint'
$pl2 = $sampleJson | ConvertFrom-Json
$pl2.milestones = [pscustomobject][ordered]@{ 'x-a' = [pscustomobject]@{}; '2-b' = [pscustomobject]@{} }
$pl2.humanReview = [pscustomobject][ordered]@{ '2-b' = @() }
Check 'scope-ambiguous-key-refused' (-not (Get-EvalCheckpointScope $pl2 '2-b').Ok) 'a milestone key without a number prefix is ambiguous'
Check 'canon-json-key-order-independent' ((ConvertTo-EvalCanonJson ([pscustomobject][ordered]@{ b = 1; a = @('x', 'y') })) -eq (ConvertTo-EvalCanonJson ([pscustomobject][ordered]@{ a = @('x', 'y'); b = 1 })) -and (ConvertTo-EvalCanonJson @('x', 'y')) -ne (ConvertTo-EvalCanonJson @('y', 'x'))) 'object keys are sorted, array order counts'

# --- the baseline fixtures ----------------------------------------------------------------------------------
$A = New-Acc
$B = New-Acc -HumanReview ([ordered]@{ '2-two' = @('check the report wording') })
$r = Invoke-Chk $A
Check 'baseline-auto' (Test-Auto $r) $r.Out
Check 'multi-milestone-scope' ((Get-Kv $r.Out 'SCOPE') -eq '1-one,2-two' -and (Get-Kv $r.Out 'COND_EVAL') -eq 'ok' -and (Get-Kv $r.Out 'COND_DIFF') -eq 'ok' -and (Get-Kv $r.Out 'COND_HUMAN_REVIEW') -eq 'ok' -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -eq 'none' -and ([int](Get-Kv $r.Out 'CHANGED_FILES')) -ge 1) $r.Out

# --- four-conditions-16 -------------------------------------------------------------------------------------
$ok16 = $true
$detail16 = ''
$autoCount = 0
foreach ($e in 0, 1) { foreach ($d in 0, 1) { foreach ($h in 0, 1) { foreach ($i in 0, 1) {
    $fx = if ($h -eq 1) { Copy-Fx $A } else { Copy-Fx $B }
    if ($e -eq 0) { W (Join-Path $fx.Repo 'c.txt') "changed after the run`n" }
    if ($d -eq 0) { Write-Gates $fx @{ agreementDiff = 'present' } }
    if ($i -eq 0) { Write-Gates $fx @{ irreversible = 'present' } }
    if ($d -eq 0 -and $i -eq 0) { Write-Gates $fx @{ agreementDiff = 'present'; irreversible = 'present' } }
    $r = Invoke-Chk $fx
    $isAuto = ($e -eq 1 -and $d -eq 1 -and $h -eq 1 -and $i -eq 1)
    if ($isAuto) { $autoCount++ }
    $routeOk = if ($isAuto) { Test-Auto $r } else { Test-Human $r }
    $evalOk = ((Get-Kv $r.Out 'COND_EVAL') -eq 'ok') -eq ($e -eq 1)
    $diffOk = ((Get-Kv $r.Out 'COND_DIFF') -eq 'ok') -eq ($d -eq 1)
    $hrOk = ((Get-Kv $r.Out 'COND_HUMAN_REVIEW') -eq 'ok') -eq ($h -eq 1)
    $irrOk = ((Get-Kv $r.Out 'COND_IRREVERSIBLE') -eq 'none') -eq ($i -eq 1)
    if (-not ($routeOk -and $evalOk -and $diffOk -and $hrOk -and $irrOk)) { $ok16 = $false; $detail16 += "e=$e d=$d h=$h i=$i`n$($r.Out)`n" }
} } } }
Check 'four-conditions-16' ($ok16 -and $autoCount -eq 1) $detail16

# --- modes --------------------------------------------------------------------------------------------------
$fx = New-Acc -Intensity $KHigh
$r = Invoke-Chk $fx
Check 'high-reliability-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_MODE') -match 'intensity') $r.Out
$fx = New-Acc -Acceptance 'always-human'
$r = Invoke-Chk $fx
Check 'always-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_MODE') -match 'always-human') $r.Out
$fx = New-Acc -NoContract
$r = Invoke-Chk $fx
Check 'no-contract-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_MODE') -match 'no eval-contract') $r.Out
$fx = Copy-Fx $A
Remove-Item -LiteralPath (Join-Path $fx.Goal 'eval-plan.md') -Force
$r = Invoke-Chk $fx
Check 'missing-plan-human' (Test-Human $r) $r.Out
$fx = New-Acc -Intensity ''
$r = Invoke-Chk $fx
Check 'unconfirmed-intensity-human' (Test-Human $r) $r.Out

# --- evidence -----------------------------------------------------------------------------------------------
$fx = Copy-Fx $A
W (Join-Path $fx.Repo 'a.txt') "changed after the run`n"
$r = Invoke-Chk $fx
Check 'stale-evidence' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'stale') $r.Out

$S = New-Acc -Milestones @('1-one', '2-two') -HumanReview ([ordered]@{ '1-one' = @(); '2-two' = @() })
$r = Invoke-Chk $S
Check 'single-milestone-scope-auto' ((Test-Auto $r) -and (Get-Kv $r.Out 'SCOPE') -eq '2-two') $r.Out
$fx = Copy-Fx $S
$null = Invoke-Eval $fx '1-one'
Write-Gates $fx @{ evidence = @('eval-runs/1-one/1.json'); evidenceHashes = [ordered]@{ 'eval-runs/1-one/1.json' = (Get-FileHashHex (Join-Path $fx.Goal 'eval-runs\1-one\1.json')) } }
$r = Invoke-Chk $fx
Check 'other-checkpoint-evidence' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'does not include the latest run') $r.Out

$fx = Copy-Fx $A
Remove-Item -LiteralPath (Join-Path $fx.Goal 'milestones\2-two\gate-decision.md') -Force
$r = Invoke-Chk $fx
Check 'gate-missing-unknown' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown') $r.Out
$fx = Copy-Fx $A
W (Join-Path $fx.Goal 'milestones\2-two\gate-decision.md') "# gate`n`nverdict: PASS`nagreementDiff: none`nirreversible: none`n"
$r = Invoke-Chk $fx
Check 'gate-unknown' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown') $r.Out
$fx = Copy-Fx $A
W (Join-Path $fx.Goal 'milestones\2-two\gate-decision.md') "# gate`n`nLegend: verdict PASS | REVISE, agreementDiff: none | present, irreversible: none. The result is PASS.`n"
$r = Invoke-Chk $fx
Check 'legend-only-pass' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match 'no json fence') $r.Out

$fx = Copy-Fx $A
Write-Gates $fx @{} @{ '1-one' = @{ verdict = 'REVISE' } }
$r = Invoke-Chk $fx
Check 'gate-revise' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match "verdict is 'REVISE'") $r.Out
$fx = Copy-Fx $A
Remove-Item -LiteralPath (Join-Path $fx.Goal 'milestones\1-one\gate-decision.md') -Force
$r = Invoke-Chk $fx
Check 'gate-all-milestones-in-range' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match '1-one') $r.Out
$fx = Copy-Fx $A
Write-Gates $fx @{ checkpoint = '9-other' }
$r = Invoke-Chk $fx
Check 'gate-checkpoint-mismatch' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match 'checkpoint') $r.Out
$fx = Copy-Fx $A
W (Join-Path $fx.Repo 'b.txt') "implemented again`n"
$null = Invoke-Eval $fx '1-one'
$null = Invoke-Eval $fx '2-two'
$r = Invoke-Chk $fx
Check 'gate-evidence-stale' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'does not include the latest run') $r.Out
Write-Gates $fx
$r = Invoke-Chk $fx
Check 're-evaluated-and-regated-auto' (Test-Auto $r) $r.Out
$fx = Copy-Fx $A
$runFile = Join-Path $fx.Goal 'eval-runs\2-two\1.json'
$rj = (Get-Text $runFile) | ConvertFrom-Json
$rj.at = '2000-01-01T00:00:00+00:00'
W $runFile (($rj | ConvertTo-Json -Depth 12) + "`n")
$r = Invoke-Chk $fx
Check 'evidence-swapped' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'changed after gate') $r.Out
$fx = Copy-Fx $A
$runFile = Join-Path $fx.Goal 'eval-runs\2-two\1.json'
$rj = (Get-Text $runFile) | ConvertFrom-Json
$rj.results = @()
W $runFile (($rj | ConvertTo-Json -Depth 12) + "`n")
Write-Gates $fx
$r = Invoke-Chk $fx
Check 'required-id-missing' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'no result for criterion C1') $r.Out
$fx = Copy-Fx $A
$runFile = Join-Path $fx.Goal 'eval-runs\2-two\1.json'
$rj = (Get-Text $runFile) | ConvertFrom-Json
$rj.fingerprint = ('0' * 64)
W $runFile (($rj | ConvertTo-Json -Depth 12) + "`n")
Write-Gates $fx
$r = Invoke-Chk $fx
Check 'run-fingerprint-forged-is-stale' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'stale') $r.Out
$fx = Copy-Fx $A
Remove-Item -LiteralPath (Join-Path $fx.Goal 'eval-runs\2-two') -Recurse -Force
$r = Invoke-Chk $fx
Check 'no-run-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'no evaluation run') $r.Out

# --- the judgement of the "all automatic checks pass" condition is not the verdict alone --------------------------
$O = New-Acc -Criteria @((Crit 'C1' $true 'exit 0'), (Crit 'C2' $false 'exit 1'))
$run = (Get-Text (Join-Path $O.Goal 'eval-runs\2-two\1.json')) | ConvertFrom-Json
$r = Invoke-Chk $O
Check 'optional-fail-human' ($run.verdict -eq 'pass' -and (Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'criterion C2 did not pass') ("verdict=$($run.verdict)`n" + $r.Out)
$I = New-Acc -Criteria @((Crit 'C1' $true 'exit 0'), (Crit 'C2' $false 'no-such-command-for-acceptance-test'))
$run = (Get-Text (Join-Path $I.Goal 'eval-runs\2-two\1.json')) | ConvertFrom-Json
$r = Invoke-Chk $I
Check 'incomplete-human' ($run.verdict -eq 'incomplete' -and (Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'verdict is .incomplete') ("verdict=$($run.verdict)`n" + $r.Out)
$HF = New-Acc -Holdout 'fail'
$r = Invoke-Chk $HF
Check 'holdout-fail-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'holdout H1 did not pass') $r.Out
$HN = New-Acc -Holdout 'pass' -HoldoutRun $false
$r = Invoke-Chk $HN
Check 'holdout-not-run-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_EVAL') -match 'holdout checks were not run') $r.Out
$HP = New-Acc -Holdout 'pass'
$r = Invoke-Chk $HP
Check 'holdout-pass-auto' (Test-Auto $r) $r.Out
$fx = Copy-Fx $HP
W (Join-Path $fx.Goal 'evaluation\holdout\h1.ps1') "exit 1`n"
$r = Invoke-Chk $fx
Check 'holdout-changed-after-agreement' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'criteria') $r.Out

# --- the agreement ------------------------------------------------------------------------------------------
$fx = Copy-Fx $A
$p = Get-Plan $fx
$p.criteria[0].expect = 'changed expectation'
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'plan-changed-after-agreement' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'criteria' -and (Get-Kv $r.Out 'COND_DIFF') -match 'changed since agreement') $r.Out
$fx = Copy-Fx $A
$p = Get-Plan $fx
$p.stop.minGain = 0.5
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'threshold-lowered' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'stop') $r.Out
$fx = Copy-Fx $A
$p = Get-Plan $fx
$p.acceptance = 'always-human'
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'acceptance-changed-human' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'acceptance') $r.Out
$fx = Copy-Fx $B
$p = Get-Plan $fx
$p.humanReview.'2-two' = @()
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'human-review-removed-after-agreement' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'humanReview' -and (Get-Kv $r.Out 'COND_HUMAN_REVIEW') -match 'differs from the agreement') $r.Out
$fx = Copy-Fx $B
$p = Get-Plan $fx
$p.humanReview = [pscustomobject]@{}
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'human-review-key-removed-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_HUMAN_REVIEW') -ne 'ok') $r.Out
$fx = Copy-Fx $A
$p = Get-Plan $fx
$p.milestones.'2-two'.operations = @('deploy something')
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'operations-changed-human' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'operations' -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^present') $r.Out
$fx = Copy-Fx $A
$p = Get-Plan $fx
$p.environment[0].probe = 'a different probe'
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'environment-changed-human' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'environment') $r.Out
$fx = Copy-Fx $A
$p = Get-Plan $fx
$p.environment[0].status = 'ready'
$p.environment[0].probeRef = 'eval-runs/probe.json'
Save-Plan $fx $p
$r = Invoke-Chk $fx
Check 'ready-update-is-not-a-change' ((Test-Auto $r) -and -not (Get-Kv $r.Out 'HASH_DIFF')) $r.Out
$fx = Copy-Fx $A
$p = Get-Plan $fx
$rev = [ordered]@{}
foreach ($pp in @($p.PSObject.Properties | Sort-Object Name -Descending)) { $rev[$pp.Name] = $pp.Value }
W (Join-Path $fx.Goal 'eval-plan.md') ("# plan`n`n$fence" + "json`n" + (([pscustomobject]$rev) | ConvertTo-Json -Depth 12 -Compress) + "`n$fence`n")
$r = Invoke-Chk $fx
Check 'reformat-and-key-order-do-not-invalidate' (Test-Auto $r) $r.Out
$fx = Copy-Fx $A
Write-Gates $fx @{ agreementVersion = 2 }
$r = Invoke-Chk $fx
Check 'agreement-version-mismatch' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match 'agreementVersion') $r.Out
$fx = Copy-Fx $A
Write-Gates $fx @{ agreementDiff = 'unknown' }
$r = Invoke-Chk $fx
Check 'agreement-diff-unknown-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match "agreementDiff is 'unknown'") $r.Out

# --- irreversible -------------------------------------------------------------------------------------------
$fx = Copy-Fx $A
Write-Gates $fx @{ irreversible = 'present' }
$r = Invoke-Chk $fx
Check 'operations-empty-gate-present-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^present') $r.Out
$fx = Copy-Fx $A
Write-Gates $fx @{ irreversible = 'unknown' }
$r = Invoke-Chk $fx
Check 'gate-irreversible-unknown-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown') $r.Out
$fx = Copy-Fx $A
Remove-Item -LiteralPath (Join-Path $fx.Goal 'milestones\2-two\submission.md') -Force
$r = Invoke-Chk $fx
Check 'irreversible-unknown-when-material-missing' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown' -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match 'operation record') $r.Out
$NB = New-Acc -NoBaseRef
$r = Invoke-Chk $NB
Check 'irreversible-unknown-without-base-ref' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown' -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match 'changed-file list') $r.Out
$fx = Copy-Fx $A
W (Join-Path $fx.Goal 'milestones\2-two\submission.md') "# submission`n`n## $KOps`n`n## next`ntext`n"
$r = Invoke-Chk $fx
Check 'empty-operation-record-section-unknown' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown') $r.Out
# The template section copied as it is (placeholder only), a comment-only section, and a section that says "none".
$tplText = [IO.File]::ReadAllText((Join-Path $root 'skills\r-super-loop-powers\templates\approval-submission.md'), (New-Object System.Text.UTF8Encoding($false)))
$tplOps = [regex]::Match($tplText, '(?ms)^## ' + $KOps + '[^\r\n]*\r?\n.*?(?=^## )').Value
Check 'ops-template-has-section' ($tplOps -ne '' -and $tplOps -match '<' -and $tplOps -notmatch ('(?m)^[-*]?\s*' + (U @(0x306A, 0x3057)) + '\s*$')) 'the template has an operation record section whose default is not "none"'
$fx = Copy-Fx $A
W (Join-Path $fx.Goal 'milestones\2-two\submission.md') ("# submission`n`n" + $tplOps + "`n## next`ntext`n")
$r = Invoke-Chk $fx
Check 'ops-placeholder-only' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown') $r.Out
$fx = Copy-Fx $A
W (Join-Path $fx.Goal 'milestones\2-two\submission.md') "# submission`n`n## $KOps`n<!-- one line comment -->`n<!--`nmulti line`ncomment body`n-->`n- <placeholder>`n`n## next`ntext`n"
$r = Invoke-Chk $fx
Check 'ops-comment-only' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown') $r.Out
$fx = Copy-Fx $A
W (Join-Path $fx.Goal 'milestones\2-two\submission.md') ("# submission`n`n## $KOps`n<!-- c -->`n- " + (U @(0x306A, 0x3057)) + "`n`n## next`ntext`n")
$r = Invoke-Chk $fx
Check 'ops-none-written' (-not ((Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^unknown')) $r.Out
$NH = New-Acc -Operations @('send the report to an external service')
$r = Invoke-Chk $NH
Check 'declared-operations-human' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match '^present' -and (Get-Kv $r.Out 'COND_IRREVERSIBLE') -match 'declares operations') $r.Out
$fx = New-Acc
$p = Get-Plan $fx
Check 'sample-env-needshuman-false' ($p.environment[0].needsHuman -eq $false) 'fixture sanity'

# --- -Snapshot ----------------------------------------------------------------------------------------------
$fx = Copy-Fx $A
$hj = Join-Path $fx.Goal 'agreement\1\hashes.json'
$before = Get-FileHashHex $hj
$h = (Get-Text $hj) | ConvertFrom-Json
Check 'snapshot-files' ((Test-Path (Join-Path $fx.Goal 'agreement\1\goal-frame.md')) -and (Test-Path (Join-Path $fx.Goal 'agreement\1\eval-plan.md')) -and $h.version -eq 1 -and $h.baseRef -match '^[0-9a-f]{40}$' -and $h.criteria -match '^[0-9a-f]{64}$' -and $h.humanReview -match '^[0-9a-f]{64}$' -and $h.acceptance -match '^[0-9a-f]{64}$' -and $h.stop -match '^[0-9a-f]{64}$' -and $h.operations -match '^[0-9a-f]{64}$' -and $h.environment -match '^[0-9a-f]{64}$' -and $h.mock -match '^[0-9a-f]{64}$' -and $h.scope -match '^[0-9a-f]{64}$') ($h | ConvertTo-Json)
W (Join-Path $fx.Goal 'goal-frame.md') "## criteria`n1. changed`n"
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '1')
Check 'snapshot-overwrite-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-FileHashHex $hj) -eq $before -and (Get-Text (Join-Path $fx.Goal 'agreement\1\goal-frame.md')) -notmatch 'changed') $r.Out
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '2')
Check 'snapshot-v2-needs-approval' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-Kv $r.Out 'REASON') -match 'approval' -and -not (Test-Path (Join-Path $fx.Goal 'agreement\2'))) $r.Out
W (Join-Path $fx.Goal 'decisions.md') ("# decisions`n`n$fence" + "json`n" + '{"agreementApproval":[{"version":2,"approvedBy":"ai","ref":"x"}]}' + "`n$fence`n")
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '2')
Check 'snapshot-v2-ai-approval-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED') $r.Out
W (Join-Path $fx.Goal 'decisions.md') ("# decisions`n`n$fence" + "json`n" + '{"agreementApproval":[{"version":3,"approvedBy":"human","ref":"x"}]}' + "`n$fence`n")
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '2')
Check 'snapshot-v2-other-version-approval-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED') $r.Out
W (Join-Path $fx.Goal 'decisions.md') ("# decisions`n`n$fence" + "json`n" + '{"agreementApproval":[{"version":2,"approvedBy":"human","ref":""}]}' + "`n$fence`n")
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '2')
Check 'snapshot-v2-empty-ref-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED') $r.Out
W (Join-Path $fx.Goal 'decisions.md') ("# decisions`n`n$fence" + "json`n" + '{"agreementApproval":[{"version":4,"approvedBy":"human","ref":"hearing-log round 12"}]}' + "`n$fence`n")
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '4')
Check 'snapshot-version-gap-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and -not (Test-Path (Join-Path $fx.Goal 'agreement\4'))) $r.Out
W (Join-Path $fx.Goal 'decisions.md') ("# decisions`n`n$fence" + "json`n" + '{"agreementApproval":[{"version":2,"approvedBy":"human","ref":"hearing-log round 12"}]}' + "`n$fence`n")
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '2')
Check 'snapshot-v2-with-human-approval' ($r.Code -eq 0 -and (Get-Kv $r.Out 'STATUS') -eq 'OK' -and (Test-Path (Join-Path $fx.Goal 'agreement\2\hashes.json')) -and (Get-Text (Join-Path $fx.Goal 'agreement\2\goal-frame.md')) -match 'changed') $r.Out
$r = Invoke-Chk $fx
Check 'new-version-needs-new-gate-version' ((Test-Human $r) -and (Get-Kv $r.Out 'COND_DIFF') -match 'agreementVersion' -and (Get-Kv $r.Out 'AGREEMENT_VERSION') -eq '2') $r.Out
Write-Gates $fx @{ agreementVersion = 2 }
$r = Invoke-Chk $fx
Check 'regated-on-new-version-auto' (Test-Auto $r) $r.Out
$fx = New-Acc -NoContract
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '1')
Check 'snapshot-no-contract-skipped' ($r.Code -eq 0 -and (Get-Kv $r.Out 'SKIPPED') -match 'no eval-contract' -and -not (Test-Path (Join-Path $fx.Goal 'agreement'))) $r.Out
$fx = Copy-Fx $A
Remove-Item -LiteralPath (Join-Path $fx.Goal 'agreement') -Recurse -Force
$p = Get-Plan $fx
$p.assumptions = @()
Save-Plan $fx $p
$r = Invoke-Acc $fx @('-Snapshot', '-Version', '1')
Check 'snapshot-incomplete-plan-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and -not (Test-Path (Join-Path $fx.Goal 'agreement\1'))) $r.Out
$r = Invoke-Acc $fx @('-Check')
Check 'check-needs-checkpoint' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'FAILED') $r.Out

# --- mock artifacts are part of the agreement ---------------------------------------------------------------
$fx = New-Acc
$mockFile = Join-Path $fx.Repo 'mock.txt'
W $mockFile "mock v1`n"
$p = Get-Plan $fx
$p.mock = [pscustomobject]@{ status = 'required'; target = 'report'; artifacts = @('mock.txt'); confirmedRef = 'hearing-log round 3'; reason = '' }
Save-Plan $fx $p
$fx2 = Copy-Fx $fx
Remove-Item -LiteralPath (Join-Path $fx2.Goal 'agreement') -Recurse -Force
$r = Invoke-Acc $fx2 @('-Snapshot', '-Version', '1')
Check 'snapshot-copies-mock' ($r.Code -eq 0 -and (Test-Path (Join-Path $fx2.Goal 'agreement\1\mock\1-mock.txt'))) $r.Out
$fx3 = Copy-Fx $fx
Remove-Item -LiteralPath (Join-Path $fx3.Goal 'agreement') -Recurse -Force
$p = Get-Plan $fx3
$p.mock = [pscustomobject]@{ status = 'required'; target = 'report'; artifacts = @([pscustomobject]@{ path = 'mock.txt'; sha256 = (Get-FileHashHex (Join-Path $fx3.Repo 'mock.txt')) }); confirmedRef = 'hearing-log round 3'; reason = '' }
Save-Plan $fx3 $p
$r = Invoke-Acc $fx3 @('-Snapshot', '-Version', '1')
$h3 = (Get-Text (Join-Path $fx3.Goal 'agreement\1\hashes.json')) | ConvertFrom-Json
Check 'snapshot-copies-mock-object-form' ($r.Code -eq 0 -and (Test-Path (Join-Path $fx3.Goal 'agreement\1\mock\1-mock.txt')) -and (@($h3.files) -contains 'mock/1-mock.txt') -and $h3.mock -match '^[0-9a-f]{64}$') $r.Out
$fx4 = Copy-Fx $fx3
Remove-Item -LiteralPath (Join-Path $fx4.Goal 'agreement') -Recurse -Force
Remove-Item -LiteralPath (Join-Path $fx4.Repo 'mock.txt') -Force
$r = Invoke-Acc $fx4 @('-Snapshot', '-Version', '1')
Check 'snapshot-missing-mock-fails' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'FAILED' -and (Get-Kv $r.Out 'REASON') -match 'mock\.txt' -and -not (Test-Path (Join-Path $fx4.Goal 'agreement\1'))) $r.Out
W (Join-Path $fx2.Repo 'mock.txt') "mock v2`n"
$r = Invoke-Chk $fx2
Check 'mock-changed-after-agreement' ((Test-Human $r) -and (Get-Kv $r.Out 'HASH_DIFF') -match 'mock') $r.Out

# --- -RecordAuto and -VerifyAccept --------------------------------------------------------------------------
$fx = Copy-Fx $B
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-RecordAuto')
Check 'record-auto-refused-on-human' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and -not (Test-Path (Join-Path $fx.Goal 'milestones\2-two\acceptance.md'))) $r.Out
$fx = Copy-Fx $A
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-RecordAuto')
$ap = Join-Path $fx.Goal 'milestones\2-two\acceptance.md'
$rec = Read-EvalAcceptanceRecord $fx.Goal '2-two'
Check 'record-auto-writes-accept' ($r.Code -eq 0 -and (Test-Path $ap) -and $rec.Valid -and $rec.Mode -eq 'conditional-auto' -and $rec.Object.decision -eq 'ACCEPT' -and $rec.Object.checkpoint -eq '2-two' -and (@($rec.Object.scope) -join ',') -eq '1-one,2-two' -and $rec.Object.agreementVersion -eq 1 -and @($rec.Object.evidence).Count -eq 2 -and $rec.Object.gate.'2-two'.verdict -eq 'PASS' -and $rec.Object.at) ($r.Out + (Get-Text $ap))
Check 'record-auto-text-has-accept' ((Get-Text $ap) -match '(?m)^ACCEPT \(conditional-auto\)') (Get-Text $ap)
$h1 = Get-FileHashHex $ap
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-RecordAuto')
Check 'record-auto-replace-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-FileHashHex $ap) -eq $h1) $r.Out
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'verify-accept-valid' ($r.Code -eq 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'valid' -and (Get-Kv $r.Out 'ACCEPT_MODE') -eq 'conditional-auto') $r.Out
W (Join-Path $fx.Repo 'c.txt') "changed after the record`n"
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'verify-accept-invalid-after-change' ($r.Code -ne 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'invalid') $r.Out
$fx = Copy-Fx $A
Write-Gates $fx @{ irreversible = 'present' }
$ap = Join-Path $fx.Goal 'milestones\2-two\acceptance.md'
$fake = [ordered]@{ decision = 'ACCEPT'; mode = 'conditional-auto'; checkpoint = '2-two'; scope = @('1-one', '2-two'); agreementVersion = 1; evidence = @('x'); evidenceHashes = [ordered]@{ x = 'y' }; gate = [ordered]@{}; at = '2026-12-11' }
W $ap ("# acceptance`nACCEPT`n`n$fence" + "json`n" + ($fake | ConvertTo-Json -Depth 5) + "`n$fence`n")
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'hand-written-conditional-auto-invalid' ($r.Code -ne 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'invalid') $r.Out
$fx = Copy-Fx $A
$ap = Join-Path $fx.Goal 'milestones\2-two\acceptance.md'
W $ap "# acceptance`n`nACCEPT`n`nresult: ACCEPT (legend: ACCEPT | REJECT)`n"
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'accept-legend-only-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'invalid') $r.Out
$hum = [ordered]@{ decision = 'ACCEPT'; mode = 'human'; checkpoint = '2-two'; scope = @('1-one', '2-two'); agreementVersion = 1; evidence = @(); gate = [ordered]@{}; requestIds = @('R1'); findings = @(); answerRef = 'hearing-log round 20'; at = '2026-12-11' }
W $ap ("# acceptance`n`nACCEPT`n`n$fence" + "json`n" + ($hum | ConvertTo-Json -Depth 5) + "`n$fence`n")
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'human-accept-valid' ($r.Code -eq 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'valid' -and (Get-Kv $r.Out 'ACCEPT_MODE') -eq 'human') $r.Out
$hum.answerRef = ''
W $ap ("# acceptance`n`nACCEPT`n`n$fence" + "json`n" + ($hum | ConvertTo-Json -Depth 5) + "`n$fence`n")
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'human-accept-needs-answer-ref' ($r.Code -ne 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'invalid' -and $r.Out -match 'answerRef') $r.Out
$hum.answerRef = 'x'; $hum.decision = 'REJECT'
W $ap ("# acceptance`n`nACCEPT`n`n$fence" + "json`n" + ($hum | ConvertTo-Json -Depth 5) + "`n$fence`n")
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'reject-record-is-not-accept' ($r.Code -ne 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'invalid') $r.Out
Remove-Item -LiteralPath $ap -Force
$r = Invoke-Acc $fx @('-Checkpoint', $fx.Cp, '-VerifyAccept')
Check 'verify-accept-missing-file' ($r.Code -ne 0 -and (Get-Kv $r.Out 'ACCEPT_RECORD') -eq 'invalid') $r.Out

# --- post report check --------------------------------------------------------------------------------------
$kw1 = U @(0x4E8B, 0x5F8C, 0x5831, 0x544A); $kw2 = U @(0x78BA, 0x5B9A, 0x3057, 0x305F, 0x5185, 0x5BB9); $kw3 = U @(0x78BA, 0x8A8D, 0x7D50, 0x679C); $kw4 = U @(0x623B, 0x3057, 0x65B9)
Check 'post-report-ok' (Test-EvalPostReport "# report`n`n## $kw1`n- ${kw2}: x`n- AI ${kw3}: y`n- ${kw4}: git revert abc`n`n## other`n") 'complete post report'
Check 'post-report-missing-section' (-not (Test-EvalPostReport "# report`n`n## other`n- ${kw2}: x ${kw3} ${kw4} git revert`n")) 'the words outside the section do not count'
Check 'post-report-missing-revert' (-not (Test-EvalPostReport "# report`n`n## $kw1`n- ${kw2}: x`n- ${kw3}: y`n- ${kw4}: none`n")) 'git revert is needed'
Check 'post-report-missing-word' (-not (Test-EvalPostReport "# report`n`n## $kw1`n- ${kw2}: x`n- ${kw4}: git revert abc`n")) 'the AI check results are needed'

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

#Requires -Version 5.1
# Tests for bin/eval-run.ps1 and the M2 helpers of bin/eval-common.ps1 (fingerprint, stop verdict, history, holdout).
# The subject is a throw-away git repository in the temp dir with small PowerShell commands. Timeout subjects are
# 1 to 3 seconds. No real model or external service is called. ASCII only.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$bin = Join-Path $root 'skills\r-super-loop-powers\bin'
$script = Join-Path $bin 'eval-run.ps1'
$planScript = Join-Path $bin 'eval-plan.ps1'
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
. (Join-Path $bin 'eval-common.ps1')
$NoRecord = -join ([char]0x8A18, [char]0x9332, [char]0x306A, [char]0x3057)

$tplText = [IO.File]::ReadAllText($template, $utf8)
$sampleJson = [regex]::Match($tplText, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$').Groups[1].Value
$M = '1-count-lines'
$t = Join-Path ([IO.Path]::GetTempPath()) ('evr-' + [guid]::NewGuid().ToString('N'))
$script:n = 0

function Crit([string]$Id, [bool]$Required, [string]$Cmd, [string]$Expect = 'exit0', [int]$Timeout = 60) {
    return [pscustomobject]@{ id = $Id; frameCriterion = '1'; required = $Required; command = $Cmd; expect = $Expect; timeoutSec = $Timeout }
}
function Save-Plan([string]$Goal, $Plan) {
    W (Join-Path $Goal 'eval-plan.md') ("# plan`n`n$fence" + "json`n" + ($Plan | ConvertTo-Json -Depth 12) + "`n$fence`n")
}
function Get-Plan([string]$Goal) {
    $txt = [IO.File]::ReadAllText((Join-Path $Goal 'eval-plan.md'), $utf8)
    return ([regex]::Match($txt, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$').Groups[1].Value | ConvertFrom-Json)
}
# A repo with one commit and a goal folder (eval-contract: 1 and an evaluation plan with the given criteria).
function New-Fixture($Criteria, $Stop = $null, [scriptblock]$Tweak = $null, [switch]$NoContract) {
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
    $st = "# state - g1`n- phase: milestone-implementation`n- milestone: $M`n"
    if (-not $NoContract) { $st += "- eval-contract: 1`n" }
    W (Join-Path $goal 'state.md') ($st + "- updated: 2026-12-11 10:00`n")
    $plan = $sampleJson | ConvertFrom-Json
    $plan.criteria = @($Criteria)
    $plan.milestones.$M.criteria = @($Criteria | ForEach-Object { $_.id })
    if ($Stop) { $plan.stop = $Stop }
    if ($Tweak) { & $Tweak $plan }
    Save-Plan $goal $plan
    return @{ Repo = $repo; Goal = $goal }
}
function Invoke-Run($Fx, [string[]]$Extra = @()) {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script -GoalDir $Fx.Goal -WorkDir $Fx.Repo -Milestone $M @Extra 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
function Get-Kv([string]$Out, [string]$Key) {
    $m = [regex]::Match($Out, '(?m)^' + [regex]::Escape($Key) + ': (.*?)\r?$')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}
function Get-Json([string]$Path) { return ([IO.File]::ReadAllText($Path, $utf8) | ConvertFrom-Json) }
function Get-RunDir($Fx) { return (Join-Path $Fx.Goal "eval-runs\$M") }
function Get-RunFiles($Fx) {
    $d = Get-RunDir $Fx
    if (-not (Test-Path -LiteralPath $d)) { return @() }
    return @(Get-ChildItem -LiteralPath $d -File -Filter '*.json' | Where-Object { $_.BaseName -match '^\d+$' } | Sort-Object { [int]$_.BaseName })
}
function Get-CheckFiles($Fx) {
    $d = Join-Path (Get-RunDir $Fx) 'checks'
    if (-not (Test-Path -LiteralPath $d)) { return @() }
    return @(Get-ChildItem -LiteralPath $d -File -Filter '*.json')
}
function Touch-Artifact($Fx, [string]$Name) { W (Join-Path $Fx.Repo $Name) ("x " + [guid]::NewGuid().ToString('N') + "`n") }

# --- pure functions: Get-StopVerdict -----------------------------------------------------------------
function RunRec([double]$Score, [int]$ReqPassed = 0, [int]$ReqTotal = 1, [int]$Inc = 0) {
    return [pscustomobject]@{ score = $Score; requiredPassed = $ReqPassed; requiredTotal = $ReqTotal; incompleteCount = $Inc }
}
$stop = [pscustomobject]@{ minGain = 1; plateauRuns = 2; maxTrials = 3 }
Check 'verdict-first-run-continue' ((Get-StopVerdict @((RunRec 50)) $stop) -eq 'continue') 'first run has no stagnation'
Check 'verdict-pass' ((Get-StopVerdict @((RunRec 50), (RunRec 100 1 1)) $stop) -eq 'pass') 'all required passed'
Check 'verdict-plateau-75-75.5-75.8' ((Get-StopVerdict @((RunRec 75), (RunRec 75.5), (RunRec 75.8)) $stop) -eq 'plateau') '75 -> 75.5 -> 75.8 is a plateau'
Check 'verdict-plateau-before-max-trials' ((Get-StopVerdict @((RunRec 50), (RunRec 50), (RunRec 50)) $stop) -eq 'plateau') 'plateau wins over max-trials'
Check 'verdict-worse-is-stagnation' ((Get-StopVerdict @((RunRec 80), (RunRec 70), (RunRec 60)) $stop) -eq 'plateau') 'a worse score is stagnation too'
Check 'verdict-one-stagnation-continues' ((Get-StopVerdict @((RunRec 50), (RunRec 50)) $stop) -eq 'continue') 'one stagnation is not a plateau'
Check 'verdict-improvement-resets' ((Get-StopVerdict @((RunRec 50), (RunRec 50), (RunRec 70)) ([pscustomobject]@{ minGain = 1; plateauRuns = 2; maxTrials = 9 })) -eq 'continue') 'a real gain resets the count'
Check 'verdict-max-trials' ((Get-StopVerdict @((RunRec 10), (RunRec 40), (RunRec 70)) $stop) -eq 'max-trials') 'three trials, still improving'
Check 'verdict-incomplete-beats-pass' ((Get-StopVerdict @((RunRec 50), (RunRec 100 1 1 1)) $stop) -eq 'incomplete') 'an optional timeout must not become pass'
Check 'verdict-incomplete-not-a-trial' ((Get-StopVerdict @((RunRec 10), (RunRec 0 0 1 1), (RunRec 40)) $stop) -eq 'continue') 'incomplete runs are not trials'
Check 'verdict-defaults' ((Get-StopVerdict @((RunRec 10), (RunRec 40), (RunRec 70)) $null) -eq 'max-trials') 'defaults minGain 1 / plateauRuns 2 / maxTrials 3'
Check 'verdict-empty-incomplete' ((Get-StopVerdict @() $stop) -eq 'incomplete') 'no history'

# --- fingerprint -------------------------------------------------------------------------------------
$fp = New-Fixture @((Crit 'C1' $true 'exit 0'))
$fp0 = Get-ArtifactFingerprint $fp.Repo
Check 'fingerprint-stable' ($fp0 -eq (Get-ArtifactFingerprint $fp.Repo) -and $fp0 -match '^[0-9a-f]{64}$') $fp0
W (Join-Path $fp.Repo 'new.txt') "new`n"
$fp1 = Get-ArtifactFingerprint $fp.Repo
Check 'fingerprint-sees-untracked' ($fp1 -ne $fp0) 'an untracked file must change the fingerprint'
Remove-Item -LiteralPath (Join-Path $fp.Repo 'new.txt') -Force
Check 'fingerprint-back-after-removal' ((Get-ArtifactFingerprint $fp.Repo) -eq $fp0) 'removing the untracked file restores it'
W (Join-Path $fp.Repo 'a.txt') "changed`n"
$fp2 = Get-ArtifactFingerprint $fp.Repo
Check 'fingerprint-sees-modified' ($fp2 -ne $fp0) 'a modified tracked file'
git -C $fp.Repo add -A 2>$null
git -C $fp.Repo commit -q -m content 2>$null
Check 'fingerprint-commit-only-same' ((Get-ArtifactFingerprint $fp.Repo) -eq $fp2) 'committing the same content keeps the fingerprint (HEAD is not part of it)'
git -C $fp.Repo commit -q --allow-empty -m empty 2>$null
Check 'fingerprint-empty-commit-same' ((Get-ArtifactFingerprint $fp.Repo) -eq $fp2) 'an empty commit keeps the fingerprint'
Remove-Item -LiteralPath (Join-Path $fp.Repo 'a.txt') -Force
Check 'fingerprint-sees-deletion' ((Get-ArtifactFingerprint $fp.Repo) -ne $fp2) 'a deleted tracked file'
git -C $fp.Repo checkout -- a.txt 2>$null
Check 'fingerprint-restored' ((Get-ArtifactFingerprint $fp.Repo) -eq $fp2) 'restoring the file restores it'
W (Join-Path $fp.Goal 'milestones\x\gate-decision.md') "PASS`n"
W (Join-Path $fp.Goal 'eval-runs\x\1.json') "{}`n"
Check 'fingerprint-ignores-goal-records' ((Get-ArtifactFingerprint $fp.Repo) -eq $fp2) 'docs/r-super-loop-powers is not the artifact'
$odd = 'f ' + [char]0x65E5 + [char]0x672C + ' name.txt'
W (Join-Path $fp.Repo $odd) "odd`n"
$fpOdd = ''
try { $fpOdd = Get-ArtifactFingerprint $fp.Repo } catch { $fpOdd = 'ERR ' + $_.Exception.Message }
Check 'fingerprint-nonascii-and-space-path' ($fpOdd -match '^[0-9a-f]{64}$' -and $fpOdd -ne $fp2) $fpOdd
$notRepo = Join-Path $t 'plain'
New-Item -ItemType Directory -Path $notRepo -Force | Out-Null
$threw = $false
try { $null = Get-ArtifactFingerprint $notRepo } catch { $threw = $true }
Check 'fingerprint-failure-throws' $threw 'a non-git dir must not produce an empty fingerprint'

# --- all-pass ----------------------------------------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0'), (Crit 'C2' $false 'Write-Output hello-world' 'hello'))
$r = Invoke-Run $f
Check 'all-pass' ($r.Code -eq 0 -and (Get-Kv $r.Out 'STATUS') -eq 'OK' -and (Get-Kv $r.Out 'SCORE') -eq '100' -and (Get-Kv $r.Out 'VERDICT') -eq 'pass' -and (Get-Kv $r.Out 'REQUIRED') -eq '1/1' -and (Get-Kv $r.Out 'TRIAL') -eq '1') $r.Out
$rf = @(Get-RunFiles $f)
$rec = $null
if ($rf.Count -eq 1) { $rec = Get-Json $rf[0].FullName }
Check 'run-record-shape' ($null -ne $rec -and $rec.run -eq 1 -and $rec.verdict -eq 'pass' -and $rec.counted -eq $true -and $rec.fingerprint -match '^[0-9a-f]{64}$' -and $rec.criteriaHash -match '^[0-9a-f]{64}$' -and $rec.results.Count -eq 2 -and $rec.requiredPassed -eq 1 -and $rec.requiredTotal -eq 1 -and $rec.optionalFailed -eq 0 -and $rec.incompleteCount -eq 0) ($rf.Count)
Check 'run-record-results-fields' ($null -ne $rec -and $rec.results[0].id -eq 'C1' -and $rec.results[0].required -eq $true -and $rec.results[0].passed -eq $true -and $rec.results[0].status -eq 'passed' -and $rec.results[0].exit -eq 0 -and $rec.results[1].required -eq $false) ''
$outPath = ''
if ($null -ne $rec) { $outPath = Join-Path $f.Goal ($rec.results[1].outputPath -replace '/', '\') }
Check 'output-saved' ($outPath -and (Test-Path -LiteralPath $outPath) -and ([IO.File]::ReadAllText($outPath, $utf8) -match 'hello-world')) $outPath
Check 'stdout-ascii' (($r.Out -replace '[\x00-\x7F]', '') -eq '') 'stdout must stay ASCII'

# --- expect is a substring, not a regex --------------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'Write-Output abc' 'a.c'))
$r = Invoke-Run $f
Check 'expect-not-regex' ($r.Code -ne 0 -and (Get-Kv $r.Out 'VERDICT') -eq 'continue' -and (Get-Kv $r.Out 'SCORE') -eq '0') $r.Out

# --- required failure is not averaged away -----------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 1'), (Crit 'C2' $false 'exit 0'), (Crit 'C3' $false 'exit 0'), (Crit 'C4' $false 'exit 0'))
$r = Invoke-Run $f
Check 'required-fail-not-averaged' ($r.Code -ne 0 -and (Get-Kv $r.Out 'SCORE') -eq '75' -and (Get-Kv $r.Out 'VERDICT') -eq 'continue' -and (Get-Kv $r.Out 'REQUIRED') -eq '0/1' -and (Get-Kv $r.Out 'STATUS') -eq 'FAILED') $r.Out

# --- optional failure can still be pass (the verdict does not say it) --------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0'), (Crit 'C2' $false 'exit 1'))
$r = Invoke-Run $f
$rec = Get-Json (@(Get-RunFiles $f))[0].FullName
Check 'optional-fail-still-pass' ($r.Code -eq 0 -and (Get-Kv $r.Out 'VERDICT') -eq 'pass' -and (Get-Kv $r.Out 'SCORE') -eq '50' -and $rec.optionalFailed -eq 1 -and $rec.requiredPassed -eq 1 -and $rec.results[1].status -eq 'failed' -and $rec.results[1].passed -eq $false) $r.Out

# --- timeout / unrunnable are incomplete, never a zero score ----------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0'), (Crit 'C2' $false 'Start-Sleep -Seconds 30' 'exit0' 1))
$sw = [Diagnostics.Stopwatch]::StartNew()
$r = Invoke-Run $f
$sw.Stop()
$rec = Get-Json (@(Get-RunFiles $f))[0].FullName
Check 'timeout-incomplete' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'INCOMPLETE' -and (Get-Kv $r.Out 'VERDICT') -eq 'incomplete' -and (Get-Kv $r.Out 'SCORE') -eq $NoRecord -and $rec.results[1].status -eq 'timeout' -and $rec.incompleteCount -eq 1 -and $null -eq $rec.score -and $sw.Elapsed.TotalSeconds -lt 25) ($r.Out + ' elapsed=' + $sw.Elapsed.TotalSeconds)
Check 'timeout-not-a-trial' ((Get-Kv $r.Out 'TRIAL') -eq '0') $r.Out

$f = New-Fixture @((Crit 'C1' $true 'no-such-program-xyzzy --version'))
$r = Invoke-Run $f
$rec = Get-Json (@(Get-RunFiles $f))[0].FullName
Check 'missing-command-incomplete' ($r.Code -ne 0 -and (Get-Kv $r.Out 'VERDICT') -eq 'incomplete' -and (Get-Kv $r.Out 'SCORE') -eq $NoRecord -and $rec.results[0].status -eq 'error') $r.Out

# --- the whole run has a budget ----------------------------------------------------------------------
# 6 s, not 2: an item needs >= 1 s left to start, and the start-up before the first item can take seconds when all tests run at once (macOS CI)
$f = New-Fixture @((Crit 'C1' $true 'Start-Sleep -Seconds 30' 'exit0' 600), (Crit 'C2' $false 'exit 0'))
$sw = [Diagnostics.Stopwatch]::StartNew()
$r = Invoke-Run $f @('-BudgetSec', '6')
$sw.Stop()
$rec = Get-Json (@(Get-RunFiles $f))[0].FullName
Check 'budget-exhausted-not-run' ((Get-Kv $r.Out 'VERDICT') -eq 'incomplete' -and $rec.results[0].status -eq 'timeout' -and $rec.results[1].status -eq 'not-run' -and $rec.results[1].reason -eq 'budget-exhausted' -and $sw.Elapsed.TotalSeconds -lt 25) ($r.Out + ' elapsed=' + $sw.Elapsed.TotalSeconds)

# --- the artifact changing during the evaluation -----------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'Set-Content -LiteralPath made-by-eval.txt -Value x'))
$r = Invoke-Run $f
Check 'artifact-changed-during-eval-incomplete' ((Get-Kv $r.Out 'VERDICT') -eq 'incomplete' -and $r.Out -match 'artifact-changed-during-eval' -and (Get-Kv $r.Out 'SCORE') -eq $NoRecord) $r.Out

# --- not a git work tree: no empty fingerprint -------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0'))
$out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script -GoalDir $f.Goal -WorkDir $notRepo -Milestone $M 2>&1 | Out-String
Check 'fingerprint-unavailable-incomplete' ($LASTEXITCODE -ne 0 -and (Get-Kv $out 'STATUS') -eq 'INCOMPLETE' -and $out -match 'fingerprint-unavailable' -and @(Get-RunFiles $f).Count -eq 0) $out

# --- no contract: skipped ----------------------------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0')) -NoContract
$r = Invoke-Run $f
Check 'no-contract-skipped' ($r.Code -eq 0 -and $r.Out -match '(?m)^SKIPPED: no eval-contract' -and @(Get-RunFiles $f).Count -eq 0) $r.Out

# --- no criteria: no number --------------------------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0')) $null { param($p) $p.milestones.$M.criteria = @() }
$r = Invoke-Run $f
Check 'no-criteria-no-score' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -in @('FAILED', 'INCOMPLETE') -and (Get-Kv $r.Out 'SCORE') -eq $NoRecord -and @(Get-RunFiles $f).Count -eq 0) $r.Out

# --- needs-human: never run --------------------------------------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'Set-Content -LiteralPath ran.txt -Value x')) $null { param($p) $p.environment[0].needsHuman = $true; $p.environment[0].probe = 'Set-Content -LiteralPath probed.txt -Value x' }
$r = Invoke-Run $f
$rec = $null
if (@(Get-RunFiles $f).Count -eq 1) { $rec = Get-Json (@(Get-RunFiles $f))[0].FullName }
Check 'needs-human-not-run' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'INCOMPLETE' -and $r.Out -match 'needs-human' -and -not (Test-Path -LiteralPath (Join-Path $f.Repo 'ran.txt')) -and $null -ne $rec -and $rec.results[0].status -eq 'not-run' -and $rec.results[0].reason -eq 'needs-human' -and $rec.verdict -eq 'incomplete') $r.Out
$r = Invoke-Run $f @('-Probe')
Check 'needs-human-probe-not-run' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'INCOMPLETE' -and $r.Out -match 'needs-human' -and -not (Test-Path -LiteralPath (Join-Path $f.Repo 'probed.txt'))) $r.Out

# --- same fingerprint: not counted, nothing overwritten ----------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 1'), (Crit 'C2' $false 'exit 0'))
$r1 = Invoke-Run $f
$file1 = (@(Get-RunFiles $f))[0].FullName
$hash1 = Get-FileHashHex $file1
$r2 = Invoke-Run $f
Check 'same-fingerprint-not-counted' ((Get-Kv $r1.Out 'TRIAL') -eq '1' -and (Get-Kv $r2.Out 'TRIAL') -eq '1' -and @(Get-RunFiles $f).Count -eq 1 -and @(Get-CheckFiles $f).Count -eq 1 -and (Get-FileHashHex $file1) -eq $hash1 -and (Get-Kv $r2.Out 'RECHECK') -match '^true') ($r1.Out + $r2.Out)
$chk = Get-Json (@(Get-CheckFiles $f))[0].FullName
Check 'recheck-record-same-run-uncounted' ($chk.run -eq 1 -and $chk.counted -eq $false -and $chk.kind -eq 'check' -and $chk.results.Count -eq 2) ''
# after the outputs were saved and after a gate decision was saved
W (Join-Path $f.Goal "milestones\$M\gate-decision.md") "# gate`n"
W (Join-Path $f.Goal "milestones\$M\gate-decision-1.md") "# gate`n"
W (Join-Path $f.Goal 'call-log.md') "log`n"
$r3 = Invoke-Run $f
Check 'same-fingerprint-after-gate-saved' ((Get-Kv $r3.Out 'TRIAL') -eq '1' -and @(Get-RunFiles $f).Count -eq 1 -and (Get-FileHashHex $file1) -eq $hash1 -and @(Get-CheckFiles $f).Count -eq 2) $r3.Out
$r4 = Invoke-Run $f
$r5 = Invoke-Run $f
Check 'rechecks-never-plateau' ((Get-Kv $r5.Out 'VERDICT') -eq 'continue' -and (Get-Kv $r5.Out 'TRIAL') -eq '1' -and @(Get-RunFiles $f).Count -eq 1 -and @(Get-CheckFiles $f).Count -eq 4) ($r4.Out + $r5.Out)

# --- restart keeps the count / a changed artifact is the next trial ----------------------------------
Touch-Artifact $f 'work1.txt'
$r6 = Invoke-Run $f
Check 'restart-keeps-count' ((Get-Kv $r6.Out 'TRIAL') -eq '2' -and @(Get-RunFiles $f).Count -eq 2 -and (Get-Kv $r6.Out 'RUN_FILE') -match '2\.json$' -and (Get-FileHashHex $file1) -eq $hash1) $r6.Out

# --- plateau (CLI): same score three times -----------------------------------------------------------
Touch-Artifact $f 'work2.txt'
$r7 = Invoke-Run $f
Check 'plateau' ((Get-Kv $r7.Out 'VERDICT') -eq 'plateau' -and (Get-Kv $r7.Out 'TRIAL') -eq '3' -and $r7.Code -ne 0) $r7.Out
$stopRun = Get-Json (Join-Path (Get-RunDir $f) '3.json')

# --- a stop is not undone by a recheck, and needs a decision to resume ------------------------------
$r = Invoke-Run $f
Check 'recheck-keeps-stop' ((Get-Kv $r.Out 'VERDICT') -eq 'plateau' -and (Get-Kv $r.Out 'TRIAL') -eq '3' -and @(Get-RunFiles $f).Count -eq 3) $r.Out
Touch-Artifact $f 'work3.txt'
$r = Invoke-Run $f
Check 'stopped-needs-decision-refused' ($r.Code -ne 0 -and (Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-Kv $r.Out 'STOPPED_RUN') -eq '3' -and (Get-Kv $r.Out 'STOP_REASON') -eq 'plateau' -and @(Get-RunFiles $f).Count -eq 3) $r.Out
$hash = $stopRun.criteriaHash
function Write-Decisions($Goal, [string]$Json) { W (Join-Path $Goal 'decisions.md') ("# decisions`n`nB-4 note`n`n$fence" + "json`n$Json`n$fence`n") }
Write-Decisions $f.Goal ('{"evalResume":[{"milestone":"' + $M + '","run":2,"reason":"plateau","criteriaHash":"' + $hash + '","decisionRef":"B-4 #1"}]}')
$r = Invoke-Run $f
Check 'resume-wrong-run-refused' ((Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and @(Get-RunFiles $f).Count -eq 3) $r.Out
Write-Decisions $f.Goal ('{"evalResume":[{"milestone":"' + $M + '","run":3,"reason":"plateau","criteriaHash":"' + $hash + '","decisionRef":""}]}')
$r = Invoke-Run $f
Check 'resume-without-decision-ref-refused' ((Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and @(Get-RunFiles $f).Count -eq 3) $r.Out
Write-Decisions $f.Goal ('{"evalResume":[{"milestone":"' + $M + '","run":3,"reason":"plateau","criteriaHash":"' + $hash + '","decisionRef":"B-4 #2"}]}')
$r = Invoke-Run $f
$rec4 = $null
if (Test-Path -LiteralPath (Join-Path (Get-RunDir $f) '4.json')) { $rec4 = Get-Json (Join-Path (Get-RunDir $f) '4.json') }
Check 'resume-with-decision-keeps-count' ($null -ne $rec4 -and (Get-Kv $r.Out 'TRIAL') -eq '4' -and $rec4.resumedFrom.run -eq 3 -and $rec4.resumedFrom.reason -eq 'plateau') $r.Out
Touch-Artifact $f 'work4.txt'
$r = Invoke-Run $f
Check 'resume-is-used-once' ((Get-Kv $r.Out 'STATUS') -eq 'REFUSED' -and (Get-Kv $r.Out 'STOPPED_RUN') -eq '4' -and @(Get-RunFiles $f).Count -eq 4) $r.Out

# --- criteria change: a new series that says where the old one ended ---------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 1'), (Crit 'C2' $false 'exit 0'))
$a = Invoke-Run $f
Touch-Artifact $f 'w1.txt'
$b = Invoke-Run $f
$hashOld = (Get-Json (Join-Path (Get-RunDir $f) '2.json')).criteriaHash
$plan = Get-Plan $f.Goal
$plan.criteria[1].command = 'exit 0 # changed'
Save-Plan $f.Goal $plan
$c = Invoke-Run $f
$recC = Get-Json (Join-Path (Get-RunDir $f) '3.json')
Check 'criteria-change-resets-history' ((Get-Kv $b.Out 'TRIAL') -eq '2' -and (Get-Kv $c.Out 'TRIAL') -eq '1' -and $recC.criteriaHash -ne $hashOld -and $recC.run -eq 3 -and @(Get-RunFiles $f).Count -eq 3) ($b.Out + $c.Out)
Check 'series-change-recorded' ($recC.previousSeries.criteriaHash -eq $hashOld -and $recC.previousSeries.trials -eq 2 -and $recC.previousSeries.verdict -eq 'continue' -and $c.Out -match '(?m)^SERIES_CHANGED:') ($c.Out + ($recC | ConvertTo-Json -Depth 5))
$plan = Get-Plan $f.Goal
$plan.stop.minGain = 5
Save-Plan $f.Goal $plan
Touch-Artifact $f 'w2.txt'
$d = Invoke-Run $f
$recD = Get-Json (Join-Path (Get-RunDir $f) '4.json')
Check 'threshold-change-is-a-new-series' ((Get-Kv $d.Out 'TRIAL') -eq '1' -and $recD.previousSeries.trials -eq 1 -and $recD.criteriaHash -ne $recC.criteriaHash) $d.Out

# --- max-trials (CLI): still improving at the third trial --------------------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 1'), (Crit 'C2' $false 'if (Test-Path f2) { exit 0 } else { exit 1 }'), (Crit 'C3' $false 'if (Test-Path f3) { exit 0 } else { exit 1 }'), (Crit 'C4' $false 'if (Test-Path f4) { exit 0 } else { exit 1 }'))
$a = Invoke-Run $f
Touch-Artifact $f 'f2'
$b = Invoke-Run $f
Touch-Artifact $f 'f3'
$c = Invoke-Run $f
Check 'max-trials' ((Get-Kv $a.Out 'VERDICT') -eq 'continue' -and (Get-Kv $b.Out 'VERDICT') -eq 'continue' -and (Get-Kv $c.Out 'SCORE') -eq '50' -and (Get-Kv $c.Out 'VERDICT') -eq 'max-trials' -and (Get-Kv $c.Out 'TRIAL') -eq '3') ($a.Out + $b.Out + $c.Out)

# --- commit only: the count is kept (HEAD is not part of the fingerprint) ---------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 1'), (Crit 'C2' $false 'exit 0'))
W (Join-Path $f.Repo 'a.txt') "edited`n"
$a = Invoke-Run $f
git -C $f.Repo add -A 2>$null
git -C $f.Repo commit -q -m 'commit the same content' 2>$null
$b = Invoke-Run $f
Check 'commit-only-change' ((Get-Kv $a.Out 'TRIAL') -eq '1' -and (Get-Kv $b.Out 'TRIAL') -eq '1' -and $b.Out -match '(?m)^RECHECK: true' -and @(Get-RunFiles $f).Count -eq 1) ($a.Out + $b.Out)

# --- probe: not a trial, and the evidence goes round into the plan -----------------------------------
$f = New-Fixture @((Crit 'C1' $true 'exit 0'))
$pr = Invoke-Run $f @('-Probe')
$ev = Get-Kv $pr.Out 'EVIDENCE'
$evObj = $null
if ($ev) { $evObj = Get-Json (Join-Path $f.Goal ($ev -replace '/', '\')) }
Check 'probe-not-a-trial' ($pr.Code -eq 0 -and (Get-Kv $pr.Out 'STATUS') -eq 'OK' -and @(Get-RunFiles $f).Count -eq 0 -and @(Get-CheckFiles $f).Count -eq 0 -and $null -ne $evObj) $pr.Out
$nr = Invoke-Run $f
Check 'probe-then-first-trial-is-one' ((Get-Kv $nr.Out 'TRIAL') -eq '1' -and @(Get-RunFiles $f).Count -eq 1) $nr.Out
$plan = Get-Plan $f.Goal
$envObj = $plan.environment[0]
Check 'probe-evidence-shape' ($null -ne $evObj -and $evObj.envId -eq $envObj.id -and $evObj.probeHash -eq (Get-StringHashHex ([string]$envObj.probe)) -and $evObj.exitCode -eq 0 -and $evObj.at -and $evObj.outputPath -and (Test-Path -LiteralPath (Join-Path $f.Goal ($evObj.outputPath -replace '/', '\')))) ($evObj | ConvertTo-Json)
$planOut = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $planScript -GoalDir $f.Goal -Stage implementation -Milestone $M 2>&1 | Out-String
Check 'probe-roundtrip-before' ($LASTEXITCODE -ne 0 -and $planOut -match '(?m)^STATUS: INCOMPLETE') $planOut
$envObj.status = 'ready'
$envObj.probeRef = $ev
Save-Plan $f.Goal $plan
$planOut = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $planScript -GoalDir $f.Goal -Stage implementation -Milestone $M 2>&1 | Out-String
Check 'probe-roundtrip' ($LASTEXITCODE -eq 0 -and $planOut -match '(?m)^STATUS: OK') $planOut
$probeSame = Invoke-Run $f
Check 'probe-ready-update-keeps-series' ((Get-Kv $probeSame.Out 'TRIAL') -eq '1' -and $probeSame.Out -match '(?m)^RECHECK: true') $probeSame.Out

# --- holdout -----------------------------------------------------------------------------------------
$holdTweak = {
    param($p)
    $p | Add-Member -NotePropertyName holdout -NotePropertyValue @(
        [pscustomobject]@{ id = 'H1'; path = 'evaluation/holdout/h1.ps1'; criterion = 'C1' },
        [pscustomobject]@{ id = 'H2'; path = 'evaluation/holdout/h2.ps1'; criterion = 'C1' }
    )
}
$f = New-Fixture @((Crit 'C1' $true 'exit 0')) $null $holdTweak
W (Join-Path $f.Goal 'evaluation\holdout\h1.ps1') "Write-Output 'input: sample-1; expect: ok'; exit 0`n"
W (Join-Path $f.Goal 'evaluation\holdout\h2.ps1') "Write-Output 'input: sample-2; got: bad'; exit 1`n"
$a = Invoke-Run $f
$recA = Get-Json (@(Get-RunFiles $f))[0].FullName
Check 'holdout-not-run-by-default' ((Get-Kv $a.Out 'VERDICT') -eq 'pass' -and $recA.holdoutResults.Count -eq 0 -and $recA.holdoutSummary.included -eq $false -and $recA.holdoutSummary.blocksAcceptance -eq $true) $a.Out
$fileA = (@(Get-RunFiles $f))[0].FullName
$hashA = Get-FileHashHex $fileA
$b = Invoke-Run $f @('-IncludeHoldout')
$chk = Get-Json (@(Get-CheckFiles $f))[0].FullName
$h1 = @($chk.holdoutResults | Where-Object { $_.id -eq 'H1' })[0]
$h2 = @($chk.holdoutResults | Where-Object { $_.id -eq 'H2' })[0]
Check 'holdout-separate' (@(Get-RunFiles $f).Count -eq 1 -and (Get-FileHashHex $fileA) -eq $hashA -and (Get-Kv $b.Out 'TRIAL') -eq '1' -and $chk.run -eq 1 -and $chk.counted -eq $false -and $chk.holdoutResults.Count -eq 2 -and $h1.passed -eq $true -and $h2.passed -eq $false -and $h2.status -eq 'failed' -and $h1.input -and $h1.expected -and $h2.actual -match 'sample-2' -and $chk.results.Count -eq 1 -and ($chk.results | Where-Object { $_.id -like 'H*' }).Count -eq 0) ($b.Out + ($chk | ConvertTo-Json -Depth 6))
Check 'holdout-not-in-score' ((Get-Kv $b.Out 'SCORE') -eq '100' -and (Get-Kv $b.Out 'REQUIRED') -eq '1/1' -and (Get-Kv $b.Out 'VERDICT') -eq 'pass' -and $chk.score -eq 100 -and $chk.holdoutSummary.failed -eq 1 -and $chk.holdoutSummary.blocksAcceptance -eq $true -and $b.Out -match '(?m)^HOLDOUT: 1/2') $b.Out
$c = Invoke-Run $f @('-IncludeHoldout')
Check 'holdout-recheck-keeps-number' ((Get-Kv $c.Out 'TRIAL') -eq '1' -and @(Get-RunFiles $f).Count -eq 1 -and @(Get-CheckFiles $f).Count -eq 2 -and (Get-FileHashHex $fileA) -eq $hashA) $c.Out
# a passing holdout set lifts the block; the script under the holdout dir is part of the series hash
W (Join-Path $f.Goal 'evaluation\holdout\h2.ps1') "Write-Output 'fixed'; exit 0`n"
Touch-Artifact $f 'hw.txt'
$d = Invoke-Run $f @('-IncludeHoldout')
$recD = Get-Json (Join-Path (Get-RunDir $f) '2.json')
Check 'holdout-in-new-run-record' ($recD.holdoutResults.Count -eq 2 -and $recD.holdoutSummary.blocksAcceptance -eq $false -and (Get-Kv $d.Out 'HOLDOUT_BLOCKS_ACCEPTANCE') -eq 'false' -and $null -ne $recD.previousSeries) $d.Out
# a holdout inherits the timeout of its criterion; a holdout that times out is not a pass and not in the score
$f = New-Fixture @((Crit 'C1' $true 'exit 0' 'exit0' 2)) $null $holdTweak
W (Join-Path $f.Goal 'evaluation\holdout\h1.ps1') "Start-Sleep -Seconds 30`n"
W (Join-Path $f.Goal 'evaluation\holdout\h2.ps1') "exit 0`n"
$y = Invoke-Run $f @('-IncludeHoldout')
$recY = Get-Json (@(Get-RunFiles $f))[0].FullName
$hy = @($recY.holdoutResults | Where-Object { $_.id -eq 'H1' })[0]
Check 'holdout-timeout-inherited' ($hy.status -eq 'timeout' -and $hy.passed -eq $false -and (Get-Kv $y.Out 'SCORE') -eq '100' -and $recY.holdoutSummary.blocksAcceptance -eq $true) ($y.Out + ($recY | ConvertTo-Json -Depth 6))
$nt = New-Fixture @((Crit 'C1' $true 'Write-Output ok' 'ok' 30)) $null $holdTweak
W (Join-Path $nt.Goal 'evaluation\holdout\h1.ps1') "exit 0`n"
W (Join-Path $nt.Goal 'evaluation\holdout\h2.ps1') "exit 0`n"
$x = Invoke-Run $nt @('-IncludeHoldout')
Check 'holdout-all-pass-lifts-block' ((Get-Kv $x.Out 'HOLDOUT') -eq '2/2 passed' -and (Get-Kv $x.Out 'HOLDOUT_BLOCKS_ACCEPTANCE') -eq 'false') $x.Out

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

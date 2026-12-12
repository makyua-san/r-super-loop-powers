#Requires -Version 5.1
# CP1 demo (eval-first M3): a small CLI subject in a temp dir, run through
# eval plan -> eval-plan.ps1 -> eval-run.ps1 (pass / plateau / max-trials) -> acceptance-check.ps1 (AUTO / HUMAN).
# Nothing here touches the real repository except the copied evidence under -OutDir.
param(
    [Parameter(Mandatory = $true)][string]$OutDir,
    [Parameter(Mandatory = $true)][string]$PlanStartedAt
)
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\makyu\Desktop\project\r-super-loop-powers'
$bin = Join-Path $root 'skills\r-super-loop-powers\bin'
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $utf8
$fence = '`' * 3
$t = Join-Path ([IO.Path]::GetTempPath()) ('cp1demo-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $t -Force | Out-Null
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$log = Join-Path $OutDir 'demo-log.md'
[IO.File]::WriteAllText($log, "# CP1 実演ログ`n`n- 一時ディレクトリ: $t`n- 開始: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`n", $utf8)

function W([string]$Path, [string]$Text) {
    $d = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, $utf8)
}
function L([string]$Text) { [IO.File]::AppendAllText($log, $Text + "`n", $utf8) }
function Run([string]$Title, [string]$Script, [string[]]$A, [string]$Pick = 'STATUS|ROUTE|COND_|HASH_DIFF|HUMAN_REASON|VERDICT|SCORE|REASON|TRIAL|PLATEAU|STOP|RUN|MISSING|INCOMPLETE|PROBE|EVIDENCE|SAVED|WROTE|SKIPPED|HOLDOUT|ERROR') {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $bin $Script) @A 2>&1 | Out-String
    $code = $LASTEXITCODE
    $lines = ($out -split "`r?`n") | Where-Object { $_ -match "^($Pick)" }
    L "`n### $Title`n"
    L "``$Script $($A -join ' ')`` -> exit $code`n"
    L ($fence)
    foreach ($x in $lines) { L $x }
    L ($fence)
    return @{ Out = $out; Code = $code }
}
function Kv([string]$Out, [string]$Key) {
    $m = [regex]::Match($Out, '(?m)^' + [regex]::Escape($Key) + ': (.*?)\r?$')
    if ($m.Success) { return $m.Groups[1].Value } else { return $null }
}

$M = '1-count-lines'
$countLines = @'
param([Parameter(Mandatory = $true)][string]$Dir)
$n = 0
Get-ChildItem -LiteralPath $Dir -Filter *.md -File | ForEach-Object { $n += @(Get-Content -LiteralPath $_.FullName).Count }
Write-Output $n
'@
$countLinesBroken = @'
param([Parameter(Mandatory = $true)][string]$Dir)
Write-Output 0
'@
$testText = @'
$d = Join-Path ([IO.Path]::GetTempPath()) ('cl-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $d | Out-Null
Set-Content -LiteralPath (Join-Path $d 'a.md') -Value @('1', '2', '3')
Set-Content -LiteralPath (Join-Path $d 'b.md') -Value @('1', '2')
Set-Content -LiteralPath (Join-Path $d 'c.txt') -Value @('x', 'y', 'z', 'w')
$got = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '..\count-lines.ps1') -Dir $d
Remove-Item -LiteralPath $d -Recurse -Force
if ("$got".Trim() -eq '5') { Write-Output 'PASS count-md-only'; exit 0 }
Write-Output "FAIL count-md-only got=$got"; exit 1
'@
$holdoutText = @'
$d = Join-Path ([IO.Path]::GetTempPath()) ('clh-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $d | Out-Null
$got = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path (Get-Location) 'count-lines.ps1') -Dir $d
Remove-Item -LiteralPath $d -Recurse -Force
if ("$got".Trim() -eq '0') { exit 0 } else { exit 1 }
'@

function New-Plan([string]$Acceptance, $Review, [int]$PlateauRuns, [int]$MaxTrials, [bool]$WithHoldout) {
    $plan = [ordered]@{
        schemaVersion = 1
        acceptance    = $Acceptance
        assumptions   = @([ordered]@{ id = 'A1'; claim = 'Windows PowerShell 5.1 で動く'; evidence = '$PSVersionTable.PSVersion を実行し 5.1.26100.10248 と確認した'; checkedAt = '2026-12-12'; result = '確認済み'; recheckWhen = '実行環境を変えたとき' })
        criteria      = @(
            [ordered]@{ id = 'C1'; frameCriterion = '1'; required = $true; command = 'powershell -NoProfile -ExecutionPolicy Bypass -File tests/count-lines.tests.ps1'; expect = 'exit0'; timeoutSec = 60 },
            [ordered]@{ id = 'C2'; frameCriterion = '1'; required = $false; command = 'powershell -NoProfile -ExecutionPolicy Bypass -File count-lines.ps1 -Dir sample'; expect = '3'; timeoutSec = 60 }
        )
        environment   = @([ordered]@{ id = 'E1'; prepare = '追加の準備は要らない(PowerShell 5.1 だけ)'; probe = "powershell -NoProfile -Command '`$PSVersionTable.PSVersion.Major'"; status = 'planned'; needsHuman = $false; probeRef = '' })
        stop          = [ordered]@{ minGain = 1; plateauRuns = $PlateauRuns; maxTrials = $MaxTrials }
        humanReview   = [ordered]@{ $M = @($Review) }
        mock          = [ordered]@{ status = 'not-applicable'; target = ''; artifacts = @(); confirmedRef = ''; reason = '出力は数字 1 つだけで、見本で形を合わせる必要が無いため' }
        milestones    = [ordered]@{ $M = [ordered]@{ criteria = @('C1', 'C2'); environment = @('E1'); operations = @() } }
    }
    if ($WithHoldout) { $plan.holdout = @([ordered]@{ id = 'H1'; path = 'evaluation/holdout/h1.ps1'; criterion = 'C1' }) }
    return $plan
}
function Save-Plan([string]$Goal, $Plan) {
    W (Join-Path $Goal 'eval-plan.md') ("# 評価計画 - count-lines`n`n$fence" + "json`n" + ($Plan | ConvertTo-Json -Depth 12) + "`n$fence`n")
}
function New-Repo([string]$Name, [string]$Acceptance) {
    $repo = Join-Path $t $Name
    New-Item -ItemType Directory -Path $repo -Force | Out-Null
    git -C $repo init -q 2>$null
    git -C $repo config user.email demo@example.com
    git -C $repo config user.name demo
    git -C $repo config core.autocrlf false
    W (Join-Path $repo 'README.md') "count-lines demo`n"
    git -C $repo add -A 2>$null
    git -C $repo commit -q -m init 2>$null
    $goal = Join-Path $repo 'docs\r-super-loop-powers\g'
    W (Join-Path $goal 'state.md') ("# state - g`n- phase: goal-definition`n- 強度: MVP`n- milestone: $M`n- 次のCheckpoint: $M`n- 担当: opus-main`n- 待ち: -`n- eval-contract: 1`n- updated: 2026-12-12 12:00`n")
    W (Join-Path $goal 'goal-frame.md') "## 承認基準`n1. 指定フォルダの .md だけの行数の合計を出す`n"
    return @{ Repo = $repo; Goal = $goal }
}
function Set-Ready($P) {
    $r = Run 'E1 の疎通確認(-Probe)' 'eval-run.ps1' @('-GoalDir', $P.Goal, '-WorkDir', $P.Repo, '-Milestone', $M, '-Probe')
    $ev = Get-ChildItem -LiteralPath (Join-Path $P.Goal "eval-runs\$M\probes") -Filter '*.json' | Select-Object -First 1
    $txt = [IO.File]::ReadAllText((Join-Path $P.Goal 'eval-plan.md'), $utf8)
    $txt = $txt.Replace('"status":  "planned"', '"status":  "ready"').Replace('"probeRef":  ""', ('"probeRef":  "eval-runs/' + $M + '/probes/' + $ev.Name + '"'))
    W (Join-Path $P.Goal 'eval-plan.md') $txt
}
function Put-Artifact($P, [string]$Body) {
    W (Join-Path $P.Repo 'count-lines.ps1') $Body
    W (Join-Path $P.Repo 'tests\count-lines.tests.ps1') $testText
    W (Join-Path $P.Repo 'sample\one.md') "a`nb`nc`n"
}
function Write-Gate($P, [int]$Run) {
    $rel = "eval-runs/$M/$Run.json"
    $h = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $P.Goal ($rel -replace '/', '\'))).Hash.ToLowerInvariant()
    $o = [ordered]@{ verdict = 'PASS'; agreementDiff = 'none'; irreversible = 'none'; checkpoint = $M; agreementVersion = 1; evidence = @($rel); evidenceHashes = [ordered]@{ $rel = $h } }
    W (Join-Path $P.Goal "milestones\$M\gate-decision.md") ("# Implementation Gate(実演用のテストデータ。本物のゲートFableではない)`n`nPASS`n`n$fence" + "json`n" + ($o | ConvertTo-Json -Depth 6) + "`n$fence`n")
    W (Join-Path $P.Goal "milestones\$M\submission.md") "# submission`n`n## 操作記録`n- なし(実装役の外での操作は無い)`n"
}

# ---------- (1)(2) evaluation plan: refused when incomplete, accepted when complete ----------
L "`n## (1)(2) 評価計画を書き、検査で欠落を拒否・合格を確かめる`n"
L ("- 前提の事実確認: ``" + '$PSVersionTable.PSVersion' + "`` = 5.1.26100.10248(2026-12-12 に実行。計画の assumptions A1 の evidence に記載)")
$a = New-Repo 'auto' 'conditional'
$bad = New-Plan 'conditional' @() 2 3 $true
$bad.criteria = @($bad.criteria | ForEach-Object { $_.required = $false; $_ })
$bad.assumptions[0].evidence = ''
Save-Plan $a.Goal $bad
$null = Run '欠けた計画(必須の基準 0 件・前提の証拠が空)' 'eval-plan.ps1' @('-GoalDir', $a.Goal, '-Stage', 'plan')
$null = Run '計画なしでは実装を始められない(loop-log -SetPhase milestone-implementation)' 'loop-log.ps1' @('-GoalDir', $a.Goal, '-SetPhase', 'milestone-implementation')
Save-Plan $a.Goal (New-Plan 'conditional' @() 2 3 $true)
W (Join-Path $a.Goal 'evaluation\holdout\h1.ps1') $holdoutText
$r = Run '完成した計画' 'eval-plan.ps1' @('-GoalDir', $a.Goal, '-Stage', 'plan')
L "`n- 評価計画を書くのにかかった時間: $PlanStartedAt に書き始め、$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') に検査が通った(下の (5) を参照)"
Copy-Item -LiteralPath (Join-Path $a.Goal 'eval-plan.md') -Destination (Join-Path $OutDir 'eval-plan.sample.md') -Force

# ---------- (4a) agreement + implementation + pass + AUTO ----------
L "`n## (3a)(4a) 合意を固定 → 実装 → 採点 pass → 受け入れの判定 AUTO`n"
$null = Run '合意の固定(A-8 の後)' 'acceptance-check.ps1' @('-GoalDir', $a.Goal, '-WorkDir', $a.Repo, '-Snapshot', '-Version', '1')
$null = Run '実装の開始(計画あり)' 'loop-log.ps1' @('-GoalDir', $a.Goal, '-SetPhase', 'milestone-implementation')
Set-Ready $a
$null = Run '実装開始の検査(環境 ready・疎通記録)' 'eval-plan.ps1' @('-GoalDir', $a.Goal, '-Stage', 'implementation', '-Milestone', $M)
Put-Artifact $a $countLines
$null = Run '採点(Opus が実行)' 'eval-run.ps1' @('-GoalDir', $a.Goal, '-WorkDir', $a.Repo, '-Milestone', $M)
$null = Run '見せない確認項目つきで確かめる(-IncludeHoldout)' 'eval-run.ps1' @('-GoalDir', $a.Goal, '-WorkDir', $a.Repo, '-Milestone', $M, '-IncludeHoldout')
Write-Gate $a 1
$null = Run '受け入れの判定(-Check)' 'acceptance-check.ps1' @('-GoalDir', $a.Goal, '-WorkDir', $a.Repo, '-Checkpoint', $M, '-Check')
# threshold lowered after agreement -> HUMAN
$keep = [IO.File]::ReadAllText((Join-Path $a.Goal 'eval-plan.md'), $utf8)
W (Join-Path $a.Goal 'eval-plan.md') ($keep.Replace('"maxTrials":  3', '"maxTrials":  2'))
$null = Run '合意後に止める条件を書き換えた場合(maxTrials 3 -> 2)' 'acceptance-check.ps1' @('-GoalDir', $a.Goal, '-WorkDir', $a.Repo, '-Checkpoint', $M, '-Check')
W (Join-Path $a.Goal 'eval-plan.md') $keep
$null = Run '受け入れの記録(-RecordAuto)' 'acceptance-check.ps1' @('-GoalDir', $a.Goal, '-WorkDir', $a.Repo, '-Checkpoint', $M, '-RecordAuto')
$null = Run '事後報告なしで確定へ進む' 'loop-log.ps1' @('-GoalDir', $a.Goal, '-SetPhase', 'finalization')
W (Join-Path $a.Goal "milestones\$M\human-report.md") "# 確認依頼`n`n## 事後報告`n- 確定した内容: $M`n- AI の確認結果: C1・C2・H1 すべて passed(eval-runs/$M/1.json)`n- 戻し方: git revert <SHA>`n"
$null = Run '事後報告を書いてから確定へ進む' 'loop-log.ps1' @('-GoalDir', $a.Goal, '-SetPhase', 'finalization')
Copy-Item -LiteralPath (Join-Path $a.Goal "milestones\$M\acceptance.md") -Destination (Join-Path $OutDir 'acceptance.auto.sample.md') -Force
Copy-Item -LiteralPath (Join-Path $a.Goal "eval-runs\$M\1.json") -Destination (Join-Path $OutDir 'run.pass.sample.json') -Force

# ---------- (4b) human review item -> HUMAN ----------
L "`n## (4b) 人間に見てほしい点がある → HUMAN`n"
$h = New-Repo 'human' 'conditional'
Save-Plan $h.Goal (New-Plan 'conditional' @('数字だけの出力で足りるか(単位や見出しが要るか)') 2 3 $false)
$null = Run '合意の固定' 'acceptance-check.ps1' @('-GoalDir', $h.Goal, '-WorkDir', $h.Repo, '-Snapshot', '-Version', '1')
$null = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bin 'loop-log.ps1') -GoalDir $h.Goal -SetPhase milestone-implementation 2>&1
Set-Ready $h
Put-Artifact $h $countLines
$null = Run '採点' 'eval-run.ps1' @('-GoalDir', $h.Goal, '-WorkDir', $h.Repo, '-Milestone', $M)
Write-Gate $h 1
$null = Run '受け入れの判定(-Check)' 'acceptance-check.ps1' @('-GoalDir', $h.Goal, '-WorkDir', $h.Repo, '-Checkpoint', $M, '-Check')
$null = Run 'HUMAN のときの自動記録は拒否される(-RecordAuto)' 'acceptance-check.ps1' @('-GoalDir', $h.Goal, '-WorkDir', $h.Repo, '-Checkpoint', $M, '-RecordAuto')

# ---------- (3b) failing on purpose: plateau ----------
L "`n## (3b) わざと失敗させて止まる: plateau(停滞)`n"
$p = New-Repo 'plateau' 'conditional'
Save-Plan $p.Goal (New-Plan 'conditional' @() 2 9 $false)
$null = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bin 'loop-log.ps1') -GoalDir $p.Goal -SetPhase milestone-implementation 2>&1
Set-Ready $p
foreach ($i in 1..3) {
    Put-Artifact $p ($countLinesBroken + "`n# attempt $i`n")
    $null = Run "試行 $i(壊れた実装を少しずつ変える)" 'eval-run.ps1' @('-GoalDir', $p.Goal, '-WorkDir', $p.Repo, '-Milestone', $M)
}
Put-Artifact $p ($countLinesBroken + "`n# attempt 4`n")
$null = Run '止まった後に成果物を変えて続けようとする' 'eval-run.ps1' @('-GoalDir', $p.Goal, '-WorkDir', $p.Repo, '-Milestone', $M)

# ---------- (3c) failing on purpose: max-trials ----------
L "`n## (3c) わざと失敗させて止まる: max-trials(試行の上限)`n"
$x = New-Repo 'maxtrials' 'conditional'
Save-Plan $x.Goal (New-Plan 'conditional' @() 9 2 $false)
$null = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bin 'loop-log.ps1') -GoalDir $x.Goal -SetPhase milestone-implementation 2>&1
Set-Ready $x
foreach ($i in 1..2) {
    Put-Artifact $x ($countLinesBroken + "`n# attempt $i`n")
    $null = Run "試行 $i" 'eval-run.ps1' @('-GoalDir', $x.Goal, '-WorkDir', $x.Repo, '-Milestone', $M)
}

L "`n- 終了: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
Write-Output "DONE $log"

#Requires -Version 5.1
# Tests for bin/loop-metrics.ps1 (the report card). Read only; every fixture is a record set written to a
# temporary directory. No model and no external service is used.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script = Join-Path $root 'skills\r-super-loop-powers\bin\loop-metrics.ps1'
$script:failures = 0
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
$t = Join-Path ([IO.Path]::GetTempPath()) ('lm-' + [guid]::NewGuid().ToString('N'))
$script:n = 0
function New-Goal([string]$Name = 'g') {
    $script:n++
    $d = Join-Path $t ("c$($script:n)\$Name")
    New-Item -ItemType Directory -Path $d -Force | Out-Null
    return $d
}
function Invoke-Lm([string]$Dir, [string]$Format = 'json', [string]$AsOf = '') {
    $cmd = "& '$script' -GoalDir '$Dir' -Format $Format"
    if ($AsOf) { $cmd += " -AsOf '$AsOf'" }
    $cmd += '; exit $LASTEXITCODE'
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $cmd 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
function Get-Json($R) { try { return ($R.Out | ConvertFrom-Json) } catch { return $null } }
function Get-Metric($J, [string]$Id) {
    if ($null -eq $J) { return $null }
    foreach ($y in $J.yardsticks) { foreach ($m in $y.metrics) { if ($m.id -eq $Id) { return $m } } }
    return $null
}
function Get-Lm([string]$Dir, [string]$AsOf = '') { return (Get-Json (Invoke-Lm $Dir 'json' $AsOf)) }
function Test-Missing($M) { return ($null -ne $M -and $null -eq $M.value -and ([string]$M.note).StartsWith('記録なし(')) }
function Write-Event([string]$Dir, [string]$Id, [string]$At, [string]$Kind, $Changes, [string]$Phase = 'milestone-implementation', [string]$Milestone = '1-a', [string]$FileName = '') {
    $o = [ordered]@{ id = $Id; at = $At; kind = $Kind; changes = $Changes; who = ''; purpose = ''; phase = $Phase; milestone = $Milestone; checkpoint = ''; waitKind = 'none' }
    if (-not $FileName) { $FileName = $Id + '.json' }
    W (Join-Path $Dir "events\$FileName") ($o | ConvertTo-Json -Depth 6)
}
function Wait-Change([string]$Old, [string]$New) { return [ordered]@{ '待ち' = @($Old, $New) } }
$fence = '```'

# --- hearing-rounds / time-to-agreement -----------------------------------------------------------------------
$g = New-Goal
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## ラウンド 1 — A-1aヒアリング`n- q`n`n## ラウンド 2 — A-1aヒアリング`n`n## ラウンド 3 — ASK_HUMAN中継(A-3 設計承認)`n`n## ラウンド 4 — A-8 Goal Plan 承認`n`n## ラウンド 5 — B-8 Checkpoint 1 の受け入れ`n"
W (Join-Path $g 'call-log.md') "# call-log - g`n`n2026-12-01 10:00 | fable | goal-definition | A-1a 開始: 材料の読込`n2026-12-01 10:20 | fable | goal-definition | A-1b Goal Frame 作成`n2026-12-01 11:00 | fable | goal-definition | A-1b Goal Frame 確定(強度 MVP)`n2026-12-01 12:00 | fable | goal-definition | A-1b Goal Frame 確定(やり直し)`n"
$j = Get-Lm $g
$m = Get-Metric $j 'hearing-rounds'
Check 'hearing-rounds' ($m.value -eq 3 -and $m.unit -eq 'ラウンド') ($m | ConvertTo-Json)
$m = Get-Metric $j 'time-to-agreement'
Check 'time-to-agreement' ($m.value -eq 60 -and $m.unit -eq '分') ($m | ConvertTo-Json)
Check 'metric-has-seven-fields' ((@($m.PSObject.Properties.Name) -contains 'value') -and (@($m.PSObject.Properties.Name) -contains 'unit') -and (@($m.PSObject.Properties.Name) -contains 'numerator') -and (@($m.PSObject.Properties.Name) -contains 'denominator') -and (@($m.PSObject.Properties.Name) -contains 'source') -and (@($m.PSObject.Properties.Name) -contains 'range') -and (@($m.PSObject.Properties.Name) -contains 'note')) ($m | ConvertTo-Json)

# --- first-check-pass-rate -------------------------------------------------------------------------------------
$g = New-Goal
W (Join-Path $g 'impl-runs\m1-impl.check.json') (([ordered]@{ label = 'm1-impl'; at = '2026-12-01T10:00:00'; status = 'INCOMPLETE'; milestone = '1-a' }) | ConvertTo-Json)
W (Join-Path $g 'impl-runs\m1-impl-2.check.json') (([ordered]@{ label = 'm1-impl-2'; at = '2026-12-01T11:00:00'; status = 'OK'; milestone = '1-a' }) | ConvertTo-Json)
W (Join-Path $g 'impl-runs\m2-impl.check.json') (([ordered]@{ label = 'm2-impl'; at = '2026-12-01T12:00:00'; status = 'OK'; milestone = '2-b' }) | ConvertTo-Json)
W (Join-Path $g 'impl-runs\m3-impl.check.json') (([ordered]@{ label = 'm3-impl'; at = '2026-12-01T13:00:00'; status = 'OK'; milestone = '3-c' }) | ConvertTo-Json)
W (Join-Path $g 'impl-runs\m3-impl-2.check.json') (([ordered]@{ label = 'm3-impl-2'; at = '2026-12-01T14:00:00'; status = 'INCOMPLETE'; milestone = '3-c' }) | ConvertTo-Json)
$m = Get-Metric (Get-Lm $g) 'first-check-pass-rate'
Check 'first-check-pass-rate' ($m.numerator -eq 2 -and $m.denominator -eq 3 -and [math]::Abs([double]$m.value - 66.7) -lt 0.06 -and $m.unit -eq '%') ($m | ConvertTo-Json)

# --- gate-revise-count (machine field, alias not counted twice) -------------------------------------------------
function Gate-Text([string]$Verdict, [string]$Head = 'Gate') {
    return "# $Head`n`n$Verdict`n`nlegend: PASS | REVISE | REPLAN | BLOCKED`n`n${fence}json`n{ `"verdict`": `"$Verdict`", `"agreementDiff`": `"none`", `"irreversible`": `"none`", `"checkpoint`": `"1-a`", `"evidence`": [] }`n$fence`n"
}
$g = New-Goal
$ms1 = Join-Path $g 'milestones\1-a'
W (Join-Path $ms1 'gate-decision-1.md') (Gate-Text 'REVISE')
W (Join-Path $ms1 'gate-decision-2.md') (Gate-Text 'PASS')
W (Join-Path $ms1 'gate-decision.md') (Gate-Text 'PASS')
W (Join-Path $g 'milestones\2-b\gate-decision-1.md') (Gate-Text 'PASS')
W (Join-Path $g 'milestones\2-b\gate-decision.md') (Gate-Text 'PASS')
$m = Get-Metric (Get-Lm $g) 'gate-revise-count'
Check 'gate-revise-count' ($m.value -eq 1 -and $m.numerator -eq 1 -and $m.denominator -eq 3) ($m | ConvertTo-Json)
# the alias is a separate attempt when its text differs from every numbered file
$g = New-Goal
W (Join-Path $g 'milestones\1-a\gate-decision-1.md') (Gate-Text 'REVISE')
W (Join-Path $g 'milestones\1-a\gate-decision.md') (Gate-Text 'PASS')
$m = Get-Metric (Get-Lm $g) 'gate-revise-count'
Check 'gate-alias-different-counted' ($m.value -eq 1 -and $m.denominator -eq 2) ($m | ConvertTo-Json)
# only the machine field counts: a legend word (prose) is never a verdict
$g = New-Goal
W (Join-Path $g 'milestones\1-a\gate-decision.md') "# Gate`n`nThe verdict is one of PASS, REVISE.`n`n${fence}json`n{ `"verdict`": `"REVISE`", `"agreementDiff`": `"none`", `"irreversible`": `"none`", `"checkpoint`": `"1-a`", `"evidence`": [] }`n$fence`n"
$m = Get-Metric (Get-Lm $g) 'gate-revise-count'
Check 'gate-machine-field-wins' ($m.value -eq 1 -and $m.denominator -eq 1) ($m | ConvertTo-Json)
$g = New-Goal
W (Join-Path $g 'milestones\1-a\gate-decision.md') "# Gate`n`nlegend: PASS or REVISE are the words.`n"
$m = Get-Metric (Get-Lm $g) 'gate-revise-count'
Check 'gate-legend-only-unknown' (Test-Missing $m) ($m | ConvertTo-Json)

# --- human-review-items ------------------------------------------------------------------------------------------
$g = New-Goal
W (Join-Path $g 'milestones\1-a\human-report-1.md') "# report`n`n## 3. AI が確かめ済みの点`n| C1 | x |`n`n## 4. 人間に見てほしい点`n`n| ID | 論点 |`n|---|---|`n| X#1 | a |`n| X#2 | b |`n| <CP>#1 | placeholder |`n`n### X#3 c`n- なぜ聞くか`n`n## 5. リスク`n| X#9 | not in the section |`n"
W (Join-Path $g 'milestones\1-a\human-report.md') "# report again`n`n## 2. 見てほしい点(1 件)`n### X#3 c`n"
$m = Get-Metric (Get-Lm $g) 'human-review-items'
Check 'human-review-items' ($m.value -eq 3 -and $m.note -match 'X#1' -and $m.note -notmatch 'X#9') ($m | ConvertTo-Json)
$g = New-Goal
$m = Get-Metric (Get-Lm $g) 'human-review-items'
Check 'human-review-items-no-report-is-missing' (Test-Missing $m) ($m | ConvertTo-Json)

# --- wait-time-from-events (open wait, overlapping waits, text change, unknown / parallel kept apart) ----------------
$g = New-Goal
W (Join-Path $g 'call-log.md') "# call-log - g`n`n2026-12-01 09:00 | fable | goal-definition | A-1a 開始`n"
Write-Event $g 'e01' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A') 'human-acceptance'
Write-Event $g 'e02' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: A' '-')
Write-Event $g 'e03' '2026-12-01T12:00:00' 'state' (Wait-Change '-' '人間: B') 'milestone-implementation'
$j = Get-Lm $g '2026-12-01 12:30'
$m = Get-Metric $j 'human-wait-time'
Check 'wait-time-from-events' ($m.value -eq 90 -and $m.unit -eq '分' -and $m.note -match '解消前') ($m | ConvertTo-Json)
Check 'wait-time-notes-missing-before-events' ($m.note -match '欠測') ($m | ConvertTo-Json)
$m = Get-Metric $j 'review-wait-time'
Check 'review-wait-acceptance-only' ($m.value -eq 60) ($m | ConvertTo-Json)
# overlapping human waits are the union of the intervals
$g = New-Goal
Write-Event $g 'a1' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A')
Write-Event $g 'a2' '2026-12-01T10:30:00' 'state' (Wait-Change '-' '人間: B')
Write-Event $g 'a3' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: A' '-')
Write-Event $g 'a4' '2026-12-01T11:30:00' 'state' (Wait-Change '人間: B' '-')
$m = Get-Metric (Get-Lm $g) 'human-wait-time'
Check 'overlapping-waits-not-added-twice' ($m.value -eq 90) ($m | ConvertTo-Json)
# a change of the text of the same wait keeps it one wait; an unknown / parallel wait is not a human wait
$g = New-Goal
Write-Event $g 'b1' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A')
Write-Event $g 'b2' '2026-12-01T10:30:00' 'state' (Wait-Change '人間: A' '人間: A2')
Write-Event $g 'b3' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: A2' '-')
Write-Event $g 'b4' '2026-12-01T13:00:00' 'state' (Wait-Change '-' '並行中: 兄弟の完了待ち')
Write-Event $g 'b5' '2026-12-01T14:00:00' 'state' (Wait-Change '並行中: 兄弟の完了待ち' '-')
Write-Event $g 'b6' '2026-12-01T15:00:00' 'state' (Wait-Change '-' '質問の要旨')
Write-Event $g 'b7' '2026-12-01T15:30:00' 'state' (Wait-Change '質問の要旨' '-')
$j = Get-Lm $g
Check 'wait-text-change-continues' ((Get-Metric $j 'human-wait-time').value -eq 60) ((Get-Metric $j 'human-wait-time') | ConvertTo-Json)
Check 'wait-parallel-unknown-kept-apart' ((Get-Metric $j 'other-wait-time').value -eq 90) ((Get-Metric $j 'other-wait-time') | ConvertTo-Json)
# a wait that was already open before the observation started is not given a made-up start
$g = New-Goal
Write-Event $g 'c1' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: old' '-')
$m = Get-Metric (Get-Lm $g) 'human-wait-time'
Check 'unmatched-resolve-not-timed' ($m.value -eq 0 -and $m.note -match '観測前') ($m | ConvertTo-Json)

# --- duplicate-event-ignored ---------------------------------------------------------------------------------------
$g = New-Goal
Write-Event $g 'd1' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A')
Write-Event $g 'd2' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: A' '-')
Write-Event $g 'd2' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: A' '-') 'milestone-implementation' '1-a' 'copy-of-d2.json'
Write-Event $g 'd1' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A') 'milestone-implementation' '1-a' 'copy-of-d1.json'
$j = Get-Lm $g
Check 'duplicate-event-ignored' ((Get-Metric $j 'human-wait-time').value -eq 60 -and (($j.notes -join ' ') -match '重複')) ((Get-Metric $j 'human-wait-time') | ConvertTo-Json)

# --- broken records are skipped and listed -------------------------------------------------------------------------
$g = New-Goal
W (Join-Path $g 'events\broken.json') '{ "id": "x", '
W (Join-Path $g 'impl-runs\bad.check.json') 'not json'
W (Join-Path $g 'hearing\bon-x\manifest.json') '[1,2'
Write-Event $g 'ok1' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A')
Write-Event $g 'ok2' '2026-12-01T11:00:00' 'state' (Wait-Change '人間: A' '-')
$r = Invoke-Lm $g 'json'
$j = Get-Json $r
Check 'broken-records-skipped' ($r.Code -eq 0 -and $null -ne $j -and $j.status -eq 'OK' -and @($j.warnings).Count -eq 3 -and (Get-Metric $j 'human-wait-time').value -eq 60) $r.Out
$r = Invoke-Lm $g 'markdown'
Check 'broken-records-listed-in-markdown' ($r.Code -eq 0 -and $r.Out -match '読めなかった記録' -and $r.Out -match '(?m)^STATUS: OK\r?$') $r.Out

# --- followups-by-mode / zero handling ---------------------------------------------------------------------------------
function Acc-Text([string]$Cp, [string]$Mode, [string]$Findings = '[]') {
    return "# acceptance`n`n${fence}json`n{ `"decision`": `"ACCEPT`", `"mode`": `"$Mode`", `"checkpoint`": `"$Cp`", `"scope`": [`"$Cp`"], `"agreementVersion`": null, `"evidence`": [], `"gate`": `"x`", `"at`": `"2026-12-01`", `"requestIds`": [], `"findings`": $Findings, `"answerRef`": `"r`" }`n$fence`n"
}
function FollowUp-Text([string]$Mode, [string]$Class) { return "# Follow-up`n`n- 発見内容: x`n- 発見点の分類: $Class`n- 関連 Checkpoint: 1-a`n- 受け入れ方式: $Mode`n" }
$g = New-Goal
W (Join-Path $g 'milestones\1-a\acceptance.md') (Acc-Text '1-a' 'human' '["human-review"]')
W (Join-Path $g 'milestones\2-b\acceptance.md') (Acc-Text '2-b' 'conditional-auto')
W (Join-Path $g 'follow-ups\f1.md') (FollowUp-Text 'human' 'human-review')
W (Join-Path $g 'follow-ups\f2.md') (FollowUp-Text 'human' 'operation')
W (Join-Path $g 'follow-ups\f3.md') (FollowUp-Text 'conditional-auto' 'ai-check')
$j = Get-Lm $g
Check 'followups-by-mode' ((Get-Metric $j 'post-acceptance-issues:human').value -eq 2 -and (Get-Metric $j 'post-acceptance-issues:conditional-auto').value -eq 1 -and (Get-Metric $j 'post-acceptance-issues').value -eq 3) ((Get-Metric $j 'post-acceptance-issues') | ConvertTo-Json)
Check 'found-by-human-review-class' ((Get-Metric $j 'human-found-items').value -eq 2) ((Get-Metric $j 'human-found-items') | ConvertTo-Json)
# a mode that has an acceptance record but no follow-up: a recorded 0 (with the period); a mode with no acceptance record: no record
$g = New-Goal
W (Join-Path $g 'milestones\1-a\acceptance.md') (Acc-Text '1-a' 'human')
$j = Get-Lm $g
$mh = Get-Metric $j 'post-acceptance-issues:human'
$ma = Get-Metric $j 'post-acceptance-issues:conditional-auto'
Check 'zero-with-acceptance-record-is-zero' ($mh.value -eq 0 -and $mh.note -match 'その期間の記録件数 0') ($mh | ConvertTo-Json)
Check 'zero-without-acceptance-is-missing' (Test-Missing $ma) ($ma | ConvertTo-Json)
Check 'human-found-zero-with-acceptance' ((Get-Metric $j 'human-found-items').value -eq 0) ((Get-Metric $j 'human-found-items') | ConvertTo-Json)
# follow-ups exist but no acceptance record: the count is shown, never a 0 for the other mode
$g = New-Goal
W (Join-Path $g 'follow-ups\f1.md') (FollowUp-Text 'human' 'human-review')
$j = Get-Lm $g
Check 'followups-without-acceptance-counted' ((Get-Metric $j 'post-acceptance-issues:human').value -eq 1 -and (Test-Missing (Get-Metric $j 'post-acceptance-issues:conditional-auto'))) ((Get-Metric $j 'post-acceptance-issues:human') | ConvertTo-Json)
# zero denominators: nothing to divide by gives "no record", not 0 %
$g = New-Goal
New-Item -ItemType Directory -Path (Join-Path $g 'impl-runs') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $g 'milestones\1-a') -Force | Out-Null
$j = Get-Lm $g
Check 'zero-denominator' ((Test-Missing (Get-Metric $j 'first-check-pass-rate')) -and (Test-Missing (Get-Metric $j 'gate-revise-count')) -and (Test-Missing (Get-Metric $j 'no-human-ask-milestones'))) ((Get-Metric $j 'first-check-pass-rate') | ConvertTo-Json)

# --- empty-goal -----------------------------------------------------------------------------------------------------
$g = New-Goal
$r = Invoke-Lm $g 'markdown'
Check 'empty-goal-markdown' ($r.Code -eq 0 -and $r.Out -match '(?m)^STATUS: OK\r?$') $r.Out
$r = Invoke-Lm $g 'json'
$j = Get-Json $r
$nonNull = @()
$count = 0
if ($null -ne $j) { foreach ($y in $j.yardsticks) { foreach ($mm in $y.metrics) { $count++; if ($null -ne $mm.value) { $nonNull += $mm.id } } } }
Check 'empty-goal' ($r.Code -eq 0 -and $null -ne $j -and $j.status -eq 'OK' -and $count -ge 20 -and $nonNull.Count -eq 0) ("count=$count nonNull=" + ($nonNull -join ',') + "`n" + $r.Out)
$allNotes = $true
if ($null -ne $j) { foreach ($y in $j.yardsticks) { foreach ($mm in $y.metrics) { if (-not ([string]$mm.note).StartsWith('記録なし(')) { $allNotes = $false } } } }
Check 'empty-goal-every-note-says-no-record' $allNotes $r.Out
$r = Invoke-Lm (Join-Path $t 'does-not-exist') 'json'
Check 'missing-goal-dir-fails' ($r.Code -ne 0) $r.Out

# --- old-format-partial (no events: what call-log and hearing-log give) ---------------------------------------------------
$g = New-Goal
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## ラウンド 1 — A-1aヒアリング`n`n## ラウンド 2 — A-1b Goal Frame の確認`n"
W (Join-Path $g 'call-log.md') "# call-log - g`n`n2026-12-01 10:00 | fable | goal-definition | A-1a 開始`n2026-12-01 10:45 | fable | goal-definition | A-1b Goal Frame 確定(強度 MVP)`n2026-12-01 11:00 | codex-techpm | goal-definition | A-4 techpm-assessment 起動`n2026-12-01 11:30 | codex-techpm | goal-definition | A-4 techpm-assessment 回収(STATUS OK)`n"
$j = Get-Lm $g
Check 'old-format-partial' ((Get-Metric $j 'hearing-rounds').value -eq 2 -and (Get-Metric $j 'time-to-agreement').value -eq 45 -and (Test-Missing (Get-Metric $j 'human-wait-time')) -and (Test-Missing (Get-Metric $j 'review-wait-time')) -and (Get-Metric $j 'elapsed-time').value -eq 90) ((Get-Metric $j 'human-wait-time') | ConvertTo-Json)
Check 'old-format-wait-not-from-state-updated' ((Get-Metric $j 'human-wait-time').note -match 'events がない') ((Get-Metric $j 'human-wait-time') | ConvertTo-Json)

# --- role calls: a start and its collect are one call; unmatched lines are call-log counts -----------------------------------
$g = New-Goal
W (Join-Path $g 'call-log.md') ("# call-log - g`n`n" + (@(
    '2026-12-01 10:00 | codex-techpm | goal-definition | A-2 brain-1 起動(HOW)',
    '2026-12-01 10:30 | codex-techpm | goal-definition | A-2 brain-1 回収(STATUS OK)',
    '2026-12-01 11:00 | sonnet-builder | milestone-implementation | B-2 m1-impl 起動',
    '2026-12-01 11:30 | sonnet-builder | milestone-implementation | B-2 m1-impl 報告回収',
    '2026-12-01 12:00 | sonnet-builder | milestone-implementation | B-2 m1-impl-2',
    '2026-12-01 12:10 | codex-grareco | milestone-implementation | 中間クローズ m1 グラレコ(STATUS OK)',
    '2026-12-01 12:20 | codex-scout | goal-definition | scout-1 起動',
    '2026-12-01 12:30 | fable | goal-definition | A-1a 開始') -join "`n") + "`n")
$j = Get-Lm $g
Check 'role-calls-by-role' ((Get-Metric $j 'role-calls:codex-techpm').value -eq 1 -and (Get-Metric $j 'role-calls:sonnet-builder').value -eq 2 -and (Get-Metric $j 'role-calls:codex-grareco').value -eq 1 -and (Get-Metric $j 'role-calls:codex-scout').value -eq 1 -and (Get-Metric $j 'role-calls:fable').value -eq 1 -and (Get-Metric $j 'role-calls-total').value -eq 6 -and (Get-Metric $j 'role-calls-total').note -match '対応を確定できない 1 行') ((Get-Metric $j 'role-calls-total') | ConvertTo-Json)

# --- Best of N: not selected / cost unknown / selected -----------------------------------------------------------------------
function Bon-Manifest([string]$Selected, [string]$FinishedB = '2026-12-01 10:00:20', $Usage = $null) {
    if ($null -eq $Usage) { $Usage = [pscustomobject]@{} }
    return ([ordered]@{ id = 'x'; common = [ordered]@{}; variants = @(
        [ordered]@{ name = 'A'; model = 'haiku'; startedAt = '2026-12-01 10:00:00'; finishedAt = '2026-12-01 10:00:15' },
        [ordered]@{ name = 'B'; model = 'sonnet'; startedAt = '2026-12-01 10:00:00'; finishedAt = $FinishedB }
    ); selected = $Selected; usage = $Usage } | ConvertTo-Json -Depth 6)
}
$g = New-Goal
W (Join-Path $g 'hearing\bon-x\manifest.json') (Bon-Manifest '')
$m = Get-Metric (Get-Lm $g) 'bon-unselected-time'
Check 'bon-not-selected-no-record' ((Test-Missing $m) -and $m.note -match '選ばれていない') ($m | ConvertTo-Json)
$g = New-Goal
W (Join-Path $g 'hearing\bon-x\manifest.json') (Bon-Manifest 'A')
$m = Get-Metric (Get-Lm $g) 'bon-unselected-time'
Check 'bon-unselected-time-cost-unknown' ($m.value -eq 20 -and $m.unit -eq '秒' -and $m.note -match '費用\(usage\)は記録なし') ($m | ConvertTo-Json)
$g = New-Goal
W (Join-Path $g 'hearing\bon-x\manifest.json') (Bon-Manifest 'A' '')
$m = Get-Metric (Get-Lm $g) 'bon-unselected-time'
Check 'bon-unselected-without-times-no-record' ((Test-Missing $m) -and $m.note -match '開始・終了時刻') ($m | ConvertTo-Json)
$g = New-Goal
$m = Get-Metric (Get-Lm $g) 'bon-unselected-time'
Check 'bon-none-no-record' (Test-Missing $m) ($m | ConvertTo-Json)

# --- stop count / response rewrites ----------------------------------------------------------------------------------------
$g = New-Goal
W (Join-Path $g 'eval-runs\1-a\1.json') ('{ "run": 1, "verdict": "continue" }')
W (Join-Path $g 'eval-runs\1-a\2.json') ('{ "run": 2, "verdict": "plateau" }')
W (Join-Path $g 'hook-log.md') "2026-12-01 10:00 | BLOCK | ja-ratio=0.9 | x | m=-`n2026-12-01 10:05 | PASS | ja-ratio=1.00 |  | m=-`n2026-12-01 10:10 | BLOCK | ja-ratio=0.9 | y | m=-`n"
$j = Get-Lm $g
Check 'stop-count' ((Get-Metric $j 'stop-count').value -eq 1) ((Get-Metric $j 'stop-count') | ConvertTo-Json)
Check 'response-rewrites' ((Get-Metric $j 'response-rewrites').value -eq 2) ((Get-Metric $j 'response-rewrites') | ConvertTo-Json)

# --- a rich fixture: the four yardsticks, markdown order, json ------------------------------------------------------------
$g = New-Goal 'rich'
W (Join-Path $g 'hearing-log.md') "# Hearing Log`n`n## ラウンド 1 — A-1aヒアリング`n`n## ラウンド 2 — A-1aヒアリング`n"
W (Join-Path $g 'call-log.md') "# call-log - rich`n`n2026-12-01 10:00 | fable | goal-definition | A-1a 開始`n2026-12-01 11:00 | fable | goal-definition | A-1b Goal Frame 確定(強度 MVP)`n2026-12-01 12:00 | sonnet-builder | milestone-implementation | B-2 m1-impl`n"
W (Join-Path $g 'impl-runs\m1-impl.check.json') (([ordered]@{ label = 'm1-impl'; at = '2026-12-01T12:10:00'; status = 'OK'; milestone = '1-a' }) | ConvertTo-Json)
W (Join-Path $g 'milestones\1-a\gate-decision.md') (Gate-Text 'PASS')
W (Join-Path $g 'milestones\1-a\human-report.md') "# r`n`n## 4. 人間に見てほしい点`n| ID | 論点 |`n|---|---|`n| R#1 | a |`n"
W (Join-Path $g 'milestones\1-a\acceptance.md') (Acc-Text '1-a' 'human' '[]')
Write-Event $g 'r1' '2026-12-01T13:00:00' 'state' (Wait-Change '-' '人間: R') 'human-acceptance'
Write-Event $g 'r2' '2026-12-01T14:00:00' 'state' (Wait-Change '人間: R' '-')
$r = Invoke-Lm $g 'json'
$j = Get-Json $r
$ok = ($null -ne $j -and @($j.yardsticks).Count -eq 4)
$counts = @()
if ($ok) { foreach ($y in $j.yardsticks) { $counts += @($y.metrics | Where-Object { $null -ne $_.value }).Count } }
Check 'each-yardstick-has-a-value' ($ok -and @($counts | Where-Object { $_ -lt 1 }).Count -eq 0) ($counts -join ',')
# all four details that the Goal Frame names are items even when they have no value
$e = New-Goal
$je = Get-Lm $e
Check 'named-detail-items-always-present' ($null -ne (Get-Metric $je 'human-found-items') -and $null -ne (Get-Metric $je 'human-wait-time') -and $null -ne (Get-Metric $je 'post-acceptance-issues:human') -and $null -ne (Get-Metric $je 'post-acceptance-issues:conditional-auto') -and $null -ne (Get-Metric $je 'bon-unselected-time')) ''
Check 'json-whole-output-parses' ($r.Code -eq 0 -and $null -ne $j -and $r.Out -notmatch '(?m)^STATUS: ' -and $r.Out.TrimStart().StartsWith('{')) $r.Out
$r = Invoke-Lm $g 'markdown'
$md = $r.Out
$iHead = $md.IndexOf('## 先頭の数字')
$iDetail = $md.IndexOf('## 詳細')
Check 'markdown-headline-first' ($r.Code -eq 0 -and $iHead -ge 0 -and $iDetail -gt $iHead -and $md.IndexOf('最初の認知合わせ') -gt $iHead -and $md.IndexOf('最初の認知合わせ') -lt $iDetail -and $md.IndexOf('自律の効率と確実さ') -lt $iDetail -and $md.IndexOf('レビュー依頼') -lt $iDetail -and $md.IndexOf('全体の効率と精度') -lt $iDetail -and $md -match '(?m)^STATUS: OK\r?$') $md
# headline: at most two metric rows per yardstick table, details are not folded
$head = $md.Substring($iHead, $iDetail - $iHead)
$tables = [regex]::Split($head, '(?m)^### ') | Where-Object { $_ -match '\|---' }
$rowsOk = $true
foreach ($tb in $tables) { $rows = @(($tb -split "`r?`n") | Where-Object { $_ -match '^\|' }).Count - 2; if ($rows -lt 1 -or $rows -gt 2) { $rowsOk = $false } }
Check 'markdown-headline-one-to-two-rows' ($rowsOk -and @($tables).Count -eq 4 -and $md -notmatch '<details') $head
Check 'markdown-detail-has-named-items' ($md.Substring($iDetail) -match '人間の確認で見つかった点' -and $md.Substring($iDetail) -match '人間を待った時間' -and $md.Substring($iDetail) -match '受け入れ後に立った問題の件数' -and $md.Substring($iDetail) -match 'Best of N の選ばれなかった案') $md
Check 'markdown-null-says-no-record-not-zero' ($md -match '記録なし' -and $md -notmatch '(?m)^\| 合意後の改訂件数 \| 0 ') $md

# --- the script does not write into the goal directory -----------------------------------------------------------------------
$g = New-Goal
Write-Event $g 'w1' '2026-12-01T10:00:00' 'state' (Wait-Change '-' '人間: A')
$before = @(Get-ChildItem -LiteralPath $g -Recurse -File | ForEach-Object { $_.FullName + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks }) -join "`n"
$null = Invoke-Lm $g 'markdown'
$null = Invoke-Lm $g 'json'
$after = @(Get-ChildItem -LiteralPath $g -Recurse -File | ForEach-Object { $_.FullName + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks }) -join "`n"
Check 'read-only' ($before -eq $after) "$before`n---`n$after"

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

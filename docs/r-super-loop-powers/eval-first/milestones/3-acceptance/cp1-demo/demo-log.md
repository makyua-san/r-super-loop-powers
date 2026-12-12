# CP1 実演ログ

- 一時ディレクトリ: C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a
- 開始: 2026-12-12 11:58:13

- 注: この実演のゲート判定ファイル(`gate-decision.md` の機械欄)と提出文書の「操作記録」節は、**台本が書いた実演用のテストデータ**で、本物のゲートFable の判定ではない(`cp1-demo.ps1` の `Write-Gate`)。

## (1)(2) 評価計画を書き、検査で欠落を拒否・合格を確かめる

- 前提の事実確認: `$PSVersionTable.PSVersion` = 5.1.26100.10248(2026-12-12 に実行。計画の assumptions A1 の evidence に記載)

### 欠けた計画(必須の基準 0 件・前提の証拠が空)

`eval-plan.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -Stage plan` -> exit 1

```
MISSING: assumptions[0].evidence: must be a non-empty string (an assumption needs evidence and a date)
MISSING: criteria: at least one criterion must have required=true
MISSING: milestones.1-count-lines.criteria: at least one required criterion is needed
STATUS: INCOMPLETE
REASON: the evaluation plan has 3 problem(s) at stage plan
```

### 計画なしでは実装を始められない(loop-log -SetPhase milestone-implementation)

`loop-log.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -SetPhase milestone-implementation` -> exit 1

```
STATUS: REFUSED
REASON: the evaluation plan is incomplete: assumptions[0].evidence: must be a non-empty string (an assumption needs evidence and a date); criteria: at least one criterion must have required=true; milestones.1-count-lines.criteria: at least one required criterion is needed
```

### 完成した計画

`eval-plan.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -Stage plan` -> exit 0

```
STATUS: OK
```

- 評価計画を書くのにかかった時間: 2026-12-12 11:54:55 に書き始め、2026-12-12 11:58:18 に検査が通った(このログは題材を直した 2 回目の実行のもの。1 回目の実行では 11:56:21 に合格しており、書き始めから約 1 分半。この時間には実演の台本全体を書く時間を含み、評価計画は見本の型から作った)

## (3a)(4a) 合意を固定 → 実装 → 採点 pass → 受け入れの判定 AUTO


### 合意の固定(A-8 の後)

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Snapshot -Version 1` -> exit 0

```
STATUS: OK
```

### 実装の開始(計画あり)

`loop-log.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -SetPhase milestone-implementation` -> exit 0

```
STATUS: OK
```

### E1 の疎通確認(-Probe)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Milestone 1-count-lines -Probe` -> exit 0

```
PROBE: E1 passed exit=0
EVIDENCE: eval-runs/1-count-lines/probes/E1-20261212115822.json
STATUS: OK
```

### 実装開始の検査(環境 ready・疎通記録)

`eval-plan.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -Stage implementation -Milestone 1-count-lines` -> exit 0

```
STATUS: OK
```

### 採点(Opus が実行)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Milestone 1-count-lines` -> exit 0

```
STATUS: OK
SCORE: 100
TRIAL: 1
VERDICT: pass
RUN_FILE: eval-runs/1-count-lines/1.json
```

### 見せない確認項目つきで確かめる(-IncludeHoldout)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Milestone 1-count-lines -IncludeHoldout` -> exit 0

```
STATUS: OK
SCORE: 100
TRIAL: 1
VERDICT: pass
RUN_FILE: eval-runs/1-count-lines/1.json
HOLDOUT: 1/1 passed
HOLDOUT_BLOCKS_ACCEPTANCE: false
```

### 受け入れの判定(-Check)

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Checkpoint 1-count-lines -Check` -> exit 0

```
ROUTE: AUTO
COND_MODE: ok
COND_EVAL: ok
COND_DIFF: ok
COND_HUMAN_REVIEW: ok
COND_IRREVERSIBLE: none
EVIDENCE: eval-runs/1-count-lines/1.json
STATUS: OK
```

### 合意後に止める条件を書き換えた場合(maxTrials 3 -> 2)

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Checkpoint 1-count-lines -Check` -> exit 0

```
ROUTE: HUMAN
COND_MODE: ok
COND_EVAL: 1-count-lines: the latest run was measured by other criteria (criteriaHash differs)
COND_DIFF: the plan changed since agreement version 1: differs in stop
COND_HUMAN_REVIEW: ok
COND_IRREVERSIBLE: none
HASH_DIFF: stop
EVIDENCE: eval-runs/1-count-lines/1.json
HUMAN_REASON: COND_EVAL: 1-count-lines: the latest run was measured by other criteria (criteriaHash differs)
HUMAN_REASON: COND_DIFF: the plan changed since agreement version 1: differs in stop
STATUS: OK
```

(注: この確認のあと、台本は評価計画を書き換える前の内容に戻してから次の記録を行った。`cp1-demo.ps1` の `W ... $keep` の行)

### 受け入れの記録(-RecordAuto)

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto -Checkpoint 1-count-lines -RecordAuto` -> exit 0

```
STATUS: OK
```

### 事後報告なしで確定へ進む

`loop-log.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -SetPhase finalization` -> exit 1

```
STATUS: REFUSED
REASON: human-report.md of 1-count-lines has no post report section (what was finalized / the AI check results / how to revert with git revert)
```

### 事後報告を書いてから確定へ進む

`loop-log.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\auto\docs\r-super-loop-powers\g -SetPhase finalization` -> exit 0

```
STATUS: OK
```

## (4b) 人間に見てほしい点がある → HUMAN


### 合意の固定

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human -Snapshot -Version 1` -> exit 0

```
STATUS: OK
```

### E1 の疎通確認(-Probe)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human -Milestone 1-count-lines -Probe` -> exit 0

```
PROBE: E1 passed exit=0
EVIDENCE: eval-runs/1-count-lines/probes/E1-20261212115901.json
STATUS: OK
```

### 採点

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human -Milestone 1-count-lines` -> exit 0

```
STATUS: OK
SCORE: 100
TRIAL: 1
VERDICT: pass
RUN_FILE: eval-runs/1-count-lines/1.json
```

### 受け入れの判定(-Check)

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human -Checkpoint 1-count-lines -Check` -> exit 0

```
ROUTE: HUMAN
COND_MODE: ok
COND_EVAL: ok
COND_DIFF: ok
COND_HUMAN_REVIEW: humanReview['1-count-lines'] has 1 item(s) for a human to review
COND_IRREVERSIBLE: none
EVIDENCE: eval-runs/1-count-lines/1.json
HUMAN_REASON: COND_HUMAN_REVIEW: humanReview['1-count-lines'] has 1 item(s) for a human to review
STATUS: OK
```

### HUMAN のときの自動記録は拒否される(-RecordAuto)

`acceptance-check.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\human -Checkpoint 1-count-lines -RecordAuto` -> exit 1

```
ROUTE: HUMAN
COND_MODE: ok
COND_EVAL: ok
COND_DIFF: ok
COND_HUMAN_REVIEW: humanReview['1-count-lines'] has 1 item(s) for a human to review
COND_IRREVERSIBLE: none
EVIDENCE: eval-runs/1-count-lines/1.json
HUMAN_REASON: COND_HUMAN_REVIEW: humanReview['1-count-lines'] has 1 item(s) for a human to review
STATUS: REFUSED
REASON: the route is HUMAN: nothing was written
```

## (3b) わざと失敗させて止まる: plateau(停滞)


### E1 の疎通確認(-Probe)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau -Milestone 1-count-lines -Probe` -> exit 0

```
PROBE: E1 passed exit=0
EVIDENCE: eval-runs/1-count-lines/probes/E1-20261212115915.json
STATUS: OK
```

### 試行 1(壊れた実装を少しずつ変える)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau -Milestone 1-count-lines` -> exit 1

```
STATUS: FAILED
SCORE: 0
TRIAL: 1
VERDICT: continue
RUN_FILE: eval-runs/1-count-lines/1.json
```

### 試行 2(壊れた実装を少しずつ変える)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau -Milestone 1-count-lines` -> exit 1

```
STATUS: FAILED
SCORE: 0
TRIAL: 2
VERDICT: continue
RUN_FILE: eval-runs/1-count-lines/2.json
```

### 試行 3(壊れた実装を少しずつ変える)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau -Milestone 1-count-lines` -> exit 1

```
STATUS: FAILED
SCORE: 0
TRIAL: 3
VERDICT: plateau
RUN_FILE: eval-runs/1-count-lines/3.json
```

### 止まった後に成果物を変えて続けようとする

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\plateau -Milestone 1-count-lines` -> exit 1

```
STATUS: REFUSED
REASON: stopped at run 3 (plateau); resuming needs a decision
SCORE: 記録なし
STOPPED_RUN: 3
STOP_REASON: plateau
TRIAL: 3
VERDICT: plateau
```

## (3c) わざと失敗させて止まる: max-trials(試行の上限)


### E1 の疎通確認(-Probe)

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\maxtrials\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\maxtrials -Milestone 1-count-lines -Probe` -> exit 0

```
PROBE: E1 passed exit=0
EVIDENCE: eval-runs/1-count-lines/probes/E1-20261212115939.json
STATUS: OK
```

### 試行 1

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\maxtrials\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\maxtrials -Milestone 1-count-lines` -> exit 1

```
STATUS: FAILED
SCORE: 0
TRIAL: 1
VERDICT: continue
RUN_FILE: eval-runs/1-count-lines/1.json
```

### 試行 2

`eval-run.ps1 -GoalDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\maxtrials\docs\r-super-loop-powers\g -WorkDir C:\Users\makyu\AppData\Local\Temp\cp1demo-097b776951d342e28c5e28ea9af3e21a\maxtrials -Milestone 1-count-lines` -> exit 1

```
STATUS: FAILED
SCORE: 0
TRIAL: 2
VERDICT: max-trials
RUN_FILE: eval-runs/1-count-lines/2.json
```

- 終了: 2026-12-12 11:59:52

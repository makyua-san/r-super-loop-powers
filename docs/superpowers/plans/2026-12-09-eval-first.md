# eval-first Implementation Plan

> **For agentic workers:** このハーネスでは MVP のマイルストーン単位で実装役(`r-super-loop-powers:builder`)に委譲する。各マイルストーンの中のタスクを順に TDD で進める。Steps use checkbox (`- [ ]`) syntax for tracking. コミットは実装役ではなくオーケストレーター(Opus)が B-6 PASS 後に行う。

**Goal:** ゴールループに、評価計画(5 要素)の必須化・Opus が起動する評価の実行と止める条件・確認依頼の分離と MVP の条件付き受け入れ省略・見本の必須化・Best of N・成績表を入れる。

**Architecture:** 新しい正本 `eval-plan.md`(JSON フェンス 1 つ)をゴール直下に置き、副作用の無い共通関数 `bin/eval-common.ps1` を 5 本の CLI(`eval-plan.ps1` / `eval-run.ps1` / `acceptance-check.ps1` / `best-of-n.ps1` / `loop-metrics.ps1`)と既存の入口(`loop-log.ps1` / `impl-check.ps1 -Prepare` / `parallel.ps1` の準備)が共有する。手順は新しい `references/evaluation.md` に置き、SKILL.md・workflow-a/b からは指し示すだけにする。適用は state.md に `eval-contract: 1` があるゴールだけ。

**Tech Stack:** Windows PowerShell 5.1、Markdown、JSON(`ConvertFrom-Json`)、既存のテスト形式(`tests/*.tests.ps1`)。

**Spec:** `docs/superpowers/specs/2026-12-09-eval-first-design.md`(5 章・9 章が決定事項)

## Global Constraints

- PowerShell 5.1 で動く(`ConvertFrom-Json -AsHashtable` 不可・`?:` `??` 不可)。ファイルの読み書きは UTF-8(BOM なし)・LF。
- CLI の出力は既存と同じ KV 行(`STATUS: OK | INCOMPLETE | REFUSED | FAILED` と `REASON:` `NEXT:` など)。終了コード: OK=0、それ以外は非 0。
- `skills/r-super-loop-powers/SKILL.md` は LF 換算 24576 バイト以下(`tests/skill-layout.tests.ps1`)。ゲート保護ルールは削らない。
- 1 回の確認(検証コマンド)に 10 分を超えるものを入れない。
- テストは実モデル・外部サービスを呼ばない。一時ディレクトリの題材で検査する。
- `eval-contract: 1` の無い既存ゴールの挙動は変えない(入口検査・ACCEPT 検査・自動省略のすべて)。
- 条件付きの省略は MVP かつ `acceptance: conditional` のときだけ。高信頼・`always-human` は常に HUMAN。このゴール(`eval-first`)自身の評価計画は `always-human`。
- 自動で確定する範囲は作業ブランチの確定コミットと手元の main へのマージまで。push しない。
- 記録が無い数字は「記録なし」と出す(0 にしない)。
- テンプレートを足したら `scripts/sync-templates.ps1 -Mode Verify` が通るよう Codex 版にも複写する(手順への組み込みはしない)。

## Review Focus

- 評価計画の JSON フェンスが 2 つある・壊れている・BOM 付き → `INCOMPLETE` で該当理由を出し、例外で落ちない(M1 Task 1 にテスト `plan-two-fences` `plan-broken-json` `plan-bom`)。
- `loop-log.ps1 -Set 'phase=milestone-implementation'` や `-Clear` 経由の遷移 → 名前付き `-SetPhase` と同じく検査される(M1 Task 2 `gate-via-set`)。
- 成果物を変えずに `eval-run.ps1` を繰り返す → 試行数が増えず、停滞にも打ち切りにもならない(M2 Task 1 `same-fingerprint-not-counted`)。
- B-6 の判定ファイルに凡例として `PASS` や `agreementDiff: none` が書いてあるだけ → 機械欄(JSON フェンス)以外は読まない(M3 Task 2 `legend-only-pass`)。
- 記録ファイルが 1 つも無いゴールで成績表を出す → 全項目「記録なし」で `STATUS: OK`(M5 Task 1 `empty-goal`)。

---

## M1 — 評価計画の型・検査・入口・記録形式

### Task 1: 評価計画の型と検査(`eval-common.ps1` / `eval-plan.ps1`)

**Files:**
- Create: `skills/r-super-loop-powers/templates/eval-plan.md`
- Create: `skills/r-super-loop-powers/bin/eval-common.ps1`
- Create: `skills/r-super-loop-powers/bin/eval-plan.ps1`
- Copy: `skills-codex/r-super-loop-powers/templates/eval-plan.md`(`scripts/sync-templates.ps1` の方式)
- Test: `tests/eval-plan.tests.ps1`

**Interfaces:**
- Produces:
  - `Read-EvalPlan([string]$GoalDir) -> [pscustomobject]@{ Ok=[bool]; Plan=<object|null>; Errors=[string[]]; Path=[string] }`(`eval-plan.md` の唯一の ```` ```json ```` フェンスを読む)
  - `Test-EvalPlan($Plan, [string]$Stage /* plan|implementation */, [string]$Milestone) -> [string[]]`(欠けた・不正な項目の一覧。空なら合格)
  - `Test-EvalContract([string]$GoalDir) -> [bool]`(state.md に `eval-contract: 1`)
  - `Get-FileHashHex([string]$Path) -> [string]`(SHA256 小文字 16 進)
  - CLI: `eval-plan.ps1 -GoalDir <dir> -Stage plan|implementation [-Milestone <n-名前>]` → `STATUS: OK` か `STATUS: INCOMPLETE` + `MISSING: <項目>` 行(複数)。`eval-contract` の無いゴールは `STATUS: OK` + `SKIPPED: no eval-contract`。
- JSON の必須キー(spec 5.2): `schemaVersion`(=1)/ `acceptance`(`conditional|always-human`)/ `assumptions[]`{`id`,`claim`,`evidence`,`checkedAt`,`result`,`recheckWhen`} / `criteria[]`{`id`,`frameCriterion`(Goal Frame の承認基準番号),`required`(bool),`command`,`expect`(`exit0` か文字列),`timeoutSec`(≤600)} / `environment[]`{`id`,`prepare`,`probe`(疎通確認コマンド),`status`(`planned|ready`),`needsHuman`(bool)} / `stop`{`minGain`(既定 1),`plateauRuns`(既定 2),`maxTrials`(既定 3)} / `humanReview`{`<Checkpoint 名>`: [文字列…]}(空配列可、キー自体は必須)/ `mock`{`status`(`required|not-applicable`),`target`,`artifacts[]`,`confirmedRef`,`reason`} / `holdout[]`(任意){`id`,`path`,`criterion`} / `milestones`{`<n-名前>`: {`criteria`: [id…], `environment`: [id…], `operations`: [文字列…]}}

- [ ] **Step 1: 失敗するテストを書く** — `tests/eval-plan.tests.ps1`(既存 `tests/loop-log.tests.ps1` の `Check` / `W` / `Get-Text` の形)。検査名と期待:
  - `plan-ok`: テンプレートの見本どおりに埋めた計画 → `STATUS: OK`
  - `missing-assumptions` / `missing-criteria` / `missing-environment` / `missing-stop` / `missing-humanReview`: 各キー欠落 → `INCOMPLETE` と `MISSING:` にそのキー
  - `placeholder-rejected`: 値に `<` で始まる雛形の文字列 → `INCOMPLETE`
  - `unknown-id`: `milestones.*.criteria` に存在しない ID → `INCOMPLETE`
  - `duplicate-id`: 同じ `criteria.id` が 2 つ → `INCOMPLETE`
  - `assumption-needs-evidence`: `evidence` か `checkedAt` が空 → `INCOMPLETE`
  - `timeout-over-10min`: `timeoutSec` 601 → `INCOMPLETE`
  - `impl-needs-ready`: `-Stage implementation -Milestone 2-x` で、その milestone の environment が `planned` → `INCOMPLETE`。`plan` では OK
  - `mock-required-unconfirmed`: `mock.status=required` で `confirmedRef` 空 → `-Stage implementation` で `INCOMPLETE`
  - `mock-na-needs-reason`: `not-applicable` で `reason` 空 → `INCOMPLETE`
  - `no-contract-skipped`: state.md に `eval-contract` 無し → `STATUS: OK` と `SKIPPED:`
  - Review Focus: `plan-two-fences` `plan-broken-json` `plan-bom`(BOM 付きは読めて OK)
- [ ] **Step 2: 実行して失敗を確かめる** — `powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1` → FAIL(スクリプトが無い)
- [ ] **Step 3: テンプレートと関数と CLI を実装する** — テンプレートは説明(各キーの意味を 1 行ずつ)+ 画面の無い小さな作業の見本 JSON(基準 1〜2 個・環境 1 行)。spec 5.2 の「小さなゴールでは短く書ける」を見本で示す
- [ ] **Step 4: 実行して合格を確かめる** — 同コマンド → `ALL PASS`
- [ ] **Step 5: 同期** — `powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify` → 合格(`Copy` は複写先の全 Markdown を消してから写すので使わず、対象ファイルだけを手で反映してから Verify。tech-assessment.md M1)

### Task 2: 入口での拒否(`loop-log.ps1` / `impl-check.ps1 -Prepare` / `parallel.ps1`)

**Files:**
- Modify: `skills/r-super-loop-powers/bin/loop-log.ps1`(「0. design.md gate」の後に評価計画の検査を足す)
- Modify: `skills/r-super-loop-powers/bin/impl-check.ps1`(`-Prepare` の先頭)
- Modify: `skills/r-super-loop-powers/bin/parallel.ps1`(準備の検査のまとまり)
- Test: `tests/loop-log.tests.ps1`・`tests/impl-check.tests.ps1`・`tests/parallel.tests.ps1` に追加

**Interfaces:**
- Consumes: `Read-EvalPlan` / `Test-EvalPlan` / `Test-EvalContract`(Task 1)
- Produces: `loop-log.ps1` は更新後の phase が `milestone-implementation` か `parallel` になるとき(`-SetPhase`・`-Set 'phase=…'` のどちらでも)、`eval-contract: 1` があれば `Test-EvalPlan -Stage plan` を行い、不合格なら `STATUS: REFUSED` + `NEXT: eval-plan.ps1 -GoalDir … -Stage plan` で何も書かない(state・call-log・印のすべて)。`impl-check.ps1 -Prepare` と `parallel.ps1` 準備は `-Stage implementation -Milestone <対象>` で同じく拒否
- [ ] **Step 1: 失敗するテストを書く** — `loop-log`: `gate-eval-missing`(contract あり・eval-plan 無し → REFUSED、state も call-log も不変)、`gate-via-set`(`-Set 'phase=milestone-implementation'` でも REFUSED)、`gate-no-contract`(contract 無し → 従来どおり OK)、`gate-eval-ok`。`impl-check`: `prepare-eval-incomplete` → REFUSED。`parallel`: `prepare-eval-incomplete` → 作業ツリーを作らず REFUSED
- [ ] **Step 2: 実行して失敗を確かめる** — 3 つのテストファイル → FAIL
- [ ] **Step 3: 実装する**
- [ ] **Step 4: 実行して合格を確かめる** — 3 つとも `ALL PASS`、既存の検査も合格

### Task 3: 記録形式(events・check.json)と A-0 での契約の記入

**Files:**
- Modify: `skills/r-super-loop-powers/bin/loop-log.ps1`(状態変更のたびに `events/<yyyyMMddHHmmss>-<8 桁の乱数>.json`)
- Modify: `skills/r-super-loop-powers/bin/impl-check.ps1`(`-SaveReport` 時に `impl-runs/<label>.check.json`)
- Test: `tests/loop-log.tests.ps1`・`tests/impl-check.tests.ps1` に追加

**Interfaces:**
- Produces: event JSON = `{ "id", "at" (ISO 8601), "kind": "state"|"call", "changes": {欄: [旧, 新]}, "who", "purpose" }`。待ちの開始・解消は `changes.待ち` で分かる。check JSON = `{ "label", "at", "status", "changedFiles": [...] }`。従来の call-log 行は変えない
- [ ] **Step 1: テストを書く** — `event-written-on-set`・`event-not-written-on-refused`・`event-wait-open-close`・`check-json-saved`
- [ ] **Step 2〜4: 失敗確認 → 実装 → `ALL PASS`**

### Task 4: 手順書(M1 分)

**Files:**
- Create: `skills/r-super-loop-powers/references/evaluation.md`(1. 評価計画の作り方と承認の流れ。A-0 で `loop-log.ps1 -Set 'eval-contract=1'` を書く / A-4 で Opus が書き技術PM が測り方・環境・止める条件を具体化、代理Fable が承認、高信頼は人間 / A-5 submission に添付・A-6 Goal Gate が確認・A-8 承認資料に含める。2. 最初のマイルストーンで環境を準備し `status: ready` にする。否定リストに触れる準備は `needsHuman` で人間へ)
- Modify: `skills/r-super-loop-powers/references/workflow-a.md`(A-0・A-4・A-5・A-6・A-8 に evaluation.md への 1 行の参照)、`templates/approval-submission.md`(評価計画の欄)
- Modify: `skills/r-super-loop-powers/SKILL.md`(description を縮約。ディレクトリ契約に `eval-plan.md`・`eval-runs/`・`events/`・`agreement/`・`follow-ups/` を足し、「起動時チェック 9」に「評価は `references/evaluation.md`」を 1 行)
- Test: `tests/skill-layout.tests.ps1` に `evaluation-ref`(evaluation.md が存在し、SKILL.md と workflow-a.md が参照している)
- [ ] **Step 1〜4: テストを足す → 失敗 → 書く → `skill-layout` が `ALL PASS`(容量の検査を含む)**

M1 の完了を示す検証: `tests\eval-plan.tests.ps1`・`loop-log`・`impl-check`・`parallel`・`skill-layout` がすべて `ALL PASS`、`sync-templates.ps1 -Mode Verify` 合格。

---

## M2 — 評価の実行・採点・止める条件・見せない確認項目

### Task 1: `eval-run.ps1`

**Files:**
- Create: `skills/r-super-loop-powers/bin/eval-run.ps1`
- Modify: `skills/r-super-loop-powers/bin/eval-common.ps1`(指紋・履歴・停止判定の関数)
- Test: `tests/eval-run.tests.ps1`

**Interfaces:**
- Produces:
  - `Get-ArtifactFingerprint([string]$WorkDir) -> [string]`(HEAD の SHA + `git status --porcelain --untracked-files=all` の各パスの内容ハッシュを連結して SHA256)
  - `Get-StopVerdict($History /* 同じ milestone・同じ criteriaHash の run の配列 */, $Stop) -> 'continue'|'pass'|'plateau'|'max-trials'|'incomplete'`
  - CLI: `eval-run.ps1 -GoalDir <dir> -WorkDir <root> -Milestone <n-名前> [-Probe] [-IncludeHoldout]`。対象 milestone の criteria の `command` を `timeoutSec` 付きで順に実行し、`eval-runs/<milestone>/<run番号>.json`(`{ run, at, fingerprint, criteriaHash, results:[{id,required,exit,passed,outputPath,elapsedSec}], score, verdict }`)と出力ファイルを保存。標準出力: `STATUS: OK|FAILED`、`SCORE: <0-100>`、`REQUIRED: <通過>/<全>`、`TRIAL: <n>`、`VERDICT: <上の 5 つ>`、`RUN_FILE:`。`-Probe` は environment の `probe` を実行して `status` の確認だけ行う(試行に数えない)
  - 点数 = 対象 criteria の合格率 × 100(小数 1 桁)。verdict: 必須が全通過 → `pass` / 時間切れ・起動不能がある → `incomplete` / 最高点の改善が `minGain` 未満の run が `plateauRuns` 回続く → `plateau` / 試行数が `maxTrials` に達した → `max-trials` / それ以外 `continue`
  - 試行の数え方(spec 9-3): 直前の run と fingerprint が同じなら新しい run 番号を振らずに結果を上書きせず `TRIAL:` は据え置き(`same-fingerprint-not-counted`)
- [ ] **Step 1: 失敗するテストを書く** — 題材は一時 git リポジトリと小さな `.ps1` コマンド。`all-pass`(VERDICT pass・SCORE 100)、`required-fail-not-averaged`(必須 1 件失敗・任意 3 件合格 → SCORE 75 でも VERDICT は continue、pass にならない)、`timeout-incomplete`、`missing-command-incomplete`、`plateau`(75→75.5→75.8 で plateau)、`max-trials`(3 回目で max-trials)、`same-fingerprint-not-counted`、`fingerprint-sees-untracked`(未追跡ファイルの追加で指紋が変わる)、`restart-keeps-count`(別プロセスで実行しても試行番号が続く)、`criteria-change-resets-history`(criteriaHash が変われば別系列)、`probe-not-a-trial`
- [ ] **Step 2〜4: 失敗確認 → 実装 → `ALL PASS`**

### Task 2: 見せない確認項目と手順書(M2 分)

**Files:**
- Modify: `skills/r-super-loop-powers/bin/eval-run.ps1`(`holdout[]` は `-IncludeHoldout` のときだけ実行。結果は `holdoutResults` に別記録し、score に含めない)
- Modify: `skills/r-super-loop-powers/references/evaluation.md`(3. B-3 後に Opus が `eval-run.ps1` で採点。実装役の自己検証は残すが根拠にしない / 4. 止める条件: plateau・max-trials は止めた記録を残して B-4 へ。再開には止めた理由に対応する decisions.md の記録が要る。閾値を無断で下げない / 5. 見せない確認項目: `evaluation/holdout/` に置き、実装依頼には ID と公開例だけ。「文脈を分けるだけで、見えない保証は無い」を明記。B-6 前に `-IncludeHoldout` で確かめ、結果を submission に載せる)
- Modify: `skills/r-super-loop-powers/references/workflow-b.md`(B-2 の検証コマンドは評価計画の criteria ID を参照、B-3 の後に `eval-run.ps1`、B-6 の submission に run ファイル、の 1 行ずつ)
- Modify: `skills/r-super-loop-powers/bin/resume-packet.ps1`(評価計画の所在・最新の verdict・止めた状態を再開パケットに載せる)
- Test: `tests/eval-run.tests.ps1` に `holdout-separate`・`holdout-not-in-score`、`tests/resume-packet.tests.ps1` に `packet-keeps-eval-stop`
- [ ] **Step 1〜4: テスト → 失敗 → 実装 → `ALL PASS`**

M2 の完了を示す検証: `eval-run`・`resume-packet`・M1 の全テストが `ALL PASS`。

---

## M3 — 確認依頼の分離・条件付きの省略・ACCEPT 検査(**CP1**)

### Task 1: 確認依頼の型と B-6 の機械欄

**Files:**
- Modify: `skills/r-super-loop-powers/templates/human-review-report.md`(「AI が確かめ済みの点と結果」表 = criteria ID・結果・run ファイル / 「人間に見てほしい点」= `humanReview` と差のある点 / 「見せない確認項目」= 文脈分離の注記つき / 省略時の「事後報告」節 = 確定した内容・確認結果・確定コミット・マージコミット・戻し方 `git revert`)。1〜2 画面に収める
- Modify: `skills/r-super-loop-powers/references/workflow-b.md` B-6(依頼文に「最後に次の JSON フェンスを 1 つ出せ: `{ "verdict": "PASS|REVISE|REPLAN|BLOCKED", "agreementDiff": "none|present|unknown", "irreversible": "none|present|unknown", "checkpoint": "<名>", "evidence": [run ファイル…] }`」と、比較元として `agreement/<版>/` を渡すことを足す)
- Copy: Codex 版テンプレート
- [ ] **Step 1: `sync-templates.ps1 -Mode Verify` と `skill-layout` が合格すること**

### Task 2: `acceptance-check.ps1`

**Files:**
- Create: `skills/r-super-loop-powers/bin/acceptance-check.ps1`
- Modify: `skills/r-super-loop-powers/bin/eval-common.ps1`(`Read-GateVerdict([string]$GateFile)` = 最後の JSON フェンスだけを読む)
- Test: `tests/acceptance-check.tests.ps1`

**Interfaces:**
- Consumes: `Read-EvalPlan`・`Get-ArtifactFingerprint`・`eval-runs/` の run JSON
- Produces:
  - `acceptance-check.ps1 -GoalDir <dir> -WorkDir <root> -Checkpoint <n-名前> -Check` → `ROUTE: AUTO|HUMAN`、`COND_EVAL: ok|<理由>`、`COND_DIFF: …`、`COND_HUMAN_REVIEW: …`、`COND_IRREVERSIBLE: …`、`STATUS: OK`
  - `-Snapshot -Version <n>`: A-8 承認時に goal-frame.md・eval-plan.md・mock の成果物を `agreement/<n>/` に複写し `agreement/<n>/hashes.json`(`criteria`・`humanReview`・`acceptance`・`stop` のハッシュ)を書く
  - `-RecordAuto`: `-Check` が AUTO のときだけ `milestones/<n>/acceptance.md` を書く(`ACCEPT` / `mode: conditional-auto` / 範囲 / 合意版 / 証拠 / 判定 / 4 条件 / 日時)。HUMAN なら `STATUS: REFUSED`
  - HUMAN になる条件: 強度が MVP でない / `acceptance` が `conditional` でない / `eval-contract` 無し / Checkpoint 範囲の必須 criteria の最新 run が pass でない・指紋が現在と違う / ゲートの `agreementDiff` か `irreversible` が `none` でない・機械欄が無い / `humanReview[<Checkpoint>]` が空でない / eval-plan の各ハッシュが `agreement/<最新版>/hashes.json` と違う / 宣言された `operations` に `needsHuman` の環境が含まれる
- [ ] **Step 1: 失敗するテストを書く** — `four-conditions-16`(4 条件の真偽 16 通りで AUTO は全真の 1 通りだけ)、`high-reliability-human`、`always-human`、`no-contract-human`、`stale-evidence`(run 後にファイル変更)、`other-checkpoint-evidence`、`gate-unknown`、`legend-only-pass`(本文に PASS の文字があるが JSON フェンスが無い → HUMAN)、`plan-changed-after-agreement`(criteria の期待値を変えた → HUMAN)、`threshold-lowered`(stop.minGain を変えた → HUMAN)、`record-auto-refused-on-human`、`record-auto-writes-accept`、`irreversible-unknown-when-material-missing`(submission の操作記録か変更ファイル一覧が無いと COND_IRREVERSIBLE が unknown で HUMAN)
- [ ] **Step 2〜4: 失敗確認 → 実装 → `ALL PASS`**

### Task 3: ACCEPT 検査・事後報告・follow-ups・手順書(M3 分)

**Files:**
- Modify: `skills/r-super-loop-powers/bin/loop-log.ps1`(`eval-contract: 1` のゴールで `-SetPhase finalization` のとき、現在の Checkpoint の `acceptance.md` に `ACCEPT` があり、`mode: conditional-auto` なら `acceptance-check.ps1 -Check` が AUTO であることを確かめる。無ければ REFUSED)
- Create: `skills/r-super-loop-powers/templates/follow-up.md`(発見内容・関連 Checkpoint・受け入れ方式・issue ID(人間の確認後に記入))
- Modify: `skills/r-super-loop-powers/references/evaluation.md`(6. B-7 は省略時も作る / 7. B-8 の前に `acceptance-check.ps1 -Check`。AUTO なら `-RecordAuto` → 待ちを置かず B-10 → 確定コミット → 作業ブランチなら手元の main へマージ(push しない)→ 事後報告を human-report.md に追記し、人間には 3 行で知らせる / HUMAN なら理由の点だけを依頼に載せる / 8. あとで見つかった問題は `follow-ups/` に書き、外部起票は人間の確認後)
- Modify: `skills/r-super-loop-powers/references/workflow-b.md`(B-7・B-8・B-10 に 1 行ずつ参照)、`references/workflow-a.md` A-8(承認後に `acceptance-check.ps1 -Snapshot -Version 1`)
- Modify: `skills/r-super-loop-powers/SKILL.md` ゲート保護ルール 3 に「conditional-auto の ACCEPT は `acceptance-check.ps1` の記録だけ」を短く足す
- Test: `tests/loop-log.tests.ps1` に `finalize-needs-accept`・`finalize-no-contract-unchanged`、新 `tests/eval-flow.tests.ps1`(評価計画なしで開始拒否 → 計画を置く → eval-run pass → ゲート機械欄 → `-Check` AUTO → `-RecordAuto` → finalization 許可。もう 1 本は humanReview ありで HUMAN)
- [ ] **Step 1〜4: テスト → 失敗 → 実装 → `ALL PASS`**

M3 の完了を示す検証: 全テスト `ALL PASS`、`sync-templates`・`sync-roles` の Verify 合格。

**CP1 の実演(Opus が行い、評価パッケージに載せる)**: 一時ディレクトリに画面の無い小さな CLI 題材(例: 指定フォルダの `.md` の行数を数える PowerShell スクリプト)を置き、(1) 評価計画を書く(前提の事実確認 = PowerShell の版を `$PSVersionTable` で確かめた記録を含む。書くのにかかった時間を計る)(2) `eval-plan.ps1` で欠落の拒否と合格 (3) `eval-run.ps1` で pass と、わざと失敗させて plateau / max-trials (4) `acceptance-check.ps1` で AUTO と HUMAN の両方(テスト用データ)。CP1 の確認依頼そのものを新しい型で出す。

---

## M4 — 見本の必須化・Best of N(**CP2**)

### Task 1: 見本の必須化

**Files:**
- Modify: `skills/r-super-loop-powers/references/evaluation.md`(9. 見本: ヒアリング中に早い見本、A-4 の終わりが最終期限。対象は画面・CLI 出力・レポート・AI の出力例。`mock.status` と確認記録 `confirmedRef`(hearing-log のラウンド)。対象外は理由。合意済みの形を変えるときは確かめ直す)
- Modify: `skills/r-super-loop-powers/references/hearing.md`(見本の節に evaluation.md への 1 行)、`references/workflow-a.md` A-4・A-6(Goal Gate の観点に「見本が要る作業で確認記録があるか / 対象外の理由が妥当か」)
- Test: M1 Task 1 の `mock-*` 検査が既にある。`tests/eval-plan.tests.ps1` に `mock-artifact-changed`(`artifacts` のハッシュを記録し、ファイルが変わったら `-Stage implementation` で INCOMPLETE)を足す
- [ ] **Step 1〜4: テスト → 失敗 → 実装 → `ALL PASS`**

### Task 2: `best-of-n.ps1`

**Files:**
- Create: `skills/r-super-loop-powers/bin/best-of-n.ps1`
- Test: `tests/best-of-n.tests.ps1`

**Interfaces:**
- Produces:
  - `best-of-n.ps1 -GoalDir <dir> -Id <bon-id> -Init -Variants '<名>=<model>|<指示の違い>', …`(N≥2 必須)→ `hearing/bon-<id>/manifest.json`(`{ id, createdAt, common, variants:[{name, model, instruction, dir, startedAt, finishedAt, files:[{path,sha256}]}], selected, selectedRef, usage }`)と各案のフォルダを作る。`STATUS: OK`、`DIR:` 行
  - `-Collect`: 各案のフォルダのファイルの指紋と終了時刻を manifest に記録。案のフォルダが空なら `STATUS: INCOMPLETE`
  - `-Compare`: `hearing/bon-<id>/compare.html` を作る(案を同じ幅で横に並べ、各案の model・指示の違い・向く用途・未検証の点を見出しに出す。HTML の中身は各案の `index.html` か `.md` を iframe/pre で埋める)
  - `-Select <名> -Ref '<hearing-log のラウンド>'`: `selected` を記録。不採用の案は残す(削除しない)
- 手順(evaluation.md 10.): 点数をつけにくい選択に限る。Opus が共通の要件と変える軸を固定し、Agent ツールで案ごとに `model` と指示を変えたサブエージェントに、自分のフォルダだけへ書かせる。比較のページを人間に見せ(公開しない)、選択をヒアリング記録に残す。費用は取れたときだけ `usage` に
- [ ] **Step 1: 失敗するテストを書く** — `init-needs-two`(1 案 → FAILED)、`init-records-model-and-instruction`、`collect-fingerprints`、`collect-empty-incomplete`、`compare-html-lists-differences`(各案の model と指示が HTML に出る)、`select-keeps-losers`
- [ ] **Step 2〜4: 失敗確認 → 実装 → `ALL PASS`**

### Task 3: CP2 の選択の反映

- [ ] CP2 で利用者が選んだ確認依頼の形を `templates/human-review-report.md`(M3 Task 1)へ反映し、`sync-templates.ps1 -Mode Verify` と `skill-layout` を通す。

**CP2 の実演**: 同じ事実(CP1 の題材の評価結果)を載せた確認依頼の見本 2 案(A = 表中心・Haiku / B = 確認行動中心・Sonnet など、モデルと指示を変える)を `best-of-n.ps1` で作り、`compare.html` を利用者に見せて選んでもらう(10 分以内)。

---

## M5 — 成績表・通しの確認・仕上げ(**CP3・最終**)

### Task 1: `loop-metrics.ps1`

**Files:**
- Create: `skills/r-super-loop-powers/bin/loop-metrics.ps1`
- Test: `tests/loop-metrics.tests.ps1`

**Interfaces:**
- Consumes: `call-log.md`・`hook-log.md`・`hearing-log.md`・`events/*.json`・`impl-runs/*.check.json`・`milestones/*/gate-decision.md`(機械欄)・`milestones/*/acceptance.md`・`eval-runs/**`・`follow-ups/*.md`・`hearing/bon-*/manifest.json`・`parallel-log.md`
- Produces: `loop-metrics.ps1 -GoalDir <dir> -Format markdown|json`(標準出力)。spec 5.9 の表の 4 物差し × 先頭の数字と詳細。各値は `{ value, unit, numerator, denominator, source, range, note }`。取れない値は `value: null` と `note: 記録なし(<理由>)`。markdown は物差しごとに先頭の 1〜2 個を表にし、詳細を折りたたまずに下に並べる
- [ ] **Step 1: 失敗するテストを書く** — 題材のゴール記録を一時ディレクトリに作る: `hearing-rounds`(ラウンド見出しの数)、`time-to-agreement`(A-1a 開始〜強度確定の call-log 時刻差)、`first-check-pass-rate`、`gate-revise-count`、`human-review-items`、`wait-time-from-events`(未解消の待ちは「解消前」と注記)、`followups-by-mode`、`zero-denominator`、`empty-goal`(すべて「記録なし」で OK)、`duplicate-event-ignored`、`old-format-partial`(events が無い旧ゴールは call-log だけで出せる数字を出す)、`markdown-headline-first`、`each-yardstick-has-a-value`(このゴール相当の題材記録で 4 物差しそれぞれに value が null でない数字が 1 つ以上)
- [ ] **Step 2〜4: 失敗確認 → 実装 → `ALL PASS`**

### Task 2: 仕上げ

**Files:**
- Modify: `skills/r-super-loop-powers/references/workflow-b.md` Learning 1(retro の観測欄に `loop-metrics.ps1 -Format markdown` の出力を貼る)、`references/evaluation.md`(11. 成績表)
- Modify: `README.md`(新しいスクリプト 5 本と `eval-plan.md` の説明、v0.14 の変更点)、`.claude-plugin/plugin.json` と `marketplace.json` の version を `0.14.0`
- Modify: `skills/r-super-loop-powers/policy.md`(ループ強度の表に「評価計画: 両強度で必須 / 受け入れ: MVP は条件付き省略可」の行。責任分担に `eval-run.ps1` の採点)
- Test: `skill-layout`(容量)、全テスト
- [ ] **Step 1: 全テストを走らせる**

```powershell
Get-ChildItem -LiteralPath tests -Filter '*.tests.ps1' | Sort-Object Name | ForEach-Object {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $_.FullName | Select-String 'FAIL|ALL PASS'
    if ($LASTEXITCODE -ne 0) { throw $_.FullName }
}
```
期待: すべて `ALL PASS`
- [ ] **Step 2: 同期の確認** — `scripts\sync-templates.ps1 -Mode Verify`・`scripts\sync-roles.ps1 -Mode Verify` 合格

**CP3 の実演**: `loop-metrics.ps1 -GoalDir docs\r-super-loop-powers\eval-first -Format markdown` をこのゴール自身の記録で出し、利用者に数字の採否を見てもらう(A1)。承認基準 1〜9 との対応表を評価パッケージに載せる。 基準 8 の証拠は、取れない数字が「記録なし」と出たうえで 4 物差しそれぞれに実数が 1 つ以上出ていること。

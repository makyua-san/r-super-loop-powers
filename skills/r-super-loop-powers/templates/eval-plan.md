# 評価計画 — <goal-slug>

<!-- 保存先: goal 直下の eval-plan.md。作成者: Opus(A-4)。技術PMが測り方・環境・止める条件を具体化し、代理Fable(高信頼は人間)が承認する。JSON フェンスは 1 つだけ。`<` で始まる雛形の値を残さない。確認は `bin/eval-plan.ps1`。手順は `references/evaluation.md`。 -->

各キーの意味(1 行ずつ。`command` / `probe` / `prepare` は Windows PowerShell の文として別プロセスで実行される。`"..."` の中の `$` は展開されるので、そのまま渡したい文字列は `'...'` で囲む):

- `schemaVersion`: 形式の版。常に 1。
- `acceptance`: `conditional`(MVP のみ。条件が揃えば人間の受け入れを省ける)か `always-human`(常に人間が受け入れる)。
- `assumptions[]`: 評価が頼る前提。`claim` に主張、`evidence` に確かめた事実、`checkedAt` に確認日、`result` に結果、`recheckWhen` に再確認する場面。証拠と日付が無い前提は書けない。
- `criteria[]`: 機械で測る基準。`frameCriterion` は Goal Frame の承認基準の番号、`required` が true の基準は全部通らないと合格にならない(最低 1 件)、`command` は Opus が実行する確認、`expect` は `exit0` か期待する出力の文字列、`timeoutSec` は 1〜600 秒。
- `environment[]`: 確認に要る環境。`prepare` は準備、`probe` は疎通確認、`status` は `planned`(未準備)か `ready`(疎通確認済み)、`needsHuman` は準備に人間の確認が要るか(否定リストに触れる準備は true)、`probeRef` は疎通確認の記録ファイル(goal 直下からの相対パス。`ready` にするときに必須)。
- `stop`: 止める条件。`minGain`(これ未満の改善は停滞)、`plateauRuns`(停滞が続いたら止める回数)、`maxTrials`(試行の上限)。
- `humanReview`: Checkpoint ごとに人間に見てほしい点の一覧。無いときは明示的に `[]`(キー自体は必須)。
- `mock`: 見本。`status` は `required`(画面・CLI 出力・レポート・AI の出力例など)か `not-applicable`。`required` は `target` と `artifacts[]`(要素は `{"path": "相対パス", "sha256": "確認した版の SHA256(64 桁)"}`)を書き、人間に確かめた hearing-log のラウンドを `confirmedRef` に書く(実在するラウンドでなければ通らない。そのラウンドの本文に確かめた見本のパスと各 `sha256` の 64 桁を書く。書かれていなければ `mock-confirmation-stale` で止まる。見本を直したら新しいラウンドとハッシュが要る)。`not-applicable` は `reason` が要る。
- `holdout[]`(任意): 実装役に見せない確認項目。`id` / `path`(goal 直下からの相対パスの検査用 `.ps1`。例 `evaluation/holdout/h1.ps1`。exit 0 で合格、対応する `criterion` の `timeoutSec` を引き継ぐ)/ `criterion`(対応する基準の ID)。
- `milestones`: マイルストーン名(`<n>-<名前>`)ごとに、使う `criteria` の ID・`environment` の ID・宣言する `operations`(否定リストに触れうる操作。無ければ `[]`)。

小さな作業の見本(画面の無い作業。基準 1 個・環境 1 行で足りる。そのまま埋めて使える):

```json
{
  "schemaVersion": 1,
  "acceptance": "always-human",
  "assumptions": [
    {
      "id": "A1",
      "claim": "PowerShell 5.1 で動く",
      "evidence": "$PSVersionTable.PSVersion を実行して 5.1 と確認した",
      "checkedAt": "2026-12-10",
      "result": "確認済み",
      "recheckWhen": "実行環境を変えたとき"
    }
  ],
  "criteria": [
    {
      "id": "C1",
      "frameCriterion": "1",
      "required": true,
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests/count-lines.tests.ps1",
      "expect": "exit0",
      "timeoutSec": 60
    }
  ],
  "environment": [
    {
      "id": "E1",
      "prepare": "追加の準備は要らない(PowerShell 5.1 だけ)",
      "probe": "powershell -NoProfile -Command '$PSVersionTable.PSVersion.Major'",
      "status": "planned",
      "needsHuman": false,
      "probeRef": ""
    }
  ],
  "stop": { "minGain": 1, "plateauRuns": 2, "maxTrials": 3 },
  "humanReview": { "1-count-lines": [] },
  "mock": {
    "status": "not-applicable",
    "target": "",
    "artifacts": [],
    "confirmedRef": "",
    "reason": "画面も出力例も持たない内部の小さな作業のため"
  },
  "milestones": {
    "1-count-lines": { "criteria": ["C1"], "environment": ["E1"], "operations": [] }
  }
}
```

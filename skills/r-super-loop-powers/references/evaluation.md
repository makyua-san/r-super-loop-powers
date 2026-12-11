# 評価計画(eval-first)

SKILL.md の起動時チェック 9 から読まれる。ゴールの「どう確かめるか」を、実装を始める前に `eval-plan.md`(goal 直下)として書き、検査を通してから実装に入るための手順。正本の型は `templates/eval-plan.md`、検査は `bin/eval-plan.ps1`。適用は state.md に `- eval-contract: 1` があるゴールだけで、無い既存のゴールの手順・検査は変わらない。

## 1. 評価計画の作り方と承認の流れ

- **A-0(契約を書く)**: 新規ゴールの state.md を作るとき、最初から `- eval-contract: 1` の行を含める(雛形は SKILL.md の state.md フォーマット)。`loop-log.ps1 -Set` は存在しない欄を足さないので、作った後から書き足す手順にしない。契約のあるゴールでは `-Clear` / `-Set` で契約を外す更新は拒否される。評価の検査を外したいときは、人間が state.md を直接直す(AI は外さない)。
- **A-4(書く・具体化・承認)**: plan が書けたら、Opus が `templates/eval-plan.md` に従って `eval-plan.md` を書く。技術PM(実装アセスと同じ呼び出し)が測り方・環境・止める条件を具体化し、MVP は代理Fable が承認し、高信頼は人間が承認する。`bin/eval-plan.ps1 -GoalDir "<goal-dir>" -Stage plan` が `STATUS: OK` になるまで直す。空の `criteria` / `assumptions` / `environment` / `milestones` と、必須(`required: true`)の基準が 0 件の計画は通らない。空配列が許されるのは `humanReview` の各 Checkpoint だけ(キー自体は必須)。
- **A-5 / A-6 / A-8**: A-5 の submission に評価計画を添付する(`templates/approval-submission.md` の「評価計画」欄)。A-6 の Goal Gate の確認項目に「Goal Frame の各承認基準が、`criteria[].frameCriterion` か `humanReview` のどちらかに現れているか」を加える(機械では確かめない。ゲートFable が目で確かめる)。A-8 の承認資料にも評価計画を含める。
- **開始の拒否**: 契約のあるゴールは、評価計画が `-Stage plan` を通らないと `loop-log.ps1` が `phase` を `milestone-implementation` / `parallel` にする更新を拒否する(`-SetPhase` でも `-Set 'phase=…'` でも。拒否のときは state.md・call-log.md・events・再開の印のどれも書かない)。

## 2. 実装の開始と環境の準備

- 最初のマイルストーンで、評価に要る環境を準備して `status: ready` にする。疎通確認(`probe`)を実行した記録を `probeRef`(goal 直下からの相対パスの JSON)に置く。記録は `{ "envId", "probeHash"(probe コマンド文字列の SHA256), "at", "exitCode"(0), "outputPath" }`。M1 では Opus が実行結果から書く。M2 以降の `eval-run.ps1 -Probe` が同じ形式を作る。`probe` を書き換えると `probeHash` が合わなくなり、計画は通らない。
- `needsHuman: true` の環境(否定リストに触れる準備: 課金・外部への送信・認証など)は、AI は準備の提案までで、実行は人間の確認後。確認なしに `ready` にしない。
- **実装の開始は必ず `impl-check.ps1 -Prepare`(並行は `parallel.ps1 -Prepare`)を通る。** 契約のあるゴールでは、この入口が `-Stage implementation` の検査を行う(対象マイルストーンは state.md の `milestone`。ラベルからは推定しない。並行は指定した 2 つの両方)。環境が `ready` でない・疎通の記録が合わない・`mock.status` が `required` なのに `confirmedRef` が空、のどれかなら `STATUS: REFUSED` で何も書かずに止まる。これを通らない実装の開始は無い。

## 3. 記録の取り方

- 状態の変更と記帳のたびに `events/<日時>-<乱数>.json` が自動で残る(`kind`・`changes`(旧値と新値)・`who`・`purpose`・`milestone`・`checkpoint`・待ちの種別)。契約の有無に関わらず残る。手で書かない。
- `impl-check.ps1 -SaveReport` は `impl-runs/<label>.check.json`(`label`・`at`・`status`・`milestone`・`changedFiles`)を残す。最初の判定の記録は、再検査では上書きされない。
- 待ちの書き方: 人間の入力待ちは `-SetWait "人間: <内容>"`、並行中の待ちは従来どおり `並行中: …`。待ちの種別は events に `human` / `parallel` / `unknown` / `none` で残る。
- **B-6 の判定ファイル**: ゲートFable の判定は、各回 `milestones/<n>-<名前>/gate-decision-<連番>.md`(連番は 1 から)として残す。`gate-decision.md` は最新の結果として従来どおり残す(並行の `-Pass` も、人間の確認も、これを読む)。REVISE の後の再判定は、前の連番を上書きせず次の連番に保存する。

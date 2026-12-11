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

## 補. 記録の取り方(events と check.json)

- 状態の変更と記帳のたびに `events/<日時>-<乱数>.json` が自動で残る(`kind`・`changes`(旧値と新値)・`who`・`purpose`・`milestone`・`checkpoint`・待ちの種別)。契約の有無に関わらず残る。手で書かない。
- `impl-check.ps1 -SaveReport` は `impl-runs/<label>.check.json`(`label`・`at`・`status`・`milestone`・`changedFiles`)を残す。最初の判定の記録は、再検査では上書きされない。
- 待ちの書き方: 人間の入力待ちは `-SetWait "人間: <内容>"`、並行中の待ちは従来どおり `並行中: …`。待ちの種別は events に `human` / `parallel` / `unknown` / `none` で残る。
- **B-6 の判定ファイル**: ゲートFable の判定は、各回 `milestones/<n>-<名前>/gate-decision-<連番>.md`(連番は 1 から)として残す。`gate-decision.md` は最新の結果として従来どおり残す(並行の `-Pass` も、人間の確認も、これを読む)。REVISE の後の再判定は、前の連番を上書きせず次の連番に保存する。

## 3. 評価の実行と採点(B-3 の後・Opus)

- **採点は Opus が `bin/eval-run.ps1` で行う。** B-3 が `STATUS: OK` になった後に `eval-run.ps1 -GoalDir "<goal-dir>" -WorkDir "<対象プロジェクトのルート>" -Milestone "<n>-<名前>"` を実行する。実装役の自己検証(報告の `verification`)や、実装役が作った run ファイルは根拠にしない(残してよいが、採点には使わない)。
- 実行器は、対象 milestone の criteria の `command` を別の Windows PowerShell 5.1 プロセスで `timeoutSec` 付きに順に実行する(WorkDir 固定・標準出力と標準エラーを別ファイルに保存)。終了コード 0 が必須。`expect: exit0` はそれだけ、それ以外は出力にその文字列が含まれること(正規表現ではなく部分一致)。`command` は PowerShell の文として実行されるので、`"..."` の中の `$` は展開される(そのまま渡したい文字列は `'...'` で囲む)。実行器全体に 570 秒の予算があり、残りを各項目に割り当てる。
- 記録: `eval-runs/<n>-<名前>/<run番号>.json`(`results[]` に `required` / `passed` / `status`(`passed|failed|timeout|not-run|error`)、run 全体に `requiredPassed` / `optionalFailed` / `incompleteCount` / `score` / `verdict` / `trial`)と、出力ファイル(`outputs/`)。点数は対象 criteria の合格率(必須 1 件の失敗を任意の合格で薄めない: 必須が全部通るまで `pass` にならない)。
- **verdict の読み方**: `pass` は「必須が全通過」であって、任意の基準の失敗があっても `pass` になりうる(`optionalFailed` を run ファイルで見る。M3 の省略条件は verdict だけで決めない)。ただし起動できない・時間切れ・予算切れ・評価中に成果物が変わった・`needsHuman` の環境を使う、のどれか 1 件でもあれば(任意の基準でも)`incomplete` で、点数は「記録なし」。実測でない値を 0 点として数えない。順序は 実行不能・時間切れ → `incomplete`、必須全通過 → `pass`、停滞 → `plateau`、上限 → `max-trials`、残り → `continue`。
- **試行の数え方**: 比較の単位は milestone と `criteriaHash`(対象の基準・環境の測定条件(id / probe / needsHuman)・止める条件の閾値・holdout の定義と中身から作る)。成果物の指紋(追跡・未追跡ファイルの内容ハッシュ。`docs/r-super-loop-powers/` は含めない)が直前の run と同じなら新しい試行にしない: run 番号と試行数を増やさず、過去の結果を上書きせず、測り直しを `checks/<一意ID>.json`(同じ run 番号・`counted: false`)に残す(出力の保存・gate の保存・`-IncludeHoldout` の確認の後も同じ)。**内容を変えずにコミットしただけ(HEAD だけが変わる)なら同じ指紋なので、試行に数えない**。評価中に成果物が変わった結果は `incomplete`。
- **系列の切り替え**: 基準・閾値・holdout を変えると `criteriaHash` が変わり、別の系列として数え直す。そのとき新しい系列の最初の run に、直前の系列の `criteriaHash`・試行数・最新 verdict を `previousSeries` として残し、再開パケットにも出す。**基準・閾値の変更は decisions.md の記録と再承認が要り、記録なしの変更は不可**(閾値を無断で下げて止まりを避けない。実行器は変更を数え直すだけで、承認の有無は確かめない)。
- **疎通の確認(`-Probe`)**: `eval-run.ps1 ... -Probe` が環境の `probe` を実行し、`eval-runs/<n>-<名前>/probes/<環境ID>-<日時>.json`(`envId` / `probeHash` / `at` / `exitCode` / `outputPath`)を保存する。試行には数えない。成功した証拠のパスを Opus が環境の `probeRef` に書き、`status` を `ready` にする(実行器は計画ファイルを書き換えない)。`needsHuman: true` の環境の `-Probe` と、その環境を使う milestone の基準の実行は行わず、`incomplete`(理由 `needs-human`)として記録する。**AI は提案まで、実行は人間の確認後**。

## 4. 止める条件(plateau・max-trials)

- 初回は停滞 0 回。次回から、従来の最高点からの改善が `stop.minGain` 未満(同点・悪化を含む)なら停滞の連続回数を増やし、`plateauRuns` に達したら `plateau`。試行数が `maxTrials` に達したら `max-trials`。`incomplete` の実行は試行にも停滞にも数えない。
- `plateau` / `max-trials` の run は止めた記録(run 番号・理由・`criteriaHash`)になる。**止まったら B-4 へ**(エスカレーション)。止まった後に成果物を変えた実行は、`eval-run.ps1` が `STATUS: REFUSED` で断る。同じ成果物の再確認では止まりは解けない。
- **再開には、止めた run を名指しした decisions.md の記録が要る。** decisions.md の JSON フェンス 1 つに `{"evalResume":[{"milestone":"<n>-<名前>","run":<止めた run>,"reason":"plateau|max-trials","criteriaHash":"<止めた run の値>","decisionRef":"<B-4 の判断への参照>"}]}` を書く(run・理由・criteriaHash のどれかが違う、`decisionRef` が空なら許可にならない)。許可は一度だけ使え、次の run に `resumedFrom` が残り、累積の試行番号は続く(試行数は戻らない)。再び止まったら、新しい止めた run を名指しした記録が要る。
- **閾値(`minGain` / `plateauRuns` / `maxTrials`)を無断で下げない。** 変えるなら 3 の系列の切り替えに従い、記録と再承認を取る。

## 5. 見せない確認項目(holdout)

- 注: これは「仮定 A4 の読み」に基づく試行で、利用者の確認前(CP1 で確かめる)。確定した要望として扱わない。
- 実装役に見せたくない確認を `evaluation/holdout/`(goal 直下)に検査用の `.ps1` として置き、`eval-plan.md` の `holdout[]`(`id` / `path`(goal 直下からの相対パス)/ `criterion`)に登録する。**実装依頼(impl-runs の prompt)には ID と公開例だけを書き、中身と期待値を書かない。**
- **文脈を分けるだけで、見えない保証は無い。** 同じファイルシステム上にあるので、実装役が探せば読める。見せない運用は文脈を分ける約束であって、守られた証明ではない(実装依頼に載せない・prompt に書かないところまでが約束)。
- B-6 の前に `eval-run.ps1 ... -IncludeHoldout` で確かめる。holdout は同じ実行器(別プロセス・WorkDir 固定)で実行され、対応する criterion の `timeoutSec` を引き継ぎ、exit 0 で合格。`holdoutResults[]` に入力・期待・実測の説明を残す。点数にも停滞の計算にも混ぜない(別記録)。成果物が変わっていなければ測り直し(`checks/`)として残り、試行は増えない。
- 必須 criterion に対応する holdout の未実行・失敗は受け入れを止める材料(`holdoutSummary.blocksAcceptance`)。**失敗も隠さず、結果を submission に載せる。**

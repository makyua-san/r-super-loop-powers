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
- **実装の開始は必ず `impl-check.ps1 -Prepare`(並行は `parallel.ps1 -Prepare`)を通る。** 契約のあるゴールでは、この入口が `-Stage implementation` の検査を行う(対象マイルストーンは state.md の `milestone`。ラベルからは推定しない。並行は指定した 2 つの両方)。環境が `ready` でない・疎通の記録が合わない・`mock.status` が `required` なのに `confirmedRef` が空、確認の記録が今の見本の指紋を指していない、のどれかなら `STATUS: REFUSED` で何も書かずに止まる。これを通らない実装の開始は無い。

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

## 6. 確認依頼の型(B-7。受け入れを省くときも作る)

- `human-report.md` は `templates/human-review-report.md` の型で作る: 「AI が確かめ済みの点と結果」(criteria ID・結果・run ファイル。AI の実測結果で、実装役の自己申告ではない)/「人間に見てほしい点」(固定 ID 付き。評価計画の `humanReview` と、合意との差のある点・`HUMAN_REASON:`)/「見せない確認項目」(5 の注記つき)/「事後報告」(受け入れを省いたときだけ)。1〜2 画面に収める。
- **人間の確認事項には固定 ID を付ける**(`<Checkpoint 名>#1` のように、同じ Checkpoint の中で変えない)。受け入れの記録(`acceptance.md` の機械欄)には、依頼 ID(`requestIds`)・発見点の分類(`findings`)・人間の回答への参照(`answerRef`)を残す。
- **受け入れを省く場合も B-7 は作る。** 条件不成立だけを理由に、検査に通っていない成果を人間へ受け入れ依頼しない: 自動の確認が不合格なら先に B-3 / B-6 へ戻す。

## 7. 受け入れの判定と記録(B-8 の前・`bin/acceptance-check.ps1`)

- **合意の固定(A-8)**: 承認されたら `acceptance-check.ps1 -GoalDir "<goal-dir>" -WorkDir "<ルート>" -Snapshot -Version 1`。`agreement/<版>/` に Goal Frame・評価計画・見本を複写し、`hashes.json`(criteria / humanReview / acceptance / stop / operations / 環境の prepare・probe・needsHuman / 見本の指紋 / 対象範囲のハッシュと、このときの `HEAD`)を書く。既存の版への上書きは拒否。版 2 以降は、人間の承認を `decisions.md` の JSON フェンスに残す: `{"agreementApproval":[{"version":2,"approvedBy":"human","ref":"<hearing-log のラウンド等>"}]}`(AI の承認や参照の無いものは通らない)。ハッシュは JSON のキー順・書式に依らず、閾値や期待値の変更では変わる。疎通の記録(`probeRef`)や `status` の更新では変わらない。
- **Checkpoint 名**は `3-<名前>` のような正規 ID(`CP1` などは表示ラベル)。`humanReview` のキーが Checkpoint の境界、`milestones` のキーが作業順で、対象範囲は「前の Checkpoint(番号が小さい直前の `humanReview` キー)より後〜対象まで」の全マイルストーン。A-6 のゲートで、goal-plan の Checkpoint 配置とこの 2 つのキーが一致していることを確かめる。キーが欠ける・番号が付いていない・範囲が決まらないときは HUMAN。
- **B-6 の機械欄**: ゲートFable の判定ファイル(`gate-decision.md`)の最後の JSON フェンス 1 つだけが読まれる(本文・凡例・それより前のフェンスの `PASS` は読まない。末尾が壊れていれば不明)。範囲内の**全マイルストーン**の判定ファイルが要る。キー: `verdict`・`agreementDiff`・`irreversible`・`checkpoint`・`evidence`(run ファイル)に加え、`agreementVersion`(比較した合意版)と `evidenceHashes`(`{"<run ファイル>": "<SHA256>"}`。run の内容を固定する)。**過去のマイルストーンの証拠が現在の成果物に対して古いときは、`eval-run.ps1` で再確認してからゲートへ渡す。**
- **B-8 の前に** `acceptance-check.ps1 -GoalDir … -WorkDir … -Checkpoint "<n>-<名前>" -Check`。`STATUS: OK` は HUMAN でも出るので、**`ROUTE: AUTO` を明示的に確かめる**。AUTO になる 4 条件はすべて満たす必要がある:
  1. 自動の確認がすべて通る(`COND_EVAL`): 範囲内の各マイルストーンの最新 run が現在の成果物・現在の基準で、必須・任意の全基準が `passed`、`incomplete` でなく、見せない確認項目(holdout)が実行されて全部通り、ゲートの `evidence` と `evidenceHashes` が最新の run と一致する。verdict だけは読まない。
  2. 最初の合意と差なし(`COND_DIFF`): ゲートの `agreementDiff: none`・`verdict: PASS`・`checkpoint` と `agreementVersion` が一致し、評価計画のハッシュが最新の合意版と同じ(違うときは `HASH_DIFF:` がどれかを出す)。
  3. 人間が見る点が無い(`COND_HUMAN_REVIEW`): `humanReview["<Checkpoint 名>"]` が明示的な `[]`(キーが無い・合意後に削った・空にした、は HUMAN)。
  4. 取り消せない操作が無い(`COND_IRREVERSIBLE`): ゲートの `irreversible: none`、宣言された `operations` が空、`needsHuman` の環境が範囲に無い。**変更ファイル一覧は実装役の報告ではなく、合意時点の `HEAD` から現在までの git の差分から機械で作る**(`CHANGED_FILE:`)。差分の材料が無い、またはマイルストーンの `submission.md` に「操作記録」の節(実装役の外で行った操作。無ければ「なし」と書く)が無いときは `unknown` で HUMAN。**型 `templates/approval-submission.md` には `## 操作記録` の節があり、中身はプレースホルダだけ(「なし」を既定値にしない)。未記入(プレースホルダ行や HTML コメントだけ)の節は記録なしと同じで `unknown` で HUMAN になる。**取り消せる範囲だけなら「なし」と明記する。CLI は自由文を読んで安全とは推定しない。
  - MVP でない(高信頼)・`acceptance` が `conditional` でない(このゴール自身は `always-human`)・`eval-contract` が無い、も HUMAN(`COND_MODE`)。
- **AUTO のとき**: `acceptance-check.ps1 … -RecordAuto`(書く直前に再判定する。既存の `acceptance.md` は置換しない)→ 待ちを置かずに 事後報告を `human-report.md` に書く(確定コミット・マージコミットの欄は確定後に追記)→ `loop-log.ps1 -SetPhase finalization`(`eval-contract` のゴールでは、`acceptance.md` の機械欄が有効で、`conditional-auto` なら再判定が AUTO で、`human-report.md` に事後報告節(確定した内容・AI の確認結果・戻し方 `git revert`)があることを入口が確かめる。手書きの `mode: conditional-auto` や本文の `ACCEPT` だけでは通らない)→ **B-10 の直前にも有効性を確かめる** → B-10 の確定コミット。作業ブランチで作業しているときは、Opus が `--no-ff` でローカルの main にマージする(push は含めない)。戻し方は通常コミットなら `git revert <SHA>`、マージなら `git revert -m 1 <SHA>`。人間には 3 行(確定した・確かめた結果・戻し方)で知らせる。
- **HUMAN のとき**: `HUMAN_REASON:` の点だけを人間への依頼(固定 ID 付き)に載せる。人間の回答は `acceptance.md` の機械欄(`decision` / `mode: human` / `checkpoint` / `scope` / `agreementVersion` / `evidence` / `gate` / `at` / `requestIds` / `findings` / `answerRef`)に残す。本文の `ACCEPT` の文字だけは拾われない。
- 受け入れの記録の機械検査は `eval-contract: 1` のゴールだけにかかる(契約のない既存のゴールの確定は従来どおり)。
- **このリポジトリでの扱い**: 自動での受け入れはこのリポジトリでは実行しない(一時ディレクトリの題材でだけ示す)。このゴール `eval-first` は `always-human`。

## 8. あとで見つかった問題(follow-ups)

- 受け入れのあとで見つかった問題は `follow-ups/<id>.md`(`templates/follow-up.md`)に書く: 発見内容・発見点の分類・関連 Checkpoint・受け入れ方式(`human` / `conditional-auto`)・issue ID。
- rb などの外部サービスへの起票は外部への送信にあたる。**人間の確認を取ってから**起票し、issue ID を追記する(確認なしに起票しない)。

## 9. 見本(mock)の必須化

- **見本が要る作業**: 画面・CLI 出力・レポート・AI の出力例を人が見る作業は、実装の前に見本を作って人間に確かめる。ヒアリング中にできるだけ早く作り(`references/hearing.md`)、**A-4 の終わりが最終期限**。期限を実装開始まで延ばさない。A-6 の Goal Gate が、見本が要る作業で確認記録があるか・対象外の理由が妥当かを見て、足りなければ差し戻す。
- **記録(`eval-plan.md` の `mock`)**: `status` は `required` か `not-applicable`。`required` は `target`(何の見本か)・`artifacts[]`・`confirmedRef`。`artifacts` の要素は **`{"path": "<goal 直下か作業ルートからの相対パス>", "sha256": "<人間が確認した版の SHA256>"}`**(ハッシュは `Get-FileHash -Algorithm SHA256` などで取った 64 桁の 16 進)。`confirmedRef` は人間の回答を残した **hearing-log のラウンド**(例: `ラウンド 5` か `hearing-log round 5`)。**そのラウンドの本文に、人間に確かめた見本のパスと SHA256 を書く**(各 `artifacts[].sha256` の 64 桁をそのまま。大文字小文字は問わない)。`not-applicable` は `reason` が要る(画面も出力例も無い作業はこの経路で従来どおり通る)。
- **機械が確かめること**: 実装の入口(`eval-plan.ps1 -Stage implementation`、`impl-check.ps1 -Prepare`、`parallel.ps1 -Prepare`)で、(1) `artifacts` が 1 件以上あり各要素が `{path, sha256}`、(2) 実ファイルが記録のハッシュと一致(違えば `INCOMPLETE`・理由 `mock-artifact-changed`)、(3) `confirmedRef` が hearing-log.md の実在するラウンド見出し(`## ラウンド <n>`)を指す、(4) そのラウンドの本文(見出しから次のラウンド見出しまで)に、今の各 `sha256` の 64 桁が書かれている(無ければ `INCOMPLETE`・理由 `mock-confirmation-stale`。古い確認記録の使い回しや、見本の指紋が無い確認記録を止める)。**文字列があるだけでは通らない**。限界: hearing-log は AI が書くので、機械が保証できるのは記録の整合(確認のラウンドが今の見本の指紋を指していること)までで、人間が本当にその見本を見たかは保証しない。それは Opus とゲートが hearing-log の原文で確かめる。
- **合意済みの形を変えるとき**: 見本を直したら、人間にもう一度確かめ、hearing-log に**新しいラウンド**を書き(確かめた見本のパスと新しい SHA256 を本文に入れる)、`confirmedRef` をそのラウンドにして、`sha256` を新しい版にそろえる。ハッシュだけを書き換えて確認済みに戻さない(古いラウンドには古い指紋しか無いので `mock-confirmation-stale` で止まる)。合意のスナップショット(7)にも見本の指紋が含まれるので、合意後の変更は合意との差として検出される。
- **旧い書き方**: `artifacts` に文字列だけを書く古い記録は、計画の検査(`-Stage plan`)では読める。実装の入口は `{path, sha256}` を要求する。

## 10. Best of N(`bin/best-of-n.ps1`)

- **点数をつけにくい選択に限る。常用しない**(案の数だけ手間と費用が増える)。見本の形・確認依頼の型のような「好みで選ぶ」場面で使う。採点できるもの(テストで測れる)には使わない。**題材は生成から比較の提示まで 10 分以内に収め、長引いても追加の案を生成しない。**
- **手順**: (1) `& bin/best-of-n.ps1 -GoalDir "<goal-dir>" -Id "<id>" -Init -Variants @('A=<model>|<指示の違い>','B=<model>|<指示の違い>')` — PowerShell の中から `&` で呼ぶ(`powershell -File` の配列引数には制約がある)。文字列は最初の `=` と最初の `|` だけで分ける。案は 2 つ以上、案名は英数字・`-`・`_` だけで重複なし、案どうしでモデルか指示の少なくとも一方が違うこと(同一条件は拒否)。既存の ID は上書きしない。(2) Opus が `hearing/bon-<id>/manifest.json` の `common`(共通の要件・共通の事実・依頼文)と、各案の `purpose`(向く用途)・`unverified`(未検証の点)を書く。(3) Agent ツールで案ごとに `model` と指示を変えたサブエージェントに、自分のフォルダだけへ書かせる。生成の前後に `startedAt` / `finishedAt` を実測で記入する(不採用案の分も)。(4) `-Collect`(各案のファイル指紋と終了時刻。フォルダが空・`common`・用途・未検証点が未記入なら `INCOMPLETE`。終了時刻が空なら採取の時刻で代替し、その旨を `NOTE:` で出す)。(5) `-Compare` で `compare.html` を作る(案を同じ幅で横に並べ、各案の model・指示の違い・向く用途・未検証の点を見出しに出す。HTML 案は相対パスの iframe、Markdown 案は HTML エスケープした pre)。(6) 人間に見せ、回答を hearing-log に**新しいラウンド**として残してから `-Select <案名> -Ref '<そのラウンド>'`(ラウンドが無ければ `REFUSED`)。
- **スクリプトは案の優劣を決めない。** 選ぶのは人間。`-Select` は記録だけで、**不採用の案も manifest にも比較画面にも残す**(削除しない)。未収集のとき、収集のあとに成果物が変わったときは `-Compare` も `-Select` も拒否され、`-Collect` のやり直しを求められる(選択のあとで変わった場合、再収集で選択は消え、再度の確認と `-Select` が要る)。再実行(`-Init` 以外)で既存の案は消えない。
- **比較のページは手元で見せるだけ。公開・外部送信はしない。**
- **費用と時間**: 不採用案の開始・終了時刻も残す。費用(`usage`)は取れた分だけ記録し、取れない案の費用を推定しない。
- **選択とは別に**、「案の違いは選ぶのに足りたか」を 1 問尋ねて記録する(仮定 A3: 複数案は「モデルか指示を変えて違いのある案を出す」の意味。違いが選ぶのに足りなかったかを利用者の言葉で残す)。

## 11. 成績表(`bin/loop-metrics.ps1`)

- **出し方**: `powershell -NoProfile -ExecutionPolicy Bypass -File bin/loop-metrics.ps1 -GoalDir "<goal-dir>" -Format markdown`(`-Format json` は同じ集計の JSON。出力全体が `ConvertFrom-Json` で読める)。読むだけで、ゴールの記録は書き換えない。Checkpoint の retro の観測欄に markdown を貼る(`references/workflow-b.md` Learning 1)。
- **4 つの物差し**: 最初の認知合わせ(聞き取りの往復数・開始から合意までの時間)/ 自律の効率と確実さ(初回機械検査の合格率・判定役の差し戻し回数)/ レビュー依頼(確認項目数・人間が見つけた点の件数)/ 全体の効率と精度(経過時間・受け入れ後に立った問題の件数)。先頭に各 1〜2 個、詳細は折りたたまずに下へ並べる。詳細には、人間を待った時間・受け入れ後の問題の件数(省略の有無別)・役割別の呼び出し数・Best of N の不採用案にかけた時間も、値が無くても項目として出る。
- **各値**: `{ value, unit, numerator, denominator, source, range, note }`。取れない値は `value: null` と `note: 記録なし(<理由>)`(0 にしない)。0 と出るのは、観測できた範囲で本当に 0 のときだけ(例: 受け入れの記録があるのに follow-ups が無い方式は「その期間の記録件数 0」。受け入れの記録が無い方式は「記録なし」)。
- **数え方の決まり**: 聞き取りの往復は `## ラウンド <数字>` の見出しのうちゴール定義(A-1〜A-3)のもの / 初回合意は call-log の A-1a 開始から最初の A-1b 確定まで / 初回機械検査はマイルストーンごとの最初の `check.json`(再委譲のラベルは別マイルストーンにしない)/ 差し戻しは各試行の機械欄(`gate-decision.md` は最新の `gate-decision-<n>.md` の別名なので二重に数えない)/ 確認項目は human-report の固定 ID / 発見点は acceptance・follow-ups の明示された分類(文章から推定しない)/ 待ちは events を時刻順に処理し、並行する人間待ちは時間の和集合(`人間:` で始まる待ちだけが人間待ち。並行・不明は別項目)。解消前の待ちは集計時点までを「解消前」と注記する。
- **限界**: events・check.json は観測を始めてからのゴールにだけある。古いゴールは call-log だけで出せる値だけが出て、待ちの時間などは「記録なし」。`state.md` の `updated` から過去の待ち時間は復元しない。件数だけから改善や悪化は言えない(数字の採否は Checkpoint で人間が決める)。

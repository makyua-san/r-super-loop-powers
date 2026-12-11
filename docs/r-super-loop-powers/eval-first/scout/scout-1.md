- 日時: 2026-12-09 21:15
- label: scout-1
- web: not-requested
- effort: medium
- 問い: docs/r-super-loop-powers/design.md の 1〜3 章を先に読み、goal-seed(docs/r-super-loop-powers/eval-first/goal-seed.md: ループの評価指標を最初に決める・自動評価環境を用意して人間を噛ませない・Best of N をモデル違い/スキル違いで作る・評価関数をバランスよく作り train/test に分けて部分最適化を防ぐ)に関係する機能の行(到達度)・『取り組んだが足りない』の該当・『要望はあるが未着手』の該当を挙げよ。見つからなければコードから探せ。特に、現状ハーネスの中で『評価』に当たるもの(Fable ゲート・承認基準・検証コマンド・impl-check・tests/ のスモーク・現状の Best of N 相当があるならその場所)を挙げ、被り・拡張か新規かの候補も挙げよ。

## 問い

docs/r-super-loop-powers/design.md の 1〜3 章を先に読み、goal-seed(docs/r-super-loop-powers/eval-first/goal-seed.md: ループの評価指標を最初に決める・自動評価環境を用意して人間を噛ませない・Best of N をモデル違い/スキル違いで作る・評価関数をバランスよく作り train/test に分けて部分最適化を防ぐ)に関係する機能の行(到達度)・『取り組んだが足りない』の該当・『要望はあるが未着手』の該当を挙げよ。見つからなければコードから探せ。特に、現状ハーネスの中で『評価』に当たるもの(Fable ゲート・承認基準・検証コマンド・impl-check・tests/ のスモーク・現状の Best of N 相当があるならその場所)を挙げ、被り・拡張か新規かの候補も挙げよ。

## 結論

- 1章の直接該当は112行「評価の事前設計・自動評価環境＝進行中」、113行「モデル・スキルを変えたBest of N＝未着手」、114行「評価関数・train/test分離＝未着手」。進行中はゴール定義開始を示す。
- 既存の評価は、事前の承認基準、独立したFableゲート、実装時の検証コマンド、impl-check、技術レビュー、tests/、Checkpointでの人間評価。自動評価と部分的に被る。
- 2章の関連不足はCheckpointまでの本番E2E未完了、ヒアリングの質の自動測定困難、ハーネス内部の調査制限、並行実行の通し確認不足。3章の直接該当は182・183行。
- Best of Nの実装場所は許可範囲では見つからない。既存parallelは異なるマイルストーンを合流する機能で、同一課題の候補を比較選抜する記述は確認できない。
- 分類候補は、事前評価・自動評価＝既存の基準／検証／ゲートの拡張、Best of Nと評価関数・train/test管理＝新規機能。実装方式の決定ではなく既存機能との照合結果。

## 根拠

- 要求の原文：`docs/r-super-loop-powers/eval-first/goal-seed.md:12`「ループするために評価できる指標を最初に決める」；同`:14`「自動で評価できるための環境を用意する、人間噛まない」。
- Best of Nの要求：`docs/r-super-loop-powers/eval-first/goal-seed.md:16`「どうしても決まらない場合はbest of nを検討する」；同`:20`「モデル違い、スキル違いでN個作る」；同`:22`「今は同じものにN個持たせてるため」。最後の文は依頼者の現状認識であり、実装箇所の証拠ではない。
- 評価関数の要求：`docs/r-super-loop-powers/eval-first/goal-seed.md:28`「/eval取り入れ」；同`:30`「バランスよく評価関数を作る」；同`:32`「trainとtestに分けて部分最適化を防ぐなど」。
- 直接該当する到達度：`docs/r-super-loop-powers/design.md:112`「評価の事前設計・自動評価環境」「進行中」；同`:113`「モデル・スキルを変えた Best of N」「未着手」；同`:114`「評価関数・train/test 分離」「未着手」。
- 進行中の意味：`docs/r-super-loop-powers/design.md:116`「『進行中』は要求を受けてゴール定義を開始した状態であり、自動評価の実装・受け入れ完了を示さない」；`docs/r-super-loop-powers/eval-first/state.md:2`「phase: goal-definition」。
- 関連する既存機能の到達度：`docs/r-super-loop-powers/design.md:92`「独立した承認ゲート」「できている」；同`:94`「実装報告の機械検査」「できている」；同`:95`「高信頼の技術レビュー」「できている」；同`:97`「Checkpoint の受け入れ・振り返り」「一部 → 2 章」。
- 評価を支える記録・観測機能：`docs/r-super-loop-powers/design.md:98`「仮定・判断の台帳」「できている」；同`:104`「文脈サイズの計測」「できている」；同`:105`「人間向け応答チェック」「できている」；同`:109`「文脈・作業内訳の分析」「できている」。測定・検査対象は存在するが、Best of Nの比較指標としての接続は記載されていない。
- 2章・Checkpoint評価の不足：`docs/r-super-loop-powers/design.md:131`「Checkpoint で判断記録を集約して人間が受け入れる工程を定義した」；同`:132`「Checkpoint の受け入れ、振り返りまでを通す本番 E2E の完了記録が、このチェックアウトには無い」。
- 2章・ヒアリング評価の不足：`docs/r-super-loop-powers/design.md:125`「利用者の負担が減ったかを確認する実ゴールのスモーク結果が、今回読んだ記録には無い」；同`:126`「ヒアリングの質を自動テストだけで測れないとして、実ゴールでの確認と利用者による判断を残している」。
- 2章・内部調査の不足：`docs/r-super-loop-powers/design.md:100`「ハーネス自身のスキル実装の調査」「取り組んだが足りない」；同`:139`「答えが `skills/` 配下にあるため、実行契約に従って調査を停止し、本題は未確認となった」。
- 2章・評価結果の信頼性に関係する不足：`docs/r-super-loop-powers/design.md:160`「30コマンド中29件が成功でも『十分に読めていない』とする警告が出た」；同`:167`「2つの実セッションを並べた通し確認は未実施」。
- 3章・未着手の直接該当：`docs/r-super-loop-powers/design.md:182`「モデルやスキルを変えて N 個の候補を作る Best of N」；同`:183`「`/eval` の取り入れ、偏りを抑えた評価関数、train/test 分離による部分最適化への対処」。
- 承認基準を事前に置く既存構造：`docs/superpowers/specs/2026-08-09-r-super-loop-powers-design.md:46`「入口Fableが **Goal Frame**(方向・制約・承認基準)を生成して保存」；同`:161`「『Goal Frameの承認基準を満たすか』。証拠不足・曖昧性・重大リスク時は無理にPASSしない」。
- 現行のFableゲートと人間評価：`agents/builder.md:25`「実装アセス | 技術PM | ゲートFable(Goal Gateで確認)」；同`:31`「Implementation Gate | — | ゲートFable(要件適合・残存未知)」；同`:32`「Checkpoint受け入れ | Opus(評価パッケージ) | 人間」。
- 人間を挟まない区間は既存：`docs/superpowers/specs/2026-08-18-r-super-loop-powers-v0.3-design.md:162`「非CheckpointマイルストーンでB-6 PASS後、人間承認なしで次マイルストーンへ進む」；同`:163`「Checkpoint到達時のみB-7評価パッケージ……とB-8 Human Acceptanceが行われる」。
- 検証コマンドの入口と報告：`agents/builder.md:48`「受け入れ条件・スコープ・検証コマンド・未検証の仮定を受け取る」；同`:79`「実際に実行したコマンドごとに `command` / `outcome` = `PASS|FAIL|SKIPPED` / `evidence`」；同`:80`「受け入れ条件ごとに……`MET|NOT_MET|PARTIAL`」。
- 検証コマンドの実行時間に関する既存制約：`docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md:219`「技術 PM の実装アセスの『完了を示す検証コマンド』と、B-2 の検証にも、10 分の既定を適用する」。
- impl-checkの場所と役割：`tests/impl-check.tests.ps1:5`「..\skills\r-super-loop-powers\bin\impl-check.ps1」；`agents/builder.md:51`「報告は impl-check.ps1 が git の実際の状態と機械的に突き合わせ、`STATUS: OK` だけが合格になる」。
- impl-checkの検査対象を示すテスト定義：`tests/impl-check.tests.ps1:83`「'head-moved'……'CONTRACT_VIOLATION'」；同`:95`「'verification-fail'……'INCOMPLETE'」；同`:97`「'verification-all-skipped'……'INCOMPLETE'」；同`:98`「'criterion-partial'……'INCOMPLETE'」；同`:102`「WARN: unreported change」。検証内容の再実行や品質採点を示す根拠ではない。
- 技術レビューの評価範囲：`docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.7-design.md:43`「正しさ・アセスとの整合・リスク・検証の妥当性」「要件適合は見ない(B-6 の Fable の仕事)」。
- tests/の位置付け：`README.md:138`「`tests/` — `bin/`・`hooks/`・`scripts/sync-roles.ps1`・SKILL の配置のテスト(`powershell -File tests\<名>.tests.ps1`)」；`tests/scout.tests.ps1:89`「'incomplete-status'……'INCOMPLETE'……'根拠'」。ハーネスの処理・報告契約を検査する既存テストがある。
- スモークの過去実測と限界：`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:5`「テストは 13 本すべて合格、`parallel.tests.ps1` は 80 検査」；同`:28`「2 つの実セッションを並べた通しの確認……テストは一時リポジトリでの機械的な検査まで」。
- 既存parallelとBest of Nの関係：`docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md:31`「子セッション 1 つが 1 マイルストーンを B-1〜B-6 まで回す」；同`:33`「要件・受け入れ条件の独立」「触るファイル・インターフェースの非重複」；同`:62`「ベースのブランチへ順にマージし、全体の検証……を流し」。同じ課題の候補選抜とは異なる用途が記述されている。
- 拡張／新規の分類候補の根拠：`docs/r-super-loop-powers/design.md:112`は接続先を「既存の検証・ゲート・実装ループ」とし、同`:113`・同`:114`は候補比較・評価関数・train/testを「未着手」とする。したがって、前者は既存機能の拡張、後者は新規機能という照合候補になる。

## 未確認

- 実行契約で禁止された`skills/`配下の実装本体は未読。impl-check等の挙動は、許可された仕様・ロール定義・テスト定義・過去のスモーク記録で確認した。
- Best of N相当の実装は、README・agents/・hooks/・scripts/・tests/・docs/の検索では特定できなかった。禁止領域を含む不存在は断定できない。
- eval-first直下を列挙したところ、goal-frame.md・goal-plan.md・decisions.mdは存在せず、scout/にも過去の報告は無かった。assumptions.mdは表の見出しのみで、仮定のデータ行は無かった。
- 読み取り専用のためテスト・スモークは実行していない。過去の合格記録は現在のチェックアウトでの再検証結果ではない。
- 「人間噛まない」が自動評価区間を指すのか、既存のCheckpoint受け入れまで含むのかは未確定。既存の人間関与点を変更する判断はしていない。
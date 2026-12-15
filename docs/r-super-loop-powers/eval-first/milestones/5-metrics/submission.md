# Approval Submission — eval-first / Milestone 5: metrics(CP3・最終)

<!-- 作成者: Opus。Fableゲートへの提出物。生コード・全会話は含めない(PL-009)。 -->

## 元ゴールと対象
- Goal Frame: ゴールループが、作業の最初に合格の基準と AI が自分で確かめる手段を決め、その基準に向かって人間を待たずに回り、人間には機械で確かめられない点と合意との差だけを確認してもらう。仕組み自体の良し悪しを実際の作業の記録から見られるようにする。
- 対象: Milestone 5: 5-metrics(成績表・仕上げ)。Checkpoint CP3(最終)
- ループ強度: MVP

## 変更の要約(最大5項目)
1. 成績表 `bin/loop-metrics.ps1 -GoalDir <dir> -Format markdown|json` を新設(記録読取・集計・表示の 3 段)。4 物差しごとに先頭 1〜2 個の数字、詳細は折りたたまずに全指標。各値は `{ value, unit, numerator, denominator, source, range, note }`、取れない値は `null` と「記録なし(理由)」。テスト `tests/loop-metrics.tests.ps1`(48 検査)。
2. 待ち文の書き方をそろえた(A7): workflow-a の `/model` 切替 2 箇所と A-6 BLOCKED、workflow-b の B-4・B-6 BLOCKED・B-8 の待ちを `-SetWait "人間: …"` にした。`loop-log.ps1` は未変更。
3. 提出の型 `templates/approval-submission.md` に `## 操作記録`(プレースホルダだけ。「なし」を既定にしない)を足し、`acceptance-check.ps1` の `Test-OpsRecord` がコメント・プレースホルダだけの節を記録なしとみなすように直した(A11)。テスト 4 件を追加。Codex 版へは型の複写のみ。
4. 仕上げ: `references/evaluation.md` に「11. 成績表」、workflow-b Learning 1 の観測欄に成績表を retro に貼る旨、policy.md の強度表に評価計画と受け入れの行・責任分担に Opus の採点(`eval-run.ps1`)、README に新しいスクリプト 5 本と `eval-plan.md` と v0.14 の変更点。
5. 版表記を 0.14.0(`.claude-plugin/plugin.json`・`.claude-plugin/marketplace.json`・`tests/skill-layout.tests.ps1`)。Codex 版の 0.1.4 は維持。SKILL.md は未変更。

## Checkpoint配置(対象がGoal Planの場合のみ。Milestoneでは「対象外」)
対象外

## 判断記録(対象がMilestoneの場合のみ。Goal Planでは「対象外」)
`milestones/5-metrics/decisions.md`。ゲート判定に関わる主要判断:
- A7・A11 は B-1 開始確認でゲートFable が M5 の範囲と判断したもの(アセスに無い作業として Opus が委譲文の「アセスへの追補」で方式を決め切った)。
- A11 は安全側の変更: 未記入(プレースホルダ・コメントだけ)の節は `COND_IRREVERSIBLE: unknown` で HUMAN。「なし」と明記したときだけ、この条件で unknown にならない。
- 数え方の細部(A18〜A21)は実装役の判断。低確信は成績表の数字そのもの(A1)で、CP3 で利用者が採否する。

## 承認基準との対応表

| Goal Frameの承認基準 | 対応する成果・証拠 | 状態 |
|---|---|---|
| 1. 既存と新規の自動テストがすべて合格 | 実装役: `tests/*.tests.ps1` 19 本を 1 本ずつ別プロセスで流し、全て exit=0 かつ `ALL PASS`(最長 parallel 318 秒)。Opus の再実行: 下記「テスト・検証証拠」 | 満たす |
| 2. 評価の設計が必須(機械的な検査) | M1(CP1 ACCEPT 済み)。今回は変更なし、`eval-plan`・`eval-flow`・`loop-log`・`impl-check` のテストが合格のまま | 満たす(既受け入れ) |
| 3. 確認依頼が分かれている | M3(CP1 ACCEPT 済み)・M4 で型を補強(CP2 ACCEPT 済み)。今回は変更なし | 満たす(既受け入れ) |
| 4. 条件付きの省略 | M3(CP1 ACCEPT 済み)。今回、省略の判定材料の型(操作記録)を足し、未記入が HUMAN に回ることを `acceptance-check` の `ops-placeholder-only` / `ops-comment-only` / `ops-none-written` / `ops-template-has-section` で示した。これで条件付きのゴールで省略が実際に効きうる | 満たす |
| 5. 止め方 | M2(CP1 ACCEPT 済み)。今回は変更なし | 満たす(既受け入れ) |
| 6. 見本 | M4(CP2 ACCEPT 済み)。今回は変更なし | 満たす(既受け入れ) |
| 7. Best of N | M4(CP2 ACCEPT 済み)。成績表が `hearing/bon-*/manifest.json` から不採用案の時間(16 秒)を出す | 満たす(既受け入れ) |
| 8. 成績表(このゴール自身の記録から 4 物差しの数字がコマンド 1 本で) | `loop-metrics.ps1 -GoalDir docs\r-super-loop-powers\eval-first -Format markdown` を Opus が実行し exit 0・`STATUS: OK`。4 物差しすべてに null でない数字がある(下表)。取れない数字は「記録なし」と出る | 満たす(数字の採否は CP3 で人間: A1) |
| 9. SKILL.md が容量の上限内 | 未変更。LF 換算 24557 / 24576 バイト、`skill-layout` の `skill-size` 合格 | 満たす |

基準 8 の実記録(Opus が 2026-12-14 23:10 に実行。先頭の数字):

| 物差し | 先頭の数字 | 「記録なし」の詳細 |
|---|---|---|
| 1. 最初の認知合わせ | 聞き取りの往復数 9 ラウンド / 開始から合意まで 60 分 | 合意後の改訂件数(agreement/ なし)・前提の事実確認の食い違い件数(構造化した記録なし) |
| 2. 自律の効率と確実さ | 初回機械検査の合格率 80 %(4/5)/ 判定役の差し戻し 0 回(0/5) | 止める条件で止まった回数(eval-runs なし)。人間に聞かずに通った割合は 75 %(3/4) |
| 3. レビュー依頼 | 確認項目 11 件 / 人間の確認で見つかった点 1 件 | なし(待ち時間 3029.9 分・応答の書き直し 17 件も出る) |
| 4. 全体の効率と精度 | 経過 7318.5 分(うち人間待ち 3088.4 分。観測できた分)/ 受け入れ後の問題 0 件(human 0/2) | 省略(conditional-auto)の受け入れ後の問題(その方式の記録なし)。役割別の呼び出し 44 回・Best of N の不採用案 16 秒も出る |

## テスト・検証証拠の要約
- 機械判定: `impl-check.ps1 -SaveReport -Label m5-impl` → `STATUS: OK`(報告と git の実状態が一致、受け入れ条件 10 件すべて MET、検証 24 件失敗 0)。報告に無い変更・報告にあるのに変わっていないファイルは無し。
- 実装役: tests 19 本を 1 本ずつ別プロセスで流して全て `ALL PASS`。`sync-templates -Mode Verify`(13 templates)・`sync-roles -Mode Verify` OK。`loop-metrics` の json 出力全体が `ConvertFrom-Json` で読める。
- Opus の再実行(実装役以外): 成績表 markdown を実記録で実行(上表)。テストの再実行 `loop-metrics` / `acceptance-check` / `skill-layout` / `loop-log` を 1 本ずつ: loop-metrics exit=0 45s ALL PASS / acceptance-check exit=0 321s ALL PASS / skill-layout exit=0 3s ALL PASS / loop-log exit=0 68s ALL PASS
- 変更ファイル(git の差分。`docs/r-super-loop-powers/` を除く 14): `.claude-plugin/marketplace.json`・`.claude-plugin/plugin.json`・`README.md`・`skills-codex/r-super-loop-powers/templates/approval-submission.md`・`skills/r-super-loop-powers/bin/acceptance-check.ps1`・`skills/r-super-loop-powers/bin/loop-metrics.ps1`(新規)・`skills/r-super-loop-powers/policy.md`・`skills/r-super-loop-powers/references/evaluation.md`・`workflow-a.md`・`workflow-b.md`・`skills/r-super-loop-powers/templates/approval-submission.md`・`tests/acceptance-check.tests.ps1`・`tests/loop-metrics.tests.ps1`(新規)・`tests/skill-layout.tests.ps1`

## 評価計画(state.md に eval-contract: 1 があるゴールのみ。無ければ「対象外」)
対象外(このゴールは着手時点の手順で進める。goal-frame 制約「このゴール自身の進め方」)

## 残存未知リスト

| 未知 | 重要度 | 許容可否の自己評価と理由 |
|---|---|---|
| 成績表の数字が 4 物差しを表しているか(A1) | 中 | 許容可 — CP3 で利用者が採否を見る予定どおり。goal-frame の「運用で見る懸念」にも「数ゴール分たまった時点で利用者が見る」とある |
| 人間待ち時間が events の観測開始(12-11 20:08)より前で欠測し、実際より小さく出る | 中 | 許容可 — 成績表の注記と「読み方」に明記。次のゴールからは最初から events が残る。CP3 で利用者に示す |
| 数え方が見出しの題名・分類の付け方に依る(A18・A21) | 低 | 許容可 — 規則は注記に出ており、ずれは次の実ゴールの成績表で見える |
| 前提の事実確認の食い違い件数・合意後の改訂件数が「記録なし」 | 低 | 許容可 — 項目は出ており 0 にしていない。このゴールは評価計画(agreement/)を持たないので出ないのが正しい |
| 新しい待ち文(`人間: `)が実際のゴールで使われ、人間待ちが漏れなく数えられるか | 低 | 許容可 — 手順書の文言は直した。書き方を外れた待ちは unknown として別に出る(人間待ちに混ぜない) |

## 仮定台帳サマリ
- 今回検証済みにしたもの: A7(待ち文の書き方。events で human 6 件を数え、人間待ち時間が出た)、A11(型に操作記録の節)。
- 今回追加した未検証: A18〜A21(成績表の数え方)。
- CP3 で人間が確かめる予定: A1(成績表の数字)。終了条件に関わる A4 は CP1#4 で検証済み、A3 は CP2#2 で意図を確認済み・違いが足りるかは利用者の了承で運用で見る懸念へ(一部検証済み)。
- 未検証のまま残る: A2(範囲を Claude Code 版に限る)・A12・A14・A15・A17(いずれも運用で見る懸念の候補)。CP3 の依頼で、台帳の状態更新か運用へ回す了承を取る(B-1 注意点 10)。

## 操作記録
- なし(実装役の外でオーケストレーターが行った操作は、記録ファイルの更新(`loop-log.ps1`・`impl-check.ps1`)だけ。配備・外部への送信・課金・データの削除や上書き・認証や個人情報の扱い・git の push・コミットは行っていない。中間コミットは B-6 PASS の後)

## 既知リスク・未解決事項・意図的対象外
- 0.14.0 は版表記の変更まで。push・plugin update は CP3 の受け入れ後に人間の確認で行う(否定リスト「外部公開」)。
- テストの所要時間: 1 本ずつでも acceptance-check 約 5 分・parallel 約 5 分(いずれも 10 分以内)。
- Codex 単独版(skills-codex)へは型の複写だけで、成績表・手順は移植していない(A2・制約)。

## Opusの推奨判定
- 推奨: PASS
- 根拠: 基準 8 が実記録で 4 物差しすべてに数字を出し、取れない数字は「記録なし」と出る。基準 1・9 は合格、基準 4 は操作記録の型で実運用でも効く形になった。残る未知は CP3 の人間の確認(A1)と運用で見る懸念で扱える。

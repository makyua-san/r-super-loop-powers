# Approval Submission — <goal-slug> / <対象: Goal Plan | Milestone n>

<!-- 作成者: Opus。Fableゲートへの提出物。生コード・全会話は含めない(PL-009)。 -->

## 元ゴールと対象
- Goal Frame: <goal-frame.mdの「ゴールの方向」を1行で再掲>
- 対象: <Goal Plan全体 | Milestone n: 名前>
- ループ強度: <MVP | 高信頼>

## 変更の要約(最大5項目)
1. <要約1>

## Checkpoint配置(対象がGoal Planの場合のみ。Milestoneでは「対象外」)

| マイルストーン | Checkpoint | 配置理由(E2Eで評価できるユーザー価値) |
|---|---|---|
| <n>-<名前> | <✓ または -> | <Checkpointの場合のみ: 人間が1回の受け入れテストで評価できる価値> |

<最終マイルストーンは必ずCheckpoint>

## 判断記録(対象がMilestoneの場合のみ。Goal Planでは「対象外」)
<milestones/<n>-<名前>/decisions.md への参照と、ゲート判定に関わる主要判断(Agent仮説HOW・低確信)の要約>

## 承認基準との対応表

| Goal Frameの承認基準 | 対応する成果・証拠 | 状態 |
|---|---|---|
| <基準1> | <spec/plan/diff/テスト名> | 満たす / 一部 / 未 |

## テスト・検証証拠の要約
<実行した検証と結果。コマンドと結果の要点のみ。MVP強度では受け入れ基準に直結する検証+未知低減に効く検証のみでよい>

## 評価計画(state.md に eval-contract: 1 があるゴールのみ。無ければ「対象外」)
- eval-plan.md: <添付した版と、eval-plan.ps1 -Stage plan の結果(STATUS)>
- 承認基準との対応: <Goal Frame の各承認基準が criteria[].frameCriterion か humanReview のどちらかに現れている旨>
- 受け入れ方式: <conditional | always-human>。MVP でない・always-human は常に人間が受け入れる

## 残存未知リスト

| 未知 | 重要度 | 許容可否の自己評価と理由 |
|---|---|---|
| <なければ「なし」と明記> | <高・中・低> | <許容可 / 不可 + 理由1行> |

## 仮定台帳サマリ
<assumptions.md の未検証仮定のうち、このゲート判定に関わるもの(ID参照)。なければ「なし」>

## 操作記録
<実装役の外でオーケストレーターが行った操作(配備・外部への送信・課金・データの削除や上書き・認証や個人情報の扱い・git の push など)を 1 行ずつ。1 つも無ければ「なし」と書く>

## 既知リスク・未解決事項・意図的対象外
- <なければ「なし」と明記>

## Opusの推奨判定
- 推奨: PASS | REVISE | REPLAN | BLOCKED
- 根拠: <3行以内>

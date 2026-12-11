# Approval Submission — eval-first / Milestone 1: eval-plan

## 元ゴールと対象
- Goal Frame: ゴールループが、作業の最初に「何をもって合格か」と「AI が自分で確かめる手段」を決めて用意し、その基準に向かって人間を待たずに回ること。人間には機械で確かめられない点と最初の合意との差だけを確認してもらう。
- 対象: Milestone 1: eval-plan(非 Checkpoint。次の Checkpoint は 3-acceptance)
- ループ強度: MVP

## 変更の要約(最大5項目)
1. 評価計画の型 `templates/eval-plan.md`(5 要素+`mock`・`milestones` 等の JSON。画面の無い小さな作業の短い見本付き)と検査 `bin/eval-plan.ps1` / 共通関数 `bin/eval-common.ps1` を新設。
2. 入口での拒否: `eval-contract: 1` のゴールで、評価計画が `-Stage plan` を通らないと `loop-log.ps1` が実装フェーズへの遷移を拒否(`-SetPhase`・`-Set 'phase=…'` とも)。`impl-check.ps1 -Prepare` / `parallel.ps1 -Prepare` は `-Stage implementation`(環境 ready・疎通記録・見本の確認)で拒否。拒否時は何も書かない。契約を外す更新も拒否。
3. 記録形式: `loop-log.ps1` が状態変更・記帳のたびに `events/*.json`、`impl-check.ps1 -SaveReport` が `impl-runs/<label>.check.json` を残す(契約の有無に関わらず)。従来の call-log・state の出力は不変。
4. 手順書 `references/evaluation.md` を新設(A-0 で契約を書く / A-4 で評価計画を書き技術PM が具体化・代理Fable が承認 / A-6 で各承認基準が基準か人間が見る点に現れるかを確認 / 実装開始は必ず `-Prepare` 経由 / `needsHuman` は AI は提案まで / B-6 判定の連番保存)。workflow-a の A-0・A-4・A-5・A-6・A-8 から 1 行で参照、submission の型に「評価計画」欄。
5. SKILL.md に評価計画関連のディレクトリと `eval-contract` 欄、起動時チェック 9 に参照を追加。description を縮約(起動語は維持、ゲート保護ルールは無変更)。LF 換算 24528 → 24519 バイト。

## Checkpoint配置
対象外

## 判断記録
`milestones/1-eval-plan/decisions.md`。ゲートに関わる主な点:
- Agent 仮説 HOW: 空の基準・必須基準 0 件の拒否、契約外しの拒否(B-1 注意点 1・2 への対応)、events/check.json は契約なしでも記録(基準 8 のため)、`operations[]` は空配列可(A6)、疎通の証拠の形(A5)、人間待ちの書き方(A7)。
- 低確信: A6(空の `operations` が M3 の省略条件の抜け道になりうる)、A7(人間待ちの書き方が workflow-b に未反映)。

## 承認基準との対応表

| Goal Frameの承認基準 | 対応する成果・証拠 | 状態 |
|---|---|---|
| 1. 自動テストがすべて合格 | `tests/` 全 14 本 ALL PASS(実装役)。Opus が eval-plan・loop-log・skill-layout を再実行し ALL PASS | 満たす(M1 時点) |
| 2. 評価の設計が必須・欠けると実装へ進めない | `eval-plan.tests.ps1`(5 要素の欠落・空配列・雛形値・ID 不整合・証拠なし等)、`loop-log.tests.ps1`(gate-eval-missing / gate-via-set / contract-removal-refused / 拒否時の不変)、`impl-check` / `parallel` の prepare-eval-incomplete | 満たす(工程の手順は evaluation.md。実ゴールでの通しは CP1) |
| 3. 確認依頼の分離 | M3 | 未(範囲外) |
| 4. 条件付きの省略 | M3。`acceptance`・`operations` 欄のみ用意 | 未(範囲外) |
| 5. 止め方 | `stop` 欄を必須にした(`missing-stop`)。止める手順は M2 | 一部 |
| 6. 見本 | `mock` 欄(required は確認参照が無いと実装開始を拒否、not-applicable は理由必須)。工程の必須化は M4 | 一部 |
| 7. Best of N | M4 | 未(範囲外) |
| 8. 成績表 | 記録形式(events・check.json)まで。このゴールの events は 2026-12-11 20:08 から溜まり始めた | 一部(土台) |
| 9. SKILL.md 容量 | LF 換算 24519 / 24576 バイト、`skill-layout` の skill-size 合格 | 満たす |

## テスト・検証証拠の要約
- 実装役(m1-impl): `eval-plan`(約 50 秒)・`loop-log`(28 秒)・`impl-check`(70 秒)・`parallel`(246 秒)・`skill-layout` が ALL PASS、`sync-templates -Mode Verify` OK(12 templates)、残り 9 本も ALL PASS。
- 機械判定: `impl-check.ps1 -SaveReport` → `STATUS: OK`(報告の変更ファイル 17 件と git の実際の変更が一致、受け入れ条件 10 件すべて MET、検証 7 件失敗 0)。
- Opus の再実行: `eval-plan` / `loop-log` / `skill-layout` ALL PASS、Verify OK、SKILL.md LF 換算 24519 バイト。このゴールの `events/` に記録が出ていることを確認。
- B-1 の注意点 10 件はすべて受け入れ条件に入れて委譲し、`commands-not-executed`(prepare/probe/command を実行しない)、`event-keeps-legacy-output`(従来出力の不変)を含めて合格。

## 評価計画
対象外(このゴールの state.md に `eval-contract` は無い。Goal Frame 制約「このゴール自身の進め方」による)

## 残存未知リスト

| 未知 | 重要度 | 許容可否の自己評価と理由 |
|---|---|---|
| 入口の強制検査は一時ディレクトリの題材でしか実証していない(実ゴールでの通しが無い) | 中 | 許容可: CP1 で画面の無い小さな CLI 題材の通しを実演する計画(goal-plan 主要設計判断) |
| A6 空の `operations` が M3 の省略条件の抜け道になりうる | 中 | 許容可: 省略は M3 で作るので、そこで差分側からの判定を確かめる |
| A7 人間待ちの書き方が workflow-b 未反映で、成績表の「人間を待った時間」が数えられないおそれ | 中 | 許容可: M5 の前にそろえる。M1 の目的(必須化)には影響しない |
| A5 疎通の証拠の形が M2 の `-Probe` と合うか | 低 | 許容可: M2 でテストする |
| `parallel.tests.ps1` が約 246 秒で、10 分上限への余裕が小さい | 低 | 許容可: 現状 600 秒未満。運用で見る |
| `m1-impl.check.json` の milestone が空(旧版の -Prepare で準備したため) | 低 | 許容可: M2 以降の委譲から埋まる。成績表で M1 分は milestone 不明として扱う |

## 仮定台帳サマリ
- A1〜A4: M1 では検証していない(A1 は CP3、A3 は CP2、A4 は M2〜CP1、A2 は A-8 の範囲確認)。
- A5・A6・A7: M1 で新規に追加(未検証)。

## 既知リスク・未解決事項・意図的対象外
- 意図的対象外: workflow-b の変更(B-6 連番保存ルールは evaluation.md に置いた)、評価の実行・採点・止める手順(M2)、確認依頼の分離・省略(M3)、見本工程・Best of N(M4)、成績表(M5)。
- 契約の検査を外す手段は「人間が state.md を直接直す」だけ(AI は外さない)。

## Opusの推奨判定
- 推奨: PASS
- 根拠: 承認基準 2・9 を機械検査で満たし、1 は M1 時点で全テスト合格。B-1 の注意点 10 件はすべてテストで裏付けた。残る未知は後続マイルストーンで確かめる経路があり、否定リストに触れる変更は無い。

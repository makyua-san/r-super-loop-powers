# Goal Plan — eval-first

- spec: [../../superpowers/specs/2026-12-09-eval-first-design.md](../../superpowers/specs/2026-12-09-eval-first-design.md)
- plan: [../../superpowers/plans/2026-12-09-eval-first.md](../../superpowers/plans/2026-12-09-eval-first.md)
- 実装アセス: [tech-assessment.md](tech-assessment.md)
- 強度: MVP

## マイルストーン一覧

| マイルストーン | 成果 | Checkpoint |
|---|---|---|
| 1-eval-plan | 評価計画の型・検査(`eval-plan.ps1`)・入口での拒否(loop-log / impl-check / parallel)・記録形式(events・check.json)・手順書 evaluation.md・SKILL.md の容量確保 | - |
| 2-eval-run | 評価の実行器(`eval-run.ps1`)・採点・止める条件・B-4 への引き渡し・見せない確認項目・再開パケット | - |
| 3-acceptance | 確認依頼の分離・B-6 の機械欄・条件付きの省略(`acceptance-check.ps1`)・ACCEPT 検査・事後報告・follow-ups | ✓ CP1 |
| 4-mock-bon | 見本の必須化・Best of N(`best-of-n.ps1`) | ✓ CP2 |
| 5-metrics | 成績表(`loop-metrics.ps1`)・仕上げ(policy・README・v0.14.0) | ✓ CP3(最終) |

## 並行候補

なし(技術PM: M1→M2→M3 は依存が直列、M4・M5 は別の Checkpoint)。

## 主要設計判断(Fable代理回答 / 技術PM回答による)

| 判断 | 根拠 |
|---|---|
| 案A: 新ファイル `eval-plan.md`+新スクリプト+既存入口での拒否(案B 節追加・案C 新フェーズは不採用) | 技術PM 推奨(brainstorm-techpm-1 Q1・Q2)→ 代理Fable 選択(問い2) |
| 見せない確認項目は文脈分離だけ(見えない保証は無いと明記) | 技術PM NEEDS_USER_VIEW(Q5)→ 代理Fable 了承(問い3) |
| Best of N はモデルと指示を案ごとに指定でき、既定は N=2。モデル違いは必須にしない | 技術PM(Q8)→ 代理Fable(問い4) |
| CP は M3・M4・M5 の後。CP1 は画面の無い小さな CLI 題材で通しを実演し、評価計画を書いた時間を示す | 技術PM(Q11)→ 代理Fable(問い1・5) |
| 成績表の数字は 4 物差し × 先頭 1〜2 個+詳細。記録なしは「記録なし」 | 技術PM(Q9)→ 代理Fable(問い6) |
| 自動で確定する範囲は作業ブランチの確定コミットと手元の main へのマージまで(push なし) | 代理Fable ASK_HUMAN → 利用者(hearing-log ラウンド 9) |
| 読み手確認の 6 点(取り消せない操作の判定材料・合意後の計画変更は HUMAN・試行の数え方・高信頼でも評価計画必須で人間が承認・既存ゴールは対象外・確定範囲) | Opus の安全側の既定(spec 9 章)→ 代理Fable 承認(問い7) |

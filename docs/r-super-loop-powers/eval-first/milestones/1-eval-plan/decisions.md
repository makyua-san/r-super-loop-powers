# Decisions — eval-first / Milestone 1: eval-plan

## 要件由来の決定
- 評価計画の 5 要素(前提の事実確認=`assumptions` / 点数がつく合格の基準=`criteria` / AI が自分で確かめる手段と環境=`environment` / 止める条件=`stop` / 人間が見る点=`humanReview`)を `eval-plan.md` の JSON の必須キーにし、欠けると `eval-plan.ps1` が INCOMPLETE を返す(承認基準 2。spec 5.2)。
- 欠けていると実装へ進めない: `loop-log.ps1`(phase を milestone-implementation / parallel にする更新)・`impl-check.ps1 -Prepare`・`parallel.ps1 -Prepare` で拒否する(承認基準 2。plan M1 Task 2)。
- 適用は `eval-contract: 1` のあるゴールだけ。既存ゴールの挙動は変えない(Global Constraints)。このゴール自身には付けない(Goal Frame 制約「このゴール自身の進め方」)。
- 止める条件の欄 `stop`(minGain / plateauRuns / maxTrials)を必須に(承認基準 5 の欄の部分)。見本の欄 `mock`(required / not-applicable + 理由)を必須に(承認基準 6 の欄の部分)。
- SKILL.md は新しい手順を `references/evaluation.md` に置いて指し示すだけ。LF 換算 24528 → 24519 バイト(上限 24576。承認基準 9)。
- Codex 単独版はテンプレートの複写だけ(A2・制約「対象は Claude Code 版」)。

## Agentが仮説として決めたHOW
- B-1 の注意点 1 により、空の `criteria` と必須基準 0 件の計画を拒否(空を許すのは `humanReview` の各値だけ) — 根拠: キーがあるだけで通ると基準 2 が形だけになる(B-1 ゲートFable)。
- B-1 の注意点 2 により、契約を `-Clear` / `-Set` で外す更新を拒否し、外したいときは人間が state.md を直接直す — 根拠: 自己申告によらない・既存の保護を弱めない(制約)。
- events と check.json は契約の有無に関わらず書く — 根拠: 承認基準 8 は「このゴール自身の記録から」出す。このゴールは契約なしなので、そうしないと記録が残らない(tech-assessment M1 4)。
- `operations[]` の空配列は許す(A6)。疎通の証拠 JSON の形(A5)。人間待ちの書き方 `人間: …`(A7)。`humanReview` は Checkpoint 名 → 文字列配列、`{}` も可。`stop` の副キーは省略可(既定値は M2)。いずれも実装役の判断で、m1-impl 報告 new_assumptions にある。
- B-6 の判定を各回 `gate-decision-<連番>.md` として残すルールは evaluation.md に置いた(workflow-b は範囲外)。このゴールは契約なしだが、記録のため自主的に従う。

## 低確信の判断
- A6: `operations` を空にすれば「取り消せない操作が無い」と申告できてしまう。M3 の省略条件の抜け道になりうる。M3 で差分側からの判定があるかを確かめる。
- A7: 人間待ちの書き方の約束が workflow-b にまだ入っておらず、このゴールの人間待ちが events で `unknown` になりうる。成績表(M5)の前にそろえる。

## 発見された未知
- A5・A6・A7 を assumptions.md に追加。
- PowerShell 5.1 で `ConvertFrom-Json` の結果を `[pscustomobject]` で型判定すると全オブジェクトが真になる(実装役が発見・修正済み。今後 eval-common に足すときの注意)。
- このゴールの m1-impl は、新しい `impl-check -Prepare` より前の版で準備したため、`m1-impl.check.json` の `milestone` が空。M2 以降の委譲から埋まる。

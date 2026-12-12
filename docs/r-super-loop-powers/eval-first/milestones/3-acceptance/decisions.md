# Decisions — eval-first / Milestone 3: acceptance(CP1)

## 要件由来の決定
- 確認依頼の型(`templates/human-review-report.md`)を「AI が確かめ済みの点と結果」(criteria ID・結果・run ファイル)/「人間に見てほしい点」(固定 ID)/「見せない確認項目」(文脈分離の限界の注記)/「事後報告」(省略時だけ)に分けた(承認基準 3)。
- 条件付きの省略は `bin/acceptance-check.ps1 -Check` が 4 条件(自動の確認がすべて通る / 合意と差なし / 人間が見る点が無い / 取り消せない操作が無い)と、MVP・`acceptance: conditional`・`eval-contract` の有無を機械で判定する。1 つでも欠ければ HUMAN、高信頼・契約なしは HUMAN(承認基準 4。制約「人間の最終確認をなくさない」「取り消せない操作は省略の対象外」)。
- 差なしの判定は自己申告によらない: ゲートFable の判定ファイルの最後の JSON フェンス(機械欄)と Opus の eval-run 記録だけを読み、変更ファイル一覧は実装役の報告ではなく合意時点の HEAD からの git 差分で作る(制約「差なしの判定は自己申告によらない」)。
- 確定への入口: `eval-contract` のゴールでは、`loop-log.ps1 -SetPhase finalization`(`-Set 'phase=…'` も)が acceptance.md の機械欄を確かめる。本文の ACCEPT や手書きの `mode: conditional-auto` だけでは通らず、conditional-auto は再判定と事後報告節が要る。契約の無いゴール(このゴール自身を含む)は従来どおり。
- このゴール自身は `always-human`。自動の受け入れは一時ディレクトリの題材でだけ示した(制約「今回作る省略をこのゴール自身の合格に使わない」)。

## Agentが仮説として決めたHOW
- 合意版(`agreement/<版>/hashes.json`)は plan 指定の 4 ハッシュに operations・環境(id/prepare/probe/needsHuman)・見本・範囲を足した。疎通の記録と `status` は含めない — 根拠: 準備の進行で合意が失効しないようにし、閾値・期待値の変更では失効させる(tech-assessment M3 4)。
- ゲートの機械欄に `agreementVersion` と `evidenceHashes` を追加(run の内容の差し替えを検出)。範囲内の全マイルストーンの判定ファイルを見る。
- 取り消せない操作の材料として、submission.md の「操作記録」節を要求(無ければ unknown → HUMAN)。提出の型には未反映(A11)。
- Checkpoint の範囲の解釈と、operations が 1 件でもあれば HUMAN(A12)。
- 版 2 以降の合意は decisions.md の `agreementApproval`(approvedBy: human・参照つき)が無いと作れない。
- SKILL.md は「記録ルール」節の「(同じ内容を 2 度書かない)」を削ってルール 3 に 1 文足した(24519 → 24557 / 24576 バイト)。

## 低確信の判断
- A11: 提出の型に「操作記録」節が無いままでは、条件付きのゴールでも省略が効かない。M5 の仕上げで型に足すかを決める。
- A12: 範囲の解釈が実ゴールの Checkpoint 配置と食い違わないか。
- `acceptance-check.tests.ps1` が約 5 分(600 秒の上限に対して余裕が少ない)。

## 発見された未知
- A6 は検証済み、A9 は受け入れ時点の検出までを確認(ループ途中の書き換えは拒否しない)。A11・A12 を追加。
- CP1 実演: 評価計画(小さな CLI 題材・見本の型から作成)は書き始めから検査合格まで約 1 分半。実装役の作業時間は約 42 分(テスト作成を含む)。
- CP1 実演で、題材側の誤り(わざと壊した版の末尾に改行が無く、出力に数字が混ざった)により停滞の判定が一度ずれた。実行器は正しく採点しており、題材を直して再実行で plateau を確認した。

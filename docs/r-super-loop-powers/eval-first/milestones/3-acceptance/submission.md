# Approval Submission — eval-first / Milestone 3: acceptance(CP1)

## 元ゴールと対象
- Goal Frame: ゴールループが、作業の最初に「何をもって合格か」と「AI が自分で確かめる手段」を決めて用意し、その基準に向かって人間を待たずに回ること。人間には機械で確かめられない点と最初の合意との差だけを確認してもらう。
- 対象: Milestone 3: acceptance(**Checkpoint CP1**。範囲は M1〜M3)
- ループ強度: MVP

## 変更の要約(最大5項目)
1. 確認依頼の型 `templates/human-review-report.md`: 「AI が確かめ済みの点と結果」「人間に見てほしい点(固定 ID)」「見せない確認項目(文脈分離の限界の注記)」「事後報告(省略時)」に分離。`templates/follow-up.md` を新設。Codex 版へ手で複写。
2. `bin/acceptance-check.ps1`: `-Snapshot`(合意版の固定。上書き拒否、版 2 以降は人間の承認記録が必須)/ `-Check`(4 条件と強度・方式・契約で AUTO か HUMAN。HUMAN の理由とハッシュの差を出す)/ `-RecordAuto`(AUTO のときだけ受け入れ記録を書く)/ `-VerifyAccept`。
3. `bin/eval-common.ps1`: ゲート判定の機械欄の読取(最後の JSON フェンスだけ。壊れていれば不明)、Checkpoint 範囲の解決、合意ハッシュ、受け入れ記録の検査。
4. `bin/loop-log.ps1`: `eval-contract` のゴールで確定(finalization)へ進むとき、受け入れ記録の機械欄と、省略時の再判定・事後報告節を確かめる。契約なしのゴールは従来どおり。
5. 手順: evaluation.md 6〜8 節、workflow-b の B-6(機械欄の形と「取り消せない操作は申告でなく差分と操作記録から判定」)・B-7・B-8・B-10、workflow-a の A-8(合意の固定)、SKILL.md ゲート保護ルール 3 に 1 文。

## Checkpoint配置
CP1 = M3(範囲 M1〜M3)。goal-plan.md の配置どおり。

## 判断記録
`milestones/3-acceptance/decisions.md`。ゲートに関わる主な点:
- Agent 仮説 HOW: 合意ハッシュの対象(疎通記録・status は含めない)、機械欄への `agreementVersion`・`evidenceHashes` の追加、submission の「操作記録」節を判定材料に(A11)、範囲の解釈と operations 宣言で HUMAN(A12)。
- 低確信: A11(提出の型に節が無いと省略が効かない)、A12、acceptance-check のテストが約 5 分。

## 承認基準との対応表

| Goal Frameの承認基準 | 対応する成果・証拠 | 状態 |
|---|---|---|
| 1. 自動テストがすべて合格 | Opus が `tests/` 全 17 本を再実行し ALL PASS(最長 acceptance-check 317 秒)。実装役の報告も同じ | 満たす(M3 時点) |
| 2. 評価の設計が必須 | M1・M2 で充足。CP1 実演で「欠けた計画を検査が拒否 → 実装の開始も拒否 → 完成した計画で合格 → 実装開始の検査(環境 ready)」を通しで確認 | 満たす |
| 3. 確認依頼が分かれている | 型の 4 区分。B-7 の CP1 依頼をこの型で作る | 満たす(型)/ CP1 で利用者が確認 |
| 4. 条件付きの省略 | `acceptance-check.tests.ps1`(four-conditions-16・high-reliability-human・always-human・no-contract-human・optional-fail-human・incomplete-human・holdout-fail-human・gate-* ・operations-empty-gate-present-human・record-auto-* ほか)、`eval-flow.tests.ps1`(AUTO の通しと HUMAN)、`loop-log.tests.ps1`(finalize-needs-accept・finalize-no-contract-unchanged)。CP1 実演で AUTO・閾値変更で HUMAN(HASH_DIFF: stop)・humanReview ありで HUMAN・HUMAN 時の自動記録拒否・事後報告なしの確定拒否 | 満たす |
| 5. 止め方 | M2 で充足。CP1 実演で plateau(試行 3 で停止、成果物を変えた続行を REFUSED)・max-trials(試行 2 で停止) | 満たす |
| 9. SKILL.md 容量 | LF 換算 24557 / 24576、skill-layout 合格 | 満たす |
| 6・7・8 | M4・M5 | 未(範囲外) |

## テスト・検証証拠の要約
- 機械判定: m3-impl(前セッションで報告なし・変更なし)→ 新しいラベルで再委譲 m3-impl-2 → `impl-check.ps1` **STATUS: OK**(受け入れ条件 11 件すべて MET、報告と git の変更 14 ファイルが一致、未報告の変更なし)。
- Opus の再実行(実装役以外、2026-12-12): **`tests/` 全 17 本を 1 本ずつ実行し、すべて ALL PASS・終了コード 0**。所要秒: acceptance-check 317 / eval-flow 47 / loop-log 68 / skill-layout 2 / codex-status 7 / resume-inject 24 / codex-run 43 / design-doc 76 / human-message-check 27 / roles-sync 4 / context-meter 10 / scout 61 / eval-plan 54 / impl-check 80 / parallel 269 / resume-packet 9 / eval-run 146(すべて 600 秒未満)。`sync-templates -Mode Verify`(13 templates)・`sync-roles -Mode Verify` ともに OK。
- CP1 実演(Opus・一時ディレクトリ): `milestones/3-acceptance/cp1-demo/demo-log.md`(台本 `cp1-demo.ps1`、評価計画の見本・pass の run・AUTO の受け入れ記録の写しを同じフォルダに保存)。評価計画の作成は書き始めから検査合格まで約 1 分半(1 回目の実行。台本全体を書く時間を含み、見本の型からの作成。ログは題材を直した 2 回目の実行で 11:58:18)。実演のゲート判定ファイルは台本が書いたテストデータ。
- 見せない確認項目: 実演で H1(空フォルダで 0 を返す)を `-IncludeHoldout` で実行し 1/1 合格。このゴール自身は評価計画を持たない(契約なし)ので holdout の実行は無い。

## 操作記録
- なし(実装役の外で行った操作は、一時ディレクトリでの実演だけ。リポジトリでの `-RecordAuto`・コミット・マージ・外部への送信は行っていない)

## 評価計画
対象外(このゴールの state.md に `eval-contract` は無い。`always-human`)

## 残存未知リスト

| 未知 | 重要度 | 許容可否の自己評価と理由 |
|---|---|---|
| A8 契約の書き忘れで無検査になる(M1 から継続) | 中 | B-1 の申し送りどおり、M3 では検出を足さない(既存ゴールの挙動を変えない制約)。**CP1 で利用者に「検出を足す / 運用の懸念に回す」を決めてもらう** |
| A4 見せない確認項目の読み(確信度 低) | 中 | CP1 で利用者に示す(実演で H1 を実行済み) |
| A10 `needsHuman` を含むマイルストーンは全基準が自動で動かない | 中 | 安全側。運用で見る |
| A11 提出の型に「操作記録」節が無いと、条件付きのゴールでも省略が効かない | 中 | 安全側に倒れる(HUMAN になるだけ)。M5 の仕上げで型に足すかを決める |
| A12 Checkpoint 範囲の解釈 | 低 | 曖昧なときは HUMAN。運用で見る |
| A9 ループ途中の基準の書き換えは拒否されない | 低 | 受け入れ時点で検出される(実演で確認)。運用で見る |
| ゲートは提出文書だけで判定しコードは見ない(A6 の限界) | 低 | 変更ファイルは git 差分で機械的に作るので、申告漏れは機械側で補う |
| acceptance-check のテストが約 5 分 | 低 | 600 秒未満。遅い環境で余裕が少ない。運用で見る |

## 仮定台帳サマリ
- A6: 検証済み。A9: 一部検証済み(受け入れ時点の検出)。A11・A12: M3 で追加(未検証)。
- A1・A3・A4・A7・A8・A10: 未検証のまま(A1 は CP3、A3 は CP2、A7 は M5、A4・A8 は CP1 で利用者に示す)。

## 既知リスク・未解決事項・意図的対象外
- 意図的対象外: 見本・Best of N(M4)、成績表と待ち文の統一・提出の型(M5)。
- 改行: 実装役が一部を LF で保存(git の正規化で CRLF に変わる旨の警告が出る。内容の差ではない)。

## Opusの推奨判定
- 推奨: PASS
- 根拠: 承認基準 3・4 を型・機械検査・手順の 3 つで満たし、CP1 実演で AUTO と HUMAN の両経路・止める条件・確定入口の拒否を通しで示した。impl-check は OK、Opus の再実行も合格。残る未知はすべて記録し、A4・A8 は CP1 で利用者に示す。否定リストに触れる操作は行っていない。

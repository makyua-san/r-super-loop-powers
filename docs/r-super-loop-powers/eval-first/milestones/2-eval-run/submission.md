# Approval Submission — eval-first / Milestone 2: eval-run

## 元ゴールと対象
- Goal Frame: ゴールループが、作業の最初に「何をもって合格か」と「AI が自分で確かめる手段」を決めて用意し、その基準に向かって人間を待たずに回ること。人間には機械で確かめられない点と最初の合意との差だけを確認してもらう。
- 対象: Milestone 2: eval-run(非 Checkpoint。次の Checkpoint は 3-acceptance)
- ループ強度: MVP

## 変更の要約(最大5項目)
1. 評価の実行器 `bin/eval-run.ps1`: 対象マイルストーンの基準を時間制限付きで実行し、`eval-runs/<milestone>/<run>.json` に結果(各基準の status・必須/任意・点数・判定)を残す。同じ成果物の再確認は試行に数えず、過去の結果も上書きしない。
2. 止める条件: `Get-StopVerdict` が pass / continue / plateau / max-trials / incomplete を返す。plateau・max-trials は止めた記録を残し、再開には decisions.md の名指しの許可が要る。基準・閾値の変更は新しい系列として直前の系列を記録。
3. 見せない確認項目: `-IncludeHoldout` のときだけ実行し、点数・停滞計算に混ぜず別記録。手順書には「仮定 A4 の読みに基づく試行で、利用者の確認前」「見えない保証は無い」と明記。
4. 取り消せない操作: `needsHuman` の環境の疎通確認と、それを含むマイルストーンの基準は実行せず incomplete(needs-human)。
5. 手順書 evaluation.md に 3〜5 節(採点・止める条件と再開・見せない確認項目)、workflow-b の B-2・B-3・B-6 に 1 行ずつ参照、再開パケットに評価の状態を固定表示。

## Checkpoint配置
対象外

## 判断記録
`milestones/2-eval-run/decisions.md`。ゲートに関わる主な点:
- Agent 仮説 HOW: 指紋は内容ハッシュのみ(コミットだけで試行が増えない)、時間切れ・実行不能は「記録なし」、系列変更の記録(A9)、`needsHuman` を含むマイルストーンは全基準を止める(A10)。
- 低確信: A9(基準の書き換えで数え直せる。機械の拒否は M3)、A10、A4。

## 承認基準との対応表

| Goal Frameの承認基準 | 対応する成果・証拠 | 状態 |
|---|---|---|
| 1. 自動テストがすべて合格 | `tests/` 全 15 本 ALL PASS(実装役。最長 parallel 244 秒)。Opus が eval-run・resume-packet・skill-layout を再実行し ALL PASS | 満たす(M2 時点) |
| 2. 評価の設計が必須(AI が自分で確かめる手段) | 実行器と採点(all-pass / required-fail-not-averaged / timeout-incomplete / missing-command-incomplete)、疎通の証拠の往復(probe-roundtrip) | 満たす(M1 と合わせて) |
| 5. 止め方 | 欄(M1)+止める判定(plateau / max-trials / same-fingerprint-not-counted / restart-keeps-count / criteria-change-resets-history / series-change-recorded)+手順(evaluation.md 4: 止めた記録を残して B-4 へ、再開は decisions.md の許可) | 満たす |
| 4. 条件付きの省略 | 判定材料(run 記録で必須・任意・incomplete を区別)まで。判定は M3 | 一部(土台) |
| 8. 成績表 | run 記録の形まで。集計は M5 | 一部(土台) |
| 9. SKILL.md 容量 | 変更なし(LF 換算 24519 / 24576)、skill-layout 合格 | 満たす |
| 3・6・7 | M3・M4 | 未(範囲外) |

## テスト・検証証拠の要約
- 実装役(m2-impl): eval-run(約 130 秒)・resume-packet・eval-plan・loop-log・impl-check・skill-layout・sync Verify と残り全テストが ALL PASS。
- 機械判定: m2-impl は `STATUS: INCOMPLETE`(受け入れ条件 10「時間切れの題材は 1〜2 秒」が PARTIAL)→ 差分だけを再委譲(m2-impl-2: テストの待ち時間 2 か所を 2 秒以下に)→ `STATUS: OK`(10 件すべて MET、報告と git の変更が一致)。
- Opus の再実行: eval-run / resume-packet / skill-layout ALL PASS。既存テストの変更は追加のみ(resume-packet.tests.ps1 +41/-0)。
- B-1 の注意点 10 件はすべて受け入れ条件に入れて委譲し、対応するテスト(probe-roundtrip、series-change-recorded、commit-only-change、run-record-results-fields、no-criteria-no-score、needs-human-not-run、packet-no-contract-unchanged ほか)が合格。

## 評価計画
対象外(このゴールの state.md に `eval-contract` は無い)

## 残存未知リスト

| 未知 | 重要度 | 許容可否の自己評価と理由 |
|---|---|---|
| A8 契約の書き忘れで無検査になる(M1 から継続) | 中 | 許容可: 期限は CP1。CP1 までに機械の検出を用意するか、評価パッケージで人間に示す |
| A9 基準の書き換えで止める条件を数え直せる | 中 | 許容可: 系列変更は記録と再開パケットに残る。合意版との突き合わせは M3 で作る |
| A10 `needsHuman` を含むマイルストーンは全基準が自動で動かない | 中 | 許容可: 安全側。手間の増減は運用で見る |
| A4 見せない確認項目の読み(確信度 低) | 中 | 許容可: 仮の扱いと明記済み。CP1 で利用者に示す |
| 実行器の通し(実ゴールでの採点)が一時ディレクトリの題材だけ | 中 | 許容可: CP1 の小さな CLI 題材の通しで示す |
| 指紋が ignore 対象・作業ツリー外の変更を見ない/大きなリポジトリでの所要時間が未測定 | 低 | 許容可: 運用で見る |
| `pass` は「必須が全通過」で任意の失敗を含みうる | 低 | 許容可: run 記録で区別でき、evaluation.md に明記。M3 は verdict だけで省略条件を読まない(申し送り) |

## 仮定台帳サマリ
- A5: 検証済み(probe-roundtrip)。
- A9・A10: M2 で追加(未検証)。A1〜A4・A6〜A8: 未検証のまま。

## 既知リスク・未解決事項・意図的対象外
- 意図的対象外: 確認依頼の分離・省略・合意版との突き合わせ(M3)、見本・Best of N(M4)、成績表と workflow-b の待ち文の統一(M5)。SKILL.md は触っていない(残り 57 バイト)。
- テンプレートの見本 probe の引用符を修正(SCOPE より広いが見本の不具合修正。Codex 版にも複写し Verify OK)。

## Opusの推奨判定
- 推奨: PASS
- 根拠: 承認基準 5 を欄・判定・手順の 3 つで満たし、基準 2 の実行部分も機械検査で示した。再委譲を経て impl-check は OK。残る未知はすべて未検証として記録し、M3・CP1 に確かめる経路がある。否定リストに触れる自動実行は無い。

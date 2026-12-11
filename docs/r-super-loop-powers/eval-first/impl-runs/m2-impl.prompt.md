# 委譲: m2-impl(マイルストーン 2-eval-run)

## TECHNICAL ASSESSMENT

## M2

1. **採用方式**
   - plan の `eval-run.ps1` と純粋関数 `Get-ArtifactFingerprint`・`Get-StopVerdict` を採用する。採点は Opus が起動する。
   - 比較単位は milestone＋`criteriaHash`。ハッシュは対象 criteria、環境の測定条件、holdout の定義・内容から正規化して作る。日時、ready への更新、証拠ファイル名は比較条件へ含めない。
   - 同じ成果物の再確認は試行数を増やさず、過去の結果も上書きしない。再確認の実測結果は `eval-runs/<milestone>/checks/<一意ID>.json` に保存し、元と同じ run 番号と `counted: false` を付ける。

2. **触るファイル・関数**
   - 新設：`bin/eval-run.ps1`、`tests/eval-run.tests.ps1`。
   - `bin/eval-common.ps1`：指定の 2 関数、正規化ハッシュ、実行履歴・疎通証拠の読取。
   - [R/bin/codex-common.ps1](C:/Users/makyu/Desktop/project/r-super-loop-powers/docs/r-super-loop-powers/eval-first/ref-snapshot/bin/codex-common.ps1:59)：既存 `Register-ProcessHandle`（59 行）、`Get-ProcessExitCode`（65 行）、`Stop-ProcessTree`（80 行）を利用する。
   - `R/bin/resume-packet.ps1`：`Get-Newest`（70 行）、判定取得（128 行）、`$sections`（180 行）、`Join-Packet`（202 行）。
   - `R/references/workflow-b.md`：B-2 検証（30 行）、B-3（54 行）、B-4（76 行）、B-6（85 行）。`references/evaluation.md`、`tests/resume-packet.tests.ps1`。

3. **作業順**
   - `Get-StopVerdict` の時系列検査、指紋検査、子プロセス実行、結果保存、停止と再開、holdout、再開パケットの順。
   - コマンドは Windows PowerShell 5.1 の別プロセスで実行する。`-NoProfile -NonInteractive -EncodedCommand`、WorkDir 固定、標準出力／標準エラーを別保存。`Start-Process` は Hidden とし、直後にプロセスハンドルを保持する。
   - 終了コード 0 を必須とし、`expect=exit0` はそれだけ、その他の expect は出力への文字列包含で判定する。正規表現として解釈しない。
   - 各項目の timeout に加え、実行器全体に 570 秒の予算を置く。残り時間を各項目へ割り当て、未実行は未完了として記録する。
   - `-Probe` は probe 証拠を保存し、成功した証拠を Opus が環境の `probeRef` に反映する。計画ファイルを実行器が黙って書き換えない。

4. **既知のリスクと回避**
   - 指紋へ運用記録を含めると、評価結果や gate の保存だけで証拠が失効する。既存 `impl-check` と同じ `docs/r-super-loop-powers/` の記録領域を成果物指紋から除外し、評価計画・合意資料・見本・holdout は別ハッシュで検査する。この補足が plan の指紋方式に必要。
   - HEAD、変更状態、追跡済み／未追跡のパス、内容ハッシュ、削除を含める。Git の取得は NUL 区切りを使い、日本語・空白・rename を扱う。既存 `Get-DirtyPath` の行単位解析をそのまま複写しない。
   - 評価前後で指紋を比較し、評価中に成果物が変わった結果は `incomplete`。Git／ハッシュ取得失敗を空の指紋として通さない。
   - 判定順は **実行不能・時間切れ → incomplete、必須全通過 → pass、停滞 → plateau、上限 → max-trials、残り → continue**。任意項目の時間切れがあるのに pass にしない。
   - 初回は停滞回数 0。次回以降、従来最高点からの改善が `minGain` 未満なら連続回数を増やす。同点・悪化も停滞に含む。
   - 同指紋の再確認は停滞・上限のカウンタを進めない。既に停止した状態の解除にも使わせない。

5. **検証コマンド**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-run.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\resume-packet.tests.ps1
   ```

   - M1 の 5 テストも再実行する。timeout 題材は 1 秒程度とし、実際に 600 秒待つ検査を作らない。
   - `plateau` の 75→75.5→75.8 は純粋関数の題材にする。CLI の採点は実際の合否率で検査し、小数点のために大量の子プロセスを起動しない。

6. **迷わせない指示**
   - 停止記録は run・理由・criteriaHash を持つ。再開には、その停止 run を名指しした `decisions.md` の機械欄と B-4 の判断参照を要求する。再開許可は一度だけ使い、累積試行番号を保持する。閾値変更は再承認対象。
   - holdout の `path` は GoalDir 相対の検査用 `.ps1` とする。同じ実行器で実行し、対応 criterion の timeout を継承、exit 0 で合格とする。入力・期待・実測の説明を実行結果に残す。
   - holdout は score と停滞計算へ混ぜない。必須 criterion に対応する holdout の未実行・失敗は受け入れを止める。
   - 再開パケットの「待ち」節へ、計画パス・合意版・停止理由／run・必要な判断・対象の humanReview を固定表示する。切詰め対象の「直近の判定」だけへ置かない。既存 1〜9 節の順は維持する。
   - `same-fingerprint-not-counted` は出力保存後・gate 保存後にも検査する。`-IncludeHoldout` の再確認でも番号据え置きと過去結果の保持を確かめる。


## ACCEPTANCE CRITERIA

インターフェース・出力の形・テスト名は plan `docs/superpowers/plans/2026-12-09-eval-first.md` の「Global Constraints」「Review Focus」(13〜35 行)と「## M2」節(115〜147 行)が正本。チェックボックスは進め方の目安で、手順の順序は上の TECHNICAL ASSESSMENT 3 を優先する。背景は spec `docs/superpowers/specs/2026-12-09-eval-first-design.md` の 5 章・9 章。M1 で作った `bin/eval-common.ps1`・`bin/eval-plan.ps1`・`references/evaluation.md` の上に足す。

1. `tests/eval-run.tests.ps1` を新設し、plan M2 の全検査(`all-pass` `required-fail-not-averaged` `timeout-incomplete` `missing-command-incomplete` `plateau` `max-trials` `same-fingerprint-not-counted` `fingerprint-sees-untracked` `restart-keeps-count` `criteria-change-resets-history` `probe-not-a-trial` `holdout-separate` `holdout-not-in-score`)が `ALL PASS`。`same-fingerprint-not-counted` は出力保存後・gate 保存後・`-IncludeHoldout` の再確認でも番号据え置き・過去結果保持を確かめる(アセス 6)。
2. 疎通の証拠の往復: `eval-run.ps1 -Probe` が書いた証拠を `probeRef` に反映した計画が `eval-plan.ps1 -Stage implementation` を通ることをテスト(`probe-roundtrip`)で示す。証拠の形は M1 の `envId / probeHash / at / exitCode / outputPath`。
3. 系列の切り替えを隠さない: 基準・閾値・holdout の変更で `criteriaHash` が変わったとき、新しい系列の最初の run 記録に、直前の系列の criteriaHash・試行数・最新 verdict を `previousSeries` として残す(テスト `series-change-recorded`)。再開パケットにも系列が変わった事実を出す。evaluation.md に「基準・閾値の変更は decisions.md の記録と再承認が要り、記録なしの変更は不可」と書く。
4. コミットだけの変化: 内容を変えずにコミットしたとき(HEAD だけ変わる)の試行の数え方をテスト(`commit-only-change`)で確定させ、その挙動を evaluation.md に 1 行で書く。望ましいのは、成果物の内容(追跡ファイルの内容ハッシュ)が同じなら同じ指紋とみなすこと。実装が HEAD を含める方式のままなら、その旨を報告の unresolved に書く。
5. run 記録から区別できること: 各 run ファイルの `results[]` に `required`・`passed`・`status`(`passed|failed|timeout|not-run|error`)を持たせ、run 全体にも `requiredPassed`・`optionalFailed`・`incompleteCount` を持たせる。`pass` は「必須が全通過」であり、任意の失敗・時間切れがあっても `pass` になりうることを evaluation.md に明記する(M3 は verdict だけで省略条件を読まないための材料)。ただしアセス 4 のとおり、任意項目を含め時間切れ・実行不能が 1 件でもあれば verdict は `incomplete`(`pass` にしない)。
6. 実測でない値を数字に見せない: 起動不能・時間切れは 0 点の実測として扱わず `incomplete`。対象 milestone の criteria が 0 件なら `STATUS: FAILED`(または `incomplete`)で `SCORE:` は `記録なし`(テスト `no-criteria-no-score`)。
7. 取り消せない操作を自動で走らせない: `needsHuman: true` の環境の `-Probe`、およびその環境を参照する基準のコマンドは実行せず、`incomplete` として理由(`needs-human`)を記録する(テスト `needs-human-not-run`)。evaluation.md に「AI は提案まで、実行は人間の確認後」を再掲。
8. 手順書: evaluation.md に plan M2 Task 2 の 3・4・5 節(B-3 後に Opus が `eval-run.ps1` で採点、実装役の自己検証や実装役が作った run ファイルは根拠にしない / 止める条件: plateau・max-trials は止めた記録を残して B-4 へ、再開には停止 run を名指しした decisions.md の記録が要る、閾値を無断で下げない / 見せない確認項目: `evaluation/holdout/` に置き実装依頼には ID と公開例だけ、「文脈を分けるだけで、見えない保証は無い」、B-6 前に `-IncludeHoldout` で確かめ、失敗も隠さず submission に載せる)を足す。見せない確認項目は「仮定 A4 の読みに基づく試行で、利用者の確認前」と書き、確定した要望の書き方をしない。workflow-b.md の B-2・B-3・B-6 に 1 行ずつ参照を足す。
9. 再開パケット: `eval-contract: 1` のゴールでは評価計画の所在・最新の verdict・止めた状態(停止 run・理由・必要な判断・対象の humanReview)を「待ち」節に固定表示する(アセス 6。既存 1〜9 節の順は維持)。テスト `packet-keeps-eval-stop` と、契約の無いゴールでは従来どおりの出力であること(`packet-no-contract-unchanged`)。
10. 既存のテストは追加のみ・削除や緩和をしない。`tests/` 配下の全テストファイルと `scripts\sync-templates.ps1 -Mode Verify` が合格する。時間切れの題材は 1〜2 秒にし、どのテストファイルも 600 秒未満(`parallel.tests.ps1` は M1 時点で約 246 秒。触らない)。

## SCOPE

触ってよい:
- 新設: `skills/r-super-loop-powers/bin/eval-run.ps1`、`tests/eval-run.tests.ps1`
- 変更: `skills/r-super-loop-powers/bin/eval-common.ps1`・`bin/eval-plan.ps1`(probe 証拠の往復に要る範囲だけ)・`bin/resume-packet.ps1`・`references/evaluation.md`・`references/workflow-b.md`(1 行ずつの参照のみ)・`templates/eval-plan.md`(holdout の書き方の説明が要る場合だけ。変えたら `skills-codex/r-super-loop-powers/templates/eval-plan.md` に手で複写)、`tests/resume-packet.tests.ps1`
- `bin/codex-common.ps1` の既存関数は呼び出して使ってよい(変更はしない)

触らない:
- `skills/r-super-loop-powers/SKILL.md`(残り 57 バイト)、`policy.md`、`hooks/`、`agents/`、`references/workflow-a.md`、`skills-codex/` のテンプレート以外
- `docs/` 配下すべて(`ref-snapshot/` は読むだけの写し。TECHNICAL ASSESSMENT の `R/...` は `skills/r-super-loop-powers/...` の対応ファイル)
- `scripts/sync-templates.ps1 -Mode Copy` は使わない
- コミット・push はしない。題材の一時 git リポジトリはテストの一時ディレクトリの中だけで作る

## VERIFICATION

各コマンドを独立して実行し、終了コード 0・`ALL PASS`・所要 600 秒未満を確認する(リポジトリのルートで):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-run.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\resume-packet.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-log.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\impl-check.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
```

最後に `tests\*.tests.ps1` の残り全部(`parallel` を含む)も 1 回ずつ流し、失敗が無いことを確認する(失敗した行だけ報告に書く)。各テストファイルの所要秒数を報告に書く。

## OPEN ASSUMPTIONS

- A5(疎通の証拠の形が M2 の `-Probe` と合う)— このマイルストーンで確かめる(受け入れ条件 2)。
- A4(見せない確認項目の読み。確信度 低)— 未検証。利用者の確認は CP1。手順書では仮の扱いと明記する。
- A7(人間待ちの書き方 `人間: …`)— M2 では workflow-b の待ち文は変えない(M5 の前にそろえる)。
- A8(契約の書き忘れが無検査で通る)— M2 の範囲外。
- このゴール `eval-first` 自身の state.md には `eval-contract` が無く、後から付けない。実行器の検証は一時ディレクトリの題材で行う。

## OUTPUT

最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

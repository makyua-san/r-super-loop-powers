# 委譲: m1-impl(マイルストーン 1-eval-plan)

## TECHNICAL ASSESSMENT

## M1

1. **採用方式**
   - plan の共通関数＋CLI＋既存入口での検査を採用する。`Read-EvalPlan`、`Test-EvalPlan`、`Test-EvalContract`、`Get-FileHashHex` の名前・戻り値は変更しない。
   - 内部に `Get-EvalPlanErrors(GoalDir, Stage, Milestone)` を追加し、読取・構造検査・証拠ファイルの検査を集約する。入口ごとの検査内容の複製を避ける。
   - `plan-bom` は **読めて OK**。plan 28 行の総括と矛盾するが、同 68 行の具体的な期待結果と既存の読取関数に従う。

2. **触るファイル・関数**
   - 新設：`bin/eval-common.ps1`、`bin/eval-plan.ps1`、`templates/eval-plan.md`、`references/evaluation.md`、`tests/eval-plan.tests.ps1`。
   - [R/bin/loop-log.ps1](C:/Users/makyu/Desktop/project/r-super-loop-powers/docs/r-super-loop-powers/eval-first/ref-snapshot/bin/loop-log.ps1:126)：`Get-Field`（66 行）、`Set-Field`（73 行）、更新案の組立（126 行）、書込（137 行）、記帳（148 行）、印（164 行）。
   - [R/bin/impl-check.ps1](C:/Users/makyu/Desktop/project/r-super-loop-powers/docs/r-super-loop-powers/eval-first/ref-snapshot/bin/impl-check.ps1:47)：`Complete-Check`（47 行）、`-Prepare`（146 行）、`-SaveReport`（169 行）。
   - `R/bin/parallel.ps1`：`Invoke-Prepare`（187 行）、最初の変更が始まる 244 行より前。
   - `R/orchestrator-main.md`：description（3 行）、起動時チェック 9（32 行）、ディレクトリ契約（42 行）、state 雛形（70 行）。
   - `R/references/workflow-a.md`：A-0（34 行）、A-4（62 行）、A-5（77 行）、A-6（80 行）、A-8（90 行）。`R/templates/approval-submission.md`、既存の入口・配置テストも変更する。

3. **作業順**
   - plan 指定の検査を先に追加し、失敗を確認する。JSON の型・必須キー・ID 参照を実装してから入口へ接続する。
   - `assumptions`・`criteria`・`environment`・`milestones` は非空を要求する。対象 milestone の criteria/environment 参照も非空とし、必須 criterion を最低 1 件要求する。
   - bool は実際の JSON bool、時間上限は整数 1〜600。`humanReview` はキーの存在と配列型を検査し、明示的な `[]` を許す。欠落と空配列を同じ扱いにしない。
   - 環境には追加項目 `probeRef` を設ける。証拠 JSON は環境 ID・probe のハッシュ・日時・終了コード・出力パスを持つ。implementation 検査では `ready` と証拠の整合を要求する。M1 の疎通証拠は Opus が実行結果から記録し、M2 の `-Probe` が同じ形式を生成する。
   - `loop-log` は全引数を反映した `$newState` をメモリで完成させ、既存 design gate と評価検査を通してから書く。拒否時は state、call-log、events、resume 関連をすべて不変にする。
   - `impl-check -Prepare` の対象 milestone は state の `milestone` から取得する。ラベルから推定しない。`parallel -Prepare` は指定された **両方** を implementation 検査する。
   - 最後に events・check.json、手順書、配置検査、テンプレート同期を接続する。

4. **既知のリスクと回避**
   - `Set-Field` は存在しない欄を追加しない。A-0 の state 作成時に `eval-contract: 1` を含め、そこから既存 setter を使う。汎用 setter を「未知の欄も追加する」仕様へ変えない。
   - 契約の検出は更新前・更新後の両方を見る。既に `1` の契約を `-Clear`／`-Set` で無効にして検査を回避する更新は拒否する。
   - 新しい検査は契約のあるゴールだけ。events/check.json の観測は契約の有無と独立させ、このゴール自身の実装記録も取れるようにする。
   - `Complete-Check` の全終了経路から、`-SaveReport` 時の実判定を `.check.json` に保存する。`changedFiles` は `$actual`、未算出なら空配列。追加の `milestone` は Prepare 時に保存した文脈から取得する。最初の判定記録を再検査で上書きしない。
   - PowerShell 5.1 では配列の結果を呼出側で `@(...)` に包み、JSON 出力には十分な `-Depth` を指定する。dot-source 時に処理を実行する共通ファイルにはしない。
   - **文字コードは plan の一律指定から例外を置く。** 日本語リテラルを含む `.ps1` は UTF-8 BOM 付きとする。既存 `loop-log`・`parallel`・`resume-packet` は BOM がテスト条件。生成データは BOM なし。既存 state/call-log の改行保持も維持する。

5. **検証コマンド**
   - 各コマンドを独立して実行し、終了コード 0・`ALL PASS`・所要 600 秒未満を確認する。

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-log.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\impl-check.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\parallel.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
   ```

6. **迷わせない指示**
   - plan の `gate-via-set` に加え、`-SetPhase` と `-Set`・`-Clear` の併用、契約解除、拒否時のファイル一覧・内容不変を検査する。
   - events は一意ファイルへ保存し、`changes` に旧値／新値を入れる。集計用に milestone・checkpoint・待ち種別も付加する。人間待ちの新しい手順文は `人間: …` と明示し、並行待ちと区別する。不明な待ちは `unknown`。
   - spec 5.9 の「M1 から記録」を守るため、B-6 各回の `gate-decision-<連番>.md` 保存ルールもここで追記する。既存の `gate-decision.md` は最新結果として残す。
   - 同期対象は新規 eval-plan と変更した approval-submission。`scripts/sync-templates.ps1` のモードは **Copy/Verify** であり、`Sync` は存在しない。Copy は複写先全 Markdown を削除してからコピーするため、今回は対象ファイルだけを反映して Verify する。
   - このゴールの現 state には契約欄がない。後付けで適用範囲を変えず、`always-human` と従来の受け入れを維持する。強制検査の実証は契約付きの題材で行う。


## ACCEPTANCE CRITERIA

詳細なインターフェース・JSON 必須キー・テスト名は plan `docs/superpowers/plans/2026-12-09-eval-first.md` の「Global Constraints」「Review Focus」と「## M1」節(36〜114 行)が正本。チェックボックスは進め方の目安で、手順の順序は上の TECHNICAL ASSESSMENT 3 を優先する。仕様の背景は spec `docs/superpowers/specs/2026-12-09-eval-first-design.md` の 5 章・9 章。

1. `tests/eval-plan.tests.ps1` を新設し、plan M1 Task 1 Step 1 に挙げた全検査(`plan-ok` `missing-assumptions` `missing-criteria` `missing-environment` `missing-stop` `missing-humanReview` `placeholder-rejected` `unknown-id` `duplicate-id` `assumption-needs-evidence` `timeout-over-10min` `impl-needs-ready` `mock-required-unconfirmed` `mock-na-needs-reason` `no-contract-skipped` `plan-two-fences` `plan-broken-json` `plan-bom`)が `ALL PASS` になる。
2. 空配列の素通りを防ぐ: `criteria[]` が空、または `required: true` の criterion が 0 件の計画は `INCOMPLETE`(テスト `empty-criteria` `no-required-criterion`)。`assumptions` `environment` `milestones` も空なら `INCOMPLETE`。空配列を許すのは `humanReview` の各値だけで、`humanReview` キーの欠落と `[]` を区別する。
3. 入口での拒否: plan M1 Task 2 の検査(`loop-log`: `gate-eval-missing` `gate-via-set` `gate-no-contract` `gate-eval-ok` / `impl-check`: `prepare-eval-incomplete` / `parallel`: `prepare-eval-incomplete`)が合格する。加えて、`-SetPhase` と `-Set`・`-Clear` の併用、`eval-contract` を `-Clear` / `-Set` で外して検査を抜ける更新の拒否(テスト `contract-removal-refused`)、拒否時に state.md・call-log.md・events・resume 関連のファイルが一切変わらないこと、を検査する。
4. 記録形式: plan M1 Task 3 の検査(`event-written-on-set` `event-not-written-on-refused` `event-wait-open-close` `check-json-saved`)が合格する。events と check.json は `eval-contract` の有無に関係なく書かれる(このゴール `eval-first` 自身の記録が M1 以降たまる)。events の追加で call-log.md の行と state.md の従来の内容が変わらないことをテスト(`event-keeps-legacy-output`)で示す。
5. 既存ゴールの不変: `eval-contract` の無いゴールでは、入口検査・既存の出力が従来どおり(`gate-no-contract` ほか)。
6. 手順書: `references/evaluation.md` を新設し(plan M1 Task 4 の内容)、次を明記する: (a) A-0 で `eval-contract: 1` を書く(新規ゴールの state 作成時に含める) (b) 実装の開始は必ず `impl-check.ps1 -Prepare`(並行は `parallel.ps1` 準備)を通り、`-Stage implementation` の検査を受ける。これを通らない実装開始は無い (c) A-6 の確認項目として、Goal Frame の各承認基準が `criteria[].frameCriterion` か `humanReview` のどちらかに現れていること(機械化はしない) (d) `needsHuman` の準備は AI は提案まで、実行は人間の確認後 (e) B-6 各回の判定を `gate-decision-<連番>.md` として残し、`gate-decision.md` は最新結果として残す。workflow-a.md の A-0・A-4・A-5・A-6・A-8 に evaluation.md への 1 行の参照、`templates/approval-submission.md` に評価計画の欄を足す。
7. テンプレート `templates/eval-plan.md`: 各キーの説明 1 行ずつ+画面の無い小さな作業の短い見本 JSON(基準 1〜2 個・環境 1 行)。見本をそのまま埋めた計画で `plan-ok` が通る。
8. SKILL.md: ディレクトリ契約に `eval-plan.md`・`eval-runs/`・`events/`・`agreement/`・`follow-ups/` を足し、起動時チェック 9 に「評価は `references/evaluation.md`」を 1 行足す。description は縮約してよいが、ゴールループの起動語(ゴールループ / goal loop / ゴールエンジニアリング開発)を落とさない。ゲート保護ルールを削らない。LF 換算 24576 バイト以下(`skill-layout` に `evaluation-ref` を足し `ALL PASS`)。報告に SKILL.md の変更前後のバイト数(LF 換算)を書く。
9. `eval-plan.ps1` とテストは評価計画の `prepare` / `probe` / `command` を実行しない(M1 は型の検査だけ)。
10. 既存テストは追加のみ。既存の検査を削除・緩和しない。`tests/` 配下の全テストファイルと `scripts\sync-templates.ps1 -Mode Verify` が合格する。

## SCOPE

触ってよい:
- 新設: `skills/r-super-loop-powers/bin/eval-common.ps1`・`bin/eval-plan.ps1`・`templates/eval-plan.md`・`references/evaluation.md`、`tests/eval-plan.tests.ps1`、`skills-codex/r-super-loop-powers/templates/eval-plan.md`(テンプレートの複写だけ)
- 変更: `skills/r-super-loop-powers/bin/loop-log.ps1`・`bin/impl-check.ps1`・`bin/parallel.ps1`・`SKILL.md`・`references/workflow-a.md`・`templates/approval-submission.md`(と、その Codex 版の複写 `skills-codex/r-super-loop-powers/templates/approval-submission.md`)、`tests/loop-log.tests.ps1`・`tests/impl-check.tests.ps1`・`tests/parallel.tests.ps1`・`tests/skill-layout.tests.ps1`

触らない:
- `docs/` 配下すべて(`ref-snapshot/` は読むだけの写し。TECHNICAL ASSESSMENT の `R/...` は実装本体 `skills/r-super-loop-powers/...` の対応ファイルを指す。`R/orchestrator-main.md` は `SKILL.md` のこと)
- `skills-codex/` のテンプレート以外(Codex 単独版へは移植しない)、`hooks/`、`agents/`、`policy.md`、`references/workflow-b.md`(B-6 の連番保存ルールは evaluation.md に書く)
- `scripts/sync-templates.ps1 -Mode Copy` は使わない(複写先の全 Markdown を消す)。対象ファイルだけ手で反映してから Verify
- コミット・push はしない

## VERIFICATION

各コマンドを独立して実行し、終了コード 0・`ALL PASS`・所要 600 秒未満を確認する(リポジトリのルートで):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-log.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\impl-check.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\parallel.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
```

最後に `tests\*.tests.ps1` の残り全部も 1 回ずつ流し、失敗が無いことを確認する(失敗した行だけ報告に書く)。

## OPEN ASSUMPTIONS

- A1(成績表の数字)・A3(Best of N の読み)・A4(見せない確認項目の読み)・A2(Codex 単独版は範囲外)は未検証。M1 ではどれも確かめない。A2 に従い Codex 版はテンプレートの複写だけにする。
- このゴール `eval-first` 自身の state.md には `eval-contract` が無く、後から付けない(このゴールは `always-human`・従来の受け入れで進む)。入口の強制検査は、テストの一時ディレクトリの契約付き題材で示す。

## OUTPUT

最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

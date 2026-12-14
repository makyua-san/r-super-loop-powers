# 委譲: m4-impl(マイルストーン 4-mock-bon)

## TECHNICAL ASSESSMENT

## M4

1. **採用方式**
   - 見本の既存型を拡張し、Best of N は plan の専用 CLI を採用する。`parallel.ps1`・`impl-check` は流用しない。
   - 既定 2 案。モデルまたは指示の少なくとも一方が異なることを検査する。モデル違いと指示違いの両方を必須にはしない。

2. **触るファイル・関数**
   - 新設：`bin/best-of-n.ps1`、`tests/best-of-n.tests.ps1`。
   - `bin/eval-common.ps1` の見本証拠検査、`templates/eval-plan.md` の見本例、`tests/eval-plan.tests.ps1`。
   - `R/references/hearing.md`：見本生成（48〜60 行付近）。
   - `R/references/workflow-a.md`：A-4（62 行）、A-6（80 行）。`references/evaluation.md`、対応する Codex テンプレート。

3. **作業順**
   - `mock.artifacts` の要素を `{path, sha256}` に固定し、確認した版のハッシュを保存する。implementation 検査で実ファイルと照合する。
   - `mock-artifact-changed` を通してから Init → Collect → Compare → Select の順で実装する。
   - Init は一意な安全な案名、2 案以上、条件差を検査し、既存 ID の上書きを拒否する。
   - Init 後、Opus が manifest の `common` に共通要件・共通の事実・依頼文を固定し、各案の用途／未検証点を記入してから生成を依頼する。Collect はこれらの未記入も検査する。
   - Collect は各案の成果物ハッシュと終了時刻を保存する。Compare は同幅の HTML、HTML 案は相対パスの iframe、Markdown 案は HTML エスケープした pre とする。

4. **既知のリスクと回避**
   - `confirmedRef` は文字列の有無だけで通さず、参照先の hearing-log ラウンドが存在することまで検査する。人間が承認した意味判断は Opus／ゲートに残す。
   - 合意後に見本が変わったら、新しい回答参照とハッシュが必要。ハッシュだけの更新では確認済みに戻さない。
   - PowerShell 5.1 のネイティブ `powershell -File` は配列引数に制約がある。`-Variants` は PowerShell 内の `& <script> -Variants @(...)` で渡す。文字列は最初の `=` と最初の `|` だけで分割する。
   - 作成・収集・比較の再実行で既存案を消さない。Select 後の成果物変更も検出し、再収集・再確認を要求する。
   - 使用量の取れない案の費用を推定しない。開始／終了は Opus が生成の前後に実測記入し、採取時刻による代替はその旨を残す。

5. **検証コマンド**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\best-of-n.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
   ```

   - 指定検査に加え、同一条件、重複名、既存 ID、HTML 特殊文字、未収集での選択を検査する。テストでは実モデルを呼ばない。

6. **迷わせない指示**
   - 見本確認の期限は A-4 末。A-6 で未確認を差し戻し、実装開始まで延期しない。対象外は理由を記録する。
   - CP2 は Opus が同じ事実を使い、A＝表中心、B＝確認行動中心の 2 案を生成して比較提示する。モデル・指示の実際の差を表示する。
   - Select は人間の回答を得てから。スクリプトが案の優劣を決めない。不採用案も manifest と比較画面に残す。
   - 生成〜比較提示を 10 分以内の題材に収める。長引いても追加案を生成しない。


## ACCEPTANCE CRITERIA

インターフェース・出力・テスト名は plan `docs/superpowers/plans/2026-12-09-eval-first.md` の 13〜35 行と「## M4」節(192〜222 行)の Task 1・Task 2 が正本。チェックボックスは進め方の目安で、手順の順序は上の TECHNICAL ASSESSMENT 3 を優先する。背景は spec `docs/superpowers/specs/2026-12-09-eval-first-design.md` の見本・Best of N の節。M1〜M3 の `eval-common.ps1`・`eval-plan.ps1`・`references/evaluation.md` の上に足す。**plan M4 Task 3(CP2 の選択の反映)と CP2 の実演(2 案の生成・比較の提示・選択)は Opus と利用者が後で行うので、実装役はしない。**

1. 見本の必須化(plan M4 Task 1): `references/evaluation.md` に見本の節(ヒアリング中に早い見本、A-4 の終わりが最終期限。対象は画面・CLI 出力・レポート・AI の出力例。`mock.status` と確認記録 `confirmedRef`(hearing-log のラウンド)。対象外は理由を記録して省ける。合意済みの形を変えるときは確かめ直す)。`references/hearing.md` の見本の節に evaluation.md への 1 行、`references/workflow-a.md` の A-4 に見本確認の期限、A-6 の Goal Gate の観点に「見本が要る作業で確認記録があるか / 対象外の理由が妥当か」を 1 行ずつ。
2. 見本の指紋: `mock.artifacts` の要素を `{path, sha256}` に固定。`eval-plan.ps1 -Stage implementation` で実ファイルとハッシュを照合し、違えば `INCOMPLETE`(テスト `mock-artifact-changed`)。`confirmedRef` は参照先の hearing-log のラウンド見出しが実在しなければ不合格(文字列があるだけで通さない)。対象外(理由あり)は従来どおり通る。既存の `mock-*` 検査はそのまま合格。
3. `bin/best-of-n.ps1`(plan M4 Task 2 のインターフェースどおり): `-Init`(N≥2・安全で一意な案名・案どうしでモデルか指示の少なくとも一方が違う・既存 ID の上書き拒否)、`-Collect`(各案のファイル指紋と終了時刻。案のフォルダが空、または `common`・各案の用途/未検証点が未記入なら `STATUS: INCOMPLETE`)、`-Compare`(`hearing/bon-<id>/compare.html`。案を同じ幅で横に並べ、各案の model・指示の違い・向く用途・未検証の点を見出しに出す。HTML 案は相対パスの iframe、Markdown 案は HTML エスケープした pre)、`-Select <名> -Ref '<hearing-log のラウンド>'`(`selected` を記録。不採用の案は manifest にも比較画面にも残す。未収集・Select 後の成果物変更は拒否して再収集を求める)。出力は既存スクリプトと同じ KV 形式(`STATUS:` 行・`DIR:` 行)。スクリプトは案の優劣を決めない。
4. `tests/best-of-n.tests.ps1`: plan の 6 本(`init-needs-two` `init-records-model-and-instruction` `collect-fingerprints` `collect-empty-incomplete` `compare-html-lists-differences` `select-keeps-losers`)と、アセス 5 の追加(同一条件の拒否、重複名、既存 ID の上書き拒否、HTML 特殊文字のエスケープ、未収集での選択の拒否)が `ALL PASS`。実モデルは呼ばない。
5. `templates/eval-plan.md` の見本の例を新しい型(`{path, sha256}`・`confirmedRef`)にそろえ、Codex 版の対応テンプレートへは手で複写する(`sync-templates.ps1 -Mode Copy` は使わない)。
5b. `-Select` の `-Ref` も `confirmedRef` と同じく hearing-log のラウンド見出しの実在を検査する(CP2 の選択は Opus が hearing-log に新しいラウンドとして記録してから Select する運用。ラウンドが無ければ `STATUS: REFUSED`)。
5c. 既存記録との互換: `mock.artifacts` の型を固定しても、画面の無い作業が「対象外+理由」で通る経路と、`eval-contract` の無い既存ゴールの挙動は変えない。
5d. evaluation.md の Best of N の節に「点数をつけにくい選択に限る・常用しない(案の数だけ手間と費用が増える)」「比較のページは手元で見せるだけ。公開・外部送信はしない」「不採用案の開始・終了時刻も残す。費用は取れた分だけ記録し推定しない」「選択とは別に『案の違いは選ぶのに足りたか』を 1 問尋ねて記録する」を書く。
6. SKILL.md は原則変更しない。変更が要る場合も LF 換算 24576 バイト以下(`skill-layout` で確認)。変更したら前後のバイト数を報告に書く。
7. 既存テストは追加のみ・削除や緩和をしない。`tests/` 配下の全テストファイル、`scripts\sync-templates.ps1 -Mode Verify`、`scripts\sync-roles.ps1 -Mode Verify` が合格。どのテストファイルも 600 秒未満。

## SCOPE

触ってよい:
- 新設: `skills/r-super-loop-powers/bin/best-of-n.ps1`、`tests/best-of-n.tests.ps1`
- 変更: `skills/r-super-loop-powers/bin/eval-common.ps1`(見本の検査)・`bin/eval-plan.ps1`(見本の検査に要る最小限。理由を報告に書く)・`templates/eval-plan.md`(と Codex 版の対応テンプレートへの複写)・`references/evaluation.md`・`references/hearing.md`(見本の節に 1 行)・`references/workflow-a.md`(A-4・A-6 に 1 行ずつ)、`tests/eval-plan.tests.ps1`

触らない:
- `docs/` 配下すべて(`R/...` は `skills/r-super-loop-powers/...` の意味)
- `templates/human-review-report.md`(plan M4 Task 3 は後で別に行う)
- `policy.md`、`hooks/`、`agents/`、`references/roles.md`、`references/workflow-b.md`、`skills-codex/` のテンプレート以外
- `scripts/sync-templates.ps1 -Mode Copy` は使わない
- コミット・push・マージはしない

## VERIFICATION

各コマンドを独立して実行し、終了コード 0・`ALL PASS`(sync は OK)・所要 600 秒未満を確認する(リポジトリのルートで):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\best-of-n.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-roles.ps1 -Mode Verify
```

最後に `tests\*.tests.ps1` の残り全部も 1 回ずつ流し、失敗が無いことを確認する(失敗行と各ファイルの所要秒数を報告に書く)。

## OPEN ASSUMPTIONS

- A3(複数案は「モデルか指示を変えて違いのある案を出す」の意味)— 未検証。CP2 の実演で利用者が案の違いが選ぶのに足りるかを見る。実装役は「少なくとも一方が違う」の検査だけを作る。
- 費用(`usage`)は取れたときだけ記録し、推定しない。開始・終了時刻は Opus が生成の前後に記入する。
- このゴール `eval-first` 自身は `eval-contract` 無し。見本の新検査は一時ディレクトリの題材でだけ示す。

## OUTPUT

最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

# m4-impl-3 — M4 Task 3: CP2 の選択の反映

## TECHNICAL ASSESSMENT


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


(このうち Task 1・2 は m4-impl / m4-impl-2 で実装済み。今回は plan M4 Task 3 だけを行う: 「CP2 で利用者が選んだ確認依頼の形を `templates/human-review-report.md`(M3 Task 1)へ反映し、`sync-templates.ps1 -Mode Verify` と `skill-layout` を通す」)

### CP2 の選択(hearing-log ラウンド 12)
- 利用者は案 A(表中心)を選んだ。理由(原文): 「目的とか何を変える予定でそのために私に何求めているかが確認しやすかった」
- 案 A の本文: `docs/r-super-loop-powers/eval-first/hearing/bon-cp2-report/A/report.md`(先に読むこと。不採用の案 B は `.../B/report.md`。参考にだけ読んでよい)
- 案 A の形: 冒頭 1 行に「お願い」(何をしてほしいか + 確認点の件数と ID)→ 変わったこと(表)→ AI が確かめた点(表: ID / 種類 / 確認内容 / 結果 / 時間 / 承認基準)→ 人間に見てほしい点(表: ID / 論点 / 見る方法 / 運用で見る懸念 / リスク)と自動判定の 1 行 → 見せない確認項目(表 + 「見えない保証は無い」の注記)。文章は最小限。

## ACCEPTANCE CRITERIA
1. `skills/r-super-loop-powers/templates/human-review-report.md` の見出し直下(コメント行の後、最初の `##` 節の前)に「お願い」の 1 行があり、何をしてほしいか(ID ごとに ACCEPT / REJECT とコメント)と、人間に見てほしい点の件数・ID を書く欄になっている。
2. テンプレートの冒頭の節が、利用者の選んだ理由どおり「目的(今回のゴール)・何を変えたか・そのために人間に何を求めるか」を 1 つの表で一目で確かめられる形になっている(案 A の「変わったこと」の表を、行: 目的 / 変えたこと / 人間に求めること、に整える)。
3. 「AI が確かめ済みの点と結果」「人間に見てほしい点」「見せない確認項目」は案 A と同じく表中心で、案 A の列(AI: ID・種類・確認内容・結果・時間・承認基準 に run ファイルの列を足す / 人間: ID・論点・見る方法(操作・コマンド)→ 期待結果・運用で見る懸念・リスク・出どころ)を持つ。自動判定(`acceptance-check.ps1 -Check` の ROUTE と理由)の 1 行は人間に見てほしい点の表の直後に置く。見せない確認項目の「文脈を分けるだけで、見えない保証は無い」の注記は残す。
4. 既存の必須事項を落とさない: 3.5 判断の内訳(6 区分)・運用で見る懸念・リスク・詳細への導線・7. 事後報告(見出しと各行の文言はそのまま。`eval-common.ps1` と `loop-log.ps1` がこの節を検査している)。ゴール → 結果 → 証拠 → リスク → 確認手順 の順(PL-010)と、確定事項と仮説による決定の区別を崩さない。1〜2 画面で読み切れる長さを保つ。
5. `tests/skill-layout.tests.ps1` に、テンプレートが表中心の形であること(お願いの行があり、件数を書く欄がある・AI の確認点と人間に見てほしい点が表の見出し行を持つ)を確かめる検査を 1 本足し、合格する。
6. `scripts/sync-templates.ps1 -Mode Sync` で `skills-codex/r-super-loop-powers/templates/human-review-report.md` に複写し、`-Mode Verify` が通る。
7. `tests/` の全テストが合格する(既存を壊さない)。

## SCOPE
- 変更してよい: `skills/r-super-loop-powers/templates/human-review-report.md`、`skills-codex/r-super-loop-powers/templates/human-review-report.md`(sync-templates の複写だけで変える。手で編集しない)、`tests/skill-layout.tests.ps1`(検査 1 本の追加)。
- 変更しない: SKILL.md(残り容量がほぼ無い)、`bin/` のスクリプト、他のテンプレート、references、`docs/`(ゴールの記録)。未コミットの変更が多数あるが、すべてこのマイルストーンの先行分なので触らない・戻さない。
- コミットしない。

## VERIFICATION
次を実行し、結果を報告に書く(eval-plan の criteria ID は無い。承認基準 1・3・7 に対応):
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Sync
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
Get-ChildItem tests\*.tests.ps1 | ForEach-Object { powershell -NoProfile -ExecutionPolicy Bypass -File $_.FullName | Select-String -Pattern 'FAIL|ALL PASS' }
```

## OPEN ASSUMPTIONS
- A3(検証済み): 案の違いは選ぶのに足りた(ラウンド 12)。
- A11: 提出の型 `templates/approval-submission.md` の「操作記録」節は M5 の範囲。今回は触らない。

## OUTPUT
最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

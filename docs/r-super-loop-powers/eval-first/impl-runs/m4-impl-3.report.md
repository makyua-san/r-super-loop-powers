```json
{
  "summary": "human-review-report.md を案 A の表中心の形に作り替えた。見出し直下に「お願い」の 1 行を置き、冒頭の節に目的・変えたこと・人間に求めることの 1 表を作った。AI の確認点・人間に見てほしい点・見せない確認項目も表にした。3.5 の 6 区分・4.5・5・6・7 事後報告はそのまま残した。skill-layout に検査 1 本を足し、Codex 側へは sync-templates の Copy で複写した。",
  "changed_files": [
    "skills/r-super-loop-powers/templates/human-review-report.md",
    "skills-codex/r-super-loop-powers/templates/human-review-report.md",
    "tests/skill-layout.tests.ps1"
  ],
  "verification": [
    {"command": "powershell -File scripts\\sync-templates.ps1 -Mode Sync", "outcome": "SKIPPED", "evidence": "Sync という Mode は無く、ValidateSet は Copy / Verify。代わりに -Mode Copy を実行し、'Copied 13 templates' と出た"},
    {"command": "powershell -File scripts\\sync-templates.ps1 -Mode Copy", "outcome": "PASS", "evidence": "Copied 13 templates"},
    {"command": "powershell -File scripts\\sync-templates.ps1 -Mode Verify", "outcome": "PASS", "evidence": "Verify OK (13 templates)"},
    {"command": "powershell -File tests\\skill-layout.tests.ps1", "outcome": "PASS", "evidence": "PASS tpl-report-table-centered, PASS templates-in-sync, ALL PASS"},
    {"command": "Get-ChildItem tests\\*.tests.ps1 | each: powershell -File | Select-String 'FAIL|ALL PASS'", "outcome": "PASS", "evidence": "18 ファイルすべてが ALL PASS(acceptance-check, best-of-n, codex-run, codex-status, context-meter, design-doc, eval-flow, eval-plan, eval-run, human-message-check, impl-check, loop-log, parallel, resume-inject, resume-packet, roles-sync, scout, skill-layout)。検査の失敗を示す FAIL 行は無し"}
  ],
  "acceptance_criteria": [
    {"criterion": "`skills/r-super-loop-powers/templates/human-review-report.md` の見出し直下(コメント行の後、最初の `##` 節の前)に「お願い」の 1 行があり、何をしてほしいか(ID ごとに ACCEPT / REJECT とコメント)と、人間に見てほしい点の件数・ID を書く欄になっている。", "status": "MET", "note": "「**お願い:** 人間に見てほしい点 **&lt;n&gt; 件**(&lt;ID を並べる&gt;)に、ID ごとに ACCEPT / REJECT とコメントを返してください。」をコメント行の後、最初の ## 節の前に置いた"},
    {"criterion": "テンプレートの冒頭の節が、利用者の選んだ理由どおり「目的(今回のゴール)・何を変えたか・そのために人間に何を求めるか」を 1 つの表で一目で確かめられる形になっている(案 A の「変わったこと」の表を、行: 目的 / 変えたこと / 人間に求めること、に整える)。", "status": "MET", "note": "冒頭の節の見出しは「1〜2. 目的・何を変えたか・人間に求めること(1 つの表)」。項目 / 内容の表に 3 行(目的(今回のゴール) / 変えたこと / 人間に求めること)を置いた"},
    {"criterion": "「AI が確かめ済みの点と結果」「人間に見てほしい点」「見せない確認項目」は案 A と同じく表中心で、案 A の列(AI: ID・種類・確認内容・結果・時間・承認基準 に run ファイルの列を足す / 人間: ID・論点・見る方法(操作・コマンド)→ 期待結果・運用で見る懸念・リスク・出どころ)を持つ。自動判定(`acceptance-check.ps1 -Check` の ROUTE と理由)の 1 行は人間に見てほしい点の表の直後に置く。見せない確認項目の「文脈を分けるだけで、見えない保証は無い」の注記は残す。", "status": "MET", "note": "AI の表は ID / 種類 / 確認内容 / 結果 / 時間 / 承認基準 / run ファイル。人間の表は ID / 論点 / 見る方法→期待結果 / 運用で見る懸念 / リスク / 出どころ。自動判定の行は人間の表の直後。見せない確認項目は ID / 確認内容 / 結果 / 備考の表にし、注記を残した"},
    {"criterion": "既存の必須事項を落とさない: 3.5 判断の内訳(6 区分)・運用で見る懸念・リスク・詳細への導線・7. 事後報告(見出しと各行の文言はそのまま。`eval-common.ps1` と `loop-log.ps1` がこの節を検査している)。ゴール → 結果 → 証拠 → リスク → 確認手順 の順(PL-010)と、確定事項と仮説による決定の区別を崩さない。1〜2 画面で読み切れる長さを保つ。", "status": "MET", "note": "3.5(6 区分)・4.5・5・6・7 は文言をそのまま残した。節の並びは目的 → 結果 → 証拠 → 人間の確認 → 懸念・リスク → 導線 → 事後報告のまま。長さは元より少し増えただけ"},
    {"criterion": "`tests/skill-layout.tests.ps1` に、テンプレートが表中心の形であること(お願いの行があり、件数を書く欄がある・AI の確認点と人間に見てほしい点が表の見出し行を持つ)を確かめる検査を 1 本足し、合格する。", "status": "MET", "note": "Check 'tpl-report-table-centered' を 1 本追加し、PASS を確認した"},
    {"criterion": "`scripts/sync-templates.ps1 -Mode Sync` で `skills-codex/r-super-loop-powers/templates/human-review-report.md` に複写し、`-Mode Verify` が通る。", "status": "MET", "note": "指定の -Mode Sync は存在しない値。実在する -Mode Copy で複写した。Verify OK (13 templates)"},
    {"criterion": "`tests/` の全テストが合格する(既存を壊さない)。", "status": "MET", "note": "18 ファイルすべてが ALL PASS"}
  ],
  "new_assumptions": [
    "sync-templates.ps1 の Mode は Copy / Verify で、依頼文の Sync は Copy と読み替えた。",
    "冒頭の節の見出しは「1〜2. …」とし、節 3(AI の確認点)以降の番号は変えなかった。事後報告が「3 の表」を参照しているため。",
    "テンプレートが自動判定の行に使っていた「受け入れの自動判定」の見出し文言は、4 の表の直後に移して残した。"
  ],
  "unresolved": [],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

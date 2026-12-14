```json
{
  "summary": "(A) Test-EvalMockImplementation が、confirmedRef のラウンド本文に各 artifacts[].sha256 の 64 桁が無いと mock-confirmation-stale で INCOMPLETE にするようにした。ラウンド本文の取り出しは新設の Get-EvalHearingRoundBody で行う。evaluation.md の 9 節と 16 行目、eval-plan.md の mock の説明、hearing-log.md のテンプレートも更新した。(B) human-review-report.md に「0. 背景」の節、お願い行の追記、ID ごとの「なぜ聞くか / 質問 / 答えると」の欄を足した。skills-codex 側は sync-templates で複写した。tests/ の全テストが合格し、SKILL.md は変更していない。",
  "changed_files": [
    "skills/r-super-loop-powers/bin/eval-common.ps1",
    "skills/r-super-loop-powers/references/evaluation.md",
    "skills/r-super-loop-powers/templates/eval-plan.md",
    "skills/r-super-loop-powers/templates/hearing-log.md",
    "skills/r-super-loop-powers/templates/human-review-report.md",
    "skills-codex/r-super-loop-powers/templates/eval-plan.md",
    "skills-codex/r-super-loop-powers/templates/hearing-log.md",
    "skills-codex/r-super-loop-powers/templates/human-review-report.md",
    "tests/eval-plan.tests.ps1",
    "tests/impl-check.tests.ps1",
    "tests/skill-layout.tests.ps1"
  ],
  "verification": [
    {
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-templates.ps1 -Mode Sync",
      "outcome": "SKIPPED",
      "evidence": "依頼文の -Mode Sync は ValidateSet(Copy, Verify)に無く引数エラーになった。同じ複写を行う -Mode Copy で代用し、結果は次の行に書く。"
    },
    {
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-templates.ps1 -Mode Copy",
      "outcome": "PASS",
      "evidence": "Copied 13 templates -&gt; skills-codex\\r-super-loop-powers\\templates"
    },
    {
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-templates.ps1 -Mode Verify",
      "outcome": "PASS",
      "evidence": "Verify OK (13 templates)、終了コード 0"
    },
    {
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-plan.tests.ps1",
      "outcome": "PASS",
      "evidence": "ALL PASS(新規の mock-confirmation-stale 系 6 本を含む。既存の mock-artifact-changed・ラウンド不在・not-applicable の検査も合格)"
    },
    {
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\skill-layout.tests.ps1",
      "outcome": "PASS",
      "evidence": "ALL PASS(新規の tpl-report-background-section と tpl-report-per-id-reasons を含む。既存の tpl-report-table-centered も合格)"
    },
    {
      "command": "Get-ChildItem tests\\*.tests.ps1 | ForEach-Object { powershell ... -File $_.FullName | Select-String -Pattern 'FAIL|ALL PASS' }",
      "outcome": "PASS",
      "evidence": "全 17 ファイルが ALL PASS。impl-check.tests.ps1 の新規 prepare-refuses-mock-confirmation-stale(STATUS: REFUSED かつ理由に mock-confirmation-stale)と prepare-mock-confirmation-fresh-ok も合格。この実行の冒頭にある templates-in-sync の FAIL は -Mode Copy を実行する前の古い状態によるもので、複写後の再実行は合格した。FAIL を含む名前の PASS 行(例: verification-fail)は検査名で、失敗ではない。"
    },
    {
      "command": "(Get-Item skills\\r-super-loop-powers\\SKILL.md).Length",
      "outcome": "PASS",
      "evidence": "24755 バイト。SKILL.md は編集していない。"
    }
  ],
  "acceptance_criteria": [
    {
      "criterion": "`Test-EvalMockImplementation`(または同等の、実装の入口で呼ばれる検査)で、`mock.status: required` のとき、`confirmedRef` の指すラウンドの本文に各 `artifacts[].sha256` の 64 桁が無ければ INCOMPLETE になり、理由に `mock-confirmation-stale` が含まれる。",
      "status": "MET",
      "note": "eval-common.ps1 に Get-EvalHearingRoundBody を追加し、Test-EvalMockImplementation から呼んでいる。ラウンドの範囲は、見出しから次のラウンド見出しまたは `#` / `##` 見出しの手前まで。大文字小文字は区別しない。"
    },
    {
      "criterion": "`tests/eval-plan.tests.ps1` に次の検査を足し、合格する: (a)〜(e) と、`impl-check.ps1 -Prepare` の入口で `mock-confirmation-stale` のとき `STATUS: REFUSED` になる検査 1 本",
      "status": "MET",
      "note": "(a)(b)(c)(d)(e) を eval-plan.tests.ps1 に足した。(a) は mock-required-confirmed-ok(大文字の指紋で確認)。(b) は mock-confirmation-stale-sha-rewritten-only。(c) は mock-confirmation-new-round-points-ok と mock-confirmation-new-round-ok。(d) は mock-confirmation-fingerprint-in-other-round。(e) は既存の検査のままで、既存の hearing-log に指紋が無かった箇所だけ指紋入りに直した。-Prepare の検査は入口のテストが別ファイルのため impl-check.tests.ps1 に足した。"
    },
    {
      "criterion": "`references/evaluation.md` 9・`templates/eval-plan.md`・`templates/hearing-log.md` が (A) のとおり更新され、限界(機械が保証するのは記録の整合まで)が evaluation.md 9 に 1 文で書かれている。evaluation.md 16 行目の入口の説明に、止まる条件として「確認の記録が今の見本の指紋を指していない」を足す。",
      "status": "MET",
      "note": "evaluation.md の記録・機械が確かめること(限界の文を含む)・合意済みの形を変えるとき、16 行目、eval-plan.md の mock の説明、hearing-log.md の「見本を確かめたラウンドだけ」の 1 行を更新した。"
    },
    {
      "criterion": "`templates/human-review-report.md` が (B) のとおりで、`tests/skill-layout.tests.ps1` に「0. 背景の節がある」「ID ごとに なぜ聞くか / 質問 / 答えると の欄がある」を確かめる検査を足し、合格する。既存の表中心の検査は合格のまま。",
      "status": "MET",
      "note": "お願い行にファイルを開かなくてよい旨と 1 件あたりの目安時間を足した。その直後、1〜2 の表の前に「## 0. 背景」の表を置いた。4 の表の直後に ID ごとの小見出しの雛形(なぜ聞くか / 質問 / 答えると)と、固定 ID に一言の説明を添える注記を置いた。3・3.5・4.3・4.5・5・6・7 の節と 7 の各行の文言は変えていない。"
    },
    {
      "criterion": "`scripts/sync-templates.ps1 -Mode Sync` で `skills-codex/` 側のテンプレートを複写し、`-Mode Verify` が通る。",
      "status": "MET",
      "note": "スクリプトの実際のモード名は Copy だったため、-Mode Copy で複写した。その後 -Mode Verify は OK(13 templates)。"
    },
    {
      "criterion": "`tests/` の全テストが合格する。SKILL.md は変更しない。",
      "status": "MET",
      "note": "全 .tests.ps1 が ALL PASS。SKILL.md は未変更で 24755 バイト。"
    }
  ],
  "new_assumptions": [
    "ラウンド本文の範囲は、`confirmedRef` のラウンド見出しから、次のラウンド見出し(同形式)または `#` / `##` 見出しの直前までとした。ラウンド内の `###` 以下の小見出しは本文に含める(これを確かめるテストを足した)。",
    "指紋は本文のどこに書いてあってもよいとした。パスとの対応までは照合しない。依頼文は 64 桁がそのまま書かれていることだけを求めている。",
    "sync-templates.ps1 の -Mode は Copy / Verify で、依頼文の Sync は存在しない。そのため Copy を使った。"
  ],
  "unresolved": [
    "m4-impl-4.prompt.md の検証コマンドにある `-Mode Sync` は、実在する `-Mode Copy` に直すべき。",
    "hearing-log に見本の指紋が無い既存ゴールの確認記録は、実装の入口で mock-confirmation-stale になる。これは仕様どおり。eval-first ゴール自身の eval-plan.md と hearing-log.md は docs/ の記録のため触っていない。同ゴールがこの検査に合うかは Opus が確かめる必要がある。",
    "bin/ の他のスクリプト(impl-check.ps1・parallel.ps1)は変更していない。"
  ],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

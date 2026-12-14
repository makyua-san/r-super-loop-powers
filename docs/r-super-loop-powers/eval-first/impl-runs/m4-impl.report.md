```json
{
  "summary": "見本の必須化(`mock.artifacts` を `{path, sha256}` に固定、`confirmedRef` を hearing-log のラウンド実在まで検査、`mock-artifact-changed`)と `bin/best-of-n.ps1`(Init / Collect / Compare / Select)を実装した。\nテストは `tests/best-of-n.tests.ps1` を新設し、`tests/eval-plan.tests.ps1` に追加した。evaluation.md の 9(見本)と 10(Best of N)、hearing.md・workflow-a.md の A-4 / A-6 の各 1 行、eval-plan テンプレート(Codex 版は手で複写)も更新した。\n`tests\\*.tests.ps1` の全 17 本と、sync-templates・sync-roles の Verify が合格。SKILL.md は変更していない。",
  "changed_files": [
    "skills/r-super-loop-powers/bin/best-of-n.ps1",
    "skills/r-super-loop-powers/bin/eval-common.ps1",
    "skills/r-super-loop-powers/templates/eval-plan.md",
    "skills-codex/r-super-loop-powers/templates/eval-plan.md",
    "skills/r-super-loop-powers/references/evaluation.md",
    "skills/r-super-loop-powers/references/hearing.md",
    "skills/r-super-loop-powers/references/workflow-a.md",
    "tests/best-of-n.tests.ps1",
    "tests/eval-plan.tests.ps1"
  ],
  "verification": [
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-plan.tests.ps1", "outcome": "PASS", "evidence": "exit 0、ALL PASS、71 秒。mock-artifact-changed など mock 関連の追加 12 本程度を含む。"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\best-of-n.tests.ps1", "outcome": "PASS", "evidence": "exit 0、ALL PASS、39 秒。plan の 6 本と、同一条件・重複名・既存 ID・HTML 特殊文字・未収集での選択の拒否を含む。"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\skill-layout.tests.ps1", "outcome": "PASS", "evidence": "exit 0、ALL PASS、2 秒。SKILL.md は未変更。"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-templates.ps1 -Mode Verify", "outcome": "PASS", "evidence": "exit 0、Verify OK (13 templates)"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-roles.ps1 -Mode Verify", "outcome": "PASS", "evidence": "exit 0、Verify OK"},
    {"command": "tests\\*.tests.ps1 の全 17 本を 1 回ずつ実行", "outcome": "PASS", "evidence": "全て exit 0 / ALL PASS、FAIL 行なし。所要秒数: acceptance-check 309, best-of-n 39, codex-run 45, codex-status 7, context-meter 12, design-doc 76, eval-flow 46, eval-plan 71, eval-run 161, human-message-check 40, impl-check 107, loop-log 73, parallel 340, resume-inject 21, resume-packet 8, roles-sync 4, scout 71, skill-layout 2。600 秒を超えたものはない。"}
  ],
  "acceptance_criteria": [
    {"criterion": "1. 見本の必須化(plan M4 Task 1): references/evaluation.md に見本の節(ヒアリング中に早い見本、A-4 の終わりが最終期限。対象は画面・CLI 出力・レポート・AI の出力例。mock.status と確認記録 confirmedRef(hearing-log のラウンド)。対象外は理由を記録して省ける。合意済みの形を変えるときは確かめ直す)。references/hearing.md の見本の節に evaluation.md への 1 行、references/workflow-a.md の A-4 に見本確認の期限、A-6 の Goal Gate の観点に「見本が要る作業で確認記録があるか / 対象外の理由が妥当か」を 1 行ずつ。", "status": "MET", "note": "evaluation.md に 9(見本)を追加し、hearing.md に 1 行、workflow-a.md の A-4 と A-6 に各 1 行を足した。"},
    {"criterion": "2. 見本の指紋: mock.artifacts の要素を {path, sha256} に固定。eval-plan.ps1 -Stage implementation で実ファイルとハッシュを照合し、違えば INCOMPLETE(テスト mock-artifact-changed)。confirmedRef は参照先の hearing-log のラウンド見出しが実在しなければ不合格。対象外(理由あり)は従来どおり通る。既存の mock-* 検査はそのまま合格。", "status": "MET", "note": "implementation 段階は {path, sha256} を要求し、ハッシュ不一致・ファイル欠落・ラウンド見出しなしは INCOMPLETE。plan 段階では旧い文字列だけの書き方も読める(acceptance-check のテストと既存記録のため)。対象外+理由は implementation でも通ることをテストで確認した。既存 mock-* のうち、実装段階の fixture だけ新しい型にそろえた(緩和ではない)。"},
    {"criterion": "3. bin/best-of-n.ps1(plan M4 Task 2 のインターフェースどおり): -Init / -Collect / -Compare / -Select <名> -Ref '<hearing-log のラウンド>'。不採用の案は manifest にも比較画面にも残す。未収集・Select 後の成果物変更は拒否して再収集を求める。出力は KV 形式。スクリプトは案の優劣を決めない。", "status": "MET", "note": "Init は N≥2・安全で一意な案名・条件差・既存 ID 拒否を検査する。Collect は指紋と終了時刻を記録し、フォルダが空または common・用途・未検証点が未記入なら INCOMPLETE。Compare は同幅の列、HTML 案は相対パスの iframe、Markdown 案は HTML エスケープした pre。Select は未収集・成果物変更・ラウンド不在を REFUSED にし、不採用案を残す。"},
    {"criterion": "4. tests/best-of-n.tests.ps1: plan の 6 本とアセス 5 の追加(同一条件の拒否、重複名、既存 ID の上書き拒否、HTML 特殊文字のエスケープ、未収集での選択の拒否)が ALL PASS。実モデルは呼ばない。", "status": "MET", "note": "ALL PASS。モデルは呼んでいない。"},
    {"criterion": "5. templates/eval-plan.md の見本の例を新しい型({path, sha256}・confirmedRef)にそろえ、Codex 版の対応テンプレートへは手で複写する(sync-templates.ps1 -Mode Copy は使わない)。", "status": "MET", "note": "mock の説明行を新しい型に更新し、Codex 版にも同じ置換を手で施した。sync-templates の Verify は OK。サンプル JSON は対象外のまま(artifacts は空)。"},
    {"criterion": "5b. -Select の -Ref も confirmedRef と同じく hearing-log のラウンド見出しの実在を検査する(ラウンドが無ければ STATUS: REFUSED)。", "status": "MET", "note": "同じ `Test-EvalHearingRound` を共有している。-Ref なし、存在しないラウンド、本文中の 'round 3' だけの場合は REFUSED になる。"},
    {"criterion": "5c. 既存記録との互換: mock.artifacts の型を固定しても、画面の無い作業が「対象外+理由」で通る経路と、eval-contract の無い既存ゴールの挙動は変えない。", "status": "MET", "note": "対象外+理由は implementation 段階でも OK のままで、テストを追加した。eval-contract の無いゴールは SKIPPED のままで、eval-plan / eval-flow / impl-check / parallel / loop-log のテストが全て合格した。"},
    {"criterion": "5d. evaluation.md の Best of N の節に「点数をつけにくい選択に限る・常用しない(案の数だけ手間と費用が増える)」「比較のページは手元で見せるだけ。公開・外部送信はしない」「不採用案の開始・終了時刻も残す。費用は取れた分だけ記録し推定しない」「選択とは別に『案の違いは選ぶのに足りたか』を 1 問尋ねて記録する」を書く。", "status": "MET", "note": "evaluation.md の 10 に 4 点とも書いた。10 分以内の題材、追加案を作らないことも書いた。"},
    {"criterion": "6. SKILL.md は原則変更しない。変更が要る場合も LF 換算 24576 バイト以下(skill-layout で確認)。変更したら前後のバイト数を報告に書く。", "status": "MET", "note": "SKILL.md は変更していない。skill-layout は ALL PASS。"},
    {"criterion": "7. 既存テストは追加のみ・削除や緩和をしない。tests/ 配下の全テストファイル、sync-templates -Mode Verify、sync-roles -Mode Verify が合格。どのテストファイルも 600 秒未満。", "status": "MET", "note": "全て合格。最長は parallel の 340 秒。eval-plan.tests.ps1 は実装段階の mock fixture を新しい型に差し替えた以外、既存の検査を削っていない。"}
  ],
  "new_assumptions": [
    "Init では、モデルと指示の違いの両方を空でなく要求した(空の案は記録として使えないため)。「少なくとも一方が違う」は、案どうしの (モデル(大小無視), 指示) の組が全て異なることで判定する。",
    "案名と ID は `^[A-Za-z0-9][A-Za-z0-9_-]{0,39}$` で、Windows の予約名は不可とした。案名は大小無視で一意とした。",
    "confirmedRef と -Ref の「ラウンド」は、ref 内の「ラウンド <n>」または「round <n>」の n が、hearing-log.md の `## ラウンド <n>` / `## Round <n>` 見出しに一致するかで判定する(2〜6 階層の見出し)。",
    "Collect で finishedAt が空なら採取時刻で代替し、`finishedAtAuto` に記録して `NOTE:` を出す。Opus が書いた時刻は保持する。Collect が INCOMPLETE のときは何も書かない。",
    "Compare と Select は、収集済みで成果物が収集時の指紋と一致していることを要求する。選択後に成果物が変わって再収集した場合は選択を消す。Select の後に compare.html も自動で作り直す。",
    "Collect 前のドラフトとして、manifest の `usage` は空オブジェクトにした(費用は取れたときだけ Opus が記入する想定)。",
    "見本ディレクトリの相対パスは、goal 直下 → 作業ルート(goal パス `<root>\\docs\\r-super-loop-powers\\<slug>` から導く)の順に探す。`Get-EvalPlanErrors` に WorkDir を足さずに済ませるための近似。"
  ],
  "unresolved": [
    "`bin/acceptance-check.ps1` の -Snapshot(379 行付近)は `artifacts` の要素を `[string]$a` で扱う。SCOPE 外のため触っていない。新しい `{path, sha256}` 形式の計画で -Snapshot すると、見本の複写が黙って飛ばされる。合意ハッシュ側は eval-common 側で `.path` を読むよう直したので、ハッシュは正しい。acceptance-check.ps1 の該当 1 行は `.path` を読む形への修正が要る(別の指示で行う)。",
    "「合意後に見本が変わったとき、ハッシュだけの更新では確認済みに戻さない」は、機械では完全には強制できない(confirmedRef が前と同じかを比べる材料が計画に無い)。evaluation.md 9 に運用として書き、判断は Opus とゲートに残した。",
    "A3(複数案の違いが選ぶのに足りるか)は未検証のまま。CP2 の実演で確かめる。plan M4 Task 3 と CP2 の実演は実装役の範囲外なので手を付けていない。"
  ],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

```json
{
  "summary": "acceptance-check.ps1 の -Snapshot は、mock.artifacts の要素が {path, sha256} でも旧い文字列でも見本を agreement/<n>/mock/ へ複写するようにした。見本が解決できなければ、版のディレクトリを作る前に STATUS: FAILED と REASON: に見本のパスを出して止まる。artifacts が空なら従来どおり成功する。テスト 2 本を足し、指定 4 ファイルは ALL PASS。",
  "changed_files": [
    "skills/r-super-loop-powers/bin/acceptance-check.ps1",
    "tests/acceptance-check.tests.ps1"
  ],
  "verification": [
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\acceptance-check.tests.ps1", "outcome": "PASS", "evidence": "exit 0, ALL PASS, 295 秒。snapshot-copies-mock-object-form と snapshot-missing-mock-fails を含む"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-flow.tests.ps1", "outcome": "PASS", "evidence": "exit 0, ALL PASS, 44 秒"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-plan.tests.ps1", "outcome": "PASS", "evidence": "exit 0, ALL PASS, 70 秒"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\best-of-n.tests.ps1", "outcome": "PASS", "evidence": "exit 0, ALL PASS, 37 秒"}
  ],
  "acceptance_criteria": [
    {"criterion": "-Snapshot が {path, sha256} 形式と旧い文字列形式の両方で見本を agreement/<n>/mock/ へ複写する", "status": "MET", "note": "eval-common の Get-EvalAgreementHashes と同じ読み方(PSCustomObject なら .path、そうでなければ文字列)を使った。テスト snapshot-copies-mock-object-form が複写と hashes.json の files・mock ハッシュを確認し、既存の snapshot-copies-mock(文字列形式)も PASS"},
    {"criterion": "解決できない見本は黙って飛ばさず、-Snapshot が STATUS: FAILED と REASON: に見本のパスを出し、何も書かない(artifacts が空なら従来どおり成功)", "status": "MET", "note": "複写の前に全見本を解決し、無ければ Stop-Acc 'FAILED' で止める(agreement/<n> は作られない)。テスト snapshot-missing-mock-fails がこれを確認。artifacts が空の既存テストは PASS"},
    {"criterion": "tests/acceptance-check.tests.ps1 に snapshot-copies-mock-object-form と snapshot-missing-mock-fails を追加", "status": "MET", "note": "追加のみで、既存テストの削除・緩和はしていない"},
    {"criterion": "acceptance-check / eval-flow / eval-plan / best-of-n のテストが ALL PASS(各 600 秒未満)", "status": "MET", "note": "295 / 44 / 70 / 37 秒"}
  ],
  "new_assumptions": [
    "見本が無いときの失敗は既存の Stop-Acc 'FAILED' の形にした(REFUSED ではなく依頼文の指定どおり FAILED)。"
  ],
  "unresolved": [
    "tests\\ の残りのテストファイル、skill-layout、sync-templates、sync-roles は、この再委譲では流していない。依頼文の検証は指定 4 ファイルのみ。初回(m4-impl)で通っている。"
  ],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

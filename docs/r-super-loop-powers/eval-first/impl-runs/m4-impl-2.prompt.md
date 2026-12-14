# 委譲: m4-impl-2(マイルストーン 4-mock-bon の再委譲)

## 再委譲の差分

m4-impl の `impl-check.ps1` は `STATUS: OK` だった。今回は報告の UNRESOLVED 1 件を直す:

> UNRESOLVED: `bin/acceptance-check.ps1` の -Snapshot(379 行付近)は `artifacts` の要素を `[string]$a` で扱う。SCOPE 外のため触っていない。新しい `{path, sha256}` 形式の計画で -Snapshot すると、見本の複写が黙って飛ばされる。合意ハッシュ側は eval-common 側で `.path` を読むよう直したので、ハッシュは正しい。acceptance-check.ps1 の該当 1 行は `.path` を読む形への修正が要る(別の指示で行う)。

直すこと:
- `skills/r-super-loop-powers/bin/acceptance-check.ps1` の `-Snapshot` で、`mock.artifacts` の要素が `{path, sha256}` のときは `.path` を、旧い文字列のときはその文字列を使って見本を `agreement/<n>/mock/` へ複写する(両方の形を読む。eval-common の既存の読み方があればそれを使う)。
- 解決できない見本(ファイルが無い)を黙って飛ばさない: `-Snapshot` は `STATUS: FAILED`(または既存の失敗の形)と `REASON:` に見本のパスを出し、何も書かない。ただし見本が対象外(`artifacts` が空)なら従来どおり成功。
- `tests/acceptance-check.tests.ps1` にテストを足す: `snapshot-copies-mock-object-form`(`{path, sha256}` 形式の見本が `agreement/1/mock/` に複写され、hashes.json に載る)、`snapshot-missing-mock-fails`(見本ファイルが無ければ失敗し、版のディレクトリを作らない)。
- 検証: `tests\acceptance-check.tests.ps1`、`tests\eval-flow.tests.ps1`、`tests\eval-plan.tests.ps1`、`tests\best-of-n.tests.ps1` が ALL PASS(各 600 秒未満)。

受け入れ条件・SCOPE は初回と同じ。ただし今回は SCOPE に `skills/r-super-loop-powers/bin/acceptance-check.ps1` と `tests/acceptance-check.tests.ps1` を加え、それ以外のファイルは触らない。

## 初回の依頼

初回の依頼文: C:\Users\makyu\Desktop\project\r-super-loop-powers\docs\r-super-loop-powers\eval-first\impl-runs\m4-impl.prompt.md(先に全部読むこと。TECHNICAL ASSESSMENT・受け入れ条件・SCOPE・検証・仮定・出力契約はそこにある)

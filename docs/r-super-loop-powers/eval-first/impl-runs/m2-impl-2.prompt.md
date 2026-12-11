# 再委譲: m2-impl-2(マイルストーン 2-eval-run)

## 再委譲の差分

impl-check の判定:
```
REPORT: blocked=False committed=False verifications_run=8 verifications_failed=0 criteria=10 criteria_unmet=1
STATUS: INCOMPLETE
REASON: 1 acceptance criteria unmet (of 10).
```
未達: 受け入れ条件 10(PARTIAL)— 「時間切れの題材は 1〜2 秒にし」に対し、`budget-exhausted-not-run` は予算 3 秒、`holdout-timeout-inherited` は timeoutSec 4 など、3〜4 秒の題材が残っている。

今回直すこと:
- `tests/eval-run.tests.ps1` の時間切れ・予算切れを試す題材の `timeoutSec` / `-BudgetSec` を 1〜2 秒にする。時間切れにさせたいコマンドは、それより十分長く待つもの(例: 30 秒の sleep)にして、起動の遅さで結果がぶれないようにする。時間内に終わるべき通常の基準に余裕が要るなら、その基準の `timeoutSec` を大きくして(時間切れの題材ではないので可)区別する。
- 変更は `tests/eval-run.tests.ps1` だけで済むはず。実装側を変える必要が出たら、その理由を報告に書く。
- 受け入れ条件・SCOPE は変えない。前回の変更(未コミット)はそのまま残っているので、その上で直す。
- 検証: `tests\eval-run.tests.ps1` を 2 回続けて流し、2 回とも `ALL PASS`。加えて `tests\resume-packet.tests.ps1` と `tests\eval-plan.tests.ps1` が `ALL PASS`。報告の acceptance_criteria には初回の 10 件を原文のまま写し、それぞれの状態を書き直す(今回触らなかった項目は前回の確認内容を note に書いてよい)。

## 初回の依頼

初回の依頼文: C:\Users\makyu\Desktop\project\r-super-loop-powers\docs\r-super-loop-powers\eval-first\impl-runs\m2-impl.prompt.md(先に全部読むこと。TECHNICAL ASSESSMENT・受け入れ条件・SCOPE・検証・仮定・出力契約はそこにある)。前回の報告: 同じフォルダの m2-impl.report.md。

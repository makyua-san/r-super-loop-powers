```json
{
  "summary": "今回の変更は tests/eval-run.tests.ps1 の 2 か所だけです。budget-exhausted-not-run の -BudgetSec を 3 から 2 にしました。holdout-timeout-inherited の基準 C1 の timeoutSec を 4 から 2 にしました。時間切れにさせるコマンドは元から 30 秒の sleep なので、起動の遅さで結果はぶれません。eval-run.tests.ps1 を 2 回続けて流し、どちらも ALL PASS でした。resume-packet.tests.ps1 と eval-plan.tests.ps1 も ALL PASS です。実装側は変えていません。",
  "changed_files": [
    "tests/eval-run.tests.ps1"
  ],
  "verification": [
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-run.tests.ps1 (1 回目)", "outcome": "PASS", "evidence": "ALL PASS。holdout-timeout-inherited と holdout-all-pass-lifts-block を含む全検査が PASS"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-run.tests.ps1 (2 回目)", "outcome": "PASS", "evidence": "ALL PASS。FAIL 行なし"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\resume-packet.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-plan.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS"}
  ],
  "acceptance_criteria": [
    {"criterion": "1. tests/eval-run.tests.ps1 を新設し、plan M2 の全検査(all-pass required-fail-not-averaged timeout-incomplete missing-command-incomplete plateau max-trials same-fingerprint-not-counted fingerprint-sees-untracked restart-keeps-count criteria-change-resets-history probe-not-a-trial holdout-separate holdout-not-in-score)が ALL PASS。same-fingerprint-not-counted は出力保存後・gate 保存後・-IncludeHoldout の再確認でも番号据え置き・過去結果保持を確かめる(アセス 6)。", "status": "MET", "note": "今回は触っていません。2 回続けて ALL PASS で、前回の確認内容(13 検査すべて PASS)のとおりです。"},
    {"criterion": "2. 疎通の証拠の往復: eval-run.ps1 -Probe が書いた証拠を probeRef に反映した計画が eval-plan.ps1 -Stage implementation を通ることをテスト(probe-roundtrip)で示す。証拠の形は M1 の envId / probeHash / at / exitCode / outputPath。", "status": "MET", "note": "今回は触っていません。probe-roundtrip と probe-evidence-shape は今回も PASS です。"},
    {"criterion": "3. 系列の切り替えを隠さない: 基準・閾値・holdout の変更で criteriaHash が変わったとき、新しい系列の最初の run 記録に、直前の系列の criteriaHash・試行数・最新 verdict を previousSeries として残す(テスト series-change-recorded)。再開パケットにも系列が変わった事実を出す。evaluation.md に「基準・閾値の変更は decisions.md の記録と再承認が要り、記録なしの変更は不可」と書く。", "status": "MET", "note": "今回は触っていません。series-change-recorded と packet-series-change-shown は PASS で、evaluation.md の記述も前回のままです。"},
    {"criterion": "4. コミットだけの変化: 内容を変えずにコミットしたとき(HEAD だけ変わる)の試行の数え方をテスト(commit-only-change)で確定させ、その挙動を evaluation.md に 1 行で書く。望ましいのは、成果物の内容(追跡ファイルの内容ハッシュ)が同じなら同じ指紋とみなすこと。実装が HEAD を含める方式のままなら、その旨を報告の unresolved に書く。", "status": "MET", "note": "今回は触っていません。指紋は HEAD を含めず内容ハッシュだけで作っています。commit-only-change は PASS です。"},
    {"criterion": "5. run 記録から区別できること: 各 run ファイルの results[] に required・passed・status(passed|failed|timeout|not-run|error)を持たせ、run 全体にも requiredPassed・optionalFailed・incompleteCount を持たせる。pass は「必須が全通過」であり、任意の失敗・時間切れがあっても pass になりうることを evaluation.md に明記する。ただしアセス 4 のとおり、任意項目を含め時間切れ・実行不能が 1 件でもあれば verdict は incomplete(pass にしない)。", "status": "MET", "note": "今回は触っていません。run-record-results-fields、optional-fail-still-pass、timeout-incomplete は PASS です。"},
    {"criterion": "6. 実測でない値を数字に見せない: 起動不能・時間切れは 0 点の実測として扱わず incomplete。対象 milestone の criteria が 0 件なら STATUS: FAILED(または incomplete)で SCORE: は 記録なし(テスト no-criteria-no-score)。", "status": "MET", "note": "今回は触っていません。no-criteria-no-score は PASS で、incomplete の run の SCORE は「記録なし」です。"},
    {"criterion": "7. 取り消せない操作を自動で走らせない: needsHuman: true の環境の -Probe、およびその環境を参照する基準のコマンドは実行せず、incomplete として理由(needs-human)を記録する(テスト needs-human-not-run)。evaluation.md に「AI は提案まで、実行は人間の確認後」を再掲。", "status": "MET", "note": "今回は触っていません。needs-human-not-run と needs-human-probe-not-run は PASS です。"},
    {"criterion": "8. 手順書: evaluation.md に plan M2 Task 2 の 3・4・5 節を足す。見せない確認項目は「仮定 A4 の読みに基づく試行で、利用者の確認前」と書く。workflow-b.md の B-2・B-3・B-6 に 1 行ずつ参照を足す。", "status": "MET", "note": "今回は触っていません。前回の確認どおり、evaluation.md の 3〜5 節と workflow-b.md の 3 か所の参照は足してあります。"},
    {"criterion": "9. 再開パケット: eval-contract: 1 のゴールでは評価計画の所在・最新の verdict・止めた状態(停止 run・理由・必要な判断・対象の humanReview)を「待ち」節に固定表示する(アセス 6。既存 1〜9 節の順は維持)。テスト packet-keeps-eval-stop と、契約の無いゴールでは従来どおりの出力であること(packet-no-contract-unchanged)。", "status": "MET", "note": "今回は触っていません。resume-packet.tests.ps1 は ALL PASS です。"},
    {"criterion": "10. 既存のテストは追加のみ・削除や緩和をしない。tests/ 配下の全テストファイルと scripts\\sync-templates.ps1 -Mode Verify が合格する。時間切れの題材は 1〜2 秒にし、どのテストファイルも 600 秒未満(parallel.tests.ps1 は M1 時点で約 246 秒。触らない)。", "status": "MET", "note": "時間切れ・予算切れの題材を 2 秒以下にしました。timeout-incomplete の C2 は timeoutSec 1、budget-exhausted-not-run は -BudgetSec 2(C1 の timeoutSec は 600 のままで、予算で切れる題材です)、holdout-timeout-inherited は C1 の timeoutSec 2 です。時間切れにさせる側のコマンドはすべて 30 秒の sleep です。eval-run.tests.ps1 は 2 回とも 600 秒未満で終わりました(1 回約 130 秒)。他のテストと sync Verify は前回 PASS で、今回は変更していません。"}
  ],
  "new_assumptions": [
    "holdout は基準の timeoutSec を引き継ぐので、holdout-timeout-inherited では通常の基準 C1(exit 0)も 2 秒の枠で動きます。通常の基準だけ長くはできません。2 回続けて通ったので、この環境では起動の遅さで落ちませんでした。"
  ],
  "unresolved": [],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

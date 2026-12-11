```json
{
  "summary": "bin/eval-run.ps1 と tests/eval-run.tests.ps1 を新設しました。eval-common.ps1 には指紋・停止判定・criteriaHash・run 履歴・再開許可の関数を足しました。resume-packet.ps1 は「待ち」節に評価状態を固定表示するようにしました。evaluation.md に 3〜5 節を足し、workflow-b.md に参照を 1 行ずつ足しました。検証コマンドと tests/ 配下の全テストは ALL PASS、sync-templates -Mode Verify も OK です。",
  "changed_files": [
    "skills/r-super-loop-powers/bin/eval-run.ps1",
    "skills/r-super-loop-powers/bin/eval-common.ps1",
    "skills/r-super-loop-powers/bin/resume-packet.ps1",
    "skills/r-super-loop-powers/references/evaluation.md",
    "skills/r-super-loop-powers/references/workflow-b.md",
    "skills/r-super-loop-powers/templates/eval-plan.md",
    "skills-codex/r-super-loop-powers/templates/eval-plan.md",
    "tests/eval-run.tests.ps1",
    "tests/resume-packet.tests.ps1"
  ],
  "verification": [
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-run.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、終了コード 0、約 130 秒。plan M2 の全検査名と probe-roundtrip・series-change-recorded・commit-only-change・no-criteria-no-score・needs-human-not-run を含み、指紋の純粋関数テストと再開許可のテストも追加"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\resume-packet.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 8 秒。packet-keeps-eval-stop・packet-no-contract-unchanged と、切詰め時の固定表示・系列変更・再開許可・run なしの検査を追加"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-plan.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 49 秒(M1 のテスト、変更なし)"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\loop-log.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 47 秒"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\impl-check.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 72 秒"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\skill-layout.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 2 秒。SKILL.md は触っていない"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-templates.ps1 -Mode Verify", "outcome": "PASS", "evidence": "Verify OK (12 templates)、約 1 秒"},
    {"command": "tests\\*.tests.ps1 の残り全部(codex-run codex-status context-meter design-doc human-message-check resume-inject roles-sync scout parallel)を 1 回ずつ", "outcome": "PASS", "evidence": "すべて ALL PASS。秒数は codex-run 43・codex-status 5・context-meter 9・design-doc 62・human-message-check 22・resume-inject 18・roles-sync 3・scout 56・parallel 244。600 秒を超えたファイルはなし"}
  ],
  "acceptance_criteria": [
    {"criterion": "1. tests/eval-run.tests.ps1 を新設し、plan M2 の全検査(all-pass required-fail-not-averaged timeout-incomplete missing-command-incomplete plateau max-trials same-fingerprint-not-counted fingerprint-sees-untracked restart-keeps-count criteria-change-resets-history probe-not-a-trial holdout-separate holdout-not-in-score)が ALL PASS。same-fingerprint-not-counted は出力保存後・gate 保存後・-IncludeHoldout の再確認でも番号据え置き・過去結果保持を確かめる(アセス 6)。", "status": "MET", "note": "13 検査すべて PASS。出力保存後は 2 回目の実行、gate 保存後は gate-decision 等を保存してから 3 回目の実行で確認。-IncludeHoldout の再確認は holdout-separate と holdout-recheck-keeps-number で、番号・試行数据え置きと元の run ファイルのハッシュ不変を確認。"},
    {"criterion": "2. 疎通の証拠の往復: eval-run.ps1 -Probe が書いた証拠を probeRef に反映した計画が eval-plan.ps1 -Stage implementation を通ることをテスト(probe-roundtrip)で示す。証拠の形は M1 の envId / probeHash / at / exitCode / outputPath。", "status": "MET", "note": "probe-roundtrip(反映前は INCOMPLETE、反映後は OK)と probe-evidence-shape が PASS。eval-plan.ps1 は変更していない。"},
    {"criterion": "3. 系列の切り替えを隠さない: 基準・閾値・holdout の変更で criteriaHash が変わったとき、新しい系列の最初の run 記録に、直前の系列の criteriaHash・試行数・最新 verdict を previousSeries として残す(テスト series-change-recorded)。再開パケットにも系列が変わった事実を出す。evaluation.md に「基準・閾値の変更は decisions.md の記録と再承認が要り、記録なしの変更は不可」と書く。", "status": "MET", "note": "series-change-recorded、threshold-change-is-a-new-series、packet-series-change-shown が PASS。evaluation.md 3 に当該文を記載。コードは承認の有無を検査しない(unresolved 参照)。"},
    {"criterion": "4. コミットだけの変化: 内容を変えずにコミットしたとき(HEAD だけ変わる)の試行の数え方をテスト(commit-only-change)で確定させ、その挙動を evaluation.md に 1 行で書く。望ましいのは、成果物の内容(追跡ファイルの内容ハッシュ)が同じなら同じ指紋とみなすこと。実装が HEAD を含める方式のままなら、その旨を報告の unresolved に書く。", "status": "MET", "note": "指紋に HEAD を含めず、追跡・未追跡ファイルの内容ハッシュだけにした。commit-only-change と fingerprint-commit-only-same / fingerprint-empty-commit-same が PASS。evaluation.md 3 に 1 行で記載。"},
    {"criterion": "5. run 記録から区別できること: 各 run ファイルの results[] に required・passed・status(passed|failed|timeout|not-run|error)を持たせ、run 全体にも requiredPassed・optionalFailed・incompleteCount を持たせる。pass は「必須が全通過」であり、任意の失敗・時間切れがあっても pass になりうることを evaluation.md に明記する。ただしアセス 4 のとおり、任意項目を含め時間切れ・実行不能が 1 件でもあれば verdict は incomplete(pass にしない)。", "status": "MET", "note": "run-record-results-fields・optional-fail-still-pass・timeout-incomplete・verdict-incomplete-beats-pass が PASS。evaluation.md 3 の「verdict の読み方」に、optionalFailed があっても pass になりうること、時間切れ・実行不能が 1 件でもあれば incomplete になることを書いた。"},
    {"criterion": "6. 実測でない値を数字に見せない: 起動不能・時間切れは 0 点の実測として扱わず incomplete。対象 milestone の criteria が 0 件なら STATUS: FAILED(または incomplete)で SCORE: は 記録なし(テスト no-criteria-no-score)。", "status": "MET", "note": "incomplete の run は score が null で、出力は「SCORE: 記録なし」。no-criteria-no-score(plan 検査により STATUS: INCOMPLETE)が PASS。"},
    {"criterion": "7. 取り消せない操作を自動で走らせない: needsHuman: true の環境の -Probe、およびその環境を参照する基準のコマンドは実行せず、incomplete として理由(needs-human)を記録する(テスト needs-human-not-run)。evaluation.md に「AI は提案まで、実行は人間の確認後」を再掲。", "status": "MET", "note": "needs-human-not-run と needs-human-probe-not-run が PASS。コマンドが作るはずのファイルが存在しないことを確認。基準に環境参照の欄が無いため、milestone が needsHuman の環境を 1 つでも含めばその milestone の全基準を実行しない。evaluation.md 3 に再掲。"},
    {"criterion": "8. 手順書: evaluation.md に plan M2 Task 2 の 3・4・5 節を足す。見せない確認項目は「仮定 A4 の読みに基づく試行で、利用者の確認前」と書く。workflow-b.md の B-2・B-3・B-6 に 1 行ずつ参照を足す。", "status": "MET", "note": "evaluation.md に 3(B-3 後の採点)・4(止める条件と再開)・5(見せない確認項目)を足した。M1 の「3. 記録の取り方」は「補. 記録の取り方」に改名して番号を空けた。5 節の冒頭に「仮定 A4 の読みに基づく試行で、利用者の確認前」と「文脈を分けるだけで、見えない保証は無い」を明記。workflow-b.md は B-2 検証・B-3 末尾・B-6 前に 1 行ずつ追加。"},
    {"criterion": "9. 再開パケット: eval-contract: 1 のゴールでは評価計画の所在・最新の verdict・止めた状態(停止 run・理由・必要な判断・対象の humanReview)を「待ち」節に固定表示する(アセス 6。既存 1〜9 節の順は維持)。テスト packet-keeps-eval-stop と、契約の無いゴールでは従来どおりの出力であること(packet-no-contract-unchanged)。", "status": "MET", "note": "固定表示は pinned の 2 節に入るので、切詰めの対象外。切り詰めが起きたときも残ることを packet-eval-pinned-when-cut で確認。節の順は packet-eval-keeps-section-order で確認。"},
    {"criterion": "10. 既存のテストは追加のみ・削除や緩和をしない。tests/ 配下の全テストファイルと scripts\\sync-templates.ps1 -Mode Verify が合格する。時間切れの題材は 1〜2 秒にし、どのテストファイルも 600 秒未満(parallel.tests.ps1 は M1 時点で約 246 秒。触らない)。", "status": "PARTIAL", "note": "全テストファイルと sync Verify は合格し、最長の parallel は 244 秒でした。resume-packet.tests.ps1 は追加のみで、既存の検査は変えていません。一方、時間切れの題材は 1 秒の timeoutSec のものが 1 本だけで、他は 3〜4 秒です。budget-exhausted-not-run は予算 3 秒、holdout-timeout-inherited は timeoutSec 4 です。起動の遅い環境で通常の基準が誤って時間切れにならないよう余裕を取りました。"}
  ],
  "new_assumptions": [
    "指紋は HEAD を含めず、git ls-files(追跡・未追跡・ignore 除外)の各ファイルの内容ハッシュと削除印だけで作る。WorkDir は git 作業ツリー、成果物の範囲は WorkDir 配下。除外するのは WorkDir 相対の docs/r-super-loop-powers/ だけ。",
    "criteriaHash の入力は、対象 milestone の criteria(id・required・command・expect・timeoutSec・frameCriterion)、環境の id・probe・needsHuman(prepare・status・probeRef は含めない)、stop の 3 閾値(既定値補完後)、対象 milestone の基準に対応する holdout の id・path・criterion と中身のハッシュ。stop は計画全体で共通なので、閾値を変えると全 milestone の系列が切り替わる。",
    "run と check の保存場所は eval-runs/<milestone>/<run>.json、checks/<日時-乱数>.json、outputs/run-<n>/ と outputs/check-<id>/、probes/<環境ID>-<日時>.json。再確認は check ファイルに保存し、出力の run 番号と試行数は据え置く。",
    "incomplete の run は run 番号を使い run ファイルにも保存するが、試行数にも停滞にも数えない。直前の run が incomplete なら、同じ指紋でも新しい run として測り直す(再確認扱いにしない)。",
    "子プロセスには -NoProfile -NonInteractive に加えて -ExecutionPolicy Bypass を付けた。holdout の .ps1 を直接実行するためで、アセスの指定に足した引数。command は PowerShell の文として実行され、終了コードは最後の文の $? と $LASTEXITCODE から決める。コマンド未検出は終了コード 127 とマーカーで見分けて error にする。",
    "eval-run.ps1 は plan 段階の検査(-Stage plan)だけを行い、環境が ready であることや疎通の証拠は要求しない。実装開始の入口検査は M1 のまま。",
    "止めた状態の再開許可は decisions.md の JSON フェンスの {\"evalResume\":[{milestone, run, reason, criteriaHash, decisionRef}]} とした。一度だけ使うのは、止めた run が最新でなくなると許可が効かなくなる作りによる。使うと次の run に resumedFrom が残る。再開後の試行数は戻らないので、maxTrials に達している間は 1 許可につき 1 run になる。",
    "templates/eval-plan.md の見本 probe は、二重引用符の中の $PSVersionTable が外側の PowerShell に展開されて exit 1 になった。単一引用符に直し、コマンドが PowerShell の文であることと holdout の書き方を説明に 1 行ずつ足した。Codex 版にも同内容を手で複写し、sync-templates の Verify は OK。SCOPE は template を holdout の説明が要る場合に限っていたため、これは範囲を超えた変更。",
    "eval-run.ps1 と eval-common.ps1 は ASCII のみ。日本語の「記録なし」は文字コードから組み立てる。eval-run.ps1 は BOM なしで、resume-packet.ps1 は BOM 付き CRLF のまま。"
  ],
  "unresolved": [
    "指紋は HEAD を含めない方式にしたので、基準 4 の「実装が HEAD を含める方式のまま」には当たらない。ただし ignore 対象のファイルや WorkDir の外の変更は指紋に入らない。評価中に変わったファイルが ignore 対象だと検知できない。",
    "criteriaHash が変わったときに decisions.md の記録と再承認があるかは、M2 のコードでは検査しない。previousSeries の記録と再開パケットの表示までで、承認と合意版のハッシュの突き合わせは M3 の acceptance-check に委ねる。criteria を少し書き換えると試行数が 0 に戻って停止を回避できるが、系列の変更は記録と表示に残る。",
    "基準に環境参照の欄が無いので、needsHuman の環境が milestone に 1 つでもあれば、その milestone の全基準と holdout を実行しない。粒度を細かくするには、計画の型(M1)に基準から環境への参照を足す必要がある。",
    "Get-ArtifactFingerprint は WorkDir 全体のファイルを毎回ハッシュするため、大きなリポジトリでは実行の前後で時間がかかる。実リポジトリでの所要時間は測っていない。",
    "A4(見せない確認項目の読み)は未検証のまま。手順書には「仮定 A4 の読みに基づく試行で、利用者の確認前」と書いた。",
    "実際の 600 秒近い待ちの検査は作っていない。570 秒の既定予算は -BudgetSec 3 の短い題材でのみ確認した。"
  ],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

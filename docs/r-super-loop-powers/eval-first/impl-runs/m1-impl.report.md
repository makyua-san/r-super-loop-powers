```json
{
  "summary": "M1 を実装した。評価計画の型と検査(eval-common.ps1 / eval-plan.ps1 / テンプレート)、入口の拒否(loop-log・impl-check -Prepare・parallel -Prepare)、記録形式(events/*.json・impl-runs/<label>.check.json)、手順書(evaluation.md・workflow-a・approval-submission・SKILL.md)を足した。指定の検証 6 本と tests 配下の残り全部が ALL PASS で、終了コードは 0。SKILL.md は LF 換算で 24528 バイトから 24519 バイトになった(上限 24576)。",
  "changed_files": [
    "skills/r-super-loop-powers/bin/eval-common.ps1",
    "skills/r-super-loop-powers/bin/eval-plan.ps1",
    "skills/r-super-loop-powers/bin/loop-log.ps1",
    "skills/r-super-loop-powers/bin/impl-check.ps1",
    "skills/r-super-loop-powers/bin/parallel.ps1",
    "skills/r-super-loop-powers/templates/eval-plan.md",
    "skills/r-super-loop-powers/templates/approval-submission.md",
    "skills/r-super-loop-powers/references/evaluation.md",
    "skills/r-super-loop-powers/references/workflow-a.md",
    "skills/r-super-loop-powers/SKILL.md",
    "skills-codex/r-super-loop-powers/templates/eval-plan.md",
    "skills-codex/r-super-loop-powers/templates/approval-submission.md",
    "tests/eval-plan.tests.ps1",
    "tests/loop-log.tests.ps1",
    "tests/impl-check.tests.ps1",
    "tests/parallel.tests.ps1",
    "tests/skill-layout.tests.ps1"
  ],
  "verification": [
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\eval-plan.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、終了コード 0、約 50 秒。plan-ok、missing-*(7 キー)、empty-criteria、no-required-criterion、placeholder-rejected、unknown-id、duplicate-id、assumption-needs-evidence、timeout-over-10min、impl-needs-ready、mock-required-unconfirmed、mock-na-needs-reason、no-contract-skipped、plan-two-fences、plan-broken-json、plan-bom、commands-not-executed ほか"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\loop-log.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 28 秒。既存の検査はすべて通り、追加分(gate-eval-missing、gate-via-set、gate-no-contract、gate-eval-ok、gate-setphase-then-set-refused、contract-removal-refused、event-written-on-set、event-not-written-on-refused、event-wait-open-close、event-keeps-legacy-output ほか)も通った"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\impl-check.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 70 秒。prepare-eval-incomplete、prepare-milestone-from-state-not-label、check-json-saved、check-json-first-record-kept、check-json-malformed ほかが通った"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\parallel.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS、約 246 秒(600 秒未満)。prepare-eval-incomplete は何も作らずに REFUSED。2 本のうち片方だけ ready の場合も REFUSED で、両方 ready なら OK"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File tests\\skill-layout.tests.ps1", "outcome": "PASS", "evidence": "ALL PASS(終了コード 0)。skill-size と evaluation-ref を含む。templates-in-sync と roles-in-sync も合格"},
    {"command": "powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\sync-templates.ps1 -Mode Verify", "outcome": "PASS", "evidence": "Verify OK (12 templates)、終了コード 0。Copy は使わず、eval-plan.md と approval-submission.md を手で複写した"},
    {"command": "tests\\ の残り(codex-run / codex-status / context-meter / design-doc / human-message-check / resume-inject / resume-packet / roles-sync / scout)を 1 回ずつ", "outcome": "PASS", "evidence": "9 本すべて ALL PASS。失敗した行はなし"}
  ],
  "acceptance_criteria": [
    {"criterion": "1. `tests/eval-plan.tests.ps1` を新設し、plan M1 Task 1 Step 1 に挙げた全検査(`plan-ok` `missing-assumptions` `missing-criteria` `missing-environment` `missing-stop` `missing-humanReview` `placeholder-rejected` `unknown-id` `duplicate-id` `assumption-needs-evidence` `timeout-over-10min` `impl-needs-ready` `mock-required-unconfirmed` `mock-na-needs-reason` `no-contract-skipped` `plan-two-fences` `plan-broken-json` `plan-bom`)が `ALL PASS` になる。", "status": "MET", "note": "指定の 18 検査はすべてテスト名どおりに入れ、ALL PASS。plan-bom は BOM 付きでも読めて OK"},
    {"criterion": "2. 空配列の素通りを防ぐ: `criteria[]` が空、または `required: true` の criterion が 0 件の計画は `INCOMPLETE`(テスト `empty-criteria` `no-required-criterion`)。`assumptions` `environment` `milestones` も空なら `INCOMPLETE`。空配列を許すのは `humanReview` の各値だけで、`humanReview` キーの欠落と `[]` を区別する。", "status": "MET", "note": "empty-criteria、no-required-criterion、empty-assumptions、empty-environment、empty-milestones、empty-milestone-criteria / -environment、humanReview の欠落(INCOMPLETE)と [](OK)を検査した。operations[] の空配列は許した(new_assumptions 参照)"},
    {"criterion": "3. 入口での拒否: plan M1 Task 2 の検査(`loop-log`: `gate-eval-missing` `gate-via-set` `gate-no-contract` `gate-eval-ok` / `impl-check`: `prepare-eval-incomplete` / `parallel`: `prepare-eval-incomplete`)が合格する。加えて、`-SetPhase` と `-Set`・`-Clear` の併用、`eval-contract` を `-Clear` / `-Set` で外して検査を抜ける更新の拒否(テスト `contract-removal-refused`)、拒否時に state.md・call-log.md・events・resume 関連のファイルが一切変わらないこと、を検査する。", "status": "MET", "note": "指定の検査はすべて合格。併用は gate-setphase-then-set-refused、gate-final-phase-is-what-counts、gate-clear-phase-not-gated で検査した。契約の解除は -Clear、-Set(0 / 空)、phase 変更との同時のどれも拒否される。拒否の前後で goal フォルダ全体のファイル一覧とハッシュを比べ、events・resume-pending・resume-packet.md が作られないことも確認した"},
    {"criterion": "4. 記録形式: plan M1 Task 3 の検査(`event-written-on-set` `event-not-written-on-refused` `event-wait-open-close` `check-json-saved`)が合格する。events と check.json は `eval-contract` の有無に関係なく書かれる(このゴール `eval-first` 自身の記録が M1 以降たまる)。events の追加で call-log.md の行と state.md の従来の内容が変わらないことをテスト(`event-keeps-legacy-output`)で示す。", "status": "MET", "note": "指定 4 検査と event-keeps-legacy-output が合格。events は契約なしの goal でも書かれる(ge)。check.json も契約なしで保存される(check-json-without-contract)。stdout のキーは SET / UPDATED / LOGGED / STATUS のままで増えていない"},
    {"criterion": "5. 既存ゴールの不変: `eval-contract` の無いゴールでは、入口検査・既存の出力が従来どおり(`gate-no-contract` ほか)。", "status": "MET", "note": "gate-no-contract、prepare-no-contract-unchanged のほか、既存テストが無改変のまま全部通った。契約なしの goal で -Clear eval-contract すると、従来どおり「no field」で失敗する"},
    {"criterion": "6. 手順書: `references/evaluation.md` を新設し(plan M1 Task 4 の内容)、(a) A-0 で `eval-contract: 1` (b) 実装の開始は必ず `-Prepare` 経由 (c) A-6 の確認項目 (d) `needsHuman` は AI は提案まで (e) B-6 各回の `gate-decision-<連番>.md` を明記し、workflow-a.md の A-0・A-4・A-5・A-6・A-8 に 1 行の参照、`templates/approval-submission.md` に評価計画の欄を足す。", "status": "MET", "note": "(a)〜(e) をすべて evaluation.md に書いた。workflow-a.md の 5 工程それぞれに参照を足した。approval-submission.md に「評価計画」欄を足し、Codex 版にも複写した。skill-layout の evaluation-ref で、参照・内容・欄の存在を検査している"},
    {"criterion": "7. テンプレート `templates/eval-plan.md`: 各キーの説明 1 行ずつ+画面の無い小さな作業の短い見本 JSON(基準 1〜2 個・環境 1 行)。見本をそのまま埋めた計画で `plan-ok` が通る。", "status": "MET", "note": "見本は基準 1 個・環境 1 行。テストはテンプレート内の JSON フェンスをそのまま読み、plan-ok で検査している。Codex 版にも複写済みで、Verify OK"},
    {"criterion": "8. SKILL.md: ディレクトリ契約に `eval-plan.md`・`eval-runs/`・`events/`・`agreement/`・`follow-ups/` を足し、起動時チェック 9 に「評価は `references/evaluation.md`」を 1 行足す。description は縮約してよいが、起動語を落とさない。ゲート保護ルールを削らない。LF 換算 24576 バイト以下。報告に変更前後のバイト数を書く。", "status": "MET", "note": "5 項目を足し、state.md フォーマットにも eval-contract: 1 の行を足した。起動時チェック 9 に参照を追記した。description は縮約したが、ゴールループ / goal loop / ゴールエンジニアリング開発は残した。ゲート保護ルールは触っていない。LF 換算で変更前 24528 バイト、変更後 24519 バイト。容量の確保には、description の縮約と、境界リセットの説明との重複文(第 2 段落の文脈の説明、起動時チェック 1 の末尾の1文、フック節の1文)の削除を使った"},
    {"criterion": "9. `eval-plan.ps1` とテストは評価計画の `prepare` / `probe` / `command` を実行しない(M1 は型の検査だけ)。", "status": "MET", "note": "eval-plan.ps1 は型・ID・証拠ファイルの有無と中身だけを見る。commands-not-executed のテストで、command / prepare / probe が実行されないこと(マーカーファイルが作られないこと)を確認した"},
    {"criterion": "10. 既存テストは追加のみ。既存の検査を削除・緩和しない。`tests/` 配下の全テストファイルと `scripts\\sync-templates.ps1 -Mode Verify` が合格する。", "status": "MET", "note": "loop-log・impl-check・parallel・skill-layout のテストには追加だけをした(既存の行は無変更)。tests 配下の 13 + 新設 1 本が全部 ALL PASS。Verify も合格"}
  ],
  "new_assumptions": [
    "operations[] は空配列を許した。リスクのある操作が無いマイルストーンに偽の項目を書かせないため。criteria・assumptions・environment・milestones と、各マイルストーンの criteria・environment の空配列は拒否する。",
    "milestones の全マイルストーン(plan 段階)と対象マイルストーン(implementation 段階)に、required: true の基準を最低 1 件要求した。",
    "humanReview は「Checkpoint 名 -> 文字列の配列」のオブジェクトとした。キーの欠落は INCOMPLETE、各値の [] は OK、{} 自体も OK。",
    "stop の副キー(minGain / plateauRuns / maxTrials)は省略可で、書く場合だけ型を検査する(省略時の既定値は M2 以降の実装に任せた)。stop 自体は必須。",
    "mock は計画のキーとして必須にした。required のときは target が要り、implementation 段階で confirmedRef も要る。not-applicable のときは reason が要り、どちらも plan 段階から検査する。",
    "疎通の証拠 JSON のキー名は envId / probeHash(probe の文字列の UTF-8 の SHA256 小文字 16 進)/ at / exitCode(=0)/ outputPath とした。outputPath のファイルが存在することも検査する。M2 の -Probe はこの形式で書く必要がある。",
    "impl-check -Prepare は、対象マイルストーンを渡すために impl-runs/<label>.ctx.json を足す。check.json の milestone はここから取る。ctx.json が無い場合の milestone は空文字になる。",
    "待ちの種別: 人間: / 人間: のプレフィックスは human、並行中 のプレフィックスは parallel、空と - は none、それ以外は unknown とした。",
    "events の changes には、要求された欄(-Set* / -Set / -Clear の対象)だけを入れ、updated は入れない。state と call を同時に指定した場合は、2 つのファイルを書く。",
    "parallel.ps1 の評価検査は、親の worktree 作成より前(最初の書込より前)に実施する。loop-log 側の plan 段階の検査もその後に通る。",
    "events/ と check.json / ctx.json は、並行の子でも作られる。子の -Pass は goal フォルダ全体をコミットするので、これらも PASS コミットに含まれる。ファイル名が一意なので、ベースとの衝突はない。parallel のテストは全部通った。"
  ],
  "unresolved": [
    "ConvertFrom-Json の配列を扱う型判定に [pscustomobject] を使うと、全オブジェクトが真になる罠があった(修正済み)。型判定は System.Management.Automation.PSCustomObject で行っている。今後 eval-common に足す人は同じ罠に注意が必要。",
    "このゴール eval-first 自身の state.md には eval-contract が無いまま(指示どおり)。強制検査の実証は、テストの一時ディレクトリの契約付き題材だけで行った。",
    "parallel.tests.ps1 の所要が約 246 秒だった。600 秒未満だが、並列実行や他の負荷で増えると余裕は小さい。"
  ],
  "blocked": false,
  "blocked_reason": "",
  "committed": false
}
```

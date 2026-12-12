# 委譲: m3-impl(マイルストーン 3-acceptance)

## TECHNICAL ASSESSMENT

## M3

1. **採用方式**
   - plan の `acceptance-check.ps1` に Snapshot／Check／RecordAuto を集約する。ゲートの意味判断は新規 Fable、CLI は証拠・範囲・鮮度・条件の検査を担当する。
   - Checkpoint 名は `3-<名前>` のような正規 ID とし、`CP1` など表示ラベルと区別する。
   - `humanReview` のキーを Checkpoint 境界、`milestones` のキーを作業順として扱う。番号順で前 Checkpoint より後〜対象 Checkpoint までを対象範囲とする。A-6 で goal-plan の配置と一致を確認する。

2. **触るファイル・関数**
   - 新設：`bin/acceptance-check.ps1`、`templates/follow-up.md`、`tests/acceptance-check.tests.ps1`、`tests/eval-flow.tests.ps1`。
   - `bin/eval-common.ps1`：`Read-GateVerdict(GateFile)`、Checkpoint 範囲解決、合意ハッシュ、受け入れ記録の読取。
   - `R/templates/human-review-report.md`：証拠表（13 行）、人間の手順（27 行）、運用懸念（31 行）、詳細導線（37 行）。
   - `R/references/workflow-a.md`：A-8（90 行）。`R/references/workflow-b.md`：B-6〜B-10（85・94・100・106 行）。
   - `R/bin/loop-log.ps1`：更新案の検査位置（126 行）。`R/orchestrator-main.md`：保護ルール 3（130 行）。
   - `references/evaluation.md`、`tests/loop-log.tests.ps1`、Codex 側の対応テンプレート。

3. **作業順**
   - 報告・ゲート・受け入れの型を固定し、Snapshot、条件判定、RecordAuto、finalization 入口、通し検査の順。
   - Snapshot は Goal Frame・評価計画・見本を保存する。既存版への上書きは拒否し、版は数値順に扱う。
   - 指定の criteria／humanReview／acceptance／stop に加え、対象範囲、operations、環境の prepare/probe/needsHuman、見本の指紋も固定する。疎通証拠の日時や ready 更新は固定条件から除く。
   - B-6 の指定 JSON キーは維持する。追加の `agreementVersion` と `evidenceHashes` で、比較した合意版と run 内容を固定する。
   - ゲートが挙げた証拠について、範囲内全 milestone の必須 ID、実測結果、criteriaHash、現在の指紋、holdout 結果を検査する。過去 milestone の証拠が古ければ現在の成果物で再確認してからゲートへ渡す。

4. **既知のリスクと回避**
   - `Read-GateVerdict` は最後の JSON フェンスだけを読み、読めない場合は不明。本文・凡例・壊れた末尾より前の PASS へフォールバックしない。`verdict=PASS` も必須条件。
   - Checkpoint／humanReview のキーが欠ける、範囲が曖昧、証拠が欠ける、強度が未確定の場合は HUMAN。空と欠落を同じ扱いにしない。
   - `-Check` は HUMAN でも `STATUS: OK`・終了 0。呼出側は `ROUTE: AUTO` を明示的に確認する。
   - `needsHuman` や不可逆操作を示す operations があれば HUMAN。操作内容が不明ならゲートは `irreversible=unknown`。CLI が自由文を読んで安全と推定しない。
   - JSON ハッシュはキー順を正規化し、書式変更で失効しないようにする。閾値や期待値の変更は失効させる。
   - `-RecordAuto` は書込直前に再判定し、既存 acceptance の置換を拒否する。手書きの `mode: conditional-auto` だけでは確定できないよう、記録した合意版・範囲・証拠・ゲートを再検査する。

5. **検証コマンド**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\acceptance-check.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-flow.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-log.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-roles.ps1 -Mode Verify
   ```

   - 全既存テストもファイル単位で再実行する。`four-conditions-16` など指定名を維持する。
   - 追加で、必須 ID の欠落、gate の REVISE、証拠差替え、合意版違い、複数 milestone の範囲、`-Set 'phase=finalization'`、ACCEPT 凡例だけの拒否を検査する。

6. **迷わせない指示**
   - 新契約の acceptance は末尾 JSON に decision・mode・checkpoint・scope・合意版・証拠・ゲート・日時を記録する。human は回答参照も必要。本文の ACCEPT 文字列だけを拾わない。契約のない旧ゴールには新検査をかけない。
   - 報告は AI の実測結果と人間の確認事項を分け、確認事項へ固定 ID を付ける。受け入れ記録には依頼 ID、発見点の分類、回答参照を残す。holdout の文脈分離の限界も明記する。
   - AUTO でも B-7 を作成する。条件不成立だけを理由に、検査不合格の成果を人間へ受け入れ依頼しない。先に B-3/B-6 へ戻す。
   - B-10 直前にも有効性を確認する。その後の確定コミットとローカル main へのマージは Opus が行う。作業ブランチのマージは `--no-ff` とし、戻し方は通常コミットなら `git revert <SHA>`、マージなら `git revert -m 1 <SHA>`。push は含めない。
   - CP1 実演・評価計画の作成時間・本ゴールの受け入れ記録は Opus の担当。本ゴール自身を AUTO にしない。実装役は型・検査・手順・テストを作る。


## ACCEPTANCE CRITERIA

インターフェース・出力・テスト名は plan `docs/superpowers/plans/2026-12-09-eval-first.md` の 13〜35 行と「## M3」節(148〜191 行)が正本。チェックボックスは進め方の目安で、手順の順序は上の TECHNICAL ASSESSMENT 3 を優先する。背景は spec `docs/superpowers/specs/2026-12-09-eval-first-design.md` 5 章・9 章。M1・M2 の `eval-common.ps1`・`eval-plan.ps1`・`eval-run.ps1`・`references/evaluation.md` の上に足す。CP1 の実演(plan M3 末尾)は Opus が行うので、実装役はしない。

1. `tests/acceptance-check.tests.ps1` を新設し、plan M3 Task 2 の全検査(`four-conditions-16` `high-reliability-human` `always-human` `no-contract-human` `stale-evidence` `other-checkpoint-evidence` `gate-unknown` `legend-only-pass` `plan-changed-after-agreement` `threshold-lowered` `record-auto-refused-on-human` `record-auto-writes-accept` `irreversible-unknown-when-material-missing`)と、アセス 5 の追加分(必須 ID の欠落、gate の REVISE、証拠の差し替え、合意版違い、複数マイルストーンの範囲、ACCEPT 凡例だけの拒否)が `ALL PASS`。
2. 条件 1「自動の確認がすべて通る」を verdict だけで読まない: Checkpoint 範囲の最新 run に任意の基準の失敗・`incomplete`(時間切れ・実行不能・needs-human)・見せない確認項目(holdout)の失敗/未実行があれば HUMAN(テスト `optional-fail-human` `incomplete-human` `holdout-fail-human`)。
3. 合意版の抜け道を塞ぐ: `-Snapshot` は既存版への上書きを拒否。版 2 以降は、decisions.md の JSON フェンスに人間の承認記録(例 `{"agreementApproval":[{"version":2,"approvedBy":"human","ref":"<hearing-log 等の参照>"}]}`)が無ければ `STATUS: REFUSED`(テスト `snapshot-overwrite-refused` `snapshot-v2-needs-approval`)。
4. ゲート判定の鮮度と範囲: B-6 の機械欄(最後の JSON フェンス)の `checkpoint` が対象と一致し、`evidence` が範囲内の各必須 criteria の最新 run(現在の指紋)を含まなければ HUMAN。Checkpoint 範囲の全マイルストーンの判定ファイルを見る(最後の 1 件だけにしない)(テスト `gate-checkpoint-mismatch` `gate-evidence-stale` `gate-all-milestones-in-range`)。
5. 取り消せない操作は申告によらない: 変更ファイル一覧は実装役の報告ではなく git の差分(合意時点〜現在)から機械で作り、材料が無ければ `COND_IRREVERSIBLE: unknown` で HUMAN。`operations` が空でもゲートの `irreversible` が `present` / `unknown` なら HUMAN(テスト `operations-empty-gate-present-human`)。workflow-b.md B-6 の依頼文に「取り消せない操作の有無は、申告ではなく差分と操作記録から判定せよ」と機械欄の形を足す。
6. 人間が見る点の書き漏れ: 合意後に `humanReview` を削った・空にした場合は HUMAN(テスト `human-review-removed-after-agreement`)。HUMAN の理由には、どのハッシュ(criteria / humanReview / acceptance / stop / operations / 環境 / 見本)が違うかを出す。
7. 事後報告の検査: `eval-contract: 1` のゴールで `mode: conditional-auto` の ACCEPT から `-SetPhase finalization`(`-Set 'phase=finalization'` も)するとき、human-report.md に事後報告節(確定した内容・AI の確認結果・戻し方)が無ければ REFUSED(テスト `finalize-auto-needs-post-report`)。plan Task 3 の `finalize-needs-accept` `finalize-no-contract-unchanged` も合格。
8. 型と手順: plan M3 Task 1・Task 3 のとおり、`templates/human-review-report.md`(AI が確かめ済みの点と結果 / 人間に見てほしい点(固定 ID 付き)/ 見せない確認項目(文脈分離の限界の注記)/ 事後報告。1〜2 画面)、`templates/follow-up.md`、evaluation.md 6〜8 節、workflow-b の B-7・B-8・B-10 と workflow-a の A-8 に 1 行ずつ参照。Codex 版テンプレートへは手で複写(Copy モードは使わない)。
9. 通しの検査 `tests/eval-flow.tests.ps1`: 評価計画なしで開始拒否 → 計画を置く → eval-run pass → ゲート機械欄 → `-Check` AUTO → `-RecordAuto` → finalization 許可。もう 1 本は humanReview ありで HUMAN。どちらも一時ディレクトリの題材で、このリポジトリでは `-RecordAuto`・確定コミット・マージを実行しない。
10. SKILL.md: ゲート保護ルール 3 に「conditional-auto の ACCEPT は `acceptance-check.ps1` の記録だけ」を短く足す。残り 57 バイトしか無いので、ゲート保護ルール以外の重複・冗長な文を削って収める(ゲート保護ルール 1〜11 の意味と起動語は削らない)。LF 換算 24576 バイト以下を `skill-layout` で確かめ、変更前後のバイト数と削った文を報告に書く。
11. 既存テストは追加のみ・削除や緩和をしない。`tests/` 配下の全テストファイル、`scripts\sync-templates.ps1 -Mode Verify`、`scripts\sync-roles.ps1 -Mode Verify` が合格。どのテストファイルも 600 秒未満。

## SCOPE

触ってよい:
- 新設: `skills/r-super-loop-powers/bin/acceptance-check.ps1`、`templates/follow-up.md`、`tests/acceptance-check.tests.ps1`、`tests/eval-flow.tests.ps1`、`skills-codex/r-super-loop-powers/templates/follow-up.md`(複写)
- 変更: `skills/r-super-loop-powers/bin/eval-common.ps1`・`bin/loop-log.ps1`・`templates/human-review-report.md`(と Codex 版の複写)・`references/evaluation.md`・`references/workflow-b.md`・`references/workflow-a.md`(A-8 に 1 行)・`SKILL.md`(受け入れ条件 10 の範囲だけ)、`tests/loop-log.tests.ps1`
- `bin/eval-run.ps1`・`bin/eval-plan.ps1` は、受け入れ条件 2・4 の材料に要る最小限の変更だけ可(理由を報告に書く)

触らない:
- `docs/` 配下すべて(`ref-snapshot/` は読むだけ。`R/...` は `skills/r-super-loop-powers/...`、`R/orchestrator-main.md` は SKILL.md)
- `policy.md`、`hooks/`、`agents/`、`references/roles.md`、`skills-codex/` のテンプレート以外
- `scripts/sync-templates.ps1 -Mode Copy` は使わない
- コミット・push・マージはしない

## VERIFICATION

各コマンドを独立して実行し、終了コード 0・`ALL PASS`(sync は OK)・所要 600 秒未満を確認する(リポジトリのルートで):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\acceptance-check.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-flow.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-log.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-roles.ps1 -Mode Verify
```

最後に `tests\*.tests.ps1` の残り全部も 1 回ずつ流し、失敗が無いことを確認する(失敗行と各ファイルの所要秒数を報告に書く)。

## OPEN ASSUMPTIONS

- A6(`operations` の空配列)— 受け入れ条件 5 のテストが通れば検証済みにできる。
- A9(基準の書き換えで止める条件を数え直せる)— 合意版とのハッシュ照合(受け入れ条件 3・6)で、受け入れ時点では検出される。ループ途中の書き換えは拒否しない。
- A8(契約の書き忘れ)— M3 では `no-contract-human`(契約なしは省略されない)だけ。未記入の検出は足さない(既存ゴールの挙動を変えない制約)。
- A4・A10 — 未検証。CP1 で利用者に示す。
- このゴール `eval-first` 自身は `eval-contract` 無し・`always-human`。AUTO はテストの一時ディレクトリでだけ示す。

## OUTPUT

最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

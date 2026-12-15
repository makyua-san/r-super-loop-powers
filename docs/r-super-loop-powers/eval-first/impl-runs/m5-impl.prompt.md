# 委譲: eval-first / M5 5-metrics(m5-impl)

作業ルート: `C:\Users\makyu\Desktop\project\r-super-loop-powers`(以下 `R/` は `skills/r-super-loop-powers/`)
plan の該当部: `docs/superpowers/plans/2026-12-09-eval-first.md` の 13〜33 行(全体の制約・Review Focus)と 226〜259 行(M5)。spec 5.9: `docs/superpowers/specs/2026-12-09-eval-first-design.md` の 147〜159 行。先に読むこと。

## TECHNICAL ASSESSMENT

## M5

1. **採用方式**
   - plan の読み取り専用 `loop-metrics.ps1` を採用する。先に共通の集計結果オブジェクトを作り、markdown／json はその表示だけを変える。
   - 各値は指定の `{value, unit, numerator, denominator, source, range, note}`。不明・分母ゼロは null。完全に観測できた範囲でのゼロだけを 0 とする。

2. **触るファイル・関数**
   - 新設：`bin/loop-metrics.ps1`、`tests/loop-metrics.tests.ps1`。内部は記録読取・指標計算・表示の 3 段に分ける。
   - `R/references/workflow-b.md`：Learning の観測欄（113 行）。`references/evaluation.md`。
   - `R/policy.md`：強度表（21 行）、責任分担（64 行）。
   - `README.md`、`.claude-plugin/plugin.json`（version は 4 行）、`.claude-plugin/marketplace.json`。
   - `tests/skill-layout.tests.ps1`：既存 version 固定検査（56 行）。既存テストは現在 `0.13.0` を要求している。

3. **作業順**
   - 既知の件数・時刻を持つ題材から JSON 集計を実装し、その後 markdown、旧形式の部分集計、実記録、文書・版更新の順。
   - 聞き取り往復は `## ラウンド <数字>` の見出し数。初回合意時間は call-log の A-1a 開始から最初の A-1b Goal Frame 確定までとする。
   - 初回機械検査合格率は milestone ごとの最初の check.json を分母、その status が OK の件数を分子にする。再委譲ラベルを別 milestone として数えない。
   - ゲート差し戻しは各試行の機械欄を集計し、最新 alias の `gate-decision.md` を重複計上しない。
   - 確認項目数は human-report の固定 ID を持つ人間確認欄から取る。受け入れ前の依頼も数える。発見点は acceptance／follow-ups の明示された分類から取り、文章から推定しない。
   - 待ちは events の ID で重複排除し、時刻順に開始・変更・解消を処理する。並行する人間待ちは時間区間の和集合とし、二重加算しない。

4. **既知のリスクと回避**
   - 未解消の待ちは集計時点までを表示して「解消前」と注記する。agent／unknown の待ちを人間待ちへ混ぜない。
   - 古いゴールの `state.updated` から過去の待ち時間を復元しない。旧 call-log から確定できる値だけ出し、観測開始前の欠測を示す。
   - follow-up ファイルがないだけで問題件数 0 としない。対象 Checkpoint の受け入れ記録と観測期間が確認できた場合のみ「その期間の記録件数 0」とする。
   - call-log の起動／回収が対で残る Codex 記録はラベルで対応させる。対応を確定できない旧行は呼出記録件数として注記する。
   - 取れない詳細指標も項目自体は出す。JSON 出力へ KV 行を混ぜず、JSON 全体を `ConvertFrom-Json` できる形にする。
   - marketplace はルートに存在せず、正しいパスは `.claude-plugin/marketplace.json`。現在 version 欄がないため、対象 plugin エントリへ `version: 0.14.0` を追加する。Codex 版の version `0.1.4` は維持する。

5. **検証コマンド**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-metrics.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-roles.ps1 -Mode Verify
   powershell -NoProfile -ExecutionPolicy Bypass -File skills\r-super-loop-powers\bin\loop-metrics.ps1 -GoalDir docs\r-super-loop-powers\eval-first -Format markdown
   powershell -NoProfile -ExecutionPolicy Bypass -File skills\r-super-loop-powers\bin\loop-metrics.ps1 -GoalDir docs\r-super-loop-powers\eval-first -Format json
   ```

   - 全件検証は `tests/*.tests.ps1` を名前順に、それぞれ別の PowerShell 5.1 プロセスで実行する。終了コード 0 と `ALL PASS` の両方を確認し、各ファイルの所要時間を記録する。
   - plan 指定の全検査に加え、重なる待ち、壊れた記録、gate alias 重複、役割別呼出、Best of N の未選択／費用不明を検査する。

6. **迷わせない指示**
   - markdown の先頭は spec 5.9 の 4 物差し×各 1〜2 指標。詳細は下へ並べ、折りたたまない。件数だけから改善を断定しない。
   - 実記録には現在 9 ラウンドがあり、初回合意時間は 21:16→22:16 の 60 分。前回回答の 8 ラウンドを固定値に使わない。
   - SKILL 本体の写しは今回も LF 換算 **24,528 バイト**。description 縮約で容量を確保し、最終実装を `skill-size` で実測する。保護ルール・必須見出しは維持する。
   - 同期は変更したテンプレートだけ。Claude 側の実行器・手順を Codex 版へ移植しない。roles を変更しなければ Verify のみでよい。
   - CP3 の評価パッケージに承認基準 1〜9 の証拠対応表を載せる。A1・A3・A4 の採否は予定された人間の Checkpoint に残す。
   - **運用で見る懸念**：レビュー負担の低減、停止閾値の有効性、省略後の品質、Best of N の費用対効果は次の実ゴール以降の記録で見る。日単位・週単位の待機を今回の検証へ追加しない。

### アセスへの追補(Opus。B-1 開始確認でゲートFableが M5 に入れると判断した 2 件。方式はここで決め切る)

**追補 1 — 待ち文の書き方をそろえる(仮定 A7)**
`bin/loop-log.ps1` は「待ち」の値が `人間:`(または `人間：`)で始まると human、`並行中` で始まると parallel、それ以外は unknown として events に残す(86〜92 行)。手順書の待ち文がこの書き方になっていないと、新しいゴールの人間待ちが unknown になり成績表の「人間を待った時間」に入らない。手順書の**文言だけ**を直す(`loop-log.ps1` の挙動は変えない):
- `R/references/workflow-b.md` 80 行(B-4 の ASK_HUMAN): `loop-log.ps1 -SetWait "…" -Mark` → `loop-log.ps1 -SetWait "人間: <質問の要旨>" -Mark`
- `R/references/workflow-b.md` 106 行(B-8): `-SetWait "Checkpoint <n> の受け入れテスト結果(ACCEPT / REJECT とコメント)"` → `-SetWait "人間: Checkpoint <n> の受け入れテスト結果(ACCEPT / REJECT とコメント)"`
- `R/references/workflow-b.md` 97 行(B-6 の BLOCKED「人間へ質問して停止(境界(a))」): `loop-log.ps1 -SetWait "人間: <質問の要旨>" -Mark` を明記する
- `R/references/workflow-a.md` 48 行・60 行(`/model` 切り替えの待ち)と 88 行(A-6 BLOCKED の質問): 待ちの文字列を `人間: ` で始める
- `R/references/parallel.md` の待ち(兄弟の完了待ち・後片付け・中止)は**変えない**(人間待ちではない、または並行の扱い)。
- 変えた後、上記ファイルの中に `-SetWait "` で始まり `人間:` / `並行中` のどちらでもない待ち文が残っていないかを一覧にして報告する(parallel.md の分は残ってよい。理由を添える)。

**追補 2 — 提出の型に「操作記録」の節(仮定 A11)**
`bin/acceptance-check.ps1` は、範囲内の各マイルストーンの `submission.md` に見出しに「操作記録」を含む節があり、その中に空でない行があるかを `Test-OpsRecord`(93〜108 行)で見る。無ければ `COND_IRREVERSIBLE: unknown` で HUMAN。型 `R/templates/approval-submission.md` にこの節が無いので、条件付きのゴールでも毎回 HUMAN に回る。
- 型に `## 操作記録` の節を足す(「既知リスク・未解決事項・意図的対象外」の前)。中身は**プレースホルダだけ**にし、「なし」を既定値として書かない(書き忘れが「取り消せない操作なし」の申告になる抜け道を防ぐ)。プレースホルダの例: `<実装役の外でオーケストレーターが行った操作(配備・外部への送信・課金・データの削除や上書き・認証や個人情報の扱い・git の push など)を 1 行ずつ。1 つも無ければ「なし」と書く>`
- 今の `Test-OpsRecord` は、HTML コメント行や `<…>` のプレースホルダ行も「空でない行」と数えるので、型を写しただけの未記入の節が記録ありと判定される。`Test-OpsRecord` を直し、次の行は数えない: (a) HTML コメントだけの行(`<!-- … -->`。複数行のコメントの内側も) (b) 前後の空白と先頭の `- ` / `* ` を除いた残りが `<` で始まり `>` で終わる 1 つのプレースホルダだけの行。
- `tests/acceptance-check.tests.ps1` にテストを足す: `ops-placeholder-only`(型の節をそのまま写した submission → `COND_IRREVERSIBLE: unknown` で HUMAN)、`ops-comment-only`(コメントだけ → unknown)、`ops-none-written`(「なし」と書いた → この条件では unknown にならない)。既存テストはすべて合格のまま。
- テンプレートを変えたので `scripts\sync-templates.ps1`(既定の Copy)で Codex 版へ複写し、`-Mode Verify` が通ることを確かめる。Codex 版の手順・実行器には組み込まない。
- `R/references/evaluation.md` 65 行の「操作記録」の説明に、型に節があること・未記入(プレースホルダやコメントだけ)は `unknown` で HUMAN になることを一言足す。

## ACCEPTANCE CRITERIA

1. `skills/r-super-loop-powers/bin/loop-metrics.ps1 -GoalDir <dir> -Format markdown|json` が標準出力に成績表を出す。各値は `{ value, unit, numerator, denominator, source, range, note }`。取れない値は `value: null` と `note` に「記録なし(<理由>)」。`-Format json` の出力全体が `ConvertFrom-Json` で読める。
2. markdown の先頭は spec 5.9 の 4 物差し(最初の認知合わせ / 自律の効率と確実さ / レビュー依頼 / 全体の効率と精度)ごとに先頭の数字 1〜2 個の表で、詳細は折りたたまずに下に並ぶ。
3. 詳細には、goal-frame の「運用で見る懸念」が名指しする次の 4 項目が、値が無くても項目として必ず出る: 人間の確認で見つかった点 / 人間を待った時間 / 受け入れ後(省略後)に立った問題の件数(省略の有無別) / Best of N の選ばれなかった案にかけた費用(時間)。
4. `tests/loop-metrics.tests.ps1` に plan M5 Task 1 Step 1 の全テスト(`hearing-rounds` `time-to-agreement` `first-check-pass-rate` `gate-revise-count` `human-review-items` `wait-time-from-events` `followups-by-mode` `zero-denominator` `empty-goal` `duplicate-event-ignored` `old-format-partial` `markdown-headline-first` `each-yardstick-has-a-value`)と、アセス 5 の追加検査(重なる待ち・壊れた記録・gate alias 重複・役割別呼出・Best of N の未選択／費用不明)があり、`ALL PASS`。
5. このゴールの実記録 `docs/r-super-loop-powers/eval-first` で `-Format markdown` と `-Format json` が `STATUS` の失敗なく出る。報告に markdown の出力全文を載せ、4 物差しそれぞれに value が null でない数字がいくつあるかを書く。足りない物差しがあっても、記録を書き足したり直したりして数字を作らない(そのまま報告する)。
6. 追補 1: 指定した待ち文が `人間: ` で始まる形になっている。`loop-log.ps1` は変えていない。
7. 追補 2: 型に `## 操作記録` の節(プレースホルダだけ・「なし」を既定にしない)があり、`Test-OpsRecord` がコメントとプレースホルダだけの節を記録なしと判定し、`tests/acceptance-check.tests.ps1` の追加 3 テストを含めて `ALL PASS`。`sync-templates.ps1 -Mode Verify` 合格。
8. 仕上げ: `R/references/workflow-b.md` Learning 1 の観測欄に `loop-metrics.ps1 -Format markdown` の出力を retro に貼る旨、`R/references/evaluation.md` に「11. 成績表」の節、`R/policy.md` のループ強度の表に「評価計画: 両強度で必須 / 受け入れ: MVP は条件付き省略可」の行と責任分担に `eval-run.ps1` の採点(Opus が起動)、`README.md` に新しいスクリプト 5 本(`eval-plan.ps1` / `eval-run.ps1` / `acceptance-check.ps1` / `best-of-n.ps1` / `loop-metrics.ps1`)と `eval-plan.md` の説明と v0.14 の変更点、`.claude-plugin/plugin.json` の version と `.claude-plugin/marketplace.json` の対象 plugin エントリの version が `0.14.0`(Codex 版の `0.1.4` はそのまま)、`tests/skill-layout.tests.ps1` の版固定が `0.14.0`。
9. `skills/r-super-loop-powers/SKILL.md` は変更しない(LF 換算 24576 バイト以下のまま。`skill-layout` 合格)。
10. `tests/*.tests.ps1` の全 19 本(新規の loop-metrics を含む)が、1 本ずつ別プロセスで流して終了コード 0 と `ALL PASS`。

## SCOPE

触ってよい:
- 新設: `skills/r-super-loop-powers/bin/loop-metrics.ps1`、`tests/loop-metrics.tests.ps1`
- `skills/r-super-loop-powers/bin/eval-common.ps1`(共通関数を足す必要がある場合だけ。既存関数の挙動は変えない)
- `skills/r-super-loop-powers/bin/acceptance-check.ps1` の `Test-OpsRecord` だけ、`tests/acceptance-check.tests.ps1`(追加のみ)
- `skills/r-super-loop-powers/templates/approval-submission.md` と、`sync-templates.ps1` が書く Codex 版の写し
- `skills/r-super-loop-powers/references/workflow-a.md`・`workflow-b.md`・`evaluation.md`(上記の箇所)
- `skills/r-super-loop-powers/policy.md`(上記の 2 箇所)
- `README.md`、`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json`、`tests/skill-layout.tests.ps1`(版固定の行)

触らない:
- `skills/r-super-loop-powers/SKILL.md`、`references/roles.md`、`agents/`、`hooks/`、`bin/loop-log.ps1`、その他の `bin/` スクリプト
- `skills-codex/` の手順・実行器(テンプレートの写し以外)
- `docs/r-super-loop-powers/` の下の記録(読むだけ。実記録を書き足したり直したりしない)
- git のコミット・push

## VERIFICATION

アセス 5 のコマンドに加え:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests\acceptance-check.tests.ps1
```
全件は、次のように**1 本ずつ**別プロセスで流す(全部を同時に流すと、時間の上限を見るテスト `eval-run` の `budget-exhausted-not-run` が負荷で落ちる)。合否は大文字小文字を区別して `ALL PASS` / `FAILURES` の行で数える:
```powershell
Get-ChildItem -LiteralPath tests -Filter '*.tests.ps1' | Sort-Object Name | ForEach-Object {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $_.FullName
    $code = $LASTEXITCODE
    $sw.Stop()
    $last = $out | Select-String -CaseSensitive 'ALL PASS|FAILURES' | Select-Object -Last 1
    '{0} exit={1} {2:N0}s {3}' -f $_.Name, $code, $sw.Elapsed.TotalSeconds, $last
}
```
報告の `verification` に、各ファイルの結果行(上の 1 行ずつ)を載せる。失敗したテストは失敗行だけを引用する。1 回 10 分を超える実測はしない。

## OPEN ASSUMPTIONS

- A1: 成績表の数字は利用者の 4 つの物差しに対応する形で AI 側が案を作り、CP3 で利用者が採否する。数字の選び方は spec 5.9 とアセスに従い、ここで増減しない。
- A7: 人間待ちは `-SetWait "人間: …"` と書く約束で、待ちの種別を events から数えられる(追補 1 で手順書をそろえる)。このゴールの events には human が 6 件ある。
- A11: 取り消せない操作の判定材料として submission.md に「操作記録」の節が要る(追補 2)。
- A14: Best of N の記録(`hearing/bon-*/manifest.json`)は各案のモデルと指示を持つ。不採用案の費用が記録に無ければ「記録なし」と出す。

## OUTPUT

最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

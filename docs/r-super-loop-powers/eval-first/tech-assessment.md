読み取り調査のみ実施。ファイル変更・テスト実行はしていません。以下のコマンドは実装後の検証用です。`R/` は `docs/r-super-loop-powers/eval-first/ref-snapshot/`、変更先は対応する実装本体です。写しは変更しません。

## M1

1. **採用方式**
   - plan の共通関数＋CLI＋既存入口での検査を採用する。`Read-EvalPlan`、`Test-EvalPlan`、`Test-EvalContract`、`Get-FileHashHex` の名前・戻り値は変更しない。
   - 内部に `Get-EvalPlanErrors(GoalDir, Stage, Milestone)` を追加し、読取・構造検査・証拠ファイルの検査を集約する。入口ごとの検査内容の複製を避ける。
   - `plan-bom` は **読めて OK**。plan 28 行の総括と矛盾するが、同 68 行の具体的な期待結果と既存の読取関数に従う。

2. **触るファイル・関数**
   - 新設：`bin/eval-common.ps1`、`bin/eval-plan.ps1`、`templates/eval-plan.md`、`references/evaluation.md`、`tests/eval-plan.tests.ps1`。
   - [R/bin/loop-log.ps1](C:/Users/makyu/Desktop/project/r-super-loop-powers/docs/r-super-loop-powers/eval-first/ref-snapshot/bin/loop-log.ps1:126)：`Get-Field`（66 行）、`Set-Field`（73 行）、更新案の組立（126 行）、書込（137 行）、記帳（148 行）、印（164 行）。
   - [R/bin/impl-check.ps1](C:/Users/makyu/Desktop/project/r-super-loop-powers/docs/r-super-loop-powers/eval-first/ref-snapshot/bin/impl-check.ps1:47)：`Complete-Check`（47 行）、`-Prepare`（146 行）、`-SaveReport`（169 行）。
   - `R/bin/parallel.ps1`：`Invoke-Prepare`（187 行）、最初の変更が始まる 244 行より前。
   - `R/orchestrator-main.md`：description（3 行）、起動時チェック 9（32 行）、ディレクトリ契約（42 行）、state 雛形（70 行）。
   - `R/references/workflow-a.md`：A-0（34 行）、A-4（62 行）、A-5（77 行）、A-6（80 行）、A-8（90 行）。`R/templates/approval-submission.md`、既存の入口・配置テストも変更する。

3. **作業順**
   - plan 指定の検査を先に追加し、失敗を確認する。JSON の型・必須キー・ID 参照を実装してから入口へ接続する。
   - `assumptions`・`criteria`・`environment`・`milestones` は非空を要求する。対象 milestone の criteria/environment 参照も非空とし、必須 criterion を最低 1 件要求する。
   - bool は実際の JSON bool、時間上限は整数 1〜600。`humanReview` はキーの存在と配列型を検査し、明示的な `[]` を許す。欠落と空配列を同じ扱いにしない。
   - 環境には追加項目 `probeRef` を設ける。証拠 JSON は環境 ID・probe のハッシュ・日時・終了コード・出力パスを持つ。implementation 検査では `ready` と証拠の整合を要求する。M1 の疎通証拠は Opus が実行結果から記録し、M2 の `-Probe` が同じ形式を生成する。
   - `loop-log` は全引数を反映した `$newState` をメモリで完成させ、既存 design gate と評価検査を通してから書く。拒否時は state、call-log、events、resume 関連をすべて不変にする。
   - `impl-check -Prepare` の対象 milestone は state の `milestone` から取得する。ラベルから推定しない。`parallel -Prepare` は指定された **両方** を implementation 検査する。
   - 最後に events・check.json、手順書、配置検査、テンプレート同期を接続する。

4. **既知のリスクと回避**
   - `Set-Field` は存在しない欄を追加しない。A-0 の state 作成時に `eval-contract: 1` を含め、そこから既存 setter を使う。汎用 setter を「未知の欄も追加する」仕様へ変えない。
   - 契約の検出は更新前・更新後の両方を見る。既に `1` の契約を `-Clear`／`-Set` で無効にして検査を回避する更新は拒否する。
   - 新しい検査は契約のあるゴールだけ。events/check.json の観測は契約の有無と独立させ、このゴール自身の実装記録も取れるようにする。
   - `Complete-Check` の全終了経路から、`-SaveReport` 時の実判定を `.check.json` に保存する。`changedFiles` は `$actual`、未算出なら空配列。追加の `milestone` は Prepare 時に保存した文脈から取得する。最初の判定記録を再検査で上書きしない。
   - PowerShell 5.1 では配列の結果を呼出側で `@(...)` に包み、JSON 出力には十分な `-Depth` を指定する。dot-source 時に処理を実行する共通ファイルにはしない。
   - **文字コードは plan の一律指定から例外を置く。** 日本語リテラルを含む `.ps1` は UTF-8 BOM 付きとする。既存 `loop-log`・`parallel`・`resume-packet` は BOM がテスト条件。生成データは BOM なし。既存 state/call-log の改行保持も維持する。

5. **検証コマンド**
   - 各コマンドを独立して実行し、終了コード 0・`ALL PASS`・所要 600 秒未満を確認する。

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\loop-log.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\impl-check.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\parallel.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
   ```

6. **迷わせない指示**
   - plan の `gate-via-set` に加え、`-SetPhase` と `-Set`・`-Clear` の併用、契約解除、拒否時のファイル一覧・内容不変を検査する。
   - events は一意ファイルへ保存し、`changes` に旧値／新値を入れる。集計用に milestone・checkpoint・待ち種別も付加する。人間待ちの新しい手順文は `人間: …` と明示し、並行待ちと区別する。不明な待ちは `unknown`。
   - spec 5.9 の「M1 から記録」を守るため、B-6 各回の `gate-decision-<連番>.md` 保存ルールもここで追記する。既存の `gate-decision.md` は最新結果として残す。
   - 同期対象は新規 eval-plan と変更した approval-submission。`scripts/sync-templates.ps1` のモードは **Copy/Verify** であり、`Sync` は存在しない。Copy は複写先全 Markdown を削除してからコピーするため、今回は対象ファイルだけを反映して Verify する。
   - このゴールの現 state には契約欄がない。後付けで適用範囲を変えず、`always-human` と従来の受け入れを維持する。強制検査の実証は契約付きの題材で行う。

## M2

1. **採用方式**
   - plan の `eval-run.ps1` と純粋関数 `Get-ArtifactFingerprint`・`Get-StopVerdict` を採用する。採点は Opus が起動する。
   - 比較単位は milestone＋`criteriaHash`。ハッシュは対象 criteria、環境の測定条件、holdout の定義・内容から正規化して作る。日時、ready への更新、証拠ファイル名は比較条件へ含めない。
   - 同じ成果物の再確認は試行数を増やさず、過去の結果も上書きしない。再確認の実測結果は `eval-runs/<milestone>/checks/<一意ID>.json` に保存し、元と同じ run 番号と `counted: false` を付ける。

2. **触るファイル・関数**
   - 新設：`bin/eval-run.ps1`、`tests/eval-run.tests.ps1`。
   - `bin/eval-common.ps1`：指定の 2 関数、正規化ハッシュ、実行履歴・疎通証拠の読取。
   - [R/bin/codex-common.ps1](C:/Users/makyu/Desktop/project/r-super-loop-powers/docs/r-super-loop-powers/eval-first/ref-snapshot/bin/codex-common.ps1:59)：既存 `Register-ProcessHandle`（59 行）、`Get-ProcessExitCode`（65 行）、`Stop-ProcessTree`（80 行）を利用する。
   - `R/bin/resume-packet.ps1`：`Get-Newest`（70 行）、判定取得（128 行）、`$sections`（180 行）、`Join-Packet`（202 行）。
   - `R/references/workflow-b.md`：B-2 検証（30 行）、B-3（54 行）、B-4（76 行）、B-6（85 行）。`references/evaluation.md`、`tests/resume-packet.tests.ps1`。

3. **作業順**
   - `Get-StopVerdict` の時系列検査、指紋検査、子プロセス実行、結果保存、停止と再開、holdout、再開パケットの順。
   - コマンドは Windows PowerShell 5.1 の別プロセスで実行する。`-NoProfile -NonInteractive -EncodedCommand`、WorkDir 固定、標準出力／標準エラーを別保存。`Start-Process` は Hidden とし、直後にプロセスハンドルを保持する。
   - 終了コード 0 を必須とし、`expect=exit0` はそれだけ、その他の expect は出力への文字列包含で判定する。正規表現として解釈しない。
   - 各項目の timeout に加え、実行器全体に 570 秒の予算を置く。残り時間を各項目へ割り当て、未実行は未完了として記録する。
   - `-Probe` は probe 証拠を保存し、成功した証拠を Opus が環境の `probeRef` に反映する。計画ファイルを実行器が黙って書き換えない。

4. **既知のリスクと回避**
   - 指紋へ運用記録を含めると、評価結果や gate の保存だけで証拠が失効する。既存 `impl-check` と同じ `docs/r-super-loop-powers/` の記録領域を成果物指紋から除外し、評価計画・合意資料・見本・holdout は別ハッシュで検査する。この補足が plan の指紋方式に必要。
   - HEAD、変更状態、追跡済み／未追跡のパス、内容ハッシュ、削除を含める。Git の取得は NUL 区切りを使い、日本語・空白・rename を扱う。既存 `Get-DirtyPath` の行単位解析をそのまま複写しない。
   - 評価前後で指紋を比較し、評価中に成果物が変わった結果は `incomplete`。Git／ハッシュ取得失敗を空の指紋として通さない。
   - 判定順は **実行不能・時間切れ → incomplete、必須全通過 → pass、停滞 → plateau、上限 → max-trials、残り → continue**。任意項目の時間切れがあるのに pass にしない。
   - 初回は停滞回数 0。次回以降、従来最高点からの改善が `minGain` 未満なら連続回数を増やす。同点・悪化も停滞に含む。
   - 同指紋の再確認は停滞・上限のカウンタを進めない。既に停止した状態の解除にも使わせない。

5. **検証コマンド**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-run.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\resume-packet.tests.ps1
   ```

   - M1 の 5 テストも再実行する。timeout 題材は 1 秒程度とし、実際に 600 秒待つ検査を作らない。
   - `plateau` の 75→75.5→75.8 は純粋関数の題材にする。CLI の採点は実際の合否率で検査し、小数点のために大量の子プロセスを起動しない。

6. **迷わせない指示**
   - 停止記録は run・理由・criteriaHash を持つ。再開には、その停止 run を名指しした `decisions.md` の機械欄と B-4 の判断参照を要求する。再開許可は一度だけ使い、累積試行番号を保持する。閾値変更は再承認対象。
   - holdout の `path` は GoalDir 相対の検査用 `.ps1` とする。同じ実行器で実行し、対応 criterion の timeout を継承、exit 0 で合格とする。入力・期待・実測の説明を実行結果に残す。
   - holdout は score と停滞計算へ混ぜない。必須 criterion に対応する holdout の未実行・失敗は受け入れを止める。
   - 再開パケットの「待ち」節へ、計画パス・合意版・停止理由／run・必要な判断・対象の humanReview を固定表示する。切詰め対象の「直近の判定」だけへ置かない。既存 1〜9 節の順は維持する。
   - `same-fingerprint-not-counted` は出力保存後・gate 保存後にも検査する。`-IncludeHoldout` の再確認でも番号据え置きと過去結果の保持を確かめる。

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

## M4

1. **採用方式**
   - 見本の既存型を拡張し、Best of N は plan の専用 CLI を採用する。`parallel.ps1`・`impl-check` は流用しない。
   - 既定 2 案。モデルまたは指示の少なくとも一方が異なることを検査する。モデル違いと指示違いの両方を必須にはしない。

2. **触るファイル・関数**
   - 新設：`bin/best-of-n.ps1`、`tests/best-of-n.tests.ps1`。
   - `bin/eval-common.ps1` の見本証拠検査、`templates/eval-plan.md` の見本例、`tests/eval-plan.tests.ps1`。
   - `R/references/hearing.md`：見本生成（48〜60 行付近）。
   - `R/references/workflow-a.md`：A-4（62 行）、A-6（80 行）。`references/evaluation.md`、対応する Codex テンプレート。

3. **作業順**
   - `mock.artifacts` の要素を `{path, sha256}` に固定し、確認した版のハッシュを保存する。implementation 検査で実ファイルと照合する。
   - `mock-artifact-changed` を通してから Init → Collect → Compare → Select の順で実装する。
   - Init は一意な安全な案名、2 案以上、条件差を検査し、既存 ID の上書きを拒否する。
   - Init 後、Opus が manifest の `common` に共通要件・共通の事実・依頼文を固定し、各案の用途／未検証点を記入してから生成を依頼する。Collect はこれらの未記入も検査する。
   - Collect は各案の成果物ハッシュと終了時刻を保存する。Compare は同幅の HTML、HTML 案は相対パスの iframe、Markdown 案は HTML エスケープした pre とする。

4. **既知のリスクと回避**
   - `confirmedRef` は文字列の有無だけで通さず、参照先の hearing-log ラウンドが存在することまで検査する。人間が承認した意味判断は Opus／ゲートに残す。
   - 合意後に見本が変わったら、新しい回答参照とハッシュが必要。ハッシュだけの更新では確認済みに戻さない。
   - PowerShell 5.1 のネイティブ `powershell -File` は配列引数に制約がある。`-Variants` は PowerShell 内の `& <script> -Variants @(...)` で渡す。文字列は最初の `=` と最初の `|` だけで分割する。
   - 作成・収集・比較の再実行で既存案を消さない。Select 後の成果物変更も検出し、再収集・再確認を要求する。
   - 使用量の取れない案の費用を推定しない。開始／終了は Opus が生成の前後に実測記入し、採取時刻による代替はその旨を残す。

5. **検証コマンド**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\best-of-n.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
   ```

   - 指定検査に加え、同一条件、重複名、既存 ID、HTML 特殊文字、未収集での選択を検査する。テストでは実モデルを呼ばない。

6. **迷わせない指示**
   - 見本確認の期限は A-4 末。A-6 で未確認を差し戻し、実装開始まで延期しない。対象外は理由を記録する。
   - CP2 は Opus が同じ事実を使い、A＝表中心、B＝確認行動中心の 2 案を生成して比較提示する。モデル・指示の実際の差を表示する。
   - Select は人間の回答を得てから。スクリプトが案の優劣を決めない。不採用案も manifest と比較画面に残す。
   - 生成〜比較提示を 10 分以内の題材に収める。長引いても追加案を生成しない。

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

## PARALLEL

なし。
# m4-impl-4 — M4 タスク修正: CP2#4(見本の確かめ直しの機械化)と CP2#1(確認依頼の型)

## TECHNICAL ASSESSMENT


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


(このうち Task 1〜3 は m4-impl / m4-impl-2 / m4-impl-3 で実装済み。今回は CP2 の人間の受け入れの結果を受けた**タスク修正**で、次の 2 点だけを行う。上のアセス「4. 既知のリスクと回避」の 2 点目「合意後に見本が変わったら、新しい回答参照とハッシュが必要。ハッシュだけの更新では確認済みに戻さない」を、手順書の約束でなく機械の検査で守らせるのが (A) である)

### (A) CP2#4 REJECT: 見本を直したあとの確かめ直しを機械で強制する
- 現状の抜け道: `bin/eval-common.ps1` の `Test-EvalMockImplementation`(313 行付近)は、(1) 実ファイルと `sha256` の一致 (2) `confirmedRef` のラウンド見出しの実在 を別々に見ている。そのため、見本を直したあと `sha256` だけ新しい版に書き換え、`confirmedRef` は古いラウンドのままにすると通ってしまう。
- 直し方(決定済み): **確認記録と指紋を結び付ける。** `confirmedRef` が指す hearing-log のラウンドの本文(その `## ラウンド <n>` 見出しから次のラウンド見出し、または次の `## ` 見出しまで)に、各 `mock.artifacts[].sha256` の 64 桁がそのまま(大文字小文字は区別しない)書かれていることを、実装の入口の検査で必須にする。書かれていなければ INCOMPLETE、理由に `mock-confirmation-stale` を含める(古い確認記録の使い回し、または確認の記録に見本の指紋が無い)。これで「指紋だけ書き換えて古いラウンドを使い回す」経路が止まる(古いラウンドには古い指紋しか書かれていない)。
- 手順書側: 見本を人間に確かめたら、そのラウンドに「確かめた見本のパスと SHA256」を書く約束を足す。`references/evaluation.md` 9 の「記録」「機械が確かめること」「合意済みの形を変えるとき」の 3 行と、`templates/eval-plan.md` 14 行目の `mock` の説明、`templates/hearing-log.md`(ラウンドの型に、見本を確かめたラウンドでは見本のパスと SHA256 を書く旨の 1 行)を更新する。
- **限界を明記する**: evaluation.md 9 の「機械が確かめること」に、「hearing-log は AI が書くので、機械が保証できるのは記録の整合(確認のラウンドが今の見本の指紋を指していること)までで、人間が本当にその見本を見たかは保証しない。それは Opus とゲートが hearing-log の原文で確かめる」と 1 文で書く(既存の「機械で確かめられないのは…」の文を置き換えてよい)。
- 変えないこと: ACCEPT 済みの見本の決まり(対象・期限 A-4 の終わり・対象外は理由を書けば省ける)。`not-applicable` の経路、契約(`eval-contract: 1`)の無いゴールの挙動、`-Stage plan` の検査。

### (B) CP2#1 ACCEPT の反映: 確認依頼の型に背景と各点の理由を足す
- 利用者の指摘(hearing-log ラウンド 13 原文): 「私はマルチタスクでやってるし、日を跨いで確認することも多いです / その場合に背景や目的が頭から抜け落ちたりするので受け入れ確認できないです」。利用者は、背景と各点の理由を足した形(実例: `docs/r-super-loop-powers/eval-first/milestones/4-mock-bon/human-report.md`。先に読むこと)を今後の型にすることを ACCEPT した。
- `templates/human-review-report.md` に次を足す(既存の表中心の形は保つ):
  1. お願いの行に「この文書だけで答えられる(ファイルを開かなくてよい)」旨と、1 件あたりの目安時間を書く欄。
  2. お願いの行の直後、1〜2 の表の前に「## 0. 背景(忘れていても答えられるように)」の表: 行は「何のゴールか(起点の issue など)/ あなたの目的 / 全体の段取りと今どこか(済んだ区切り・今回・残り)」。
  3. 4 の表の直後に、ID ごとの小見出し(`### <CP>#<n> <論点>`)を置き、各々に「なぜ聞くか」「質問」「答えると(ACCEPT なら… / REJECT なら…)」の 3 行を書く欄。固定 ID には必ず一言の説明を添える旨の注記。
  4. 3(AI が確かめ済み)・3.5・4.3・4.5・5・6・7 の節と、7. 事後報告の見出しと各行の文言はそのまま(`eval-common.ps1` と `loop-log.ps1` が検査している)。1〜2 画面で読み切れる長さの注記は残す。

## ACCEPTANCE CRITERIA
1. `Test-EvalMockImplementation`(または同等の、実装の入口で呼ばれる検査)で、`mock.status: required` のとき、`confirmedRef` の指すラウンドの本文に各 `artifacts[].sha256` の 64 桁が無ければ INCOMPLETE になり、理由に `mock-confirmation-stale` が含まれる。
2. `tests/eval-plan.tests.ps1` に次の検査を足し、合格する: (a) 確認のラウンドに今の指紋が書かれていれば通る (b) 見本を直して `sha256` だけ新しい版に書き換え、`confirmedRef` を古いラウンド(古い指紋だけが書かれている)のままにすると `mock-confirmation-stale` で止まる (c) 新しいラウンドに新しい指紋を書き `confirmedRef` をそこへ向けると通る (d) 指紋が別のラウンドにだけ書かれていて、`confirmedRef` のラウンドには無い場合は止まる(ラウンドの範囲を見ている) (e) 既存の `mock-artifact-changed`・ラウンド不在・`not-applicable` の検査は従来どおり。`impl-check.ps1 -Prepare` の入口で `mock-confirmation-stale` のとき `STATUS: REFUSED` になる検査も 1 本(既存の入口検査のテストに倣う)。
3. `references/evaluation.md` 9・`templates/eval-plan.md`・`templates/hearing-log.md` が (A) のとおり更新され、限界(機械が保証するのは記録の整合まで)が evaluation.md 9 に 1 文で書かれている。evaluation.md 16 行目の入口の説明に、止まる条件として「確認の記録が今の見本の指紋を指していない」を足す。
4. `templates/human-review-report.md` が (B) のとおりで、`tests/skill-layout.tests.ps1` に「0. 背景の節がある」「ID ごとに なぜ聞くか / 質問 / 答えると の欄がある」を確かめる検査を足し、合格する。既存の表中心の検査は合格のまま。
5. `scripts/sync-templates.ps1 -Mode Sync` で `skills-codex/` 側のテンプレートを複写し、`-Mode Verify` が通る。
6. `tests/` の全テストが合格する。SKILL.md は変更しない。

## SCOPE
- 変更してよい: `skills/r-super-loop-powers/bin/eval-common.ps1`(見本の検査とその周辺だけ)、`skills/r-super-loop-powers/references/evaluation.md`(9 節と 16 行目だけ)、`skills/r-super-loop-powers/templates/eval-plan.md`(mock の説明と見本の例だけ)、`skills/r-super-loop-powers/templates/hearing-log.md`(1 行の追加)、`skills/r-super-loop-powers/templates/human-review-report.md`、`skills-codex/r-super-loop-powers/templates/*`(sync-templates の複写だけで変える。手で編集しない)、`tests/eval-plan.tests.ps1`・`tests/skill-layout.tests.ps1`(検査の追加)、入口のテストが別ファイルならそのファイル(検査の追加のみ)。
- 変更しない: SKILL.md(残り容量がほぼ無い)、`bin/` の他のスクリプト(`impl-check.ps1`・`parallel.ps1` は eval-common の検査を呼ぶだけなので触らずに済むはず。触る必要が出たら報告の `unresolved` に理由を書く)、他の references、`docs/`(ゴールの記録)。未コミットの変更が多数あるが、すべてこのマイルストーンの先行分なので触らない・戻さない。
- コミットしない。

## VERIFICATION
次を実行し、結果を報告に書く(eval-plan の criteria ID は無い。承認基準 1・3・6・9 に対応):
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Sync
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sync-templates.ps1 -Mode Verify
powershell -NoProfile -ExecutionPolicy Bypass -File tests\eval-plan.tests.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests\skill-layout.tests.ps1
Get-ChildItem tests\*.tests.ps1 | ForEach-Object { powershell -NoProfile -ExecutionPolicy Bypass -File $_.FullName | Select-String -Pattern 'FAIL|ALL PASS' }
(Get-Item skills\r-super-loop-powers\SKILL.md).Length
```

## OPEN ASSUMPTIONS
- A13(検証済み): 確認・選択の記録は、参照文の「ラウンド <n>」が hearing-log.md の `## ラウンド <n>` 見出しに一致することで実在を判定する。今回はその上に「ラウンドの本文に今の指紋がある」を足す。
- A15(未検証): 見本ファイルの相対パスは、ゴールのディレクトリ → 作業ルートの順に探す。変えない。
- A16(未検証): hearing-log は AI が書くので、機械が保証できるのは記録の整合まで。人間が本当に見たかは保証しない(限界として手順書に明記する)。

## OUTPUT
最終メッセージは impl-report 形式の JSON を ```json フェンス1つで返すこと。

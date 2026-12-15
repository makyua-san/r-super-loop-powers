# macOS 移植メモ(2026-12-11, v0.13.0 時点)

Windows 専用だった r-super-loop-powers を macOS(Apple Silicon, PowerShell 7.7.1)で動かすために行った変更の記録。**ハーネスを更新したら、このメモの「更新時の手順」で Mac 対応を確かめ、崩れていれば「書き方の規則」で直す。**

- 管理: **Mac 対応は `main` に統合し、1 本のコードで Windows と Mac の両方に対応する**(Mac 専用のブランチは持ち続けない)。移行には `macos-support` ブランチ(`main` = 4eb63a6 から分岐)と PR を使った
- CI: `.github/workflows/tests.yml` が Windows(Windows PowerShell 5.1)と macOS(PowerShell 7)の両方で tests/ を流す
- 開発の決まり: リポジトリ直下の `CLAUDE.md`(このメモの規則の要約)
- 点検スクリプト: `scripts/check-macos.ps1`(環境・Windows 専用の書き方・全テストを 1 回で点検)
- 方針: **Windows での動きは変えない。** OS 判定で分け、Mac/Linux のときだけ新しい処理を通す

## 1. Mac の環境(1 回だけ)

```bash
brew install powershell                      # pwsh 7.x(Homebrew の formula。cask の powershell は廃止)
cat > ~/.local/bin/powershell <<'SH'         # hooks.json と手順書は `powershell` の名前で呼ぶ
#!/bin/sh
exec /opt/homebrew/bin/pwsh "$@"
SH
chmod +x ~/.local/bin/powershell

claude plugin install superpowers@claude-plugins-official
claude plugin marketplace add ~/project/r-super-loop-powers
claude plugin install r-super-loop-powers@r-super-loop-powers-marketplace
```

- シムが無いと、フック(再開注入・文脈メーター・応答チェック)が何も言わずに動かない
- `~/.local/bin` は claude / codex と同じ場所なので、Claude Code の PATH に入っている
- codex: `~/.local/bin/codex` は拡張子なしのネイティブバイナリ(standalone 版へのシンボリックリンク)。`codex login` 済み
- **プラグインはこのフォルダから直接読まれる**(`claude plugin list` の `Read from:`)。キャッシュ(`~/.claude/plugins/cache/...`)は使われない。編集は次のセッション開始時か `/reload-plugins` で反映される。`claude plugin update` は「nothing to update」と返すだけ

## 2. 運用と更新時の手順

Mac 対応が `main` に入ったあとは、Windows で開発するときも両対応を保つ。壊れたら CI の macOS ジョブが PR の時点で落ちる。

**Windows で開発するとき**

- `CLAUDE.md` の決まりに沿って書く(OS 判定・パスの扱い・テストの代役)
- PR を出し、CI の `windows` と `macos` の両方が通ってからマージする
- `macos` だけ落ちたら、ログの `CHECK` 行(規則番号つき)か `NG` のテスト名を見て、下の「書き方の規則」で直す

**Mac で更新を取り込むとき**

プラグインはこのフォルダから直接読まれるので、取り込んだ時点で反映される。

1. `git status` が空で、`main` にいることを確かめる
2. `git pull`
3. 点検: `pwsh -NoProfile -File scripts/check-macos.ps1` → `RESULT: OK`
   - `CHECK` 行 = OS 判定の無い Windows 専用の書き方。規則番号(R1〜R6)に従って直す
   - 調べて無害だった行には、直前に `# mac-ok: <理由>` を書く(点検の対象から外れる)
   - `NG` のテスト = テストか本体のどちらかに Windows 前提がある。「5. テスト側の変更」も参照
   - 直したら PR で `main` へ戻す(Mac だけに直しを持たない)
4. Claude Code を再起動する(または `/reload-plugins`)
5. 新しいスクリプトが codex を呼ぶなら、1 回は実物で確かめる:
   `powershell -NoProfile -File skills/r-super-loop-powers/bin/codex-preflight.ps1 -EnvOut <一時ファイル>` → `PREFLIGHT: OK`

## 3. 書き方の規則(新しいコードにも当てはめる)

OS 判定は **`[System.Environment]::OSVersion.Platform -ne 'Win32NT'`** を使う。`$IsWindows` は Windows PowerShell 5.1 に存在せず、`codex-common.ps1` の `Set-StrictMode -Version 1.0` の下では未定義の変数を読んだ時点で止まるため。**テストでも同じ書き方にする。** `codex-common.ps1` を dot-source するテスト(scout など)にも StrictMode が効くので、`$IsWindows` を使うと Windows PowerShell 5.1 で止まる(CI の windows ジョブで実際に落ちた)。

| # | Windows の書き方 | Mac で起きること | 直し方 |
|---|---|---|---|
| R1 | `Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'` で子の PowerShell を起動 | `$env:SystemRoot` が null → Join-Path が例外 | 非 Windows では `(Get-Process -Id $PID).Path`(今動いている pwsh) |
| R2 | `taskkill /PID n /T /F` でプロセスツリーを止める | コマンドが無い(try で握りつぶされ、止まらない) | `[System.Diagnostics.Process]::GetProcessById(n).Kill($true)`(.NET が子も止める) |
| R3 | `Invoke-CimMethod Win32_Process Create` で親から切り離して起動、`Start-Process -WindowStyle Hidden` | WMI が無い。`-WindowStyle` は非 Windows で例外 | `/usr/bin/perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV or die $!' <pwsh> <args>` を `Start-Process` で起動。setsid で別セッションになり、exec なので PID はそのまま |
| R4 | `where.exe`、`$env:LOCALAPPDATA`、`$env:USERPROFILE`、`$env:ComSpec`、`.cmd`、`findstr` | 無い / null | Windows のときだけ実行する。`USERPROFILE` は無ければ `$HOME` |
| R5 | `.Replace('/', '\')`、`TrimEnd('\') + '\'` で文字列としてパスを作る・比べる | `/` と `\` が混ざり、比較が常に不一致 | 比べるときは両側を `-replace '\\','/'` で `/` にそろえる(Windows でも同じ結果になる)。**`Join-Path` に渡すだけなら無害**: pwsh は Mac でも `Join-Path` で `\` を `/` に直す。ただし .NET の `[IO.File]` などに文字列のまま渡すと直らない |
| R6 | パスを文字列のまま比べる | macOS の `/var` は `/private/var` へのシンボリックリンク。git は実パス(`/private/var/...`)を返す | 実在するパスは `/bin/realpath` で解決してから比べる(parallel.ps1 の `Resolve-RealPath`) |

ほかに気をつけること:

- **codex の実体**: Mac の codex は拡張子なし。preflight の `Resolve-Invocation` は、非 Windows で `.js` 以外なら `kind = exe` として直接起動する(Windows の `.cmd` シムで複数行の引数が壊れる問題は Mac には無い)
- **PowerShell 7 のエラー表示**: 既定の ConciseView は ANSI 色を付け、長いメッセージを `…` で切る。子プロセスの stderr を `REASON:` として中継すると、`(re-run codex-preflight.ps1)` などの肝心な部分が消える。`codex-common.ps1` で PS7 のときだけ `$global:ErrorView = 'NormalView'` と `$PSStyle.OutputRendering = 'PlainText'` にしている
- **手順書のコマンド**: Opus は Mac では Bash ツールで実行する。PowerShell の行継続(行末の `` ` ``)は bash ではコマンド置換になって壊れる。`policy.md` 末尾の「実行環境(macOS / Linux)」で「1 行にまとめる」と指示している。`SKILL.md` は 24KB の上限(skill-layout テスト)まで残り 48 バイトしかないので、ここには書けない
- **文字コード(Windows 側)**: 日本語を含む .ps1 は UTF-8 BOM 付きにする。Windows PowerShell 5.1 は BOM の無いスクリプトを OS の文字コードで読む。CI の英語ロケール(CP1252)では日本語の UTF-8 のバイトが曲がった引用符(“ ”)に化け、PowerShell がそれを文字列の区切りとして読むので壊れる。日本語版 Windows(CP932)では偶然動くので手元では気づかない。`scripts/sync-templates.ps1` がこれで CI の windows ジョブで落ちた(BOM を付けて解決)
- **git のフック**: Mac では実行権限が無いフックを git は無視する(テストの pre-commit は `chmod +x` が要る)

## 4. 変更一覧

本体(すべて OS 判定つき。Windows 側は元のまま):

| ファイル | 変更 | 規則 |
|---|---|---|
| `hooks/resume-inject.ps1` | 子 PowerShell のパス。cwd 比較用の正規化に `mac-ok` の印 | R1 |
| `hooks/human-message-check.ps1` | 判定役のタイムアウト時の停止 | R2 |
| `bin/codex-common.ps1` | `Stop-ProcessTree`。PS7 のエラー表示をプレーンに | R2 |
| `bin/codex-run.ps1` | 子 PowerShell のパス、ワーカーを setsid で切り離して起動(`SPAWN: setsid`)、`NEXT:` のパスを Join-Path で作る | R1 R3 R5 |
| `bin/codex-preflight.ps1` | `where.exe` / `LOCALAPPDATA` を Windows のときだけ実行、拡張子なしの codex を exe 扱い、`USERPROFILE` が無ければ `$HOME` | R4 |
| `bin/codex-status.ps1` | グラレコ画像を探す場所に `$HOME/.codex` | R4 |
| `bin/loop-log.ps1` / `scout.ps1` / `design-doc.ps1` | 子 PowerShell のパス | R1 |
| `bin/scout.ps1` / `design-doc.ps1` | 「GoalDir が WorkDir の中か」の判定と `Get-RelPath` を `/` にそろえて比較 | R5 |
| `bin/parallel.ps1` | `ConvertTo-WinPath` / `Get-PathKey` を OS で分け、非 Windows では `/` のまま実パスに解決。区切り文字は `$script:Sep` | R5 R6 |
| `policy.md` | 末尾に「実行環境(macOS / Linux)」 | — |
| `README.md` | 「macOS / Linux」の導入手順 | — |
| `scripts/check-macos.ps1` | 新規。点検スクリプト(`-SkipEnv` で CI 向け) | — |
| `.github/workflows/tests.yml` | 新規。Windows と macOS で tests/ を流す CI | — |
| `CLAUDE.md` | 新規。両対応の決まり(このメモの要約) | — |

## 5. テスト側の変更

テストには Windows 専用の代役があったので、Mac 版を足した(Windows 側はそのまま)。

| テスト | Windows | Mac |
|---|---|---|
| codex-run / scout / design-doc | codex の代わりに `where.exe`(何を渡してもすぐ非ゼロで終わる) | `/usr/bin/false` |
| human-message-check | 判定役の代わりに `.cmd`(`%~dp0`・`%*`・`findstr`) | 同じ動きの `/bin/sh` スクリプト(`New-Judge` の第 3 引数) |
| parallel | 一時フォルダをそのまま使う | `/bin/realpath` で解決してから使う(git が返す形と合わせる)。pre-commit に `chmod +x` |
| resume-packet | 表示パス `[milestones\2-two\...]` | `/` 区切りも受け付ける |

結果(2026-12-11): 13 ファイル・611 項目すべて PASS。実物の確認: preflight が `PREFLIGHT: OK`(codex 0.175.0、gpt-6.1-sol の疎通 OK)、`codex-run.ps1 -Role scout` が `SPAWN: setsid` で起動し(ワーカーの PPID が 1、別セッション)、`codex-status.ps1` が `STATUS: OK`。フック 3 本を Claude Code と同じ呼び方で起動し、ループ外で exit 0。

## 6. 未確認・既知の限界

- **Windows 実機での手動確認は未実施**(CI の `windows` ジョブ = Windows PowerShell 5.1・英語ロケールでテストは通る)。`codex-preflight.ps1` は `where.exe` などを `if` で囲み直したので、Windows で一度 preflight を実物で流す
- **ゴールループの通し実行(README の E2E チェックリスト)は未実施**
- シンボリックリンク経由で開いたプロジェクト: `resume-inject` の cwd 比較は実パスに解決しない。セッションの cwd と印の `cwd:` が別の形(片方だけリンク経由)だと注入されない。通常は両方とも Claude Code の cwd から作られるので一致する
- `hook-common.ps1` には PS7 のエラー表示の設定を入れていない(フックは JSON を返すだけで、エラー文を中継しないため)
- Linux は未確認(`/bin/realpath` と `/usr/bin/perl` があれば同じ分岐で動くはず)

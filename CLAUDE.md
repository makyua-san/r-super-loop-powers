# r-super-loop-powers の開発メモ

## Windows と macOS の両対応(必ず守る)

hooks/ と skills/r-super-loop-powers/bin/ の .ps1 は、Windows(Windows PowerShell 5.1)と macOS(PowerShell 7)の両方で動かす。CI(.github/workflows/tests.yml)は両方の OS で tests/ を流す。

- OS 判定は `[System.Environment]::OSVersion.Platform -ne 'Win32NT'` を使う(テストも同じ)。`$IsWindows` は 5.1 に無く、`Set-StrictMode` の下では止まる。`codex-common.ps1` を dot-source するテストにも StrictMode が効く
- Windows 専用のものは OS 判定の中に入れ、Mac 側の処理も書く:
  - `$env:SystemRoot` で powershell.exe の場所を得る → Mac では `(Get-Process -Id $PID).Path`
  - `taskkill` → `[System.Diagnostics.Process]::GetProcessById(n).Kill($true)`
  - WMI(`Invoke-CimMethod Win32_Process`)・`-WindowStyle` → `perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV'`
  - `where.exe`・`LOCALAPPDATA`・`ComSpec`・`.cmd` → Windows のときだけ。`USERPROFILE` が無ければ `$HOME`
- パスを文字列で作る・比べるときは `\` を決め打ちしない。比べるなら両側を `/` にそろえる。`Join-Path` に渡すだけなら `\` でもよい(pwsh が直す)
- 日本語(非 ASCII)を含む .ps1 は **UTF-8 BOM 付き**で保存する。Windows PowerShell 5.1 は BOM の無いスクリプトを OS の文字コードで読み、英語ロケール(CP1252)では日本語のバイトが引用符に化けて壊れる(日本語ロケールでは偶然動くので手元では気づかない)。BOM なしのファイル(codex-common.ps1 など)は ASCII だけにする
- JSON は `ConvertFrom-Json` でなく `codex-common.ps1` の `ConvertFrom-JsonText` で読む。PowerShell 7 は ISO 形式の日時文字列を DateTime に変え、`at` の文字列比較・並べ替えが壊れる
- テストの代役(偽の codex・判定役など)を足すときは Mac 版も用意する(`where.exe` → `/usr/bin/false`、`.cmd` → `/bin/sh`)
- 点検: `pwsh -NoProfile -File scripts/check-macos.ps1`(Mac)。調べて無害だった行には `# mac-ok: <理由>` を付ける

詳細(理由・変更一覧・規則 R1〜R6): docs/superpowers/notes/2026-12-11-macos-port.md

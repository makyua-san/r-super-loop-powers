#Requires -Version 7.0
<#
  check-macos.ps1 -- macOS/Linux で動くかの点検(ハーネス更新のたびに実行する)

  1. 実行環境: pwsh / powershell シム / codex / claude / perl / realpath
  2. Windows 専用の書き方の検出: hooks/ と skills/r-super-loop-powers/bin/ の .ps1 から、
     直前 15 行に OS 判定(Win32NT / IsWindows など)の無い Windows 専用 API を拾う
  3. テスト: tests/*.tests.ps1 を全部 pwsh で流す(-SkipTests で省略)

  使い方:  pwsh -NoProfile -File scripts/check-macos.ps1 [-SkipTests] [-SkipEnv]
           -SkipEnv: 1 を省く(CI など codex / claude の無い環境)
  終了コード: 0 = 問題なし / 1 = 要対応あり
  詳細と直し方: docs/superpowers/notes/2026-12-11-macos-port.md
#>
param([switch]$SkipTests, [switch]$SkipEnv)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$problems = 0
function Say([string]$Kind, [string]$Text) { Write-Output ("{0,-5} {1}" -f $Kind, $Text) }

# --- 1. 実行環境 ---------------------------------------------------------------
if (-not $SkipEnv) {
Write-Output '== 1. 実行環境'
foreach ($c in @('pwsh', 'powershell', 'codex', 'claude', 'perl', 'realpath', 'git')) {
    $gc = Get-Command $c -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($gc) { Say 'OK' "$c -> $($gc.Source)" } else { Say 'NG' "$c が PATH に無い"; $problems++ }
}
$shim = Get-Command powershell -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($shim) {
    $v = (& $shim.Source -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command '$PSVersionTable.PSVersion.Major' 2>&1 | Out-String).Trim()
    if ($v -match '^\d+$' -and [int]$v -ge 7) { Say 'OK' "powershell シムは PowerShell $v を起動する" }
    else { Say 'NG' "powershell シムが PowerShell 7 を起動しない: $v"; $problems++ }
}
}

# --- 2. Windows 専用の書き方 -----------------------------------------------------
Write-Output ''
Write-Output '== 2. Windows 専用の書き方(OS 判定の無いもの)'
# パターン => 置き換え方(詳細は移植メモの「書き方の規則」)
$rules = [ordered]@{
    '\$env:SystemRoot'                 = 'R1: (Get-Process -Id $PID).Path を非 Windows で使う'
    '\$env:LOCALAPPDATA|\$env:APPDATA' = 'R4: 非 Windows では探さない'
    '\$env:USERPROFILE'                = 'R4: 無ければ $HOME'
    'where\.exe'                       = 'R4: 非 Windows では Get-Command で足りる'
    '\btaskkill\b'                     = 'R2: 非 Windows は [Diagnostics.Process]::GetProcessById(n).Kill($true)'
    'Invoke-CimMethod|Win32_Process|Get-WmiObject' = 'R3: 非 Windows は perl setsid で切り離す'
    '-WindowStyle'                     = 'R3: 非 Windows では使えない'
    '\$env:ComSpec|\bfindstr\b|cmd(\.exe)? /c' = 'R4: cmd は Windows のみ'
    'TrimEnd\(''\\''\)'                = "R5: '/' に揃えてから比べる(+ '\' が次の行にあっても拾う)"
    '\.Replace\(''/'',\s*''\\''\)'     = 'R5: Join-Path に渡すだけなら可。文字列比較・表示なら OS で分ける'
}
$guard = 'Win32NT|IsWindows|RslpNonWin|if \(\$env:USERPROFILE\)|\$exe -match .*cmd|mac-ok:'   # mac-ok: = 点検済みで無害と判断した行の印(理由を書く)
$files = @(Get-ChildItem -Path (Join-Path $root 'hooks'), (Join-Path $root 'skills/r-super-loop-powers/bin') -Filter '*.ps1' -File)
$hits = 0
foreach ($f in $files) {
    $lines = [IO.File]::ReadAllLines($f.FullName)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l.TrimStart().StartsWith('#')) { continue }
        foreach ($pat in $rules.Keys) {
            if ($l -notmatch $pat) { continue }
            $from = [Math]::Max(0, $i - 15)
            $ctx = ($lines[$from..$i]) -join "`n"
            if ($ctx -match $guard) { continue }
            # Join-Path に渡すだけの '\' は pwsh が '/' に直すので無害
            if ($l -match 'Join-Path .*\.Replace\(''/'',\s*''\\''\)') { continue }
            $rel = [IO.Path]::GetRelativePath($root, $f.FullName)
            Say 'CHECK' ("{0}:{1}  {2}" -f $rel, ($i + 1), $l.Trim())
            Say '' ("      -> " + $rules[$pat])
            $hits++
            break
        }
    }
}
if ($hits -eq 0) { Say 'OK' '見つからない' } else { $problems += $hits }

# hooks.json が powershell 以外の名前で呼んでいないか
$hj = Get-Content -Raw (Join-Path $root 'hooks/hooks.json')
$cmds = [regex]::Matches($hj, '"command"\s*:\s*"([^"\\]*)') | ForEach-Object { ($_.Groups[1].Value -split '\s+')[0] } | Sort-Object -Unique
foreach ($c in $cmds) {
    if ($c -in @('powershell', 'pwsh')) { Say 'OK' "hooks.json のコマンド: $c" }
    else { Say 'CHECK' "hooks.json が $c を呼ぶ(Mac で動くか確認)"; $problems++ }
}

# --- 3. テスト -----------------------------------------------------------------
if (-not $SkipTests) {
    Write-Output ''
    Write-Output '== 3. テスト(pwsh)'
    $jobs = foreach ($t in Get-ChildItem (Join-Path $root 'tests') -Filter '*.tests.ps1') {
        Start-ThreadJob -ArgumentList $t.FullName -ScriptBlock {
            param($p)
            $out = & pwsh -NoProfile -NonInteractive -File $p 2>&1 | Out-String
            [pscustomobject]@{ Name = [IO.Path]::GetFileNameWithoutExtension($p); Code = $LASTEXITCODE; Out = $out }
        }
    }
    foreach ($r in ($jobs | Wait-Job | Receive-Job | Sort-Object Name)) {
        $pass = ([regex]::Matches($r.Out, '(?m)^PASS ')).Count
        $fail = @([regex]::Matches($r.Out, '(?m)^FAIL (\S+)') | ForEach-Object { $_.Groups[1].Value })
        if ($r.Code -eq 0 -and $fail.Count -eq 0) { Say 'OK' ("{0}: {1} pass" -f $r.Name, $pass) }
        else {
            Say 'NG' ("{0}: {1} pass / {2} fail  {3}" -f $r.Name, $pass, $fail.Count, ($fail -join ', ')); $problems++
            # what failed: each FAIL line and the 4 lines after it (the same as the Windows CI job shows)
            Write-Output (($r.Out -split "`r?`n") | Select-String -Pattern '^FAIL' -Context 0, 4 | Out-String)
            if ($fail.Count -eq 0) { Write-Output (($r.Out.TrimEnd() -split "`r?`n") | Select-Object -Last 15 | Out-String) }
        }
    }
    $jobs | Remove-Job -Force
}

Write-Output ''
if ($problems -eq 0) { Write-Output 'RESULT: OK'; exit 0 }
Write-Output "RESULT: 要対応 $problems 件(docs/superpowers/notes/2026-12-11-macos-port.md を参照)"
exit 1

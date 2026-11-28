#Requires -Version 5.1
# Shared helpers for the r-super-loop-powers codex helpers.
# ASCII only in this file: Windows PowerShell 5.1 reads a BOM-less .ps1 as ANSI,
# so a non-ASCII literal would silently mojibake. Scripts that must match Japanese
# (resume-packet.ps1, loop-log.ps1) are saved as UTF-8 WITH BOM instead.

Set-StrictMode -Version 1.0

# PowerShell 7 prints an uncaught error in ConciseView with ANSI colours and a cut-off
# source line; callers read a child's stderr as text (scout.ps1, design-doc.ps1), so use
# the plain 5.1 layout there too: the message first, uncoloured.
if ($PSVersionTable.PSEdition -eq 'Core') {
    $global:ErrorView = 'NormalView'
    if (Get-Variable -Name PSStyle -ErrorAction SilentlyContinue) { $PSStyle.OutputRendering = 'PlainText' }
}

function Write-Kv([string]$Key, $Value) { Write-Output ("{0}: {1}" -f $Key, $Value) }

# True on Windows (5.1 Desktop, or 7.x on Windows). $IsWindows does not exist in 5.1,
# and StrictMode 1.0 rejects reading an unset variable, so test the edition first.
function Test-IsWindowsHost {
    if ($PSVersionTable.PSEdition -ne 'Core') { return $true }
    return [bool]$IsWindows
}

# The PowerShell executable used to run child scripts. Windows keeps Windows PowerShell
# 5.1 (the supported host); elsewhere it is the pwsh running this script.
function Get-PsHostExe {
    if (Test-IsWindowsHost) {
        if ($env:SystemRoot) {
            $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            if (Test-Path -LiteralPath $exe) { return $exe }
        }
        return 'powershell'
    }
    $self = [Environment]::ProcessPath
    if ($self -and ([System.IO.Path]::GetFileNameWithoutExtension($self) -eq 'pwsh')) { return $self }
    $gc = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($gc) { return $gc.Source }
    return 'pwsh'
}

# Start-Process in Windows PowerShell 5.1 joins -ArgumentList with spaces and does
# NOT quote the elements, so any path containing a space is split. Quote here.
function ConvertTo-Arg([string]$Value) {
    if ($null -eq $Value) { return '""' }
    if ($Value -eq '') { return '""' }
    if ($Value -match '[\s"]') { return '"' + ($Value -replace '"', '\"') + '"' }
    return $Value
}

function ConvertTo-ArgLine([string[]]$Values) {
    return (($Values | ForEach-Object { ConvertTo-Arg $_ }) -join ' ')
}

# UTF-8 without BOM. Get-Content on a BOM'd file leaves U+FEFF on the first token,
# which breaks exit-code parsing.
function Write-TextFile([string]$Path, [string]$Text) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Text, $enc)
}

function Read-TextFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    # The codex worker still holds these files open. ReadAllText asks for
    # FileShare.Read and throws "being used by another process" -- a healthy run
    # then looks like a tooling failure. Open shared instead.
    $t = ''
    try {
        $stream = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
        try {
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8)
            try { $t = $reader.ReadToEnd() } finally { $reader.Dispose() }
        } finally { $stream.Dispose() }
    } catch { return '' }
    if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
    return $t
}

# Written last and via rename, so its existence is a safe "the run is over" signal.
function Write-ExitFile([string]$Path, [string]$Text) {
    $tmp = $Path + '.tmp'
    Write-TextFile $tmp $Text
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

# Start-Process -PassThru (without -Wait) hands back a Process whose ExitCode is
# unreadable later unless the handle was cached while the process was alive.
# Touch .Handle immediately after starting, or exit codes come back empty.
function Register-ProcessHandle($Process) {
    try { $null = $Process.Handle } catch { }
    return $Process
}

# Returns the exit code, or $null if it genuinely cannot be read.
function Get-ProcessExitCode($Process) {
    try { $Process.WaitForExit() } catch { }
    try {
        $code = $Process.ExitCode
        if ($null -ne $code) { return [int]$code }
    } catch { }
    return $null
}

function Test-PidAlive([int]$ProcessId) {
    if ($ProcessId -le 0) { return $false }
    try { $null = Get-Process -Id $ProcessId -ErrorAction Stop; return $true } catch { return $false }
}

# codex spawns grandchildren; /T kills the tree. Elsewhere .NET kills the tree itself.
function Stop-ProcessTree([int]$ProcessId) {
    if ($ProcessId -le 0) { return }
    if (Test-IsWindowsHost) {
        try { & taskkill.exe /PID $ProcessId /T /F 2>&1 | Out-Null } catch { }
        return
    }
    try { [System.Diagnostics.Process]::GetProcessById($ProcessId).Kill($true) } catch { }
}

# Path comparison key: '/' separators, no trailing one, and case folded on Windows only
# (Linux file systems are case-sensitive).
function Get-PathCompareKey([string]$Path) {
    $k = ([string]$Path).Replace([char]92, [char]47).TrimEnd([char]47)
    if (Test-IsWindowsHost) { $k = $k.ToLowerInvariant() }
    return $k
}

# True when $Child is $Parent or lies under it.
function Test-PathInside([string]$Child, [string]$Parent) {
    $c = Get-PathCompareKey $Child
    $p = Get-PathCompareKey $Parent
    return ($c -eq $p) -or $c.StartsWith($p + '/')
}

# The user's home: USERPROFILE on Windows, HOME elsewhere.
function Get-UserHome {
    if ($env:USERPROFILE) { return $env:USERPROFILE }
    if ($env:HOME) { return $env:HOME }
    return [Environment]::GetFolderPath('UserProfile')
}

# Build the argv prefix that actually launches codex, from a codex-env.json object.
# Two shapes are supported: an npm/mise install (node + codex.js) and a native
# codex.exe. Callers never care which.
function Get-CodexInvocation($CodexEnv) {
    if ($CodexEnv.kind -eq 'node') {
        return @{ File = $CodexEnv.node; Prefix = @($CodexEnv.js) }
    }
    return @{ File = $CodexEnv.exe; Prefix = @() }
}

function Import-CodexEnv([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "codex-env.json not found: $Path  (run codex-preflight.ps1 first)"
    }
    $obj = Read-TextFile $Path | ConvertFrom-Json
    foreach ($f in @('kind', 'version', 'skillDir')) {
        if (-not ($obj.PSObject.Properties.Name -contains $f)) {
            throw "codex-env.json is missing '$f': $Path  (re-run codex-preflight.ps1)"
        }
    }
    if ($obj.kind -eq 'node') {
        if (-not (Test-Path -LiteralPath $obj.node)) { throw "node.exe no longer exists: $($obj.node)  (re-run codex-preflight.ps1)" }
        if (-not (Test-Path -LiteralPath $obj.js))   { throw "codex.js no longer exists: $($obj.js)  (re-run codex-preflight.ps1)" }
    } else {
        if (-not (Test-Path -LiteralPath $obj.exe))  { throw "codex.exe no longer exists: $($obj.exe)  (re-run codex-preflight.ps1)" }
    }
    return $obj
}

# 'm<n>' when state.md marks a parallel child (a "- parallel-base:" line with a real value)
# and "- milestone:" starts with a digit; '' otherwise.
function Get-ParallelTag([string]$StateText) {
    $b = [regex]::Match($StateText, '(?m)^\s*-\s*parallel-base:[ \t]*([^\r\n]*)')
    if (-not $b.Success) { return '' }
    $bv = $b.Groups[1].Value.Trim()
    if (-not $bv -or $bv -eq '-') { return '' }
    $m = [regex]::Match($StateText, '(?m)^\s*-\s*milestone:[ \t]*(\d+)')
    if (-not $m.Success) { return '' }
    return 'm' + $m.Groups[1].Value
}

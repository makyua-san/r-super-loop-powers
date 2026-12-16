#Requires -Version 5.1
# Shared helpers for the r-super-loop-powers codex helpers.
# ASCII only in this file: Windows PowerShell 5.1 reads a BOM-less .ps1 as ANSI,
# so a non-ASCII literal would silently mojibake. Scripts that must match Japanese
# (resume-packet.ps1, loop-log.ps1) are saved as UTF-8 WITH BOM instead.

Set-StrictMode -Version 1.0

# PowerShell 7 (macOS/Linux): plain, untruncated error text when a child's stderr is
# captured and relayed (ConciseView adds ANSI colour and cuts long messages with '...').
if ($PSVersionTable.PSVersion.Major -ge 7) { $global:ErrorView = 'NormalView'; $PSStyle.OutputRendering = 'PlainText' }

function Write-Kv([string]$Key, $Value) { Write-Output ("{0}: {1}" -f $Key, $Value) }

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

# JSON text -> objects, with date-looking strings kept as strings on every PowerShell.
# PowerShell 7 (macOS) turns ISO-8601 strings into DateTime; 5.1 does not. The records are
# checked as text ('at' must be a string) and sorted by [string]$_.at (which would drop the
# sub-seconds), so read every JSON file of the harness through this, not ConvertFrom-Json.
# 7.5+: -DateKind String keeps the original text. 7.0-7.4: the DateTime values are written
# back as round-trip ('o') strings (the same instant; the offset may differ).
# A JSON array comes back as one array (as 5.1's ConvertFrom-Json does), also on 7.
function ConvertFrom-JsonText {
    param([Parameter(ValueFromPipeline = $true)][AllowNull()][AllowEmptyString()][string]$InputObject)
    begin { $parts = New-Object System.Collections.Generic.List[string] }
    process { $parts.Add($InputObject) }
    end {
        $text = $parts -join "`n"
        if ($PSVersionTable.PSVersion.Major -lt 7) { $o = $text | ConvertFrom-Json }
        elseif ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $o = $text | ConvertFrom-Json -NoEnumerate -DateKind String }
        else { $o = ConvertTo-JsonDateText ($text | ConvertFrom-Json -NoEnumerate) }
        if ($o -is [array]) { return , $o }
        return $o
    }
}

function ConvertTo-JsonDateText($Value) {
    if ($Value -is [datetime]) { return $Value.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture) }
    if ($Value -is [array]) {
        for ($i = 0; $i -lt $Value.Count; $i++) { $Value[$i] = ConvertTo-JsonDateText $Value[$i] }
        return , $Value
    }
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        foreach ($p in @($Value.PSObject.Properties)) { $p.Value = ConvertTo-JsonDateText $p.Value }
    }
    return $Value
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

# codex spawns grandchildren; /T kills the tree.
function Stop-ProcessTree([int]$ProcessId) {
    if ($ProcessId -le 0) { return }
    if ([System.Environment]::OSVersion.Platform -ne 'Win32NT') {
        # macOS/Linux: .NET kills the whole tree (children found by parent pid).
        try { [System.Diagnostics.Process]::GetProcessById($ProcessId).Kill($true) } catch { }
        return
    }
    try { & taskkill.exe /PID $ProcessId /T /F 2>&1 | Out-Null } catch { }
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
    $obj = Read-TextFile $Path | ConvertFrom-JsonText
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

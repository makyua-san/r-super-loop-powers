#Requires -Version 5.1
<#
  best-of-n.ps1 -- compare several candidate outputs (variants) that differ in model and/or instruction.
  Used only for choices that are hard to score. The script never decides which variant is better: -Select records
  the human choice, and it needs a hearing-log round that holds the human answer.
    -Init     -Variants '<name>=<model>|<instruction difference>', ...   (2 or more; run it inside PowerShell:
              & best-of-n.ps1 -GoalDir ... -Id ... -Init -Variants @('A=m1|i1','B=m2|i2'))
              creates hearing/bon-<id>/manifest.json and one folder per variant. Refuses to overwrite an existing id.
              Afterwards Opus fills manifest.common (requirement / facts / prompt) and each variant's purpose and
              unverified, then has each variant generate into its own folder only.
    -Collect  records the file fingerprints and the finish time of every variant (INCOMPLETE when a folder is empty
              or a required manifest field is still empty).
    -Compare  writes hearing/bon-<id>/compare.html (variants side by side at the same width; local viewing only).
    -Select <name> -Ref '<hearing-log round>'   records the choice; losers stay in the manifest and in the page.
  stdout is KEY: value lines (STATUS: OK | INCOMPLETE | REFUSED | FAILED; exit 0 only for OK). ASCII only.
  Never calls a model, never publishes or sends anything.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GoalDir,
    [Parameter(Mandatory = $true)][string]$Id,
    [switch]$Init,
    [switch]$Collect,
    [switch]$Compare,
    [string]$Select,
    [string]$Ref = '',
    [string[]]$Variants = @()
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
. (Join-Path $PSScriptRoot 'codex-common.ps1')
. (Join-Path $PSScriptRoot 'eval-common.ps1')

function Stop-Bon([string]$Status, [string]$Reason, [string]$Next = '') {
    Write-Kv 'STATUS' $Status
    Write-Kv 'REASON' $Reason
    if ($Next) { Write-Kv 'NEXT' $Next }
    exit 1
}

function Get-BonNow { return (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }

# A name usable as a folder name on every platform: letters, digits, '-' and '_' (starts with a letter or digit).
function Test-BonSafeName([string]$Name) {
    if (-not $Name) { return $false }
    if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,39}$') { return $false }
    if ($Name -match '^(?i:con|prn|aux|nul|com[0-9]|lpt[0-9])$') { return $false }
    return $true
}

function Set-BonProp($Obj, [string]$Name, $Value) {
    if ($null -ne $Obj.PSObject.Properties[$Name]) { $Obj.$Name = $Value }
    else { Add-Member -InputObject $Obj -MemberType NoteProperty -Name $Name -Value $Value }
}

function Get-BonText($Obj, [string]$Name) {
    $v = Get-EvalProp $Obj $Name
    if ($null -eq $v) { return '' }
    return ([string]$v)
}

function Write-BonJson([string]$Path, $Obj) {
    $json = ($Obj | ConvertTo-Json -Depth 8) -replace "`r`n", "`n"
    Write-TextFile $Path ($json + "`n")
}

# Files under a variant folder: @{ path (relative, '/'); sha256 }, ordered by path.
function Get-BonFiles([string]$Dir) {
    $res = New-Object System.Collections.Generic.List[object]
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return @() }
    $base = (Resolve-Path -LiteralPath $Dir).Path.TrimEnd('\', '/')
    $items = @(Get-ChildItem -LiteralPath $Dir -File -Recurse -Force)
    $rows = @()
    foreach ($f in $items) {
        $rel = $f.FullName.Substring($base.Length).TrimStart('\', '/') -replace '\\', '/'
        $rows += [pscustomobject]@{ path = $rel; sha256 = (Get-FileHashHex $f.FullName) }
    }
    $keys = [string[]]@($rows | ForEach-Object { $_.path })
    [Array]::Sort($keys, [System.StringComparer]::Ordinal)
    foreach ($k in $keys) { $res.Add(@($rows | Where-Object { $_.path -ceq $k })[0]) }
    return @($res.ToArray())
}

function Test-BonSameFiles($A, $B) {
    $a = @($A | Where-Object { $null -ne $_ })
    $b = @($B | Where-Object { $null -ne $_ })
    if ($a.Count -ne $b.Count) { return $false }
    for ($i = 0; $i -lt $a.Count; $i++) {
        if ([string]$a[$i].path -cne [string]$b[$i].path -or [string]$a[$i].sha256 -ne [string]$b[$i].sha256) { return $false }
    }
    return $true
}

function Read-BonManifest([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { Stop-Bon 'FAILED' "manifest.json not found: $Path" 'run -Init first' }
    $o = $null
    try { $o = (Read-TextFile $Path) | ConvertFrom-JsonText } catch { $o = $null }
    if ($null -eq $o -or $o -isnot [System.Management.Automation.PSCustomObject] -or $null -eq $o.PSObject.Properties['variants']) {
        Stop-Bon 'FAILED' 'manifest.json is damaged (not a Best of N manifest)' 'fix manifest.json or start over with a new -Id'
    }
    return $o
}

# Problems that stop -Compare and -Select: not collected, or a variant folder changed after the collection.
function Get-BonCollectProblems($Manifest, [string]$BonDir) {
    $p = @()
    $vs = @($Manifest.variants | Where-Object { $null -ne $_ })
    if ((Get-BonText $Manifest 'collectedAt') -eq '') { return @('not collected yet') }
    foreach ($v in $vs) {
        $files = @((Get-EvalProp $v 'files') | Where-Object { $null -ne $_ })
        if ($files.Count -eq 0) { $p += "variant '$($v.name)' has no collected files"; continue }
        $now = Get-BonFiles (Join-Path $BonDir ([string]$v.dir))
        if (-not (Test-BonSameFiles $files $now)) { $p += "variant '$($v.name)' changed after the collection" }
    }
    return $p
}

function ConvertTo-BonHtml([string]$Text) { return [System.Net.WebUtility]::HtmlEncode($Text) }

function ConvertTo-BonUrl([string]$RelPath) {
    return (($RelPath -split '/' | ForEach-Object { [System.Uri]::EscapeDataString($_) }) -join '/')
}

function New-BonCompare($Manifest, [string]$BonDir) {
    $L = @{
        model = ConvertFrom-EvalCodePoints @(0x30E2, 0x30C7, 0x30EB)
        instruction = ConvertFrom-EvalCodePoints @(0x6307, 0x793A, 0x306E, 0x9055, 0x3044)
        purpose = ConvertFrom-EvalCodePoints @(0x5411, 0x304F, 0x7528, 0x9014)
        unverified = ConvertFrom-EvalCodePoints @(0x672A, 0x691C, 0x8A3C, 0x306E, 0x70B9)
        chosen = ConvertFrom-EvalCodePoints @(0x9078, 0x629E, 0x6E08, 0x307F)
        notChosen = ConvertFrom-EvalCodePoints @(0x4E0D, 0x63A1, 0x7528)
        common = ConvertFrom-EvalCodePoints @(0x5171, 0x901A, 0x306E, 0x8981, 0x4EF6)
        local = ConvertFrom-EvalCodePoints @(0x624B, 0x5143, 0x3067, 0x898B, 0x305B, 0x308B, 0x3060, 0x3051, 0x3002, 0x516C, 0x958B, 0x30FB, 0x9001, 0x4FE1, 0x3057, 0x306A, 0x3044)
    }
    $vs = @($Manifest.variants | Where-Object { $null -ne $_ })
    $selected = Get-BonText $Manifest 'selected'
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('<!DOCTYPE html>')
    [void]$sb.AppendLine('<html lang="ja"><head><meta charset="utf-8">')
    [void]$sb.AppendLine('<title>Best of N ' + (ConvertTo-BonHtml (Get-BonText $Manifest 'id')) + '</title>')
    [void]$sb.AppendLine('<style>body{font-family:sans-serif;margin:12px}.row{display:flex;gap:12px;align-items:flex-start}.col{flex:1 1 0;min-width:0;border:1px solid #888;padding:8px;box-sizing:border-box}.col h2{margin:0 0 6px 0;font-size:1.1em}.col dl{margin:0 0 8px 0}.col dt{font-weight:bold;margin-top:4px}.col dd{margin:0;white-space:pre-wrap;overflow-wrap:anywhere}iframe{width:100%;height:560px;border:1px solid #ccc}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#f6f6f6;padding:6px;margin:4px 0}.tag{font-weight:bold}.files{font-size:.85em;color:#444}</style>')
    [void]$sb.AppendLine('</head><body>')
    [void]$sb.AppendLine('<h1>Best of N: ' + (ConvertTo-BonHtml (Get-BonText $Manifest 'id')) + '</h1>')
    [void]$sb.AppendLine('<p>' + (ConvertTo-BonHtml $L.local) + '</p>')
    $common = Get-EvalProp $Manifest 'common'
    [void]$sb.AppendLine('<h3>' + (ConvertTo-BonHtml $L.common) + '</h3><pre>' + (ConvertTo-BonHtml (Get-BonText $common 'requirement')) + '</pre>')
    [void]$sb.AppendLine('<div class="row">')
    foreach ($v in $vs) {
        $name = [string]$v.name
        $tag = ''
        if ($selected) { if ($selected -ceq $name) { $tag = $L.chosen } else { $tag = $L.notChosen } }
        [void]$sb.AppendLine('<div class="col">')
        $h = '<h2>' + (ConvertTo-BonHtml $name)
        if ($tag) { $h += ' <span class="tag">[' + (ConvertTo-BonHtml $tag) + ']</span>' }
        [void]$sb.AppendLine($h + '</h2>')
        [void]$sb.AppendLine('<dl>')
        [void]$sb.AppendLine('<dt>' + (ConvertTo-BonHtml $L.model) + '</dt><dd>' + (ConvertTo-BonHtml (Get-BonText $v 'model')) + '</dd>')
        [void]$sb.AppendLine('<dt>' + (ConvertTo-BonHtml $L.instruction) + '</dt><dd>' + (ConvertTo-BonHtml (Get-BonText $v 'instruction')) + '</dd>')
        [void]$sb.AppendLine('<dt>' + (ConvertTo-BonHtml $L.purpose) + '</dt><dd>' + (ConvertTo-BonHtml (Get-BonText $v 'purpose')) + '</dd>')
        [void]$sb.AppendLine('<dt>' + (ConvertTo-BonHtml $L.unverified) + '</dt><dd>' + (ConvertTo-BonHtml (Get-BonText $v 'unverified')) + '</dd>')
        [void]$sb.AppendLine('</dl>')
        $files = @((Get-EvalProp $v 'files') | Where-Object { $null -ne $_ })
        $dir = [string]$v.dir
        $htmls = @($files | Where-Object { ([string]$_.path) -match '\.html?$' })
        $mds = @($files | Where-Object { ([string]$_.path) -match '\.md$' })
        $main = $null
        foreach ($x in $htmls) { if (([string]$x.path) -ceq 'index.html') { $main = $x } }
        if ($null -eq $main -and $htmls.Count -gt 0) { $main = $htmls[0] }
        if ($null -ne $main) {
            $src = ConvertTo-BonUrl ($dir + '/' + [string]$main.path)
            [void]$sb.AppendLine('<iframe sandbox="allow-scripts" src="' + (ConvertTo-BonHtml $src) + '" title="' + (ConvertTo-BonHtml $name) + '"></iframe>')
        }
        foreach ($x in $mds) {
            $full = Join-Path (Join-Path $BonDir $dir) (([string]$x.path) -replace '/', '\')
            $txt = Read-TextFile $full
            [void]$sb.AppendLine('<div class="files">' + (ConvertTo-BonHtml ([string]$x.path)) + '</div><pre>' + (ConvertTo-BonHtml $txt) + '</pre>')
        }
        $names = @($files | ForEach-Object { [string]$_.path })
        [void]$sb.AppendLine('<div class="files">' + (ConvertTo-BonHtml ($names -join ', ')) + '</div>')
        [void]$sb.AppendLine('</div>')
    }
    [void]$sb.AppendLine('</div></body></html>')
    $out = Join-Path $BonDir 'compare.html'
    Write-TextFile $out (($sb.ToString()) -replace "`r`n", "`n")
    return $out
}

# --- arguments -------------------------------------------------------------------------------------------
$modes = @()
if ($Init) { $modes += 'Init' }
if ($Collect) { $modes += 'Collect' }
if ($Compare) { $modes += 'Compare' }
if ($PSBoundParameters.ContainsKey('Select')) { $modes += 'Select' }
if ($modes.Count -ne 1) { Stop-Bon 'FAILED' 'give exactly one of -Init, -Collect, -Compare, -Select <name>' }

if (-not (Test-Path -LiteralPath $GoalDir -PathType Container)) { Stop-Bon 'FAILED' "GoalDir does not exist: $GoalDir" }
$GoalDir = (Resolve-Path -LiteralPath $GoalDir).Path
if (-not (Test-BonSafeName $Id)) { Stop-Bon 'FAILED' "invalid -Id '$Id' (letters, digits, '-' and '_' only; up to 40 characters)" }
$bonDir = Join-Path (Join-Path $GoalDir 'hearing') ('bon-' + $Id)
$manifestPath = Join-Path $bonDir 'manifest.json'

# --- Init ------------------------------------------------------------------------------------------------
if ($modes[0] -eq 'Init') {
    $list = @($Variants | Where-Object { $null -ne $_ -and ([string]$_).Trim() -ne '' })
    if ($list.Count -lt 2) { Stop-Bon 'FAILED' "Best of N needs 2 or more variants (got $($list.Count))" "pass -Variants @('A=<model>|<instruction>','B=<model>|<instruction>')" }
    $parsed = @()
    $names = @{}
    $conds = @{}
    foreach ($s in $list) {
        $eq = ([string]$s).IndexOf('=')
        if ($eq -lt 1) { Stop-Bon 'FAILED' "variant '$s' is not '<name>=<model>|<instruction>'" }
        $name = ([string]$s).Substring(0, $eq).Trim()
        $rest = ([string]$s).Substring($eq + 1)
        $bar = $rest.IndexOf('|')
        if ($bar -lt 0) { Stop-Bon 'FAILED' "variant '$name' has no '|' between the model and the instruction difference" }
        $model = $rest.Substring(0, $bar).Trim()
        $instr = $rest.Substring($bar + 1).Trim()
        if (-not (Test-BonSafeName $name)) { Stop-Bon 'FAILED' "unsafe variant name '$name' (letters, digits, '-' and '_' only)" }
        if ($names.ContainsKey($name.ToLowerInvariant())) { Stop-Bon 'FAILED' "duplicate variant name '$name' (names are compared without case)" }
        $names[$name.ToLowerInvariant()] = $true
        if (-not $model) { Stop-Bon 'FAILED' "variant '$name' has no model" }
        if (-not $instr) { Stop-Bon 'FAILED' "variant '$name' has no instruction difference" }
        $ck = $model.ToLowerInvariant() + "`n" + $instr
        if ($conds.ContainsKey($ck)) { Stop-Bon 'FAILED' "variants '$($conds[$ck])' and '$name' have the same model and the same instruction: they must differ in at least one" }
        $conds[$ck] = $name
        $parsed += [pscustomobject]@{ name = $name; model = $model; instruction = $instr }
    }
    if ((Test-Path -LiteralPath $bonDir) -or (Test-Path -LiteralPath $manifestPath)) {
        Stop-Bon 'REFUSED' "Best of N id '$Id' already exists: $bonDir (an existing id is never overwritten)" 'use a new -Id'
    }
    New-Item -ItemType Directory -Path $bonDir -Force | Out-Null
    $vobjs = @()
    foreach ($p in $parsed) {
        New-Item -ItemType Directory -Path (Join-Path $bonDir $p.name) -Force | Out-Null
        $vobjs += [ordered]@{
            name = $p.name; model = $p.model; instruction = $p.instruction
            purpose = ''; unverified = ''; dir = $p.name
            startedAt = ''; finishedAt = ''; finishedAtAuto = ''; files = @()
        }
    }
    $m = [ordered]@{
        id = $Id; createdAt = (Get-BonNow)
        common = [ordered]@{ requirement = ''; facts = ''; prompt = '' }
        variants = $vobjs
        collectedAt = ''; selected = ''; selectedRef = ''; selectedAt = ''; usage = [ordered]@{}
    }
    Write-BonJson $manifestPath $m
    Write-Kv 'DIR' $bonDir
    Write-Kv 'MANIFEST' $manifestPath
    Write-Kv 'VARIANTS' (($parsed | ForEach-Object { $_.name }) -join ',')
    Write-Kv 'NEXT' 'fill manifest.json: common.requirement / facts / prompt and each variant purpose / unverified; then generate each variant into its own folder only (write startedAt / finishedAt around the generation; usage only when it was measured), then -Collect'
    Write-Kv 'STATUS' 'OK'
    exit 0
}

$m = Read-BonManifest $manifestPath

# --- Collect ---------------------------------------------------------------------------------------------
if ($modes[0] -eq 'Collect') {
    $problems = @()
    $common = Get-EvalProp $m 'common'
    foreach ($k in @('requirement', 'facts', 'prompt')) {
        if ((Get-BonText $common $k).Trim() -eq '') { $problems += "common.${k} is empty (write it into manifest.json before generating)" }
    }
    $vs = @($m.variants | Where-Object { $null -ne $_ })
    $found = @{}
    foreach ($v in $vs) {
        $n = [string]$v.name
        foreach ($k in @('purpose', 'unverified')) {
            if ((Get-BonText $v $k).Trim() -eq '') { $problems += "variant '$n': $k is empty" }
        }
        $dir = Join-Path $bonDir ([string]$v.dir)
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { $problems += "variant '$n': folder not found"; continue }
        $files = @(Get-BonFiles $dir)
        if ($files.Count -eq 0) { $problems += "variant '$n': folder is empty (nothing was generated)"; continue }
        $found[$n] = $files
    }
    if ($problems.Count -gt 0) {
        foreach ($x in $problems) { Write-Kv 'MISSING' $x }
        Write-Kv 'DIR' $bonDir
        Write-Kv 'STATUS' 'INCOMPLETE'
        Write-Kv 'REASON' "$($problems.Count) problem(s); nothing was recorded"
        Write-Kv 'NEXT' 'fix the items above, then run -Collect again'
        exit 1
    }
    $changedAfterSelect = $false
    foreach ($v in $vs) {
        $n = [string]$v.name
        $old = @((Get-EvalProp $v 'files') | Where-Object { $null -ne $_ })
        if ((Get-BonText $m 'selected') -ne '' -and -not (Test-BonSameFiles $old $found[$n])) { $changedAfterSelect = $true }
        Set-BonProp $v 'files' @($found[$n])
        $fin = Get-BonText $v 'finishedAt'
        $auto = Get-BonText $v 'finishedAtAuto'
        if ($fin -eq '' -or $fin -eq $auto) {
            $t = Get-BonNow
            Set-BonProp $v 'finishedAt' $t
            Set-BonProp $v 'finishedAtAuto' $t
            Write-Kv 'NOTE' "variant '$n': finishedAt was filled with the collection time (the real end time was not recorded)"
        }
    }
    Set-BonProp $m 'collectedAt' (Get-BonNow)
    if ($changedAfterSelect) {
        Set-BonProp $m 'selected' ''
        Set-BonProp $m 'selectedRef' ''
        Set-BonProp $m 'selectedAt' ''
        Write-Kv 'NOTE' 'a variant changed after the selection: the selection was cleared; run -Compare, show the page again and -Select again'
    }
    Write-BonJson $manifestPath $m
    Write-Kv 'DIR' $bonDir
    Write-Kv 'MANIFEST' $manifestPath
    foreach ($v in $vs) { Write-Kv 'COLLECTED' ("{0} files={1}" -f $v.name, @($v.files).Count) }
    Write-Kv 'NEXT' 'run -Compare to build compare.html'
    Write-Kv 'STATUS' 'OK'
    exit 0
}

# --- Compare / Select need a clean collection ----------------------------------------------------------------
$cp = @(Get-BonCollectProblems $m $bonDir)
if ($cp.Count -gt 0) {
    foreach ($x in $cp) { Write-Kv 'PROBLEM' $x }
    Write-Kv 'DIR' $bonDir
    Write-Kv 'STATUS' 'REFUSED'
    Write-Kv 'REASON' 'the variants are not collected, or changed after the collection'
    Write-Kv 'NEXT' 'run -Collect again (and confirm again if a selection was made)'
    exit 1
}

if ($modes[0] -eq 'Compare') {
    $out = New-BonCompare $m $bonDir
    Write-Kv 'DIR' $bonDir
    Write-Kv 'COMPARE' $out
    Write-Kv 'NEXT' 'show compare.html to the human on this machine only (do not publish or send it); record the answer in hearing-log.md as a new round, then -Select'
    Write-Kv 'STATUS' 'OK'
    exit 0
}

# --- Select ----------------------------------------------------------------------------------------------
$sel = ([string]$Select).Trim()
$vnames = @($m.variants | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.name })
if (-not $sel -or $vnames -cnotcontains $sel) { Stop-Bon 'REFUSED' "no variant named '$sel' (variants: $($vnames -join ', '))" }
if (-not $Ref.Trim()) { Stop-Bon 'REFUSED' '-Ref is required: the hearing-log round that holds the human answer' }
if (-not (Test-EvalHearingRound $GoalDir $Ref)) {
    Stop-Bon 'REFUSED' "no round heading in hearing-log.md matches -Ref '$Ref'" 'record the human answer in hearing-log.md as a new round first, then pass that round (for example the round heading text with its number)'
}
Set-BonProp $m 'selected' $sel
Set-BonProp $m 'selectedRef' $Ref.Trim()
Set-BonProp $m 'selectedAt' (Get-BonNow)
Write-BonJson $manifestPath $m
$out = New-BonCompare $m $bonDir
Write-Kv 'DIR' $bonDir
Write-Kv 'SELECTED' $sel
Write-Kv 'COMPARE' $out
Write-Kv 'NEXT' 'also ask the human whether the differences were enough to choose, and record the answer'
Write-Kv 'STATUS' 'OK'
exit 0

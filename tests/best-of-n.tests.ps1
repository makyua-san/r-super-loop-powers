#Requires -Version 5.1
# Tests for bin/best-of-n.ps1 (Best of N: init / collect / compare / select). No model is ever called:
# the "generated" files are written by this test.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script = Join-Path $root 'skills\r-super-loop-powers\bin\best-of-n.ps1'
$script:failures = 0
$utf8 = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
function Check([string]$Name, [bool]$Cond, [string]$Detail) {
    if ($Cond) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name`n$Detail"; $script:failures++ }
}
function W([string]$Path, [string]$Text) {
    $d = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, $utf8)
}
function Get-RoundWord { return (-join ([char[]]@(0x30E9, 0x30A6, 0x30F3, 0x30C9))) }

$t = Join-Path ([IO.Path]::GetTempPath()) ('bon-' + [guid]::NewGuid().ToString('N'))
$goal = Join-Path $t 'docs\r-super-loop-powers\g1'
W (Join-Path $goal 'state.md') "# state - g1`n- phase: milestone-implementation`n"

# Runs the script in a child PowerShell so that -Variants is a real array and exit codes are seen.
function Invoke-Bon([string]$Id, [string[]]$Mode, [string[]]$Variants, [string]$GoalDir = $goal) {
    $arr = ''
    if ($Variants) { $arr = ' -Variants @(' + (($Variants | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ',') + ')' }
    $cmd = "& '$script' -GoalDir '$GoalDir' -Id '$Id' $($Mode -join ' ')$arr; exit `$LASTEXITCODE"
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $cmd 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
function Get-Kv([string]$Out, [string]$Key) {
    $m = [regex]::Match($Out, '(?m)^' + $Key + ': (.*?)\r?$')
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}
function Test-Status($R, [string]$Status) { return (($R.Out -match "(?m)^STATUS: $Status\r?`$") -and (($R.Code -eq 0) -eq ($Status -eq 'OK'))) }
function Read-Manifest([string]$Id) { return ([IO.File]::ReadAllText((Join-Path $goal "hearing\bon-$Id\manifest.json"), $utf8) | ConvertFrom-Json) }
function Save-Manifest([string]$Id, $M) { [IO.File]::WriteAllText((Join-Path $goal "hearing\bon-$Id\manifest.json"), ($M | ConvertTo-Json -Depth 8), $utf8) }
# Fill the fields Opus fills after -Init (common + purpose / unverified).
function Fill-Manifest([string]$Id) {
    $m = Read-Manifest $Id
    $m.common.requirement = 'show the CP1 result'
    $m.common.facts = '3 of 3 checks passed'
    $m.common.prompt = 'make a review request'
    foreach ($v in $m.variants) { $v.purpose = "for $($v.name)"; $v.unverified = "unknown $($v.name)" }
    Save-Manifest $Id $m
}
$vA = 'A=haiku|table-centered'
$vB = 'B=sonnet|action-centered'

# --- init ------------------------------------------------------------------------------
$r = Invoke-Bon 'one' @('-Init') @($vA)
Check 'init-needs-two' ((Test-Status $r 'FAILED') -and -not (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-one'))) $r.Out

$r = Invoke-Bon 'cp2' @('-Init') @($vA, $vB)
Check 'init-ok' ((Test-Status $r 'OK') -and (Get-Kv $r.Out 'DIR') -like '*bon-cp2') $r.Out
$m = Read-Manifest 'cp2'
Check 'init-records-model-and-instruction' ($m.id -eq 'cp2' -and @($m.variants).Count -eq 2 -and $m.variants[0].name -eq 'A' -and $m.variants[0].model -eq 'haiku' -and $m.variants[0].instruction -eq 'table-centered' -and $m.variants[1].model -eq 'sonnet' -and $m.variants[1].instruction -eq 'action-centered' -and $m.selected -eq '') ($m | ConvertTo-Json -Depth 6)
Check 'init-makes-folders' ((Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-cp2\A') -PathType Container) -and (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-cp2\B') -PathType Container)) $r.Out
Check 'init-manifest-has-common-and-slots' ($null -ne $m.common -and $null -ne $m.common.requirement -and $null -ne $m.common.facts -and $null -ne $m.common.prompt -and $null -ne $m.variants[0].purpose -and $null -ne $m.variants[0].unverified -and $null -ne $m.usage) ''

# an existing id is never overwritten
W (Join-Path $goal 'hearing\bon-cp2\A\keep.txt') 'keep me'
$before = [IO.File]::ReadAllText((Join-Path $goal 'hearing\bon-cp2\manifest.json'), $utf8)
$r = Invoke-Bon 'cp2' @('-Init') @('X=m|i', 'Y=n|j')
Check 'init-refuses-existing-id' ((Test-Status $r 'REFUSED') -and ([IO.File]::ReadAllText((Join-Path $goal 'hearing\bon-cp2\manifest.json'), $utf8) -eq $before) -and (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-cp2\A\keep.txt'))) $r.Out

# identical conditions, duplicate / unsafe names
$r = Invoke-Bon 'same' @('-Init') @('A=haiku|same text', 'B=HAIKU|same text')
Check 'init-rejects-same-conditions' ((Test-Status $r 'FAILED') -and -not (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-same'))) $r.Out
$r = Invoke-Bon 'modelonly' @('-Init') @('A=haiku|same text', 'B=sonnet|same text')
Check 'init-model-only-difference-ok' (Test-Status $r 'OK') $r.Out
$r = Invoke-Bon 'instronly' @('-Init') @('A=haiku|one', 'B=haiku|two')
Check 'init-instruction-only-difference-ok' (Test-Status $r 'OK') $r.Out
$r = Invoke-Bon 'dup' @('-Init') @('A=m1|i1', 'a=m2|i2')
Check 'init-rejects-duplicate-names' ((Test-Status $r 'FAILED') -and $r.Out -match 'duplicate') $r.Out
foreach ($bad in @('..\x', 'a/b', 'a b', '.hidden', 'nul', 'x:y')) {
    $r = Invoke-Bon 'unsafe' @('-Init') @("$bad=m1|i1", 'B=m2|i2')
    Check "init-rejects-unsafe-name-$($bad -replace '[^A-Za-z0-9]', '_')" ((Test-Status $r 'FAILED') -and -not (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-unsafe'))) $r.Out
}
$r = Invoke-Bon '..\evil' @('-Init') @($vA, $vB)
Check 'init-rejects-unsafe-id' ((Test-Status $r 'FAILED') -and -not (Test-Path -LiteralPath (Join-Path $goal 'evil'))) $r.Out
# only the first '=' and the first '|' split
$r = Invoke-Bon 'split' @('-Init') @('A=m=1|use a|b here', 'B=m2|x')
$ms = Read-Manifest 'split'
Check 'init-splits-first-equals-and-first-bar' ((Test-Status $r 'OK') -and $ms.variants[0].model -eq 'm=1' -and $ms.variants[0].instruction -eq 'use a|b here') $r.Out

# --- collect ---------------------------------------------------------------------------
# empty folders, empty manifest slots
$r = Invoke-Bon 'cp2' @('-Collect')
Check 'collect-empty-incomplete' ((Test-Status $r 'INCOMPLETE') -and $r.Out -match "folder is empty" -and ((Read-Manifest 'cp2').collectedAt -eq '')) $r.Out
Check 'collect-needs-common-and-slots' ($r.Out -match '(?m)^MISSING: common\.requirement' -and $r.Out -match "variant 'A': purpose" -and $r.Out -match "variant 'B': unverified") $r.Out
Fill-Manifest 'cp2'
$r = Invoke-Bon 'cp2' @('-Collect')
Check 'collect-empty-folder-still-incomplete-after-fill' ((Test-Status $r 'INCOMPLETE') -and $r.Out -match "variant 'B': folder is empty" -and $r.Out -notmatch 'purpose is empty') $r.Out
# one variant empty, one filled: nothing is recorded
W (Join-Path $goal 'hearing\bon-cp2\A\index.html') '<html><body><h1>A table</h1><script>if (1 < 2 && 3 > 2) {}</script></body></html>'
$r = Invoke-Bon 'cp2' @('-Collect')
Check 'collect-partial-records-nothing' ((Test-Status $r 'INCOMPLETE') -and (@((Read-Manifest 'cp2').variants[0].files).Count -eq 0)) $r.Out
# a Markdown variant whose text has HTML special characters
W (Join-Path $goal 'hearing\bon-cp2\B\report.md') "# B <b>bold</b> & `"quotes`"`n`n| a | b |`n"
$r = Invoke-Bon 'cp2' @('-Collect')
$m = Read-Manifest 'cp2'
$shaA = (Get-FileHash -LiteralPath (Join-Path $goal 'hearing\bon-cp2\A\index.html') -Algorithm SHA256).Hash.ToLower()
Check 'collect-fingerprints' ((Test-Status $r 'OK') -and @($m.variants[0].files).Count -eq 2 -and $m.variants[0].files[0].path -eq 'index.html' -and $m.variants[0].files[1].path -eq 'keep.txt' -and $m.variants[0].files[0].sha256 -eq $shaA -and $m.variants[1].files[0].path -eq 'report.md' -and $m.variants[1].files[0].sha256.Length -eq 64 -and $m.variants[0].finishedAt -ne '' -and $m.variants[1].finishedAt -ne '' -and $m.collectedAt -ne '') ($r.Out + ($m | ConvertTo-Json -Depth 6))
Check 'collect-notes-substituted-finish-time' ($r.Out -match '(?m)^NOTE: variant ''A'': finishedAt was filled with the collection time') $r.Out
# a finish time that Opus wrote is kept
$m = Read-Manifest 'cp2'
$m.variants[0].finishedAt = '2026-12-12 15:00:00'; $m.variants[0].startedAt = '2026-12-12 14:58:00'
Save-Manifest 'cp2' $m
$r = Invoke-Bon 'cp2' @('-Collect')
$m = Read-Manifest 'cp2'
Check 'collect-keeps-recorded-times' ((Test-Status $r 'OK') -and $m.variants[0].finishedAt -eq '2026-12-12 15:00:00' -and $m.variants[0].startedAt -eq '2026-12-12 14:58:00') $r.Out

# --- compare ---------------------------------------------------------------------------
$r = Invoke-Bon 'modelonly' @('-Compare')
Check 'compare-refuses-uncollected' ((Test-Status $r 'REFUSED') -and -not (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-modelonly\compare.html'))) $r.Out
$r = Invoke-Bon 'cp2' @('-Compare')
$cmp = Join-Path $goal 'hearing\bon-cp2\compare.html'
$html = ''
if (Test-Path -LiteralPath $cmp) { $html = [IO.File]::ReadAllText($cmp, $utf8) }
Check 'compare-html-lists-differences' ((Test-Status $r 'OK') -and $html.Contains('haiku') -and $html.Contains('sonnet') -and $html.Contains('table-centered') -and $html.Contains('action-centered') -and $html.Contains('for A') -and $html.Contains('unknown B')) $r.Out
Check 'compare-same-width-columns' (([regex]::Matches($html, 'class="col"').Count -eq 2) -and $html.Contains('flex:1 1 0')) $html
Check 'compare-html-variant-is-relative-iframe' ($html -match '<iframe sandbox="allow-scripts" src="A/index\.html"') $html
Check 'compare-markdown-variant-is-escaped-pre' ($html.Contains('&lt;b&gt;bold&lt;/b&gt; &amp; &quot;quotes&quot;') -and -not $html.Contains('<b>bold</b>')) $html
Check 'compare-not-a-judgement' (-not ($html -match 'recommend')) $html
# special characters in manifest text are escaped too
$m = Read-Manifest 'cp2'
$m.variants[0].unverified = '<script>alert(1)</script> & more'
Save-Manifest 'cp2' $m
$r = Invoke-Bon 'cp2' @('-Compare')
$html = [IO.File]::ReadAllText($cmp, $utf8)
Check 'compare-escapes-manifest-text' ($html.Contains('&lt;script&gt;alert(1)&lt;/script&gt; &amp; more') -and -not $html.Contains('<script>alert(1)')) $html

# --- select ----------------------------------------------------------------------------
$r = Invoke-Bon 'modelonly' @('-Select', 'A', '-Ref', "'round 1'")
Check 'select-refuses-uncollected' ((Test-Status $r 'REFUSED') -and (Read-Manifest 'modelonly').selected -eq '') $r.Out
$r = Invoke-Bon 'cp2' @('-Select', 'A', '-Ref', "'round 1'")
Check 'select-refuses-without-hearing-log-round' ((Test-Status $r 'REFUSED') -and (Read-Manifest 'cp2').selected -eq '') $r.Out
W (Join-Path $goal 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 1 - first`n`n- x`n"
$r = Invoke-Bon 'cp2' @('-Select', 'A', '-Ref', "'round 2'")
Check 'select-refuses-missing-round' ((Test-Status $r 'REFUSED') -and (Read-Manifest 'cp2').selected -eq '') $r.Out
$r = Invoke-Bon 'cp2' @('-Select', 'A')
Check 'select-needs-ref' ((Test-Status $r 'REFUSED') -and (Read-Manifest 'cp2').selected -eq '') $r.Out
W (Join-Path $goal 'hearing-log.md') "# Hearing Log`n`n## $(Get-RoundWord) 1 - first`n`n- x`n`n## $(Get-RoundWord) 2 - CP2 selection`n`n- y`n"
$r = Invoke-Bon 'cp2' @('-Select', 'Z', '-Ref', "'round 2'")
Check 'select-unknown-name' ((Test-Status $r 'REFUSED') -and (Read-Manifest 'cp2').selected -eq '') $r.Out
$r = Invoke-Bon 'cp2' @('-Select', 'B', '-Ref', "'round 2'")
$m = Read-Manifest 'cp2'
$html = [IO.File]::ReadAllText($cmp, $utf8)
Check 'select-keeps-losers' ((Test-Status $r 'OK') -and $m.selected -eq 'B' -and $m.selectedRef -eq 'round 2' -and @($m.variants).Count -eq 2 -and $m.variants[0].name -eq 'A' -and @($m.variants[0].files).Count -eq 2 -and (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-cp2\A\index.html')) -and $html.Contains('src="A/index.html"') -and $html.Contains('haiku')) ($r.Out + ($m | ConvertTo-Json -Depth 6))

# a change after the selection is refused and needs a new collection (and a new selection)
W (Join-Path $goal 'hearing\bon-cp2\B\report.md') "# B changed`n"
$r = Invoke-Bon 'cp2' @('-Compare')
Check 'compare-refuses-changed-artifact' ((Test-Status $r 'REFUSED') -and $r.Out -match 'changed after the collection') $r.Out
$r = Invoke-Bon 'cp2' @('-Select', 'A', '-Ref', "'round 2'")
Check 'select-refuses-changed-artifact' ((Test-Status $r 'REFUSED') -and (Read-Manifest 'cp2').selected -eq 'B') $r.Out
$r = Invoke-Bon 'cp2' @('-Collect')
$m = Read-Manifest 'cp2'
Check 'collect-after-change-clears-selection' ((Test-Status $r 'OK') -and $m.selected -eq '' -and $m.selectedRef -eq '' -and @($m.variants).Count -eq 2) $r.Out
# an unchanged re-collection keeps the selection
$r = Invoke-Bon 'cp2' @('-Select', 'A', '-Ref', "'round 2'")
$r2 = Invoke-Bon 'cp2' @('-Collect')
Check 'recollect-unchanged-keeps-selection' ((Test-Status $r 'OK') -and (Test-Status $r2 'OK') -and (Read-Manifest 'cp2').selected -eq 'A') ($r.Out + $r2.Out)
# re-running -Compare does not delete anything
$r = Invoke-Bon 'cp2' @('-Compare')
Check 'compare-rerun-keeps-variants' ((Test-Status $r 'OK') -and (Test-Path -LiteralPath (Join-Path $goal 'hearing\bon-cp2\A\keep.txt'))) $r.Out

# --- mode and goal checks ----------------------------------------------------------------
$r = Invoke-Bon 'cp2' @('-Init', '-Collect') @($vA, $vB)
Check 'one-mode-only' (Test-Status $r 'FAILED') $r.Out
$r = Invoke-Bon 'cp2' @('-Collect') $null (Join-Path $t 'nowhere')
Check 'goal-dir-must-exist' (Test-Status $r 'FAILED') $r.Out
$r = Invoke-Bon 'ghost' @('-Collect')
Check 'collect-without-init-fails' (Test-Status $r 'FAILED') $r.Out
W (Join-Path $goal 'hearing\bon-broken\manifest.json') '{ not json'
$r = Invoke-Bon 'broken' @('-Compare')
Check 'damaged-manifest-fails-cleanly' (Test-Status $r 'FAILED') $r.Out
$r = Invoke-Bon 'cp2' @('-Compare')
Check 'output-is-ascii' (($r.Out -replace '[\x00-\x7F]', '') -eq '') 'stdout must stay ASCII'

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

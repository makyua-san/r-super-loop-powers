#Requires -Version 5.1
<#
  loop-metrics.ps1 -- the report card of a goal (read only; nothing in the goal directory is written).
    loop-metrics.ps1 -GoalDir <goal-dir> -Format markdown | json   [-AsOf <date time>]
  Three stages: (1) read the records of the goal, (2) compute the metrics into ONE result object,
  (3) print that object as markdown or as JSON (the two formats only differ in how it is shown).
  Four yardsticks (spec 5.9): first agreement / efficiency and certainty of the autonomy / review requests /
  overall efficiency and accuracy. Each yardstick has 1-2 headline numbers; the details follow, never folded.
  Every value is { value, unit, numerator, denominator, source, range, note } (plus id and label).
  A value that cannot be taken is value: null with a note that starts with the "no record" words and the
  reason; it is never shown as 0. A zero is shown only where the observed range was complete.
  -Format json prints one JSON document and nothing else (no KEY: value lines); -Format markdown ends with
  the KEY: value line "STATUS: OK". A damaged record is skipped and listed under "warnings".
  -AsOf only fixes "now" (the end of a wait that is still open); the default is the current time.
  Saved as UTF-8 with BOM: the record words are Japanese.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GoalDir,
    [ValidateSet('markdown', 'json')][string]$Format = 'markdown',
    [string]$AsOf = ''
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
. (Join-Path $PSScriptRoot 'codex-common.ps1')
. (Join-Path $PSScriptRoot 'eval-common.ps1')

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$NoRec = '記録なし'

function Stop-LmFailed([string]$Reason) {
    if ($Format -eq 'json') {
        $o = [ordered]@{ status = 'FAILED'; reason = $Reason }
        Write-Output ($o | ConvertTo-Json -Depth 4)
    } else {
        Write-Kv 'STATUS' 'FAILED'
        Write-Kv 'REASON' $Reason
    }
    exit 1
}

if (-not (Test-Path -LiteralPath $GoalDir -PathType Container)) { Stop-LmFailed "GoalDir does not exist: $GoalDir" }
$GoalDir = (Resolve-Path -LiteralPath $GoalDir).Path
$goalName = Split-Path -Leaf $GoalDir

$now = Get-Date
if ($AsOf) {
    try { $now = [datetime]::Parse($AsOf, $inv) } catch { Stop-LmFailed "bad -AsOf: $AsOf" }
}

# =====================================================================================================
# Stage 1: read the records
# =====================================================================================================
$warnings = New-Object System.Collections.Generic.List[string]

function Format-Dt($Dt) { if ($null -eq $Dt) { return '' }; return ([datetime]$Dt).ToString('yyyy-MM-dd HH:mm') }

function ConvertTo-LocalDt($V) {
    if ($null -eq $V) { return $null }
    if ($V -is [datetime]) { return $V.ToLocalTime() }
    $s = [string]$V
    if (-not $s.Trim()) { return $null }
    try { return ([datetimeoffset]::Parse($s, $inv)).LocalDateTime } catch { }
    try { return [datetime]::Parse($s, $inv) } catch { return $null }
}

function Read-JsonObjectFile([string]$Path) {
    try {
        $o = (Read-TextFile $Path) | ConvertFrom-JsonText
        if ($o -is [System.Management.Automation.PSCustomObject]) { return $o }
    } catch { }
    return $null
}

# call-log.md lines: "yyyy-MM-dd HH:mm | who | phase | purpose"
function Read-CallLog([string]$Dir) {
    $items = New-Object System.Collections.Generic.List[object]
    $path = Join-Path $Dir 'call-log.md'
    $found = Test-Path -LiteralPath $path -PathType Leaf
    if ($found) {
        foreach ($line in ((Read-TextFile $path) -split "`r?`n")) {
            $m = [regex]::Match($line, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2})\s*\|\s*([^|]*?)\s*\|\s*([^|]*?)\s*\|\s*(.*?)\s*$')
            if (-not $m.Success) { continue }
            $at = $null
            try { $at = [datetime]::ParseExact($m.Groups[1].Value, 'yyyy-MM-dd HH:mm', $inv) } catch { continue }
            $items.Add([pscustomobject]@{ At = $at; Who = $m.Groups[2].Value; Phase = $m.Groups[3].Value; Purpose = $m.Groups[4].Value })
        }
    }
    return [pscustomobject]@{ Found = $found; Items = @($items.ToArray()) }
}

# events/*.json, one record per id (a copy of the same id is ignored).
function Read-Events([string]$Dir) {
    $items = New-Object System.Collections.Generic.List[object]
    $d = Join-Path $Dir 'events'
    $found = Test-Path -LiteralPath $d -PathType Container
    $seen = @{}
    $dups = 0
    if ($found) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d -File -Filter '*.json' | Sort-Object Name)) {
            $o = Read-JsonObjectFile $f.FullName
            $at = $null
            if ($null -ne $o) { $at = ConvertTo-LocalDt (Get-EvalProp $o 'at') }
            if ($null -eq $o -or $null -eq $at) { $warnings.Add("events/$($f.Name): not readable (skipped)"); continue }
            $id = [string](Get-EvalProp $o 'id')
            if (-not $id) { $id = $f.BaseName }
            if ($seen.ContainsKey($id)) { $dups++; continue }
            $seen[$id] = $true
            $items.Add([pscustomobject]@{
                Id = $id; At = $at; Kind = [string](Get-EvalProp $o 'kind'); Changes = (Get-EvalProp $o 'changes')
                Phase = [string](Get-EvalProp $o 'phase'); Milestone = [string](Get-EvalProp $o 'milestone')
            })
        }
    }
    $sorted = @($items.ToArray() | Sort-Object At, Id)
    return [pscustomobject]@{ Found = $found; Items = $sorted; Duplicates = $dups }
}

$callLog = Read-CallLog $GoalDir
$events = Read-Events $GoalDir

# hearing-log.md: "## ラウンド <n> ..." headings
function Read-HearingRounds([string]$Dir) {
    $path = Join-Path $Dir 'hearing-log.md'
    $res = [pscustomobject]@{ Found = (Test-Path -LiteralPath $path -PathType Leaf); Rounds = @() }
    if (-not $res.Found) { return $res }
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($line in ((Read-TextFile $path) -split "`r?`n")) {
        $m = [regex]::Match($line, '^##[ \t]+ラウンド[ \t]*(\d+)(.*)$')
        if ($m.Success) { $list.Add([pscustomobject]@{ Number = [int]$m.Groups[1].Value; Title = $m.Groups[2].Value }) }
    }
    $res.Rounds = @($list.ToArray())
    return $res
}
$hearing = Read-HearingRounds $GoalDir

# impl-runs/*.check.json
function Read-Checks([string]$Dir) {
    $d = Join-Path $Dir 'impl-runs'
    $res = [pscustomobject]@{ Found = (Test-Path -LiteralPath $d -PathType Container); Items = @() }
    if (-not $res.Found) { return $res }
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($f in @(Get-ChildItem -LiteralPath $d -File -Filter '*.check.json' | Sort-Object Name)) {
        $o = Read-JsonObjectFile $f.FullName
        if ($null -eq $o) { $warnings.Add("impl-runs/$($f.Name): not readable (skipped)"); continue }
        $label = [string](Get-EvalProp $o 'label')
        if (-not $label) { $label = $f.Name -replace '\.check\.json$', '' }
        $ms = [string](Get-EvalProp $o 'milestone')
        if (-not $ms) { $ms = ($label -replace '-\d+$', '') }
        $list.Add([pscustomobject]@{ Label = $label; Milestone = $ms; Status = [string](Get-EvalProp $o 'status'); At = (ConvertTo-LocalDt (Get-EvalProp $o 'at')); File = $f.Name })
    }
    $res.Items = @($list.ToArray())
    return $res
}
$checks = Read-Checks $GoalDir

# milestones/<m>/gate-decision*.md : one attempt per distinct file (the plain gate-decision.md is the alias of
# the latest numbered one, so it is not counted twice).
function Get-LegacyVerdict([string]$Text) {
    foreach ($line in ($Text -split "`r?`n")) {
        $t = $line.Trim()
        if (-not $t) { continue }
        if ($t.StartsWith('#')) { continue }
        $w = ($t -replace '[*_`]', '').Trim()
        if ($w -cmatch '^(PASS|REVISE|REPLAN|BLOCKED)$') { return $w }
        return ''
    }
    return ''
}
function Read-GateAttempts([string]$Dir) {
    $msDir = Join-Path $Dir 'milestones'
    $res = [pscustomobject]@{ Found = $false; Attempts = @(); Milestones = @() }
    if (-not (Test-Path -LiteralPath $msDir -PathType Container)) { return $res }
    $list = New-Object System.Collections.Generic.List[object]
    $msList = New-Object System.Collections.Generic.List[string]
    foreach ($md in @(Get-ChildItem -LiteralPath $msDir -Directory | Sort-Object Name)) {
        $files = @(Get-ChildItem -LiteralPath $md.FullName -File -Filter 'gate-decision*.md' | Sort-Object Name)
        if ($files.Count -eq 0) { continue }
        $res.Found = $true
        $msList.Add($md.Name)
        $numbered = @($files | Where-Object { $_.Name -match '^gate-decision-\d+\.md$' })
        $numTexts = @($numbered | ForEach-Object { ((Read-TextFile $_.FullName) -replace "`r`n", "`n").Trim() })
        foreach ($f in $files) {
            if ($f.Name -notmatch '^gate-decision(-\d+)?\.md$') { continue }
            $text = Read-TextFile $f.FullName
            if ($f.Name -eq 'gate-decision.md' -and $numbered.Count -gt 0) {
                $norm = ($text -replace "`r`n", "`n").Trim()
                if ($numTexts -contains $norm) { continue }   # alias of a numbered attempt
            }
            $g = Read-GateVerdict $f.FullName
            $verdict = ''
            $how = 'unknown'
            if ($g.Ok -and $g.Verdict) { $verdict = $g.Verdict; $how = 'machine' }
            elseif (-not $g.Ok) {
                $lv = Get-LegacyVerdict $text
                if ($lv) { $verdict = $lv; $how = 'legacy' }
            }
            $list.Add([pscustomobject]@{ Milestone = $md.Name; File = $f.Name; Verdict = $verdict; How = $how })
        }
    }
    $res.Attempts = @($list.ToArray())
    $res.Milestones = @($msList.ToArray())
    return $res
}
$gates = Read-GateAttempts $GoalDir

# milestones/<cp>/acceptance.md (machine field)
function Read-Acceptances([string]$Dir) {
    $msDir = Join-Path $Dir 'milestones'
    $list = New-Object System.Collections.Generic.List[object]
    if (Test-Path -LiteralPath $msDir -PathType Container) {
        foreach ($md in @(Get-ChildItem -LiteralPath $msDir -Directory | Sort-Object Name)) {
            $p = Join-Path $md.FullName 'acceptance.md'
            if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { continue }
            $r = Read-EvalLastJson $p
            if (-not $r.Ok) { $warnings.Add("milestones/$($md.Name)/acceptance.md: $($r.Reason) (skipped)"); continue }
            $o = $r.Object
            if ([string](Get-EvalProp $o 'decision') -cne 'ACCEPT') { continue }
            $f = Get-EvalRawProp $o 'findings'
            $fl = @()
            if ($f -is [System.Array]) { $fl = @($f | ForEach-Object { [string]$_ }) }
            $rq = Get-EvalRawProp $o 'requestIds'
            $rl = @()
            if ($rq -is [System.Array]) { $rl = @($rq | ForEach-Object { [string]$_ }) }
            $list.Add([pscustomobject]@{ Checkpoint = $md.Name; Mode = [string](Get-EvalProp $o 'mode'); Findings = $fl; RequestIds = $rl; At = [string](Get-EvalProp $o 'at') })
        }
    }
    return @($list.ToArray())
}
$acceptances = @(Read-Acceptances $GoalDir)

# milestones/*/human-report*.md : fixed IDs in the section "見てほしい点"
function Read-ReviewItems([string]$Dir) {
    $msDir = Join-Path $Dir 'milestones'
    $res = [pscustomobject]@{ Reports = 0; WithSection = 0; Ids = @() }
    if (-not (Test-Path -LiteralPath $msDir -PathType Container)) { return $res }
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($md in @(Get-ChildItem -LiteralPath $msDir -Directory | Sort-Object Name)) {
        foreach ($f in @(Get-ChildItem -LiteralPath $md.FullName -File -Filter 'human-report*.md' | Sort-Object Name)) {
            if ($f.Name -notmatch '^human-report(-\d+)?\.md$') { continue }
            $res.Reports++
            $level = 0
            $any = $false
            foreach ($line in ((Read-TextFile $f.FullName) -split "`r?`n")) {
                $h = [regex]::Match($line, '^(#{1,6})[ \t]+(.*)$')
                if ($h.Success) {
                    $lv = $h.Groups[1].Value.Length
                    if ($level -gt 0 -and $lv -le $level) { $level = 0 }
                    if ($level -eq 0 -and $h.Groups[2].Value.Contains('見てほしい点')) { $level = $lv; $any = $true; continue }
                    if ($level -gt 0) {
                        $hm = [regex]::Match($h.Groups[2].Value, '^([A-Za-z0-9_.\-]+#\d+)(?=\s|$)')
                        if ($hm.Success -and -not $ids.Contains($hm.Groups[1].Value)) { $ids.Add($hm.Groups[1].Value) }
                    }
                    continue
                }
                if ($level -gt 0) {
                    $tm = [regex]::Match($line, '^\|[ \t]*([A-Za-z0-9_.\-]+#\d+)[ \t]*\|')
                    if ($tm.Success -and -not $ids.Contains($tm.Groups[1].Value)) { $ids.Add($tm.Groups[1].Value) }
                }
            }
            if ($any) { $res.WithSection++ }
        }
    }
    $res.Ids = @($ids.ToArray() | Sort-Object @{ Expression = { ($_ -split '#')[0] } }, @{ Expression = { [int](($_ -split '#')[1]) } })
    return $res
}
$review = Read-ReviewItems $GoalDir

# follow-ups/*.md
function Read-FollowUps([string]$Dir) {
    $d = Join-Path $Dir 'follow-ups'
    $list = New-Object System.Collections.Generic.List[object]
    if (Test-Path -LiteralPath $d -PathType Container) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d -File -Filter '*.md' | Sort-Object Name)) {
            $text = Read-TextFile $f.FullName
            $mode = 'unknown'
            $m = [regex]::Match($text, '(?m)^\s*-\s*受け入れ方式:[ \t]*(human|conditional-auto)\b')
            if ($m.Success) { $mode = $m.Groups[1].Value }
            $cls = ''
            $c = [regex]::Match($text, '(?m)^\s*-\s*発見点の分類:[ \t]*(human-review|ai-check|operation)\b')
            if ($c.Success) { $cls = $c.Groups[1].Value }
            $list.Add([pscustomobject]@{ File = $f.Name; Mode = $mode; Class = $cls })
        }
    }
    return @($list.ToArray())
}
$followUps = @(Read-FollowUps $GoalDir)

# hearing/bon-*/manifest.json
function Read-BonManifests([string]$Dir) {
    $d = Join-Path $Dir 'hearing'
    $list = New-Object System.Collections.Generic.List[object]
    if (Test-Path -LiteralPath $d -PathType Container) {
        foreach ($bd in @(Get-ChildItem -LiteralPath $d -Directory -Filter 'bon-*' | Sort-Object Name)) {
            $p = Join-Path $bd.FullName 'manifest.json'
            if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { continue }
            $o = Read-JsonObjectFile $p
            if ($null -eq $o) { $warnings.Add("hearing/$($bd.Name)/manifest.json: not readable (skipped)"); continue }
            $list.Add([pscustomobject]@{ Name = $bd.Name; Obj = $o })
        }
    }
    return @($list.ToArray())
}
$bons = @(Read-BonManifests $GoalDir)

# eval-runs/<m>/<n>.json
function Read-EvalRunRecords([string]$Dir) {
    $d = Join-Path $Dir 'eval-runs'
    $res = [pscustomobject]@{ Found = (Test-Path -LiteralPath $d -PathType Container); Runs = 0; Stops = 0 }
    if (-not $res.Found) { return $res }
    foreach ($f in @(Get-ChildItem -LiteralPath $d -File -Recurse -Filter '*.json')) {
        if ($f.BaseName -notmatch '^\d+$') { continue }
        $o = Read-JsonObjectFile $f.FullName
        if ($null -eq $o) { $warnings.Add("eval-runs/$($f.Directory.Name)/$($f.Name): not readable (skipped)"); continue }
        $res.Runs++
        if (@('plateau', 'max-trials') -contains [string](Get-EvalProp $o 'verdict')) { $res.Stops++ }
    }
    return $res
}
$evalRuns = Read-EvalRunRecords $GoalDir

# hook-log.md
function Read-HookLog([string]$Dir) {
    $path = Join-Path $Dir 'hook-log.md'
    $res = [pscustomobject]@{ Found = (Test-Path -LiteralPath $path -PathType Leaf); Blocks = 0; First = $null; Last = $null }
    if (-not $res.Found) { return $res }
    foreach ($line in ((Read-TextFile $path) -split "`r?`n")) {
        $m = [regex]::Match($line, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2})\s*\|\s*([A-Z]+)\s*\|')
        if (-not $m.Success) { continue }
        $at = $null
        try { $at = [datetime]::ParseExact($m.Groups[1].Value, 'yyyy-MM-dd HH:mm', $inv) } catch { continue }
        if ($null -eq $res.First -or $at -lt $res.First) { $res.First = $at }
        if ($null -eq $res.Last -or $at -gt $res.Last) { $res.Last = $at }
        if ($m.Groups[2].Value -ceq 'BLOCK') { $res.Blocks++ }
    }
    return $res
}
$hook = Read-HookLog $GoalDir

# =====================================================================================================
# Stage 2: the metrics
# =====================================================================================================
function New-Metric([string]$Id, [string]$Label, $Value, [string]$Unit, $Num, $Den, [string]$Source, [string]$Range, [string]$Note) {
    return [ordered]@{ id = $Id; label = $Label; value = $Value; unit = $Unit; numerator = $Num; denominator = $Den
        source = $Source; range = $Range; note = $Note }
}
function New-Missing([string]$Id, [string]$Label, [string]$Unit, [string]$Source, [string]$Reason, [string]$Range = '') {
    return (New-Metric $Id $Label $null $Unit $null $null $Source $Range ("$NoRec($Reason)"))
}
function Get-WaitKindOfText([string]$Text) {
    $w = ([string]$Text).Trim()
    if (-not $w -or $w -eq '-') { return 'none' }
    if ($w.StartsWith('並行中')) { return 'parallel' }
    if ($w -match '^人間[:：]') { return 'human' }
    return 'unknown'
}
function Get-RangeText($From, $To) {
    if ($null -eq $From -or $null -eq $To) { return '' }
    return ((Format-Dt $From) + ' 〜 ' + (Format-Dt $To))
}
function Format-Duration([double]$Minutes) {
    if ($Minutes -lt 90) { return ('{0:N0} 分' -f $Minutes) }
    if ($Minutes -lt 2880) { return ('約 {0:N1} 時間' -f ($Minutes / 60)) }
    return ('約 {0:N1} 日' -f ($Minutes / 1440))
}

# Wait intervals from the events (time order; a change of the wait text closes the old wait and opens the new one).
function Get-WaitIntervals($EvList, [datetime]$AsOfTime) {
    $open = New-Object System.Collections.Generic.List[object]
    $done = New-Object System.Collections.Generic.List[object]
    $unmatched = 0
    foreach ($ev in $EvList) {
        $ch = Get-EvalRawProp $ev.Changes '待ち'
        $pair = @()
        if ($ch -is [System.Array]) { $pair = @($ch) } elseif ($null -ne $ch) { $pair = @($ch) }
        if ($pair.Count -lt 2) { continue }
        $old = [string]$pair[0]
        $new = [string]$pair[1]
        if ((Get-WaitKindOfText $old) -ne 'none') {
            $hit = $null
            foreach ($o in $open) { if ($o.Text -ceq $old) { $hit = $o; break } }
            if ($null -ne $hit) {
                $hit.End = $ev.At
                $done.Add($hit)
                $null = $open.Remove($hit)
            } else { $unmatched++ }
        }
        $nk = Get-WaitKindOfText $new
        if ($nk -ne 'none') {
            $open.Add([pscustomobject]@{ Kind = $nk; Text = $new; Start = $ev.At; End = $null; Open = $false; Phase = $ev.Phase; Milestone = $ev.Milestone })
        }
    }
    foreach ($o in $open) {
        $o.Open = $true
        $o.End = $AsOfTime
        if ($o.End -lt $o.Start) { $o.End = $o.Start }
        $done.Add($o)
    }
    return [pscustomobject]@{ Intervals = @($done.ToArray()); Unmatched = $unmatched }
}

# Union of time intervals (parallel waits are never added twice). Returns @{ Minutes; Groups }.
function Get-UnionMinutes($Intervals) {
    $sorted = @($Intervals | Sort-Object Start)
    $total = [timespan]::Zero
    $groups = 0
    $curS = $null; $curE = $null
    foreach ($iv in $sorted) {
        if ($null -eq $curS) { $curS = $iv.Start; $curE = $iv.End; $groups = 1; continue }
        if ($iv.Start -le $curE) { if ($iv.End -gt $curE) { $curE = $iv.End } }
        else { $total += ($curE - $curS); $curS = $iv.Start; $curE = $iv.End; $groups++ }
    }
    if ($null -ne $curS) { $total += ($curE - $curS) }
    return [pscustomobject]@{ Minutes = [math]::Round($total.TotalMinutes, 1); Groups = $groups }
}

$allTimes = New-Object System.Collections.Generic.List[datetime]
foreach ($c in $callLog.Items) { $allTimes.Add($c.At) }
foreach ($e in $events.Items) { $allTimes.Add($e.At) }
$firstAt = $null; $lastAt = $null
if ($allTimes.Count -gt 0) {
    $sortedT = @($allTimes.ToArray() | Sort-Object)
    $firstAt = $sortedT[0]; $lastAt = $sortedT[$sortedT.Count - 1]
}
$eventsFirst = $null; $eventsLast = $null
if ($events.Items.Count -gt 0) { $eventsFirst = $events.Items[0].At; $eventsLast = $events.Items[$events.Items.Count - 1].At }

$waitInfo = Get-WaitIntervals $events.Items $now
$humanWaits = @($waitInfo.Intervals | Where-Object { $_.Kind -eq 'human' })
$otherWaits = @($waitInfo.Intervals | Where-Object { $_.Kind -ne 'human' })

# ---- Yardstick 1: first agreement ----
$y1 = New-Object System.Collections.Generic.List[object]

$roundHeads = @($hearing.Rounds)
$hearingRounds = @($roundHeads | Where-Object { $_.Title -notmatch 'A-(?:[4-9]|\d\d)|B-\d|CP\d|Checkpoint|受け入れ' })
if (-not $hearing.Found) { $y1.Add((New-Missing 'hearing-rounds' '聞き取りの往復数' 'ラウンド' 'hearing-log.md' 'hearing-log.md がない')) }
elseif ($roundHeads.Count -eq 0) { $y1.Add((New-Missing 'hearing-rounds' '聞き取りの往復数' 'ラウンド' 'hearing-log.md' 'ラウンド見出しがない')) }
else {
    $lastN = ($hearingRounds | Measure-Object -Property Number -Maximum).Maximum
    $y1.Add((New-Metric 'hearing-rounds' '聞き取りの往復数' $hearingRounds.Count 'ラウンド' $null $null 'hearing-log.md(「## ラウンド <数字>」の見出し数)' ("ラウンド 1〜$lastN") ("全見出し $($roundHeads.Count) 件のうち、ゴール定義(A-1〜A-3)の聞き取りだけ。Goal Plan 承認(A-8)・マイルストーンと Checkpoint の受け入れ(B-・CP)のラウンドは数えない")))
}

$tStart = $null; $tEnd = $null
foreach ($c in $callLog.Items) {
    if ($null -eq $tStart -and $c.Purpose -match 'A-1a') { $tStart = $c.At }
    if ($null -eq $tEnd -and $c.Purpose -match 'A-1b' -and $c.Purpose.Contains('確定')) { $tEnd = $c.At }
}
if (-not $callLog.Found) { $y1.Add((New-Missing 'time-to-agreement' '開始から合意までの時間' '分' 'call-log.md' 'call-log.md がない')) }
elseif ($null -eq $tStart -or $null -eq $tEnd -or $tEnd -lt $tStart) {
    $y1.Add((New-Missing 'time-to-agreement' '開始から合意までの時間' '分' 'call-log.md' 'A-1a の開始行か A-1b の確定行がない'))
} else {
    $mins = [math]::Round(($tEnd - $tStart).TotalMinutes, 1)
    $y1.Add((New-Metric 'time-to-agreement' '開始から合意までの時間' $mins '分' $null $null 'call-log.md(A-1a 開始から最初の A-1b Goal Frame 確定まで)' (Get-RangeText $tStart $tEnd) ("約 " + (Format-Duration $mins))))
}

$agDir = Join-Path $GoalDir 'agreement'
$agVersions = @(Get-EvalAgreementVersions $GoalDir)
if ($agVersions.Count -eq 0) { $y1.Add((New-Missing 'post-agreement-revisions' '合意後の改訂件数' '件' 'agreement/' '合意の版の記録がない')) }
else { $y1.Add((New-Metric 'post-agreement-revisions' '合意後の改訂件数' ($agVersions.Count - 1) '件' $null $null 'agreement/<版>/(版の数 - 1)' ("版 " + (($agVersions | ForEach-Object { [string]$_ }) -join ', ')) '')) }
$y1.Add((New-Missing 'fact-check-mismatches' '前提の事実確認で見つかった食い違いの件数' '件' '(なし)' '件数を構造で残す記録がない。hearing-log の本文からは数えない'))

# ---- Yardstick 2: autonomy ----
$y2 = New-Object System.Collections.Generic.List[object]

if ($checks.Items.Count -eq 0) { $y2.Add((New-Missing 'first-check-pass-rate' '実装の初回機械検査の合格率' '%' 'impl-runs/*.check.json' 'check.json がない')) }
else {
    $byMs = @{}
    foreach ($c in $checks.Items) {
        if (-not $byMs.ContainsKey($c.Milestone)) { $byMs[$c.Milestone] = New-Object System.Collections.Generic.List[object] }
        $byMs[$c.Milestone].Add($c)
    }
    $ok = 0; $den = 0
    $cAts = @($checks.Items | Where-Object { $null -ne $_.At } | ForEach-Object { $_.At } | Sort-Object)
    foreach ($k in $byMs.Keys) {
        $first = @($byMs[$k].ToArray() | Sort-Object @{ Expression = { if ($null -eq $_.At) { [datetime]::MaxValue } else { $_.At } } }, Label)[0]
        $den++
        if ($first.Status -ceq 'OK') { $ok++ }
    }
    $rng = ''
    if ($cAts.Count -gt 0) { $rng = Get-RangeText $cAts[0] $cAts[$cAts.Count - 1] }
    $y2.Add((New-Metric 'first-check-pass-rate' '実装の初回機械検査の合格率' ([math]::Round(100.0 * $ok / $den, 1)) '%' $ok $den 'impl-runs/*.check.json(マイルストーンごとの最初の判定)' $rng ("再委譲のラベルは別マイルストーンとして数えない。マイルストーン $den 件中 $ok 件の最初の判定が OK")))
}

if (-not $gates.Found) { $y2.Add((New-Missing 'gate-revise-count' '判定役の差し戻し回数' '回' 'milestones/*/gate-decision*.md' '判定ファイルがない')) }
else {
    $known = @($gates.Attempts | Where-Object { $_.Verdict })
    $unknown = $gates.Attempts.Count - $known.Count
    if ($known.Count -eq 0) { $y2.Add((New-Missing 'gate-revise-count' '判定役の差し戻し回数' '回' 'milestones/*/gate-decision*.md' '判定の機械欄を読めない')) }
    else {
        $rev = @($known | Where-Object { @('REVISE', 'REPLAN') -contains $_.Verdict }).Count
        $blk = @($known | Where-Object { $_.Verdict -eq 'BLOCKED' }).Count
        $legacy = @($known | Where-Object { $_.How -eq 'legacy' }).Count
        $note = "判定 $($known.Count) 試行中、REVISE / REPLAN が $rev 件(BLOCKED は $blk 件で別。最新を指す gate-decision.md は二重に数えない)"
        if ($legacy -gt 0) { $note += "。機械欄のない旧形式 $legacy 件は本文の判定語(単独の行)で読んだ" }
        if ($unknown -gt 0) { $note += "。判定を読めない $unknown 件は除いた" }
        $y2.Add((New-Metric 'gate-revise-count' '判定役の差し戻し回数' $rev '回' $rev $known.Count 'milestones/*/gate-decision*.md(各試行の機械欄)' ("マイルストーン " + $gates.Milestones.Count + " 件") $note))
    }
}

if (-not $gates.Found -or $gates.Milestones.Count -eq 0) { $y2.Add((New-Missing 'no-human-ask-milestones' '人間に聞かずに通ったマイルストーンの割合' '%' 'events/ + milestones/' '判定ファイルのあるマイルストーンがない')) }
elseif (-not $events.Found -or $events.Items.Count -eq 0) { $y2.Add((New-Missing 'no-human-ask-milestones' '人間に聞かずに通ったマイルストーンの割合' '%' 'events/' 'events がない(待ちの開始の記録は観測開始後のゴールにだけある)')) }
else {
    $asked = 0
    foreach ($m in $gates.Milestones) {
        $hit = @($humanWaits | Where-Object { $_.Milestone -eq $m -and $_.Phase -ne 'human-acceptance' })
        if ($hit.Count -gt 0) { $asked++ }
    }
    $den = $gates.Milestones.Count
    $y2.Add((New-Metric 'no-human-ask-milestones' '人間に聞かずに通ったマイルストーンの割合' ([math]::Round(100.0 * ($den - $asked) / $den, 1)) '%' ($den - $asked) $den 'events/(人間待ちの開始)+ milestones/' (Get-RangeText $eventsFirst $eventsLast) ("受け入れ(human-acceptance)以外で人間待ちを置いたマイルストーンを「聞いた」と数えた。events の観測開始より前の分は欠測")))
}

if (-not $evalRuns.Found) { $y2.Add((New-Missing 'stop-count' '止める条件で止まった回数' '回' 'eval-runs/' 'eval-runs がない')) }
else { $y2.Add((New-Metric 'stop-count' '止める条件で止まった回数' $evalRuns.Stops '回' $null $null 'eval-runs/**(verdict が plateau / max-trials の実行記録)' '' ("実行記録 $($evalRuns.Runs) 件のうち"))) }

# ---- Yardstick 3: review requests ----
$y3 = New-Object System.Collections.Generic.List[object]

if ($review.Reports -eq 0) { $y3.Add((New-Missing 'human-review-items' '人間に依頼した確認項目数' '件' 'milestones/*/human-report*.md' '確認依頼の文書がない')) }
elseif ($review.WithSection -eq 0) { $y3.Add((New-Missing 'human-review-items' '人間に依頼した確認項目数' '件' 'milestones/*/human-report*.md' '「見てほしい点」の欄が見つからない')) }
else { $y3.Add((New-Metric 'human-review-items' '人間に依頼した確認項目数' $review.Ids.Count '件' $null $null 'milestones/*/human-report*.md(固定 ID を持つ「見てほしい点」の欄。固定 ID ごとに 1 件。受け入れ前の依頼も数える)' ("依頼文書 $($review.Reports) 件") ("ID: " + ($review.Ids -join ', ')))) }

$humanAcc = @($acceptances | Where-Object { $_.Mode -ceq 'human' })
$fuHuman = @($followUps | Where-Object { $_.Class -eq 'human-review' })
$accHr = 0
foreach ($a in $acceptances) { $accHr += @($a.Findings | Where-Object { $_ -ceq 'human-review' }).Count }
if ($acceptances.Count -eq 0 -and $followUps.Count -eq 0) { $y3.Add((New-Missing 'human-found-items' '人間の確認で見つかった点(AI が先に確かめられた点)' '件' 'milestones/*/acceptance.md + follow-ups/' '受け入れの記録がない')) }
else {
    $tot = $accHr + $fuHuman.Count
    $y3.Add((New-Metric 'human-found-items' '人間の確認で見つかった点(AI が先に確かめられた点)' $tot '件' $null $null 'acceptance.md の findings と follow-ups の発見点の分類(明示された human-review だけ。文章から推定しない)' ("受け入れの記録 $($acceptances.Count) 件") ("受け入れの記録 $accHr 件 + follow-ups $($fuHuman.Count) 件。「AI が先に確かめられたか」は分類の付け方に依る")))
}

$accWaits = @($humanWaits | Where-Object { $_.Phase -eq 'human-acceptance' })
if (-not $events.Found -or $events.Items.Count -eq 0) { $y3.Add((New-Missing 'review-wait-time' '依頼から回答までの待ち時間' '分' 'events/' 'events がない(待ちの開始・解消の記録は観測開始後のゴールにだけある)')) }
elseif ($accWaits.Count -eq 0) { $y3.Add((New-Missing 'review-wait-time' '依頼から回答までの待ち時間' '分' 'events/' '受け入れ待ち(human-acceptance)の記録がない' (Get-RangeText $eventsFirst $eventsLast))) }
else {
    $u = Get-UnionMinutes $accWaits
    $openN = @($accWaits | Where-Object { $_.Open }).Count
    $note = "受け入れ待ち $($u.Groups) 回の合計(" + (Format-Duration $u.Minutes) + ")"
    if ($openN -gt 0) { $note += "。$openN 件は解消前(集計時点 " + (Format-Dt $now) + " まで)" }
    $y3.Add((New-Metric 'review-wait-time' '依頼から回答までの待ち時間' $u.Minutes '分' $null $null 'events/(人間待ちのうち phase が human-acceptance のもの)' (Get-RangeText $eventsFirst $eventsLast) $note))
}

if (-not $hook.Found) { $y3.Add((New-Missing 'response-rewrites' '応答チェックの書き直し件数' '件' 'hook-log.md' 'hook-log.md がない')) }
else { $y3.Add((New-Metric 'response-rewrites' '応答チェックの書き直し件数' $hook.Blocks '件' $null $null 'hook-log.md(BLOCK の行)' (Get-RangeText $hook.First $hook.Last) '')) }

# ---- Yardstick 4: overall ----
$y4 = New-Object System.Collections.Generic.List[object]

if ($null -eq $firstAt) { $y4.Add((New-Missing 'elapsed-time' '経過時間' '分' 'call-log.md + events/' '時刻のある記録がない')) }
else {
    $el = [math]::Round(($lastAt - $firstAt).TotalMinutes, 1)
    $note = (Format-Duration $el)
    if ($events.Items.Count -gt 0 -and $events.Items.Count -gt 0) {
        $u = Get-UnionMinutes $humanWaits
        if ($el -gt 0) { $note += "。うち人間待ち(観測できた分)" + (Format-Duration $u.Minutes) }
    }
    $y4.Add((New-Metric 'elapsed-time' '経過時間' $el '分' $null $null 'call-log.md と events/ の最初と最後の時刻' (Get-RangeText $firstAt $lastAt) $note))
}

# post-acceptance issues, per acceptance mode
function New-PostIssueMetric([string]$Mode, $Acc, $Fu) {
    $id = "post-acceptance-issues:$Mode"
    $label = "受け入れ後に立った問題の件数($Mode)"
    $accN = @($Acc | Where-Object { $_.Mode -ceq $Mode }).Count
    $cnt = @($Fu | Where-Object { $_.Mode -eq $Mode }).Count
    if ($cnt -gt 0) { return (New-Metric $id $label $cnt '件' $cnt $accN 'follow-ups/*.md(受け入れ方式)+ 受け入れ記録' '' ("follow-ups $cnt 件、この方式の受け入れ記録 $accN 件")) }
    if ($accN -gt 0) { return (New-Metric $id $label 0 '件' 0 $accN 'follow-ups/*.md + milestones/*/acceptance.md' ("この方式の受け入れ記録 $accN 件の期間") ("その期間の記録件数 0(follow-ups に記録なし。受け入れ記録 $accN 件を確認)")) }
    return (New-Missing $id $label '件' 'follow-ups/*.md + milestones/*/acceptance.md' "この方式($Mode)の受け入れ記録がない")
}
$pHuman = New-PostIssueMetric 'human' $acceptances $followUps
$pAuto = New-PostIssueMetric 'conditional-auto' $acceptances $followUps
$unkFu = @($followUps | Where-Object { $_.Mode -eq 'unknown' }).Count
$knownParts = @($pHuman, $pAuto | Where-Object { $null -ne $_.value })
if ($knownParts.Count -eq 0 -and $unkFu -eq 0) { $y4.Add((New-Missing 'post-acceptance-issues' '受け入れ後に立った問題の件数(省略の有無別の合計)' '件' 'follow-ups/*.md + milestones/*/acceptance.md' '受け入れの記録がない')) }
else {
    $sum = 0
    foreach ($p in $knownParts) { $sum += [int]$p.value }
    $sum += $unkFu
    $accAll = @($acceptances | Where-Object { @('human', 'conditional-auto') -contains $_.Mode }).Count
    $note = "human: " + $(if ($null -eq $pHuman.value) { $NoRec } else { "$($pHuman.value) 件" }) + " / conditional-auto(省略): " + $(if ($null -eq $pAuto.value) { $NoRec } else { "$($pAuto.value) 件" }) + "。件数だけから改善や悪化は言えない(受け入れ記録 $accAll 件の範囲)"
    if ($unkFu -gt 0) { $note += "。方式が読めない follow-up $unkFu 件を含む" }
    $y4.Add((New-Metric 'post-acceptance-issues' '受け入れ後に立った問題の件数(省略の有無別の合計)' $sum '件' $sum $accAll 'follow-ups/*.md + milestones/*/acceptance.md' '' $note))
}
$y4.Add($pHuman)
$y4.Add($pAuto)

if (-not $events.Found -or $events.Items.Count -eq 0) {
    $y4.Add((New-Missing 'human-wait-time' '人間を待った時間' '分' 'events/' 'events がない(待ちの開始・解消の記録は観測開始後のゴールにだけある。過去の待ちは state.md の updated から復元しない)'))
    $y4.Add((New-Missing 'other-wait-time' '並行・不明の待ち時間(人間待ちには含めない)' '分' 'events/' 'events がない'))
} else {
    $u = Get-UnionMinutes $humanWaits
    $openN = @($humanWaits | Where-Object { $_.Open }).Count
    $note = "人間待ち $($u.Groups) 区間の和集合(" + (Format-Duration $u.Minutes) + "。並行する待ちは二重に数えない)"
    if ($openN -gt 0) { $note += "。$openN 件は解消前(集計時点 " + (Format-Dt $now) + " まで)" }
    if ($null -ne $firstAt -and $firstAt -lt $eventsFirst) { $note += "。events の観測開始 " + (Format-Dt $eventsFirst) + " より前(call-log の開始 " + (Format-Dt $firstAt) + " から)の待ちは欠測" }
    if ($waitInfo.Unmatched -gt 0) { $note += "。開始が観測前の解消 $($waitInfo.Unmatched) 件は時間に入れない" }
    $y4.Add((New-Metric 'human-wait-time' '人間を待った時間' $u.Minutes '分' $null $null 'events/(待ちが「人間:」で始まるもの。時刻順に開始・変更・解消を処理)' (Get-RangeText $eventsFirst $eventsLast) $note))
    $uo = Get-UnionMinutes $otherWaits
    $openO = @($otherWaits | Where-Object { $_.Open }).Count
    $noteO = "待ちの種別が並行中または不明のもの $($otherWaits.Count) 件(人間待ちに混ぜない)"
    if ($openO -gt 0) { $noteO += "。$openO 件は解消前" }
    $y4.Add((New-Metric 'other-wait-time' '並行・不明の待ち時間(人間待ちには含めない)' $uo.Minutes '分' $null $null 'events/' (Get-RangeText $eventsFirst $eventsLast) $noteO))
}

# role calls: a start line and its collect line (same role and label) are one call
if (-not $callLog.Found -or $callLog.Items.Count -eq 0) {
    $y4.Add((New-Missing 'role-calls-total' '役割別の呼び出し数(合計)' '回' 'call-log.md' 'call-log.md がない'))
} else {
    $groupsMap = @{}
    $perRole = @{}
    $unpaired = 0
    foreach ($c in $callLog.Items) {
        if (-not $perRole.ContainsKey($c.Who)) { $perRole[$c.Who] = 0 }
        $m = [regex]::Match($c.Purpose, '([A-Za-z0-9][A-Za-z0-9_.\-]*)\s*(起動|報告回収|回収)')
        if ($m.Success) {
            $key = $c.Who + '|' + $m.Groups[1].Value
            if (-not $groupsMap.ContainsKey($key)) { $groupsMap[$key] = [pscustomobject]@{ Who = $c.Who; Starts = 0; Ends = 0 } }
            if ($m.Groups[2].Value -eq '起動') { $groupsMap[$key].Starts++ } else { $groupsMap[$key].Ends++ }
        } else {
            $perRole[$c.Who]++
            if ($c.Purpose -match '起動|回収') { $unpaired++ }
        }
    }
    foreach ($g in $groupsMap.Values) {
        $perRole[$g.Who] += [math]::Max($g.Starts, $g.Ends)
        if ($g.Starts -ne $g.Ends) { $unpaired += [math]::Abs($g.Starts - $g.Ends) }
    }
    $total = 0
    foreach ($k in $perRole.Keys) { $total += $perRole[$k] }
    $note = "起動と回収がラベルで対になる行は 1 回と数えた"
    if ($unpaired -gt 0) { $note += "。対応を確定できない $unpaired 行は呼出記録件数(1 行 = 1 回)として数えた" }
    $rng = Get-RangeText $callLog.Items[0].At $callLog.Items[$callLog.Items.Count - 1].At
    $y4.Add((New-Metric 'role-calls-total' '役割別の呼び出し数(合計)' $total '回' $null $null 'call-log.md' $rng $note))
    foreach ($k in @($perRole.Keys | Sort-Object)) {
        if ($perRole[$k] -le 0) { continue }
        $y4.Add((New-Metric "role-calls:$k" "呼び出し数: $k" $perRole[$k] '回' $null $null 'call-log.md' $rng ''))
    }
}

# Best of N: time spent on the variants that were not chosen
function Get-BonSeconds($V) {
    $s = ConvertTo-LocalDt (Get-EvalProp $V 'startedAt')
    $e = ConvertTo-LocalDt (Get-EvalProp $V 'finishedAt')
    if ($null -eq $e) { $e = ConvertTo-LocalDt (Get-EvalProp $V 'finishedAtAuto') }
    if ($null -eq $s -or $null -eq $e -or $e -lt $s) { return $null }
    return [math]::Round(($e - $s).TotalSeconds, 0)
}
if ($bons.Count -eq 0) { $y4.Add((New-Missing 'bon-unselected-time' 'Best of N の選ばれなかった案にかけた費用(時間)' '秒' 'hearing/bon-*/manifest.json' 'Best of N の記録がない')) }
else {
    $secs = 0; $nVar = 0; $nUnk = 0; $nUnsel = 0; $costKnown = 0; $names = @()
    foreach ($b in $bons) {
        $sel = [string](Get-EvalProp $b.Obj 'selected')
        if (-not $sel) { $nUnsel++; continue }
        $usage = Get-EvalProp $b.Obj 'usage'
        if ($null -ne $usage -and @($usage.PSObject.Properties).Count -gt 0) { $costKnown++ }
        foreach ($v in @(Get-EvalProp $b.Obj 'variants')) {
            if ($null -eq $v) { continue }
            if ([string](Get-EvalProp $v 'name') -ceq $sel) { continue }
            $nVar++
            $sv = Get-BonSeconds $v
            $names += [string](Get-EvalProp $v 'name')
            if ($null -eq $sv) { $nUnk++ } else { $secs += $sv }
        }
    }
    if ($nVar -eq 0 -or $nVar -eq $nUnk) {
        $why = 'まだ案が選ばれていない(選択前は不採用案が決まらない)'
        if ($nVar -gt 0) { $why = '不採用案の開始・終了時刻がない' }
        $y4.Add((New-Missing 'bon-unselected-time' 'Best of N の選ばれなかった案にかけた費用(時間)' '秒' 'hearing/bon-*/manifest.json' $why))
    } else {
        $note = "不採用案 " + ($names -join ', ') + " の開始から終了までの時間の合計"
        if ($costKnown -eq 0) { $note += "。費用(usage)は記録なし(不明)" } else { $note += "。費用(usage)は manifest を参照" }
        if ($nUnk -gt 0) { $note += "。時刻が取れない不採用案 $nUnk 件は含まない" }
        if ($nUnsel -gt 0) { $note += "。未選択の Best of N $nUnsel 件は含まない" }
        $y4.Add((New-Metric 'bon-unselected-time' 'Best of N の選ばれなかった案にかけた費用(時間)' $secs '秒' $null $null 'hearing/bon-*/manifest.json(不採用案の startedAt / finishedAt)' ("Best of N " + $bons.Count + " 件") $note))
    }
}

$yardsticks = @(
    [ordered]@{ id = 'alignment'; title = '最初の認知合わせ'; headline = @('hearing-rounds', 'time-to-agreement'); metrics = @($y1.ToArray()) },
    [ordered]@{ id = 'autonomy'; title = '自律の効率と確実さ'; headline = @('first-check-pass-rate', 'gate-revise-count'); metrics = @($y2.ToArray()) },
    [ordered]@{ id = 'review'; title = 'レビュー依頼'; headline = @('human-review-items', 'human-found-items'); metrics = @($y3.ToArray()) },
    [ordered]@{ id = 'overall'; title = '全体の効率と精度'; headline = @('elapsed-time', 'post-acceptance-issues'); metrics = @($y4.ToArray()) }
)

$sources = New-Object System.Collections.Generic.List[string]
if ($callLog.Found) { $sources.Add('call-log.md') }
if ($events.Found) { $sources.Add("events/($($events.Items.Count) 件)") }
if ($hearing.Found) { $sources.Add('hearing-log.md') }
if ($hook.Found) { $sources.Add('hook-log.md') }
$resultNotes = New-Object System.Collections.Generic.List[string]
$resultNotes.Add('件数だけから改善や悪化を断定しない。取れない値は「記録なし」で、0 ではない')
if ($events.Duplicates -gt 0) { $resultNotes.Add("同じ ID の events $($events.Duplicates) 件は重複として無視した") }
if ($callLog.Found -and $events.Found -and $null -ne $eventsFirst -and $callLog.Items.Count -gt 0 -and $callLog.Items[0].At -lt $eventsFirst) {
    $resultNotes.Add("events は " + (Format-Dt $eventsFirst) + " から。それより前(call-log は " + (Format-Dt $callLog.Items[0].At) + " から)は、待ちの時間など events 由来の値が欠測")
}

$result = [ordered]@{
    status = 'OK'
    goal = $goalName
    asOf = (Format-Dt $now)
    sources = @($sources.ToArray())
    yardsticks = $yardsticks
    notes = @($resultNotes.ToArray())
    warnings = @($warnings.ToArray())
}

# =====================================================================================================
# Stage 3: show it
# =====================================================================================================
function Format-MdCell([string]$S) {
    if ($null -eq $S) { return '' }
    return (($S -replace '\|', '\|') -replace '\s*\r?\n\s*', ' ').Trim()
}
function Format-MetricValue($M) {
    if ($null -eq $M.value) { return $NoRec }
    $v = $M.value
    $txt = ([string]([double]$v).ToString('0.##', $inv))
    if ($M.unit -eq '%') { return "$txt %" }
    if ($M.unit) { return "$txt $($M.unit)" }
    return $txt
}
function Format-Ratio($M) {
    if ($null -eq $M.numerator -or $null -eq $M.denominator) { return '' }
    return ("{0} / {1}" -f $M.numerator, $M.denominator)
}

function Write-Markdown($R) {
    $sb = New-Object System.Text.StringBuilder
    $null = $sb.AppendLine("# 成績表 — $($R.goal)")
    $null = $sb.AppendLine('')
    $null = $sb.AppendLine("集計時点: $($R.asOf)。出典: " + ($R.sources -join ' / '))
    $null = $sb.AppendLine('')
    $null = $sb.AppendLine('## 先頭の数字(4 つの物差し)')
    $null = $sb.AppendLine('')
    $n = 0
    foreach ($y in $R.yardsticks) {
        $n++
        $null = $sb.AppendLine("### $n. $($y.title)")
        $null = $sb.AppendLine('')
        $null = $sb.AppendLine('| 指標 | 値 | 分子 / 分母 | 注記 |')
        $null = $sb.AppendLine('|---|---|---|---|')
        foreach ($hid in $y.headline) {
            $m = @($y.metrics | Where-Object { $_.id -eq $hid })[0]
            if ($null -eq $m) { continue }
            $null = $sb.AppendLine("| $(Format-MdCell $m.label) | $(Format-MdCell (Format-MetricValue $m)) | $(Format-MdCell (Format-Ratio $m)) | $(Format-MdCell $m.note) |")
        }
        $null = $sb.AppendLine('')
    }
    $null = $sb.AppendLine('## 詳細(すべての指標)')
    $null = $sb.AppendLine('')
    $n = 0
    foreach ($y in $R.yardsticks) {
        $n++
        $null = $sb.AppendLine("### $n. $($y.title)")
        $null = $sb.AppendLine('')
        $null = $sb.AppendLine('| 指標 | 値 | 分子 / 分母 | 出典 | 観測範囲 | 注記 |')
        $null = $sb.AppendLine('|---|---|---|---|---|---|')
        foreach ($m in $y.metrics) {
            $null = $sb.AppendLine("| $(Format-MdCell $m.label) | $(Format-MdCell (Format-MetricValue $m)) | $(Format-MdCell (Format-Ratio $m)) | $(Format-MdCell $m.source) | $(Format-MdCell $m.range) | $(Format-MdCell $m.note) |")
        }
        $null = $sb.AppendLine('')
    }
    $null = $sb.AppendLine('## 読み方')
    $null = $sb.AppendLine('')
    foreach ($t in $R.notes) { $null = $sb.AppendLine("- $t") }
    $null = $sb.AppendLine('')
    if (@($R.warnings).Count -gt 0) {
        $null = $sb.AppendLine('## 読めなかった記録')
        $null = $sb.AppendLine('')
        foreach ($w in $R.warnings) { $null = $sb.AppendLine("- $w") }
        $null = $sb.AppendLine('')
    }
    Write-Output $sb.ToString().TrimEnd("`r", "`n")
    Write-Kv 'STATUS' 'OK'
}

if ($Format -eq 'json') {
    Write-Output ($result | ConvertTo-Json -Depth 8)
} else {
    Write-Markdown $result
}
exit 0

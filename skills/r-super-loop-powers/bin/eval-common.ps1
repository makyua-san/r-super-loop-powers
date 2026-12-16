#Requires -Version 5.1
# Shared, side-effect-free helpers for the evaluation plan (eval-plan.md).
# Dot-sourced by eval-plan.ps1, loop-log.ps1, impl-check.ps1 and parallel.ps1. Defining functions is all it does.
# ASCII only (Windows PowerShell 5.1 reads a BOM-less .ps1 as ANSI). Never executes a command that the plan
# contains (prepare / probe / command): M1 only checks the shape of the plan.

if (-not (Get-Command Read-TextFile -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'codex-common.ps1') }

# SHA256 of a file, lower-case hex.
function Get-FileHashHex([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
        try { $bytes = $sha.ComputeHash($fs) } finally { $fs.Dispose() }
    } finally { $sha.Dispose() }
    return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '')
}

# SHA256 of the UTF-8 bytes of a string, lower-case hex (the probe hash in an evidence file).
function Get-StringHashHex([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash((New-Object System.Text.UTF8Encoding($false)).GetBytes($Text)) } finally { $sha.Dispose() }
    return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '')
}

# True when the state.md text has the line "- eval-contract: 1".
function Test-EvalContractText([string]$StateText) {
    if (-not $StateText) { return $false }
    return [regex]::IsMatch($StateText, '(?m)^[ \t]*-[ \t]*eval-contract:[ \t]*1[ \t]*\r?$')
}

function Test-EvalContract([string]$GoalDir) {
    return (Test-EvalContractText (Read-TextFile (Join-Path $GoalDir 'state.md')))
}

# The single ```json fence of <goal-dir>\eval-plan.md.
function Read-EvalPlan([string]$GoalDir) {
    $path = Join-Path $GoalDir 'eval-plan.md'
    $res = [pscustomobject]@{ Ok = $false; Plan = $null; Errors = @(); Path = $path }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $res.Errors = @('eval-plan.md: file not found'); return $res }
    $text = Read-TextFile $path
    $ms = [regex]::Matches($text, '(?ms)^[ \t]*```json[ \t]*\r?\n(.*?)^[ \t]*```[ \t]*\r?$')
    if ($ms.Count -eq 0) { $res.Errors = @('eval-plan.md: no json fence found'); return $res }
    if ($ms.Count -gt 1) { $res.Errors = @('eval-plan.md: more than one json fence (exactly one is allowed)'); return $res }
    $obj = $null
    try { $obj = $ms[0].Groups[1].Value | ConvertFrom-JsonText } catch { $res.Errors = @('eval-plan.md: the json fence is not valid JSON'); return $res }
    if ($null -eq $obj -or $obj -isnot [System.Management.Automation.PSCustomObject]) { $res.Errors = @('eval-plan.md: the json fence is not a JSON object'); return $res }
    $res.Ok = $true
    $res.Plan = $obj
    return $res
}

function Test-EpHas($Obj, [string]$Name) {
    if ($null -eq $Obj -or $Obj -isnot [System.Management.Automation.PSCustomObject]) { return $false }
    return ($Obj.PSObject.Properties.Name -contains $Name)
}
function Test-EpText($V) { return (($V -is [string]) -and $V.Trim().Length -gt 0) }
function Test-EpInt($V) { return (($V -is [int]) -or ($V -is [long])) }
function Test-EpNumber($V) { return (($V -is [int]) -or ($V -is [long]) -or ($V -is [double]) -or ($V -is [decimal])) }
function Test-EpArray($V) { return ($V -is [System.Array]) }

# Every string in the plan that still starts with "<" (a template placeholder), as a path list.
function Find-EpPlaceholder($V, [string]$Path) {
    $found = @()
    if ($V -is [string]) {
        if ($V.TrimStart().StartsWith('<')) { $found += $Path }
    } elseif ($V -is [System.Management.Automation.PSCustomObject]) {
        foreach ($p in $V.PSObject.Properties) { $found += @(Find-EpPlaceholder $p.Value ($Path + '.' + $p.Name)) }
    } elseif ($V -is [System.Array]) {
        $i = 0
        foreach ($x in $V) { $found += @(Find-EpPlaceholder $x ($Path + '[' + $i + ']')); $i++ }
    }
    return $found
}

# Missing or invalid items of a parsed plan; an empty result means the plan passes.
# Stage 'plan' checks the whole shape; 'implementation' also needs the target milestone's environment ready
# and (when mock.status is required) a recorded confirmation.
function Test-EvalPlan($Plan, [string]$Stage = 'plan', [string]$Milestone = '') {
    $e = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Plan -or $Plan -isnot [System.Management.Automation.PSCustomObject]) { return @('plan: not a JSON object') }

    if (-not (Test-EpHas $Plan 'schemaVersion')) { $e.Add('schemaVersion: missing') }
    elseif (-not ((Test-EpInt $Plan.schemaVersion) -and $Plan.schemaVersion -eq 1)) { $e.Add('schemaVersion: must be 1') }

    if (-not (Test-EpHas $Plan 'acceptance')) { $e.Add('acceptance: missing') }
    elseif (@('conditional', 'always-human') -notcontains [string]$Plan.acceptance) { $e.Add('acceptance: must be conditional or always-human') }

    # assumptions
    $assumptionIds = @{}
    if (-not (Test-EpHas $Plan 'assumptions')) { $e.Add('assumptions: missing') }
    elseif (-not (Test-EpArray $Plan.assumptions) -or $Plan.assumptions.Count -eq 0) { $e.Add('assumptions: must be a non-empty array') }
    else {
        $i = 0
        foreach ($a in $Plan.assumptions) {
            $w = "assumptions[$i]"; $i++
            if ($a -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${w}: must be an object"); continue }
            foreach ($k in @('id', 'claim', 'evidence', 'checkedAt', 'result')) {
                if (-not (Test-EpHas $a $k)) { $e.Add("${w}.${k}: missing") }
                elseif (-not (Test-EpText $a.$k)) { $e.Add("${w}.${k}: must be a non-empty string (an assumption needs evidence and a date)") }
            }
            if (-not (Test-EpHas $a 'recheckWhen')) { $e.Add("${w}.recheckWhen: missing") }
            elseif ($a.recheckWhen -isnot [string]) { $e.Add("${w}.recheckWhen: must be a string") }
            if ((Test-EpHas $a 'id') -and (Test-EpText $a.id)) {
                if ($assumptionIds.ContainsKey([string]$a.id)) { $e.Add("${w}.id: duplicate id '$($a.id)'") } else { $assumptionIds[[string]$a.id] = $true }
            }
        }
    }

    # criteria
    $criteriaIds = @{}
    $requiredIds = @{}
    if (-not (Test-EpHas $Plan 'criteria')) { $e.Add('criteria: missing') }
    elseif (-not (Test-EpArray $Plan.criteria) -or $Plan.criteria.Count -eq 0) { $e.Add('criteria: must be a non-empty array') }
    else {
        $i = 0
        foreach ($c in $Plan.criteria) {
            $w = "criteria[$i]"; $i++
            if ($c -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${w}: must be an object"); continue }
            foreach ($k in @('id', 'command', 'expect')) {
                if (-not (Test-EpHas $c $k)) { $e.Add("${w}.${k}: missing") }
                elseif (-not (Test-EpText $c.$k)) { $e.Add("${w}.${k}: must be a non-empty string") }
            }
            if (-not (Test-EpHas $c 'frameCriterion')) { $e.Add("${w}.frameCriterion: missing") }
            elseif (-not ((Test-EpText $c.frameCriterion) -or (Test-EpInt $c.frameCriterion))) { $e.Add("${w}.frameCriterion: must be the Goal Frame criterion number") }
            if (-not (Test-EpHas $c 'required')) { $e.Add("${w}.required: missing") }
            elseif ($c.required -isnot [bool]) { $e.Add("${w}.required: must be a JSON true or false") }
            if (-not (Test-EpHas $c 'timeoutSec')) { $e.Add("${w}.timeoutSec: missing") }
            elseif (-not (Test-EpInt $c.timeoutSec)) { $e.Add("${w}.timeoutSec: must be an integer number of seconds") }
            elseif ($c.timeoutSec -lt 1 -or $c.timeoutSec -gt 600) { $e.Add("${w}.timeoutSec: must be 1 to 600 (10 minutes at most)") }
            if ((Test-EpHas $c 'id') -and (Test-EpText $c.id)) {
                $cid = [string]$c.id
                if ($criteriaIds.ContainsKey($cid)) { $e.Add("${w}.id: duplicate id '$cid'") } else { $criteriaIds[$cid] = $true }
                if ((Test-EpHas $c 'required') -and $c.required -is [bool] -and $c.required) { $requiredIds[$cid] = $true }
            }
        }
        if ($requiredIds.Count -eq 0) { $e.Add('criteria: at least one criterion must have required=true') }
    }

    # environment
    $envById = @{}
    if (-not (Test-EpHas $Plan 'environment')) { $e.Add('environment: missing') }
    elseif (-not (Test-EpArray $Plan.environment) -or $Plan.environment.Count -eq 0) { $e.Add('environment: must be a non-empty array') }
    else {
        $i = 0
        foreach ($v in $Plan.environment) {
            $w = "environment[$i]"; $i++
            if ($v -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${w}: must be an object"); continue }
            foreach ($k in @('id', 'prepare', 'probe')) {
                if (-not (Test-EpHas $v $k)) { $e.Add("${w}.${k}: missing") }
                elseif (-not (Test-EpText $v.$k)) { $e.Add("${w}.${k}: must be a non-empty string") }
            }
            if (-not (Test-EpHas $v 'status')) { $e.Add("${w}.status: missing") }
            elseif (@('planned', 'ready') -notcontains [string]$v.status) { $e.Add("${w}.status: must be planned or ready") }
            if (-not (Test-EpHas $v 'needsHuman')) { $e.Add("${w}.needsHuman: missing") }
            elseif ($v.needsHuman -isnot [bool]) { $e.Add("${w}.needsHuman: must be a JSON true or false") }
            if ((Test-EpHas $v 'probeRef') -and $v.probeRef -isnot [string]) { $e.Add("${w}.probeRef: must be a string") }
            if ((Test-EpHas $v 'id') -and (Test-EpText $v.id)) {
                $vid = [string]$v.id
                if ($envById.ContainsKey($vid)) { $e.Add("${w}.id: duplicate id '$vid'") } else { $envById[$vid] = $v }
            }
        }
    }

    # stop (sub-keys are optional; the defaults are minGain 1, plateauRuns 2, maxTrials 3)
    if (-not (Test-EpHas $Plan 'stop')) { $e.Add('stop: missing') }
    elseif ($Plan.stop -isnot [System.Management.Automation.PSCustomObject]) { $e.Add('stop: must be an object') }
    else {
        if ((Test-EpHas $Plan.stop 'minGain') -and -not ((Test-EpNumber $Plan.stop.minGain) -and $Plan.stop.minGain -ge 0)) { $e.Add('stop.minGain: must be a number >= 0') }
        foreach ($k in @('plateauRuns', 'maxTrials')) {
            if ((Test-EpHas $Plan.stop $k) -and -not ((Test-EpInt $Plan.stop.$k) -and $Plan.stop.$k -ge 1)) { $e.Add("stop.${k}: must be an integer >= 1") }
        }
    }

    # humanReview: the key and its type are required; an explicit empty array is allowed for each checkpoint
    if (-not (Test-EpHas $Plan 'humanReview')) { $e.Add('humanReview: missing (write an explicit [] for a checkpoint that needs no human review)') }
    elseif ($Plan.humanReview -isnot [System.Management.Automation.PSCustomObject]) { $e.Add('humanReview: must be an object whose values are arrays of strings') }
    else {
        foreach ($p in $Plan.humanReview.PSObject.Properties) {
            if (-not (Test-EpArray $p.Value)) { $e.Add("humanReview.$($p.Name): must be an array of strings ([] is allowed)"); continue }
            foreach ($s in $p.Value) { if ($s -isnot [string] -or -not $s.Trim()) { $e.Add("humanReview.$($p.Name): items must be non-empty strings") } }
        }
    }

    # mock
    if (-not (Test-EpHas $Plan 'mock')) { $e.Add('mock: missing') }
    elseif ($Plan.mock -isnot [System.Management.Automation.PSCustomObject]) { $e.Add('mock: must be an object') }
    else {
        $mk = $Plan.mock
        if (-not (Test-EpHas $mk 'status')) { $e.Add('mock.status: missing') }
        elseif (@('required', 'not-applicable') -notcontains [string]$mk.status) { $e.Add('mock.status: must be required or not-applicable') }
        elseif ([string]$mk.status -eq 'required') {
            if (-not ((Test-EpHas $mk 'target') -and (Test-EpText $mk.target))) { $e.Add('mock.target: required when mock.status is required') }
            if ((Test-EpHas $mk 'artifacts') -and -not (Test-EpArray $mk.artifacts)) { $e.Add('mock.artifacts: must be an array') }
            elseif (Test-EpHas $mk 'artifacts') {
                # Each element is {path, sha256} (the hash of the confirmed version). A bare path string is the old
                # form: it is still read at the plan stage (existing records), but the implementation stage needs the hash.
                $ai = 0
                foreach ($a in $mk.artifacts) {
                    $aw = "mock.artifacts[$ai]"; $ai++
                    if ($a -is [string]) { if (-not $a.Trim()) { $e.Add("${aw}: must be {path, sha256}") }; continue }
                    if ($a -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${aw}: must be {path, sha256}"); continue }
                    if (-not ((Test-EpHas $a 'path') -and (Test-EpText $a.path))) { $e.Add("${aw}.path: must be a non-empty string") }
                    if (-not (Test-EpHas $a 'sha256')) { $e.Add("${aw}.sha256: missing (the hash of the confirmed version)") }
                    elseif ($a.sha256 -isnot [string]) { $e.Add("${aw}.sha256: must be a string") }
                }
            }
            if ($Stage -eq 'implementation' -and -not ((Test-EpHas $mk 'confirmedRef') -and (Test-EpText $mk.confirmedRef))) { $e.Add('mock.confirmedRef: the mock must be confirmed with the human before implementation') }
        } else {
            if (-not ((Test-EpHas $mk 'reason') -and (Test-EpText $mk.reason))) { $e.Add('mock.reason: required when mock.status is not-applicable') }
        }
    }

    # holdout (optional)
    if (Test-EpHas $Plan 'holdout') {
        if (-not (Test-EpArray $Plan.holdout)) { $e.Add('holdout: must be an array') }
        else {
            $hid = @{}
            $i = 0
            foreach ($h in $Plan.holdout) {
                $w = "holdout[$i]"; $i++
                if ($h -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${w}: must be an object"); continue }
                foreach ($k in @('id', 'path', 'criterion')) {
                    if (-not (Test-EpHas $h $k)) { $e.Add("${w}.${k}: missing") }
                    elseif (-not (Test-EpText $h.$k)) { $e.Add("${w}.${k}: must be a non-empty string") }
                }
                if ((Test-EpHas $h 'id') -and (Test-EpText $h.id)) {
                    if ($hid.ContainsKey([string]$h.id)) { $e.Add("${w}.id: duplicate id '$($h.id)'") } else { $hid[[string]$h.id] = $true }
                }
            }
        }
    }

    # milestones
    $msNames = @()
    if (-not (Test-EpHas $Plan 'milestones')) { $e.Add('milestones: missing') }
    elseif ($Plan.milestones -isnot [System.Management.Automation.PSCustomObject] -or @($Plan.milestones.PSObject.Properties).Count -eq 0) { $e.Add('milestones: must be a non-empty object keyed by <n>-<name>') }
    else {
        foreach ($p in $Plan.milestones.PSObject.Properties) {
            $msNames += $p.Name
            $m = $p.Value
            $w = "milestones.$($p.Name)"
            if ($m -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${w}: must be an object"); continue }
            if (-not (Test-EpHas $m 'criteria')) { $e.Add("${w}.criteria: missing") }
            elseif (-not (Test-EpArray $m.criteria) -or $m.criteria.Count -eq 0) { $e.Add("${w}.criteria: must be a non-empty array of criteria ids") }
            else {
                $hasRequired = $false
                foreach ($id in $m.criteria) {
                    if ($id -isnot [string] -or -not $criteriaIds.ContainsKey($id)) { $e.Add("${w}.criteria: unknown criteria id '$id'") }
                    elseif ($requiredIds.ContainsKey($id)) { $hasRequired = $true }
                }
                if (-not $hasRequired) { $e.Add("${w}.criteria: at least one required criterion is needed") }
            }
            if (-not (Test-EpHas $m 'environment')) { $e.Add("${w}.environment: missing") }
            elseif (-not (Test-EpArray $m.environment) -or $m.environment.Count -eq 0) { $e.Add("${w}.environment: must be a non-empty array of environment ids") }
            else {
                foreach ($id in $m.environment) {
                    if ($id -isnot [string] -or -not $envById.ContainsKey($id)) { $e.Add("${w}.environment: unknown environment id '$id'") }
                }
            }
            if (-not (Test-EpHas $m 'operations')) { $e.Add("${w}.operations: missing") }
            elseif (-not (Test-EpArray $m.operations)) { $e.Add("${w}.operations: must be an array of strings") }
        }
    }

    # placeholders left over from the template
    foreach ($pp in @(Find-EpPlaceholder $Plan 'plan')) { $e.Add("${pp}: still a template placeholder (starts with '<')") }

    # implementation stage: the target milestone's environment must be ready
    if ($Stage -eq 'implementation') {
        if (-not $Milestone) { $e.Add('milestone: the implementation stage needs the target milestone') }
        elseif ($msNames.Count -gt 0 -and $msNames -notcontains $Milestone) { $e.Add("milestone: '$Milestone' is not in milestones") }
        elseif ($msNames -contains $Milestone) {
            $m = $Plan.milestones.PSObject.Properties[$Milestone].Value
            if ($m -is [System.Management.Automation.PSCustomObject] -and (Test-EpHas $m 'environment') -and (Test-EpArray $m.environment)) {
                foreach ($id in $m.environment) {
                    if ($id -is [string] -and $envById.ContainsKey($id) -and (Test-EpHas $envById[$id] 'status') -and [string]$envById[$id].status -ne 'ready') {
                        $e.Add("environment '$id': status is $($envById[$id].status), it must be ready before implementation")
                    }
                }
            }
        }
    }
    return $e.ToArray()
}

# The project root a goal folder belongs to (<root>\docs\r-super-loop-powers\<slug>), '' when the path does not look so.
function Get-EvalProjectRootOfGoal([string]$GoalDir) {
    $p = ($GoalDir.TrimEnd('\', '/')) -replace '\\', '/'
    $m = [regex]::Match($p, '^(.+)/docs/r-super-loop-powers/[^/]+$')
    if ($m.Success) { return ($m.Groups[1].Value -replace '/', '\') }
    return ''
}

# True when hearing-log.md of the goal has a round heading ("## <round word> <n>") for the round the reference names
# (a text such as "<round word> 3" or "hearing-log round 3": the number after the word round / the Japanese word).
# A reference without a round number never passes. The round word in Japanese is built from code points (ASCII file).
function Test-EvalHearingRound([string]$GoalDir, [string]$Ref) {
    if (-not $Ref) { return $false }
    $jp = ConvertFrom-EvalCodePoints @(0x30E9, 0x30A6, 0x30F3, 0x30C9)
    $word = '(?:' + $jp + '|round)'
    $m = [regex]::Match($Ref, '(?i)' + $word + '[ \t]*[#:]?[ \t]*(\d+)')
    if (-not $m.Success) { return $false }
    $n = [int]$m.Groups[1].Value
    $text = Read-TextFile (Join-Path $GoalDir 'hearing-log.md')
    if (-not $text) { return $false }
    return [regex]::IsMatch($text, '(?im)^#{2,6}[ \t]+' + $word + '[ \t]*0*' + $n + '(?!\d)')
}

# The body of the hearing-log round the reference names: from its round heading up to the next round heading or the next
# "#" / "##" heading. $null when the reference names no existing round.
function Get-EvalHearingRoundBody([string]$GoalDir, [string]$Ref) {
    if (-not $Ref) { return $null }
    $jp = ConvertFrom-EvalCodePoints @(0x30E9, 0x30A6, 0x30F3, 0x30C9)
    $word = '(?:' + $jp + '|round)'
    $m = [regex]::Match($Ref, '(?i)' + $word + '[ \t]*[#:]?[ \t]*(\d+)')
    if (-not $m.Success) { return $null }
    $n = [int]$m.Groups[1].Value
    $text = Read-TextFile (Join-Path $GoalDir 'hearing-log.md')
    if (-not $text) { return $null }
    $head = '(?i)^#{2,6}[ \t]+' + $word + '[ \t]*0*' + $n + '(?!\d)'
    $anyRound = '(?i)^#{2,6}[ \t]+' + $word + '[ \t]*\d'
    $inRound = $false
    $body = New-Object System.Text.StringBuilder
    foreach ($line in ($text -split "\r?\n")) {
        if (-not $inRound) {
            if ($line -match $head) { $inRound = $true }
            continue
        }
        if ($line -match $anyRound -or $line -match '^#{1,2}[ \t]') { break }
        [void]$body.AppendLine($line)
    }
    if (-not $inRound) { return $null }
    return $body.ToString()
}

# Implementation stage, mock.status = required: the artifacts are {path, sha256} of the confirmed version and the files
# still have that hash (a mock that changed after the human confirmed it is not confirmed any more), and confirmedRef
# names a round that exists in hearing-log.md. Whether the human really approved is judged by the gate, not here.
function Test-EvalMockImplementation($Plan, [string]$GoalDir, [string]$WorkDir = '') {
    $e = New-Object System.Collections.Generic.List[string]
    $mk = Get-EvalProp $Plan 'mock'
    if ($mk -isnot [System.Management.Automation.PSCustomObject]) { return @() }
    if ([string](Get-EvalProp $mk 'status') -ne 'required') { return @() }
    if (-not $WorkDir) { $WorkDir = Get-EvalProjectRootOfGoal $GoalDir }
    $arts = Get-EvalRawProp $mk 'artifacts'
    if ($arts -isnot [System.Array] -or $arts.Count -eq 0) {
        $e.Add('mock.artifacts: a required mock needs at least one {path, sha256} (the confirmed version)')
    } else {
        $i = 0
        foreach ($a in $arts) {
            $w = "mock.artifacts[$i]"; $i++
            if ($a -isnot [System.Management.Automation.PSCustomObject]) { $e.Add("${w}: must be {path, sha256} (a bare path has no hash of the confirmed version)"); continue }
            $path = [string](Get-EvalProp $a 'path')
            $sha = [string](Get-EvalProp $a 'sha256')
            if (-not $path.Trim()) { $e.Add("${w}.path: must be a non-empty string"); continue }
            if ($sha -notmatch '^[0-9a-fA-F]{64}$') { $e.Add("${w}.sha256: must be the 64-digit SHA256 of the confirmed file"); continue }
            $full = Resolve-EvalMockArtifact $path $GoalDir $WorkDir
            if (-not $full) { $e.Add("${w}: mock file not found: $path"); continue }
            if ((Get-FileHashHex $full) -ne $sha.ToLowerInvariant()) {
                $e.Add("${w}: mock-artifact-changed: $path differs from the confirmed version (sha256); confirm the mock again with the human, record a new hearing-log round in confirmedRef and then update sha256")
            }
        }
    }
    $ref = [string](Get-EvalProp $mk 'confirmedRef')
    if ($ref.Trim() -and -not (Test-EvalHearingRound $GoalDir $ref)) {
        $e.Add("mock.confirmedRef: no round heading in hearing-log.md matches '$ref' (the reference must point at a recorded hearing-log round)")
    } elseif ($ref.Trim() -and $arts -is [System.Array]) {
        # the confirmation record must carry the fingerprint of the mock as it is now (a stale round cannot be reused)
        $body = Get-EvalHearingRoundBody $GoalDir $ref
        if ($null -ne $body) {
            $bodyLower = $body.ToLowerInvariant()
            foreach ($a in $arts) {
                if ($a -isnot [System.Management.Automation.PSCustomObject]) { continue }
                $sha = [string](Get-EvalProp $a 'sha256')
                if ($sha -notmatch '^[0-9a-fA-F]{64}$') { continue }
                if (-not $bodyLower.Contains($sha.ToLowerInvariant())) {
                    $e.Add("mock.confirmedRef: mock-confirmation-stale: the hearing-log round '$ref' does not record the current SHA256 of $([string](Get-EvalProp $a 'path')); show the mock to the human again, write the mock path and its SHA256 in a new round and point confirmedRef at it")
                }
            }
        }
    }
    return $e.ToArray()
}

# Read + structural check + (implementation) the probe evidence files. This is the one place that every
# entry point calls, so the checks are not copied around. Returns string[] (empty = pass).
function Get-EvalPlanErrors([string]$GoalDir, [string]$Stage, [string]$Milestone) {
    $r = Read-EvalPlan $GoalDir
    if (-not $r.Ok) { return @($r.Errors) }
    $errs = @(Test-EvalPlan $r.Plan $Stage $Milestone)
    if ($Stage -ne 'implementation') { return $errs }
    $plan = $r.Plan
    $errs += @(Test-EvalMockImplementation $plan $GoalDir)
    if (-not ((Test-EpHas $plan 'milestones') -and $plan.milestones -is [System.Management.Automation.PSCustomObject] -and $Milestone)) { return $errs }
    $mp = $plan.milestones.PSObject.Properties[$Milestone]
    if ($null -eq $mp -or $mp.Value -isnot [System.Management.Automation.PSCustomObject] -or -not (Test-EpHas $mp.Value 'environment') -or -not (Test-EpArray $mp.Value.environment)) { return $errs }
    if (-not (Test-EpArray $plan.environment)) { return $errs }
    foreach ($id in $mp.Value.environment) {
        foreach ($v in $plan.environment) {
            if ($v -isnot [System.Management.Automation.PSCustomObject] -or -not (Test-EpHas $v 'id') -or [string]$v.id -ne [string]$id) { continue }
            if (-not ((Test-EpHas $v 'status') -and [string]$v.status -eq 'ready')) { continue }
            $w = "environment '$id'"
            if (-not ((Test-EpHas $v 'probeRef') -and (Test-EpText $v.probeRef))) { $errs += "${w}: status is ready but probeRef (the probe evidence file) is empty"; continue }
            $ref = [string]$v.probeRef
            $evPath = $ref
            if (-not [System.IO.Path]::IsPathRooted($evPath)) { $evPath = Join-Path $GoalDir $ref }
            if (-not (Test-Path -LiteralPath $evPath -PathType Leaf)) { $errs += "${w}: probeRef file not found: $ref"; continue }
            $ev = $null
            try { $ev = (Read-TextFile $evPath) | ConvertFrom-JsonText } catch { $ev = $null }
            if ($null -eq $ev -or $ev -isnot [System.Management.Automation.PSCustomObject]) { $errs += "${w}: probeRef file is not a JSON object: $ref"; continue }
            if (-not ((Test-EpHas $ev 'envId') -and [string]$ev.envId -eq [string]$id)) { $errs += "${w}: probeRef evidence is for another environment (envId)" }
            if (-not ((Test-EpHas $ev 'probeHash') -and (Test-EpHas $v 'probe') -and [string]$ev.probeHash -eq (Get-StringHashHex ([string]$v.probe)))) { $errs += "${w}: probeRef evidence does not match the current probe command (probeHash)" }
            if (-not ((Test-EpHas $ev 'at') -and (Test-EpText $ev.at))) { $errs += "${w}: probeRef evidence has no date (at)" }
            if (-not ((Test-EpHas $ev 'exitCode') -and (Test-EpInt $ev.exitCode) -and $ev.exitCode -eq 0)) { $errs += "${w}: probeRef evidence is not a success (exitCode must be 0)" }
            if (-not ((Test-EpHas $ev 'outputPath') -and (Test-EpText $ev.outputPath))) { $errs += "${w}: probeRef evidence has no output path (outputPath)" }
            else {
                $op = [string]$ev.outputPath
                if (-not [System.IO.Path]::IsPathRooted($op)) { $op = Join-Path $GoalDir $op }
                if (-not (Test-Path -LiteralPath $op -PathType Leaf)) { $errs += "${w}: probeRef output file not found: $($ev.outputPath)" }
            }
        }
    }
    return $errs
}

# =====================================================================================================
# M2: fingerprint of the artifact, run history, stop verdict. ASCII only. The only side effects here are
# reading files and running git (read-only); nothing from the plan is executed here (eval-run.ps1 does that).
# =====================================================================================================

# The goal records (docs/r-super-loop-powers/) are not part of the artifact: saving a run, an output or a gate
# decision must not invalidate the evidence that was just made.
$script:EvalFingerprintExclude = 'docs/r-super-loop-powers/'

# Property of a PSCustomObject or a hashtable; $null when absent.
function Get-EvalProp($Obj, [string]$Name) {
    if ($null -eq $Obj) { return $null }
    if ($Obj -is [System.Collections.IDictionary]) { if ($Obj.Contains($Name)) { return $Obj[$Name] }; return $null }
    $pp = $Obj.PSObject.Properties[$Name]
    if ($null -ne $pp) { return $pp.Value }
    return $null
}

function Get-EvalCount($Obj, [string]$Name) {
    $v = Get-EvalProp $Obj $Name
    if ($null -eq $v) { return 0 }
    try { return [int]$v } catch { return 0 }
}

# Runs git (read-only use) and returns @{ Out; Err; Code }. stdout is decoded as UTF-8 so that NUL-separated
# paths with Japanese characters or spaces survive.
function Invoke-EvalGit([string]$WorkDir, [string[]]$GitArgs) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'git'
    $psi.Arguments = ConvertTo-ArgLine (@('-C', $WorkDir) + $GitArgs)
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $enc = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardOutputEncoding = $enc
    $psi.StandardErrorEncoding = $enc
    $p = [System.Diagnostics.Process]::Start($psi)
    $errTask = $p.StandardError.ReadToEndAsync()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    return @{ Out = $out; Err = $errTask.Result; Code = $p.ExitCode }
}

# Fingerprint of the artifact in WorkDir: the content hash of every tracked and untracked (not ignored) file,
# with deleted tracked files marked. HEAD is NOT part of it: committing without changing any content gives the
# same fingerprint. docs/r-super-loop-powers/ is left out. Throws when git or a hash fails: an unreadable state
# must never become an "empty" fingerprint that looks like "nothing changed".
function Get-ArtifactFingerprint([string]$WorkDir) {
    if (-not (Test-Path -LiteralPath $WorkDir -PathType Container)) { throw "fingerprint: WorkDir does not exist: $WorkDir" }
    $WorkDir = (Resolve-Path -LiteralPath $WorkDir).Path
    $r = Invoke-EvalGit $WorkDir @('ls-files', '-z', '--cached', '--others', '--exclude-standard')
    if ($r.Code -ne 0) { throw "fingerprint: git ls-files failed (exit $($r.Code)): $($r.Err.Trim())" }
    $seen = @{}
    foreach ($rel in $r.Out.Split([char]0)) {
        if (-not $rel) { continue }
        if ($rel.StartsWith($script:EvalFingerprintExclude)) { continue }
        $seen[$rel] = $true
    }
    $paths = [string[]]@($seen.Keys)
    [Array]::Sort($paths, [System.StringComparer]::Ordinal)
    $sb = New-Object System.Text.StringBuilder
    foreach ($rel in $paths) {
        $full = Join-Path $WorkDir ($rel -replace '/', '\')
        if (Test-Path -LiteralPath $full -PathType Leaf) { $h = Get-FileHashHex $full }
        elseif (Test-Path -LiteralPath $full -PathType Container) { $h = 'dir' }
        else { $h = 'deleted' }
        [void]$sb.Append($rel).Append([char]0).Append($h).Append("`n")
    }
    return (Get-StringHashHex ("fp1`n" + $sb.ToString()))
}

# The stop thresholds with their defaults (minGain 1, plateauRuns 2, maxTrials 3).
function Get-EvalStopSettings($Stop) {
    $s = @{ MinGain = 1.0; PlateauRuns = 2; MaxTrials = 3 }
    $v = Get-EvalProp $Stop 'minGain'; if ($null -ne $v) { $s.MinGain = [double]$v }
    $v = Get-EvalProp $Stop 'plateauRuns'; if ($null -ne $v) { $s.PlateauRuns = [int]$v }
    $v = Get-EvalProp $Stop 'maxTrials'; if ($null -ne $v) { $s.MaxTrials = [int]$v }
    return $s
}

# Verdict for one series. $History = the runs of one milestone and one criteriaHash in order (the run just
# measured is the last element); each needs score / requiredPassed / requiredTotal / incompleteCount.
# Order: not measured completely -> incomplete; every required criterion passed -> pass; stagnation ->
# plateau; trial limit -> max-trials; otherwise continue. Incomplete runs are not measurements: they take no
# part in the stagnation count or the trial count.
function Get-StopVerdict($History, $Stop) {
    $cfg = Get-EvalStopSettings $Stop
    $h = @($History | Where-Object { $null -ne $_ })
    if ($h.Count -eq 0) { return 'incomplete' }
    $last = $h[$h.Count - 1]
    if ((Get-EvalCount $last 'incompleteCount') -gt 0) { return 'incomplete' }
    $rt = Get-EvalCount $last 'requiredTotal'
    if ($rt -gt 0 -and (Get-EvalCount $last 'requiredPassed') -ge $rt) { return 'pass' }
    $valid = @($h | Where-Object { (Get-EvalCount $_ 'incompleteCount') -eq 0 })
    $best = $null
    $stag = 0
    foreach ($r in $valid) {
        $sc = [double](Get-EvalProp $r 'score')
        if ($null -eq $best) { $best = $sc; continue }
        # the first run has no stagnation; later runs stagnate when they gain less than minGain over the best so far
        if (($sc - $best) -lt ($cfg.MinGain - 1e-9)) { $stag++ } else { $stag = 0 }
        if ($sc -gt $best) { $best = $sc }
    }
    if ($stag -ge $cfg.PlateauRuns) { return 'plateau' }
    if ($valid.Count -ge $cfg.MaxTrials) { return 'max-trials' }
    return 'continue'
}

function ConvertTo-EvalCanon($V) {
    if ($null -eq $V) { return '' }
    if ($V -is [bool]) { if ($V) { return 'true' } else { return 'false' } }
    if (($V -is [int]) -or ($V -is [long]) -or ($V -is [double]) -or ($V -is [decimal])) { return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0}', $V) }
    return [string]$V
}

# The criteria, environments and holdouts a milestone uses, resolved from the plan.
function Get-EvalMilestoneItems($Plan, [string]$Milestone) {
    $res = [pscustomobject]@{ Found = $false; Criteria = @(); Environment = @(); Holdout = @() }
    $ms = Get-EvalProp $Plan 'milestones'
    $m = Get-EvalProp $ms $Milestone
    if ($null -eq $m) { return $res }
    $res.Found = $true
    $crit = @()
    foreach ($id in @(Get-EvalProp $m 'criteria')) {
        foreach ($c in @(Get-EvalProp $Plan 'criteria')) { if ($null -ne $c -and [string](Get-EvalProp $c 'id') -eq [string]$id) { $crit += $c } }
    }
    $envs = @()
    foreach ($id in @(Get-EvalProp $m 'environment')) {
        foreach ($v in @(Get-EvalProp $Plan 'environment')) { if ($null -ne $v -and [string](Get-EvalProp $v 'id') -eq [string]$id) { $envs += $v } }
    }
    $hold = @()
    foreach ($hh in @(Get-EvalProp $Plan 'holdout')) {
        if ($null -eq $hh) { continue }
        foreach ($c in $crit) { if ([string](Get-EvalProp $hh 'criterion') -eq [string](Get-EvalProp $c 'id')) { $hold += $hh; break } }
    }
    $res.Criteria = $crit
    $res.Environment = $envs
    $res.Holdout = $hold
    return $res
}

# Hash of what a series is measured by: the milestone's criteria, the measuring conditions of its environments
# (id / probe / needsHuman -- not status or probeRef), the stop thresholds, and the holdout definitions together
# with the holdout file contents. Dates, "ready" updates and evidence file names are not part of it.
function Get-EvalCriteriaHash($Plan, [string]$GoalDir, [string]$Milestone) {
    $it = Get-EvalMilestoneItems $Plan $Milestone
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($c in @($it.Criteria | Sort-Object { [string](Get-EvalProp $_ 'id') })) {
        $parts = @(@('id', 'required', 'command', 'expect', 'timeoutSec', 'frameCriterion') | ForEach-Object { ConvertTo-EvalCanon (Get-EvalProp $c $_) })
        $lines.Add('criterion|' + ($parts -join '|'))
    }
    foreach ($v in @($it.Environment | Sort-Object { [string](Get-EvalProp $_ 'id') })) {
        $parts = @(@('id', 'probe', 'needsHuman') | ForEach-Object { ConvertTo-EvalCanon (Get-EvalProp $v $_) })
        $lines.Add('env|' + ($parts -join '|'))
    }
    $cfg = Get-EvalStopSettings (Get-EvalProp $Plan 'stop')
    $lines.Add(('stop|' + (ConvertTo-EvalCanon $cfg.MinGain) + '|' + (ConvertTo-EvalCanon $cfg.PlateauRuns) + '|' + (ConvertTo-EvalCanon $cfg.MaxTrials)))
    foreach ($hh in @($it.Holdout | Sort-Object { [string](Get-EvalProp $_ 'id') })) {
        $p = [string](Get-EvalProp $hh 'path')
        $content = 'missing'
        $full = $null
        try { $full = Join-Path $GoalDir $p } catch { $full = $null }
        if ($full -and (Test-Path -LiteralPath $full -PathType Leaf)) { $content = Get-FileHashHex $full }
        $lines.Add(('holdout|' + (ConvertTo-EvalCanon (Get-EvalProp $hh 'id')) + '|' + $p + '|' + (ConvertTo-EvalCanon (Get-EvalProp $hh 'criterion')) + '|' + $content))
    }
    return (Get-StringHashHex ("crit1`n" + ($lines.ToArray() -join "`n")))
}

function Get-EvalRunsDir([string]$GoalDir, [string]$Milestone) {
    return (Join-Path (Join-Path $GoalDir 'eval-runs') $Milestone)
}

# The counted run records of a milestone (eval-runs/<milestone>/<n>.json), ordered by run number. A damaged
# record throws: it must not be skipped silently. Callers wrap the result in @(...).
function Get-EvalRuns([string]$GoalDir, [string]$Milestone) {
    $dir = Get-EvalRunsDir $GoalDir $Milestone
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { return @() }
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -Filter '*.json')) {
        if ($f.BaseName -notmatch '^\d+$') { continue }
        $o = $null
        try { $o = (Read-TextFile $f.FullName) | ConvertFrom-JsonText } catch { $o = $null }
        if ($null -eq $o -or $o -isnot [System.Management.Automation.PSCustomObject]) { throw "eval run record is damaged: $($f.FullName)" }
        $items.Add($o)
    }
    return @($items.ToArray() | Sort-Object { [int]$_.run })
}

# Resume permissions: JSON fences in <goal-dir>\decisions.md of the form
#   { "evalResume": [ { "milestone", "run", "reason", "criteriaHash", "decisionRef" } ] }
function Get-EvalResumeEntries([string]$GoalDir) {
    $text = Read-TextFile (Join-Path $GoalDir 'decisions.md')
    $entries = New-Object System.Collections.Generic.List[object]
    if (-not $text) { return @() }
    foreach ($m in [regex]::Matches($text, '(?ms)^[ \t]*```json[ \t]*\r?\n(.*?)^[ \t]*```[ \t]*\r?$')) {
        $o = $null
        try { $o = $m.Groups[1].Value | ConvertFrom-JsonText } catch { continue }
        if ($o -isnot [System.Management.Automation.PSCustomObject]) { continue }
        foreach ($e in @(Get-EvalProp $o 'evalResume')) { if ($null -ne $e) { $entries.Add($e) } }
    }
    return @($entries.ToArray())
}

# True when decisions.md has a machine entry that names exactly this stop run (milestone, run number, reason,
# criteriaHash) and carries a B-4 decision reference.
function Test-EvalResumePermitted([string]$GoalDir, $StopRun) {
    foreach ($e in @(Get-EvalResumeEntries $GoalDir)) {
        if ([string](Get-EvalProp $e 'milestone') -ne [string](Get-EvalProp $StopRun 'milestone')) { continue }
        if ([string](Get-EvalProp $e 'run') -ne [string](Get-EvalProp $StopRun 'run')) { continue }
        if ([string](Get-EvalProp $e 'reason') -ne [string](Get-EvalProp $StopRun 'verdict')) { continue }
        if ([string](Get-EvalProp $e 'criteriaHash') -ne [string](Get-EvalProp $StopRun 'criteriaHash')) { continue }
        if (-not (Test-EpText (Get-EvalProp $e 'decisionRef'))) { continue }
        return $true
    }
    return $false
}

# State of one milestone's evaluation series, for eval-run.ps1 and the resume packet.
function Get-EvalMilestoneStatus([string]$GoalDir, [string]$Milestone) {
    $runs = @(Get-EvalRuns $GoalDir $Milestone)
    $st = [pscustomobject]@{
        Milestone = $Milestone; RunCount = $runs.Count; Latest = $null; Verdict = ''; Trial = 0
        Stopped = $false; Permitted = $false; PreviousSeries = $null; SeriesRuns = @()
    }
    if ($runs.Count -eq 0) { return $st }
    $latest = $runs[$runs.Count - 1]
    $h = [string]$latest.criteriaHash
    $series = @($runs | Where-Object { [string]$_.criteriaHash -eq $h })
    $st.Latest = $latest
    $st.Verdict = [string]$latest.verdict
    $st.Trial = Get-EvalCount $latest 'trial'
    $st.SeriesRuns = $series
    $st.PreviousSeries = Get-EvalProp $series[0] 'previousSeries'
    if (@('plateau', 'max-trials') -contains $st.Verdict) {
        $st.Stopped = $true
        $st.Permitted = (Test-EvalResumePermitted $GoalDir $latest)
    }
    return $st
}

# =====================================================================================================
# M3: acceptance helpers (gate verdict, checkpoint scope, agreement hashes, acceptance record, post report).
# ASCII only: Japanese words that must be matched are built from code points. Read-only apart from git reads.
# =====================================================================================================

# Like Get-EvalProp, but a one-element or empty array stays an array (a function return unrolls it otherwise).
function Get-EvalRawProp($Obj, [string]$Name) {
    if ($null -eq $Obj) { return $null }
    $v = $null
    if ($Obj -is [System.Collections.IDictionary]) { if ($Obj.Contains($Name)) { $v = $Obj[$Name] } }
    else { $pp = $Obj.PSObject.Properties[$Name]; if ($null -ne $pp) { $v = $pp.Value } }
    return ,$v
}

function ConvertFrom-EvalCodePoints([int[]]$Codes) { return (-join ($Codes | ForEach-Object { [char]$_ })) }

# Key-order independent JSON text: object keys sorted (ordinal), arrays keep their order. Used for hashes, so
# that reformatting or reordering keys never invalidates an agreement, but changing a value does.
function ConvertTo-EvalCanonJson($V) {
    if ($null -eq $V) { return 'null' }
    if ($V -is [bool]) { if ($V) { return 'true' } else { return 'false' } }
    if ($V -is [string]) {
        $s = $V.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n').Replace("`t", '\t')
        return ('"' + $s + '"')
    }
    if (($V -is [int]) -or ($V -is [long]) -or ($V -is [double]) -or ($V -is [decimal]) -or ($V -is [single])) {
        return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0}', $V)
    }
    if ($V -is [System.Collections.IDictionary]) {
        $keys = [string[]]@($V.Keys | ForEach-Object { [string]$_ })
        [Array]::Sort($keys, [System.StringComparer]::Ordinal)
        $parts = @()
        foreach ($k in $keys) { $parts += ((ConvertTo-EvalCanonJson $k) + ':' + (ConvertTo-EvalCanonJson $V[$k])) }
        return ('{' + ($parts -join ',') + '}')
    }
    if ($V -is [System.Management.Automation.PSCustomObject]) {
        $keys = [string[]]@($V.PSObject.Properties | ForEach-Object { $_.Name })
        [Array]::Sort($keys, [System.StringComparer]::Ordinal)
        $parts = @()
        foreach ($k in $keys) { $parts += ((ConvertTo-EvalCanonJson $k) + ':' + (ConvertTo-EvalCanonJson $V.PSObject.Properties[$k].Value)) }
        return ('{' + ($parts -join ',') + '}')
    }
    if ($V -is [System.Collections.IEnumerable]) {
        $parts = @()
        foreach ($x in $V) { $parts += (ConvertTo-EvalCanonJson $x) }
        return ('[' + ($parts -join ',') + ']')
    }
    return (ConvertTo-EvalCanonJson ([string]$V))
}

# "- <key>: value" of a state.md text ('' when absent).
function Get-EvalStateField([string]$Text, [string]$Key) {
    if (-not $Text) { return '' }
    $m = [regex]::Match($Text, '(?m)^\s*-\s*' + [regex]::Escape($Key) + ':[ \t]*([^\r\n]*)')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return ''
}

# Fences of a text, scanned line by line: @{ Fences = @({Lang;Body;Closed}); Unclosed = <bool> }.
function Get-EvalFences([string]$Text) {
    $res = [pscustomobject]@{ Fences = @(); Unclosed = $false }
    if (-not $Text) { return $res }
    $list = New-Object System.Collections.Generic.List[object]
    $open = $null
    $body = New-Object System.Collections.Generic.List[string]
    foreach ($line in ($Text -split "`r?`n")) {
        if ($null -eq $open) {
            $m = [regex]::Match($line, '^[ \t]*(`{3,})[ \t]*([A-Za-z0-9_+-]*)[ \t]*$')
            if ($m.Success) { $open = $m.Groups[2].Value.ToLowerInvariant(); $body.Clear() }
        } else {
            if ([regex]::IsMatch($line, '^[ \t]*`{3,}[ \t]*$')) {
                $list.Add([pscustomobject]@{ Lang = $open; Body = ($body.ToArray() -join "`n"); Closed = $true })
                $open = $null
            } else { $body.Add($line) }
        }
    }
    if ($null -ne $open) {
        $list.Add([pscustomobject]@{ Lang = $open; Body = ($body.ToArray() -join "`n"); Closed = $false })
        $res.Unclosed = $true
    }
    $res.Fences = @($list.ToArray())
    return $res
}

# The last json fence of a file as an object: @{ Ok; Object; Reason }. Only the last json fence is read; a file whose
# last json fence is broken, or that ends inside an unclosed fence, is "unknown" -- an earlier fence, prose or a
# legend never stands in for it.
function Read-EvalLastJson([string]$Path) {
    $res = [pscustomobject]@{ Ok = $false; Object = $null; Reason = '' }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $res.Reason = 'file not found'; return $res }
    $fz = Get-EvalFences (Read-TextFile $Path)
    if ($fz.Unclosed) { $res.Reason = 'a code fence is not closed'; return $res }
    $js = @($fz.Fences | Where-Object { $_.Lang -eq 'json' })
    if ($js.Count -eq 0) { $res.Reason = 'no json fence (machine field)'; return $res }
    $obj = $null
    try { $obj = $js[$js.Count - 1].Body | ConvertFrom-JsonText } catch { $res.Reason = 'the last json fence is not valid JSON'; return $res }
    if ($null -eq $obj -or $obj -isnot [System.Management.Automation.PSCustomObject]) { $res.Reason = 'the last json fence is not a JSON object'; return $res }
    $res.Ok = $true
    $res.Object = $obj
    return $res
}

# B-6 machine field of a gate decision file. Verdict etc. are '' unless the value is one of the allowed words.
function Read-GateVerdict([string]$GateFile) {
    $res = [pscustomobject]@{ Ok = $false; Reason = ''; Verdict = ''; AgreementDiff = ''; Irreversible = ''; Checkpoint = ''
        AgreementVersion = $null; Evidence = @(); EvidenceHashes = $null; Path = $GateFile }
    $r = Read-EvalLastJson $GateFile
    if (-not $r.Ok) { $res.Reason = $r.Reason; return $res }
    $o = $r.Object
    $v = Get-EvalProp $o 'verdict'
    if (($v -is [string]) -and (@('PASS', 'REVISE', 'REPLAN', 'BLOCKED') -ccontains $v)) { $res.Verdict = $v }
    $x = Get-EvalProp $o 'agreementDiff'
    if (($x -is [string]) -and (@('none', 'present', 'unknown') -ccontains $x)) { $res.AgreementDiff = $x }
    $x = Get-EvalProp $o 'irreversible'
    if (($x -is [string]) -and (@('none', 'present', 'unknown') -ccontains $x)) { $res.Irreversible = $x }
    $c = Get-EvalProp $o 'checkpoint'
    if (($c -is [string]) -and $c.Trim()) { $res.Checkpoint = $c.Trim() }
    $av = Get-EvalProp $o 'agreementVersion'
    if (($av -is [int]) -or ($av -is [long])) { $res.AgreementVersion = [int]$av }
    $ev = (Get-EvalRawProp $o 'evidence')
    if (($ev -is [System.Array]) -and (@($ev | Where-Object { $_ -isnot [string] }).Count -eq 0)) { $res.Evidence = @($ev) }
    $eh = Get-EvalProp $o 'evidenceHashes'
    if ($eh -is [System.Management.Automation.PSCustomObject]) { $res.EvidenceHashes = $eh }
    $res.Ok = $true
    return $res
}

function ConvertTo-EvalRel([string]$Path, [string]$GoalDir) {
    $p = ([string]$Path).Trim() -replace '\\', '/'
    $base = ($GoalDir.TrimEnd('\', '/') -replace '\\', '/') + '/'
    if ($p.StartsWith($base, [System.StringComparison]::OrdinalIgnoreCase)) { $p = $p.Substring($base.Length) }
    while ($p.StartsWith('./')) { $p = $p.Substring(2) }
    return $p
}

function Get-EvalNumPrefix([string]$Name) {
    $m = [regex]::Match($Name, '^(\d+)-')
    if ($m.Success) { return [int]$m.Groups[1].Value }
    return $null
}

# The milestones a checkpoint covers: the humanReview keys are the checkpoint boundaries and the milestones keys
# the work order; the scope is every milestone numbered after the previous checkpoint up to this one.
function Get-EvalCheckpointScope($Plan, [string]$Checkpoint) {
    $r = [pscustomobject]@{ Ok = $false; Error = ''; Scope = @(); HumanReviewKeys = @(); MilestoneKeys = @(); Previous = '' }
    if (-not $Checkpoint) { $r.Error = 'checkpoint name is empty'; return $r }
    $hr = Get-EvalProp $Plan 'humanReview'
    $ms = Get-EvalProp $Plan 'milestones'
    if ($hr -isnot [System.Management.Automation.PSCustomObject]) { $r.Error = 'humanReview is missing'; return $r }
    if ($ms -isnot [System.Management.Automation.PSCustomObject]) { $r.Error = 'milestones is missing'; return $r }
    $hrKeys = @($hr.PSObject.Properties | ForEach-Object { $_.Name })
    $msKeys = @($ms.PSObject.Properties | ForEach-Object { $_.Name })
    $r.HumanReviewKeys = $hrKeys
    $r.MilestoneKeys = $msKeys
    if ($hrKeys -notcontains $Checkpoint) { $r.Error = "checkpoint '$Checkpoint' is not a key of humanReview"; return $r }
    if ($msKeys -notcontains $Checkpoint) { $r.Error = "checkpoint '$Checkpoint' is not a key of milestones"; return $r }
    $seen = @{}
    foreach ($k in $msKeys) {
        $n = Get-EvalNumPrefix $k
        if ($null -eq $n) { $r.Error = "milestone key '$k' has no number prefix (<n>-<name>)"; return $r }
        if ($seen.ContainsKey($n)) { $r.Error = "milestone number $n is used twice"; return $r }
        $seen[$n] = $true
    }
    $seenH = @{}
    foreach ($k in $hrKeys) {
        $n = Get-EvalNumPrefix $k
        if ($null -eq $n) { $r.Error = "humanReview key '$k' has no number prefix (<n>-<name>)"; return $r }
        if ($seenH.ContainsKey($n)) { $r.Error = "humanReview number $n is used twice"; return $r }
        $seenH[$n] = $true
    }
    $tn = Get-EvalNumPrefix $Checkpoint
    $prevNum = 0
    foreach ($k in $hrKeys) { $n = Get-EvalNumPrefix $k; if ($n -lt $tn -and $n -gt $prevNum) { $prevNum = $n; $r.Previous = $k } }
    $scope = @($msKeys | Where-Object { $n = Get-EvalNumPrefix $_; $n -gt $prevNum -and $n -le $tn } | Sort-Object { Get-EvalNumPrefix $_ })
    if ($scope.Count -eq 0) { $r.Error = 'the checkpoint covers no milestone'; return $r }
    $r.Scope = $scope
    $r.Ok = $true
    return $r
}

# --- agreement (agreement/<n>/) --------------------------------------------------------------------------

function Get-EvalAgreementDir([string]$GoalDir) { return (Join-Path $GoalDir 'agreement') }

# Existing agreement versions, ascending numbers.
function Get-EvalAgreementVersions([string]$GoalDir) {
    $d = Get-EvalAgreementDir $GoalDir
    if (-not (Test-Path -LiteralPath $d -PathType Container)) { return @() }
    $v = @(Get-ChildItem -LiteralPath $d -Directory | Where-Object { $_.Name -match '^\d+$' } | ForEach-Object { [int]$_.Name })
    return @($v | Sort-Object)
}

# Where a mock artifact is: relative to the goal dir first, then to the work dir. $null when not found.
function Resolve-EvalMockArtifact([string]$Path, [string]$GoalDir, [string]$WorkDir) {
    if (-not $Path) { return $null }
    if ([System.IO.Path]::IsPathRooted($Path)) { if (Test-Path -LiteralPath $Path -PathType Leaf) { return $Path }; return $null }
    foreach ($b in @($GoalDir, $WorkDir)) {
        if (-not $b) { continue }
        $p = Join-Path $b $Path
        if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
    }
    return $null
}

# The agreement hashes of a plan: criteria / humanReview / acceptance / stop / operations / environment / mock / scope.
# Dates, ready updates and evidence file names are not part of any of them.
function Get-EvalAgreementHashes($Plan, [string]$GoalDir, [string]$WorkDir) {
    $h = [ordered]@{}
    $msObj = Get-EvalProp $Plan 'milestones'
    $msProps = @()
    if ($msObj -is [System.Management.Automation.PSCustomObject]) { $msProps = @($msObj.PSObject.Properties) }

    $crit = @(@(Get-EvalProp $Plan 'criteria') | Where-Object { $null -ne $_ } | Sort-Object { [string](Get-EvalProp $_ 'id') })
    $mc = [ordered]@{}
    foreach ($p in $msProps) { $mc[$p.Name] = @(@(Get-EvalProp $p.Value 'criteria') | ForEach-Object { [string]$_ } | Sort-Object) }
    $hold = @()
    foreach ($x in @(@(Get-EvalProp $Plan 'holdout') | Where-Object { $null -ne $_ } | Sort-Object { [string](Get-EvalProp $_ 'id') })) {
        $content = 'missing'
        $hp = [string](Get-EvalProp $x 'path')
        if ($hp) { try { $full = Join-Path $GoalDir $hp; if (Test-Path -LiteralPath $full -PathType Leaf) { $content = Get-FileHashHex $full } } catch { $content = 'missing' } }
        $hold += [ordered]@{ id = [string](Get-EvalProp $x 'id'); path = $hp; criterion = [string](Get-EvalProp $x 'criterion'); content = $content }
    }
    $h['criteria'] = Get-StringHashHex (ConvertTo-EvalCanonJson ([ordered]@{ criteria = $crit; milestoneCriteria = $mc; holdout = $hold }))
    $h['humanReview'] = Get-StringHashHex (ConvertTo-EvalCanonJson (Get-EvalProp $Plan 'humanReview'))
    $h['acceptance'] = Get-StringHashHex (ConvertTo-EvalCanonJson ([string](Get-EvalProp $Plan 'acceptance')))
    $cfg = Get-EvalStopSettings (Get-EvalProp $Plan 'stop')
    $h['stop'] = Get-StringHashHex (ConvertTo-EvalCanonJson ([ordered]@{ minGain = $cfg.MinGain; plateauRuns = $cfg.PlateauRuns; maxTrials = $cfg.MaxTrials }))
    $ops = [ordered]@{}
    foreach ($p in $msProps) { $ops[$p.Name] = @(@(Get-EvalProp $p.Value 'operations') | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ }) }
    $h['operations'] = Get-StringHashHex (ConvertTo-EvalCanonJson $ops)
    $envs = @()
    foreach ($v in @(@(Get-EvalProp $Plan 'environment') | Where-Object { $null -ne $_ } | Sort-Object { [string](Get-EvalProp $_ 'id') })) {
        $envs += [ordered]@{ id = [string](Get-EvalProp $v 'id'); prepare = [string](Get-EvalProp $v 'prepare'); probe = [string](Get-EvalProp $v 'probe'); needsHuman = (Get-EvalProp $v 'needsHuman') }
    }
    $me = [ordered]@{}
    foreach ($p in $msProps) { $me[$p.Name] = @(@(Get-EvalProp $p.Value 'environment') | ForEach-Object { [string]$_ } | Sort-Object) }
    $h['environment'] = Get-StringHashHex (ConvertTo-EvalCanonJson ([ordered]@{ environment = $envs; milestoneEnvironment = $me }))
    $mock = Get-EvalProp $Plan 'mock'
    $arts = @()
    foreach ($a in @(Get-EvalProp $mock 'artifacts')) {
        if ($null -eq $a) { continue }
        $ap = [string]$a
        if ($a -is [System.Management.Automation.PSCustomObject]) { $ap = [string](Get-EvalProp $a 'path') }
        $full = Resolve-EvalMockArtifact $ap $GoalDir $WorkDir
        $sha = 'missing'
        if ($full) { $sha = Get-FileHashHex $full }
        $arts += [ordered]@{ path = $ap; sha256 = $sha }
    }
    $h['mock'] = Get-StringHashHex (ConvertTo-EvalCanonJson ([ordered]@{ status = [string](Get-EvalProp $mock 'status'); target = [string](Get-EvalProp $mock 'target'); artifacts = $arts }))
    $hrKeys = @()
    $hrObj = Get-EvalProp $Plan 'humanReview'
    if ($hrObj -is [System.Management.Automation.PSCustomObject]) { $hrKeys = @($hrObj.PSObject.Properties | ForEach-Object { $_.Name } | Sort-Object) }
    $h['scope'] = Get-StringHashHex (ConvertTo-EvalCanonJson ([ordered]@{ humanReviewKeys = $hrKeys; milestoneKeys = @($msProps | ForEach-Object { $_.Name } | Sort-Object) }))
    return $h
}

# Names of the hashes that differ between a current set and an agreed set (a name missing from the agreed set differs).
function Get-EvalHashDiff($Current, $Agreed) {
    $diff = @()
    foreach ($k in @($Current.Keys)) {
        $a = Get-EvalProp $Agreed $k
        if ($null -eq $a -or [string]$a -ne [string]$Current[$k]) { $diff += [string]$k }
    }
    return $diff
}

# Human approval of an agreement version: a json fence of <goal-dir>\decisions.md with
#   { "agreementApproval": [ { "version": 2, "approvedBy": "human", "ref": "<hearing-log round etc.>" } ] }
function Test-EvalAgreementApproved([string]$GoalDir, [int]$Version) {
    $text = Read-TextFile (Join-Path $GoalDir 'decisions.md')
    if (-not $text) { return $false }
    foreach ($f in @((Get-EvalFences $text).Fences)) {
        if ($f.Lang -ne 'json' -or -not $f.Closed) { continue }
        $o = $null
        try { $o = $f.Body | ConvertFrom-JsonText } catch { continue }
        if ($o -isnot [System.Management.Automation.PSCustomObject]) { continue }
        foreach ($e in @(Get-EvalProp $o 'agreementApproval')) {
            if ($null -eq $e) { continue }
            $ver = Get-EvalProp $e 'version'
            if ((($ver -is [int]) -or ($ver -is [long])) -and [int]$ver -eq $Version -and [string](Get-EvalProp $e 'approvedBy') -ceq 'human' -and (Test-EpText (Get-EvalProp $e 'ref'))) { return $true }
        }
    }
    return $false
}

# --- acceptance record (milestones/<checkpoint>/acceptance.md, machine field = last json fence) ------------

function Get-EvalAcceptancePath([string]$GoalDir, [string]$Checkpoint) {
    return (Join-Path (Join-Path (Join-Path $GoalDir 'milestones') $Checkpoint) 'acceptance.md')
}

# Shape check of an acceptance record. Returns @{ Found; Valid; Mode; Object; Errors }. Only the machine field
# counts: an "ACCEPT" in the prose is never read.
function Read-EvalAcceptanceRecord([string]$GoalDir, [string]$Checkpoint) {
    $path = Get-EvalAcceptancePath $GoalDir $Checkpoint
    $res = [pscustomobject]@{ Found = $false; Valid = $false; Mode = ''; Object = $null; Errors = @(); Path = $path }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $res.Errors = @("acceptance.md not found for checkpoint '$Checkpoint'"); return $res }
    $res.Found = $true
    $r = Read-EvalLastJson $path
    if (-not $r.Ok) { $res.Errors = @("acceptance.md machine field: $($r.Reason)"); return $res }
    $o = $r.Object
    $res.Object = $o
    $e = New-Object System.Collections.Generic.List[string]
    if ([string](Get-EvalProp $o 'decision') -cne 'ACCEPT') { $e.Add('decision must be ACCEPT') }
    $mode = [string](Get-EvalProp $o 'mode')
    if (@('human', 'conditional-auto') -cnotcontains $mode) { $e.Add('mode must be human or conditional-auto') }
    $res.Mode = $mode
    if ([string](Get-EvalProp $o 'checkpoint') -cne $Checkpoint) { $e.Add("checkpoint must be '$Checkpoint'") }
    $sc = (Get-EvalRawProp $o 'scope')
    if (-not (($sc -is [System.Array]) -and $sc.Count -gt 0)) { $e.Add('scope must be a non-empty array of milestones') }
    $av = Get-EvalProp $o 'agreementVersion'
    if (-not ((($av -is [int]) -or ($av -is [long])) -and $av -ge 1)) { $e.Add('agreementVersion must be an integer >= 1') }
    $evR = (Get-EvalRawProp $o 'evidence')
    if ($evR -isnot [System.Array]) { $e.Add('evidence must be an array') }
    if ($null -eq (Get-EvalProp $o 'gate')) { $e.Add('gate is missing') }
    if (-not (Test-EpText (Get-EvalProp $o 'at'))) { $e.Add('at (date) is missing') }
    if ($mode -ceq 'human') {
        if (-not (Test-EpText (Get-EvalProp $o 'answerRef'))) { $e.Add('human mode needs answerRef (a reference to the human answer)') }
        if ((Get-EvalRawProp $o 'requestIds') -isnot [System.Array]) { $e.Add('human mode needs requestIds (an array, [] allowed)') }
        if ((Get-EvalRawProp $o 'findings') -isnot [System.Array]) { $e.Add('human mode needs findings (an array, [] allowed)') }
    } elseif ($mode -ceq 'conditional-auto') {
        if ($evR -is [System.Array] -and $evR.Count -eq 0) { $e.Add('conditional-auto needs evidence') }
        if ($null -eq (Get-EvalProp $o 'evidenceHashes')) { $e.Add('conditional-auto needs evidenceHashes') }
    }
    $res.Errors = $e.ToArray()
    $res.Valid = ($e.Count -eq 0)
    return $res
}

# Post report section of human-report.md: a heading with "jigo hokoku" whose section names what was finalized,
# the AI's check result and how to revert (git revert).
function Test-EvalPostReport([string]$Text) {
    if (-not $Text) { return $false }
    $kw = ConvertFrom-EvalCodePoints @(0x4E8B, 0x5F8C, 0x5831, 0x544A)
    $lines = $Text -split "`r?`n"
    $start = -1; $level = 0
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $m = [regex]::Match($lines[$i], '^(#{1,6})[ \t]+(.*)$')
        if ($m.Success -and $m.Groups[2].Value.Contains($kw)) { $start = $i; $level = $m.Groups[1].Value.Length; break }
    }
    if ($start -lt 0) { return $false }
    $sec = New-Object System.Collections.Generic.List[string]
    for ($i = $start + 1; $i -lt $lines.Count; $i++) {
        $m = [regex]::Match($lines[$i], '^(#{1,6})[ \t]+')
        if ($m.Success -and $m.Groups[1].Value.Length -le $level) { break }
        $sec.Add($lines[$i])
    }
    $body = $sec.ToArray() -join "`n"
    $needs = @((ConvertFrom-EvalCodePoints @(0x78BA, 0x5B9A, 0x3057, 0x305F, 0x5185, 0x5BB9)), (ConvertFrom-EvalCodePoints @(0x78BA, 0x8A8D, 0x7D50, 0x679C)), (ConvertFrom-EvalCodePoints @(0x623B, 0x3057, 0x65B9)))
    foreach ($n in $needs) { if (-not $body.Contains($n)) { return $false } }
    return $body.Contains('git revert')
}

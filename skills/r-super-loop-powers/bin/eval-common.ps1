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
    try { $obj = $ms[0].Groups[1].Value | ConvertFrom-Json } catch { $res.Errors = @('eval-plan.md: the json fence is not valid JSON'); return $res }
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

# Read + structural check + (implementation) the probe evidence files. This is the one place that every
# entry point calls, so the checks are not copied around. Returns string[] (empty = pass).
function Get-EvalPlanErrors([string]$GoalDir, [string]$Stage, [string]$Milestone) {
    $r = Read-EvalPlan $GoalDir
    if (-not $r.Ok) { return @($r.Errors) }
    $errs = @(Test-EvalPlan $r.Plan $Stage $Milestone)
    if ($Stage -ne 'implementation') { return $errs }
    $plan = $r.Plan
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
            try { $ev = (Read-TextFile $evPath) | ConvertFrom-Json } catch { $ev = $null }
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

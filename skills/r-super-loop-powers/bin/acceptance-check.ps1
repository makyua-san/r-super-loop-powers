#Requires -Version 5.1
<#
  acceptance-check.ps1 -- may a Checkpoint be accepted without asking a human?  (eval-first M3)
    -Check         -GoalDir <dir> -WorkDir <root> -Checkpoint <n>-<name>
                   ROUTE: AUTO | HUMAN with COND_MODE / COND_EVAL / COND_DIFF / COND_HUMAN_REVIEW / COND_IRREVERSIBLE.
                   STATUS: OK and exit 0 even when the route is HUMAN: the caller must read "ROUTE: AUTO" itself.
    -Snapshot      -GoalDir <dir> [-WorkDir <root>] -Version <n>
                   A-8: copies goal-frame.md / eval-plan.md / the mock artifacts to agreement/<n>/ and writes
                   agreement/<n>/hashes.json. An existing version is never overwritten; version 2 and later need a
                   human approval record in decisions.md.
    -RecordAuto    -GoalDir <dir> -WorkDir <root> -Checkpoint <name>
                   Judges again right before writing; only AUTO writes milestones/<name>/acceptance.md
                   (decision ACCEPT, mode conditional-auto, machine field = the last json fence). Never replaces a file.
    -VerifyAccept  -GoalDir <dir> -WorkDir <root> -Checkpoint <name>
                   Used by loop-log.ps1 before finalization: the acceptance record must have a valid machine field, and a
                   conditional-auto record is judged again (agreement version, scope, evidence, gates).
  The meaning of the gate (is there a difference from the agreement, is anything irreversible) is judged by a new Fable
  and read here only from the last json fence of milestones/<m>/gate-decision.md. This script checks evidence, scope,
  freshness and conditions; it never decides from free text.
  ASCII only.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GoalDir,
    [string]$WorkDir = '',
    [string]$Checkpoint = '',
    [switch]$Check,
    [switch]$Snapshot,
    [switch]$RecordAuto,
    [switch]$VerifyAccept,
    [int]$Version = 0
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
. (Join-Path $PSScriptRoot 'codex-common.ps1')
. (Join-Path $PSScriptRoot 'eval-common.ps1')

function Stop-Acc([string]$Status, [string]$Reason, [string]$Next = '') {
    Write-Kv 'STATUS' $Status
    Write-Kv 'REASON' $Reason
    if ($Next) { Write-Kv 'NEXT' $Next }
    exit 1
}

$modes = @($Check, $Snapshot, $RecordAuto, $VerifyAccept) | Where-Object { $_ }
if (@($modes).Count -ne 1) { Stop-Acc 'FAILED' 'give exactly one of -Check / -Snapshot / -RecordAuto / -VerifyAccept' '' }
if (-not (Test-Path -LiteralPath $GoalDir -PathType Container)) { Stop-Acc 'FAILED' "GoalDir does not exist: $GoalDir" '' }
$GoalDir = (Resolve-Path -LiteralPath $GoalDir).Path
if ($WorkDir) {
    if (-not (Test-Path -LiteralPath $WorkDir -PathType Container)) { Stop-Acc 'FAILED' "WorkDir does not exist: $WorkDir" '' }
    $WorkDir = (Resolve-Path -LiteralPath $WorkDir).Path
}
if (-not $Snapshot -and -not $WorkDir) { Stop-Acc 'FAILED' '-WorkDir is required (the project root, a git work tree)' '' }
if (-not $Snapshot -and -not $Checkpoint) { Stop-Acc 'FAILED' '-Checkpoint is required (<n>-<name>)' '' }

$OpsWord = ConvertFrom-EvalCodePoints @(0x64CD, 0x4F5C, 0x8A18, 0x9332)   # the "operation record" heading word
$IntensityKey = ConvertFrom-EvalCodePoints @(0x5F37, 0x5EA6)
$GoalRel = 'docs/r-super-loop-powers/'

function Get-Now { return (Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz') }
function Join-Short($List, [int]$Max = 6) {
    $l = @($List)
    $t = (($l | Select-Object -First $Max) -join '; ')
    if ($l.Count -gt $Max) { $t += "; (+$($l.Count - $Max) more)" }
    return $t
}
function Get-GatePath([string]$M) { return (Join-Path (Join-Path (Join-Path $GoalDir 'milestones') $M) 'gate-decision.md') }

# Files changed since a git ref (committed or not, untracked included), without the goal records.
function Get-ChangedSince([string]$Ref) {
    $res = [pscustomobject]@{ Ok = $false; Files = @(); Error = '' }
    if (-not $Ref) { $res.Error = 'no base ref recorded at the agreement'; return $res }
    try {
        $d = Invoke-EvalGit $WorkDir @('diff', '--name-only', '-z', $Ref, '--')
        if ($d.Code -ne 0) { $res.Error = "git diff failed: $($d.Err.Trim())"; return $res }
        $u = Invoke-EvalGit $WorkDir @('ls-files', '-z', '--others', '--exclude-standard')
        if ($u.Code -ne 0) { $res.Error = "git ls-files failed: $($u.Err.Trim())"; return $res }
        $set = @{}
        foreach ($rel in (($d.Out + [string][char]0 + $u.Out).Split([char]0))) {
            if (-not $rel) { continue }
            if ($rel.StartsWith($GoalRel)) { continue }
            $set[$rel] = $true
        }
        $arr = [string[]]@($set.Keys)
        [Array]::Sort($arr, [System.StringComparer]::Ordinal)
        $res.Files = $arr
        $res.Ok = $true
    } catch { $res.Error = $_.Exception.Message }
    return $res
}

# A submission.md with a non-empty "operation record" section (what the orchestrator did outside the builder).
function Test-OpsRecord([string]$Text) {
    if (-not $Text) { return $false }
    $lines = $Text -split "`r?`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $m = [regex]::Match($lines[$i], '^(#{1,6})[ \t]+(.*)$')
        if (-not ($m.Success -and $m.Groups[2].Value.Contains($OpsWord))) { continue }
        $level = $m.Groups[1].Value.Length
        $inComment = $false
        for ($k = $i + 1; $k -lt $lines.Count; $k++) {
            $n = [regex]::Match($lines[$k], '^(#{1,6})[ \t]+')
            if (-not $inComment -and $n.Success -and $n.Groups[1].Value.Length -le $level) { break }
            # Drop HTML comments (also the inside of a multi-line comment); what is left is the written text.
            $rest = [string]$lines[$k]
            $kept = ''
            while ($rest.Length -gt 0) {
                if ($inComment) {
                    $e = $rest.IndexOf('-->')
                    if ($e -lt 0) { $rest = ''; break }
                    $rest = $rest.Substring($e + 3); $inComment = $false
                } else {
                    $s = $rest.IndexOf('<!--')
                    if ($s -lt 0) { $kept += $rest; break }
                    $kept += $rest.Substring(0, $s); $rest = $rest.Substring($s + 4); $inComment = $true
                }
            }
            $x = $kept.Trim()
            if (-not $x) { continue }
            $x = ([regex]::Replace($x, '^[-*][ \t]+', '')).Trim()
            if (-not $x) { continue }
            # A line that is only one <placeholder> is the unfilled template, not a record.
            if ([regex]::IsMatch($x, '^<[^<>]*>$')) { continue }
            return $true
        }
    }
    return $false
}

function Read-JsonFile([string]$Path) {
    $o = $null
    try { $o = (Read-TextFile $Path) | ConvertFrom-JsonText } catch { return $null }
    if ($o -is [System.Management.Automation.PSCustomObject]) { return $o }
    return $null
}

# ---------------------------------------------------------------------------------------------------------
# The judgement: every condition is computed (a problem in one does not hide the others) and every "not ok"
# carries its reason. Missing, unknown and unreadable are never treated as ok.
# ---------------------------------------------------------------------------------------------------------
function Get-AcceptanceJudgement([string]$Cp) {
    $j = [pscustomobject]@{
        Route = 'HUMAN'; Mode = 'ok'; Eval = 'not-checked'; Diff = 'not-checked'; Hr = 'not-checked'; Irr = 'unknown (not checked)'
        Reasons = (New-Object System.Collections.Generic.List[string]); HashDiff = @(); Scope = @(); AgreementVersion = 0
        Evidence = @(); EvidenceHashes = [ordered]@{}; Gates = [ordered]@{}; Changed = @(); Plan = $null
    }
    $modeP = New-Object System.Collections.Generic.List[string]
    $evalP = New-Object System.Collections.Generic.List[string]
    $diffP = New-Object System.Collections.Generic.List[string]
    $hrP = New-Object System.Collections.Generic.List[string]
    $irrPresent = New-Object System.Collections.Generic.List[string]
    $irrUnknown = New-Object System.Collections.Generic.List[string]

    if (-not (Test-EvalContract $GoalDir)) {
        $j.Mode = 'no eval-contract: the goal is not under the evaluation contract (always a human)'
        $j.Reasons.Add("COND_MODE: $($j.Mode)")
        return $j
    }
    $stateText = Read-TextFile (Join-Path $GoalDir 'state.md')
    $intensity = Get-EvalStateField $stateText $IntensityKey
    if ($intensity -cne 'MVP') { $modeP.Add("intensity is '$intensity' (only MVP may skip the human acceptance)") }

    $pr = Read-EvalPlan $GoalDir
    if (-not $pr.Ok) {
        $modeP.Add('eval-plan.md: ' + (Join-Short $pr.Errors 2))
        $j.Mode = Join-Short $modeP
        $j.Reasons.Add("COND_MODE: $($j.Mode)")
        return $j
    }
    $plan = $pr.Plan
    $j.Plan = $plan
    $perrs = @(Get-EvalPlanErrors $GoalDir 'plan' '')
    if ($perrs.Count -gt 0) { $modeP.Add('the evaluation plan is incomplete: ' + (Join-Short $perrs 2)) }
    if ([string](Get-EvalProp $plan 'acceptance') -cne 'conditional') { $modeP.Add("acceptance is '$([string](Get-EvalProp $plan 'acceptance'))' (only conditional may skip the human acceptance)") }
    if ($modeP.Count -gt 0) { $j.Mode = Join-Short $modeP }

    # scope
    $sc = Get-EvalCheckpointScope $plan $Cp
    if (-not $sc.Ok) {
        $evalP.Add('scope: ' + $sc.Error)
        $hrP.Add('scope: ' + $sc.Error)
        $diffP.Add('scope: ' + $sc.Error)
    }
    $scope = @()
    if ($sc.Ok) { $scope = @($sc.Scope); $j.Scope = $scope }

    # agreement
    $agreed = $null
    $latestV = 0
    $vers = @(Get-EvalAgreementVersions $GoalDir)
    if ($vers.Count -eq 0) { $diffP.Add('no agreement snapshot (agreement/<n>/ is made at A-8 by -Snapshot)') }
    else {
        $latestV = [int]$vers[$vers.Count - 1]
        $j.AgreementVersion = $latestV
        $agreed = Read-JsonFile (Join-Path (Join-Path (Get-EvalAgreementDir $GoalDir) "$latestV") 'hashes.json')
        if ($null -eq $agreed) { $diffP.Add("agreement/$latestV/hashes.json is missing or damaged") }
    }
    $hashDiff = @()
    try {
        $cur = Get-EvalAgreementHashes $plan $GoalDir $WorkDir
        if ($null -ne $agreed) {
            $hashDiff = @(Get-EvalHashDiff $cur $agreed)
            $j.HashDiff = $hashDiff
            if ($hashDiff.Count -gt 0) { $diffP.Add("the plan changed since agreement version ${latestV}: differs in " + ($hashDiff -join ', ')) }
            if ($hashDiff -contains 'humanReview') { $hrP.Add('humanReview differs from the agreement (it was changed or removed after the agreement)') }
        }
    } catch { $diffP.Add('agreement hashes could not be computed: ' + $_.Exception.Message) }

    # human review items of this checkpoint (the key must exist; an explicit [] is the only "nothing to review")
    $hrObj = Get-EvalProp $plan 'humanReview'
    $hrProp = $null
    if ($hrObj -is [System.Management.Automation.PSCustomObject]) { $hrProp = $hrObj.PSObject.Properties[$Cp] }
    if ($null -eq $hrProp) { if ($sc.Ok) { $hrP.Add("humanReview has no key '$Cp'") } }
    elseif (@($hrProp.Value).Count -gt 0) { $hrP.Add("humanReview['$Cp'] has $(@($hrProp.Value).Count) item(s) for a human to review") }

    # gates (every milestone of the scope, not only the last)
    $gates = [ordered]@{}
    foreach ($m in $scope) {
        $g = Read-GateVerdict (Get-GatePath $m)
        if (-not $g.Ok) {
            $diffP.Add("gate ${m}: $($g.Reason)")
            $irrUnknown.Add("gate ${m} has no readable machine field")
            continue
        }
        $gates[$m] = $g
        if ($g.Verdict -cne 'PASS') { $diffP.Add("gate ${m}: verdict is '$($g.Verdict)' (PASS is needed)") }
        if ($g.Checkpoint -cne $Cp) { $diffP.Add("gate ${m}: checkpoint is '$($g.Checkpoint)', not '$Cp'") }
        if ($g.AgreementDiff -cne 'none') { $diffP.Add("gate ${m}: agreementDiff is '$($g.AgreementDiff)' (none is needed)") }
        if ($null -eq $g.AgreementVersion -or $g.AgreementVersion -ne $latestV) { $diffP.Add("gate ${m}: agreementVersion is '$($g.AgreementVersion)', the latest agreement is $latestV") }
        if ($g.Irreversible -ceq 'present') { $irrPresent.Add("gate $m says irreversible=present") }
        elseif ($g.Irreversible -cne 'none') { $irrUnknown.Add("gate $m says irreversible='$($g.Irreversible)'") }
    }
    $j.Gates = $gates

    # evidence: the latest run of every milestone of the scope, listed by a gate with its hash
    $fp = $null
    try { $fp = Get-ArtifactFingerprint $WorkDir } catch { $evalP.Add('fingerprint unavailable: ' + $_.Exception.Message) }
    $listed = @{}
    $hashOf = @{}
    foreach ($m in @($gates.Keys)) {
        $g = $gates[$m]
        foreach ($ev in @($g.Evidence)) {
            $rel = ConvertTo-EvalRel ([string]$ev) $GoalDir
            if (-not $listed.ContainsKey($rel)) { $listed[$rel] = New-Object System.Collections.Generic.List[string] }
            $listed[$rel].Add($m)
        }
        if ($null -ne $g.EvidenceHashes) {
            foreach ($p in $g.EvidenceHashes.PSObject.Properties) { $hashOf["$m|" + (ConvertTo-EvalRel $p.Name $GoalDir)] = [string]$p.Value }
        }
    }
    $evList = New-Object System.Collections.Generic.List[string]
    foreach ($m in $scope) {
        $items = Get-EvalMilestoneItems $plan $m
        if (-not $items.Found -or @($items.Criteria).Count -eq 0) { $evalP.Add("${m}: no criteria in the plan"); continue }
        $runs = @()
        try { $runs = @(Get-EvalRuns $GoalDir $m) } catch { $evalP.Add("${m}: " + $_.Exception.Message); continue }
        if ($runs.Count -eq 0) { $evalP.Add("${m}: no evaluation run (eval-run.ps1 has not been run)"); continue }
        $latest = $runs[$runs.Count - 1]
        $rel = "eval-runs/$m/$($latest.run).json"
        if ([string](Get-EvalProp $latest 'milestone') -cne $m) { $evalP.Add("${m}: the run record names another milestone") }
        if ([string]$latest.criteriaHash -ne (Get-EvalCriteriaHash $plan $GoalDir $m)) { $evalP.Add("${m}: the latest run was measured by other criteria (criteriaHash differs)") }
        if ($null -ne $fp -and [string]$latest.fingerprint -ne $fp) { $evalP.Add("${m}: the latest run is stale (the artifact changed after it; run eval-run.ps1 again)") }
        if ([string]$latest.verdict -ne 'pass') { $evalP.Add("${m}: the latest run verdict is '$($latest.verdict)'") }
        if ((Get-EvalCount $latest 'incompleteCount') -gt 0) { $evalP.Add("${m}: the latest run is incomplete ($(@($latest.incompleteReasons) -join ', '))") }
        foreach ($c in @($items.Criteria)) {
            $cid = [string](Get-EvalProp $c 'id')
            $resItem = @(@($latest.results) | Where-Object { [string](Get-EvalProp $_ 'id') -ceq $cid }) | Select-Object -First 1
            $isReq = ((Get-EvalProp $c 'required') -eq $true)
            $tag = if ($isReq) { 'required' } else { 'optional' }
            if ($null -eq $resItem) { $evalP.Add("${m}: no result for criterion $cid ($tag)"); continue }
            if ((Get-EvalProp $resItem 'required') -ne $isReq) { $evalP.Add("${m}: criterion $cid is recorded with another required flag") }
            if (-not ((Get-EvalProp $resItem 'passed') -eq $true -and [string](Get-EvalProp $resItem 'status') -ceq 'passed')) {
                $evalP.Add("${m}: criterion $cid did not pass ($([string](Get-EvalProp $resItem 'status')), $tag)")
            }
        }
        # holdout: the newest record of this run (the run or a recheck) that included the holdout checks
        if (@($items.Holdout).Count -gt 0) {
            $cands = New-Object System.Collections.Generic.List[object]
            $cands.Add($latest)
            $cdir = Join-Path (Get-EvalRunsDir $GoalDir $m) 'checks'
            if (Test-Path -LiteralPath $cdir -PathType Container) {
                foreach ($f in @(Get-ChildItem -LiteralPath $cdir -File -Filter '*.json')) {
                    $o = Read-JsonFile $f.FullName
                    if ($null -ne $o -and [string]$o.run -eq [string]$latest.run) { $cands.Add($o) }
                }
            }
            $withH = @($cands.ToArray() | Where-Object { $hs = Get-EvalProp $_ 'holdoutSummary'; $null -ne $hs -and (Get-EvalProp $hs 'included') -eq $true -and [string]$_.fingerprint -eq [string]$latest.fingerprint -and [string]$_.criteriaHash -eq [string]$latest.criteriaHash })
            if ($withH.Count -eq 0) { $evalP.Add("${m}: the holdout checks were not run for this artifact (eval-run.ps1 -IncludeHoldout)") }
            else {
                $pick = @($withH | Sort-Object { [string]$_.at })[-1]
                foreach ($hh in @($items.Holdout)) {
                    $hid = [string](Get-EvalProp $hh 'id')
                    $hr = @(@($pick.holdoutResults) | Where-Object { [string](Get-EvalProp $_ 'id') -ceq $hid }) | Select-Object -First 1
                    if ($null -eq $hr) { $evalP.Add("${m}: holdout $hid was not run") }
                    elseif (-not ((Get-EvalProp $hr 'passed') -eq $true)) { $evalP.Add("${m}: holdout $hid did not pass ($([string](Get-EvalProp $hr 'status')))") }
                }
            }
        }
        # the gate must list this run and pin its content
        $runFile = Join-Path (Get-EvalRunsDir $GoalDir $m) "$($latest.run).json"
        $actual = Get-FileHashHex $runFile
        $evList.Add($rel)
        $j.EvidenceHashes[$rel] = $actual
        if ($gates.Count -gt 0) {
            if (-not $listed.ContainsKey($rel)) { $evalP.Add("${m}: the gate evidence does not include the latest run $rel") }
            else {
                foreach ($gm in @($listed[$rel])) {
                    $hv = $hashOf["$gm|$rel"]
                    if (-not $hv) { $evalP.Add("${m}: gate $gm lists $rel without its hash (evidenceHashes)") }
                    elseif ($hv -ne $actual) { $evalP.Add("${m}: $rel changed after gate $gm judged it (evidenceHashes differ)") }
                }
            }
        }
    }
    $j.Evidence = @($evList.ToArray())

    # irreversible operations: judged from the git diff since the agreement, the recorded operations and the gate
    $declared = @()
    $needsHumanEnvs = @()
    foreach ($m in $scope) {
        $mObj = Get-EvalProp (Get-EvalProp $plan 'milestones') $m
        $ops = Get-EvalProp $mObj 'operations'
        if ($null -ne $ops -and @($ops).Count -gt 0) { $declared += "$m declares operations" }
        foreach ($eid in @(Get-EvalProp $mObj 'environment')) {
            foreach ($v in @(Get-EvalProp $plan 'environment')) {
                if ([string](Get-EvalProp $v 'id') -ceq [string]$eid -and (Get-EvalProp $v 'needsHuman') -eq $true) { $needsHumanEnvs += "environment $eid needs a human" }
            }
        }
    }
    $baseRef = ''
    if ($null -ne $agreed) { $baseRef = [string](Get-EvalProp $agreed 'baseRef') }
    $ch = Get-ChangedSince $baseRef
    if ($ch.Ok) { $j.Changed = @($ch.Files) } else { $irrUnknown.Add('no changed-file list: ' + $ch.Error) }
    foreach ($m in $scope) {
        $sp = Join-Path (Join-Path (Join-Path $GoalDir 'milestones') $m) 'submission.md'
        if (-not (Test-OpsRecord (Read-TextFile $sp))) { $irrUnknown.Add("milestones/$m/submission.md has no operation record section") }
    }
    if ($hashDiff -contains 'operations' -or $hashDiff -contains 'environment') { $irrUnknown.Add('operations or environment differ from the agreement') }
    if ($irrPresent.Count -gt 0 -or $declared.Count -gt 0 -or $needsHumanEnvs.Count -gt 0) { $j.Irr = 'present (' + (Join-Short (@($irrPresent) + @($declared) + @($needsHumanEnvs))) + ')' }
    elseif ($irrUnknown.Count -gt 0) { $j.Irr = 'unknown (' + (Join-Short $irrUnknown) + ')' }
    else { $j.Irr = 'none' }

    if ($evalP.Count -eq 0) { $j.Eval = 'ok' } else { $j.Eval = Join-Short $evalP }
    if ($diffP.Count -eq 0) { $j.Diff = 'ok' } else { $j.Diff = Join-Short $diffP }
    if ($hrP.Count -eq 0) { $j.Hr = 'ok' } else { $j.Hr = Join-Short $hrP }
    if ($j.Mode -ne 'ok') { $j.Reasons.Add("COND_MODE: $($j.Mode)") }
    if ($j.Eval -ne 'ok') { $j.Reasons.Add("COND_EVAL: $($j.Eval)") }
    if ($j.Diff -ne 'ok') { $j.Reasons.Add("COND_DIFF: $($j.Diff)") }
    if ($j.Hr -ne 'ok') { $j.Reasons.Add("COND_HUMAN_REVIEW: $($j.Hr)") }
    if ($j.Irr -ne 'none') { $j.Reasons.Add("COND_IRREVERSIBLE: $($j.Irr)") }
    if ($j.Reasons.Count -eq 0) { $j.Route = 'AUTO' }
    return $j
}

function Write-Judgement($j, [string]$Cp) {
    Write-Kv 'ROUTE' $j.Route
    Write-Kv 'CHECKPOINT' $Cp
    Write-Kv 'SCOPE' (@($j.Scope) -join ',')
    Write-Kv 'AGREEMENT_VERSION' $j.AgreementVersion
    Write-Kv 'COND_MODE' $j.Mode
    Write-Kv 'COND_EVAL' $j.Eval
    Write-Kv 'COND_DIFF' $j.Diff
    Write-Kv 'COND_HUMAN_REVIEW' $j.Hr
    Write-Kv 'COND_IRREVERSIBLE' $j.Irr
    if (@($j.HashDiff).Count -gt 0) { Write-Kv 'HASH_DIFF' (@($j.HashDiff) -join ',') }
    Write-Kv 'CHANGED_FILES' @($j.Changed).Count
    foreach ($f in @($j.Changed | Select-Object -First 50)) { Write-Kv 'CHANGED_FILE' $f }
    foreach ($e in @($j.Evidence)) { Write-Kv 'EVIDENCE' $e }
    foreach ($r in $j.Reasons) { Write-Kv 'HUMAN_REASON' $r }
}

try {
    # ---- -Snapshot ----------------------------------------------------------------------------------
    if ($Snapshot) {
        if ($Version -lt 1) { Stop-Acc 'FAILED' '-Snapshot needs -Version <n> (1 or more)' '' }
        if (-not (Test-EvalContract $GoalDir)) { Write-Kv 'SKIPPED' 'no eval-contract'; Write-Kv 'STATUS' 'OK'; exit 0 }
        $agDir = Get-EvalAgreementDir $GoalDir
        $dest = Join-Path $agDir "$Version"
        if (Test-Path -LiteralPath $dest) { Stop-Acc 'REFUSED' "agreement version $Version already exists (an agreement is never overwritten)" 'a changed agreement is a new version: ask the human, record the approval in decisions.md, then -Snapshot with the next number' }
        $vers = @(Get-EvalAgreementVersions $GoalDir)
        $expected = 1
        if ($vers.Count -gt 0) { $expected = [int]$vers[$vers.Count - 1] + 1 }
        if ($Version -ne $expected) { Stop-Acc 'REFUSED' "the next agreement version is $expected, not $Version" '' }
        if ($Version -ge 2 -and -not (Test-EvalAgreementApproved $GoalDir $Version)) {
            Stop-Acc 'REFUSED' "agreement version $Version has no human approval record in decisions.md" ('add a json fence to decisions.md: {"agreementApproval":[{"version":' + $Version + ',"approvedBy":"human","ref":"<hearing-log round or answer reference>"}]}')
        }
        $perrs = @(Get-EvalPlanErrors $GoalDir 'plan' '')
        if ($perrs.Count -gt 0) { Stop-Acc 'REFUSED' ('the evaluation plan is incomplete: ' + (Join-Short $perrs 3)) 'fix eval-plan.md first (eval-plan.ps1 -Stage plan)' }
        $gf = Join-Path $GoalDir 'goal-frame.md'
        if (-not (Test-Path -LiteralPath $gf -PathType Leaf)) { Stop-Acc 'REFUSED' 'goal-frame.md not found (the agreement includes the Goal Frame)' '' }
        $plan = (Read-EvalPlan $GoalDir).Plan
        $hashes = Get-EvalAgreementHashes $plan $GoalDir $WorkDir
        # Resolve every mock artifact first ({path, sha256} or an old bare path string); a missing one fails before anything is written.
        $mockFulls = @()
        foreach ($a in @(Get-EvalProp (Get-EvalProp $plan 'mock') 'artifacts')) {
            if ($null -eq $a) { continue }
            $ap = [string]$a
            if ($a -is [System.Management.Automation.PSCustomObject]) { $ap = [string](Get-EvalProp $a 'path') }
            $full = Resolve-EvalMockArtifact $ap $GoalDir $WorkDir
            if (-not $full) { Stop-Acc 'FAILED' "mock artifact not found: $ap" 'the mock file must exist to be copied into the agreement; fix mock.artifacts or restore the file (nothing was written)' }
            $mockFulls += $full
        }
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
        Copy-Item -LiteralPath $gf -Destination (Join-Path $dest 'goal-frame.md')
        Copy-Item -LiteralPath (Join-Path $GoalDir 'eval-plan.md') -Destination (Join-Path $dest 'eval-plan.md')
        $files = @('goal-frame.md', 'eval-plan.md')
        $mockDir = Join-Path $dest 'mock'
        $i = 0
        foreach ($full in $mockFulls) {
            if (-not (Test-Path -LiteralPath $mockDir)) { New-Item -ItemType Directory -Path $mockDir -Force | Out-Null }
            $i++
            $leaf = "$i-" + (Split-Path -Leaf $full)
            Copy-Item -LiteralPath $full -Destination (Join-Path $mockDir $leaf)
            $files += "mock/$leaf"
        }
        $baseRef = ''
        if ($WorkDir) {
            $g = Invoke-EvalGit $WorkDir @('rev-parse', 'HEAD')
            if ($g.Code -eq 0) { $baseRef = $g.Out.Trim() }
        }
        $obj = [ordered]@{ version = $Version; createdAt = (Get-Now); baseRef = $baseRef; files = [string[]]$files }
        foreach ($k in @($hashes.Keys)) { $obj[$k] = $hashes[$k] }
        Write-TextFile (Join-Path $dest 'hashes.json') (($obj | ConvertTo-Json -Depth 6) + "`n")
        Write-Kv 'AGREEMENT' "agreement/$Version"
        Write-Kv 'FILES' ($files -join ',')
        if ($baseRef) { Write-Kv 'BASE_REF' $baseRef } else { Write-Kv 'BASE_REF' '(none: pass -WorkDir at the snapshot so that the changed-file list can be built)' }
        Write-Kv 'STATUS' 'OK'
        exit 0
    }

    # ---- -Check -------------------------------------------------------------------------------------
    if ($Check) {
        $j = Get-AcceptanceJudgement $Checkpoint
        Write-Judgement $j $Checkpoint
        if ($j.Route -eq 'AUTO') { Write-Kv 'NEXT' '-RecordAuto, then B-10 (the caller must see "ROUTE: AUTO" itself: this call is STATUS OK for HUMAN too)' }
        else { Write-Kv 'NEXT' 'HUMAN: ask for the acceptance with only the HUMAN_REASON points (references/evaluation.md 7); a failed automatic check goes back to B-3 / B-6' }
        Write-Kv 'STATUS' 'OK'
        exit 0
    }

    # ---- -RecordAuto --------------------------------------------------------------------------------
    if ($RecordAuto) {
        $j = Get-AcceptanceJudgement $Checkpoint
        if ($j.Route -ne 'AUTO') {
            Write-Judgement $j $Checkpoint
            Stop-Acc 'REFUSED' 'the route is HUMAN: nothing was written' 'ask a human for the acceptance (references/evaluation.md 7)'
        }
        $path = Get-EvalAcceptancePath $GoalDir $Checkpoint
        if (Test-Path -LiteralPath $path) { Stop-Acc 'REFUSED' "acceptance.md already exists for '$Checkpoint' (it is never replaced)" '' }
        $gateInfo = [ordered]@{}
        foreach ($m in @($j.Scope)) {
            $gp = Get-GatePath $m
            $gateInfo[$m] = [ordered]@{ file = "milestones/$m/gate-decision.md"; sha256 = (Get-FileHashHex $gp); verdict = $j.Gates[$m].Verdict }
        }
        $rec = [ordered]@{
            decision = 'ACCEPT'; mode = 'conditional-auto'; checkpoint = $Checkpoint; scope = [string[]]@($j.Scope)
            agreementVersion = $j.AgreementVersion; evidence = [string[]]@($j.Evidence); evidenceHashes = $j.EvidenceHashes
            gate = $gateInfo
            conditions = [ordered]@{ eval = $j.Eval; diff = $j.Diff; humanReview = $j.Hr; irreversible = $j.Irr }
            changedFiles = [string[]]@($j.Changed); requestIds = [string[]]@(); findings = [string[]]@(); at = (Get-Now)
        }
        $fence = '`' * 3
        $text = "# acceptance - $Checkpoint`n`nACCEPT (conditional-auto). Recorded by acceptance-check.ps1 -RecordAuto after a fresh judgement.`n`n" +
            "- scope: $(@($j.Scope) -join ', ')`n- agreement version: $($j.AgreementVersion)`n- conditions: eval ok / agreement diff none / human review none / irreversible none`n`n" +
            "${fence}json`n" + ($rec | ConvertTo-Json -Depth 8) + "`n${fence}`n"
        $dir = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Write-TextFile $path $text
        Write-Kv 'ACCEPTANCE' "milestones/$Checkpoint/acceptance.md"
        Write-Kv 'NEXT' 'write the post report into human-report.md (what was finalized / the AI check results / how to revert), then loop-log.ps1 -SetPhase finalization'
        Write-Kv 'STATUS' 'OK'
        exit 0
    }

    # ---- -VerifyAccept ------------------------------------------------------------------------------
    if ($VerifyAccept) {
        $rr = Read-EvalAcceptanceRecord $GoalDir $Checkpoint
        $bad = New-Object System.Collections.Generic.List[string]
        foreach ($e in @($rr.Errors)) { $bad.Add($e) }
        if ($rr.Valid -and $rr.Mode -ceq 'conditional-auto') {
            $j = Get-AcceptanceJudgement $Checkpoint
            if ($j.Route -ne 'AUTO') { foreach ($r in $j.Reasons) { $bad.Add("judged again: $r") } }
            else {
                $o = $rr.Object
                if ([int](Get-EvalProp $o 'agreementVersion') -ne $j.AgreementVersion) { $bad.Add('the recorded agreementVersion is not the latest agreement') }
                if ((@(Get-EvalProp $o 'scope') -join ',') -ne (@($j.Scope) -join ',')) { $bad.Add('the recorded scope is not the checkpoint scope') }
                foreach ($k in @($j.EvidenceHashes.Keys)) {
                    $rv = Get-EvalProp (Get-EvalProp $o 'evidenceHashes') $k
                    if ([string]$rv -ne [string]$j.EvidenceHashes[$k]) { $bad.Add("the recorded evidence hash differs for $k") }
                }
                foreach ($m in @($j.Scope)) {
                    $gi = Get-EvalProp (Get-EvalProp $o 'gate') $m
                    if ($null -eq $gi -or [string](Get-EvalProp $gi 'sha256') -ne (Get-FileHashHex (Get-GatePath $m))) { $bad.Add("the recorded gate decision differs for $m") }
                }
            }
        }
        Write-Kv 'ACCEPT_MODE' $rr.Mode
        if ($bad.Count -gt 0) {
            Write-Kv 'ACCEPT_RECORD' 'invalid'
            foreach ($b in $bad) { Write-Kv 'PROBLEM' $b }
            Stop-Acc 'REFUSED' 'the acceptance record is not valid' ''
        }
        Write-Kv 'ACCEPT_RECORD' 'valid'
        Write-Kv 'STATUS' 'OK'
        exit 0
    }
} catch {
    Write-Kv 'STATUS' 'FAILED'
    Write-Kv 'REASON' ('acceptance-check error: ' + $_.Exception.Message)
    exit 1
}

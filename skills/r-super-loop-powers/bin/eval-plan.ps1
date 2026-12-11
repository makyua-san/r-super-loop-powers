#Requires -Version 5.1
<#
  eval-plan.ps1 -- check <goal-dir>\eval-plan.md (the evaluation plan) before work starts.
    -Stage plan            the whole plan has every required key, ids resolve, nothing is a placeholder
    -Stage implementation  + the target milestone's environment is ready (with probe evidence) and a mock is confirmed
                           (-Milestone <n>-<name> is required)
  Goals without "- eval-contract: 1" in state.md are skipped (STATUS: OK + SKIPPED:).
  stdout is KEY: value lines; STATUS is OK or INCOMPLETE (exit 1). It only checks the shape of the plan:
  it never runs a prepare / probe / command from the plan.
  ASCII only.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$GoalDir,
    [Parameter(Mandatory = $true)][ValidateSet('plan', 'implementation')][string]$Stage,
    [string]$Milestone = ''
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
. (Join-Path $PSScriptRoot 'codex-common.ps1')
. (Join-Path $PSScriptRoot 'eval-common.ps1')

if (-not (Test-Path -LiteralPath $GoalDir -PathType Container)) {
    Write-Kv 'STATUS' 'FAILED'
    Write-Kv 'REASON' "GoalDir does not exist: $GoalDir"
    exit 1
}
$GoalDir = (Resolve-Path -LiteralPath $GoalDir).Path

if (-not (Test-EvalContract $GoalDir)) {
    Write-Kv 'SKIPPED' 'no eval-contract'
    Write-Kv 'STATUS' 'OK'
    exit 0
}

$errs = @(Get-EvalPlanErrors $GoalDir $Stage $Milestone)
if ($errs.Count -gt 0) {
    foreach ($m in $errs) { Write-Kv 'MISSING' $m }
    Write-Kv 'STATUS' 'INCOMPLETE'
    Write-Kv 'REASON' ("the evaluation plan has {0} problem(s) at stage {1}" -f $errs.Count, $Stage)
    Write-Kv 'NEXT' 'fix eval-plan.md (see templates/eval-plan.md and references/evaluation.md), then run this check again'
    exit 1
}
Write-Kv 'STAGE' $Stage
Write-Kv 'STATUS' 'OK'
exit 0

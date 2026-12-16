#Requires -Version 5.1
# Tests for bin/loop-log.ps1: call-log line, state.md fields, resume marker.
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script = Join-Path $root 'skills\r-super-loop-powers\bin\loop-log.ps1'
$script:failures = 0
$utf8 = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
# read the JSON the scripts wrote as they read it: PowerShell 7 would turn the ISO 'at' strings into DateTime
. (Join-Path $PSScriptRoot '..\skills\r-super-loop-powers\bin\codex-common.ps1')
Set-StrictMode -Off
function Check([string]$Name, [bool]$Cond, [string]$Detail) {
    if ($Cond) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name`n$Detail"; $script:failures++ }
}
function W([string]$Path, [string]$Text) {
    $d = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, $utf8)
}
function Get-Text([string]$Path) { if (Test-Path -LiteralPath $Path) { return [IO.File]::ReadAllText($Path, $utf8) } return '' }
function Invoke-Log([string]$Goal, [string[]]$Extra) {
    $out = & powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script -GoalDir $Goal @Extra 2>&1 | Out-String
    return @{ Out = $out; Code = $LASTEXITCODE }
}
$stateLf = "# state — g1`n- phase: milestone-implementation`n- 強度: MVP`n- milestone: 1-one`n- 次のCheckpoint: 2-two`n- 担当: opus-main`n- 次のゲート: impl-gate`n- 待ち: -`n- skill-dir: C:\skill`n- codex-env: C:\env.json`n- codex-run: -`n- updated: 2026-10-10 10:00`n"

$t = Join-Path ([IO.Path]::GetTempPath()) ('llg-' + [guid]::NewGuid().ToString('N'))
$proj = Join-Path $t 'proj'
$g = Join-Path $proj 'docs\r-super-loop-powers\g1'
W (Join-Path $g 'state.md') $stateLf
W (Join-Path $g 'call-log.md') "# call-log — g1`n`n2026-10-10 09:00 | fable | goal-definition | 既存の行`n"
W (Join-Path $g 'goal-frame.md') "## 制約`n- c`n`n## 承認基準`n1. a`n`n## 終了条件`ne`n"

$r = Invoke-Log $g @('-Who', 'fable', '-Purpose', 'B-6 ゲート判定')
$log = Get-Text (Join-Path $g 'call-log.md')
Check 'log-ok' ($r.Code -eq 0 -and $r.Out -match '(?m)^STATUS: OK' -and $r.Out -match '(?m)^LOGGED: ') $r.Out
Check 'log-line-format' ($log -match '(?m)^\d{4}-\d{2}-\d{2} \d{2}:\d{2} \| fable \| milestone-implementation \| B-6 ゲート判定$') $log
Check 'log-keeps-existing' ($log.StartsWith('# call-log — g1') -and $log.Contains('既存の行')) $log
Check 'log-does-not-touch-state' ((Get-Text (Join-Path $g 'state.md')) -eq $stateLf) 'state.md changed by a log-only call'

$r = Invoke-Log $g @('-Who', 'codex-grareco', '-Purpose', 'x', '-Phase', 'learning')
Check 'log-explicit-phase' ((Get-Text (Join-Path $g 'call-log.md')) -match '(?m)\| codex-grareco \| learning \| x$') $r.Out
$r = Invoke-Log $g @('-Who', 'codex-scout', '-Purpose', 'scout-1: どこで決まるか')
Check 'log-codex-scout' ($r.Code -eq 0 -and (Get-Text (Join-Path $g 'call-log.md')) -match '(?m)\| codex-scout \| milestone-implementation \| scout-1: どこで決まるか$') $r.Out
$r = Invoke-Log $g @('-Who', 'haiku', '-Purpose', 'A-1a 事例調査')
Check 'who-haiku' ($r.Code -eq 0 -and (Get-Text (Join-Path $g 'call-log.md')) -match '(?m)\| haiku \| milestone-implementation \| A-1a 事例調査$') $r.Out
$r = Invoke-Log $g @('-Who', 'codex-surveyor', '-Purpose', 'A-0: create')
Check 'who-codex-surveyor' ($r.Code -eq 0 -and (Get-Text (Join-Path $g 'call-log.md')) -match '\| codex-surveyor \| milestone-implementation \| A-0: create$') $r.Out

# v0.12: the three gated transitions need a design.md history row.
$design = Join-Path $proj 'docs\r-super-loop-powers\design.md'
$row = "| 2026-11-08 10:00 | g1 | {0} | abc1234 | {1} |"
$r = Invoke-Log $g @('-SetOwner', 'hearing-fable')
Check 'owner-hearing-refused-without-design' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and $r.Out -match "design\.md has no row for 'g1' / 'A-0'" -and $r.Out -match '(?m)^NEXT: .*design-doc\.ps1 .*-Milestone A-0') $r.Out
Check 'refused-writes-nothing' ((Get-Text (Join-Path $g 'state.md')) -notmatch 'hearing-fable') 'state.md changed on REFUSED'
W $design ("# 設計書`n## 更新履歴`n| 日時 | ゴール | 節目 | 見たコミット | 書き手 |`n|---|---|---|---|---|`n" + ($row -f 'CP:0-old', 'codex') + "`n")
$r = Invoke-Log $g @('-SetOwner', 'hearing-fable')
Check 'owner-hearing-refused-wrong-tag' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$') $r.Out
[IO.File]::WriteAllText($design, ((Get-Text $design) + ($row -f 'A-0', 'codex') + "`n").Replace("`n", "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
$r = Invoke-Log $g @('-SetOwner', 'hearing-fable')
Check 'owner-hearing-ok-crlf-bom' ($r.Code -eq 0 -and (Get-Text (Join-Path $g 'state.md')) -match '(?m)^- 担当: hearing-fable$') $r.Out
W $design ("# 設計書`n## 更新履歴`n" + ($row -f 'A-0', 'opus(代行: codex TIMEOUT x2)') + "`n")
$r = Invoke-Log $g @('-SetOwner', 'opus-main')
$r = Invoke-Log $g @('-SetOwner', 'hearing-fable')
Check 'owner-hearing-ok-fallback-row' ($r.Code -eq 0) $r.Out
# learning -> next / done
W (Join-Path $g 'state.md') ($stateLf -replace '- phase: milestone-implementation', '- phase: learning' -replace '- milestone: 1-one', '- milestone: 3-orders-and-degradation (CP1) — ACCEPT')
W $design ("# 設計書`n## 更新履歴`n" + ($row -f 'A-0', 'codex') + "`n")
$r = Invoke-Log $g @('-SetPhase', 'milestone-implementation', '-SetMilestone', '4-next')
Check 'learning-next-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and $r.Out -match "/ 'CP:3-orders-and-degradation \(CP1\) — ACCEPT'" -and (Get-Text (Join-Path $g 'state.md')) -match '(?m)^- phase: learning$') $r.Out
$r = Invoke-Log $g @('-SetPhase', 'done')
Check 'learning-done-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$') $r.Out
$r = Invoke-Log $g @('-SetPhase', 'parallel')
Check 'learning-parallel-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Text (Join-Path $g 'state.md')) -match '(?m)^- phase: learning$') $r.Out
W $design ((Get-Text $design) + ($row -f 'CP:3-orders-and-degradation (CP1) — ACCEPT', 'codex') + "`n")
$r = Invoke-Log $g @('-SetPhase', 'milestone-implementation', '-SetMilestone', '4-next')
Check 'learning-next-ok-decorated-milestone' ($r.Code -eq 0 -and (Get-Text (Join-Path $g 'state.md')) -match '(?m)^- milestone: 4-next$') $r.Out
# not gated: goal-definition -> done (closing without doing it), human-acceptance -> milestone-implementation (REJECT)
Remove-Item $design
W (Join-Path $g 'state.md') ($stateLf -replace '- phase: milestone-implementation', '- phase: goal-definition')
$r = Invoke-Log $g @('-SetPhase', 'done', '-SetOwner', 'opus-main')
Check 'goal-definition-done-not-gated' ($r.Code -eq 0) $r.Out
W (Join-Path $g 'state.md') ($stateLf -replace '- phase: milestone-implementation', '- phase: human-acceptance')
$r = Invoke-Log $g @('-SetPhase', 'milestone-implementation')
Check 'reject-return-not-gated' ($r.Code -eq 0) $r.Out
# slug with a regex metacharacter
$gd = Join-Path $proj 'docs\r-super-loop-powers\rb-84.85'
W (Join-Path $gd 'state.md') $stateLf
W $design ("# 設計書`n## 更新履歴`n| 2026-11-08 10:00 | rb-84x85 | A-0 | abc1234 | codex |`n")
$r = Invoke-Log $gd @('-SetOwner', 'hearing-fable')
Check 'slug-with-dot-escaped' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$') 'rb-84.85 must not match rb-84x85'
W (Join-Path $g 'state.md') $stateLf

W (Join-Path $g 'state.md') ($stateLf -replace '- codex-run: -', '- codex-run: m1-grareco')
$r = Invoke-Log $g @('-SetPhase', 'human-acceptance', '-SetMilestone', '2-two', '-SetWait', '受け入れテストの結果=OK/NG', '-Clear', 'codex-run')
$st = Get-Text (Join-Path $g 'state.md')
Check 'set-ok' ($r.Code -eq 0 -and $r.Out -match '(?m)^STATUS: OK') $r.Out
Check 'set-phase' ($st -match '(?m)^- phase: human-acceptance$') $st
Check 'set-milestone' ($st -match '(?m)^- milestone: 2-two$') $st
Check 'set-wait-with-equals' ($st -match '(?m)^- 待ち: 受け入れテストの結果=OK/NG$') $st
Check 'set-codex-run' ($st -match '(?m)^- codex-run: -$') $st
Check 'set-updated' ($st -match '(?m)^- updated: \d{4}-\d{2}-\d{2} \d{2}:\d{2}$' -and -not $st.Contains('2026-10-10 10:00')) $st
Check 'set-keeps-other-lines' ($st.StartsWith('# state — g1') -and $st.Contains('- skill-dir: C:\skill') -and $st.Contains('- 強度: MVP')) $st
Check 'set-output' ($r.Out -match '(?m)^SET: 4 field\(s\): SetPhase, SetMilestone, SetWait, Clear' -and $r.Out -match '(?m)^UPDATED: ') $r.Out
Check 'stdout-ascii' (($r.Out -replace '[\x00-\x7F]', '') -eq '') 'stdout must stay ASCII (console code pages differ between hosts)'

$r = Invoke-Log $g @('-SetIntensity', '高信頼', '-SetCheckpoint', '3-x', '-SetOwner', 'human', '-SetGate', 'none')
$st = Get-Text (Join-Path $g 'state.md')
Check 'set-japanese-keys' ($st -match '(?m)^- 強度: 高信頼$' -and $st -match '(?m)^- 次のCheckpoint: 3-x$' -and $st -match '(?m)^- 担当: human$' -and $st -match '(?m)^- 次のゲート: none$') $st

$r = Invoke-Log $g @('-Set', 'codex-env=D:\x=y.json')
Check 'generic-set' ((Get-Text (Join-Path $g 'state.md')) -match '(?m)^- codex-env: D:\\x=y\.json$') $r.Out

# -Clear resets several fields to "-" in one call (a lone "-" cannot be passed as a value).
$r = Invoke-Log $g @('-Clear', '待ち,milestone')
$st = Get-Text (Join-Path $g 'state.md')
Check 'clear-fields' ($r.Code -eq 0 -and $st -match '(?m)^- 待ち: -$' -and $st -match '(?m)^- milestone: -$' -and $st -match '(?m)^- 次のCheckpoint: 3-x$') $st
$r = Invoke-Log $g @('-Clear', 'nope')
Check 'clear-unknown-fails' ($r.Code -ne 0 -and $r.Out -match "no field 'nope'") $r.Out

# A decorated value is replaced as a whole.
W (Join-Path $g 'state.md') ($stateLf -replace '- phase: milestone-implementation', '- phase: **実装完了。段 0(人間)待ち**   ')
$r = Invoke-Log $g @('-SetPhase', 'learning')
Check 'set-replaces-decorated-value' ((Get-Text (Join-Path $g 'state.md')) -match '(?m)^- phase: learning$') (Get-Text (Join-Path $g 'state.md'))

# Unknown field: nothing is written.
W (Join-Path $g 'state.md') $stateLf
$r = Invoke-Log $g @('-SetPhase', 'learning', '-Set', 'nope=1')
Check 'unknown-key-fails' ($r.Code -ne 0 -and $r.Out -match "(?m)^STATUS: FAILED" -and $r.Out -match "no field 'nope'") $r.Out
Check 'unknown-key-writes-nothing' ((Get-Text (Join-Path $g 'state.md')) -eq $stateLf) 'state.md was modified'

# CRLF files stay CRLF.
$g2 = Join-Path $proj 'docs\r-super-loop-powers\g2'
W (Join-Path $g2 'state.md') ($stateLf -replace "`n", "`r`n")
W (Join-Path $g2 'call-log.md') "# call-log — g2`r`n`r`n"
$r = Invoke-Log $g2 @('-SetPhase', 'learning', '-Who', 'fable', '-Purpose', 'p')
$st2 = Get-Text (Join-Path $g2 'state.md'); $lg2 = Get-Text (Join-Path $g2 'call-log.md')
Check 'crlf-state-kept' ($st2.Contains("`r`n- phase: learning`r`n") -and (($st2 -replace "`r`n", '') -notmatch "`n")) 'state.md line endings changed'
Check 'crlf-log-kept' ($lg2 -match "\| fable \| milestone-implementation \| p`r`n$") 'call-log line ending'
Check 'log-phase-is-pre-update' ($lg2 -match '\| milestone-implementation \|') $lg2

# Missing call-log.md is created with a heading.
$g4 = Join-Path $proj 'docs\r-super-loop-powers\g4'
W (Join-Path $g4 'state.md') $stateLf
$r = Invoke-Log $g4 @('-Who', 'sonnet-builder', '-Purpose', 'B-2 m1-impl')
$lg4 = Get-Text (Join-Path $g4 'call-log.md')
Check 'log-created' ($lg4.StartsWith("# call-log — g4`n`n") -and $lg4 -match '\| sonnet-builder \| milestone-implementation \| B-2 m1-impl\n$') $lg4

# -Mark builds the packet first, then writes the marker.
$r = Invoke-Log $g @('-SetWait', '承認待ち', '-Mark')
$marker = Join-Path $g 'resume-pending'
Check 'mark-ok' ($r.Code -eq 0 -and $r.Out -match '(?m)^MARKED: ' -and $r.Out -match '(?m)^NEXT: .*clear') $r.Out
Check 'mark-file' ((Test-Path -LiteralPath $marker) -and (Get-Text $marker) -match '(?m)^created: \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}' -and (Get-Text $marker) -match ('(?m)^cwd: ' + [regex]::Escape($proj) + '\s*$')) (Get-Text $marker)
Check 'mark-packet-built' (Test-Path -LiteralPath (Join-Path $g 'resume-packet.md')) 'resume-packet.md missing'
Check 'mark-state-updated' ((Get-Text (Join-Path $g 'state.md')) -match '(?m)^- 待ち: 承認待ち$') 'state not updated with -Mark'
Check 'mark-reports-inject-chars' ($r.Out -match '(?m)^INJECT_CHARS: \d+' -and $r.Out -notmatch '(?m)^WARN:') $r.Out

# -Mark relays the packet builder's WARN when the pinned sections alone exceed the cap.
$g5 = Join-Path $proj 'docs\r-super-loop-powers\g5'
W (Join-Path $g5 'state.md') $stateLf
W (Join-Path $g5 'goal-frame.md') ("## 制約`n" + ('制' * 12000) + "`n`n## 承認基準`n1. a`n`n## 終了条件`ne`n")
$r = Invoke-Log $g5 @('-Mark')
Check 'mark-relays-warn' ($r.Code -eq 0 -and $r.Out -match '(?m)^WARN: packet exceeds' -and $r.Out -match '(?m)^MARKED: ') $r.Out

$g3 = Join-Path $proj 'docs\r-super-loop-powers\g3'
New-Item -ItemType Directory -Path $g3 -Force | Out-Null
$r = Invoke-Log $g3 @('-Mark')
Check 'mark-without-state-fails' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: FAILED' -and -not (Test-Path -LiteralPath (Join-Path $g3 'resume-pending'))) $r.Out

$gp = Join-Path $proj 'docs\r-super-loop-powers\gp'
W (Join-Path $gp 'state.md') ($stateLf -replace '- milestone: 1-one', '- milestone: 2-two' -replace '- updated:', "- parallel-base: C:\base`n- updated:")
$r = Invoke-Log $gp @('-Who', 'fable', '-Purpose', 'B-6 gate')
Check 'parallel-child-tags-call-log' ((Get-Text (Join-Path $gp 'call-log.md')) -match '(?m)\| fable \| milestone-implementation \| B-6 gate \[m2\]$') $r.Out
W (Join-Path $gp 'state.md') ($stateLf -replace '- updated:', "- parallel-base: -`n- updated:")
$r = Invoke-Log $gp @('-Who', 'fable', '-Purpose', 'serial')
Check 'parallel-base-dash-no-tag' ((Get-Text (Join-Path $gp 'call-log.md')) -match '(?m)\| serial$') $r.Out
$r = Invoke-Log $gp @('-SetPhase', 'parallel')
Check 'phase-parallel-accepted' ($r.Code -eq 0 -and (Get-Text (Join-Path $gp 'state.md')) -match '(?m)^- phase: parallel$') $r.Out

$r = Invoke-Log $g @()
Check 'nothing-to-do-fails' ($r.Code -ne 0 -and $r.Out -match 'nothing to do') $r.Out
$r = Invoke-Log $g @('-Who', 'fable')
Check 'who-needs-purpose' ($r.Code -ne 0 -and $r.Out -match 'needs -Purpose') $r.Out
$r = Invoke-Log $g @('-Who', 'opus', '-Purpose', 'p')
Check 'unknown-who-fails' ($r.Code -ne 0 -and $r.Out -match 'unknown -Who') $r.Out
$r = Invoke-Log (Join-Path $t 'nope') @('-Mark')
Check 'missing-goaldir-fails' ($r.Code -ne 0) $r.Out

# --- eval-first M1: the evaluation gate and the events ------------------------------------------------------
function Get-Tree([string]$Dir) {
    $items = @()
    if (Test-Path -LiteralPath $Dir) {
        foreach ($f in @(Get-ChildItem -LiteralPath $Dir -Recurse -File -Force | Sort-Object FullName)) {
            $items += ($f.FullName.Substring($Dir.Length) + ' ' + (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash)
        }
    }
    return ($items -join "`n")
}
$fenceE = '`' * 3
$tplEval = [IO.File]::ReadAllText((Join-Path $root 'skills\r-super-loop-powers\templates\eval-plan.md'), $utf8)
$sampleEval = [regex]::Match($tplEval, '(?ms)^```json[ \t]*\r?\n(.*?)^```[ \t]*\r?$').Groups[1].Value
$planText = "# plan`n`n$fenceE" + "json`n$sampleEval`n$fenceE`n"
$stateContract = ($stateLf -replace '- phase: milestone-implementation', '- phase: goal-definition') -replace '- updated:', "- eval-contract: 1`n- updated:"
function Get-Events([string]$Dir) {
    $d = Join-Path $Dir 'events'
    if (-not (Test-Path -LiteralPath $d)) { return @() }
    return @(Get-ChildItem -LiteralPath $d -File -Filter '*.json' | ForEach-Object { (Get-Text $_.FullName) | ConvertFrom-JsonText } | Sort-Object { [string]$_.at })
}

$gc = Join-Path $proj 'docs\r-super-loop-powers\gc'
W (Join-Path $gc 'state.md') $stateContract
W (Join-Path $gc 'call-log.md') "# call-log — gc`n`n"
$before = Get-Tree $gc
$r = Invoke-Log $gc @('-SetPhase', 'milestone-implementation', '-Who', 'fable', '-Purpose', 'p', '-SetWait', 'x', '-Mark')
Check 'gate-eval-missing' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and $r.Out -match '(?m)^NEXT: .*eval-plan\.ps1 .*-Stage plan' -and (Get-Tree $gc) -eq $before) $r.Out
Check 'event-not-written-on-refused' (-not (Test-Path -LiteralPath (Join-Path $gc 'events')) -and -not (Test-Path -LiteralPath (Join-Path $gc 'resume-pending')) -and -not (Test-Path -LiteralPath (Join-Path $gc 'resume-packet.md'))) (Get-Tree $gc)
$r = Invoke-Log $gc @('-Set', 'phase=milestone-implementation')
Check 'gate-via-set' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-SetPhase', 'parallel')
Check 'gate-parallel-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-SetPhase', 'learning', '-Set', 'phase=milestone-implementation')
Check 'gate-setphase-then-set-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-SetPhase', 'milestone-implementation', '-Set', 'phase=goal-definition')
Check 'gate-final-phase-is-what-counts' ($r.Code -eq 0) $r.Out
W (Join-Path $gc 'state.md') $stateContract
$r = Invoke-Log $gc @('-SetPhase', 'milestone-implementation', '-Clear', 'phase')
Check 'gate-clear-phase-not-gated' ($r.Code -eq 0 -and (Get-Text (Join-Path $gc 'state.md')) -match '(?m)^- phase: -\r?$') $r.Out
W (Join-Path $gc 'state.md') $stateContract
$r = Invoke-Log $gc @('-SetPhase', 'human-acceptance')
Check 'gate-other-phase-not-gated' ($r.Code -eq 0) $r.Out
W (Join-Path $gc 'state.md') $stateContract
Remove-Item -LiteralPath (Join-Path $gc 'events') -Recurse -Force -ErrorAction SilentlyContinue
$brokenPlan = $planText.Replace('"criteria": [', '"criteriaX": [')
W (Join-Path $gc 'eval-plan.md') $brokenPlan
$before = Get-Tree $gc
$r = Invoke-Log $gc @('-SetPhase', 'milestone-implementation')
Check 'gate-eval-incomplete' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and $r.Out -match 'criteria' -and (Get-Tree $gc) -eq $before) $r.Out

W (Join-Path $gc 'eval-plan.md') $planText
$r = Invoke-Log $gc @('-SetPhase', 'milestone-implementation', '-Who', 'fable', '-Purpose', 'gate ok')
Check 'gate-eval-ok' ($r.Code -eq 0 -and $r.Out -match '(?m)^STATUS: OK' -and (Get-Text (Join-Path $gc 'state.md')) -match '(?m)^- phase: milestone-implementation\r?$') $r.Out
W (Join-Path $gc 'state.md') $stateContract
$r = Invoke-Log $gc @('-Set', 'phase=parallel')
Check 'gate-eval-ok-parallel-via-set' ($r.Code -eq 0 -and (Get-Text (Join-Path $gc 'state.md')) -match '(?m)^- phase: parallel\r?$') $r.Out
$evc = @(Get-Events $gc)
Check 'event-written-with-contract' ($evc.Count -ge 1 -and $evc[0].kind -eq 'state') ($evc | ConvertTo-Json -Depth 6)

# a goal without the contract is unchanged: no plan needed
$gn = Join-Path $proj 'docs\r-super-loop-powers\gn'
W (Join-Path $gn 'state.md') ($stateContract -replace "- eval-contract: 1`n", '')
$r = Invoke-Log $gn @('-SetPhase', 'milestone-implementation')
Check 'gate-no-contract' ($r.Code -eq 0 -and (Get-Text (Join-Path $gn 'state.md')) -match '(?m)^- phase: milestone-implementation\r?$') $r.Out
$r = Invoke-Log $gn @('-Set', 'eval-contract=1')
Check 'set-does-not-add-contract-field' ($r.Code -ne 0 -and $r.Out -match "no field 'eval-contract'" -and (Get-Text (Join-Path $gn 'state.md')) -notmatch 'eval-contract') $r.Out
$r = Invoke-Log $gn @('-Clear', 'eval-contract')
Check 'no-contract-clear-still-fails-as-before' ($r.Code -ne 0 -and $r.Out -match "no field 'eval-contract'") $r.Out

# the contract cannot be switched off by -Clear / -Set (not even together with a phase change)
W (Join-Path $gc 'state.md') $stateContract
$before = Get-Tree $gc
$r = Invoke-Log $gc @('-Clear', 'eval-contract', '-Who', 'fable', '-Purpose', 'p', '-Mark')
Check 'contract-removal-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-Set', 'eval-contract=0')
Check 'contract-set-zero-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-Set', 'eval-contract=')
Check 'contract-set-empty-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-SetPhase', 'milestone-implementation', '-Clear', 'eval-contract')
Check 'contract-removal-with-phase-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gc) -eq $before) $r.Out
$r = Invoke-Log $gc @('-Set', 'eval-contract=1', '-SetWait', 'x')
Check 'contract-rewrite-as-one-ok' ($r.Code -eq 0) $r.Out
W (Join-Path $gc 'state.md') $stateContract
Remove-Item -LiteralPath (Join-Path $gc 'events') -Recurse -Force -ErrorAction SilentlyContinue

# events: written for every state change and call (contract or not), with old and new values
$ge = Join-Path $proj 'docs\r-super-loop-powers\ge'
W (Join-Path $ge 'state.md') $stateLf
$r = Invoke-Log $ge @('-SetPhase', 'learning', '-SetMilestone', '2-two')
$ev = @(Get-Events $ge)
Check 'event-written-on-set' ($r.Code -eq 0 -and $ev.Count -eq 1 -and $ev[0].kind -eq 'state' -and $ev[0].changes.phase[0] -eq 'milestone-implementation' -and $ev[0].changes.phase[1] -eq 'learning' -and $ev[0].changes.milestone[0] -eq '1-one' -and $ev[0].changes.milestone[1] -eq '2-two' -and $ev[0].phase -eq 'learning' -and $ev[0].milestone -eq '2-two' -and $ev[0].at -match '^\d{4}-\d{2}-\d{2}T') ($ev | ConvertTo-Json -Depth 6)
$evFile = @(Get-ChildItem -LiteralPath (Join-Path $ge 'events') -File)[0]
Check 'event-file-name' ($evFile.Name -match '^\d{14}-\d{8}\.json$' -and $ev[0].id -eq $evFile.BaseName) $evFile.Name
$b0 = [IO.File]::ReadAllBytes($evFile.FullName)
Check 'event-file-no-bom' (-not ($b0[0] -eq 0xEF -and $b0[1] -eq 0xBB)) 'events are UTF-8 without BOM'
$r = Invoke-Log $ge @('-Who', 'fable', '-Purpose', 'call event')
$ev = @(Get-Events $ge)
Check 'event-written-on-call' ($ev.Count -eq 2 -and $ev[1].kind -eq 'call' -and $ev[1].who -eq 'fable' -and $ev[1].purpose -eq 'call event') ($ev | ConvertTo-Json -Depth 6)
$r = Invoke-Log $ge @('-SetOwner', 'human', '-Who', 'haiku', '-Purpose', 'both')
$ev = @(Get-Events $ge)
Check 'event-state-and-call-both' ($ev.Count -eq 4 -and (@($ev | Where-Object { $_.kind -eq 'state' }).Count -eq 2) -and (@($ev | Where-Object { $_.kind -eq 'call' }).Count -eq 2) -and (@($ev | ForEach-Object { $_.id } | Select-Object -Unique).Count -eq 4)) ($ev | ConvertTo-Json -Depth 6)

# waits: opening and closing are visible in changes, and the kind is recorded
$gw = Join-Path $proj 'docs\r-super-loop-powers\gw'
W (Join-Path $gw 'state.md') $stateLf
$null = Invoke-Log $gw @('-SetWait', '人間: 承認待ち')
$null = Invoke-Log $gw @('-Clear', '待ち')
$null = Invoke-Log $gw @('-SetWait', '並行中: 1-a / 2-b(合流まで)')
$null = Invoke-Log $gw @('-SetWait', '受け入れテストの結果=OK/NG')
$ev = @(Get-Events $gw)
Check 'event-wait-open-close' ($ev.Count -eq 4 -and $ev[0].changes.'待ち'[0] -eq '-' -and $ev[0].changes.'待ち'[1] -eq '人間: 承認待ち' -and $ev[0].waitKind -eq 'human' -and $ev[1].changes.'待ち'[0] -eq '人間: 承認待ち' -and $ev[1].changes.'待ち'[1] -eq '-' -and $ev[1].waitKind -eq 'none') ($ev | ConvertTo-Json -Depth 6)
Check 'event-wait-kinds' ($ev[2].waitKind -eq 'parallel' -and $ev[3].waitKind -eq 'unknown') ($ev | ConvertTo-Json -Depth 6)

# events change nothing else: state.md and call-log.md come out exactly as before, and stdout has no new keys
$gl = Join-Path $proj 'docs\r-super-loop-powers\gl'
W (Join-Path $gl 'state.md') $stateLf
W (Join-Path $gl 'call-log.md') "# call-log — gl`n`n2026-10-10 09:00 | fable | goal-definition | 既存の行`n"
$r = Invoke-Log $gl @('-SetPhase', 'learning', '-Who', 'fable', '-Purpose', 'legacy')
$stl = Get-Text (Join-Path $gl 'state.md'); $lgl = Get-Text (Join-Path $gl 'call-log.md')
$expectState = ($stateLf -replace '- phase: milestone-implementation', '- phase: learning') -replace '- updated: 2026-10-10 10:00', ('- updated: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm'))
$keys = @($r.Out -split "`r?`n" | Where-Object { $_ } | ForEach-Object { ($_ -split ':')[0] })
Check 'event-keeps-legacy-output' (($stl -eq $expectState -or ($stl -replace '- updated: \d{4}-\d{2}-\d{2} \d{2}:\d{2}', '- updated: X') -eq ($expectState -replace '- updated: \d{4}-\d{2}-\d{2} \d{2}:\d{2}', '- updated: X')) -and $lgl -match '(?m)^# call-log — gl\r?\n\r?\n2026-10-10 09:00 \| fable \| goal-definition \| 既存の行\r?\n\d{4}-\d{2}-\d{2} \d{2}:\d{2} \| fable \| milestone-implementation \| legacy\r?\n$' -and (@($keys | Where-Object { @('SET', 'UPDATED', 'LOGGED', 'STATUS') -notcontains $_ }).Count -eq 0)) ($stl + $lgl + $r.Out)
Check 'event-files-not-in-legacy-files' ((@(Get-ChildItem -LiteralPath $gl -File | ForEach-Object { $_.Name }) -join ',') -eq 'call-log.md,state.md') ((Get-ChildItem -LiteralPath $gl | ForEach-Object { $_.Name }) -join ',')

# --- eval-first M3: finalization needs a valid acceptance record (only for a goal under the contract) ---------------
$stateFin = $stateContract -replace '- phase: goal-definition', '- phase: human-acceptance'
$gfz = Join-Path $proj 'docs\r-super-loop-powers\gfin'
W (Join-Path $gfz 'state.md') $stateFin
W (Join-Path $gfz 'call-log.md') "# call-log - gfin`n`n"
$before = Get-Tree $gfz
$r = Invoke-Log $gfz @('-SetPhase', 'finalization', '-Who', 'fable', '-Purpose', 'p')
Check 'finalize-needs-accept' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and $r.Out -match 'acceptance\.md' -and (Get-Tree $gfz) -eq $before) $r.Out
$r = Invoke-Log $gfz @('-Set', 'phase=finalization')
Check 'finalize-needs-accept-via-set' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gfz) -eq $before) $r.Out
W (Join-Path $gfz 'milestones\2-two\acceptance.md') "# acceptance`n`nACCEPT`n`nlegend: ACCEPT | REJECT`n"
$before = Get-Tree $gfz
$r = Invoke-Log $gfz @('-SetPhase', 'finalization')
Check 'finalize-accept-text-only-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gfz) -eq $before) $r.Out
$fakeAuto = "# acceptance`n`nACCEPT`n`n$fenceE" + "json`n" + '{ "decision": "ACCEPT", "mode": "conditional-auto", "checkpoint": "2-two", "scope": ["2-two"], "agreementVersion": 1, "evidence": ["x"], "evidenceHashes": { "x": "y" }, "gate": { }, "at": "2026-12-12" }' + "`n$fenceE`n"
W (Join-Path $gfz 'milestones\2-two\acceptance.md') $fakeAuto
W (Join-Path $gfz 'milestones\2-two\human-report.md') "# report`n`n## post report`n"
$before = Get-Tree $gfz
$r = Invoke-Log $gfz @('-SetPhase', 'finalization')
Check 'finalize-hand-written-auto-refused' ($r.Code -ne 0 -and $r.Out -match '(?m)^STATUS: REFUSED\r?$' -and (Get-Tree $gfz) -eq $before) $r.Out
$humRec = '{ "decision": "ACCEPT", "mode": "human", "checkpoint": "2-two", "scope": ["2-two"], "agreementVersion": 1, "evidence": [], "gate": { }, "requestIds": [], "findings": [], "answerRef": "hearing-log round 1", "at": "2026-12-12" }'
W (Join-Path $gfz 'milestones\2-two\acceptance.md') ("# acceptance`n`nACCEPT (human)`n`n$fenceE" + "json`n" + $humRec + "`n$fenceE`n")
$r = Invoke-Log $gfz @('-SetPhase', 'finalization')
Check 'finalize-human-record-allowed' ($r.Code -eq 0 -and $r.Out -match '(?m)^STATUS: OK' -and (Get-Text (Join-Path $gfz 'state.md')) -match '(?m)^- phase: finalization\r?$') $r.Out
# a goal without the contract is not checked: finalization works exactly as before
$gnf = Join-Path $proj 'docs\r-super-loop-powers\gnf'
W (Join-Path $gnf 'state.md') ($stateFin -replace "- eval-contract: 1`n", '')
$r = Invoke-Log $gnf @('-SetPhase', 'finalization')
Check 'finalize-no-contract-unchanged' ($r.Code -eq 0 -and $r.Out -match '(?m)^STATUS: OK' -and (Get-Text (Join-Path $gnf 'state.md')) -match '(?m)^- phase: finalization\r?$') $r.Out

$b = [IO.File]::ReadAllBytes($script)
Check 'script-has-bom' ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) 'save loop-log.ps1 as UTF-8 with BOM'

Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failures -gt 0) { Write-Output "FAILURES: $($script:failures)"; exit 1 }
Write-Output 'ALL PASS'
exit 0

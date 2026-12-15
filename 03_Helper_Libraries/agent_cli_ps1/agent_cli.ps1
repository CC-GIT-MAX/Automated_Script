# ============================================================
#  agent_cli.ps1 -- invoke the CLI of the agent harness that is
#  currently running this session
#
#  Supported harnesses:
#    minimax  -> mcode exec --cwd <root> --prompt-mode coding <prompt>
#    codex    -> codex exec --skip-git-repo-check -C <root> -s <sandbox> <prompt>
#    claude   -> claude -p <prompt> [--permission-mode acceptEdits]
#    deepseek -> dsh headless <prompt>
#
#  Selection order:
#    1. $env:AGENT_HARNESS (minimax | codex | claude | deepseek)
#    2. harness env markers (MCODE_*, CODEX_*, CLAUDECODE / CLAUDE_CODE_*,
#       DSH_* / DEEPSEEK_HARNESS)
#    3. parent process chain (MiniMax Code.exe / codex.exe / claude*.exe /
#       DeepSeek Harness.exe)
#    4. first CLI found on PATH in the order minimax, codex, claude, deepseek
#  Binary override: $env:AGENT_BIN (full path or command name)
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File agent_cli.ps1 `
#        -ProjectRoot <dir> -Prompt "<task>" [-Sandbox workspace-write|read-only]
#    powershell -NoProfile -ExecutionPolicy Bypass -File agent_cli.ps1 `
#        -ProjectRoot <dir> -CheckOnly
#
#  Exit codes:
#    0 = success / CLI found (CheckOnly)
#    2 = no agent CLI found
#    3 = bad input
#    otherwise = exit code returned by the agent CLI
# ============================================================
param(
    [Parameter(Mandatory = $true)][string]$ProjectRoot,
    [string]$Prompt = '',
    [ValidateSet('workspace-write', 'read-only')][string]$Sandbox = 'workspace-write',
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Continue'

function Get-ProcessInfo([int]$ProcessId) {
    try {
        return (Get-CimInstance -ClassName Win32_Process -Filter ("ProcessId=" + $ProcessId) -ErrorAction Stop)
    } catch {
        return $null
    }
}

function Get-CurrentHarness {
    if ($env:AGENT_HARNESS) { return $env:AGENT_HARNESS.Trim().ToLower() }
    # Environment markers inherited by shells spawned from the agent
    if ($env:MCODE_APP_SCHEME -or $env:MCODE_SESSION_ID -or $env:MCODE_CLI -or $env:MCODE_HOME) { return 'minimax' }
    if ($env:CLAUDECODE -or $env:CLAUDE_CODE_ENTRYPOINT) { return 'claude' }
    if ($env:CODEX_THREAD_ID -or $env:CODEX_SANDBOX -or $env:CODEX_HOME) { return 'codex' }
    if ($env:DSH_HOME -or $env:DSH_PROFILE -or $env:DEEPSEEK_HARNESS) { return 'deepseek' }

    # Walk the parent process chain
    $procId = $PID
    for ($i = 0; $i -lt 12; $i++) {
        $p = Get-ProcessInfo $procId
        if (-not $p) { break }
        $name = [string]$p.Name
        if ($name -match '(?i)^MiniMax Code(\.exe)?$' -or $name -match '(?i)^mcode(\.exe)?$') { return 'minimax' }
        if ($name -match '(?i)^codex(\.exe)?$') { return 'codex' }
        if ($name -match '(?i)^claude(\.exe)?$') { return 'claude' }
        if ($name -match '(?i)^DeepSeek Harness(\.exe)?$' -or $name -match '(?i)^dsh(\.exe|\.cmd)?$') { return 'deepseek' }
        if ([int]$p.ParentProcessId -le 0) { break }
        $procId = [int]$p.ParentProcessId
    }
    return ''
}

function Find-AgentCli([string]$Harness) {
    if ($env:AGENT_BIN) {
        $c = Get-Command $env:AGENT_BIN -ErrorAction SilentlyContinue
        if ($c) { return $c.Source }
        if (Test-Path -LiteralPath $env:AGENT_BIN) { return $env:AGENT_BIN }
        return ''
    }
    # The official MiniMax Code Windows installer places its launchers under
    # %USERPROFILE%\.minimax-code (and adds that folder to the user PATH).
    # Check it explicitly so a shell that inherited an older PATH still works.
    if ($Harness -eq 'minimax' -and $env:USERPROFILE) {
        foreach ($p in @(
                (Join-Path $env:USERPROFILE '.minimax-code\mcode.cmd'),
                (Join-Path $env:USERPROFILE '.minimax-code\mcode.ps1'),
                (Join-Path $env:USERPROFILE '.minimax-code\mcode'))) {
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    switch ($Harness) {
        'minimax'  { $names = @('mcode', 'minimax') }
        'codex'    { $names = @('codex') }
        'claude'   { $names = @('claude') }
        'deepseek' { $names = @('dsh', 'deepseek') }
        default    { $names = @($Harness) }
    }
    foreach ($n in $names) {
        $c = Get-Command $n -ErrorAction SilentlyContinue
        if ($c) { return $c.Source }
    }
    return ''
}

$ProjectRoot = $ProjectRoot.TrimEnd('\', '/')
if (-not (Test-Path -LiteralPath $ProjectRoot -PathType Container)) {
    Write-Output ("[agent] Project root not found: " + $ProjectRoot)
    exit 3
}

$harness = Get-CurrentHarness
$bin = ''
if ($harness -ne '') {
    $known = @('minimax', 'codex', 'claude', 'deepseek')
    if ($known -notcontains $harness) {
        Write-Output ("[agent] Unsupported AGENT_HARNESS: " + $harness + " (expected minimax, codex, claude or deepseek)")
        exit 3
    }
    $bin = Find-AgentCli $harness
} else {
    # No running-harness marker: pick the first available CLI so scripts
    # still work from a plain terminal.
    foreach ($h in @('minimax', 'codex', 'claude', 'deepseek')) {
        $candidate = Find-AgentCli $h
        if ($candidate) { $harness = $h; $bin = $candidate; break }
    }
}

if (-not $bin) {
    if ($CheckOnly) {
        if ($harness -ne '') {
            Write-Output ("[agent] No CLI found for current harness '" + $harness + "' (command missing from PATH). Set AGENT_BIN or install the CLI.")
        } else {
            Write-Output "[agent] No agent CLI found (looked for mcode, codex, claude, dsh). Set AGENT_BIN or AGENT_HARNESS."
        }
    } else {
        Write-Host "[agent] No agent CLI available."
        if ($harness -ne '') {
            Write-Host ("        Current harness: " + $harness + " -- its CLI is not on PATH.")
        }
        Write-Host "        Install the CLI for the active harness or set AGENT_BIN to its executable."
    }
    exit 2
}

if ($CheckOnly) {
    Write-Output ("[agent] harness=" + $harness + " cli=" + $bin)
    exit 0
}

if ([string]::IsNullOrWhiteSpace($Prompt)) {
    Write-Host "[agent] Prompt is empty; pass -Prompt."
    exit 3
}

$cliArgs = @()
switch ($harness) {
    'minimax' {
        $cliArgs = @('exec', '--cwd', $ProjectRoot, '--prompt-mode', 'coding', $Prompt)
    }
    'codex' {
        $cliArgs = @('exec', '--skip-git-repo-check', '-C', $ProjectRoot, '-s', $Sandbox, $Prompt)
    }
    'claude' {
        $cliArgs = @('-p', $Prompt)
        if ($Sandbox -eq 'workspace-write') {
            $cliArgs += @('--permission-mode', 'acceptEdits')
        }
    }
    'deepseek' {
        $cliArgs = @('headless', $Prompt)
    }
    default {
        Write-Host ("[agent] Unsupported harness: " + $harness)
        exit 3
    }
}

Write-Host ("[agent] harness=" + $harness + " sandbox=" + $Sandbox)
$rc = 0
Push-Location -LiteralPath $ProjectRoot
try {
    & $bin @cliArgs
    if ($null -ne $LASTEXITCODE) { $rc = $LASTEXITCODE } else { $rc = 0 }
} catch {
    Write-Host ("[agent] Failed to launch " + $bin + ": " + $_.Exception.Message)
    $rc = 3
} finally {
    Pop-Location
}
exit $rc

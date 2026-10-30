# ============================================================
#  install_skills.ps1 -- distribute a skill to the local agents
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File install_skills.ps1 `
#               [-SkillName <name>] [-Mode Link|Copy] [-TargetDir <dir>] ...
#
#  Default targets (this machine):
#    Codex        <USERPROFILE>\.codex\skills
#    MiniMax Code <USERPROFILE>\.minimax\skills
#    Claude CLI   %CLAUDE_CONFIG_DIR%\skills
#                (D:\software_download\Claude\cli\data\skills)
#    Claude Desk  D:\software_download\Claude\desktop-data\.claude\skills
#
#  Mode:
#    Copy  copy the files (default; this machine cannot create symlinks
#          without administrator rights, and the skills installed by
#          hand are real directories too)
#    Link  create a directory symlink to the source instead
#
#  NOTE: the shared layer <USERPROFILE>\.agents\skills is deliberately
#  NOT a target. Codex scans that directory as well, so a skill present
#  in both .codex\skills and .agents\skills shows up TWICE in the
#  skill list -- and MiniMax Code's pi runtime scans it too. One skill,
#  one directory per host.
#
#  Skill roots per host (MiniMax Code embeds the "pi" runtime):
#    Codex         ~/.codex/skills
#    MiniMax Code  ~/.minimax/skills        (user)
#                  <repo>/.minimax/skills   (project)
#    Claude CLI    $CLAUDE_CONFIG_DIR/skills
#
#  Idempotent: an existing link to the same source is left alone, a link
#  to a different source is rebuilt, and a real directory is never
#  deleted -- it is reported as a conflict.
#
#  Exit code:
#    0 = every target installed (or already up to date)
#    1 = at least one target failed or conflicted
# ============================================================

param(
    [string]$SkillName = 'embedded-automation',
    [ValidateSet('Link', 'Copy')]
    [string]$Mode = 'Copy',
    [string[]]$TargetDir = @()
)

$ErrorActionPreference = 'Continue'

$sourceDir = Join-Path $PSScriptRoot "skills\$SkillName"
if (-not (Test-Path -LiteralPath $sourceDir)) {
    Write-Output "[FAIL] Skill source not found: $sourceDir"
    exit 1
}
if (-not (Test-Path -LiteralPath (Join-Path $sourceDir 'SKILL.md'))) {
    Write-Output "[FAIL] No SKILL.md in: $sourceDir"
    exit 1
}

if ($TargetDir.Count -eq 0) {
    $claudeConfig = $env:CLAUDE_CONFIG_DIR
    if (-not $claudeConfig) { $claudeConfig = 'D:\software_download\Claude\cli\data' }
    $TargetDir = @(
        (Join-Path $env:USERPROFILE '.codex\skills'),
        (Join-Path $env:USERPROFILE '.minimax\skills'),
        (Join-Path $claudeConfig 'skills'),
        'D:\software_download\Claude\desktop-data\.claude\skills'
    )
}

$failures = 0

foreach ($dir in $TargetDir) {
    $target = Join-Path $dir $SkillName
    Write-Output "---- $target"

    if (-not (Test-Path -LiteralPath $dir)) {
        try {
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
        } catch {
            Write-Output "[FAIL] Cannot create target directory: $dir"
            $failures++
            continue
        }
    }

    if (Test-Path -LiteralPath $target) {
        $item = Get-Item -LiteralPath $target -Force
        if ($item.LinkType -eq 'SymbolicLink' -or $item.LinkType -eq 'Junction') {
            $resolved = $item.Target
            if ($resolved -and (Resolve-Path -LiteralPath $resolved -ErrorAction SilentlyContinue) -and
                ((Resolve-Path -LiteralPath $resolved).Path -eq (Resolve-Path -LiteralPath $sourceDir).Path)) {
                Write-Output "[OK]   already linked to the source"
                continue
            }
            Remove-Item -LiteralPath $target -Force
            Write-Output "[INFO] removed a link pointing elsewhere"
        } elseif ($Mode -eq 'Link') {
            Write-Output "[FAIL] A real directory is already there (never deleted): $target"
            Write-Output "       Move it aside, or run with -Mode Copy into another target."
            $failures++
            continue
        } else {
            Write-Output "[INFO] overwriting the existing copy"
        }
    }

    if ($Mode -eq 'Copy') {
        try {
            # Copy every entry by its literal path. A wildcard
            # ("$sourceDir\*") flattens the references/ subfolder into
            # the target root, which breaks the skill's links.
            New-Item -ItemType Directory -Force -Path $target | Out-Null
            Get-ChildItem -LiteralPath $sourceDir -Force | ForEach-Object {
                Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
            }
            if (-not (Test-Path -LiteralPath (Join-Path $target 'SKILL.md'))) {
                throw "SKILL.md missing in the copy"
            }
            Write-Output "[OK]   copied"
        } catch {
            Write-Output "[FAIL] Copy failed: $($_.Exception.Message)"
            $failures++
        }
        continue
    }

    try {
        # -ErrorAction Stop: New-Item reports a permission problem as a
        # NON-terminating error, so without this the script would print
        # "linked" for a link that was never created.
        New-Item -ItemType SymbolicLink -Path $target -Target $sourceDir -ErrorAction Stop | Out-Null
        $made = Get-Item -LiteralPath $target -Force
        if ($made.LinkType -ne 'SymbolicLink' -and $made.LinkType -ne 'Junction') {
            throw "the entry is not a link"
        }
        Write-Output "[OK]   linked -> $sourceDir"
    } catch {
        Write-Output "[WARN] Symlink failed ($($_.Exception.Message)); falling back to copy."
        try {
            New-Item -ItemType Directory -Force -Path $target | Out-Null
            Get-ChildItem -LiteralPath $sourceDir -Force | ForEach-Object {
                Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
            }
            if (-not (Test-Path -LiteralPath (Join-Path $target 'SKILL.md'))) {
                throw "SKILL.md missing in the copy"
            }
            Write-Output "[OK]   copied"
        } catch {
            Write-Output "[FAIL] Copy failed: $($_.Exception.Message)"
            $failures++
        }
    }
}

if ($failures -gt 0) {
    Write-Output ""
    Write-Output "[DONE] with $failures problem(s)."
    exit 1
}

Write-Output ""
Write-Output "[DONE] Skill '$SkillName' installed to $($TargetDir.Count) target(s)."
exit 0

# ============================================================
#  iar_log_check.ps1 -- quality gate on an IAR build log
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File iar_log_check.ps1 `
#               -LogFile <build log> [-WarnBaseline <n>] [-ErrorBaseline <n>]
#
#  Rule (from the project rule):
#    warnings_after  <= warnings_before  AND  errors_after <= errors_before
#    with both baselines defaulting to 0, that is exactly
#    "no new warnings and no errors".
#
#  The baselines are the counts the tree had before the change; they live
#  in project.env.bat as IAR_WARN_BASELINE / IAR_ERROR_BASELINE.
#
#  IAR prints its totals like this:
#    Total number of errors: 0
#    Total number of warnings: 2
#
#  Exit code:
#    0 = gate passed
#    1 = gate failed (new warnings, or errors)
#    2 = the log has no IAR totals AND the build was not a no-op
#        -> cannot judge; the caller must NOT report this as "passed"
#    3 = the build compiled nothing (IAR: "Build is up to date")
#        -> the gate does not apply; there is no new warning to judge
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$LogFile,
    [int]$WarnBaseline = 0,
    [int]$ErrorBaseline = 0
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $LogFile)) {
    Write-Output "[FAIL] Build log not found: $LogFile"
    exit 2
}

$lines = @(Get-Content -LiteralPath $LogFile -ErrorAction SilentlyContinue)

function Get-Total([string]$what) {
    $value = -1
    foreach ($l in $lines) {
        if ($l -match ('(?i)^\s*Total number of ' + $what + ':\s*(\d+)\s*$')) { $value = [int]$Matches[1] }
    }
    return $value
}

# An incremental build with nothing to do prints no warning/error totals,
# because no file was compiled. That is not a broken log -- it is a build
# that cannot produce a NEW warning. The caller must report it as
# "not evaluated", never as "passed".
function Test-NoOpBuild {
    foreach ($l in $lines) {
        if ($l -match '(?i)Build is up to date' -or $l -match '(?i)Nothing to do') { return $true }
    }
    return $false
}

$warnings = Get-Total 'warnings'
$errors   = Get-Total 'errors'

if ($warnings -lt 0 -or $errors -lt 0) {
    if (Test-NoOpBuild) {
        Write-Output "[OK] Nothing was recompiled -- the warning/error gate does not apply."
        Write-Output "     IAR reported the project as already up to date; the tree is unchanged."
        Write-Output "     Run a full build (build.bat build) to evaluate the gate."
        exit 3
    }
    Write-Output "[FAIL] No IAR totals in the log -- cannot judge warnings/errors."
    Write-Output "       Expected lines 'Total number of warnings: N' and 'Total number of errors: N'."
    Write-Output "       Log: $LogFile"
    exit 2
}

Write-Output "[iar] warnings: $warnings (baseline $WarnBaseline)   errors: $errors (baseline $ErrorBaseline)"

$failed = $false
if ($warnings -gt $WarnBaseline) {
    $failed = $true
    Write-Output "[FAIL] New warnings: $warnings > $WarnBaseline (baseline)."
} elseif ($errors -gt $ErrorBaseline) {
    $failed = $true
    Write-Output "[FAIL] Errors: $errors > $ErrorBaseline (baseline)."
}

if ($failed) {
    Write-Output "       Fix them and build again. The offending lines:"
    $shown = 0
    foreach ($l in $lines) {
        if ($l -match '(?i):\s*(Warning|Error)\[') {
            Write-Output "       $l"
            $shown++
            if ($shown -ge 10) { Write-Output "       ... (more in the log)"; break }
        }
    }
    Write-Output "       Log: $LogFile"
    Write-Output "[HINT] To accept the current state as the new baseline, set in project.env.bat:"
    Write-Output "         set `"IAR_WARN_BASELINE=$warnings`""
    Write-Output "         set `"IAR_ERROR_BASELINE=$errors`""
    exit 1
}

Write-Output "[OK] No new warnings and no errors."
exit 0

# ============================================================
#  prune_logs.ps1 -- keep only the newest N log files
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File prune_logs.ps1 `
#               -LogDir <dir> -Keep <n> [-Pattern <glob>] [-DryRun]
#
#  Deletes the oldest files in <dir> so that at most <n> files
#  matching <glob> remain. Newest first (by LastWriteTime).
#
#  Exit code:
#    0 = done (nothing to prune is not an error)
#    1 = bad input
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$LogDir,
    [int]$Keep = 5,
    [string]$Pattern = '*.log',
    [switch]$DryRun
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $LogDir)) { exit 0 }
if ($Keep -lt 0) { exit 0 }

$files = @(Get-ChildItem -LiteralPath $LogDir -File -Filter $Pattern -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending)

if ($files.Count -le $Keep) { exit 0 }

$old = @($files | Select-Object -Skip $Keep)
$names = ($old | ForEach-Object { $_.Name }) -join ', '

if ($DryRun) {
    Write-Output ("[DRY-RUN] Would remove $($old.Count) old log file(s): " + $names)
    exit 0
}

foreach ($f in $old) {
    try {
        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
    } catch {
        Write-Output ("[WARN] Could not remove " + $f.Name + ": " + $_.Exception.Message)
    }
}

Write-Output ("[OK] Log retention: kept the newest $Keep file(s), removed $($old.Count) old one(s): " + $names)
exit 0

# ============================================================
#  jlink_run.ps1 -- run JLink Commander with a hard timeout
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File jlink_run.ps1 `
#               -JLinkBin <JLink.exe> -Script <commander .jlink> -LogFile <log> `
#               [-Device <name>] [-If <swd|jtag>] [-Speed <kHz>] [-Timeout <sec>]
#
#  Why this exists:
#    JLink.exe can block forever -- on a modal dialog ("Device Selection")
#    or on a target that stopped answering SWD. A script that hangs
#    waiting for a mouse click is worse than one that stops with a
#    message, so the session is killed after -Timeout seconds.
#
#  The device is passed with the documented batch option -device.
#  The Commander script is never asked to pick a device, and stdin is
#  empty, so no question can be answered by a human.
#
#  Exit code:
#    0 = JLink finished, its own exit code was 0
#    1 = JLink finished, its own exit code was not 0
#    2 = JLink did not finish within the timeout (it was killed)
#    3 = JLink binary or commander script missing
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$JLinkBin,
    [Parameter(Mandatory = $true)][string]$Script,
    [Parameter(Mandatory = $true)][string]$LogFile,
    [string]$Device = '',
    [string]$If = 'SWD',
    [string]$Speed = '4000',
    [int]$Timeout = 300
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $JLinkBin)) {
    Write-Output "[ERROR] JLink binary not found: $JLinkBin"
    exit 3
}
if (-not (Test-Path -LiteralPath $Script)) {
    Write-Output "[ERROR] Commander script not found: $Script"
    exit 3
}
if ($Timeout -lt 5) { $Timeout = 5 }

$args = @()
if ($Device -ne '') { $args += @("-device", $Device) }
$args += @("-if", $If, "-speed", $Speed, "-autoconnect", "1", "-CommanderScript", $Script)

$tmpIn = Join-Path $env:TEMP ("agent_jlink_in_" + [Guid]::NewGuid().ToString('N') + ".txt")
try {
    # Empty stdin: a question from J-Link can never wait for an answer.
    Set-Content -LiteralPath $tmpIn -Value '' -Encoding ascii

    $logDir = Split-Path -Parent $LogFile
    if ($logDir -ne '' -and -not (Test-Path -LiteralPath $logDir)) {
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    }

    $proc = Start-Process -FilePath $JLinkBin -ArgumentList $args `
        -RedirectStandardOutput $LogFile -RedirectStandardError "$LogFile.err" `
        -RedirectStandardInput $tmpIn -NoNewWindow -PassThru

    if (-not $proc.WaitForExit($Timeout * 1000)) {
        try { $proc.Kill() } catch { }
        Start-Sleep -Milliseconds 300
        Write-Output "[FAIL] J-Link did not finish within $Timeout s and was stopped."
        Write-Output "       It was most likely waiting on a J-Link dialog (close J-Flash / RTT Viewer /"
        Write-Output "       other J-Link tools) or on a target that stopped answering SWD."
        Write-Output "       Partial log: $LogFile"
        exit 2
    }

    # The no-argument WaitForExit makes sure the exit code is materialized;
    # after the timed WaitForExit it can still be empty.
    $proc.WaitForExit()
    $rc = $proc.ExitCode
    if ($null -eq $rc) { $rc = 0 }
    if (Test-Path -LiteralPath "$LogFile.err") {
        $err = Get-Content -LiteralPath "$LogFile.err" -Raw -ErrorAction SilentlyContinue
        if ($err) {
            Add-Content -LiteralPath $LogFile -Value $err -Encoding ascii
            Remove-Item -LiteralPath "$LogFile.err" -Force -ErrorAction SilentlyContinue
        } else {
            Remove-Item -LiteralPath "$LogFile.err" -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Output "[jlink] J-Link exited with code $rc"
    if ($rc -eq 0) { exit 0 }
    exit 1
}
finally {
    if (Test-Path -LiteralPath $tmpIn) { Remove-Item -LiteralPath $tmpIn -Force -ErrorAction SilentlyContinue }
}

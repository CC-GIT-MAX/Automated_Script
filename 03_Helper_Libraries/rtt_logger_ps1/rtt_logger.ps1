# ============================================================
#  rtt_logger.ps1 -- record the RTT stream of a running target
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File rtt_logger.ps1 `
#               -LoggerBin <JLinkRTTLogger.exe> -Device <name> `
#               -OutFile <file> [-If <swd|jtag>] [-Speed <kHz>] `
#               [-Channel <n>] [-DurationSec <sec>]
#
#  Why this exists:
#    The RTT Viewer shows the stream in a window only. Its logging is
#    GUI only (Terminal -> Logging -> Start Terminal Logging) and the
#    file name lives in JLinkRTTViewerSettings.ini, so a script cannot
#    start it. JLinkRTTLogger.exe ships with the same SEGGER package
#    and does the same job from the command line:
#       JLinkRTTLogger.exe -Device <dev> -If <if> -Speed <kHz> \
#                          -RTTChannel <n> <output file>
#    The firmware therefore needs no log buffer of its own -- the RTT
#    up buffer that SEGGER_RTT.c already reserves is all it pays for.
#
#  The logger runs until a key is pressed, so the session is stopped
#  after -DurationSec seconds. Its own stdout is the only proof that
#  the target was reached and that data really arrived.
#
#  Exit code:
#    0 = data captured, the output file is not empty
#    1 = logger binary missing
#    2 = no RTT control block found on the target
#    3 = connected, but no data arrived within the time window
#    4 = the logger did not create the output file
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$LoggerBin,
    [Parameter(Mandatory = $true)][string]$Device,
    [Parameter(Mandatory = $true)][string]$OutFile,
    [string]$If = 'SWD',
    [int]$Speed = 4000,
    [int]$Channel = 0,
    [int]$DurationSec = 15
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $LoggerBin)) {
    Write-Output "[FAIL] RTT logger binary not found: $LoggerBin"
    exit 1
}

$outDir = Split-Path -Parent $OutFile
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}
if (Test-Path -LiteralPath $OutFile) {
    Remove-Item -LiteralPath $OutFile -Force
}

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $LoggerBin
$psi.Arguments = "-Device `"$Device`" -If `"$If`" -Speed $Speed -RTTChannel $Channel `"$OutFile`""
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
# stdin stays empty: the logger must not be stopped by a key press
$psi.RedirectStandardInput = $true

$proc = New-Object System.Diagnostics.Process
$proc.StartInfo = $psi
[void]$proc.Start()

$stdoutTask = $proc.StandardOutput.ReadToEndAsync()
$stderrTask = $proc.StandardError.ReadToEndAsync()

$deadline = (Get-Date).AddSeconds($DurationSec)
while ((Get-Date) -lt $deadline) {
    if ($proc.HasExited) { break }
    Start-Sleep -Milliseconds 200
}

if (-not $proc.HasExited) {
    try { $proc.Kill() } catch { }
    Start-Sleep -Milliseconds 300
}

$text = ''
try { $text = $stdoutTask.Result } catch { }
$errText = ''
try { $errText = $stderrTask.Result } catch { }

if ($text -notmatch 'Searching for RTT Control Block\.\.\.OK\.') {
    Write-Output "[FAIL] No RTT control block on the target."
    Write-Output "       The board must be running a build that uses SEGGER RTT."
    if ($text) { Write-Output "       Logger said: $($text.Trim())" }
    exit 2
}

$actualFile = $OutFile
$m = [regex]::Match($text, 'Output file:\s*(.+)')
if ($m.Success) {
    $candidate = $m.Groups[1].Value.Trim()
    if ($candidate) { $actualFile = $candidate }
}

if (-not (Test-Path -LiteralPath $actualFile)) {
    Write-Output "[FAIL] The logger created no output file: $actualFile"
    if ($errText) { Write-Output "       stderr: $($errText.Trim())" }
    exit 4
}

$size = (Get-Item -LiteralPath $actualFile).Length
if ($size -le 0) {
    Write-Output "[FAIL] Connected, but no data arrived in $DurationSec s."
    Write-Output "       Output file: $actualFile"
    exit 3
}

$written = ''
$m = [regex]::Matches($text, 'Data written:\s*([0-9]+(?:\.[0-9]+)?)\s*(Bytes|KB|MB)')
if ($m.Count -gt 0) {
    $last = $m[$m.Count - 1]
    $written = "$($last.Groups[1].Value) $($last.Groups[2].Value)"
}

Write-Output "[OK] RTT capture finished."
Write-Output "     Channel  : $Channel"
Write-Output "     Duration : $DurationSec s"
Write-Output "     File     : $actualFile"
Write-Output "     Size     : $size bytes"
if ($written) { Write-Output "     Reported : $written" }
exit 0

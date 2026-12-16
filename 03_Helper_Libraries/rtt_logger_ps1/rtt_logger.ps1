# ============================================================
#  rtt_logger.ps1 -- record the RTT stream of a running target
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File rtt_logger.ps1 `
#               -LoggerBin <JLinkRTTLogger.exe> -Device <name> `
#               -OutFile <file> [-If <swd|jtag>] [-Speed <kHz>] `
#               [-Channel <n>] [-DurationSec <sec>] `
#               [-Reset] [-JLinkBin <JLink.exe>] [-ResetWaitSec <sec>] `
#               [-SerialNumber <S/N>]
#
#  Why this exists:
#    The RTT Viewer shows the stream in a window only. Its logging is
#    GUI only (Terminal -> Logging -> Start Terminal Logging) and the
#    file name lives in JLinkRTTViewerSettings.ini, so a script cannot
#    start it. JLinkRTTLogger.exe ships with the same SEGGER package
#    and does the same job from the command line:
#       JLinkRTTLogger.exe -Device <dev> -If <if> -Speed <kHz> \
#                          [-USB <S/N>] -RTTChannel <n> <output file>
#    The firmware therefore needs no log buffer of its own -- the RTT
#    up buffer that SEGGER_RTT.c already reserves is all it pays for.
#
#  -SerialNumber (<S/N>) picks ONE probe when several J-Links are
#  attached to the PC. Without it the logger stops and asks "which
#  emulator?" -- and nobody can answer, so the capture hangs.
#  It maps to JLinkRTTLogger.exe's documented option -USB <SN>.
#  Empty = today's behaviour (no option passed).
#
#  The logger runs until a key is pressed, so the session is stopped
#  after -DurationSec seconds. Its own stdout is the only proof that
#    the target was reached and that data really arrived.
#
#  Capture order (the -Reset switch):
#    A target reset clears the RTT up buffer, so anything the firmware
#    printed before the reset is gone by the time a logger attaches.
#    That is why "flash, then log" always misses the power-on banner.
#    With -Reset the order is inverted on purpose:
#       1. the logger attaches to the target and starts draining,
#       2. the target is reset and released (r + g) through J-Link,
#       3. the firmware boots into a fresh, empty RTT buffer and the
#          logger records the start-up burst in full.
#    The probe is shared for that moment: the logger keeps its session
#    while a second J-Link session performs the reset. Verified on
#    J-Link V9 (hardware V9.40): both sessions can hold the same probe
#    at the same time.
#
#    -ResetWaitSec bounds the wait for the logger to attach. When the
#    target has never run (no RTT control block in RAM yet) the control
#    block only appears after the reset, so the reset is issued anyway
#    at the timeout -- the logger finds the control block afterwards
#    and still records the start-up burst.
#
#  Exit code:
#    0 = data captured, the output file is not empty
#    1 = logger binary missing
#    2 = no RTT control block found on the target
#    3 = connected, but no data arrived within the time window
#    4 = the logger did not create the output file
#    5 = -Reset was requested but the reset failed
#    6 = -Reset was requested but JLink.exe is missing
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$LoggerBin,
    [Parameter(Mandatory = $true)][string]$Device,
    [Parameter(Mandatory = $true)][string]$OutFile,
    [string]$If = 'SWD',
    [int]$Speed = 4000,
    [int]$Channel = 0,
    [int]$DurationSec = 15,
    [switch]$Reset,
    [string]$JLinkBin = '',
    [int]$ResetWaitSec = 15,
    [int]$ResetSettleMs = 300,
    [string]$SerialNumber = ''
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $LoggerBin)) {
    Write-Output "[FAIL] RTT logger binary not found: $LoggerBin"
    exit 1
}

if ($Reset) {
    if ([string]::IsNullOrWhiteSpace($JLinkBin)) {
        Write-Output "[FAIL] -Reset needs JLink.exe; pass -JLinkBin <path>."
        exit 6
    }
    if (-not (Test-Path -LiteralPath $JLinkBin)) {
        Write-Output "[FAIL] J-Link binary not found: $JLinkBin"
        exit 6
    }
}

$outDir = Split-Path -Parent $OutFile
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}
if (Test-Path -LiteralPath $OutFile) {
    Remove-Item -LiteralPath $OutFile -Force
}

# ------------------------------------------------------------
#  Locate jlink_run.ps1 -- the session runner with the hard timeout.
#  Two layouts are supported:
#    <root>/lib/jlink_run.ps1          (project copy, next to this file)
#    <root>/jlink_run_ps1/jlink_run.ps1 (script repository layout)
# ------------------------------------------------------------
function Find-JLinkRunner {
    $candidates = @(
        (Join-Path $PSScriptRoot 'jlink_run.ps1'),
        (Join-Path $PSScriptRoot '..\jlink_run_ps1\jlink_run.ps1')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return (Resolve-Path -LiteralPath $c).Path }
    }
    return ''
}

# ------------------------------------------------------------
#  Reset the target and let it run.
#  Returns 0 on success, otherwise a non-zero code.
# ------------------------------------------------------------
function Invoke-TargetReset {
    $tag = [Guid]::NewGuid().ToString('N')
    $cmdr = Join-Path $env:TEMP ("agent_rtt_reset_${tag}.jlink")
    $log  = Join-Path $env:TEMP ("agent_rtt_reset_${tag}.log")
    try {
        # Never let the Commander ask a question: pin the device on the
        # command line and keep stdin empty.
        Set-Content -LiteralPath $cmdr -Encoding ascii -Value @(
            'ExitOnError 1',
            'connect',
            'r',
            'g',
            'exit'
        )
        $runner = Find-JLinkRunner
        if ($runner) {
            & $runner -JLinkBin $JLinkBin -Script $cmdr -LogFile $log `
                      -Device $Device -If $If -Speed $Speed -Timeout 60 `
                      -SerialNumber $SerialNumber | Out-Null
            $rc = $LASTEXITCODE
            if ($rc -eq 0) { return 0 }
            Write-Output "       jlink_run.ps1 exit code: $rc (log: $log)"
            return $rc
        }
        # No runner available: drive JLink.exe directly.
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $JLinkBin
        $snArg = ''
        if ($SerialNumber -ne '') { $snArg = "-SelectEmuBySN `"$SerialNumber`" " }
        $psi.Arguments = "-device `"$Device`" $snArg-if `"$If`" -speed $Speed -autoconnect 1 -CommanderScript `"$cmdr`""
        $psi.UseShellExecute = $false
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $p = New-Object System.Diagnostics.Process
        $p.StartInfo = $psi
        [void]$p.Start()
        if (-not $p.WaitForExit(60000)) {
            try { $p.Kill() } catch { }
            return 2
        }
        $p.WaitForExit()
        $rc = $p.ExitCode
        if ($null -eq $rc) { $rc = 0 }
        return $rc
    }
    finally {
        if (Test-Path -LiteralPath $cmdr) { Remove-Item -LiteralPath $cmdr -Force -ErrorAction SilentlyContinue }
    }
}

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $LoggerBin
# -USB <SN> picks ONE probe when several J-Links are attached. Without it
# the logger stops and asks "which emulator?" and nobody can answer.
$snArg = ''
if ($SerialNumber -ne '') { $snArg = "-USB `"$SerialNumber`" " }
$psi.Arguments = "-Device `"$Device`" -If `"$If`" -Speed $Speed $snArg-RTTChannel $Channel `"$OutFile`""
$psi.UseShellExecute = $false
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
# stdin stays empty: the logger must not be stopped by a key press
$psi.RedirectStandardInput = $true

$proc = New-Object System.Diagnostics.Process
$proc.StartInfo = $psi
[void]$proc.Start()

$stderrTask = $proc.StandardError.ReadToEndAsync()

# The logger writes its progress line by line and flushes every line
# (verified: the stdout file grows while the logger is still running),
# so the lines are read one by one instead of at the end. That is what
# makes "attach -> reset" possible: the control-block line is seen
# while the capture is still running.
$log = New-Object System.Text.StringBuilder
$pending = $proc.StandardOutput.ReadLineAsync()
$cbFound = $false
$upBufferSize = 0
$resetIssued = (-not $Reset)
$resetRc = 0
$resetOffset = -1

$start = Get-Date
$deadline = $start.AddSeconds($DurationSec)
$attachDeadline = $start.AddSeconds($ResetWaitSec)

while ($true) {
    if ((Get-Date) -ge $deadline) { break }

    if ($proc.HasExited) {
        # Drain the rest of the output, then stop.
        while ($null -ne $pending -and $pending.IsCompleted) {
            try { $line = $pending.Result } catch { $line = $null }
            if ($null -eq $line) { $pending = $null; break }
            [void]$log.AppendLine($line)
            $pending = $proc.StandardOutput.ReadLineAsync()
        }
        break
    }

    while ($null -ne $pending -and $pending.IsCompleted) {
        try { $line = $pending.Result } catch { $line = $null }
        if ($null -eq $line) { $pending = $null; break }
        [void]$log.AppendLine($line)
        if ($line -match 'Searching for RTT Control Block\.\.\.OK\.') { $cbFound = $true }
        if ($line -match 'Size:\s+(\d+)\s+bytes') { $upBufferSize = [int]$Matches[1] }
        $pending = $proc.StandardOutput.ReadLineAsync()
    }

    # Reset trigger: as soon as the logger has attached, or at the
    # timeout when the control block does not exist yet (fresh board).
    if (-not $resetIssued) {
        $ready = $cbFound -or ((Get-Date) -ge $attachDeadline)
        if ($ready) {
            if ($ResetSettleMs -gt 0) {
                $settleUntil = (Get-Date).AddMilliseconds($ResetSettleMs)
                while ((Get-Date) -lt $settleUntil -and -not $proc.HasExited) {
                    Start-Sleep -Milliseconds 25
                }
            }
            $resetIssued = $true
            $resetRc = Invoke-TargetReset
            # The output file may still hold data the target produced before
            # the reset (the up buffer keeps the oldest bytes until the host
            # drains them). Remember where the post-reset stream starts.
            try {
                $resetOffset = (Get-Item -LiteralPath $OutFile -ErrorAction SilentlyContinue).Length
            }
            catch { $resetOffset = -1 }
        }
    }

    Start-Sleep -Milliseconds 50
}

if (-not $proc.HasExited) {
    try { $proc.Kill() } catch { }
    Start-Sleep -Milliseconds 300
}

# Collect the remaining stdout.
while ($null -ne $pending -and $pending.IsCompleted) {
    try { $line = $pending.Result } catch { $line = $null }
    if ($null -eq $line) { $pending = $null; break }
    [void]$log.AppendLine($line)
    if ($line -match 'Searching for RTT Control Block\.\.\.OK\.') { $cbFound = $true }
    if ($line -match 'Size:\s+(\d+)\s+bytes') { $upBufferSize = [int]$Matches[1] }
    $pending = $proc.StandardOutput.ReadLineAsync()
}
$text = $log.ToString()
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
if ($upBufferSize -gt 0) {
    Write-Output "     RTT up   : $upBufferSize bytes (as reported by the logger)"
    if ($upBufferSize -lt 1024) {
        Write-Output "     [WARN]   The RTT up buffer is below SEGGER's own default (1024 bytes)."
        Write-Output "              The target will lose whole writes on any burst."
    }
}
if ($written) { Write-Output "     Reported : $written" }
if ($Reset) {
    if ($resetRc -ne 0) {
        Write-Output "[FAIL] The target reset failed (code $resetRc)."
        Write-Output "       The capture above does not contain a fresh start-up burst."
        exit 5
    }
    Write-Output "     Reset    : issued while the logger was attached"
    if ($resetOffset -ge 0) {
        Write-Output "     Reset at : output offset ~$resetOffset bytes (the post-reset"
        Write-Output "                stream starts there; anything before it is data"
        Write-Output "                the target produced before the reset)"
    }
}
exit 0

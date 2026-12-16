# ============================================================
#  jlink_inject.ps1 -- runtime fault injection through J-Link
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File jlink_inject.ps1 `
#      -JLinkBin <JLink.exe> -Addr 0x48010000 -Value 0x00000200 `
#      [-AtMs 1500] [-Reset] [-Device <name>] [-If JTAG] [-Speed 4000] `
#      [-LogFile <log>] [-Timeout <sec>]
#
#  Why this exists:
#    Every verification round used to hand-write a .jlink file per injection
#    point. This helper keeps the address/value as parameters and generates
#    the Commander script on the fly:
#
#      connect
#      [r / g]                 only with -Reset
#      Sleep <AtMs>            only when AtMs > 0
#      h
#      w4 <Addr>, <Value>
#      mem32 <Addr> 1          read back for the log
#      g
#      exit
#
#  Note: the J-Link probe is held for the whole session (including the
#  -AtMs sleep). Do NOT run rtt_logger.bat at the same time -- run them
#  one after the other.
#
#  Exit code:
#    0 = Commander finished, exit code 0
#    1 = Commander finished, non-zero exit code
#    2 = Commander timed out and was killed
#    3 = JLink binary or jlink_run.ps1 missing
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$JLinkBin,
    [Parameter(Mandatory = $true)][string]$Addr,
    [Parameter(Mandatory = $true)][string]$Value,
    [int]$AtMs = 0,
    [switch]$Reset,
    [string]$Device = '',
    [string]$If = 'JTAG',
    [string]$Speed = '4000',
    [string]$LogFile = '',
    [int]$Timeout = 0,
    [string]$SerialNumber = ''
)

$ErrorActionPreference = 'Continue'

$runHelper = Join-Path $PSScriptRoot 'jlink_run.ps1'
if (-not (Test-Path -LiteralPath $JLinkBin)) {
    Write-Output "[ERROR] JLink binary not found: $JLinkBin"
    exit 3
}
if (-not (Test-Path -LiteralPath $runHelper)) {
    Write-Output "[ERROR] jlink_run.ps1 not found next to jlink_inject.ps1: $runHelper"
    exit 3
}
if ($AtMs -lt 0) { $AtMs = 0 }

# The timeout has to cover the sleep plus the connect session itself.
$need = [int][math]::Ceiling($AtMs / 1000.0) + 60
if ($Timeout -lt $need) { $Timeout = $need }

$ts = (Get-Date).ToString('yyyyMMdd_HHmmss')
if ($LogFile -eq '') { $LogFile = Join-Path $env:TEMP ("jlink_inject_" + $ts + ".log") }

# ---- Build the Commander script -------------------------------------------
$lines = @()
$lines += 'ExitOnError 1'
$lines += 'connect'
if ($Reset) {
    $lines += 'r'
    $lines += 'g'
}
if ($AtMs -gt 0) { $lines += ("Sleep " + $AtMs) }
$lines += 'h'
$lines += ("w4 " + $Addr + ", " + $Value)
$lines += ("mem32 " + $Addr + " 1")
$lines += 'g'
$lines += 'exit'

$scriptPath = Join-Path $env:TEMP ("jlink_inject_" + $ts + ".jlink")
Set-Content -LiteralPath $scriptPath -Value $lines -Encoding ascii

Write-Output ("[inject] addr=" + $Addr + " value=" + $Value + " at_ms=" + $AtMs + " reset=" + [int]$Reset.IsPresent)
Write-Output ("[inject] script: " + $scriptPath)
Write-Output ("[inject] log   : " + $LogFile)

& $runHelper -JLinkBin $JLinkBin -Script $scriptPath -LogFile $LogFile `
    -Device $Device -If $If -Speed $Speed -Timeout $Timeout -SerialNumber $SerialNumber
$rc = $LASTEXITCODE
if ($null -eq $rc) { $rc = 0 }

Remove-Item -LiteralPath $scriptPath -Force -ErrorAction SilentlyContinue

if (Test-Path -LiteralPath $LogFile) {
    $hit = Select-String -LiteralPath $LogFile -Pattern ($Addr -replace '^0x', '') -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($hit) { Write-Output ("[inject] readback: " + $hit.Line.Trim()) }
}

Write-Output ("[inject] done, exit=" + $rc)
exit $rc

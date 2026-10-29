# ============================================================
#  jlink_result.ps1 -- judge a J-Link Commander session log
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File jlink_result.ps1 `
#               -LogFile <flash log> [-ConfigDevice <JLINK_DEVICE>] [-RequireVerify]
#
#  Why this exists:
#    JLink.exe always exits with 0, even when the download failed or the
#    Commander script contained an unknown command. The only trustworthy
#    evidence of a successful flash is inside the log itself.
#
#  What it looks at:
#    'Device "xxx" selected.'      -> the chip J-Link really used
#    'Please specify device ...'    -> J-Link had to ask the operator to pick
#                                     a chip (JLINK_DEVICE is ambiguous)
#    the 'loadfile' command block   -> did the download finish ("O.K.")
#    'Verify:' in the download stats-> did the read-back compare run
#
#  Exit code:
#    0 = flash OK (verify OK too when -RequireVerify)
#    1 = flash failed
#    2 = verify phase missing or reported a mismatch
#    3 = the chip was not pinned by the config (J-Link asked to select it)
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$LogFile,
    [string]$ConfigDevice = '',
    [switch]$RequireVerify
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $LogFile)) {
    Write-Output "[FAIL] J-Link log not found: $LogFile"
    exit 1
}

$lines = @(Get-Content -LiteralPath $LogFile -ErrorAction SilentlyContinue)
if ($lines.Count -eq 0) {
    Write-Output "[FAIL] J-Link log is empty: $LogFile"
    exit 1
}

# ---- Which chip did J-Link end up using? ----
$device = ''
foreach ($l in $lines) {
    if ($l -match 'Device\s+"([^"]+)"\s+selected') {
        $device = $Matches[1]
        break
    }
}

# ---- Did J-Link ask the operator to pick a chip? ----
# "Please specify device / core. <Default>: xxx" + "Type '?' for selection dialog"
$asked = $false
foreach ($l in $lines) {
    if ($l -match 'Please specify device' -or $l -match 'selection dialog') {
        $asked = $true
        break
    }
}

if ($asked) {
    Write-Output "[FAIL] J-Link asked to select the chip interactively -- JLINK_DEVICE is ambiguous."
    if ($device -ne '') { Write-Output "       Chip actually used: $device" }
    Write-Output "       Fix: set JLINK_DEVICE in project.env.bat to the exact J-Link device name"
    Write-Output "            (J-Link device names are the ones listed by JLink.exe, not the IAR names)."
    exit 3
}

# ---- J-Link refused to use the device at all ----
foreach ($l in $lines) {
    if ($l -match 'No valid device has been selected') {
        Write-Output "[FAIL] J-Link rejected the device name -- nothing was flashed."
        Write-Output "       The device has to be an exact J-Link device name."
        Write-Output "       See log: $LogFile"
        exit 3
    }
}

if ($device -ne '') {
    Write-Output "[jlink] Device  : $device"
    if ($ConfigDevice -ne '' -and $ConfigDevice -ne $device) {
        Write-Output "[jlink] Note    : JLINK_DEVICE=$ConfigDevice is not a J-Link device name;"
        Write-Output "                  J-Link resolved it to $device. Put the exact name in"
        Write-Output "                  project.env.bat to pin the chip."
    }
} else {
    Write-Output "[jlink] Device  : <not reported by J-Link>"
}

# ---- Locate the loadfile block ----
$start = -1
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*J-Link>loadfile') {
        $start = $i
        break
    }
}

if ($start -lt 0) {
    Write-Output "[FAIL] The J-Link script never reached 'loadfile' -- nothing was flashed."
    Write-Output "       See log: $LogFile"
    exit 1
}

$block = @()
for ($i = $start + 1; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*J-Link>') { break }
    $block += $lines[$i]
}

# ---- Did the download report an error? ----
$failLine = ''
foreach ($l in $block) {
    if ($l -match '(?i)\b(failed|error|unknown command|not recognized|cannot)\b') {
        $failLine = $l.Trim()
        break
    }
}

if ($failLine -ne '') {
    if ($RequireVerify -and $failLine -match '(?i)verif') {
        Write-Output "[FAIL] J-Link reported a verification failure:"
        Write-Output "       $failLine"
        Write-Output "       See log: $LogFile"
        exit 2
    }
    Write-Output "[FAIL] J-Link reported an error while flashing:"
    Write-Output "       $failLine"
    Write-Output "       See log: $LogFile"
    exit 1
}

# ---- Success marker: a bare "O.K." inside the loadfile block ----
$ok = $false
foreach ($l in $block) {
    if ($l.Trim() -eq 'O.K.') {
        $ok = $true
        break
    }
}

if (-not $ok) {
    Write-Output "[FAIL] No 'O.K.' after the loadfile command -- the download did not complete."
    Write-Output "       See log: $LogFile"
    exit 1
}

# ---- Report what was flashed and whether the verify phase ran ----
foreach ($l in $block) {
    if ($l -match 'J-Link: Flash download:') {
        Write-Output "[jlink] Flash   : $($l.Trim())"
        break
    }
}

$verifyRan = $false
$verifyTime = ''
foreach ($l in $block) {
    if ($l -match 'Verify:\s*([0-9.]+s)') {
        $verifyRan = $true
        $verifyTime = $Matches[1]
    }
}

# ---- The image was already in the flash ----
# J-Link compares the target with the image first. When they are equal it
# skips the download completely and prints no download statistics, so there
# is no "Verify:" field -- the compare already proved the equality.
$contentsMatch = $false
foreach ($l in $block) {
    if ($l -match 'Contents already match') { $contentsMatch = $true; break }
}

Write-Output "[jlink] Result  : O.K."

if ($RequireVerify) {
    if ($contentsMatch) {
        Write-Output "[jlink] Verify  : target flash already matches the image (compare phase)"
    } elseif ($verifyRan) {
        Write-Output "[jlink] Verify  : read-back compare ran ($verifyTime)"
    } else {
        Write-Output "[FAIL] --verify was requested but the log shows no verify phase."
        Write-Output "       J-Link verifies inside 'loadfile'; a missing 'Verify:' field means the"
        Write-Output "       image was not compared against the target."
        Write-Output "       See log: $LogFile"
        exit 2
    }
}

exit 0

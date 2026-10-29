# ============================================================
#  jlink_device.ps1 -- resolve a device name to an EXACT J-Link
#                      device name, without any interactive dialog
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File jlink_device.ps1 `
#               -JLinkBin <JLink.exe> -Device <JLINK_DEVICE> [-OutFile <file>]
#
#  Why this exists:
#    J-Link resolves a device name that is only a PREFIX of the real
#    device names by picking one of them -- and if the prefix matches
#    several, it asks the operator to pick one ("Type '?' for selection
#    dialog"). That dialog blocks a batch script. Resolving the name up
#    front, against J-Link's own device list, keeps the flash fully
#    automatic and pins the exact chip.
#
#  The device list comes from the J-Link DLL itself:
#    JLink.exe -CommanderScript <tmp>   with the line "ExpDevList <file>"
#
#  Resolution order:
#    1. exact (case-insensitive) match      -> use it
#    2. exactly one prefix match             -> use it, warn
#    3. several prefix matches               -> use the first one
#       (same order J-Link itself uses) and list all candidates
#    4. no match                             -> fail, exit 3
#
#  Exit code:
#    0 = resolved (exact name written to -OutFile)
#    1 = device list could not be read (caller may fall back)
#    3 = no device matches the configured name
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$JLinkBin,
    [Parameter(Mandatory = $true)][string]$Device,
    [string]$OutFile = ''
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $JLinkBin)) {
    Write-Output "[ERROR] JLink binary not found: $JLinkBin"
    exit 1
}

if ($Device.Trim() -eq '') {
    Write-Output "[ERROR] Device name is empty."
    exit 3
}

$tmpScript = Join-Path $env:TEMP ("codex_jlink_devlist_" + [Guid]::NewGuid().ToString('N') + ".jlink")
$tmpList   = Join-Path $env:TEMP ("codex_jlink_devlist_" + [Guid]::NewGuid().ToString('N') + ".txt")
$tmpOut    = Join-Path $env:TEMP ("codex_jlink_devlist_" + [Guid]::NewGuid().ToString('N') + ".out")
$tmpErr    = Join-Path $env:TEMP ("codex_jlink_devlist_" + [Guid]::NewGuid().ToString('N') + ".err")
$tmpIn     = Join-Path $env:TEMP ("codex_jlink_devlist_" + [Guid]::NewGuid().ToString('N') + ".in")

try {
    # "ExpDevList" dumps the DLL's device list; no target is touched.
    Set-Content -LiteralPath $tmpScript -Value ("ExpDevList " + $tmpList + "`r`nexit`r`n") -Encoding ascii
    Set-Content -LiteralPath $tmpIn -Value '' -Encoding ascii

    $proc = Start-Process -FilePath $JLinkBin `
        -ArgumentList @("-CommanderScript", $tmpScript) `
        -RedirectStandardOutput $tmpOut -RedirectStandardError $tmpErr `
        -RedirectStandardInput $tmpIn -NoNewWindow -PassThru

    if (-not $proc.WaitForExit(30000)) {
        try { $proc.Kill() } catch { }
        Write-Output "[WARN] JLink did not answer within 30s -- device list unavailable."
        exit 1
    }

    if (-not (Test-Path -LiteralPath $tmpList)) {
        Write-Output "[WARN] JLink produced no device list -- device list unavailable."
        exit 1
    }

    # Device lines look like:
    #   "YTMicro", "YTM32B1MD14G0MLHT", "Cortex-M33", {...}, {...}
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($line in [System.IO.File]::ReadLines($tmpList)) {
        if ($line -match '^\s*"[^"]*"\s*,\s*"([^"]+)"') { $names.Add($Matches[1]) }
    }

    if ($names.Count -eq 0) {
        Write-Output "[WARN] Device list is empty -- device list unavailable."
        exit 1
    }

    $want  = $Device.Trim()
    $exact = $names | Where-Object { $_ -ieq $want } | Select-Object -First 1
    if ($exact) {
        Write-Output "[jlink] Device  : $exact (exact match)"
    } else {
        $cand = @($names | Where-Object { $_.StartsWith($want, [StringComparison]::OrdinalIgnoreCase) })
        if ($cand.Count -eq 0) {
            Write-Output "[FAIL] No J-Link device matches '$want'."
            Write-Output "       The name has to be the one J-Link knows, e.g. YTM32B1MD14G0MLHT."
            Write-Output "       List the supported names with:"
            Write-Output "         JLink.exe -CommanderScript <file>   (file contains: ExpDevList <out.txt>)"
            exit 3
        }
        $exact = $cand[0]
        Write-Output "[jlink] Device  : $exact (resolved from '$want')"
        if ($cand.Count -gt 1) {
            Write-Output "[jlink] Warning: '$want' matches $($cand.Count) devices:"
            foreach ($c in $cand) { Write-Output "                  $c" }
            Write-Output "                  J-Link would ask which one to use. Put the exact name"
            Write-Output "                  into JLINK_DEVICE in project.env.bat to pin the chip."
        } else {
            Write-Output "[jlink] Note   : '$want' is not a J-Link device name; use '$exact' in project.env.bat."
        }
    }

    if ($OutFile -ne '') {
        [System.IO.File]::WriteAllText($OutFile, $exact, (New-Object System.Text.UTF8Encoding($false)))
    }
    exit 0
}
finally {
    foreach ($f in @($tmpScript, $tmpList, $tmpOut, $tmpErr, $tmpIn)) {
        if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    }
}

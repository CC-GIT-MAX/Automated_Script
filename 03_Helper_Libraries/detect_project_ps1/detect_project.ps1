# ============================================================
#  detect_project.ps1 -- derive project identity from the tree
#
#  Scans the project for two things:
#    1. any  <root>\...\Exe\*.hex   -> project base name
#    2. any  <root>\...\project.yct -> MCU family
#
#  The base name (e.g. "p2532_FUSA") becomes PROJECT_NAME,
#  BOARD_NAME and IAR_PROJECT_FILE. The "family" field of
#  project.yct becomes MCU_FAMILY.
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File detect_project.ps1 `
#               -ProjectRoot <root> [-EnvFile <path>]
#
#  With -EnvFile, the detected values are written back into
#  that project.env.bat. Only the derived identity fields are
#  touched; every other byte of the file is preserved.
#
#  Exit code: 0 -- detection problems are reported, never fatal.
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$ProjectRoot,
    [string]$EnvFile = ""
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path -LiteralPath $ProjectRoot)) {
    Write-Output "[ERROR] Project root not found: $ProjectRoot"
    exit 1
}
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')

Write-Output "[INFO] Detecting project identity under $ProjectRoot"

# Directories that never hold project sources.
$skipDirPattern = '(?i)[\\/](?:\.git|\.scripts|build_logs|flash_logs|reports|backup)[\\/]'

# ------------------------------------------------------------
#  1. project base name from <root>\...\Exe\*.hex
# ------------------------------------------------------------
$hexFiles = @()
$exeDirs = Get-ChildItem -Path $ProjectRoot -Recurse -Directory -Filter 'Exe' -ErrorAction SilentlyContinue |
           Where-Object { $_.FullName -notmatch $skipDirPattern }
foreach ($dir in $exeDirs) {
    $hexFiles += @(Get-ChildItem -LiteralPath $dir.FullName -File -Filter '*.hex' -ErrorAction SilentlyContinue)
}

# Fallback: the standard IAR layout is <subpath>\<config>\Exe\. Checking it
# directly is deterministic and does not depend on walking the whole tree
# (which can miss the folder while a build is rewriting it).
if ($hexFiles.Count -eq 0 -and $EnvFile -ne "" -and (Test-Path -LiteralPath $EnvFile)) {
    $envText = [System.Text.Encoding]::UTF8.GetString([System.IO.File]::ReadAllBytes($EnvFile))
    $envMap = @{}
    # The key is restricted to [A-Za-z_][A-Za-z0-9_]*: a greedy "([^"]+)"
    # would swallow the "=" that belongs to the value. The trailing \r? matters
    # too, .NET's multiline $ does not match before a CR.
    foreach ($m in [regex]::Matches($envText, '(?m)^[ \t]*set[ \t]+"([A-Za-z_][A-Za-z0-9_]*)=([^"\r\n]*)"[ \t]*\r?$')) {
        $envMap[$m.Groups[1].Value.Trim()] = $m.Groups[2].Value.Trim()
    }
    $sub = if ($envMap.ContainsKey('IAR_PROJECT_SUBPATH')) { $envMap['IAR_PROJECT_SUBPATH'] } else { 'EWARM' }
    $cfg = if ($envMap.ContainsKey('IAR_CONFIG')) { $envMap['IAR_CONFIG'] } else { 'FLASH' }
    $directExe = Join-Path (Join-Path (Join-Path $ProjectRoot $sub) $cfg) 'Exe'
    if (Test-Path -LiteralPath $directExe) {
        $hexFiles = @(Get-ChildItem -LiteralPath $directExe -File -Filter '*.hex' -ErrorAction SilentlyContinue)
        if ($hexFiles.Count -gt 0) {
            Write-Output ("[INFO] Found hex files via the direct IAR output path: " + $directExe)
        }
    }
}
$hexNames = @($hexFiles | ForEach-Object { $_.BaseName } | Sort-Object -Unique)

# ------------------------------------------------------------
#  2. IAR project files, used to disambiguate multiple hex files
# ------------------------------------------------------------
$ewpFiles = @(Get-ChildItem -Path $ProjectRoot -Recurse -File -Filter '*.ewp' -ErrorAction SilentlyContinue |
              Where-Object { $_.Name -notmatch '(?i)^Backup of ' -and $_.FullName -notmatch $skipDirPattern })
$ewpNames = @($ewpFiles | ForEach-Object { $_.BaseName } | Sort-Object -Unique)

$baseName = ""
$baseReason = ""
if ($hexNames.Count -gt 0) {
    $matched = @($hexNames | Where-Object { $ewpNames -contains $_ })
    if ($matched.Count -gt 0) {
        $baseName = $matched[0]
        $baseReason = "matched IAR project file $baseName.ewp"
    } else {
        $baseName = @($hexNames | Sort-Object { $_.Length }, { $_ })[0]
        $baseReason = "hex file name"
    }
    if ($hexNames.Count -gt 1) {
        Write-Output ("[WARN] Multiple .hex basenames found: " + ($hexNames -join ', ') + " -- using '$baseName' ($baseReason)")
    }
} else {
    Write-Output "[WARN] No *.hex found under any Exe\ directory -- set PROJECT_NAME / BOARD_NAME / IAR_PROJECT_FILE manually."
}

# ------------------------------------------------------------
#  3. IAR project subpath (directory holding the .ewp)
# ------------------------------------------------------------
$subPath = ""
$subPathKnown = $false
if ($baseName -ne "") {
    $ewp = $ewpFiles | Where-Object { $_.BaseName -eq $baseName } | Select-Object -First 1
    if ($ewp) {
        $parent = Split-Path -Parent $ewp.FullName
        if ($parent -eq $ProjectRoot) {
            $subPath = ""
        } else {
            $subPath = $parent.Substring($ProjectRoot.Length).TrimStart('\')
        }
        $subPathKnown = $true
    }
}

# ------------------------------------------------------------
#  4. MCU family from project.yct
# ------------------------------------------------------------
$yctFiles = @(Get-ChildItem -Path $ProjectRoot -Recurse -File -Filter 'project.yct' -ErrorAction SilentlyContinue |
              Where-Object { $_.FullName -notmatch $skipDirPattern })
$yct = $null
if ($yctFiles.Count -gt 0) {
    $yct = $yctFiles | Sort-Object { ($_.FullName -split '[\\/]').Count } | Select-Object -First 1
}

$family = ""
if ($yct) {
    $raw = ""
    try { $raw = [System.IO.File]::ReadAllText($yct.FullName) } catch { $raw = "" }
    if ($raw -ne "") {
        try {
            $json = $raw | ConvertFrom-Json
            if ($json.PSObject.Properties.Name -contains 'project' -and
                $json.project.PSObject.Properties.Name -contains 'family') {
                $family = [string]$json.project.family
            }
        } catch {
            $family = ""
        }
        if ($family -eq "") {
            $m = [regex]::Match($raw, '"family"\s*:\s*"([^"]+)"')
            if ($m.Success) { $family = $m.Groups[1].Value }
        }
    }
}
if ($family -eq "") {
    Write-Output "[WARN] No 'family' field found in project.yct -- set MCU_FAMILY manually."
}

# ------------------------------------------------------------
#  5. write the detected values back into project.env.bat
# ------------------------------------------------------------
function Set-EnvValue {
    param(
        [string]$Path,
        [string]$Key,
        [string]$Value
    )

    # ISO-8859-1 round-trips every byte 1:1, so everything outside
    # the patched line survives untouched (no BOM, no re-encoding).
    $latin1 = [System.Text.Encoding]::GetEncoding(28591)
    $text = $latin1.GetString([System.IO.File]::ReadAllBytes($Path))

    $pattern = '(?m)^([ \t]*set[ \t]+"' + [regex]::Escape($Key) + '=)[^"\r\n]*(")'
    if ([regex]::IsMatch($text, $pattern)) {
        $updated = [regex]::Replace($text, $pattern, {
            param($m) $m.Groups[1].Value + $Value + $m.Groups[2].Value
        })
    } else {
        $updated = $text.TrimEnd("`r", "`n") + "`r`nset `"$Key=$Value`"`r`n"
    }

    if ($updated -eq $text) { return $false }
    [System.IO.File]::WriteAllBytes($Path, $latin1.GetBytes($updated))
    return $true
}

$changes = @()

if ($baseName -ne "") {
    $changes += @{ Key = 'PROJECT_NAME'; Value = $baseName }
    $changes += @{ Key = 'BOARD_NAME'; Value = $baseName }
    $changes += @{ Key = 'IAR_PROJECT_FILE'; Value = "$baseName.ewp" }
}
if ($subPathKnown) {
    $changes += @{ Key = 'IAR_PROJECT_SUBPATH'; Value = $subPath }
}
if ($family -ne "") {
    $changes += @{ Key = 'MCU_FAMILY'; Value = $family }
}

if ($changes.Count -eq 0) {
    Write-Output "[WARN] Nothing detected -- project.env.bat left untouched."
    exit 0
}

foreach ($c in $changes) {
    Write-Output ("[OK]   {0,-20} = {1}" -f $c.Key, $c.Value)
}

if ($EnvFile -ne "") {
    if (-not (Test-Path -LiteralPath $EnvFile)) {
        Write-Output "[ERROR] Env file not found: $EnvFile"
        exit 1
    }
    # cmd mis-parses a UTF-8 batch file whose line endings are LF when a "set"
    # value contains non-ASCII text -- it starts executing comment fragments.
    # Normalize such a file to CRLF (byte-preserving) before touching it.
    $envBytes = [System.IO.File]::ReadAllBytes($EnvFile)
    $hasNonAscii = $false
    foreach ($b in $envBytes) {
        if ($b -gt 0x7F) { $hasNonAscii = $true; break }
    }
    $hasBareLf = $false
    for ($i = 0; $i -lt $envBytes.Length; $i++) {
        if ($envBytes[$i] -eq 10 -and ($i -eq 0 -or $envBytes[$i - 1] -ne 13)) { $hasBareLf = $true; break }
    }
    if ($hasNonAscii -and $hasBareLf) {
        # Byte-wise: adding the missing CR must not re-encode the non-ASCII bytes.
        $ms = New-Object System.IO.MemoryStream
        for ($i = 0; $i -lt $envBytes.Length; $i++) {
            if ($envBytes[$i] -eq 10 -and ($i -eq 0 -or $envBytes[$i - 1] -ne 13)) { $ms.WriteByte(13) }
            $ms.WriteByte($envBytes[$i])
        }
        [System.IO.File]::WriteAllBytes($EnvFile, $ms.ToArray())
        Write-Output "[WARN] project.env.bat has non-ASCII text and LF line endings -- converted it to CRLF (cmd mis-parses the LF form)."
    }
    $updated = 0
    foreach ($c in $changes) {
        if (Set-EnvValue -Path $EnvFile -Key $c.Key -Value $c.Value) { $updated++ }
    }
    if ($updated -gt 0) {
        Write-Output "[OK]   project.env.bat updated ($updated field(s) changed)."
    } else {
        Write-Output "[SKIP] project.env.bat already matches the detected identity."
    }
}

exit 0

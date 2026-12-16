# ============================================================
#  manifest_tools.ps1 -- resolve/deploy/sync scripts from script_manifest.json
#
#  Actions:
#    Catalog       - print every script with source/target/requires/profiles/description
#    ListProfiles  - print available profiles
#    Resolve       - print resolved script ids for -Profiles (debug)
#    Deploy        - copy profile scripts + dependency closure into a project,
#                    write <project>\.scripts\scripts.manifest
#    Sync          - sync scripts listed in <project>\.scripts\scripts.manifest
#                    (dry-run by default; use -Apply to copy; -NoBackup skips backups)
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File manifest_tools.ps1 ^
#        -Action Deploy -RepoRoot <repo> -ProjectRoot <project> -Profiles "fix-build,update"
#    powershell -NoProfile -ExecutionPolicy Bypass -File manifest_tools.ps1 ^
#        -Action Sync -RepoRoot <repo> -ProjectRoot <project> [-Apply] [-NoBackup]
#
#  Exit codes:
#    0 = success
#    1 = error / unknown profile / missing source
# ============================================================
param(
    [Parameter(Mandatory = $true)][ValidateSet('Catalog', 'ListProfiles', 'Resolve', 'Deploy', 'Sync')][string]$Action,
    [Parameter(Mandatory = $true)][string]$RepoRoot,
    [string]$ProjectRoot = '',
    [string]$Profiles = '',
    [switch]$Apply,
    [switch]$NoBackup
)

$ErrorActionPreference = 'Stop'

function Read-JsonFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "File not found: $Path"
    }
    $raw = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
    return ($raw | ConvertFrom-Json)
}

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Text, $enc)
}

function Get-FileSha256([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $hash = $sha.ComputeHash($bytes)
        return (-join ($hash | ForEach-Object { $_.ToString('x2') }))
    } finally {
        $sha.Dispose()
    }
}

function Split-ProfileList([string]$Text) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return @() }
    return @($Text -split '[,;]' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
}

function Get-ProjectRelativePath([string]$Target) {
    $t = $Target -replace '\\', '/'
    if ($t -match '^\.scripts/(.+)$') { return $Matches[1] }
    return $t
}

function ConvertTo-JsonStringLiteral([string]$Value) {
    # JSON string literal with the escapes the spec requires. Written by hand
    # instead of ConvertTo-Json because that cmdlet formats differently in
    # Windows PowerShell 5.1 (4-space, aligned) and PowerShell 7 (2-space).
    # The manifest is a tracked shared file, so a formatter change would show
    # up as a whole-file diff in every project.
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($ch in $Value.ToCharArray()) {
        $code = [int][char]$ch
        if ($ch -eq '"') { [void]$sb.Append('\"') }
        elseif ($ch -eq '\') { [void]$sb.Append('\\') }
        elseif ($code -lt 0x20) {
            if ($code -eq 8) { [void]$sb.Append('\b') }
            elseif ($code -eq 12) { [void]$sb.Append('\f') }
            elseif ($code -eq 10) { [void]$sb.Append('\n') }
            elseif ($code -eq 13) { [void]$sb.Append('\r') }
            elseif ($code -eq 9) { [void]$sb.Append('\t') }
            else { [void]$sb.AppendFormat('\u{0:x4}', $code) }
        }
        else { [void]$sb.Append($ch) }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Format-JsonStringArray([string[]]$Values) {
    if ($null -eq $Values -or $Values.Count -eq 0) { return '[]' }
    $items = @()
    foreach ($v in $Values) { $items += ('    ' + (ConvertTo-JsonStringLiteral $v)) }
    return ("[`n" + ($items -join ",`n") + "`n  ]")
}

function Write-ProjectManifest(
    [string]$Path,
    [string[]]$Profiles,
    [string[]]$Scripts,
    [string]$GeneratedBy = 'new_project.bat',
    [int]$SchemaVersion = 1
) {
    # One fixed layout for every writer. The manifest travels with the
    # repository, so its bytes must not depend on which PowerShell host wrote
    # it: LF line endings, trailing newline, UTF-8 without BOM.
    $lines = @(
        '{',
        ('  "schemaVersion": {0},' -f $SchemaVersion),
        ('  "generatedBy": {0},' -f (ConvertTo-JsonStringLiteral $GeneratedBy)),
        ('  "profiles": {0},' -f (Format-JsonStringArray $Profiles)),
        ('  "scripts": {0}' -f (Format-JsonStringArray $Scripts)),
        '}'
    )
    $text = ($lines -join "`n") + "`n"
    Write-Utf8NoBom $Path $text
}

$RepoRoot = $RepoRoot.TrimEnd('\', '/')
if (-not (Test-Path -LiteralPath $RepoRoot -PathType Container)) {
    Write-Output ("[ERROR] Repo root not found: " + $RepoRoot)
    exit 1
}
$manifestPath = Join-Path $RepoRoot 'script_manifest.json'

try {
    $manifest = Read-JsonFile $manifestPath
} catch {
    Write-Output ("[ERROR] Cannot read manifest: " + $_.Exception.Message)
    exit 1
}

if (-not $manifest.PSObject.Properties['scripts'] -or -not $manifest.PSObject.Properties['profiles']) {
    Write-Output "[ERROR] script_manifest.json must contain 'scripts' and 'profiles'."
    exit 1
}

$scriptTable = @{}
foreach ($prop in $manifest.scripts.PSObject.Properties) {
    $id = $prop.Name
    $val = $prop.Value
    $req = @()
    if ($val.PSObject.Properties['requires']) { $req = @($val.requires) }
    $autoSync = $true
    if ($val.PSObject.Properties['autoSync'] -and $val.autoSync -eq $false) { $autoSync = $false }
    $desc = ''
    if ($val.PSObject.Properties['description']) { $desc = [string]$val.description }
    $scriptTable[$id] = [pscustomobject]@{
        Id          = $id
        Source      = [string]$val.source
        Target      = [string]$val.target
        Requires    = $req
        AutoSync    = $autoSync
        Description = $desc
    }
}

$profileTable = @{}
foreach ($prop in $manifest.profiles.PSObject.Properties) {
    $id = $prop.Name
    $val = $prop.Value
    $scripts = @()
    if ($val.PSObject.Properties['scripts']) { $scripts = @($val.scripts) }
    $includes = @()
    if ($val.PSObject.Properties['includes']) { $includes = @($val.includes) }
    $desc = ''
    if ($val.PSObject.Properties['description']) { $desc = [string]$val.description }
    $profileTable[$id] = [pscustomobject]@{
        Name        = $id
        Description = $desc
        Scripts     = $scripts
        Includes    = $includes
    }
}

function Add-ScriptWithRequires([string]$ScriptId, $OutList) {
    if ($OutList.Contains($ScriptId)) { return }
    if (-not $scriptTable.ContainsKey($ScriptId)) {
        throw ("Unknown script id in manifest: " + $ScriptId)
    }
    $entry = $scriptTable[$ScriptId]
    foreach ($req in $entry.Requires) {
        Add-ScriptWithRequires ([string]$req) $OutList
    }
    if (-not $OutList.Contains($ScriptId)) {
        [void]$OutList.Add($ScriptId)
    }
}

function Resolve-ProfileToScripts([string]$ProfileName) {
    $out = New-Object System.Collections.Generic.List[string]
    if ($ProfileName -eq 'all') {
        foreach ($id in ($scriptTable.Keys | Sort-Object)) {
            Add-ScriptWithRequires ([string]$id) $out
        }
        return $out.ToArray()
    }
    if (-not $profileTable.ContainsKey($ProfileName)) {
        throw ("Unknown profile: " + $ProfileName + " (use -Action ListProfiles to see available profiles)")
    }
    $seenProfiles = @{}
    $stack = New-Object System.Collections.Stack
    $stack.Push($ProfileName)
    while ($stack.Count -gt 0) {
        $pn = [string]$stack.Pop()
        if ($seenProfiles.ContainsKey($pn)) { continue }
        $seenProfiles[$pn] = $true
        if (-not $profileTable.ContainsKey($pn)) {
            throw ("Unknown profile referenced in includes: " + $pn)
        }
        $prof = $profileTable[$pn]
        foreach ($sid in $prof.Scripts) {
            Add-ScriptWithRequires ([string]$sid) $out
        }
        foreach ($inc in $prof.Includes) {
            $stack.Push([string]$inc)
        }
    }
    return $out.ToArray()
}

function Write-ProfileList {
    Write-Output "Available profiles:"
    foreach ($name in ($profileTable.Keys | Sort-Object)) {
        $desc = $profileTable[$name].Description
        Write-Output ("  {0,-18} {1}" -f $name, $desc)
    }
    Write-Output ("  {0,-18} {1}" -f 'all', 'Select every script in the manifest')
    Write-Output ""
    Write-Output "Example: new_project.bat --profile fix-build,update"
}

function Write-Catalog {
    # Reverse map: script id -> comma-separated profile names that include it
    $members = @{}
    foreach ($id in $scriptTable.Keys) { $members[$id] = New-Object System.Collections.Generic.List[string] }
    foreach ($pn in ($profileTable.Keys | Sort-Object)) {
        $ids = @(Resolve-ProfileToScripts $pn)
        foreach ($id in $ids) {
            if ($members.ContainsKey($id) -and -not $members[$id].Contains($pn)) { [void]$members[$id].Add($pn) }
        }
    }
    Write-Output "Script catalog (from script_manifest.json):"
    Write-Output ("  {0,-22} {1,-48} {2,-30} {3}" -f 'id', 'target', 'requires', 'description')
    foreach ($id in ($scriptTable.Keys | Sort-Object)) {
        $e = $scriptTable[$id]
        $req = if ($e.Requires.Count -gt 0) { ($e.Requires -join ',') } else { '-' }
        $prof = if ($members[$id].Count -gt 0) { ($members[$id] -join ',') } else { '-' }
        Write-Output ("  {0,-22} {1,-48} [{2}] profiles=[{3}] :: {4}" -f $e.Id, $e.Target, $req, $prof, $e.Description)
    }
    Write-Output ""
    Write-Output "Use 'Deploy' plus the needed profiles (or 'Resolve' to inspect a profile)."
}

try {
    switch ($Action) {
        'Catalog' {
            Write-Catalog
            exit 0
        }
        'ListProfiles' {
            Write-ProfileList
            exit 0
        }
        'Resolve' {
            $profileList = @(Split-ProfileList $Profiles)
            if ($profileList.Count -eq 0) {
                throw "Resolve needs -Profiles"
            }
            $resolved = New-Object System.Collections.Generic.List[string]
            foreach ($pn in $profileList) {
                $ids = @(Resolve-ProfileToScripts $pn)
                foreach ($id in $ids) {
                    if (-not $resolved.Contains($id)) { [void]$resolved.Add($id) }
                }
            }
            foreach ($id in $resolved) { Write-Output $id }
            exit 0
        }
        'Deploy' {
            if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { throw "Deploy needs -ProjectRoot" }
            $ProjectRoot = $ProjectRoot.TrimEnd('\', '/')
            if (-not (Test-Path -LiteralPath $ProjectRoot -PathType Container)) {
                throw ("Project root not found: " + $ProjectRoot)
            }
            $profileList = @(Split-ProfileList $Profiles)
            if ($profileList.Count -eq 0) {
                Write-Output "[INFO] No --profile selected: no scripts are deployed."
                Write-ProfileList
                # No manifest is written in this case. An EMPTY manifest would
                # put update_scripts.bat into manifest mode with an empty script
                # list: it would sync nothing and never fall back to the legacy
                # list again, so a project bootstrapped without --profile would
                # silently lose its script stack.
                Write-Output "[INFO] No .scripts\scripts.manifest written (no profile selected)."
                exit 0
            }
            $resolved = New-Object System.Collections.Generic.List[string]
            foreach ($pn in $profileList) {
                $ids = @(Resolve-ProfileToScripts $pn)
                foreach ($id in $ids) {
                    if (-not $resolved.Contains($id)) { [void]$resolved.Add($id) }
                }
            }
            $scriptsDir = Join-Path $ProjectRoot '.scripts'
            if (-not (Test-Path -LiteralPath $scriptsDir -PathType Container)) {
                New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            }
            foreach ($id in $resolved) {
                $entry = $scriptTable[$id]
                $src = Join-Path $RepoRoot ($entry.Source -replace '/', '\')
                if (-not (Test-Path -LiteralPath $src -PathType Leaf)) {
                    throw ("Template source missing for '" + $id + "': " + $src)
                }
                $dst = Join-Path $ProjectRoot ($entry.Target -replace '/', '\')
                $parent = Split-Path -Parent $dst
                if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
                    New-Item -ItemType Directory -Path $parent -Force | Out-Null
                }
                Copy-Item -LiteralPath $src -Destination $dst -Force
                Write-Output ("[OK] {0} -> {1}" -f $id, $entry.Target)
            }
            Write-Output ("[OK] Deployed {0} script(s) from profile(s): {1}" -f $resolved.Count, ($profileList -join ', '))
            $manifestOut = Join-Path $scriptsDir 'scripts.manifest'
            Write-ProjectManifest -Path $manifestOut -Profiles $profileList -Scripts @($resolved) -GeneratedBy 'new_project.bat'
            Write-Output ("[OK] Wrote project manifest: " + $manifestOut)
            exit 0
        }
        'Sync' {
            if ([string]::IsNullOrWhiteSpace($ProjectRoot)) { throw "Sync needs -ProjectRoot" }
            $ProjectRoot = $ProjectRoot.TrimEnd('\', '/')
            $scriptsDir = Join-Path $ProjectRoot '.scripts'
            $projectManifestPath = Join-Path $scriptsDir 'scripts.manifest'
            if (-not (Test-Path -LiteralPath $projectManifestPath -PathType Leaf)) {
                throw ("Project manifest not found: " + $projectManifestPath)
            }
            $projectManifest = Read-JsonFile $projectManifestPath
            $storedScripts = @()
            if ($projectManifest.PSObject.Properties['scripts']) { $storedScripts = @($projectManifest.scripts) }
            $resolved = New-Object System.Collections.Generic.List[string]
            foreach ($sid in $storedScripts) {
                Add-ScriptWithRequires ([string]$sid) $resolved
            }
            foreach ($id in $resolved) {
                $entry = $scriptTable[$id]
                if (-not $entry.AutoSync) {
                    Write-Output ("  [SKIP]  {0} (manual sync only)" -f $entry.Target)
                }
            }
            $plans = @()
            $changeCount = 0
            $newCount = 0
            foreach ($id in $resolved) {
                $entry = $scriptTable[$id]
                if (-not $entry.AutoSync) { continue }
                $src = Join-Path $RepoRoot ($entry.Source -replace '/', '\')
                if (-not (Test-Path -LiteralPath $src -PathType Leaf)) {
                    throw ("Template source missing for '" + $id + "': " + $src)
                }
                $dst = Join-Path $ProjectRoot ($entry.Target -replace '/', '\')
                $status = 'SAME'
                if (-not (Test-Path -LiteralPath $dst -PathType Leaf)) {
                    $status = 'NEW'
                    $newCount++
                } elseif ((Get-FileSha256 $src) -ne (Get-FileSha256 $dst)) {
                    $status = 'DIFF'
                    $changeCount++
                }
                $plans += [pscustomobject]@{ Id = $id; Entry = $entry; Src = $src; Dst = $dst; Status = $status }
                if ($status -eq 'SAME') {
                    Write-Output ("  [SAME]  {0} - no change" -f $entry.Target)
                } elseif ($status -eq 'DIFF') {
                    Write-Output ("  [DIFF]  {0} - will be updated" -f $entry.Target)
                } else {
                    Write-Output ("  [NEW]   {0} - will be added" -f $entry.Target)
                }
            }
            if ($changeCount -eq 0 -and $newCount -eq 0) {
                Write-Output "[OK] All scripts are up to date."
                exit 0
            }
            Write-Output ("Summary: {0} to update, {1} to add." -f $changeCount, $newCount)
            $doApply = [bool]$Apply
            if (-not $doApply) {
                $answer = Read-Host "Apply these changes? (y/N)"
                # A $null answer (no interactive stdin) makes -notmatch return
                # $null, which is falsy: the abort branch would be skipped and
                # the dry run would write files anyway. Test the match result
                # instead of the negated comparison, so "no answer" aborts.
                if (-not ($answer -match '^(?i)y$')) {
                    Write-Output "Aborted."
                    exit 0
                }
                $doApply = $true
            }
            if ($doApply) {
                if (-not $NoBackup) {
                    $ts = Get-Date -Format 'yyyyMMdd_HHmmss'
                    $backupDir = Join-Path (Join-Path $scriptsDir 'backup') $ts
                    foreach ($plan in $plans) {
                        if ($plan.Status -ne 'DIFF') { continue }
                        $rel = Get-ProjectRelativePath $plan.Entry.Target
                        $bf = Join-Path $backupDir ($rel -replace '/', '\')
                        $bp = Split-Path -Parent $bf
                        if ($bp -and -not (Test-Path -LiteralPath $bp -PathType Container)) {
                            New-Item -ItemType Directory -Path $bp -Force | Out-Null
                        }
                        Copy-Item -LiteralPath $plan.Dst -Destination $bf -Force
                    }
                    Write-Output ("Backed up changed scripts to " + $backupDir)
                }
                foreach ($plan in $plans) {
                    if ($plan.Status -eq 'SAME') { continue }
                    $parent = Split-Path -Parent $plan.Dst
                    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
                        New-Item -ItemType Directory -Path $parent -Force | Out-Null
                    }
                    Copy-Item -LiteralPath $plan.Src -Destination $plan.Dst -Force
                    if ($plan.Status -eq 'DIFF') {
                        Write-Output ("  [OK]   {0} (updated)" -f $plan.Entry.Target)
                    } else {
                        Write-Output ("  [OK]   {0} (added)" -f $plan.Entry.Target)
                    }
                }
                $profilesOut = @()
                if ($projectManifest.PSObject.Properties['profiles']) { $profilesOut = @($projectManifest.profiles) }
                Write-ProjectManifest -Path $projectManifestPath -Profiles $profilesOut -Scripts @($resolved) -GeneratedBy 'update_scripts.bat'
                Write-Output "[DONE] Scripts updated. Your project.env.bat was preserved."
            }
            exit 0
        }
    }
} catch {
    Write-Output ("[ERROR] " + $_.Exception.Message)
    exit 1
}

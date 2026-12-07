# ============================================================
#  generate_agents.ps1 -- generate a project AGENTS.md
#
#  Fills the file from three sources:
#    1. .scripts\project.env.bat   human-confirmed facts (the AGENTS_* fields)
#    2. the IAR project file (.ewp) compiler settings, groups, linker script
#    3. the source tree             directory map, entry points
#
#  Sections marked "<!-- FILL:MODEL -->" are left for a model to fill.
#  Pass -Codex to hand them to "codex exec" right after generating.
#
#  Usage:
#    powershell -NoProfile -ExecutionPolicy Bypass -File generate_agents.ps1 `
#               -ProjectRoot <root> [-EnvFile <path>] [-OutputFile <path>] [-Codex]
#
#  Exit code:
#    0 = generated
#    1 = bad input (missing root / env / template)
# ============================================================

param(
    [Parameter(Mandatory = $true)][string]$ProjectRoot,
    [string]$EnvFile = "",
    [string]$OutputFile = "",
    [switch]$Codex
)

$ErrorActionPreference = 'Continue'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$TemplateFile = Join-Path $ScriptDir 'agents_template.md'
$CodexPromptFile = Join-Path $ScriptDir 'agents_fill_prompt.md'

if (-not (Test-Path -LiteralPath $ProjectRoot)) {
    Write-Output "[ERROR] Project root not found: $ProjectRoot"
    exit 1
}
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')

if ($EnvFile -eq "") { $EnvFile = Join-Path $ProjectRoot '.scripts\project.env.bat' }
if ($OutputFile -eq "") { $OutputFile = Join-Path $ProjectRoot 'AGENTS.md' }
if (-not (Test-Path -LiteralPath $EnvFile)) {
    Write-Output "[ERROR] Env file not found: $EnvFile"
    exit 1
}
if (-not (Test-Path -LiteralPath $TemplateFile)) {
    Write-Output "[ERROR] Template not found: $TemplateFile"
    exit 1
}

# ------------------------------------------------------------
#  1. project.env.bat -> key/value map
# ------------------------------------------------------------
$envMap = @{}
$latin1 = [System.Text.Encoding]::GetEncoding(28591)
$envBytes = [System.IO.File]::ReadAllBytes($EnvFile)
$envText = [System.Text.Encoding]::UTF8.GetString($envBytes)

# cmd mis-parses a UTF-8 batch file whose line endings are LF when a "set"
# value contains non-ASCII text -- it starts executing comment fragments.
# Normalize such a file to CRLF (byte-preserving) and say so.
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

# Two details matter here:
#  - the key is restricted to [A-Za-z_][A-Za-z0-9_]*, otherwise a greedy
#    "([^"]+)" swallows the "=" that belongs to the value and the key comes
#    out as "<KEY>=<value prefix>";
#  - the trailing \r? matters, .NET's multiline $ does not match before a CR,
#    so a CRLF env file would silently parse as "no fields at all".
foreach ($m in [regex]::Matches($envText, '(?m)^[ \t]*set[ \t]+"([A-Za-z_][A-Za-z0-9_]*)=([^"\r\n]*)"[ \t]*\r?$')) {
    $envMap[$m.Groups[1].Value.Trim()] = $m.Groups[2].Value.Trim()
}

function Get-EnvValue {
    param([string]$Key, [string]$Default = "")
    if ($envMap.ContainsKey($Key) -and $envMap[$Key] -ne "") { return $envMap[$Key] }
    return $Default
}

# ------------------------------------------------------------
#  2. IAR project file -> compiler facts
# ------------------------------------------------------------
$ewpRel = (Get-EnvValue 'IAR_PROJECT_SUBPATH' 'EWARM')
$ewpName = Get-EnvValue 'IAR_PROJECT_FILE' ''
if ($ewpName -eq "") { $ewpName = (Get-ChildItem -Path (Join-Path $ProjectRoot $ewpRel) -Filter '*.ewp' -File -ErrorAction SilentlyContinue | Select-Object -First 1).Name }
$ewpPath = ""
if ($ewpName -ne "") {
    $candidate = Join-Path (Join-Path $ProjectRoot $ewpRel) $ewpName
    if (Test-Path -LiteralPath $candidate) { $ewpPath = $candidate }
}

$defines = @()
$includes = @()
$iarVersion = ""
$configNames = @()
$groupRows = @()
$linkerScript = ""

if ($ewpPath -ne "") {
    try {
        [xml]$ewp = Get-Content -LiteralPath $ewpPath -Raw
        $defines = @($ewp.SelectNodes("//option[name='CCDefines']/state") | ForEach-Object { $_.InnerText.Trim() } | Where-Object { $_ -ne "" } | Sort-Object -Unique)
        $includes = @($ewp.SelectNodes("//option[name='CCIncludePath2']/state") | ForEach-Object { $_.InnerText.Trim() } | Where-Object { $_ -ne "" } | Sort-Object -Unique)
        $iarVersion = (($ewp.SelectNodes("//option[name='OGProductVersion']/state") | Select-Object -First 1).InnerText).Trim()
        $configNames = @($ewp.SelectNodes("//configuration/name") | ForEach-Object { $_.InnerText.Trim() } | Sort-Object -Unique)
        $linkerScript = (($ewp.SelectNodes("//option[name='IlinkIcfFile']/state") | Select-Object -First 1).InnerText).Trim()

        foreach ($g in $ewp.SelectNodes("//group")) {
            $gname = $g.SelectSingleNode("name").InnerText.Trim()
            $files = @($g.SelectNodes("file/name") | ForEach-Object { $_.InnerText.Trim() })
            if ($files.Count -eq 0) { continue }
            $dir = ""
            if ($files.Count -gt 0) {
                $rel = $files[0] -replace '\\', '/'
                $idx = $rel.LastIndexOf('/')
                if ($idx -gt 0) { $dir = $rel.Substring(0, $idx) }
            }
            $groupRows += [pscustomobject]@{ Name = $gname; Count = $files.Count; Dir = $dir }
        }
    } catch {
        Write-Output ("[WARN] Could not parse the IAR project file: " + $_.Exception.Message)
    }
}

# ------------------------------------------------------------
#  3. source tree -> directory map and entry points
# ------------------------------------------------------------
$skipDirs = @('.git', '.scripts', 'build_logs', 'flash_logs', 'reports', 'backup', 'rtt', 'node_modules', 'dist', 'build', '__pycache__', '.vs', '.idea')
$buildOutputPattern = '(?i)[\\/](EWARM[\\/](FLASH|settings|Obj|List|Debug|Release|Output))[\\/]'

$dirRows = @()
foreach ($d in (Get-ChildItem -Path $ProjectRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
    if ($skipDirs -contains $d.Name.ToLower()) { continue }
    $all = @(Get-ChildItem -Path $d.FullName -Recurse -File -ErrorAction SilentlyContinue |
             Where-Object { $_.FullName -notmatch $buildOutputPattern })
    $code = @($all | Where-Object { $_.Extension -match '^\.(c|h|cpp|hpp|s|asm)$' })
    $exts = ($code | Group-Object Extension | Sort-Object Count -Descending | Select-Object -First 3 | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
    $dirRows += [pscustomobject]@{
        Name = $d.Name
        Total = $all.Count
        Code = $code.Count
        Exts = $exts
    }
}

$entryNames = @('main.c', 'main.cpp', 'main.h', 'app_main.c', 'startup.c')
$entryPoints = @(Get-ChildItem -Path $ProjectRoot -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $entryNames -contains $_.Name.ToLower() } |
    ForEach-Object { $_.FullName.Substring($ProjectRoot.Length + 1).Replace('\', '/') } |
    Sort-Object -Unique)

# ------------------------------------------------------------
#  4. render the markdown
# ------------------------------------------------------------
$dirTable = ""
if ($dirRows.Count -gt 0) {
    $dirTable = "| 目录 | 文件总数 | 源码文件 | 主要类型 |`n|---|---|---|---|"
    foreach ($r in $dirRows) {
        $dirTable += "`n| ``$($r.Name)`` | $($r.Total) | $($r.Code) | $($r.Exts) |"
    }
} else {
    $dirTable = "_（目录树为空）_"
}

$groupTable = ""
if ($groupRows.Count -gt 0) {
    # Aggregate by the top level source dir so the table stays scannable.
    $byTop = @{}
    foreach ($r in $groupRows) {
        $rel = ($r.Dir -replace '\\', '/')
        $rel = $rel -replace '^\$PROJ_DIR\$/\.\./', ''
        $top = ($rel -split '/')[0]
        if ($top -eq "") { $top = "(root)" }
        if (-not $byTop.ContainsKey($top)) { $byTop[$top] = @() }
        $byTop[$top] += $r
    }
    $groupTable = "| 源码层 | IAR 分组数 | 文件数 | 分组 |`n|---|---|---|---|"
    foreach ($k in ($byTop.Keys | Sort-Object)) {
        $items = $byTop[$k]
        $cnt = ($items | Measure-Object -Property Count -Sum).Sum
        $allNames = @($items | ForEach-Object { $_.Name })
        $uniq = @($allNames | Sort-Object -Unique)
        $shown = ($uniq | Select-Object -First 8) -join ', '
        if ($uniq.Count -gt 8) { $shown += " 等 $($uniq.Count) 种" }
        $groupTable += "`n| ``$k`` | $($allNames.Count) | $cnt | $shown |"
    }
} else {
    $groupTable = "_（未解析到 IAR 分组）_"
}

# ---- RTT integration detection -----------------------------------------
$rttHeader = @(Get-ChildItem -Path $ProjectRoot -Recurse -File -Filter 'SEGGER_RTT.h' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch $buildOutputPattern })
$rttSection = ""
if ($rttHeader.Count -gt 0) {
    $rttDir = $rttHeader[0].DirectoryName.Substring($ProjectRoot.Length + 1).Replace('\', '/')
    $inEwp = $false
    if ($ewpPath -ne "") {
        foreach ($g in $groupRows) {
            if ($g.Dir -and $g.Dir.Replace('\', '/').EndsWith($rttDir)) { $inEwp = $true; break }
        }
    }
    if ($inEwp) {
        $ewpLine = '- IAR 工程里**已**登记这些文件（`.ewp` 的对应 group 里能找到）。'
    } else {
        $ewpLine = '- IAR 工程里**没有**登记这些文件 —— **检查 `.ewp` 的对应 group**，没登记就不会被编译。'
    }
    $rttSection = @(
        ('本工程已集成 **SEGGER 官方 RTT**（`SEGGER_RTT.h` 位于 `{0}`）。' -f $rttDir)
        ''
        '```c'
        '#include "SEGGER_RTT.h"'
        ''
        'SEGGER_RTT_Init();                              // 启动时调一次'
        'SEGGER_RTT_printf(0, "hello %d\r\n", value);   // 必须 channel 0'
        '```'
        ''
        '- **只用 channel 0**。其它通道要在 `main()` 里先 `SEGGER_RTT_ConfigUpBuffer()`。'
        $ewpLine
        '- 观察方式：`.scripts\rtt_viewer.bat`（自动带上 `JLINK_DEVICE` / 接口 / 速度）。'
        '- 量产固件请在 IAR 的 Defined Symbols 里加开关，把这条通道编掉。'
    ) -join "`n"
} else {
    $rttSection = '_（本工程尚未集成 SEGGER RTT。需要 RTT 输出时参考 `05_Documentation/operation_guides/00-quick-start.md` 的「坑 ③」：官方 4 个文件放到参与编译的源码目录 + 登记进 `.ewp` + 把该目录加进 include path。）_'
}

$entryText = ""
if ($entryPoints.Count -gt 0) {
    $entryText = ($entryPoints | ForEach-Object { "- ``$_``" }) -join "`n"
} else {
    $entryText = "_（未识别到明显入口文件）_"
}

$definesText = ""
if ($defines.Count -gt 0) { $definesText = ($defines -join "`n") } else { $definesText = "_（IAR 工程里没有定义任何宏）_" }

$extraSym = Get-EnvValue 'AGENTS_EXTRA_SYMBOLS' ""
if ($extraSym -ne "") { $definesText += "`n$extraSym" }

$includesText = ""
if ($includes.Count -gt 0) { $includesText = ($includes -join "`n") } else { $includesText = "_（IAR 工程里没有配置包含路径）_" }

$extraInc = Get-EnvValue 'AGENTS_EXTRA_INCLUDES' ""
if ($extraInc -ne "") { $includesText += "`n$extraInc" }

$linkerText = ""
if ($linkerScript -ne "") { $linkerText = $linkerScript } else { $linkerText = "_（未在 IAR 工程里找到链接脚本）_" }

$reviewAreas = Get-EnvValue 'AGENTS_REVIEW_AREAS' ""
if ($reviewAreas -eq "") {
    $reviewAreas = @'
- 改启动文件 / 中断向量表 / 链接脚本（`*.icf` / `*.sct`）—— **必须**由 senior 工程师 review
- 改 `.ewp` / `.eww` 工程文件 —— 会影响全局编译选项，同样要 review
- 改 `Mcal` / `SafLib` 下的安全库代码 —— 需要跑对应的自检用例
'@
}

$notes = Get-EnvValue 'AGENTS_NOTES' ""
if ($notes -eq "") { $notes = '_（暂无额外备注）_' }

# ---- coding style skill -------------------------------------------------
$skillCandidates = @(
    (Join-Path $env:USERPROFILE '.codex\skills\c-coding-style\SKILL.md'),
    (Join-Path $env:USERPROFILE '.agents\skills\c-coding-style\SKILL.md'),
    (Join-Path $env:USERPROFILE '.codex\skills\c-coding-standard\SKILL.md'),
    (Join-Path $env:USERPROFILE '.agents\skills\c-coding-standard\SKILL.md')
)
$skillPath = ""
foreach ($c in $skillCandidates) { if (Test-Path -LiteralPath $c) { $skillPath = $c; break } }

$styleStandard = Get-EnvValue 'AGENTS_CODE_STANDARD' ""
if ($styleStandard -eq "") { $styleStandard = 'c-coding-style' }

$codeStyleRules = @()
$codeStyleRules += ('- **新写 / 改 `.c` / `.h` 之前，先用 `{0}` 技能**。' -f $styleStandard)
if ($skillPath -ne "") {
    # 不写死本机绝对路径：AGENTS.md 可能入库共享，各人的 skill 目录不同。
    # 按技能名调用即可，Agent 会在自己的宿主里解析。
    $codeStyleRules += ('  按技能名 `{0}` 调用。各宿主 skill 目录不同：Codex `~/.codex/skills/`、MiniMax Code `~/.minimax/skills/`、Claude CLI `%CLAUDE_CONFIG_DIR%\skills\`。' -f $styleStandard)
} else {
    $codeStyleRules += ('  按技能名 `{0}` 调用即可。' -f $styleStandard)
}
$codeStyleRules += '  它是一套**硬规则集**：命名、布局、控制流、宏、内存安全、并发、Doxygen 注释。' +
    '违反是 bug，不是风格偏好 —— 不要用 "风格原因" 解释掉。'
$codeStyleRules += '- review 时逐条对照技能的硬规则交叉检查，违规要明确指出来。'
$codeStyleRules += '- **已有代码不一定符合规范**：改老代码时，先说明它违反哪条，再决定是修还是保留。'
$codeStyleRules += '- C++ / Objective-C 文件不适用这套规范。'
$codeStyleRulesText = ($codeStyleRules -join "`n")

$projectType = Get-EnvValue 'AGENTS_PROJECT_TYPE' ""
if ($projectType -eq "") { $projectType = '_（待补充：在 `project.env.bat` 的 `AGENTS_PROJECT_TYPE` 里填）_' }

$codeStandard = Get-EnvValue 'AGENTS_CODE_STANDARD' ""
if ($codeStandard -eq "") { $codeStandard = '_（待补充：在 `project.env.bat` 的 `AGENTS_CODE_STANDARD` 里填）_' }

# ---- imported documents -------------------------------------------------
function Get-DemotedContent {
    param([string]$Text)
    $lines = $Text -split "`r?`n"
    $out = @()
    $inFence = $false
    foreach ($l in $lines) {
        if ($l -match '^\s*(```|~~~)') { $inFence = -not $inFence; $out += $l; continue }
        if (-not $inFence -and $l -match '^(#{1,5})\s') {
            $out += ('#' + $l)
            continue
        }
        $out += $l
    }
    return ($out -join "`n")
}

$importBlocks = ""
$importList = Get-EnvValue 'AGENTS_IMPORTS' ""

# ---- shared import list (committed with the repo) ---------------------------
# .scripts\agents.imports.txt lives in the repository and is shared by the team.
# One path per line, relative to the project root, '#' starts a comment.
# This is where team-shared documents belong: the machine-local
# project.env.bat is git-ignored, so a new clone would otherwise lose them.
$sharedImportsFile = Join-Path $ProjectRoot '.scripts\agents.imports.txt'
$sharedImports = ""
if (Test-Path -LiteralPath $sharedImportsFile) {
    $sharedImports = (@(Get-Content -LiteralPath $sharedImportsFile -Encoding UTF8 |
        ForEach-Object { ($_ -split '#')[0].Trim() } |
        Where-Object { $_ -ne '' }) -join ';')
    Write-Output ("[INFO] Shared import list: " + $sharedImportsFile)
}

# Merge both sources, keep the order, drop duplicates.
# Origin is kept so the generated file can tell the reader which imports are
# team-shared (valid on every machine) and which are this machine's own.
$allImports = New-Object System.Collections.Generic.List[object]
foreach ($pair in @(@{ Text = $importList; Origin = 'env' }, @{ Text = $sharedImports; Origin = 'shared' })) {
    if (-not $pair.Text) { continue }
    foreach ($i in ($pair.Text -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })) {
        $exists = $false
        foreach ($e in $allImports) { if ($e.Path -eq $i) { $exists = $true; break } }
        if (-not $exists) { $allImports.Add([pscustomobject]@{ Path = $i; Origin = $pair.Origin }) }
    }
}

if ($allImports.Count -gt 0) {
    foreach ($entry in $allImports) {
        $item = $entry.Path
        # A relative path is resolved against the project root, so it stays valid
        # on every machine. The heading keeps the ORIGINAL spelling: after commit
        # a teammate sees a repo-relative path, not this machine's absolute one.
        $resolved = $item
        if (-not [System.IO.Path]::IsPathRooted($item)) {
            $resolved = Join-Path $ProjectRoot $item
        }
        if (-not (Test-Path -LiteralPath $resolved)) {
            Write-Output ("[WARN] Import document not found, skipped: " + $item)
            continue
        }
        $raw = $latin1.GetString([System.IO.File]::ReadAllBytes($resolved))
        try { $raw = [System.IO.File]::ReadAllText($resolved) } catch { }
        if ($entry.Origin -eq 'shared') {
            $originNote = '> 由 ``.scripts\agents.imports.txt`` 指定 —— **团队共享**，随仓库入库，各机器路径一致。'
        } else {
            $originNote = '> 由 ``project.env.bat`` 的 ``AGENTS_IMPORTS`` 指定 —— **本机私有配置**（该文件已被 gitignore）。'
        }
        # 绝对路径只写文件名：AGENTS.md 可能入库共享，写死本机路径会让别人看到
        # 悬空引用。相对路径原样保留，方便点击跳转。
        $displayPath = $item
        if ([System.IO.Path]::IsPathRooted($item)) {
            $displayPath = Split-Path $item -Leaf
        }
        $importBlocks += "`n## 导入文档：$displayPath`n`n$originNote`n`n" + (Get-DemotedContent $raw)
    }
}

$values = @{
    'PROJECT_NAME'     = (Get-EnvValue 'PROJECT_NAME' 'UNKNOWN')
    'BOARD_NAME'       = (Get-EnvValue 'BOARD_NAME' 'UNKNOWN')
    'MCU_FAMILY'       = (Get-EnvValue 'MCU_FAMILY' 'UNKNOWN')
    'PROJECT_TYPE'     = $projectType
    'CODE_STANDARD'    = $codeStandard
    'IAR_VERSION'      = $(if ($iarVersion -ne "") { $iarVersion } else { "（未从 .ewp 读到版本）" })
    'LOG_DIR'          = (Get-EnvValue 'LOG_DIR' 'build_logs')
    'JLINK_DEVICE'     = (Get-EnvValue 'JLINK_DEVICE' 'UNSPECIFIED')
    'JLINK_IF'         = (Get-EnvValue 'JLINK_IF' 'SWD')
    'JLINK_SPEED'      = (Get-EnvValue 'JLINK_SPEED' '4000')
    'IAR_CONFIG'       = (Get-EnvValue 'IAR_CONFIG' 'UNSPECIFIED')
    'IAR_PROJECT_PATH' = $(if ($ewpPath -ne "") { $ewpPath.Substring($ProjectRoot.Length + 1).Replace('\', '/') } else { "（未找到 .ewp）" })
    'EWP_FILE'         = $(if ($ewpPath -ne "") { $ewpPath.Substring($ProjectRoot.Length + 1).Replace('\', '/') } else { "（未找到 .ewp）" })
    'DIR_TABLE'        = $dirTable
    'GROUP_TABLE'      = $groupTable
    'ENTRY_POINTS'     = $entryText
    'DEFINED_SYMBOLS'  = $definesText
    'INCLUDE_PATHS'    = $includesText
    'LINKER_SCRIPT'    = $linkerText
    'REVIEW_AREAS'     = $reviewAreas
    'RTT_SECTION'      = $rttSection
    'CODE_STYLE_RULES' = $codeStyleRulesText
    'NOTES'            = $notes
    'IMPORT_BLOCKS'    = $importBlocks
}

$templateText = [System.IO.File]::ReadAllText($TemplateFile)
$out = [regex]::Replace($templateText, '\{\{([A-Z_]+)\}\}', {
    param($m)
    $key = $m.Groups[1].Value
    if ($values.ContainsKey($key)) { return $values[$key] }
    return $m.Value
})

# ---- keep already model-filled FILL:MODEL sections ----------------------
# Re-running the generator must not wipe what a model already wrote.
$existingText = ""
if (Test-Path -LiteralPath $OutputFile) { $existingText = [System.IO.File]::ReadAllText($OutputFile) }
$filled = @{}
if ($existingText -match 'AGENTS-GENERATED-BY') {
    $rx = [regex]'(?s)<!-- FILL:MODEL:\s*([^>]*?)\s*-->(.*?)(?=\r?\n##\s)'
    foreach ($m in $rx.Matches($existingText)) {
        $key = $m.Groups[1].Value.Trim()
        $body = $m.Groups[2].Value
        if ($body -notmatch 'FILL:PLACEHOLDER') { $filled[$key] = $body }
    }
}
foreach ($k in $filled.Keys) {
    $pat = '(?s)(<!-- FILL:MODEL:\s*' + [regex]::Escape($k) + '\s*-->).*?(?=\r?\n##\s)'
    $out = [regex]::Replace($out, $pat, {
        param($m)
        $m.Groups[1].Value + $filled[$k]
    })
}

# ---- write it -----------------------------------------------------------
$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$out = ($out -replace "`r`n", "`n") -replace "`r", "`n"
if (-not $out.EndsWith("`n")) { $out += "`n" }

if (Test-Path -LiteralPath $OutputFile) {
    $existing = [System.IO.File]::ReadAllText($OutputFile)
    if ($existing -notmatch 'AGENTS-GENERATED-BY') {
        $backup = "$OutputFile.$(Get-Date -Format 'yyyyMMdd_HHmmss').bak"
        Copy-Item -LiteralPath $OutputFile -Destination $backup -Force
        Write-Output ("[WARN] Existing AGENTS.md was not generated by this tool; backed up to " + (Split-Path -Leaf $backup))
    }
}
[System.IO.File]::WriteAllText($OutputFile, $out, $utf8Bom)
Write-Output ("[OK] Generated " + $OutputFile)

$pending = ([regex]::Matches($out, '<!-- FILL:PLACEHOLDER -->')).Count
if ($pending -gt 0) {
    Write-Output ("[INFO] $pending section(s) still hold the placeholder -- run with -Codex, or hand 'agents_fill_prompt.md' to Codex.")
} else {
    Write-Output "[INFO] All model sections are filled; re-running keeps them."
}

# ---- optional: let codex fill the model sections ------------------------
if ($Codex) {
    if (-not (Test-Path -LiteralPath $CodexPromptFile)) {
        Write-Output ("[ERROR] Codex prompt file not found: " + $CodexPromptFile)
        exit 1
    }
    $cmd = Get-Command codex -ErrorAction SilentlyContinue
    if (-not $cmd) {
        Write-Output "[ERROR] codex command not found. Install Codex CLI and add it to PATH."
        exit 1
    }
    $prompt = [System.IO.File]::ReadAllText($CodexPromptFile)
    Write-Output "[INFO] Handing the FILL:MODEL sections to codex..."
    & codex exec --skip-git-repo-check -C "$ProjectRoot" -s workspace-write $prompt
    $rc = $LASTEXITCODE
    if ($rc -ne 0) {
        Write-Output "[WARN] codex returned a non-zero exit code ($rc). Fill the marked sections manually if needed."
    } else {
        Write-Output "[OK] codex finished."
    }
}

exit 0

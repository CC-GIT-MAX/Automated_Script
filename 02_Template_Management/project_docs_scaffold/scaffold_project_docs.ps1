<#
.SYNOPSIS
    把一个新工程接入本工作区的文档体系（建 docs\、写四件套、git init、
    在工作区 AGENTS.md 登记路由表、刷新芯片级派生视图）。

.DESCRIPTION
    本脚本是"新工程接入"的**唯一实现**，放在脚本仓里（该仓有远端，跨设备同步）。
    MCP 插件 mcp-automation-stack 的 scaffold_project_docs 工具是它的薄壳。

    做的事（对应工作区总纲 §10「新工程接入清单」）：
      1. 校验工作区根（必须同时含 Project\ 与 shared\）
      2. 建 <工程根>\docs\
      3. 写五份文档骨架：INDEX / STATUS / DECISIONS / KNOWN_ISSUES / WRITEBACK_RULES
      4. 往 .gitignore 补两条本工程专属规则（/AGENTS.md 与 /docs/UM-*.pdf）
      5. git init（工程还没建仓时）
      6. 在工作区根 AGENTS.md 的「工程路由表」里加一行
      7. 在工作区根跑一次聚合脚本，刷新 shared\chips\<芯片>\ 派生视图

    默认全量执行（1~7）。加 -DryRun 只报告计划、不落盘。

    ⚠ 只读不改真源：KNOWN_ISSUES.md 的条目由人/agent 维护，脚本只建骨架。

.PARAMETER WorkspaceRoot
    工作区根目录（同时含 Project\ 与 shared\）。

.PARAMETER ProjectPath
    新工程的位置。相对路径按「相对 <工作区根>\Project\」解释（如 GD_Micro\NewProj），
    也接受绝对路径。

.PARAMETER ProjectName
    工程名。默认取目录名。会填进模板占位符与路由表。

.PARAMETER Role
    一句话定位（如「单模块试验工程」），会填进 INDEX.md 与路由表。

.PARAMETER Chip
    芯片型号（如 GD32A511），决定派生视图目录 shared\chips\<芯片>\。

.PARAMETER Summary
    一句话说明工程是干什么的，填进 INDEX.md 顶部。

.PARAMETER Stage
    当前阶段名，填进 STATUS.md 顶部。

.PARAMETER ScriptRepoRoot
    脚本仓路径。默认按 <工作区根>\scripts\Automated_Script_Summary 找。

.PARAMETER DryRun
    只输出计划，不创建任何文件、不跑 git、不跑聚合。

.PARAMETER NoGitInit
    跳过 git init。

.PARAMETER NoRegisterAgents
    跳过在工作区 AGENTS.md 登记路由表。

.PARAMETER NoAggregate
    跳过刷新芯片级派生视图。

.PARAMETER Force
    覆盖已存在的文档（默认跳过并报告）。

.PARAMETER Json
    以 JSON 输出结果（给 MCP 薄壳解析）。

.EXAMPLE
    pwsh -NoProfile -File scaffold_project_docs.ps1 -WorkspaceRoot D:\working_file\WorkSpace `
        -ProjectPath GD_Micro\GD32A511_NewProj -ProjectName GD32A511_NewProj `
        -Chip GD32A511 -Role "单模块试验工程" -DryRun
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
    [Parameter(Mandatory = $true)][string]$ProjectPath,
    [string]$ProjectName = '',
    [string]$Role = '',
    [string]$Chip = '',
    [string]$Summary = '',
    [string]$Stage = '',
    [string]$ScriptRepoRoot = '',
    [switch]$DryRun,
    [switch]$NoGitInit,
    [switch]$NoRegisterAgents,
    [switch]$NoAggregate,
    [switch]$Force,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ---- 文档模板（放在本脚本旁边的 templates\ 目录） ------------------------------
$TemplateDir = Join-Path $PSScriptRoot 'templates'
$TemplateNames = @('INDEX.md', 'STATUS.md', 'DECISIONS.md', 'KNOWN_ISSUES.md', 'WRITEBACK_RULES.md')

# ---- .gitignore 规则 ------------------------------------------------------------
# 只管"文档体系"这两条；构建产物那些由 new_project.bat 管（它用 findstr /X 精确匹配，
# 两边各管各的，不会互相覆盖）。
$GitignoreRules = @(
    '/AGENTS.md',
    '/docs/UM-*.pdf'
)

function Write-Utf8Lf {
    param([string]$Path, [string]$Text)
    $norm = $Text -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText($Path, $norm, $Utf8NoBom)
}

function Resolve-WorkspaceRoot {
    param([string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $full -PathType Container)) {
        throw "workspace root not found: $full"
    }
    $hasProject = Test-Path -LiteralPath (Join-Path $full 'Project') -PathType Container
    $hasShared = Test-Path -LiteralPath (Join-Path $full 'shared') -PathType Container
    if (-not ($hasProject -and $hasShared)) {
        throw ("workspace root must contain both 'Project\' and 'shared\': $full")
    }
    return $full.TrimEnd('\')
}

function Get-RelativeProjectPath {
    param([string]$Workspace, [string]$ProjectRoot)
    $prefix = (Join-Path $Workspace 'Project').TrimEnd('\') + '\'
    if ($ProjectRoot.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        return 'Project\' + $ProjectRoot.Substring($prefix.Length)
    }
    return $ProjectRoot
}

function Expand-Template {
    param([string]$Text)
    $map = [ordered]@{
        '{{PROJECT_NAME}}' = $ProjectName
        '{{ROLE}}'         = $Role
        '{{CHIP}}'         = $Chip
        '{{SUMMARY}}'      = $Summary
        '{{STAGE}}'        = $Stage
        '{{DATE}}'         = (Get-Date -Format 'yyyy-MM-dd')
    }
    foreach ($k in $map.Keys) {
        $Text = $Text.Replace($k, $map[$k])
    }
    return $Text
}

function Add-GitignoreRules {
    param([string]$GitignorePath, [string[]]$Rules)
    $existing = @()
    if (Test-Path -LiteralPath $GitignorePath) {
        $existing = @(Get-Content -LiteralPath $GitignorePath -Encoding UTF8 -ErrorAction SilentlyContinue)
    }
    $added = @()
    foreach ($rule in $Rules) {
        # 精确整行匹配才算已存在（与 new_project.bat 的 findstr /X 一致）
        if ($existing -notcontains $rule) {
            $added += $rule
            $existing += $rule
        }
    }
    if ($added.Count -gt 0 -and -not $DryRun) {
        $block = "`n# ---- 本机生成物与不入库的大文件 ----`n"
        $block += "# 工程级 AGENTS.md 由生成脚本产出，随本机导入清单变化，入库后必然与仓库状态脱节。`n"
        $block += "# 厂商手册 PDF 单份几十 MB，克隆成本高且版权受限，不进版本库；`n"
        $block += "# 入库文档只写归属说明（见 docs\WRITEBACK_RULES.md 硬规则 7）。`n"
        $block += ($added -join "`n") + "`n"
        $text = if (Test-Path -LiteralPath $GitignorePath) {
            (Get-Content -LiteralPath $GitignorePath -Raw -Encoding UTF8)
        } else { '' }
        Write-Utf8Lf $GitignorePath ($text.TrimEnd("`n") + $block)
    }
    return $added
}

function Register-WorkspaceRoute {
    param([string]$AgentsPath, [string]$Row)
    if (-not (Test-Path -LiteralPath $AgentsPath)) {
        return @{ registered = $false; reason = "workspace AGENTS.md not found: $AgentsPath" }
    }
    $lines = @(Get-Content -LiteralPath $AgentsPath -Encoding UTF8)
    if ($lines -contains $Row) {
        return @{ registered = $false; reason = "route already present" }
    }
    # 找表头「| 工程 | 位置 | 定位 | 状态文档 |」，再往下找连续表体行的末尾
    $headerIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\|\s*工程\s*\|') { $headerIdx = $i; break }
    }
    if ($headerIdx -lt 0) {
        return @{ registered = $false; reason = "route table header not found in $AgentsPath" }
    }
    $sepIdx = -1
    for ($i = $headerIdx + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\|[\s\-:|]+\|$') { $sepIdx = $i; break }
        break
    }
    if ($sepIdx -lt 0) {
        return @{ registered = $false; reason = "route table separator not found in $AgentsPath" }
    }
    $insertAt = $sepIdx + 1
    for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\|') { $insertAt = $i + 1 } else { break }
    }
    if (-not $DryRun) {
        $new = @()
        $new += $lines[0..($insertAt - 1)]
        $new += $Row
        if ($insertAt -lt $lines.Count) { $new += $lines[$insertAt..($lines.Count - 1)] }
        Write-Utf8Lf $AgentsPath (($new -join "`n"))
    }
    return @{ registered = $true; reason = "row inserted at line $($insertAt + 1)" }
}

# ==============================================================================
# 主流程
# ==============================================================================
$result = [ordered]@{
    success        = $false
    dry_run        = [bool]$DryRun
    workspace_root = ''
    project_root   = ''
    project_name   = ''
    created_dirs   = @()
    written_files  = @()
    skipped_files  = @()
    gitignore_added = @()
    git_initialized = $false
    agents_registered = $false
    aggregate      = [ordered]@{ ran = $false; exit_code = $null; output = '' }
    warnings       = @()
    next_steps     = @()
}

try {
    $ws = Resolve-WorkspaceRoot $WorkspaceRoot
    $result.workspace_root = $ws

    $projectDir = Join-Path (Join-Path $ws 'Project') $ProjectPath
    if ([System.IO.Path]::IsPathRooted($ProjectPath)) { $projectDir = [System.IO.Path]::GetFullPath($ProjectPath) }
    $projectDir = [System.IO.Path]::GetFullPath($projectDir).TrimEnd('\')

    # 安全阀：工程必须落在 <工作区根>\Project\ 下面（挡住 ..\ 越界）
    $projectPrefix = (Join-Path $ws 'Project').TrimEnd('\') + '\'
    if (-not $projectDir.StartsWith($projectPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "project path must live under <workspace>\Project\ : $projectDir"
    }

    if (-not $ProjectName) {
        $ProjectName = (New-Object System.IO.DirectoryInfo($projectDir)).Name
    }
    if (-not $Role) { $Role = '（待填：一句定位）' }
    if (-not $Stage) { $Stage = '（待填：当前阶段）' }
    if (-not $Summary) { $Summary = "（待填：$ProjectName 的一句话说明）" }
    $result.project_root = $projectDir
    $result.project_name = $ProjectName

    if (-not (Test-Path -LiteralPath $TemplateDir -PathType Container)) {
        throw "template directory not found: $TemplateDir"
    }

    # 1) 建目录
    $docsDir = Join-Path $projectDir 'docs'
    foreach ($d in @($projectDir, $docsDir)) {
        if (-not (Test-Path -LiteralPath $d)) {
            if (-not $DryRun) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
            $result.created_dirs += $d
        }
    }

    # 2) 写五份文档
    foreach ($name in $TemplateNames) {
        $tpl = Join-Path $TemplateDir $name
        if (-not (Test-Path -LiteralPath $tpl)) {
            $result.warnings += "template missing: $tpl"
            continue
        }
        $target = Join-Path $docsDir $name
        if ((Test-Path -LiteralPath $target) -and (-not $Force)) {
            $result.skipped_files += $target
            continue
        }
        $text = Expand-Template (Get-Content -LiteralPath $tpl -Raw -Encoding UTF8)
        if (-not $DryRun) { Write-Utf8Lf $target $text }
        $result.written_files += $target
    }

    # 3) .gitignore
    $gi = Join-Path $projectDir '.gitignore'
    $result.gitignore_added = Add-GitignoreRules $gi $GitignoreRules

    # 4) git init
    if (-not $NoGitInit) {
        if (Test-Path -LiteralPath (Join-Path $projectDir '.git')) {
            $result.warnings += 'git repository already exists, skipped git init'
        } elseif (-not $DryRun) {
            & git init --quiet $projectDir 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                $result.git_initialized = $true
            } else {
                $result.warnings += "git init failed (exit $LASTEXITCODE)"
            }
        }
    }

    # 5) 工作区 AGENTS.md 登记路由表
    if (-not $NoRegisterAgents) {
        $agents = Join-Path $ws 'AGENTS.md'
        $rel = Get-RelativeProjectPath $ws $projectDir
        $row = "| ``$ProjectName`` | ``$rel`` | $Role | ``docs\STATUS.md`` |"
        $reg = Register-WorkspaceRoute $agents $row
        $result.agents_registered = [bool]$reg.registered
        if (-not $reg.registered) { $result.warnings += "route table: $($reg.reason)" }
    }

    # 6) 刷新芯片级派生视图
    if (-not $NoAggregate) {
        $repo = $ScriptRepoRoot
        if (-not $repo) {
            $repo = Join-Path (Join-Path $ws 'scripts') 'Automated_Script_Summary'
        }
        $agg = Join-Path $repo '03_Helper_Libraries\aggregate_known_issues_ps1\aggregate_known_issues.ps1'
        if (-not (Test-Path -LiteralPath $agg)) {
            $result.warnings += "aggregate script not found, skipped: $agg"
        } elseif (-not $DryRun) {
            $out = & pwsh -NoProfile -ExecutionPolicy Bypass -File $agg -Quiet 2>&1 | Out-String
            $result.aggregate.ran = $true
            $result.aggregate.exit_code = $LASTEXITCODE
            $result.aggregate.output = $out.Trim()
            if ($LASTEXITCODE -ne 0) { $result.warnings += "aggregate script exited $LASTEXITCODE" }
        }
    }

    $result.success = $true
    $result.next_steps = @(
        '1. 填 docs\STATUS.md 的 §0/§2/§5（现在在哪、任务清单、最近变更）',
        '2. 填 docs\INDEX.md 的 §0 一句话与 §2 专题文档表',
        '3. 装 .scripts 自动化栈：<脚本仓>\02_Template_Management\new_project_bat\new_project.bat（在工程根执行）',
        '4. 在 docs\KNOWN_ISSUES.md 记下第一个坑（ID 写 AUTO，标题写清楚）',
        '5. 改完真源后在工作区根跑一次聚合脚本，刷新 shared\chips 派生视图',
        '6. 提交前跑 audit_project_docs 自查（绝对路径 / 工程外路径 / 死链 / 幂等）'
    )
} catch {
    $result.success = $false
    $result.error = @{ message = $_.Exception.Message }
}

if ($Json) {
    $result | ConvertTo-Json -Depth 8
} else {
    Write-Host ''
    Write-Host ("[{0}] 工作区根 : {1}" -f $(if ($result.success) { 'OK' } else { 'FAIL' }), $result.workspace_root)
    Write-Host ("     工程根   : {0}" -f $result.project_root)
    Write-Host ("     工程名   : {0}" -f $result.project_name)
    Write-Host ("     新建目录 : {0}" -f $(if ($result.created_dirs) { $result.created_dirs -join ', ' } else { '(无)' }))
    Write-Host ("     写入文档 : {0}" -f $(if ($result.written_files) { ($result.written_files | ForEach-Object { Split-Path $_ -Leaf }) -join ', ' } else { '(无)' }))
    Write-Host ("     跳过文档 : {0}" -f $(if ($result.skipped_files) { ($result.skipped_files | ForEach-Object { Split-Path $_ -Leaf }) -join ', ' } else { '(无)' }))
    Write-Host ("     gitignore: {0}" -f $(if ($result.gitignore_added) { $result.gitignore_added -join ', ' } else { '(无新增)' }))
    Write-Host ("     git init : {0}" -f $(if ($result.git_initialized) { '已执行' } else { '未执行/跳过' }))
    Write-Host ("     路由表   : {0}" -f $(if ($result.agents_registered) { '已登记' } else { '未登记/跳过' }))
    Write-Host ("     派生视图 : {0}" -f $(if ($result.aggregate.ran) { "已刷新 (exit $($result.aggregate.exit_code))" } else { '未刷新/跳过' }))
    foreach ($w in $result.warnings) { Write-Host ("     [WARN] {0}" -f $w) }
    if ($result.error) { Write-Host ("     [FAIL] {0}" -f $result.error.message) }
    Write-Host ''
    foreach ($s in $result.next_steps) { Write-Host ("     {0}" -f $s) }
}

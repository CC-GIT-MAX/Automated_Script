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
      3. 写七份文档骨架：INDEX / STATUS / DECISIONS / KNOWN_ISSUES / WRITEBACK_RULES /
         PRECHECK_CHECKLIST / NOTES
         + PROJECT_META.psd1（芯片归属声明，聚合脚本按它分组）
      4. 往 .gitignore 补规则：/AGENTS.md 与 /docs/UM-*.pdf（文档体系专属），
         外加一整块 IAR 调试会话状态规则（*.dbgdt / *.dnx / *.wsdt / *.crun /
         *.reggroups / *.cspy.* / *.jlink / *.xcl —— 这些是 per-developer 状态，
         详见 03_Helper_Libraries\iar_debug_state_ps1\AGENTS.md）
      5. git init（工程还没建仓时）
      6. 在工作区根 AGENTS.md 的「工程路由表」里加一行
      7. 在工作区根跑一次聚合脚本，刷新 shared\chips\<芯片>\ 派生视图

    默认全量执行（1~7）。加 -DryRun 只报告计划、不落盘。

    ⚠ .gitignore 是**整体重写**的（读全文 → 追加规则 → 写回）。
      白名单式 .gitignore（第一行 /* + 逐条 !）或含非 UTF-8 字节的文件会被破坏，
      这种工程用 -NoGitignore 跳过第 4 步，自己手工加规则。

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
    芯片型号（如 GD32A511），决定派生视图目录 shared\chips\<芯片>\，
    并写进 docs\PROJECT_META.psd1 的 Chip 字段（聚合脚本按它分组）。
    多个芯片用逗号分隔（如 "GD32A511,YTM32B1MD1"）。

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

.PARAMETER NoGitignore
    跳过改 .gitignore。
    **白名单式 .gitignore（第一行 /* + 逐条 !）或含非 UTF-8 字节的文件必须用这个开关**：
    本脚本第 4 步是"读全文 → 追加规则 → 写回"，会把那两种文件破坏掉。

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
    [switch]$NoGitignore,
    [switch]$Force,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ---- 文档模板（放在本脚本旁边的 templates\ 目录） ------------------------------
$TemplateDir = Join-Path $PSScriptRoot 'templates'
# 七份 md 文档 + 一份 psd1（芯片归属声明）。
# psd1 单独处理：它不是 md，模板里的占位符语义也不同（数组字面量）。
$TemplateNames = @('INDEX.md', 'STATUS.md', 'DECISIONS.md', 'KNOWN_ISSUES.md', 'WRITEBACK_RULES.md', 'PRECHECK_CHECKLIST.md', 'NOTES.md')
$MetaTemplateName = 'PROJECT_META.psd1'

# ---- .gitignore 规则 ------------------------------------------------------------
# 只管"文档体系"这两条；构建产物那些由 new_project.bat 管（它用 findstr /X 精确匹配，
# 两边各管各的，不会互相覆盖）。
$GitignoreRules = @(
    '/AGENTS.md',
    '/docs/UM-*.pdf'
)

# IAR 调试会话状态规则块（整块追加，靠首行标记做幂等）。
# 与 03_Helper_Libraries/iar_debug_state_ps1 的规则保持一致 —— 两处写的是同一套判定。
$IarGitignoreBlock = @'
# ---- IAR 调试会话状态（per-developer，不入版本库）----
# IAR 打开工程时会重写下面这些文件，里面写的是**每个人自己的机器信息**
# （IAR 安装路径、源码浏览路径、调试窗口布局），入库后每次开工程都会让暂存区变化，
# 每次拉代码又会把本地调试配置覆盖掉，逼人重新配置一遍。
#   *.dbgdt    调试窗口布局（Call Stack / Registers / Live Watch / Locals）
#   *.dnx      调试器高级设置（含本机 IAR 安装路径）
#   *.wsdt     工作区设置（含本机源码浏览路径）
#   *.crun     C-SPY 运行 / 日志过滤设置
#   *.reggroups 寄存器组（Registers 窗口内容）
#   *.cspy.bat / *.cspy.ps1  cspy 启动脚本（含本机 IAR 安装路径）
#   *.jlink    J-Link 配置（IAR 按本机重写）
#   *.xcl      cspy 驱动 / 链接配置（含本机路径）
# 工程设置本体仍然入库：*.ewp（编译 / 链接 options）、*.ewd（调试器设置）、
# *.ewt、*.eww、*.icf —— 协作者 clone 后打开工程，设置与提交方一致。
*.dbgdt
*.dnx
*.wsdt
*.crun
*.reggroups
*.cspy.bat
*.cspy.ps1
*.jlink
*.xcl
'@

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
        '{{CHIP}}'         = ($ChipList -join ',')
        '{{SUMMARY}}'      = $Summary
        '{{STAGE}}'        = $Stage
        '{{DATE}}'         = (Get-Date -Format 'yyyy-MM-dd')
    }
    foreach ($k in $map.Keys) {
        $Text = $Text.Replace($k, $map[$k])
    }
    return $Text
}

# 生成 PROJECT_META.psd1 的 Chip 字段值。
# 写成 PowerShell 数组字面量：单个芯片也写 @('X')，多个写 @('X','Y')，
# 没指定芯片写 @()（= 未声明，条目进未归类视图，不污染任何芯片视图）。
function Get-ChipArrayLiteral {
    param([string[]]$Chips)
    if (-not $Chips -or $Chips.Count -eq 0) { return '@()' }
    $items = @($Chips | ForEach-Object { "'" + $_.Replace("'", "''") + "'" })
    return '@(' + ($items -join ',') + ')'
}

function Add-GitignoreRules {
    param([string]$GitignorePath, [string[]]$Rules, [string[]]$Blocks = @())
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
    # 整块追加的规则（IAR 调试会话状态）：靠块首行标记判重，保证重复跑不重复写。
    $text = if (Test-Path -LiteralPath $GitignorePath) {
        (Get-Content -LiteralPath $GitignorePath -Raw -Encoding UTF8)
    } else { '' }
    $newBlocks = @()
    foreach ($blk in $Blocks) {
        $marker = @($blk -split "`n")[0]
        if ($marker -and (-not $text.Contains($marker))) { $newBlocks += $blk }
    }
    if (($added.Count -gt 0 -or $newBlocks.Count -gt 0) -and -not $DryRun) {
        $block = "`n# ---- 本机生成物与不入库的大文件 ----`n"
        $block += "# 工程级 AGENTS.md 由生成脚本产出，随本机导入清单变化，入库后必然与仓库状态脱节。`n"
        $block += "# 厂商手册 PDF 单份几十 MB，克隆成本高且版权受限，不进版本库；`n"
        $block += "# 入库文档只写归属说明（见 docs\WRITEBACK_RULES.md 硬规则 7）。`n"
        $block += ($added -join "`n") + "`n"
        foreach ($blk in $newBlocks) {
            $block += ($blk -replace "`r`n", "`n") + "`n"
        }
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
    # 找表头「| 工程 | 位置 | ... |」，再往下找连续表体行的末尾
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
        return @{ registered = $true; reason = "row inserted at line $($insertAt + 1)" }
    }
    # DryRun：什么都没写，报告成"已登记"会误导人以为路由表已经改了
    return @{ registered = $false; reason = "dry run: would insert row at line $($insertAt + 1)" }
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
    chips          = @()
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
    # 芯片可以给多个（逗号分隔），写进 PROJECT_META.psd1 时是数组
    $ChipList = @()
    if ($Chip) {
        $ChipList = @($Chip -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
    }
    $result.project_root = $projectDir
    $result.project_name = $ProjectName
    $result.chips = $ChipList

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

    # 2) 写五份文档 + 一份 psd1（芯片归属声明）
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

    # 2b) PROJECT_META.psd1 —— 芯片归属声明
    # 聚合脚本按这个字段把本工程分组到 shared\chips\<芯片>\。
    # 写不出来比写错更糟：解析失败的文件会被当作"未归类"，条目进不了任何芯片视图。
    $metaTpl = Join-Path $TemplateDir $MetaTemplateName
    $metaTarget = Join-Path $docsDir $MetaTemplateName
    if (-not (Test-Path -LiteralPath $metaTpl)) {
        $result.warnings += "template missing: $metaTpl"
    } elseif ((Test-Path -LiteralPath $metaTarget) -and (-not $Force)) {
        $result.skipped_files += $metaTarget
    } else {
        $metaText = (Get-Content -LiteralPath $metaTpl -Raw -Encoding UTF8)
        $metaText = $metaText.Replace('{{CHIP}}', (Get-ChipArrayLiteral $ChipList))
        if (-not $DryRun) {
            Write-Utf8Lf $metaTarget $metaText
            # 写完立刻验一遍：psd1 解析不了 = 芯片归属丢失
            try {
                $probe = Import-PowerShellDataFile -LiteralPath $metaTarget
                $probeChips = @($probe.Keys | Where-Object { [string]$_ -ieq 'Chip' })
                if ($probeChips.Count -eq 0) {
                    $result.warnings += "PROJECT_META.psd1 写好了但没有 Chip 字段：$metaTarget"
                }
            } catch {
                $result.warnings += "PROJECT_META.psd1 解析失败（芯片归属会丢）：$metaTarget —— $($_.Exception.Message)"
            }
        }
        $result.written_files += $metaTarget
    }

    # 3) .gitignore
    # 白名单式或非 UTF-8 的 .gitignore 不能整体重写 —— 用 -NoGitignore 跳过，手工加规则。
    if ($NoGitignore) {
        $result.warnings += '.gitignore 未改动（-NoGitignore）：本脚本改 .gitignore 是整体重写，白名单式或非 UTF-8 文件会被破坏'
    } else {
        $gi = Join-Path $projectDir '.gitignore'
        $result.gitignore_added = Add-GitignoreRules $gi $GitignoreRules @($IarGitignoreBlock)
    }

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
        # 路由表带"芯片"列：工作区里有多颗芯片，这一列直接给出归属。
        # 芯片归属的真源是工程仓内的 docs\PROJECT_META.psd1，这里只是给人看的索引。
        $chipCell = if ($ChipList.Count -gt 0) { $ChipList -join ' / ' } else { '未声明' }
        $row = "| ``$ProjectName`` | ``$rel`` | $chipCell | $Role | ``docs\STATUS.md`` |"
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
    if ($ChipList.Count -eq 0) {
        $result.next_steps += '7. 补 docs\PROJECT_META.psd1 的 Chip 字段：现在芯片归属是空的，本工程的条目会进未归类视图'
    }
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
    Write-Host ("     芯片归属 : {0}" -f $(if ($result.chips) { $result.chips -join ', ' } else { '(未声明)' }))
    Write-Host ("     gitignore: {0}" -f $(if ($result.gitignore_added) { $result.gitignore_added -join ', ' } else { '(无新增)' }))
    Write-Host ("     git init : {0}" -f $(if ($result.git_initialized) { '已执行' } else { '未执行/跳过' }))
    Write-Host ("     路由表   : {0}" -f $(if ($result.agents_registered) { '已登记' } else { '未登记/跳过' }))
    Write-Host ("     派生视图 : {0}" -f $(if ($result.aggregate.ran) { "已刷新 (exit $($result.aggregate.exit_code))" } else { '未刷新/跳过' }))
    foreach ($w in $result.warnings) { Write-Host ("     [WARN] {0}" -f $w) }
    if ($result.error) { Write-Host ("     [FAIL] {0}" -f $result.error.message) }
    Write-Host ''
    foreach ($s in $result.next_steps) { Write-Host ("     {0}" -f $s) }
}

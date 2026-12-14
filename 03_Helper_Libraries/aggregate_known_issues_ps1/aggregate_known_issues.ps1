<#
.SYNOPSIS
    聚合各工程 docs\KNOWN_ISSUES.md，按**工程自报的芯片归属**分组生成派生视图。

.DESCRIPTION
    【用途】
    把散落在各工程 docs\KNOWN_ISSUES.md 里的"已知问题"按 ID 汇总成一份芯片级清单，
    让同芯片的其它工程能直接看到别人的踩坑记录，不用重复踩。

    真源在工程内（各工程 docs\KNOWN_ISSUES.md，人/agent 手工维护）；
    本脚本只读真源，输出 shared\chips\<芯片>\KNOWN_ISSUES.md 与 KNOWN_ISSUES_SUMMARY.md。
    **绝不要手改聚合产物** —— 下次跑脚本会被覆盖。

    【ID 与作用域】
    聚合键是**标题指纹**，不是人工写的 ID。多人协作时人工编号必然撞号（A 写
    CHIP-05、B 也写 CHIP-05，内容却是两个不同的坑），按 ID 合并会把它们混成一条
    （误合并比知识分裂更危险）。所以：**标题是身份，ID 只是显示**。
    作用域决定条目属于哪一层：
      chip      —— 芯片本身的行为（时钟、启动、SRAM/ECC）
      mcal      —— GD32A7xx MCAL V1.14 库的行为
      toolchain —— Tresos / IAR / J-Link / ZLG / 主机脚本
      project   —— 只在本工程成立，**不进入芯片级清单**
    条目标题三种写法（等价，推荐第 2 种）：
      ### <ID> · <标题>   显式 ID（只作显示，别自己编序号）
      ### AUTO · <标题>   ID 交给脚本生成
      ### <标题>          无 ID
    同一个坑在多个工程里出现时，把**标题写成一致**就会自动合并成一条。

    【芯片归属从哪来】
    每个工程在**自己的仓内**用 ``docs\PROJECT_META.psd1`` 声明归属芯片：
        @{ Chip = @('GD32A511') }        # 可以写多个芯片
    本脚本按这个声明分组：
      - 声明了芯片的工程 → 进 ``shared\chips\<芯片>\``
      - 没声明 / 声明为空 / 声明文件坏掉的工程 → 进 ``shared\unclassified\``（未归类视图），
        **不会污染任何芯片视图**。
    归属写进工程仓而不是工作区根的映射表：后者在别人机器上根本不存在，
    别人 clone 脚本仓后跑聚合会得到空视图。
    【运行命令】
    pwsh -NoProfile -File .\aggregate_known_issues.ps1

    带参数：
      -WorkspaceRoot <工作区根>                工作区根（默认自动向上探测含 Project\ 与 shared\ 的祖先目录）
      -Chip <芯片名>                            筛选器：只聚合这几颗芯片（留空 = 全部，按声明分组）
      -Chip 多颗用逗号分隔（-Chip A,B）
      ⚠️ 不要重复传同名参数（-Chip A -Chip B）：PowerShell 的参数绑定器会直接报
         "多次指定了参数" 并拒绝调用，脚本根本跑不起来。这是 PowerShell 自身的限制，
         不是脚本缺陷 —— 多颗芯片一律用逗号写法。
      -OutputDir <目录>                        覆盖输出目录（只能配合单个 -Chip 使用）
      -Quiet                                   只输出错误

    【前置条件】
    1. PowerShell 7+（PS 5.1 亦可运行）
    2. 工程内已存在 <工程根>\docs\KNOWN_ISSUES.md，芯片归属见 <工程根>\docs\PROJECT_META.psd1，
       格式与规则见
       本仓 docs\KNOWN_ISSUES_FORMAT.md
    3. 源文件用 UTF-8 编码（脚本按 UTF-8 读，兼容 UTF-8 BOM）

    【输出与结果判断】
    输出两个文件：
      <OutputDir>\KNOWN_ISSUES.md          完整清单（按作用域分组）
      <OutputDir>\KNOWN_ISSUES_SUMMARY.md  摘要，给 AGENTS_IMPORTS 内联用
    正常结束会打印 [OK] 来源数 / 条目数 / 合并条目数。
    [WARN] 含义：
      ID 撞号                  同一个 ID 落在两个不同条目上，后者已自动改名，人工去源文件改掉
      ID 不一致                同一组（同一指纹）的来源写了不同 ID，取其中第一个作显示 ID
      作用域不一致            同一组来源的作用域不同，聚合取最通用的那个
      同一文件内 ID 重复      同一个源文件里同一个 ID 写了多次，要合并成一条
      疑似重复                指纹不同但标题相似度 ≥ 0.60，人工判断是不是同一个坑
      缺少「结论被推翻的记录」小节  该小节不会被聚合到 §3
    脚本**不修改任何源文件**，重复跑结果完全一致（幂等）。

.EXAMPLE
    pwsh -NoProfile -File .\aggregate_known_issues.ps1
    pwsh -NoProfile -File .\aggregate_known_issues.ps1 -Chip GD32A511 -Quiet`n    pwsh -NoProfile -File .\aggregate_known_issues.ps1 -Chip YTM32B1MD1 -Quiet
#>

param(
    [string]$WorkspaceRoot = "",
    [string[]]$Chip = @(),      # 筛选器：留空 = 按各工程声明的芯片全部分组
    [string]$OutputDir = "",    # 覆盖输出目录（只能配合单个 -Chip 使用）
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'

function Write-Info([string]$Text) { if (-not $Quiet) { Write-Host "[INFO] $Text" } }
function Write-Warn([string]$Text) { Write-Host "[WARN] $Text" -ForegroundColor Yellow }
function Write-Ok([string]$Text)   { Write-Host "[OK]   $Text" -ForegroundColor Green }

# --- 工作区根 --------------------------------------------------------------
# 工作区根 = 同时含 Project\ 与 shared\ 两个子目录的祖先目录。
# 为什么不用"固定上溯 N 级"：脚本仓本身可能被 clone 到任意位置，
# 层级数只在本机 scripts\Automated_Script_Summary\ 布局下成立；
# 独立 clone 时上溯会落到 clone 的上级目录，既扫不到源文件，
# 又会在错误位置创建输出目录树。改成按标记目录探测，与实际布局无关。
function Find-WorkspaceRoot([string]$StartDir) {
    $dirInfo = New-Object System.IO.DirectoryInfo((Resolve-Path -LiteralPath $StartDir).Path)
    while ($dirInfo -ne $null) {
        $dir = $dirInfo.FullName.TrimEnd('\')
        $hasProject = Test-Path -LiteralPath (Join-Path $dir 'Project') -PathType Container
        $hasShared  = Test-Path -LiteralPath (Join-Path $dir 'shared')  -PathType Container
        if ($hasProject -and $hasShared) { return $dir }
        # DirectoryInfo.Parent 在盘根（C:\）返回 null —— 这里就是探测的终点
        $dirInfo = $dirInfo.Parent
    }
    return ""
}

if ($WorkspaceRoot -eq "") {
    $WorkspaceRoot = Find-WorkspaceRoot $PSScriptRoot
    if ([string]::IsNullOrEmpty($WorkspaceRoot)) {
        Write-Host "[ERROR] 未找到工作区根（向上找不到同时含 Project\ 与 shared\ 的祖先目录）。" -ForegroundColor Red
        Write-Host "        请用 -WorkspaceRoot <工作区根路径> 显式指定。" -ForegroundColor Red
        exit 1
    }
}
$WorkspaceRoot = (Resolve-Path -LiteralPath $WorkspaceRoot).Path.TrimEnd('\')
Write-Info "工作区根：$WorkspaceRoot"
# --- 状态严格度（数字越小越严格，聚合时取最严格的那个） ---------------------
function Get-StatusRank([string]$Status) {
    if ($null -eq $Status) { return 2 }
    if ($Status -match '⛔') { return 0 }   # 未解决
    if ($Status -match '📌') { return 1 }   # 结论已推翻 / 提醒
    if ($Status -match '⚠')  { return 2 }   # 待复核 / 已修待验证
    if ($Status -match '🔧')  { return 3 }   # 修复中
    if ($Status -match '✅')  { return 4 }   # 已修并验证
    return 2
}

function Get-StatusMark([string]$Status) {
    switch (Get-StatusRank $Status) {
        0 { return '⛔' }
        1 { return '📌' }
        2 { return '⚠️' }
        3 { return '🔧' }
        default { return '✅' }
    }
}

# ---- 标题归一化与指纹 ---------------------------------------------------
# 为什么不用人工分配的 ID 做聚合键：多人协作时 A 写 CHIP-05、B 也写 CHIP-05
# 但内容不同，是**撞号**。按 ID 合并会把两个不同的坑混成一条（误合并，比知识
# 分裂更危险）。所以真正的聚合键是**标题指纹**，ID 只作显示用。
function Get-NormTitle([string]$Title) {
    if (-not $Title) { return '' }
    $t = $Title -replace '[\s\u3000]', ''                    # 去所有空白（含全角空格）
    $t = $t -replace '[，。、；：,.;:!?！？（）()\[\]{}【】《》""''`~·—\-|]', ''  # 去标点
    return $t.ToLowerInvariant()
}

function Get-Fingerprint([string]$Title) {
    $n = Get-NormTitle $Title
    if ($n -eq '') { return '' }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($n)
        $hash = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hash) -replace '-', '').Substring(0, 8)
    } finally { $sha.Dispose() }
}

function Get-Bigrams([string]$s) {
    $set = New-Object 'System.Collections.Generic.HashSet[string]'
    if ($s.Length -lt 2) { if ($s.Length -eq 1) { [void]$set.Add($s) }; return $set }
    for ($i = 0; $i -lt $s.Length - 1; $i++) { [void]$set.Add($s.Substring($i, 2)) }
    return $set
}

# 字符二元组 Jaccard 相似度：不需要中文分词，对标题措辞差异有一定容忍度
#
# 变量名必须和参数名**区分开**（$setA/$setB 而不是 $A/$B）：
# PowerShell 变量名大小写不敏感，$A 就是参数 $a；而参数被 [string] 类型约束，
# 赋值时整个数组会被强制转成字符串，集合运算全部失效，相似度恒为 0。
function Get-TitleSimilarity([string]$titleA, [string]$titleB) {
    $setA = @(Get-Bigrams (Get-NormTitle $titleA))
    $setB = @(Get-Bigrams (Get-NormTitle $titleB))
    if ($setA.Count -eq 0 -or $setB.Count -eq 0) { return 0.0 }
    $inter = 0
    foreach ($x in $setA) { if ($setB -contains $x) { $inter++ } }
    $union = $setA.Count + $setB.Count - $inter
    if ($union -eq 0) { return 0.0 }
    return [double]($inter) / $union
}

# 从标题生成可读 slug：只取 ASCII 词（芯片名/模块名通常最有辨识度）
function Get-TitleSlug([string]$Title) {
    $n = Get-NormTitle $Title
    $words = @($n -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 2 } | Select-Object -First 4)
    if ($words.Count -eq 0) { return '' }
    return ($words -join '-')
}

# 一组（同一指纹）条目合并后的作用域。
# 作用域冲突时必须取**最通用**的那个：若取到 project，该条目会被整条排除出
# 芯片级清单——一个人以为是工程私有、另一个人以为是芯片级，合并后条目就蒸发了。
function Get-GroupScope($srcs) {
    $scopeOrder = @{ 'chip' = 0; 'mcal' = 1; 'toolchain' = 2; 'project' = 3 }
    $scopes = @($srcs | ForEach-Object { $_.Fields['作用域'] } | Where-Object { $_ })
    if ($scopes.Count -eq 0) { return 'toolchain' }
    if ($scopes.Count -eq 1) { return @($scopes)[0] }
    return @($scopes | Sort-Object { if ($scopeOrder.ContainsKey($_)) { $scopeOrder[$_] } else { 9 } })[0]
}

# 一组条目合并后的标题：取最长的那个
function Get-GroupTitle($srcs) {
    $titles = @($srcs | ForEach-Object { $_.Title } | Sort-Object Length -Descending)
    return $titles[0]
}

# 条目全文（标题 + 所有段落），用于判断两条是不是"作者已经互相引用过"
function Get-ItemText($item) {
    $parts = @($item.Title)
    foreach ($k in $item.Paras.Keys) { $parts += @($item.Paras[$k]) }
    return ($parts -join "`n")
}
# --- 解析 ------------------------------------------------------------------
# 条目结构：
#   ### <ID> · <标题>
#   | 字段 | 值 |     ← 作用域 / 分类 / 状态 / 首次记录 / 涉及工程
#   **现象**：...       ← 段落，键名任意
$fieldNames = @('作用域', '分类', '状态', '首次记录', '涉及工程')

function Parse-KnownIssues([string]$Path, [string]$ProjectName) {
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8)
    $items = New-Object System.Collections.Generic.List[object]
    $cur = $null
    $curPara = $null
    $pendingHead = $null

    foreach ($line in $lines) {
        # 新条目。三种写法都支持：
        #   ### <ID> · <标题>   显式 ID（人工分配，仅作显示；聚合靠指纹）
        #   ### AUTO · <标题>   ID 交给脚本生成
        #   ### <标题>          无 ID 形式
        $rawId = $null; $ttl = $null
        # ID 必须含至少一段 `-xxx`，否则纯 ASCII 标题（GD32A511 · xxx）会被误当 ID。
        # 允许 `~hash` 后缀：撞号改名后的 ID（CHIP-01~3f9a）写回源文件也要能解析。
        if ($line -match '^###\s+(?<id>[A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)+(?:~[A-Za-z0-9]+)?)\s*·\s*(?<t>.+?)\s*$') {
            $rawId = $Matches['id']; $ttl = $Matches['t']
        } elseif ($line -match '^###\s+AUTO\s*·\s*(?<t>.+?)\s*$') {
            $rawId = ''; $ttl = $Matches['t']
        } elseif ($line -match '^###\s+(?<t>.+?)\s*$') {
            $rawId = ''; $ttl = $Matches['t']
        }
        if ($null -ne $ttl) {
            if ($null -ne $cur) { $items.Add($cur) }
            $cur = [pscustomobject]@{
                Id          = $rawId
                Title       = $ttl
                Fingerprint = (Get-Fingerprint $ttl)
                Fields      = @{}
                Paras       = [ordered]@{}
                Project     = $ProjectName
                Source      = $Path
            }
            $curPara = $null
            $pendingHead = $null
            continue
        }
        if ($null -eq $cur) { continue }

        # 二级标题结束当前条目
        if ($line -match '^##\s') {
            $items.Add($cur); $cur = $null; $curPara = $null; $pendingHead = $null
            continue
        }

        # 字段表行
        if ($line -match '^\|\s*([^|]+?)\s*\|\s*(.+?)\s*\|\s*$') {
            $k = $Matches[1].Trim(); $v = $Matches[2].Trim()
            if ($fieldNames -contains $k) {
                $cur.Fields[$k] = $v
                $curPara = $null
                $pendingHead = $null
                continue
            }
        }

        # 段落首行：**键**（可有补充说明）：内容
        # 段头必须**一行写完且以冒号结尾**；`**xxx**。` 这类行内强调不算段头，
        # 因为 `**` 之后整行都没有冒号。
        if ($line -match '^\*\*(.+?)\*\*.*?[：:]\s*(.*)$') {
            $key = $Matches[1].Trim()
            $val = $Matches[2]
            $curPara = [pscustomobject]@{ Key = $key; Lines = [System.Collections.Generic.List[string]]::new() }
            $curPara.Lines.Add($val)
            $cur.Paras[$key] = $curPara.Lines
            continue
        }

        # 段落续行（空行**不**结束段落：只有新段头 / 字段表 / 新条目才结束它，
        # 这样段头后紧跟代码块或引用块的内容也能收进来）
        if ($null -ne $curPara -and $line.Trim() -ne '') {
            $curPara.Lines.Add($line)
            continue
        }
    }
    if ($null -ne $cur) { $items.Add($cur) }
    return $items
}
# --- 段落渲染 --------------------------------------------------------------
# 单行且不含列表 -> `**键**：内容` 同行
# 多行或含列表   -> `**键**：` 独立一行 + 空行 + 内容（保证 Markdown 列表正确渲染）
function Add-Paragraph {
    param([System.Text.StringBuilder]$Builder, [string]$Key, [string[]]$Lines, [string]$Indent = '')

    $clean = @($Lines | ForEach-Object { $_.TrimEnd() })
    # 只去掉首尾空行，保留中间空行（代码块靠它保持结构）
    while ($clean.Count -gt 0 -and $clean[0].Trim() -eq '') { $clean = @($clean | Select-Object -Skip 1) }
    while ($clean.Count -gt 0 -and $clean[-1].Trim() -eq '') { $clean = @($clean | Select-Object -First ($clean.Count - 1)) }
    if ($clean.Count -eq 0) { return }

    $isList = $false
    foreach ($l in $clean) { if ($l -match '^\s*([-*+]|\d+\.)\s+') { $isList = $true; break } }

    if ($clean.Count -eq 1 -and -not $isList) {
        [void]$Builder.AppendLine("${Indent}**$Key**：$($clean[0])")
        [void]$Builder.AppendLine()
        return
    }

    [void]$Builder.AppendLine("${Indent}**$Key**：")
    [void]$Builder.AppendLine()
    foreach ($l in $clean) { [void]$Builder.AppendLine("${Indent}$l") }
    [void]$Builder.AppendLine()
}

function Invoke-AggregateView {
    # 把一组源文件（同一颗芯片的工程）聚合成一份派生视图并落盘。
    # 由主流程按 PROJECT_META.psd1 的声明分组后逐组调用；组内逻辑与分组前完全一致。
    param(
        [System.IO.FileInfo[]]$grpFiles,   # 本组源文件（各工程 docs\KNOWN_ISSUES.md）
        [string]$viewTitle,               # 视图标题里的芯片名（未归类视图用"未归类"）
        [string]$viewOutDir,              # 输出目录
        [string]$viewRelDir,              # 输出目录相对工作区根的写法（摘要里引用它）
        [string]$viewKind = '芯片级聚合视图'
    )

    $all = New-Object System.Collections.Generic.List[object]
    foreach ($f in $grpFiles) {
        $projName = (Split-Path (Split-Path $f.FullName -Parent) -Parent) | Split-Path -Leaf
        $items = @(Parse-KnownIssues $f.FullName $projName)
        Write-Info ("  {0,-42} {1} 条" -f $projName, $items.Count)
        foreach ($it in $items) { $all.Add($it) }
    }

    # --- 聚合 ------------------------------------------------------------------
    # 聚合键 = **标题指纹**，不是人工写的 ID。
    # 原因：多人协作时人工编号必然撞号（A 写 CHIP-05、B 也写 CHIP-05，内容不同），
    # 按 ID 合并会把两个不同的坑混成一条（误合并，比知识分裂更危险）。
    $byFp = @{}
    $autoSeq = 0
    foreach ($it in $all) {
        $key = $it.Fingerprint
        if (-not $key) { $autoSeq++; $key = "nofp#$autoSeq" }
        if (-not $byFp.ContainsKey($key)) {
            $byFp[$key] = [pscustomobject]@{
                Fingerprint = $key; Sources = [System.Collections.Generic.List[object]]::new()
            }
        }
        $byFp[$key].Sources.Add($it)
    }

    # --- ID 分配 --------------------------------------------------------------
    # 1) 组内来源写了不同的显式 ID  -> 取其中第一个作显示 ID，并报 WARN
    # 2) 所有来源都没写 ID         -> 自动生成 <scope>-<slug>-<hash4>
    # 3) 同一个显式 ID 被多个指纹组用到 = **撞号** -> 后面的组自动换 ID，并报 WARN
    #
    # 指纹组必须按 key 排序遍历：Hashtable 的枚举顺序在 .NET Core 下随进程随机化，
    # 不排序的话"撞号时谁保留原 ID"每次跑都可能不一样，输出就不稳定。
    $fpOrder = @($byFp.Keys | Sort-Object)

    $assigned = @{}
    foreach ($fp in $fpOrder) {
        $ids = @($byFp[$fp].Sources | ForEach-Object { $_.Id } | Where-Object { $_ })
        $distinct = @($ids | Sort-Object -Unique)
        if ($distinct.Count -gt 1) {
            Write-Warn "ID 不一致：同一组（指纹 $fp）的来源写了不同 ID -> $($distinct -join ' / ')。已取其中第一个（$($distinct[0])）作显示 ID。"
        }
        if ($distinct.Count -gt 0) {
            $assigned[$fp] = $distinct[0]
        } else {
            # 自动生成 <scope>-<slug>-<hash4>。这里必须**当场生成**，不能拖到后面：
            # 下面的告警（撞号 / 疑似重复）要用显示 ID 说话，ID 为空的话告警里就是空的。
            $scope = Get-GroupScope $byFp[$fp].Sources
            $title = Get-GroupTitle $byFp[$fp].Sources
            $slug = Get-TitleSlug $title
            $hash = $fp.Substring(0, [Math]::Min(4, $fp.Length))
            $assigned[$fp] = if ($slug) { "$scope-$slug-$hash" } else { "$scope-$hash" }
        }
    }

    # 撞号处理：同一个显式 ID 落在不同指纹组上，后面的组换成带指纹后缀的变体
    $seenId = @{}
    foreach ($fp in $fpOrder) {
        $id = $assigned[$fp]
        if (-not $id) { continue }
        if (-not $seenId.ContainsKey($id)) { $seenId[$id] = $fp; continue }
        $newId = "$id~$($fp.Substring(0, [Math]::Min(4, $fp.Length)))"
        Write-Warn "ID 撞号：'$id' 被用于多个不同条目（指纹 $fp）。后者已自动改为 '$newId'，请在源文件里改掉。"
        $assigned[$fp] = $newId
        $seenId[$newId] = $fp
    }

    # --- 冲突检查 --------------------------------------------------------------
    foreach ($fp in $fpOrder) {
        $scopes = @($byFp[$fp].Sources | ForEach-Object { $_.Fields['作用域'] } | Where-Object { $_ } | Sort-Object -Unique)
        if ($scopes.Count -gt 1) {
            Write-Warn "作用域不一致：条目 $($assigned[$fp]) 在不同来源的作用域不同 -> $($scopes -join ' / ')"
        }
    }

    # 同一个源文件里同一个 ID 写了多次 = 人工写重了。必须报出来：否则会被当成
    # 两个来源正常合并，输出里显示成"D = ...；D = ..."，读者会误以为是两个工程。
    # 判据是 (源文件, 显式 ID) 这个组合出现多次 —— 不能按"某个指纹组里有几条来源"
    # 判断，那样每一条正常记录都会被误报成"出现 1 次"。
    $dupKey = @{}
    foreach ($it in $all) {
        if (-not $it.Id) { continue }
        $k = "$($it.Source)`t$($it.Id)"
        if (-not $dupKey.ContainsKey($k)) {
            $dupKey[$k] = [pscustomobject]@{ Source = $it.Source; Project = $it.Project; Id = $it.Id; Count = 0 }
        }
        $dupKey[$k].Count++
    }
    foreach ($k in ($dupKey.Keys | Sort-Object)) {
        $d = $dupKey[$k]
        if ($d.Count -le 1) { continue }
        Write-Warn "同一文件内 ID 重复：$($d.Id) 在 $($d.Project) 出现 $($d.Count) 次 —— 请合并成一条"
    }

    # --- 疑似重复 --------------------------------------------------------------
    # 指纹不同但标题高度相似的，可能是同一个坑被两个人用不同措辞各写了一条。
    # 不自动合并（合并会丢信息），只在清单里标出来让人判断。
    # 阈值 0.60 的依据（实测 25 条真实标题的相似度分布）：
    #   最高一对 0.657 —— "端口地址取自 Config/.project" vs "无头生成的工程名取自
    #   Config/.project"，确实是同一个坑，只是措辞不同，必须标出来让人合并；
    #   次高只有 0.127 —— 两个不相关标题之间隔着巨大空档，0.60 不会误伤。
    $SIM_THRESHOLD = 0.60
    $similarMap = @{}
    $fpKeys = @($fpOrder)
    for ($i = 0; $i -lt $fpKeys.Count; $i++) {
        for ($j = $i + 1; $j -lt $fpKeys.Count; $j++) {
            # 取两组里**所有来源标题**的最高相似度：同一个坑在不同工程里标题可能略有差异，
            # 只比第一条会漏判
            $sim = 0.0
            foreach ($ta in $byFp[$fpKeys[$i]].Sources) {
                foreach ($tb in $byFp[$fpKeys[$j]].Sources) {
                    $s = Get-TitleSimilarity $ta.Title $tb.Title
                    if ($s -gt $sim) { $sim = $s }
                }
            }
            if ($sim -ge $SIM_THRESHOLD) {
                # 作者**已经互相引用过**的组合不算疑似重复。
                # 例：PROJECT-05 正文写着"与 TOOL-02 同源"——这是作者有意分开的两条，
                # 再报一次就是噪音，而且会训练人忽略所有告警。
                $crossRef = $false
                $idI = [regex]::Escape($assigned[$fpKeys[$i]])
                $idJ = [regex]::Escape($assigned[$fpKeys[$j]])
                foreach ($ta in $byFp[$fpKeys[$i]].Sources) {
                    $txtA = Get-ItemText $ta
                    foreach ($tb in $byFp[$fpKeys[$j]].Sources) {
                        $txtB = Get-ItemText $tb
                        if ($txtA -match $idJ -or $txtB -match $idI) { $crossRef = $true }
                    }
                }
                if ($crossRef) { continue }
                if (-not $similarMap.ContainsKey($fpKeys[$i])) { $similarMap[$fpKeys[$i]] = @() }
                if (-not $similarMap.ContainsKey($fpKeys[$j])) { $similarMap[$fpKeys[$j]] = @() }
                $similarMap[$fpKeys[$i]] += ,@($fpKeys[$j], [math]::Round($sim, 2))
                $similarMap[$fpKeys[$j]] += ,@($fpKeys[$i], [math]::Round($sim, 2))
                Write-Warn "疑似重复：'$($assigned[$fpKeys[$i]])' 与 '$($assigned[$fpKeys[$j]])' 标题相似度 $([math]::Round($sim,2)) —— 若是同一个坑，请统一 ID 与标题后重跑。"
            }
        }
    }

    $merged = New-Object System.Collections.Generic.List[object]
    foreach ($fp in $fpOrder) {
        $srcs = @($byFp[$fp].Sources)

        # 标题取最长（注意：必须用 @() 强制数组，否则单来源时 [0] 会取到首字符）
        $title = Get-GroupTitle $srcs

        # 作用域 / 分类（作用域取最通用的那个，见 Get-GroupScope 的注释）
        $scope = Get-GroupScope $srcs
        $category = @($srcs | ForEach-Object { $_.Fields['分类'] } | Where-Object { $_ } | Select-Object -First 1)[0]
        if (-not $category) { $category = '未分类' }

        # 状态：取**最严格**的那个来源。
        # 不能取第一个来源的文本——否则 A 写"已修并验证"、B 写"未解决"时会把 B 的结论吞掉。
        $statusRanked = @($srcs | ForEach-Object {
            [pscustomobject]@{ R = (Get-StatusRank $_.Fields['状态']); T = $_.Fields['状态']; P = $_.Project }
        } | Where-Object { $_.T } | Sort-Object R)
        if ($statusRanked.Count -eq 0) {
            $rank = 2; $statusText = '未标状态'; $statusMark = '⚠️'
        } else {
            $rank = [int]$statusRanked[0].R
            $statusText = $statusRanked[0].T
            $statusMark = Get-StatusMark $statusText
        }
        # 各来源状态不一致 → 显式标出分歧，共享场景必须让人看见
        $statusConflict = ''
        $distinctStatus = @($statusRanked | ForEach-Object { ($_.T -replace '[⛔📌⚠✅🔧]\s*', '').Trim() } | Sort-Object -Unique)
        if ($distinctStatus.Count -gt 1) {
            $statusConflict = '来源状态不一致 —— ' + (($statusRanked | ForEach-Object { "$($_.P) = $($_.T)" }) -join '；')
        }

        # 首次记录：取最早
        $firstSeen = @($srcs | ForEach-Object { $_.Fields['首次记录'] } | Where-Object { $_ -match '\d{4}-\d{2}-\d{2}' } |
            Sort-Object { [datetime]::ParseExact($_, 'yyyy-MM-dd', $null) } | Select-Object -First 1)[0]
        if (-not $firstSeen) { $firstSeen = '未记录' }

        # 涉及工程：源文件所在工程 ∪ 条目里声明的
        $projects = New-Object System.Collections.Generic.List[string]
        foreach ($s in $srcs) { if (-not $projects.Contains($s.Project)) { $projects.Add($s.Project) } }
        foreach ($s in $srcs) {
            foreach ($p in ($s.Fields['涉及工程'] -split '[,，;；]')) {
                $p = $p.Trim()
                if ($p -and -not $projects.Contains($p)) { $projects.Add($p) }
            }
        }

        # 正文段落键（按出现顺序）
        $paraKeys = New-Object System.Collections.Generic.List[string]
        foreach ($s in $srcs) { foreach ($k in $s.Paras.Keys) { if (-not $paraKeys.Contains($k)) { $paraKeys.Add($k) } } }

        # 标题冲突检测
        $titleConflict = ''
        $distinctTitles = @($srcs | ForEach-Object { $_.Title } | Sort-Object -Unique)
        if ($distinctTitles.Count -gt 1) {
            $titleConflict = '来源标题不一致 —— ' + (($srcs | ForEach-Object { "$($_.Project) = $($_.Title)" }) -join '；')
        }

        # 显示 ID：显式 ID 或上一步自动生成的（撞号也已在上一步处理过）
        $dispId = $assigned[$fp]
        # 疑似重复：指纹不同但标题高度相似，交给人判断
        $similar = ''
        if ($similarMap.ContainsKey($fp)) {
            $similar = ($similarMap[$fp] | ForEach-Object { "$($assigned[$_[0]])（相似度 $($_[1])）" }) -join '；'
        }

        $merged.Add([pscustomobject]@{
            Id = $dispId; Fingerprint = $fp; Title = $title; Scope = $scope; Category = $category
            Status = $statusText; StatusMark = $statusMark; Rank = $rank
            StatusConflict = $statusConflict; TitleConflict = $titleConflict; Similar = $similar
            FirstSeen = $firstSeen; Projects = @($projects); ParaKeys = @($paraKeys); Sources = $srcs
        })
    }

    Write-Info "聚合出 $($merged.Count) 个唯一 ID（来自 $($all.Count) 条原始记录）"

    # --- 过滤：project 作用域不进入芯片级清单 ---------------------------------
    $chipLevel = @($merged | Where-Object { $_.Scope -ne 'project' })
    $skipped = @($merged | Where-Object { $_.Scope -eq 'project' })
    if ($skipped.Count -gt 0) {
        Write-Info "排除 project 作用域 $($skipped.Count) 条：$(($skipped | ForEach-Object { $_.Id }) -join ', ')"
    }

    # --- 输出 ------------------------------------------------------------------
    if (-not (Test-Path -LiteralPath $viewOutDir)) {
        New-Item -ItemType Directory -Path $viewOutDir -Force | Out-Null
    }

    # 时间戳取**源文件最新修改时间**而不是当前时刻：源文件没变时重复跑输出字节一致，
    # 幂等性才可验证（用当前时刻的话每分钟就变一次，文档里的"幂等"就成了空话）。
    $srcTime = ($grpFiles | ForEach-Object { $_.LastWriteTime } | Sort-Object -Descending | Select-Object -First 1)
    $now = if ($srcTime) { $srcTime.ToString('yyyy-MM-dd HH:mm') } else { '未知' }
    $scopeOrder = @('chip', 'mcal', 'toolchain')
    $scopeLabel = @{
        'chip'      = '芯片本身（CHIP）'
        'mcal'      = 'MCAL 库（MCAL）'
        'toolchain' = '工具链（TOOL）'
    }

    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine("# $viewTitle 已知问题清单（$viewKind）")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("> **这是生成物，不要手工编辑。**")
    [void]$sb.AppendLine("> 真源：各工程 ``docs\KNOWN_ISSUES.md``。改完真源后重跑：")
    [void]$sb.AppendLine("> ``pwsh -NoProfile -File <脚本仓>\03_Helper_Libraries\aggregate_known_issues_ps1\aggregate_known_issues.ps1``")
    [void]$sb.AppendLine("> 聚合规则与条目模板见脚本仓 ``CC-GIT-MAX/Automated_Script`` 的 ``docs/KNOWN_ISSUES_FORMAT.md``。")
    [void]$sb.AppendLine("> 生成时间：$now")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("## 0. 怎么用")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("- **同芯片的其它工程可以直接用这里的结论**，不必重新踩一遍。")
    [void]$sb.AppendLine("- **标题是身份，ID 只是显示。** 聚合按标题指纹合并，跟人工编号无关。")
    [void]$sb.AppendLine("- 状态标记：⛔ 未解决 · 📌 结论已推翻/提醒 · ⚠️ 待复核/待验证 · 🔧 修复中 · ✅ 已修并验证。")
    [void]$sb.AppendLine("- **结论被推翻的条目一律保留**，见 §3。旧结论不是垃圾，是防重踩的历史。")
    [void]$sb.AppendLine("- 发现新坑时，记到**所在工程**的 ``docs\KNOWN_ISSUES.md``：标题写清楚，ID 写 ``AUTO`` 交给脚本生成（**不要自己编序号**），然后重跑聚合脚本。")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("## 1. 统计")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("| 作用域 | 条目数 | 未解决/已推翻 | 已验证 |")
    [void]$sb.AppendLine("|---|---|---|---|")
    foreach ($sc in $scopeOrder) {
        $grp = @($chipLevel | Where-Object { $_.Scope -eq $sc })
        if ($grp.Count -eq 0) { continue }
        $unres = @($grp | Where-Object { $_.Rank -le 1 }).Count
        $ok = @($grp | Where-Object { $_.Rank -eq 4 }).Count
        [void]$sb.AppendLine("| $($scopeLabel[$sc]) | $($grp.Count) | $unres | $ok |")
    }
    [void]$sb.AppendLine()

    $secNo = 0
    foreach ($sc in $scopeOrder) {
        $grp = @($chipLevel | Where-Object { $_.Scope -eq $sc } | Sort-Object Id)
        if ($grp.Count -eq 0) { continue }
        $secNo++
        [void]$sb.AppendLine("## 2.$secNo $($scopeLabel[$sc])")
        [void]$sb.AppendLine()
        foreach ($m in $grp) {
            [void]$sb.AppendLine("### $($m.Id) · $($m.Title)")
            [void]$sb.AppendLine()
            [void]$sb.AppendLine("| 字段 | 内容 |")
            [void]$sb.AppendLine("|---|---|")
            [void]$sb.AppendLine("| 作用域 | $($m.Scope) |")
            [void]$sb.AppendLine("| 分类 | $($m.Category) |")
            # 状态以最严格的 mark 为准（不直接用来源原文里的 emoji，否则会盖掉更严的结论）
            $cleanStatus = ($m.Status -replace '[⛔📌⚠✅🔧]\s*', '').Trim()
            $statusShown = "$($m.StatusMark) $cleanStatus"
            [void]$sb.AppendLine("| 状态 | $statusShown |")
            if ($m.StatusConflict) { [void]$sb.AppendLine("| ⚠️ 状态分歧 | $($m.StatusConflict) |") }
            if ($m.TitleConflict) { [void]$sb.AppendLine("| ⚠️ 标题分歧 | $($m.TitleConflict) |") }
            if ($m.Similar) { [void]$sb.AppendLine("| ⚠️ 疑似重复 | $($m.Similar) |") }
            [void]$sb.AppendLine("| 首次记录 | $($m.FirstSeen) |")
            [void]$sb.AppendLine("| 涉及工程 | $($m.Projects -join ', ') |")
            [void]$sb.AppendLine()
            foreach ($pk in $m.ParaKeys) {
                # 收集各来源的该段落文本（去重）
                $chunks = New-Object System.Collections.Generic.List[string]
                foreach ($s in $m.Sources) {
                    if (-not $s.Paras.Contains($pk)) { continue }
                    $txt = (($s.Paras[$pk] | ForEach-Object { $_.TrimEnd() }) -join "`n").Trim()
                    if ($txt -eq '') { continue }
                    $norm = ($txt -replace '\s+', ' ')
                    $dup = $false
                    foreach ($c in $chunks) { if ((($c -replace '\s+', ' ')) -eq $norm) { $dup = $true; break } }
                    if (-not $dup) { $chunks.Add($txt) }
                }
                if ($chunks.Count -eq 0) { continue }
                if ($chunks.Count -eq 1) {
                    Add-Paragraph -Builder $sb -Key $pk -Lines @($chunks[0] -split "`n")
                } else {
                    # 多来源：每个来源一个列表项，避免丢信息
                    [void]$sb.AppendLine("**$pk**：")
                    [void]$sb.AppendLine()
                    foreach ($c in $chunks) {
                        $cl = @($c -split "`n")
                        [void]$sb.AppendLine("- $($cl[0])")
                        for ($i = 1; $i -lt $cl.Count; $i++) { [void]$sb.AppendLine("  $($cl[$i])") }
                    }
                    [void]$sb.AppendLine()
                }
            }
        }
    }

    # §3 被推翻的结论
    # 同一个坑往往在多个工程里各被推翻一次（每个工程都自己踩过一遍）。
    # 这里按**原结论的归一化指纹**合并：同一句话只出一行，出处列全列出。
    # 否则芯片级清单会出现"同一件事说三遍"，读者以为是三个不同的问题。
    $reversed = New-Object System.Collections.Generic.List[object]
    $revByFp = @{}
    $revOrder = New-Object System.Collections.Generic.List[string]
    $revSeq = 0
    foreach ($src in $grpFiles) {
        $projName = (Split-Path (Split-Path $src.FullName -Parent) -Parent) | Split-Path -Leaf
        $txt = Get-Content -LiteralPath $src.FullName -Raw -Encoding UTF8
        $sec = [regex]::Match($txt, '(?ms)^##\s*\d*\.?\s*结论被推翻的记录.*$')
        if (-not $sec.Success) {
            # 静默跳过会让这段历史凭空消失，必须报出来。
            Write-Warn "$(Split-Path (Split-Path $src.FullName -Parent) -Parent | Split-Path -Leaf) 的 KNOWN_ISSUES.md 里没有找到「结论被推翻的记录」小节 —— 该小节（若有）不会被聚合到芯片级清单 §3"
            continue
        }
        # 表头有两种：3 列（原结论|现结论|证据）与 4 列（编号|原结论|现结论|证据）。
        # 按表头判断当前工程用哪种，后面按位置取值，避免把编号当成原结论。
        $rows = @([regex]::Matches($sec.Value, '(?m)^\|(.+)\|\s*$'))
        $iOld = 0
        if ($rows.Count -gt 0) {
            $hdr = @($rows[0].Groups[1].Value -split '\|' | ForEach-Object { $_.Trim() })
            # 优先按「原结论」列的位置定位；表头换了写法时，退回看首列是不是编号列。
            $idx = [array]::IndexOf($hdr, '原结论')
            if ($idx -gt 0) {
                $iOld = $idx
            } elseif ($idx -lt 0 -and $hdr.Count -ge 4 -and $hdr[0] -match '^(编号|ID)$') {
                $iOld = 1
            }
        }
        foreach ($row in $rows) {
            # 这里不能用 `Where-Object { $_ }` 过滤空单元格：某一格为空时，
            # 过滤会把后面的列往前挪，导致取值错位。用 Trim 保留位置。
            $cells = @($row.Groups[1].Value -split '\|' | ForEach-Object { $_.Trim() })
            if ($cells.Count -lt ($iOld + 3)) { continue }
            if ($cells[0] -match '^(原结论|编号|ID|-+)$') { continue }
            $old = $cells[$iOld]
            $new = $cells[$iOld + 1]
            $ev  = $cells[$iOld + 2]
            if (-not $old) { continue }
            $fp  = Get-Fingerprint $old
            if (-not $fp) {
                # 原结论为空时指纹也算不出来，必须给每行一个独立键，
                # 否则这些行会被错误地合并成一条。
                $revSeq++; $fp = "reversed#$revSeq"
            }
            if (-not $revByFp.ContainsKey($fp)) {
                $revByFp[$fp] = [pscustomobject]@{
                    Old = $old; New = $new
                    Variants = (New-Object System.Collections.Generic.List[string])
                    Sources  = (New-Object System.Collections.Generic.List[string])
                }
                $revOrder.Add($fp)
            }
            $entry = $revByFp[$fp]
            if ($entry.New.Length -lt $new.Length) { $entry.New = $new }
            # 各来源对同一条结论的措辞可能不同，保留下来以便显式标注分歧，
            # 不能只留最长的那句——那会把另一个来源的说法悄悄丢掉。
            if (-not ($entry.Variants | Where-Object { (Get-NormTitle $_) -eq (Get-NormTitle $new) })) {
                $entry.Variants.Add($new)
            }
            # 出处里的「本工程」在合并后指代不清（每个来源各指各的工程），
            # 去掉它——前缀已经写了工程名。
            $evText = ($ev -replace '\s*本工程\s*', ' ').Trim()
            $entry.Sources.Add("$projName / $evText")
        }
    }
    if ($revOrder.Count -gt 0) {
        [void]$sb.AppendLine("## 3. 结论被推翻的记录（保留，不删）")
        [void]$sb.AppendLine()
        [void]$sb.AppendLine("| 原结论 | 现结论 | 出处 |")
        [void]$sb.AppendLine("|---|---|---|")
        $revConflicts = New-Object System.Collections.Generic.List[string]
        foreach ($fp in $revOrder) {
            $e = $revByFp[$fp]
            [void]$sb.AppendLine("| $($e.Old) | $($e.New) | $($e.Sources -join '；') |")
            if ($e.Variants.Count -gt 1) {
                $revConflicts.Add("| $($e.Old) | " + (($e.Variants | ForEach-Object { "「$_」" }) -join ' ／ ') + " |")
            }
        }
        [void]$sb.AppendLine()
        if ($revConflicts.Count -gt 0) {
            [void]$sb.AppendLine("### 3.1 现结论措辞分歧（同一原结论，各来源表述不同）")
            [void]$sb.AppendLine()
            [void]$sb.AppendLine("| 原结论 | 各来源的说法 |")
            [void]$sb.AppendLine("|---|---|")
            foreach ($c in $revConflicts) { [void]$sb.AppendLine($c) }
            [void]$sb.AppendLine()
        }
    }

    $outFile = Join-Path $viewOutDir 'KNOWN_ISSUES.md'
    $sb.ToString() | Set-Content -LiteralPath $outFile -Encoding UTF8

    # --- 摘要（供 AGENTS_IMPORTS 内联） -----------------------------------------
    $sb2 = New-Object System.Text.StringBuilder
    [void]$sb2.AppendLine("# $viewTitle 已知问题摘要（内联用）")
    [void]$sb2.AppendLine()
    [void]$sb2.AppendLine("> 生成物，勿手改。完整清单见同目录 ``KNOWN_ISSUES.md``。")
    [void]$sb2.AppendLine()
    [void]$sb2.AppendLine("**未解决 / 已推翻（先看这些）**")
    [void]$sb2.AppendLine()
    $attention = @($chipLevel | Where-Object { $_.Rank -le 1 } | Sort-Object Id)
    if ($attention.Count -eq 0) {
        [void]$sb2.AppendLine("- （无）")
    } else {
        foreach ($m in $attention) {
            [void]$sb2.AppendLine("- ``$($m.Id)`` $($m.Title)  [$($m.Category)]")
        }
    }
    [void]$sb2.AppendLine()
    [void]$sb2.AppendLine("**已验证结论（省得再查一遍）**")
    [void]$sb2.AppendLine()
    $verified = @($chipLevel | Where-Object { $_.Rank -eq 4 } | Sort-Object Id)
    if ($verified.Count -eq 0) {
        [void]$sb2.AppendLine("- （无）")
    } else {
        foreach ($m in $verified) { [void]$sb2.AppendLine("- ``$($m.Id)`` $($m.Title)") }
    }
    [void]$sb2.AppendLine()
    [void]$sb2.AppendLine("**待复核 / 待验证（别当成定论）**")
    [void]$sb2.AppendLine()
    $pending = @($chipLevel | Where-Object { $_.Rank -eq 2 } | Sort-Object Id)
    if ($pending.Count -eq 0) {
        [void]$sb2.AppendLine("- （无）")
    } else {
        foreach ($m in $pending) { [void]$sb2.AppendLine("- ``$($m.Id)`` $($m.Title)") }
    }
    [void]$sb2.AppendLine()
    [void]$sb2.AppendLine("完整条目（含根因、修法、证据）见 ``$viewRelDir\KNOWN_ISSUES.md``。")

    $outSummary = Join-Path $viewOutDir 'KNOWN_ISSUES_SUMMARY.md'
    $sb2.ToString() | Set-Content -LiteralPath $outSummary -Encoding UTF8

    $mergedCount = @($fpOrder | Where-Object { $byFp[$_].Sources.Count -gt 1 }).Count
    Write-Ok "来源 $($grpFiles.Count) 个 / 原始记录 $($all.Count) 条 / 唯一 ID $($merged.Count) 个（其中 $mergedCount 个由多工程合并）"
    Write-Ok "芯片级条目 $($chipLevel.Count) 条（project 作用域排除 $($skipped.Count) 条）"
    Write-Ok "输出：$outFile"
    Write-Ok "输出：$outSummary"
}

# --- 工程自报的芯片归属 ---------------------------------------------------
# 归属写在**工程仓内** docs\PROJECT_META.psd1（随仓入库，协作者 clone 就有），
# 而不是工作区根的一张映射表 —— 后者在别人机器上根本不存在，聚合会得到空视图。
# 声明文件缺失 / 语法错 / 没写 Chip —— 一律当作"未归类"，绝不猜。
function Get-ProjectChips {
    param([System.IO.FileInfo]$SourceFile)

    $metaPath = Join-Path $SourceFile.DirectoryName 'PROJECT_META.psd1'
    if (-not (Test-Path -LiteralPath $metaPath)) { return @() }

    try {
        # Import-PowerShellDataFile 只允许受限语言（纯数据），不会执行任意代码。
        $meta = Import-PowerShellDataFile -LiteralPath $metaPath
    } catch {
        Write-Warn "PROJECT_META.psd1 解析失败，该工程按未归类处理：$metaPath —— $($_.Exception.Message)"
        return @()
    }

    # 键名大小写不敏感地取 Chip（键可能写成 chip / CHIP）
    $raw = $null
    foreach ($k in $meta.Keys) {
        if ([string]$k -ieq 'Chip') { $raw = $meta[$k]; break }
    }
    if ($null -eq $raw) { return @() }

    # Chip 可以是单个字符串，也可以是数组；空串与空白一律丢掉。
    $chips = @(@($raw) | ForEach-Object { "$_".Trim() } | Where-Object { $_ -ne '' })
    return @($chips | Sort-Object -Unique)
}

# ==============================================================================
# 主流程：找源文件 → 按芯片声明分组 → 逐组生成派生视图
# ==============================================================================

# --- 找源文件 --------------------------------------------------------------
$ProjectRoot = Join-Path $WorkspaceRoot 'Project'
if (-not (Test-Path -LiteralPath $ProjectRoot)) {
    Write-Host "[ERROR] 未找到 Project 目录：$ProjectRoot" -ForegroundColor Red
    exit 1
}

$skipDir = '(?i)[\\/](?:\.git|\.scripts|OUTPUT|Debug|Release|build_logs|logs|Objects|Listings|verify)[\\/]'
$srcFiles = @(Get-ChildItem -Path $ProjectRoot -Recurse -File -Filter 'KNOWN_ISSUES.md' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch $skipDir } | Sort-Object FullName)

if ($srcFiles.Count -eq 0) {
    Write-Warn "未找到任何 <工程>\docs\KNOWN_ISSUES.md，无可聚合内容"
    exit 0
}
Write-Info "找到 $($srcFiles.Count) 个源文件"

# --- 按声明分组 ------------------------------------------------------------
$chipGroups = [ordered]@{}
$unclassified = New-Object System.Collections.Generic.List[object]
foreach ($f in $srcFiles) {
    $chips = @(Get-ProjectChips -SourceFile $f)
    if ($chips.Count -eq 0) {
        $unclassified.Add($f)
        continue
    }
    foreach ($c in $chips) {
        if (-not $chipGroups.Contains($c)) {
            $chipGroups[$c] = New-Object System.Collections.Generic.List[object]
        }
        $chipGroups[$c].Add($f)
    }
}

# --- 选视图 ----------------------------------------------------------------
# -Chip 是**筛选器**：只聚合这几颗芯片的工程。留空 = 全部（按声明分组跑一遍）。
# 命令行传 -Chip A,B 会被当成**一个**字符串（A,B），这里按逗号拆开。
# ⚠️ 同一个参数重复给多次（-Chip A -Chip B）**做不到**：PowerShell 的参数绑定器会在
# 脚本运行前就报"多次指定了参数"并拒绝调用。多颗芯片只能用逗号写法。
$chipFilter = @()
foreach ($c in @($Chip)) {
    foreach ($part in ("$c" -split ',')) {
        $t = $part.Trim()
        if ($t -ne '') { $chipFilter += $t }
    }
}
$selected = @()
if ($chipFilter.Count -gt 0) {
    $want = @{}
    foreach ($t in $chipFilter) { $want[$t.ToLowerInvariant()] = $t }
    foreach ($k in @($chipGroups.Keys)) {
        if ($want.ContainsKey($k.ToLowerInvariant())) { $selected += $k }
    }
    foreach ($t in $chipFilter) {
        if (-not (@($selected | Where-Object { $_ -ieq $t }).Count)) {
            Write-Warn "没有任何工程声明芯片 $t —— 该芯片的派生视图不会生成"
        }
    }
} else {
    $selected = @($chipGroups.Keys)
}

# --- 组装视图清单 ----------------------------------------------------------
$views = @()
foreach ($c in $selected) {
    $views += @{
        Title   = $c
        OutDir  = Join-Path $WorkspaceRoot (Join-Path 'shared\chips' $c)
        RelDir  = "shared\chips\$c"
        Kind    = '芯片级聚合视图'
        Files   = $chipGroups[$c]
    }
}

# 未归类视图只在"全量跑"时出；带 -Chip 筛选时不出，免得干扰看某一颗芯片的人。
if ($chipFilter.Count -eq 0 -and $unclassified.Count -gt 0) {
    $views += @{
        Title   = '未归类'
        OutDir  = Join-Path $WorkspaceRoot 'shared\unclassified'
        RelDir  = 'shared\unclassified'
        Kind    = '未归类派生视图（未声明芯片归属的工程）'
        Files   = $unclassified
    }
    Write-Warn "有 $($unclassified.Count) 个工程没声明芯片归属（docs\PROJECT_META.psd1），它们的条目进了未归类视图"
}

# --- 清理失效视图 ----------------------------------------------------------
# 工程改了归属（PROJECT_META.psd1）或者被移出工作区之后，它原来那份派生视图
# 就成了**过期残留** —— 里面还留着已经不归类的条目，看的人会以为那些坑还挂着。
# 所以：凡是 shared\ 下已经存在的视图目录，这次要么重新生成（还有源），
# 要么清空（没源了）。只处理 shared\chips\* 和 shared\unclassified，
# 不碰 shared\README.md 这类手写文件。
if ($chipFilter.Count -eq 0) {
    $stale = @()
    $chipsRoot = Join-Path $WorkspaceRoot 'shared\chips'
    if (Test-Path -LiteralPath $chipsRoot) {
        $stale += @(Get-ChildItem -LiteralPath $chipsRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notin @($chipGroups.Keys) })
    }
    $unclassifiedDir = Join-Path $WorkspaceRoot 'shared\unclassified'
    if ((Test-Path -LiteralPath $unclassifiedDir) -and $unclassified.Count -eq 0) {
        $stale += @(Get-Item -LiteralPath $unclassifiedDir)
    }
    foreach ($d in $stale) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d.FullName -File -Filter 'KNOWN_ISSUES*.md' -ErrorAction SilentlyContinue)) {
            $null = Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
        }
        Write-Info "清理过期视图：$($d.FullName.Substring($WorkspaceRoot.Length + 1))（该芯片已无工程声明）"
    }
}

# --- 输出目录覆盖 ----------------------------------------------------------
if ($OutputDir -ne "") {
    if ($views.Count -ne 1) {
        Write-Host "[ERROR] -OutputDir 只能配合单个 -Chip 使用（当前会生成 $($views.Count) 个视图）。" -ForegroundColor Red
        exit 1
    }
    $views[0].OutDir = $OutputDir
}

# --- 逐组生成 --------------------------------------------------------------
foreach ($v in $views) {
    Write-Info ("视图：{0}（{1} 个源文件）" -f $v.Title, $v.Files.Count)
    Invoke-AggregateView -grpFiles $v.Files -viewTitle $v.Title -viewOutDir $v.OutDir -viewRelDir $v.RelDir -viewKind $v.Kind
}

exit 0

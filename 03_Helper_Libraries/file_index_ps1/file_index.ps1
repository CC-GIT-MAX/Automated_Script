<#
.SYNOPSIS
    文件索引助手：扫工程、报缺口、出骨架，**不自动改写 INDEX.md**。

.DESCRIPTION
    为什么是"助手"而不是"生成器"：

      索引里的"作用"必须由 **agent 真读过代码**后写。文件自述（文件头注释、@brief）
      经常是模板复制或过时版本 —— 按它填出来的索引看着齐全，其实不准。
      所以本脚本**只做机械的那部分**：文件清单、行数、内容指纹、以及
      "索引里缺了什么 / 哪些文件变了" 的缺口报告。

    三种用法：

      Scan      扫描工程，产出清单 + 指纹，存到 <工作区根>\shared\file_index_scan\。
                不写 INDEX.md。
      Diff      与上次扫描对比，报三类缺口：
                  新增文件（索引里没有） / 删除文件（索引里还在） / 内容变更（指纹变了，
                  索引里那条描述可能过时）。**这是给 agent 的待办清单，不是要写进索引的内容。**
      Skeleton  按当前清单打印一张 Markdown 表骨架（路径 | 作用 | 行数），
                "作用"列留空 —— agent 读代码后把描述填进去，INDEX.md 由此成形。

    稳定性约束（关键）：**脚本永远不写 INDEX.md**。
      索引里的每一行只在 agent 主动改写时才变；某个文件改了、删了、加了，
      索引本身不动 —— 只会出现在 Diff 报告里，由 agent 决定要不要补。
      ⇒ "改个文件就整份索引变一遍" 这件事从机制上就不可能发生。

    本脚本不执行 git commit、不推送、不改 Git 身份。

.PARAMETER WorkspaceRoot
    工作区根（同时含 Project\ 与 shared\）。

.PARAMETER RepoPath
    工程目录（可多个，相对工作区根或绝对路径）。不给则用 repos.json 里的清单。

.PARAMETER Mode
    Scan（默认，扫 + 存指纹）/ Diff（报缺口）/ Skeleton（打印表骨架）
    / Parts（把文件清单切成 N 份，给 agent 分批读）/ Merge（从各仓 INDEX.md 拼工作区总表）。

.PARAMETER Parts
    -Mode Parts 时切成几份（默认 4）。

.PARAMETER RepoFilter
    只处理名字里含这个串的工程（配合 -Mode Diff 时只想看一个仓时用）。

.PARAMETER Json
    以 JSON 输出结果。

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File file_index.ps1 -WorkspaceRoot <工作区根> -Mode Scan

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File file_index.ps1 -WorkspaceRoot <工作区根> -Mode Diff

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File file_index.ps1 -WorkspaceRoot <工作区根> `
        -Mode Skeleton -RepoPath 'Project\XTD\JAC_p2532\p2532-hd'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$WorkspaceRoot,
    [string[]]$RepoPath = @(),
    [ValidateSet('Scan', 'Diff', 'Skeleton', 'Parts', 'Merge')][string]$Mode = 'Scan',
    [int]$Parts = 4,
    [string]$RepoFilter = '',
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# ---------------------------------------------------------------------------
# 不索引的东西：构建产物 / 本机私有 / 备份目录
# ---------------------------------------------------------------------------
$ExcludeDirSegments = @(
    '.git', '.metadata', '.vscode', '.scripts', '.agents', '.tmp_style_doc',
    'Obj', 'Exe', 'List', 'BrowseInfo', 'OUTPUT', 'output',
    'build_logs', 'flash_logs', 'logs', 'node_modules', '__pycache__'
)
$ExcludePathParts = @('/EWARM/FLASH/', '/build/', '/Build/', '/node_modules/')
$ExcludeNamePatterns = @('*_backup', '*_bak', '*-backup', '*.backup')

function Write-Utf8Lf {
    param([string]$Path, [string]$Text)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $Utf8NoBom)
}

function Get-RelTo {
    param([string]$Root, [string]$Path)
    $r = $Root.TrimEnd('\') + '\'
    if ($Path.StartsWith($r, [System.StringComparison]::OrdinalIgnoreCase)) { return $Path.Substring($r.Length) -replace '\\', '/' }
    return $Path -replace '\\', '/'
}

function Test-Excluded {
    param([string]$RelPath)
    foreach ($seg in ($RelPath -split '/')) {
        if ($ExcludeDirSegments -contains $seg) { return $true }
        # 目录级文件索引本身不入索引：否则它会出现在下一轮扫描的「新增文件」缺口里，自我扰动。
        # 注意只排 _INDEX.md；docs\INDEX.md 是工程文档（真源），照常入索引。
        if ($seg -eq '_INDEX.md') { return $true }
        foreach ($pat in $ExcludeNamePatterns) {
            if ($seg -like $pat) { return $true }
        }
    }
    foreach ($part in $ExcludePathParts) {
        if ($RelPath.Contains($part)) { return $true }
    }
    return $false
}

# 行数 + 内容指纹（SHA1 前 16 位）。指纹用来判"文件内容变没变"，
# 变了才需要 agent 复核索引里那条描述。
function Get-FileFacts {
    param([string]$Path)
    $lines = 0
    $hash = ''
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $sha = [System.Security.Cryptography.SHA1]::Create()
            try {
                $buf = New-Object byte[] 65536
                while ($true) {
                    $n = $fs.Read($buf, 0, $buf.Length)
                    if ($n -le 0) { break }
                    [void]$sha.TransformBlock($buf, 0, $n, $null, 0)
                }
                [void]$sha.TransformFinalBlock(@(), 0, 0)
                $hash = ([System.BitConverter]::ToString($sha.Hash) -replace '-', '').Substring(0, 16)
            } finally { $sha.Dispose() }
            $fs.Position = 0
            $sr = New-Object System.IO.StreamReader($fs)
            try {
                while ($null -ne $sr.ReadLine()) { $lines++ }
            } finally { $sr.Dispose() }
        } finally { $fs.Dispose() }
    } catch {
        return @{ lines = 0; hash = '' }
    }
    return @{ lines = $lines; hash = $hash }
}

# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------
$ws = [System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $ws 'Project'))) { throw "workspace root must contain 'Project\': $ws" }

$repoListFile = Join-Path $PSScriptRoot 'repos.json'
$repos = $RepoPath
if ($repos.Count -eq 0) {
    if (-not (Test-Path -LiteralPath $repoListFile)) { throw "no repos given and repos.json not found: $repoListFile" }
    $cfg = Get-Content -LiteralPath $repoListFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $repos = @($cfg.repos)
}
if ($RepoFilter) { $repos = @($repos | Where-Object { $_ -like "*$RepoFilter*" }) }
if ($repos.Count -eq 0) { throw 'no repos to process' }

$scanDir = Join-Path $ws 'shared\file_index_scan'
if (-not (Test-Path -LiteralPath $scanDir)) { New-Item -ItemType Directory -Path $scanDir -Force | Out-Null }

# ---------------------------------------------------------------------------
# Merge：从各仓 agent 写的 INDEX.md 拼出工作区总表（派生视图）
# ---------------------------------------------------------------------------
if ($Mode -eq 'Merge') {
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($rp in $repos) {
        $root = if ([System.IO.Path]::IsPathRooted($rp)) { [System.IO.Path]::GetFullPath($rp).TrimEnd('\') } else { [System.IO.Path]::GetFullPath((Join-Path $ws $rp)).TrimEnd('\') }
        # 目录级索引：递归收集仓内所有 _INDEX.md（每个目录一份）。
        $idxFiles = @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter '_INDEX.md' -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
        if ($idxFiles.Count -eq 0) {
            Write-Output ("[WARN] no _INDEX.md yet: {0}" -f (Get-RelTo -Root $ws -Path $root))
            continue
        }
        $n = 0
        foreach ($f in $idxFiles) {
            $dir = Split-Path -Parent $f.FullName      # 目录索引里的文件名相对本目录
            foreach ($line in @(Get-Content -LiteralPath $f.FullName -Encoding UTF8)) {
                if ($line -match '^\|\s*`([^`]+)`\s*\|\s*(.+?)\s*\|\s*(\d+)\s*\|\s*$') {
                    $rel = $matches[1]; $sum = $matches[2]; $ln = $matches[3]
                    if ($rel.EndsWith('/')) { continue }  # 子目录表行，不是文件
                    $rows.Add([pscustomobject]@{
                            Path = (Get-RelTo -Root $ws -Path (Join-Path $dir ($rel -replace '/', '\')))
                            Summary = $sum
                            Lines = $ln
                    })
                    $n++
                }
            }
        }
        Write-Output ("[OK] merged {0} row(s) from {1} index file(s) in {2}" -f $n, $idxFiles.Count, (Get-RelTo -Root $ws -Path $root))
    }
    $md = New-Object System.Text.StringBuilder
    [void]$md.AppendLine(('# 工作区文件索引（{0} 个工程，{1} 行）' -f $repos.Count, $rows.Count))
    [void]$md.AppendLine()
    [void]$md.AppendLine('> **派生视图**：内容来自各工程仓的 `INDEX.md`（那才是真源，由 agent 读代码后写）。')
    [void]$md.AppendLine('> 本文件由 `03_Helper_Libraries/file_index_ps1/file_index.ps1 -Mode Merge` 生成，**不要手改**。')
    [void]$md.AppendLine('> 生成时间：{0}。路径为工作区相对路径（`<工作区根>\` 之下）。' -f (Get-Date -Format 'yyyy-MM-dd HH:mm'))
    [void]$md.AppendLine()
    [void]$md.AppendLine('| 路径 | 作用 | 行数 |')
    [void]$md.AppendLine('|---|---|---|')
    foreach ($r in ($rows | Sort-Object Path)) {
        [void]$md.AppendLine(('| `{0}` | {1} | {2} |' -f $r.Path, $r.Summary, $r.Lines))
    }
    [void]$md.AppendLine()
    Write-Utf8Lf -Path (Join-Path $ws 'shared\FILE_INDEX.md') -Text $md.ToString()
    Write-Output ("[OK] wrote shared\FILE_INDEX.md（{0} row(s)）" -f $rows.Count) 'OK'
    if ($Json) { [ordered]@{ mode = 'Merge'; rows = $rows.Count } | ConvertTo-Json }
    exit 0
}

$reports = New-Object System.Collections.Generic.List[object]

foreach ($rp in $repos) {
    $root = if ([System.IO.Path]::IsPathRooted($rp)) { [System.IO.Path]::GetFullPath($rp).TrimEnd('\') } else { [System.IO.Path]::GetFullPath((Join-Path $ws $rp)).TrimEnd('\') }
    if (-not (Test-Path -LiteralPath (Join-Path $root '.git'))) {
        Write-Output ("[WARN] not a git repo, skipped: {0}" -f $root)
        continue
    }
    $shortName = Get-RelTo -Root $ws -Path $root
    $slug = ($shortName -replace '[/\\]', '__')

    # --- 文件清单：已入库 + 未入库但未被忽略 ---
    # 为什么要带上「未入库」：新增的保护文件（.gitlab/CODEOWNERS、tools/index/verify_index.ps1）
    # 在入库前就该出现在清单里 —— 索引先写好、提交后 CI 才不会报「索引缺行」。
    # 提交之后 --others 为空，集合与纯 ls-files 完全一致。
    $tracked = @()
    $raw = & git -C $root ls-files -z
    foreach ($chunk in ($raw -join '' -split "`0")) {
        if ($chunk) { $tracked += ($chunk -replace '\\', '/') }
    }
    $untracked = @()
    $rawU = & git -C $root ls-files -z --others --exclude-standard
    foreach ($chunk in ($rawU -join '' -split "`0")) {
        if ($chunk) { $untracked += ($chunk -replace '\\', '/') }
    }
    $files = @(@($tracked + $untracked) | Where-Object { -not (Test-Excluded -RelPath $_) } | Sort-Object -Unique)

    # --- 指纹 ---
    # 用大小写敏感字典：有的仓同时存在 README.md 和 ReadME.md，
    # 大小写不敏感的字典会静默吞掉一个（Add-Member 直接报同名冲突）。
    $facts = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($rel in $files) {
        $abs = Join-Path $root ($rel -replace '/', '\')
        $f = Get-FileFacts -Path $abs
        $facts[$rel] = @{ lines = $f.lines; hash = $f.hash }
    }

    # --- Parts：把清单切成 N 份，交给 agent 分批读（每行 "路径\t行数"）---
    if ($Mode -eq 'Parts') {
        $partDir = Join-Path $ws 'shared\file_index_parts'
        if (-not (Test-Path -LiteralPath $partDir)) { New-Item -ItemType Directory -Path $partDir -Force | Out-Null }
        # 按目录分组：目录级索引的产出单位就是「一个目录一份 _INDEX.md」
        $groups = [ordered]@{}
        foreach ($rel in $files) {
            $d = Split-Path -Parent $rel
            if ([string]::IsNullOrEmpty($d)) { $d = '(root)' } else { $d = $d -replace '\\', '/' }
            if (-not $groups.Contains($d)) { $groups[$d] = [System.Collections.Generic.List[string]]::new() }
            $groups[$d].Add($rel)
        }
        $dirs = @($groups.Keys)
        $per = [Math]::Ceiling($dirs.Count / [double]$Parts)
        for ($i = 0; $i -lt $Parts; $i++) {
            $sliceDirs = @($dirs | Select-Object -Skip ($i * $per) -First $per)
            if ($sliceDirs.Count -eq 0) { continue }
            $body = [System.Collections.Generic.List[string]]::new()
            foreach ($d in $sliceDirs) {
                $body.Add('## DIR ' + $d)
                foreach ($rel in $groups[$d]) {
                    $body.Add((Split-Path -Leaf $rel) + [char]9 + $facts[$rel].lines)
                }
            }
            $out = Join-Path $partDir ("{0}.d{1}.txt" -f $slug, ($i + 1))
            Write-Utf8Lf -Path $out -Text (($body -join [char]10) + [char]10)
            Write-Output ("[OK] {0}: dir-batch {1}/{2} -> {3} dir(s) ({4})" -f $shortName, ($i + 1), $Parts, $sliceDirs.Count, (Get-RelTo -Root $ws -Path $out))
        }
        continue
    }

    # --- 与上次扫描对比 ---
    $snapPath = Join-Path $scanDir ($slug + '.json')
    $prev = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    if (Test-Path -LiteralPath $snapPath) {
        try {
            $rawPrev = Get-Content -LiteralPath $snapPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in @($rawPrev)) { $prev[$p.path] = $p }
        } catch { $prev = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal) }
    }

    $added = @()
    $removed = @()
    $changed = @()
    foreach ($rel in $files) {
        if (-not $prev.ContainsKey($rel)) { $added += $rel; continue }
        if ($prev[$rel].hash -ne $facts[$rel].hash) { $changed += $rel }
    }
    foreach ($rel in $prev.Keys) {
        if (-not $facts.ContainsKey($rel)) { $removed += $rel }
    }

    # --- 写快照（Scan / Diff 模式都写；Skeleton / Parts 不写）---
    # 用**数组**而不是对象：有的仓同时存在 README.md 和 ReadME.md，
    # 当成对象属性会撞名（Add-Member 直接报错）。
    if ($Mode -eq 'Scan' -or $Mode -eq 'Diff') {
        $list = @()
        foreach ($rel in $files) {
            $list += [pscustomobject]@{ path = $rel; lines = $facts[$rel].lines; hash = $facts[$rel].hash }
        }
        Write-Utf8Lf -Path $snapPath -Text ($list | ConvertTo-Json -Depth 4)
    }

    # --- 输出 ---
    if ($Mode -eq 'Skeleton') {
        Write-Output ("## $shortName")
        Write-Output ''
        Write-Output '| 文件 | 作用 | 行数 |'
        Write-Output '|---|---|---|'
        foreach ($rel in $files) {
            Write-Output (('| `{0}` |  | {1} |' -f $rel, $facts[$rel].lines))
        }
        Write-Output ''
        continue
    }

    if ($Mode -eq 'Diff') {
        Write-Output ("=== {0}：入库且未排除的文件 {1} 个" -f $shortName, $files.Count)
        if ($added.Count) {
            Write-Output ("  新增 {0} 个（索引里可能还没有）：" -f $added.Count)
            $added | Select-Object -First 30 | ForEach-Object { Write-Output ("    + " + $_) }
            if ($added.Count -gt 30) { Write-Output ("    ... 其余 " + ($added.Count - 30) + " 个") }
        }
        if ($removed.Count) {
            Write-Output ("  删除 {0} 个（索引里可能还留着）：" -f $removed.Count)
            $removed | Select-Object -First 30 | ForEach-Object { Write-Output ("    - " + $_) }
            if ($removed.Count -gt 30) { Write-Output ("    ... 其余 " + ($removed.Count - 30) + " 个") }
        }
        if ($changed.Count) {
            Write-Output ("  内容变更 {0} 个（描述可能过时，agent 要复核）：" -f $changed.Count)
            $changed | Select-Object -First 30 | ForEach-Object { Write-Output ("    ~ " + $_) }
            if ($changed.Count -gt 30) { Write-Output ("    ... 其余 " + ($changed.Count - 30) + " 个") }
        }
        if (($added.Count + $removed.Count + $changed.Count) -eq 0) {
            Write-Output '  无缺口 —— 索引与代码一致。'
        }
        Write-Output ''
    } else {
        Write-Output ("[OK] scanned {0}: {1} file(s) -> {2}" -f $shortName, $files.Count, (Get-RelTo -Root $ws -Path $snapPath))
    }

    $reports.Add([pscustomobject]@{
            repo = $shortName
            files = $files.Count
            added = $added.Count
            removed = $removed.Count
            changed = $changed.Count
            snapshot = (Get-RelTo -Root $ws -Path $snapPath)
        })
}

if ($Json) {
    [ordered]@{ mode = $Mode; repos = @($reports) } | ConvertTo-Json -Depth 5
}
exit 0

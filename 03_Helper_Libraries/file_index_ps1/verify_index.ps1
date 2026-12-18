<#
.SYNOPSIS
    校验目录级文件索引（_INDEX.md）是否与代码一致。**只读，绝不写索引正文。**

.DESCRIPTION
    给 CI 用的机器判定检查。每次改动索引或代码后跑一遍，退出码非 0 即为不合格。

    检查项（全部可机器判定，不含语义判断）：
      1. 覆盖：每个受版本管理的文件（已入库 + 未入库但未被忽略）都有一行索引；索引里没有多余行
      2. 行数：索引里的行数与源文件实际行数一致
      3. 格式：每行 3 个单元格（split 后 5 段）、描述非空、无本机绝对路径
      4. 粒度：行数 > 300 的文件必须带第二行内部要点（<br>），<= 300 的不得带
      5. 上级导航：「上级导航」指向的 _INDEX.md 必须真实存在

    语义正确性（描述写得对不对）不在本脚本判定范围内 —— 那靠 CODEOWNERS + review。

    排除规则必须与 file_index.ps1 的 Test-Excluded 保持一致；
    不一致时表现为「覆盖」检查大面积失败。

.PARAMETER RepoRoot
    工程根目录。默认当前目录。

.PARAMETER Quiet
    只输出结论，不打印逐条问题。

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File verify_index.ps1 -RepoRoot <工程根>

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File verify_index.ps1 -RepoRoot <工程根> -Quiet

    CI 里这样用（退出码 0 = 通过，1 = 不通过）：
    pwsh -NoProfile -ExecutionPolicy Bypass -File tools/file_index/verify_index.ps1
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = '.',
    [switch]$Quiet,
    [switch]$SkipIfNoIndex
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$root = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $root '.git'))) {
    Write-Output ("[FAIL] 不是 git 仓库: {0}" -f $root)
    exit 1
}

# ---- 排除规则（与 file_index.ps1 的 Test-Excluded 保持一致）----
$ExcludeDirSegments = @(
    '.git', '.metadata', '.vscode', '.scripts', '.agents', '.tmp_style_doc',
    'Obj', 'Exe', 'List', 'BrowseInfo', 'OUTPUT', 'output',
    'build_logs', 'flash_logs', 'logs', 'node_modules', '__pycache__'
)
$ExcludePathParts = @('/EWARM/FLASH/', '/build/', '/Build/', '/node_modules/')
$ExcludeNamePatterns = @('*_backup', '*_bak', '*-backup', '*.backup')

function Test-Excluded {
    param([string]$RelPath)
    foreach ($seg in ($RelPath -split '/')) {
        if ($ExcludeDirSegments -contains $seg) { return $true }
        foreach ($pat in $ExcludeNamePatterns) {
            if ($seg -like $pat) { return $true }
        }
        if ($seg -eq '_INDEX.md') { return $true }
    }
    foreach ($part in $ExcludePathParts) {
        if ($RelPath.Contains($part)) { return $true }
    }
    return $false
}

function Get-LineCount {
    param([string]$Path)
    $n = 0
    try {
        $fs = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $sr = New-Object System.IO.StreamReader($fs)
            try { while ($null -ne $sr.ReadLine()) { $n++ } } finally { $sr.Dispose() }
        } finally { $fs.Dispose() }
    } catch { return 0 }
    return $n
}

$issues = [System.Collections.Generic.List[string]]::new()

# ---- 期望：受版本管理的文件（已入库 + 未入库但未被忽略），且未被排除 ----
# 为什么把「未入库但未被忽略」也算进来：
#   新增的保护文件（.gitlab/CODEOWNERS、tools/index/verify_index.ps1）在入库前就该有索引行，
#   否则要到提交那一刻才暴露「索引缺行」，CI 直接红。纳入之后提交前本地就能查出来，
#   提交后 CI 里 --others 为空，集合与纯 ls-files 完全一致，行为不变。
$expected = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
$tracked = @()
foreach ($rel in @(& git -C $root ls-files)) {
    if ($rel) { $tracked += ($rel -replace '\\', '/') }
}
$untracked = @()
foreach ($rel in @(& git -C $root ls-files --others --exclude-standard)) {
    if ($rel) { $untracked += ($rel -replace '\\', '/') }
}
$trackedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($t in $tracked) { [void]$trackedSet.Add($t) }
foreach ($norm in @(@($tracked + $untracked) | Sort-Object -Unique)) {
    if (Test-Excluded -RelPath $norm) { continue }
    $expected[$norm] = @{
        lines   = (Get-LineCount -Path (Join-Path $root ($norm -replace '/', '\')))
        tracked = $trackedSet.Contains($norm)
    }
}

# ---- 实际：各目录的 _INDEX.md ----
$got = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
$idxFiles = @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter '_INDEX.md' |
    Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
if ($idxFiles.Count -eq 0) {
    if ($SkipIfNoIndex) {
        Write-Output '[SKIP] 本仓还没有目录级索引（_INDEX.md），跳过校验'
        exit 0
    }
    Write-Output '[FAIL] 本仓没有任何 _INDEX.md'
    exit 1
}
$rowCount = 0
foreach ($f in $idxFiles) {
    $dir = (Split-Path -Parent $f.FullName).Substring($root.Length).TrimStart('\') -replace '\\', '/'
    $li = 0
    foreach ($line in @(Get-Content -LiteralPath $f.FullName -Encoding UTF8)) {
        $li++
        if ($line -match '^>\s*上级导航：`([^`]+)`') {
            $nav = $matches[1]
            if ($nav -notmatch '^（') {
                $navPath = Join-Path $root (($nav -replace '/', '\'))
                if (-not (Test-Path -LiteralPath $navPath)) {
                    $issues.Add(("{0} L{1}: 上级导航指向不存在的文件 {2}" -f $f.FullName, $li, $nav))
                }
            }
            continue
        }
        if (-not $line.StartsWith('|')) { continue }
        if ($line -notmatch '^\|\s*`([^`]+)`\s*\|') { continue }
        $name = $matches[1]
        $seg = $line -split '\|'
        if ($seg.Count -ne 5) {
            $issues.Add(("{0} L{1}: 表格列数异常({2})，描述里可能含竖线" -f $f.FullName, $li, $seg.Count))
            continue
        }
        $ln = $seg[3].Trim()
        $desc = $seg[2].Trim()
        if ($ln -notmatch '^\d+$') {
            $issues.Add(("{0} L{1}: 行数段不是数字({2})" -f $f.FullName, $li, $ln))
            continue
        }
        if ([string]::IsNullOrWhiteSpace($desc)) {
            $issues.Add(("{0} L{1}: 描述为空" -f $f.FullName, $li))
        }
        if ($line -match '[A-Za-z]:\\') {
            $issues.Add(("{0} L{1}: 含本机绝对路径" -f $f.FullName, $li))
        }
        $full = if ($dir) { "$dir/$name" } else { $name }
        if ($got.ContainsKey($full)) {
            $issues.Add(("重复行: {0}" -f $full))
            continue
        }
        $got[$full] = @{ lines = [int]$ln; desc = $desc }
        $rowCount++
    }
}

# ---- 比对 ----
foreach ($k in $expected.Keys) {
    if (-not $got.ContainsKey($k)) {
        $tail = ''
        if (-not $expected[$k].tracked) { $tail = '（该文件尚未入库）' }
        $issues.Add(("索引缺这一行{0}: {1}" -f $tail, $k)); continue
    }
    $want = [int]$expected[$k].lines
    $have = [int]$got[$k].lines
    if ($want -ne $have) { $issues.Add(("行数不符: {0}（源文件 {1} 行，索引写 {2} 行）" -f $k, $want, $have)) }
    $hasBr = $got[$k].desc.Contains('<br>')
    if ($want -gt 300 -and -not $hasBr) { $issues.Add(("粒度: {0}（{1} 行）应补第二行内部要点" -f $k, $want)) }
    if ($want -le 300 -and $hasBr) { $issues.Add(("粒度: {0}（{1} 行）不应有第二行" -f $k, $want)) }
}
foreach ($k in $got.Keys) {
    if (-not $expected.ContainsKey($k)) { $issues.Add(("索引里有多余的行: {0}" -f $k)) }
}

if (-not $Quiet) {
    Write-Output ("索引文件={0}  索引行={1}  应索引文件={2}" -f $idxFiles.Count, $rowCount, $expected.Count)
    Write-Output ("问题数={0}" -f $issues.Count)
    foreach ($i in $issues) { Write-Output ("  - {0}" -f $i) }
}
if ($issues.Count -gt 0) {
    if ($Quiet) { Write-Output ("[FAIL] 索引校验不通过：{0} 个问题" -f $issues.Count) }
    exit 1
}
Write-Output ("[OK] 索引校验通过（{0} 个文件 / {1} 行）" -f $expected.Count, $rowCount)
exit 0
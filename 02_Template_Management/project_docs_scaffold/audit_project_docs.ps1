<#
.SYNOPSIS
    新工程接入后的入库自查（工作区总纲 §9「快速自查」的可执行版本）。

.DESCRIPTION
    跑四条检查并输出结果：
      1) 入库文件里的本机绝对路径（宽口径，覆盖所有已跟踪的文本文件，不只是 md）
      2) 入库 md 里的工程外相对路径（跨仓引用应该写成占位 + 归属说明）
      3) 入库 md 里的相对链接死链
      4) 聚合脚本幂等（跑两次，输出字节一致）

    判据只有一条：**这个路径在别人的设备上能解析吗？不能 → 不许写。**

    只读：不改任何文件。聚合脚本那一跑是幂等的（只写派生视图，不动真源）。

.PARAMETER ProjectRoot
    要自查的工程根（git 仓库根）。

.PARAMETER WorkspaceRoot
    工作区根（做第 4 条幂等检查时需要）。不给就跳过第 4 条。

.PARAMETER ScriptRepoRoot
    脚本仓路径。默认按 <工作区根>\scripts\Automated_Script_Summary 找。

.PARAMETER Json
    以 JSON 输出（给 MCP 薄壳解析）。

.EXAMPLE
    pwsh -NoProfile -File audit_project_docs.ps1 -ProjectRoot D:\...\GD32A511_DEMO_PJ -Json
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ProjectRoot,
    [string]$WorkspaceRoot = '',
    [string]$ScriptRepoRoot = '',
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

# 宽口径绝对路径：Windows 盘符 + 斜杠/反斜杠。
# 盘符必须**大写**且**前面不是单词字符**——否则正则/脚本里的
#   'Verify:\s*([0-9.]+s)'  → "y:\s"
#   '(?s)<!-- FILL:MODEL'  → "s://"
#   'ASPath:/Adc/...'      → "h:/"
# 这类都会被误判成盘符路径。
$AbsolutePattern = '(?<![A-Za-z0-9_])[A-Z]:[\\/]'
# 排除这些行（它们不是"指向本机某个文件"的路径）：
#   xmlns/schemaLocation/AUTOSAR_00046 : XML 命名空间与 schema
#   ASPath:/ 与 XPath:/                 : AUTOSAR / Tresos 的**模型内路径**，不是文件系统路径
#   例:/例如/示例/Example                : 文档里的示例路径（标准安装位置之类），不是本机路径
#   https?://                            : URL
$AbsoluteExclude = 'xmlns|schemaLocation|AUTOSAR_00046|ASPath:|XPath:|例[:：]|例如|示例|Example|https?://|绝对路径'
# 窄口径"工程外相对路径"：跨仓引用、派生目录、向上跳出工程
$ExternalPattern = 'scripts\\Automated_Script_Summary|shared[\\/]chips|\.\.[\\/]\.\.[\\/]|\.\./\.\./'
# 但下面这些标记说明"这一行已经带归属说明了"，属于工作区总纲 §3.1 允许的合法写法，不算问题：
#   占位 + 归属说明 / 派生视图声明 / 仓库名 + 仓内路径
$LegalMarker = '只在本机|不随本仓库分发|不入库|本机生成物|本机维护|生成物|派生视图|以该仓为基准|脚本仓|CC-GIT-MAX/Automated_Script|例[:：]|例如|示例|<工作区根>|<工程根>|<脚本仓路径>|<芯片>|<本机路径>'

function Get-TrackedFiles {
    param([string]$Root)
    # --cached = 已跟踪的文件；--others --exclude-standard = 未跟踪但没被 .gitignore 忽略的。
    # 两者合起来 = "这个仓将要入库的文件"：**新工程还没 commit 时也有内容可查**
    # （刚接入、只 git init 过的工程，git ls-files 是空的）。
    $files = @(& git -C $Root ls-files --cached --others --exclude-standard 2>$null)
    if ($LASTEXITCODE -ne 0) { return @() }
    return @($files | Where-Object { $_ -ne '' })
}

function Test-IsBinary {
    param([string]$Path)
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        if ($bytes.Length -gt 2MB) { return $true }
        $n = [Math]::Min($bytes.Length, 4096)
        for ($i = 0; $i -lt $n; $i++) {
            if ($bytes[$i] -eq 0) { return $true }
        }
        return $false
    } catch { return $true }
}

# 采集 shared\ 下所有派生视图文件的哈希（路径相对 shared\）。
# 分组之后视图不止一颗芯片，所以不能只盯 GD32A511。
function Get-ViewHashes {
    param([string]$SharedRoot)
    $map = @{}
    if (-not (Test-Path -LiteralPath $SharedRoot)) { return $map }
    $files = @(Get-ChildItem -LiteralPath $SharedRoot -Recurse -File -Filter 'KNOWN_ISSUES*.md' -ErrorAction SilentlyContinue)
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($SharedRoot.Length).TrimStart('\')
        $map[$rel] = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
    }
    return $map
}

function Compare-ViewHashes {
    param([hashtable]$A, [hashtable]$B)
    if ($A.Count -ne $B.Count) { return $false }
    foreach ($k in $A.Keys) {
        if (-not $B.ContainsKey($k)) { return $false }
        if ($A[$k] -ne $B[$k]) { return $false }
    }
    return $true
}

$result = [ordered]@{
    success        = $false
    project_root   = ''
    is_git_repo    = $false
    absolute_paths = @()
    external_paths = @()
    dead_links     = @()
    idempotent     = $null
    views          = @()
    aggregate_output = ''
    summary        = ''
}

try {
    $root = [System.IO.Path]::GetFullPath($ProjectRoot).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        throw "project root not found: $root"
    }
    $result.project_root = $root

    $tracked = Get-TrackedFiles $root
    & git -C $root rev-parse --is-inside-work-tree 2>$null | Out-Null
    $result.is_git_repo = ($LASTEXITCODE -eq 0)
    if (-not $result.is_git_repo) {
        throw "not a git repository: $root"
    }
    if ($tracked.Count -eq 0) {
        $result.warnings += 'nothing to check yet: the repository has no tracked files and no untracked files that are not ignored'
    }

    # 1) 绝对路径（所有已跟踪的文本文件）
    foreach ($rel in $tracked) {
        $full = Join-Path $root $rel
        if (-not (Test-Path -LiteralPath $full)) { continue }
        if (Test-IsBinary $full) { continue }
        $lines = @(Get-Content -LiteralPath $full -Encoding UTF8 -ErrorAction SilentlyContinue)
        $ln = 0
        foreach ($line in $lines) {
            $ln++
            if ($line -notmatch $AbsolutePattern) { continue }
            if ($line -match $AbsoluteExclude) { continue }
            $result.absolute_paths += [ordered]@{ file = $rel; line = $ln; text = $line.Trim() }
        }
    }

    # 2) 工程外相对路径 + 3) 死链（只针对 md）
    $mdFiles = @($tracked | Where-Object { $_ -match '\.md$' })
    foreach ($rel in $mdFiles) {
        $full = Join-Path $root $rel
        if (-not (Test-Path -LiteralPath $full)) { continue }
        $text = Get-Content -LiteralPath $full -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        if (-not $text) { continue }
        $lines = $text -split "`n"
        $ln = 0
        foreach ($line in $lines) {
            $ln++
            if ($line -match $ExternalPattern) {
                # 已经写了归属说明的合法写法（占位 + 归属说明 / 派生视图声明）不算问题
                if ($line -match $LegalMarker) { continue }
                $result.external_paths += [ordered]@{ file = $rel; line = $ln; text = $line.Trim() }
            }
        }
        $dir = Split-Path $full -Parent
        foreach ($m in [regex]::Matches($text, '\]\(([^)#][^)]*)\)')) {
            $target = $m.Groups[1].Value
            if ($target -match '^[a-z]+://') { continue }
            if ($target -match '^<') { continue }
            $probe = Join-Path $dir ($target -replace '/', '\')
            if (-not (Test-Path -LiteralPath $probe)) {
                $result.dead_links += [ordered]@{ file = $rel; target = $target }
            }
        }
    }

    # 4) 聚合脚本幂等
    # 必须覆盖**所有**派生视图（每颗芯片 + 未归类），不能只查 GD32A511：
    # 分组之后视图不止一个，只查一个的话"其它视图没幂等"会被漏过去。
    if ($WorkspaceRoot) {
        $ws = [System.IO.Path]::GetFullPath($WorkspaceRoot).TrimEnd('\')
        $repo = $ScriptRepoRoot
        if (-not $repo) { $repo = Join-Path (Join-Path $ws 'scripts') 'Automated_Script_Summary' }
        $agg = Join-Path $repo '03_Helper_Libraries\aggregate_known_issues_ps1\aggregate_known_issues.ps1'
        $sharedRoot = Join-Path $ws 'shared'
        if ((Test-Path -LiteralPath $agg) -and (Test-Path -LiteralPath $sharedRoot)) {
            $before = Get-ViewHashes $sharedRoot
            $out = & pwsh -NoProfile -ExecutionPolicy Bypass -File $agg -Quiet 2>&1 | Out-String
            $after = Get-ViewHashes $sharedRoot
            # 两轮都跑，才能区分"第一次生成新视图"和"真的不幂等"
            $out2 = & pwsh -NoProfile -ExecutionPolicy Bypass -File $agg -Quiet 2>&1 | Out-String
            $after2 = Get-ViewHashes $sharedRoot
            $result.idempotent = (Compare-ViewHashes $after $after2)
            $result.aggregate_output = ($out.Trim() + "`n" + $out2.Trim())
            $result.views = @($after2.Keys | Sort-Object)
        }
    }

    $n = $result.absolute_paths.Count + $result.external_paths.Count + $result.dead_links.Count
    if ($result.idempotent -eq $false) { $n++ }
    $result.summary = if ($n -eq 0) {
        '[OK] 入库自查通过：绝对路径 0、工程外路径 0、死链 0、聚合幂等'
    } else {
        "[FAIL] 入库自查发现 $n 处问题：绝对路径 $($result.absolute_paths.Count)、工程外路径 $($result.external_paths.Count)、死链 $($result.dead_links.Count)、幂等 $($result.idempotent)"
    }
    $result.success = ($n -eq 0)
} catch {
    $result.success = $false
    $result.error = @{ message = $_.Exception.Message }
    $result.summary = "[FAIL] $($_.Exception.Message)"
}

if ($Json) {
    $result | ConvertTo-Json -Depth 8
} else {
    Write-Host ''
    Write-Host ("[{0}] {1}" -f $(if ($result.success) { 'OK' } else { 'FAIL' }), $result.summary)
    Write-Host ("     工程根   : {0}" -f $result.project_root)
    foreach ($x in $result.absolute_paths) { Write-Host ("     [绝对路径] {0}:{1}  {2}" -f $x.file, $x.line, $x.text) }
    foreach ($x in $result.external_paths) { Write-Host ("     [工程外路径] {0}:{1}  {2}" -f $x.file, $x.line, $x.text) }
    foreach ($x in $result.dead_links) { Write-Host ("     [死链] {0} -> {1}" -f $x.file, $x.target) }
    if ($null -ne $result.idempotent) { Write-Host ("     聚合幂等 : {0}" -f $result.idempotent) }
    if ($result.views) { Write-Host ("     派生视图 : {0}" -f ($result.views -join ', ')) }
    Write-Host ''
}

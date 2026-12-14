<#
.SYNOPSIS
    把 IAR 的"调试会话状态"文件从 git 索引里移出去，让"打开工程 / 打开调试窗口"不再让暂存区反复变化。

.DESCRIPTION
    IAR 打开工程时会重写 <工程>\EWARM\settings\ 下的调试会话文件；打开 Call Stack /
    Registers / Live Watch / Locals 等调试窗口时，还会重写 *.dbgdt（窗口布局）。
    这些文件里写的是**每个人自己的机器信息**（IAR 安装路径、源码浏览路径、窗口布局），
    却被 git 跟踪着 → 每次开工程，暂存区就多出几条"变化"；每次拉代码，又会把本地
    调试配置覆盖回仓库里的版本，逼你重新配置一遍。

    本脚本做三件事（-Mode 决定做哪些）：

      Report  只报告：哪些文件属于"调试会话状态"、现在还跟踪着吗、忽略规则够不够。
      Apply   备份 → 补 .gitignore 规则 → git rm --cached（文件留在磁盘上，只是不再跟踪）。
      Local   不动文件内容，只用 git update-index --skip-worktree 把本地改动对 git 藏起来。
               用于别人的仓：改不了仓库，就在自己机器上让它别烦人。

    本脚本**不执行 commit**，改动全部留在 working tree / index，由人自己审。

    已验证的事实（本机实测，别再重复踩）：
      * git rm --cached 之后，本地那份文件**不会被后续 git pull 删掉**（含远端删除该文件的
        情况）；但未提交前 pull 会把暂存的"删除"当成待合并内容 → 提交后再 pull 最稳。
      * core.autocrlf=true / false / 加 .gitattributes 都**治不了**这个噪音；
        只有让文件脱离索引才是可靠解法。

.PARAMETER RepoPath
    工程目录或 git 仓目录。脚本向上找含 .git 的那一级作为仓根。

.PARAMETER Mode
    Report（默认，只看不改） / Apply（移出跟踪 + 补忽略规则） / Local（只在本地藏起来）。

.PARAMETER NoBackup
    Apply 模式下不备份被移出跟踪的文件。默认会备份到 <gitdir>\iar_debug_backup\<时间戳>\。

.PARAMETER Json
    以 JSON 输出结果（给 MCP 薄壳 / 脚本解析用）。

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File iar_debug_state.ps1 `
        -RepoPath D:\working_file\WorkSpace\Project\XTD\Z211\mcu

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File iar_debug_state.ps1 `
        -RepoPath D:\working_file\WorkSpace\Project\XTD\Z211\mcu -Mode Apply
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$RepoPath,
    [ValidateSet('Report', 'Apply', 'Local')][string]$Mode = 'Report',
    [switch]$NoBackup,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# 判定表：哪些扩展名算"IAR 调试会话状态"（per-developer，不该进版本库）
# ---------------------------------------------------------------------------
$PerDeveloperPatterns = @(
    @{ Pattern = '*.dbgdt';         Desc = '调试窗口布局（Call Stack / Registers / Live Watch / Locals）' }
    @{ Pattern = '*.dnx';           Desc = '调试器高级设置（含本机 IAR 安装路径）' }
    @{ Pattern = '*.wsdt';          Desc = '工作区设置（含本机源码浏览路径）' }
    @{ Pattern = '*.crun';          Desc = 'C-SPY 运行 / 日志过滤设置' }
    @{ Pattern = '*.reggroups';     Desc = '寄存器组（Registers 窗口内容）' }
    @{ Pattern = '*.cspy.bat';      Desc = 'cspy 启动脚本（含本机 IAR 安装路径）' }
    @{ Pattern = '*.cspy.ps1';      Desc = 'cspy 启动脚本（含本机 IAR 安装路径）' }
    @{ Pattern = '*.jlink';         Desc = 'J-Link 配置（IAR 按本机重写）' }
    @{ Pattern = '*.xcl';           Desc = 'cspy 驱动 / 链接配置（含本机路径）' }
)

# 工程设置本体 —— 必须继续入库，不在判定表里：
#   *.ewp（各配置的编译 / 链接 / 预处理 options）、*.ewd（调试器设置）、
#   *.ewt / *.eww（工作区）、*.dep、*.icf（链接 / flash loader 脚本）

$IgnoreBlockMarker = '# ---- IAR 调试会话状态（per-developer，不入版本库）----'

$IgnoreBlockText = @'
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

function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    if ($Json) { return }
    $prefix = switch ($Level) {
        'WARN' { '[WARN] ' }
        'ERROR' { '[ERROR] ' }
        'OK' { '[OK] ' }
        default { '[INFO] ' }
    }
    Write-Output ($prefix + $Message)
}

# 把 gitignore 风格的通配符转成正则。
#   含 '/' 的模式按仓根锚定；不含 '/' 的模式匹配任意层级（与 git 行为一致）。
#   '**/' 匹配 0 个或多个目录层级。
function ConvertTo-FileRegex {
    param([string]$Pattern)
    $sb = New-Object System.Text.StringBuilder
    $i = 0
    while ($i -lt $Pattern.Length) {
        $c = $Pattern[$i]
        if ($c -eq '*') {
            if (($i + 1) -lt $Pattern.Length -and $Pattern[$i + 1] -eq '*') {
                if (($i + 2) -lt $Pattern.Length -and $Pattern[$i + 2] -eq '/') {
                    [void]$sb.Append('(?:.*/)?')
                    $i += 3
                } else {
                    [void]$sb.Append('.*')
                    $i += 2
                }
                continue
            }
            [void]$sb.Append('[^/]*')
            $i++
            continue
        }
        if ($c -eq '?') {
            [void]$sb.Append('[^/]')
            $i++
            continue
        }
        [void]$sb.Append([System.Text.RegularExpressions.Regex]::Escape([string]$c))
        $i++
    }
    $core = $sb.ToString()
    if ($Pattern.Contains('/')) { return '^' + $core + '$' }
    return '(?:^|.*/)' + $core + '$'
}

function Resolve-GitRoot {
    param([string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    while ($full) {
        if (Test-Path -LiteralPath (Join-Path $full '.git')) {
            return $full.TrimEnd('\')
        }
        $parent = [System.IO.Path]::GetDirectoryName($full)
        if ([string]::IsNullOrEmpty($parent) -or $parent -eq $full) { break }
        $full = $parent
    }
    return $null
}

function Get-TrackedFiles {
    param([string]$Root)
    $raw = & git -C $Root ls-files -z 2>$null
    if ($LASTEXITCODE -ne 0) { return @() }
    $text = ($raw | Out-String)
    $parts = $text -split "`0"
    return @($parts | Where-Object { $_ -and $_.Trim().Length -gt 0 } | ForEach-Object { $_.Trim() })
}

function Test-GitIgnored {
    param([string]$Root, [string]$RelPath)
    $probe = $RelPath -replace '\\', '/'
    & git -C $Root check-ignore -q --no-index -- $probe 2>$null
    return ($LASTEXITCODE -eq 0)
}

function Get-IgnoreRuleFor {
    param([string]$Root, [string]$RelPath)
    $probe = $RelPath -replace '\\', '/'
    $out = & git -C $Root check-ignore -v --no-index -- $probe 2>$null
    if ($LASTEXITCODE -eq 0) { return (($out | Out-String).Trim()) }
    return $null
}

# 判断 .gitignore 用什么编码：能严格按 UTF-8 解就用 UTF-8，否则试 GBK。
# 追加时必须沿用同一编码，否则中文注释会变成乱码。
function Get-GitignoreEncoding {
    param([string]$Path)
    $utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
    try {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        [void]$utf8Strict.GetString($bytes)
        return 'utf-8'
    } catch {
        # 不是合法 UTF-8
    }
    try {
        $gbk = [System.Text.Encoding]::GetEncoding(936, [System.Text.EncoderFallback]::ExceptionFallback,
            [System.Text.DecoderFallback]::ExceptionFallback)
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        [void]$gbk.GetString($bytes)
        return 'gbk'
    } catch {
        return 'utf-8'
    }
}

function Add-GitignoreBlock {
    param([string]$Root, [string]$Text, [string]$Encoding)
    $path = Join-Path $Root '.gitignore'
    $bytes = [System.IO.File]::ReadAllBytes($path)
    $prefix = @()
    if ($bytes.Length -gt 0) {
        $last = $bytes[$bytes.Length - 1]
        if ($last -eq 10) { $prefix = @() } else { $prefix = @(10) }   # 10 = LF
    }
    $enc = if ($Encoding -eq 'gbk') {
        [System.Text.Encoding]::GetEncoding(936)
    } else {
        New-Object System.Text.UTF8Encoding($false)
    }
    $block = ($Text -replace "`r`n", "`n")
    $add = $enc.GetBytes($block)
    if ($prefix.Count -gt 0) { $add = @($prefix + $add) }
    $new = New-Object byte[] ($bytes.Length + $add.Length)
    [Array]::Copy($bytes, 0, $new, 0, $bytes.Length)
    [Array]::Copy($add, 0, $new, $bytes.Length, $add.Length)
    [System.IO.File]::WriteAllBytes($path, $new)
    return $add.Length
}

function Backup-Files {
    param([string]$Root, [string[]]$RelPaths)
    $gitDir = (& git -C $Root rev-parse --git-dir 2>$null | Out-String).Trim()
    if (-not $gitDir) { return $null }
    if (-not [System.IO.Path]::IsPathRooted($gitDir)) { $gitDir = Join-Path $Root $gitDir }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $dest = Join-Path (Join-Path $gitDir 'iar_debug_backup') $stamp
    foreach ($rel in $RelPaths) {
        $src = Join-Path $Root ($rel -replace '/', '\')
        if (-not (Test-Path -LiteralPath $src)) { continue }
        $target = Join-Path $dest ($rel -replace '/', '\')
        $dir = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $src -Destination $target -Force
    }
    return $dest
}

# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------
$root = Resolve-GitRoot -Path $RepoPath
if (-not $root) {
    Write-Log ("not a git repository (no .git found upwards from: {0})" -f $RepoPath) 'ERROR'
    exit 2
}

$tracked = Get-TrackedFiles -Root $root
$regexes = @()
foreach ($p in $PerDeveloperPatterns) {
    $regexes += [pscustomobject]@{ Pattern = $p.Pattern; Desc = $p.Desc; Regex = (ConvertTo-FileRegex $p.Pattern) }
}

$matched = @()
foreach ($f in $tracked) {
    $norm = $f -replace '\\', '/'
    foreach ($r in $regexes) {
        if ($norm -match $r.Regex) {
            $matched += [pscustomobject]@{
                Path = $norm
                Pattern = $r.Pattern
                Desc = $r.Desc
                Ignored = (Test-GitIgnored -Root $root -RelPath $norm)
            }
            break
        }
    }
}

$notIgnored = @($matched | Where-Object { -not $_.Ignored })

# 忽略规则够不够，用"探针路径"判断：造一个还不存在的文件路径丢给 git check-ignore，
# 看它会不会被忽略掉。只看已跟踪文件是不够的 —— 那些文件可能早就移出索引了，
# 但忽略规则仍然缺着（IAR 重新生成的新文件照样会冒成未跟踪文件）。
$probes = @()
foreach ($p in $PerDeveloperPatterns) {
    $ext = $p.Pattern -replace '^\*', ''
    $probe = 'EWARM/settings/__iar_probe__' + $ext
    $probes += [pscustomobject]@{
        Pattern = $p.Pattern
        Probe = $probe
        Ignored = (Test-GitIgnored -Root $root -RelPath $probe)
    }
}
$uncoveredProbes = @($probes | Where-Object { -not $_.Ignored })
$needBlock = ($uncoveredProbes.Count -gt 0)

Write-Log ("repo       : {0}" -f $root)
Write-Log ("mode       : {0}" -f $Mode)
Write-Log ("tracked    : {0} file(s)" -f $tracked.Count)
Write-Log ("IAR debug-state tracked: {0} file(s)，其中 {1} 个还没有被忽略规则覆盖" -f $matched.Count, $notIgnored.Count)
Write-Log ("忽略规则探针: {0} 种类型，{1} 种还没被覆盖" -f $probes.Count, $uncoveredProbes.Count)

foreach ($m in $matched) {
    $flag = if ($m.Ignored) { 'ignored ' } else { 'TRACKED!' }
    Write-Log ("  [{0}] {1}   <- {2}" -f $flag, $m.Path, $m.Desc)
}
if ($matched.Count -eq 0) {
    Write-Log '该仓没有跟踪任何 IAR 调试会话状态文件 —— 已经是干净状态。' 'OK'
}

$result = [ordered]@{
    repo = $root
    mode = $Mode
    trackedTotal = $tracked.Count
    matched = @($matched | ForEach-Object { [ordered]@{ path = $_.Path; pattern = $_.Pattern; ignored = $_.Ignored } })
    needIgnoreBlock = $needBlock
    actions = @()
}

if ($Mode -eq 'Report') {
    if ($needBlock) {
        Write-Log '建议执行：-Mode Apply（会补 .gitignore 规则并把这些文件移出跟踪，文件留在磁盘上）'
    }
    if ($Json) { $result | ConvertTo-Json -Depth 6 }
    exit 0
}

if ($Mode -eq 'Apply') {
    # 1) 备份（只备份将被移出索引的文件）
    if (($matched.Count -gt 0) -and (-not $NoBackup)) {
        $dest = Backup-Files -Root $root -RelPaths @($matched | ForEach-Object { $_.Path })
        if ($dest) {
            Write-Log ("backup     : {0}" -f $dest) 'OK'
            $result.actions += "backup: $dest"
        }
    }
    # 2) 补 .gitignore 规则（已覆盖则不动文件）
    $gi = Join-Path $root '.gitignore'
    if (Test-Path -LiteralPath $gi) {
        $hasMarker = ([System.IO.File]::ReadAllText($gi)).Contains($IgnoreBlockMarker)
        if ($hasMarker) {
            Write-Log 'gitignore  : 已有 IAR 规则块，跳过。' 'OK'
        } elseif (-not $needBlock) {
            Write-Log 'gitignore  : 现有规则已覆盖全部调试会话类型，不追加。' 'OK'
        } else {
            $encName = Get-GitignoreEncoding -Path $gi
            $added = Add-GitignoreBlock -Root $root -Text $IgnoreBlockText -Encoding $encName
            Write-Log ("gitignore  : 追加 IAR 规则块（{0} 编码，{1} 字节）" -f $encName, $added) 'OK'
            $result.actions += "gitignore: appended ($encName, $added bytes)"
        }
    } else {
        Write-Log 'gitignore  : 仓里没有 .gitignore，跳过（不会凭空造一个）。' 'WARN'
    }
    # 3) 移出索引（文件留在磁盘）
    if ($matched.Count -eq 0) {
        Write-Log 'untracked  : 没有需要移出跟踪的文件。' 'OK'
        if ($Json) { $result | ConvertTo-Json -Depth 6 }
        exit 0
    }
    $paths = @($matched | ForEach-Object { $_.Path })
    & git -C $root rm --cached -q --ignore-unmatch -- $paths 2>&1 | ForEach-Object { if ($_) { Write-Log $_ 'WARN' } }
    if ($LASTEXITCODE -ne 0) {
        Write-Log 'git rm --cached 失败 —— 可能有已暂存的改动，先 git status 看清楚再处理。' 'ERROR'
        if ($Json) { $result | ConvertTo-Json -Depth 6 }
        exit 1
    }
    Write-Log ("untracked  : {0} 个文件已移出索引，磁盘上的文件原样保留" -f $paths.Count) 'OK'
    $result.actions += "git rm --cached: $($paths.Count) file(s)"
    Write-Log '注意：暂存区现在有这些"删除"记录，需要人工 commit 后推送，团队才不再被它们干扰。' 'WARN'
    if ($Json) { $result | ConvertTo-Json -Depth 6 }
    exit 0
}

if ($Mode -eq 'Local') {
    if ($matched.Count -eq 0) {
        Write-Log '无需处理。' 'OK'
        if ($Json) { $result | ConvertTo-Json -Depth 6 }
        exit 0
    }
    $paths = @($matched | ForEach-Object { $_.Path })
    & git -C $root update-index --skip-worktree -- $paths 2>&1 | ForEach-Object { if ($_) { Write-Log $_ 'WARN' } }
    if ($LASTEXITCODE -ne 0) {
        Write-Log 'update-index --skip-worktree 失败。' 'ERROR'
        if ($Json) { $result | ConvertTo-Json -Depth 6 }
        exit 1
    }
    Write-Log ("skip-worktree: {0} 个文件的本地改动对 git 隐身（索引内容没变，暂存区不变）" -f $paths.Count) 'OK'
    $result.actions += "skip-worktree: $($paths.Count) file(s)"
    # 本地排除规则：IAR 重新生成的新文件也不进 status
    $gitDir = (& git -C $root rev-parse --git-dir 2>$null | Out-String).Trim()
    if (-not [System.IO.Path]::IsPathRooted($gitDir)) { $gitDir = Join-Path $root $gitDir }
    $excl = Join-Path $gitDir 'info\exclude'
    $exclDir = Split-Path -Parent $excl
    if (-not (Test-Path -LiteralPath $exclDir)) { New-Item -ItemType Directory -Path $exclDir -Force | Out-Null }
    $cur = if (Test-Path -LiteralPath $excl) { [System.IO.File]::ReadAllText($excl) } else { '' }
    if (-not $cur.Contains($IgnoreBlockMarker)) {
        # .git/info/exclude 一律用 UTF-8 无 BOM（这个文件不进版本库，没有编码兼容问题）
        $add = (New-Object System.Text.UTF8Encoding($false)).GetBytes(($IgnoreBlockText -replace "`r`n", "`n"))
        $pre = if ($cur.Length -gt 0 -and -not $cur.EndsWith("`n")) { @(10) } else { @() }
        if ($pre.Count -gt 0) { $add = @($pre + $add) }
        $old = if (Test-Path -LiteralPath $excl) { [System.IO.File]::ReadAllBytes($excl) } else { @() }
        $new = New-Object byte[] ($old.Length + $add.Length)
        if ($old.Length -gt 0) { [Array]::Copy($old, 0, $new, 0, $old.Length) }
        [Array]::Copy($add, 0, $new, $old.Length, $add.Length)
        [System.IO.File]::WriteAllBytes($excl, $new)
        Write-Log ("info/exclude: 已写入本地排除规则（仅本机生效，不入库）") 'OK'
        $result.actions += 'info/exclude: appended'
    }
    Write-Log '注意：这些文件仍在仓库里，别人提交的新版本会让本机 pull 报"本地改动会被覆盖"；届时先 git update-index --no-skip-worktree 再 pull。' 'WARN'
    if ($Json) { $result | ConvertTo-Json -Depth 6 }
    exit 0
}

exit 0

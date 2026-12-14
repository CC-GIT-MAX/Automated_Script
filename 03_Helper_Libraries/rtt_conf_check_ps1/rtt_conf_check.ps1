# ============================================================
#  rtt_conf_check.ps1 -- 检查 SEGGER RTT 上行缓冲的配置
#
#  【快速使用手册】
#  用途：读出工程里 SEGGER_RTT_Conf.h 的上行缓冲大小与写入模式，
#        用来核对"上电突发"能不能装进缓冲；只报配置，不改代码。
#  运行命令（从工程根目录执行）：
#        powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\rtt_conf_check.ps1
#        powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\rtt_conf_check.ps1 `
#                   -ProjectRoot . -MinUpBuffer 1024 -Quiet
#  输入与前置条件：
#        -ProjectRoot    工程根目录，默认当前目录；脚本会自行搜索 SEGGER_RTT_Conf.h
#        -MinUpBuffer    上行缓冲下限（字节），默认 1024（SEGGER 自带默认值）
#        -ExpectedMode   期望的写入模式，留空则不检查
#        -Quiet          只输出结论行，不打印明细
#        前置条件：固件用的是官方 SEGGER RTT（app/Rtt 下的 SEGGER_RTT.h）
#  输出与结果判断：
#        退出码 0 = 配置没问题（缓冲不小于下限、模式已识别）
#        退出码 1 = 配置需要处理（缓冲偏小 / 找不到宏），按提示改配置后重新编译烧录
#        退出码 2 = 工程里没有 SEGGER_RTT_Conf.h（工程未用官方 RTT，无需检查）
#        注意：缓冲装不下上电突发时，NO_BLOCK_SKIP 会**整段丢弃**那次写入，
#        所以正确的修法是减少上电打印量，而不是把缓冲调大。
#
#  【为什么需要这个检查】
#    RTT 上行缓冲是目标端唯一的日志暂存区，它的大小决定了"上电突发"会不会丢：
#      - 缓冲是个环形缓冲，目标复位即清空；复位前打印的内容，等 logger 接上时早已没了。
#      - 突发内容按固件产生的速度灌进缓冲；装不下时整段写入被拒绝
#        （SEGGER_RTT_MODE_NO_BLOCK_SKIP），**那段突发就静默丢了**。
#      - 所以上电突发必须装得进缓冲。
#    这个脚本只报尺寸和写入模式，好让人拿实测的上电突发量去核对余量。
#    它**故意不要求**更大的缓冲：把容器撑大只是把"装不下"藏起来，不是修好。
#    正确的修法在固件侧 —— 上电少打印，或者把输出摊开。
# ============================================================
param(
    [string]$ProjectRoot = '.',
    [int]$MinUpBuffer = 1024,
    [string]$ExpectedMode = '',
    [switch]$Quiet
)

$ErrorActionPreference = 'Continue'

function Write-Line {
    param([string]$Text)
    if (-not $Quiet) { Write-Output $Text }
}

$root = $ProjectRoot
if (-not (Test-Path -LiteralPath $root)) {
    Write-Output "[FAIL] Project root not found: $root"
    exit 2
}
$root = (Resolve-Path -LiteralPath $root).Path

# ------------------------------------------------------------
#  Locate the configuration file.
#  The usual place is app\Config\SEGGER_RTT_Conf.h or app\Rtt\..., but
#  the file is project specific, so fall back to a search.
# ------------------------------------------------------------
$candidates = @(
    (Join-Path $root 'app\Config\SEGGER_RTT_Conf.h'),
    (Join-Path $root 'app\Rtt\SEGGER_RTT_Conf.h'),
    (Join-Path $root 'Config\SEGGER_RTT_Conf.h'),
    (Join-Path $root 'app\config\SEGGER_RTT_Conf.h')
)
$conf = ''
foreach ($c in $candidates) {
    if (Test-Path -LiteralPath $c) { $conf = (Resolve-Path -LiteralPath $c).Path; break }
}
if ($conf -eq '') {
    $found = Get-ChildItem -LiteralPath $root -Recurse -File -Filter 'SEGGER_RTT_Conf.h' -ErrorAction SilentlyContinue |
             Where-Object { $_.FullName -notmatch '\\(build_logs|flash_logs|logs|OUTPUT|CMake)\\' } |
             Select-Object -First 1
    if ($found) { $conf = $found.FullName }
}

if ($conf -eq '') {
    Write-Line "[INFO] No SEGGER_RTT_Conf.h found under $root."
    Write-Line "       The project does not use the official SEGGER RTT -- nothing to check."
    exit 2
}

$content = Get-Content -LiteralPath $conf -Raw -ErrorAction SilentlyContinue
if (-not $content) {
    Write-Output "[FAIL] Cannot read $conf"
    exit 2
}

$size = 0
$mode = ''
$m = [regex]::Match($content, '(?m)^\s*#\s*define\s+BUFFER_SIZE_UP\s+\(?\s*(\d+)')
if ($m.Success) { $size = [int]$m.Groups[1].Value }
$m = [regex]::Match($content, '(?m)^\s*#\s*define\s+SEGGER_RTT_MODE_DEFAULT\s+(SEGGER_RTT_MODE_\w+)')
if ($m.Success) { $mode = $m.Groups[1].Value }

Write-Line "[INFO] $conf"
Write-Line "       BUFFER_SIZE_UP          = $(if ($size -gt 0) { $size } else { 'not found' }) bytes"
Write-Line "       SEGGER_RTT_MODE_DEFAULT = $(if ($mode -ne '') { $mode } else { 'not found' })"

$problems = @()

if ($size -gt 0 -and $size -lt $MinUpBuffer) {
    $problems += "the RTT up buffer is $size bytes, below SEGGER's own default of $MinUpBuffer bytes"
}
elseif ($size -eq 0) {
    $problems += "BUFFER_SIZE_UP was not found in the configuration file"
}

if ($mode -eq '') {
    $problems += "SEGGER_RTT_MODE_DEFAULT was not found in the configuration file"
}
elseif ($ExpectedMode -ne '' -and $mode -ne $ExpectedMode) {
    Write-Line "       Note: the write mode is $mode, not $ExpectedMode."
    Write-Line "             NO_BLOCK_SKIP drops a write that does not fit;"
    Write-Line "             NO_BLOCK_TRIM cuts it down to the free space."
}

if ($problems.Count -eq 0) {
    Write-Line "[OK]   The RTT up buffer is $size bytes, free space after the power-on"
    Write-Line "       burst must still fit the burst -- a burst that does not fit"
    Write-Line "       is dropped as a whole. Keep the power-on output small."
    exit 0
}

Write-Output "[WARN] The RTT configuration needs attention:"
foreach ($p in $problems) { Write-Output "       - $p" }
Write-Output "       Fix in the file above, then rebuild and flash."
Write-Output "       Do NOT paper over a too-large power-on burst by growing the"
Write-Output "       buffer -- reduce the output the target prints at power-on."
exit 1

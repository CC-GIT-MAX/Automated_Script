# AGENTS.md — rtt_logger.ps1

## 用途

`rtt_logger.bat` 的执行后端：起 `JLinkRTTLogger.exe`，录一段固定时长，把 RTT 流存成文件，
并根据进程自己的输出判断"到底有没有连上目标、有没有数据"。

带 `-Reset` 时还负责**先挂载、再复位目标**，让开机那段输出不被复位吃掉。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File rtt_logger.ps1 `
    -LoggerBin D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe `
    -Device YTM32B1MD14G0MLHT `
    -OutFile D:\proj\logs\rtt_run.log `
    [-If SWD] [-Speed 4000] [-Channel 0] [-DurationSec 15]

# 挂载 → 复位 → 续录
powershell -NoProfile -ExecutionPolicy Bypass -File rtt_logger.ps1 `
    -LoggerBin D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe `
    -Device GD32A511BZ -OutFile D:\proj\logs\rtt_run.log `
    -Reset -JLinkBin D:\IAR_AND_JLINK\JLink\JLink.exe `
    [-ResetWaitSec 15] [-ResetSettleMs 300] [-SerialNumber <S/N>]
```

Logger 的命令行形式（SEGGER 官方，实测有效）：

```bat
JLinkRTTLogger.exe -Device <dev> -If <if> -Speed <kHz> [-USB <S/N>] -RTTChannel <n> <输出文件>
```

最后一个位置参数就是输出文件。其余可选参数：`-RTTAddress`、`-RTTSearchRanges`。
**选探针用 `-USB <S/N>`**（不是 `-SelectEmuBySN`，那是 `JLink.exe` 自己的选项）。

> **多个 J-Link 同时在场时必须给 `-SerialNumber`**：Logger 会停下来问"用哪个仿真器"，
> 而这里 stdin 是空的、没人能回答 ⇒ 抓取一直挂住。`-SerialNumber` 会同时透传给
> Logger 的 `-USB` 和复位那一步 `JLink.exe` 的 `-SelectEmuBySN`。

## 输入 / 输出

- 读：`$LoggerBin` 指向的程序、`$OutFile` 所在的目录（不存在则创建）。
- 写：`$OutFile`（Logger 自己写的原始字节流）。
- 判据全部来自 Logger 的 stdout：
  - `Searching for RTT Control Block...OK.` —— 目标上有 RTT 控制块；
  - `Output file: <path>` —— Logger 实际用的文件路径；
  - `Size:  <n> bytes` —— 目标 RTT 上行缓冲的实际大小（通道描述里带的）；
  - `Data written: <n> Bytes|KB` —— 累计收到的数据量。

退出码：`0` 录到数据 / `1` Logger 程序不存在 / `2` 目标上没有 RTT 控制块 /
`3` 连上但窗口内无数据 / `4` Logger 没生成文件 /
`5` 传了 `-Reset` 但复位失败 / `6` 传了 `-Reset` 但没给 `JLinkBin`。

## `-Reset` 的时序（为什么必须先挂载再复位）

目标复位会**清空 RTT 上行缓冲**，所以复位前固件打印的东西，等 logger 挂上来时已经没了。
"先烧录再录日志"这个顺序，天然抓不到开机那段。

`-Reset` 把顺序倒过来：

1. 起 logger，等它把控制块挂上；
2. 用 J-Link 跑一段 commander 脚本（`connect` / `r` / `g` / `exit`）复位并放行目标；
3. 固件重新启动，RTT 缓冲是空的，logger 把开机段完整录下来。

- **探针是共享不是排队**：复位那一刻 logger 和 J-Link 会话同时挂在同一个探针上。
  实测 J-Link V9（硬件 V9.40）可以，logger 在复位期间不中断。
- **`-ResetWaitSec` 是"等挂载"的上限**：板子从没跑过时 RAM 里没有控制块，
  控制块要等复位后固件建好才出现，所以到点也会照样复位 —— logger 之后找到控制块，
  照样能录到开机段。
- **`-ResetSettleMs`** 是挂上之后到复位之间的缓冲，默认 300 ms。

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `03_Helper_Libraries/rtt_logger_ps1/rtt_logger.ps1`（本文件） |
| 仓库内可选文件 | `03_Helper_Libraries/jlink_run_ps1/jlink_run.ps1`（`-Reset` 时用；缺失则脚本自己直接调 JLink.exe） |
| 项目本地必填文件 | 无（纯参数化 helper） |
| 外部工具依赖 | `JLinkRTTLogger.exe`、`JLink.exe`（仅 `-Reset`）、PowerShell 5.1+ |
| Bundle 根 | `.scripts\lib\rtt_logger.ps1` |
| 复制后清单 | 见文末 [Transplant checklist](#transplant-checklist) |

## 已知问题

- Logger 正常情况下一直运行到"按任意键退出"，脚本用 `-DurationSec` 到点强杀，
  所以录到的内容是"到点为止"的快照。
- `stdin` 被重定向成空管道，避免操作员随手按键把录制打断。
- **Logger 不会独占探针**：复位时可以再起一个 J-Link 会话（见上面）。但
  RTT Viewer / IAR 调试会话同时开仍会互相干扰，录制前先关掉。
- stdout 是**逐行实时刷新**的（实测：logger 还在跑时 stdout 文件就在长），
  所以"看到控制块就复位"是可行的，不靠猜固定延时。

## 未来工作

- 录制结束后自动改名（例如带板号前缀）。
- 支持"从上次文件末尾续录"，便于拼接多次录制。

## Transplant checklist

```powershell
copy rtt_logger.ps1 <项目>\.scripts\lib\
copy jlink_run.ps1 <项目>\.scripts\lib\
powershell -NoProfile -ExecutionPolicy Bypass -File <项目>\.scripts\lib\rtt_logger.ps1 `
    -LoggerBin D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe `
    -Device YTM32B1MD14G0MLHT -OutFile %TEMP%\rtt_probe.log -DurationSec 5
```

退出码必须是 0，且 `%TEMP%\rtt_probe.log` 非空。

带复位再验一次（能抓到开机段才算数）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File <项目>\.scripts\lib\rtt_logger.ps1 `
    -LoggerBin D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe `
    -Device YTM32B1MD14G0MLHT -OutFile %TEMP%\rtt_reset.log -DurationSec 10 `
    -Reset -JLinkBin D:\IAR_AND_JLINK\JLink\JLink.exe
```

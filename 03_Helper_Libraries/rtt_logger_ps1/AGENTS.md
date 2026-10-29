# AGENTS.md — rtt_logger.ps1

## 用途

`rtt_logger.bat` 的执行后端：起 `JLinkRTTLogger.exe`，录一段固定时长，把 RTT 流存成文件，
并根据进程自己的输出判断"到底有没有连上目标、有没有数据"。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File rtt_logger.ps1 `
    -LoggerBin D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe `
    -Device YTM32B1MD14G0MLHT `
    -OutFile D:\proj\logs\rtt_run.log `
    [-If SWD] [-Speed 4000] [-Channel 0] [-DurationSec 15]
```

Logger 的命令行形式（SEGGER 官方，实测有效）：

```bat
JLinkRTTLogger.exe -Device <dev> -If <if> -Speed <kHz> -RTTChannel <n> <输出文件>
```

最后一个位置参数就是输出文件。其余可选参数：`-RTTAddress`、`-RTTSearchRanges`、`-SelectEmuBySN`。

## 输入 / 输出

- 读：`$LoggerBin` 指向的程序、`$OutFile` 所在的目录（不存在则创建）。
- 写：`$OutFile`（Logger 自己写的原始字节流）。
- 判据全部来自 Logger 的 stdout：
  - `Searching for RTT Control Block...OK.` —— 目标上有 RTT 控制块；
  - `Output file: <path>` —— Logger 实际用的文件路径；
  - `Data written: <n> Bytes|KB` —— 累计收到的数据量。

退出码：`0` 录到数据 / `1` Logger 程序不存在 / `2` 目标上没有 RTT 控制块 /
`3` 连上但窗口内无数据 / `4` Logger 没生成文件。

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `03_Helper_Libraries/rtt_logger_ps1/rtt_logger.ps1`（本文件） |
| 项目本地必填文件 | 无（纯参数化 helper） |
| 外部工具依赖 | `JLinkRTTLogger.exe`、PowerShell 5.1+ |
| Bundle 根 | `.scripts\lib\rtt_logger.ps1` |
| 复制后清单 | 见文末 [Transplant checklist](#transplant-checklist) |

## 已知问题

- Logger 正常情况下一直运行到"按任意键退出"，脚本用 `-DurationSec` 到点强杀，
  所以录到的内容是"到点为止"的快照。
- `stdin` 被重定向成空管道，避免操作员随手按键把录制打断。
- Logger 会独占探针直到进程结束。

## 未来工作

- 录制结束后自动改名（例如带板号前缀）。
- 支持"从上次文件末尾续录"，便于拼接多次录制。

## Transplant checklist

```powershell
copy rtt_logger.ps1 <项目>\.scripts\lib\
powershell -NoProfile -ExecutionPolicy Bypass -File <项目>\.scripts\lib\rtt_logger.ps1 `
    -LoggerBin D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe `
    -Device YTM32B1MD14G0MLHT -OutFile %TEMP%\rtt_probe.log -DurationSec 5
```

退出码必须是 0，且 `%TEMP%\rtt_probe.log` 非空。

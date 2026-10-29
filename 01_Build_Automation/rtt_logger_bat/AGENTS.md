# AGENTS.md — rtt_logger.bat

## 用途

用 SEGGER 官方的 `JLinkRTTLogger.exe`（命令行版 RTT Logger）把**实板**正在打印的内容录成主机文件，
默认输出 `logs\rtt_<ts>.log`。

**为什么不是 RTT Viewer**：Viewer 7.86b 只有 GUI 菜单 `Terminal → Logging → Start Terminal Logging`，
文件名只存在 `JLinkRTTViewerSettings.ini` 的 `[Logging]` 段里，没有命令行开关，脚本没法自动开始/结束记录，
也没法在无人值守的流程里用。`JLinkRTTLogger.exe` 是同一个 J-Link 软件包里自带的命令行工具，
一条命令就能指定设备、接口、通道、输出文件。

**固件侧不需要任何改动**：RTT 是流式的，调试器通过 SEGGER RTT 自带的上行缓冲（默认 1 KB）
把数据直接读走。应用里不要再放一份日志环形缓冲，那只是白占 RAM。

## 调用方式

在项目根目录：

```bat
.scripts\rtt_logger.bat                  REM 默认 15 秒 -> logs\rtt_<ts>.log
.scripts\rtt_logger.bat --duration 30
.scripts\rtt_logger.bat --channel 1
.scripts\rtt_logger.bat --out logs\my_run.log
```

## 输入

从 `.scripts\project.env.bat` 读：

| 变量 | 必填 | 默认 | 用途 |
|---|---|---|---|
| `JLINK_RTT_LOGGER` | 是 | - | `JLinkRTTLogger.exe` 路径 |
| `JLINK_DEVICE` | 是 | - | **精确的** J-Link device 名（族名会让 J-Link 弹选择框） |
| `JLINK_IF` | 否 | `SWD` | 接口 |
| `JLINK_SPEED` | 否 | `4000` | 接口速度 kHz |
| `RTT_CHANNEL` | 否 | `0` | RTT 上行通道号（工程用 `SEGGER_RTT_Write(0, ...)` 就是 0） |
| `RTT_LOG_DURATION` | 否 | `15` | 录制秒数 |
| `RTT_LOG_DIR` | 否 | `logs` | 输出目录（相对项目根） |

命令行参数覆盖 `RTT_LOG_DURATION` / `RTT_CHANNEL` / 输出文件。

## 输出

`logs\rtt_<ts>.log` —— 目标打印的原始字节流（文本）。目录不存在时自动创建。

退出码：

| 码 | 含义 |
|---|---|
| 0 | 录到数据，文件非空 |
| 1 | `JLINK_RTT_LOGGER` 没配或文件不存在 |
| 2 | 目标上没有 RTT 控制块（板子没跑 RTT 版本的固件，或已复位停住） |
| 3 | 连上了，但录制窗口内一个字节都没有 |
| 4 | Logger 没生成输出文件 |
| 99 | `project.env.bat` 加载失败 |

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `01_Build_Automation/rtt_logger_bat/rtt_logger.bat`（本文件）、`03_Helper_Libraries/rtt_logger_ps1/rtt_logger.ps1`、`03_Helper_Libraries/common_bat/common.bat` |
| 项目本地必填文件 | `.scripts\project.env.bat`、`.scripts\lib\common.bat`、`.scripts\lib\rtt_logger.ps1` |
| 外部工具依赖 | `JLinkRTTLogger.exe`（随 J-Link 软件包安装）、PowerShell 5.1+ |
| Bundle 根 | `.scripts\rtt_logger.bat` + `.scripts\lib\rtt_logger.ps1` + `.scripts\lib\common.bat` |
| 复制后清单 | 见文末 [Transplant checklist](#transplant-checklist) |

## 已知问题

- **一个探针同时只能服务一个客户端**。RTT Viewer、IAR 调试会话、`flash.bat` 三者互斥，
  录制前先关掉另外两个。
- Logger 是"边跑边录"：只包含录制窗口内产生的内容。目标复位后 RTT 上行缓冲被清空，
  复位前的数据取不回来。
- 上行缓冲只有 1 KB（`SEGGER_RTT_Conf.h` 的 `BUFFER_SIZE_UP`）。目标打印太快会丢数据，
  丢的是最旧的内容 —— 这是 SEGGER RTT 协议本身的限制，不是脚本问题。
- `--out` 给的是相对路径时，相对当前工作目录，不是相对项目根。

## 未来工作

- 多通道同时录制（一次运行多个 logger 进程）。
- 录制结束后自动把文件追加到 `.scripts\reports\daily\`。

## Transplant checklist

```bat
copy rtt_logger.bat  <项目>\.scripts\
copy rtt_logger.ps1  <项目>\.scripts\lib\
copy common.bat      <项目>\.scripts\lib\
REM 在 project.env.bat 里设置 JLINK_RTT_LOGGER / JLINK_DEVICE
<项目>\.scripts\rtt_logger.bat --duration 10
type <项目>\logs\rtt_*.log
```

最后两条必须能看到文件内容（不为空），否则退出码会是非 0。

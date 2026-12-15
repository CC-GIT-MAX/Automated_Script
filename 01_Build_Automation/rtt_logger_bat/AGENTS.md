# AGENTS.md — rtt_logger.bat

## 用途

用 SEGGER 官方的 `JLinkRTTLogger.exe`（命令行版 RTT Logger）把**实板**正在打印的内容录成主机文件，
默认输出 `logs\rtt_<ts>.log`。

**为什么不是 RTT Viewer**：Viewer 7.86b 只有 GUI 菜单 `Terminal → Logging → Start Terminal Logging`，
文件名只存在 `JLinkRTTViewerSettings.ini` 的 `[Logging]` 段里，没有命令行开关，脚本没法自动开始/结束记录，
也没法在无人值守的流程里用。`JLinkRTTLogger.exe` 是同一个 J-Link 软件包里自带的命令行工具，
一条命令就能指定设备、接口、通道、输出文件。

**固件侧的唯一硬约束**：**上电那一刻打印的东西必须装得进 RTT 上行缓冲**。
突发（上电时一口气打印的那些行）是按固件产生速度写进去的，host 还没抽走，
装不下的部分**整段被丢**（`SEGGER_RTT_MODE_NO_BLOCK_SKIP` 下）。

⇒ 修法是**减少上电输出**，不是加大缓冲（加大只是换大容器，掩盖真问题）。
本脚本每次录制都会跑一遍 `lib\rtt_conf_check.ps1`，把工程当前用的缓冲大小和写入模式报出来。

## 调用方式

在项目根目录：

```bat
.scripts\rtt_logger.bat                  REM 默认 15 秒 -> logs\rtt_<ts>.log
.scripts\rtt_logger.bat --duration 30
.scripts\rtt_logger.bat --channel 1
.scripts\rtt_logger.bat --out logs\my_run.log
.scripts\rtt_logger.bat --reset          REM 挂载 → 复位 → 续录
.scripts\rtt_logger.bat --reset --reset-wait 20
```

推荐链路（开机段要完整就必须这么走）：

```bat
.scripts\flash.bat --verify --no-run   REM 只下载不复位
.scripts\rtt_logger.bat --reset        REM 挂载后复位，开机段完整录下
```

## `--reset` 做了什么

目标复位会清空 RTT 上行缓冲，复位前打印的内容等 logger 挂上来时已经没了 ——
"先烧录再录日志"天然抓不到开机段。`--reset` 把顺序倒过来：

1. 起 logger，等它挂上目标；
2. 用 J-Link 跑 `connect` / `r` / `g` / `exit`，复位并放行目标；
3. 固件重启，RTT 缓冲是空的，logger 把开机段完整录下。

- 探针是**共享**不是排队：复位那一刻 logger 和 J-Link 会话同时挂在同一个探针上，实测可行。
- `--reset-wait <秒>` 是"等挂载"的上限，默认 15 秒。板子从没跑过时 RAM 里没有控制块，
  控制块要复位后固件建好才出现，所以到点照样复位，之后 logger 找到控制块照样录得到开机段。

## 输入

从 `.scripts\project.env.bat` 读：

| 变量 | 必填 | 默认 | 用途 |
|---|---|---|---|
| `JLINK_RTT_LOGGER` | 是 | - | `JLinkRTTLogger.exe` 路径 |
| `JLINK_DEVICE` | 是 | - | **精确的** J-Link device 名（族名会让 J-Link 弹选择框） |
| `JLINK_BIN` | `--reset` 时是 | - | `JLink.exe` 路径，复位时用 |
| `JLINK_IF` | 否 | `SWD` | 接口 |
| `JLINK_SPEED` | 否 | `4000` | 接口速度 kHz |
| `RTT_CHANNEL` | 否 | `0` | RTT 上行通道号（工程用 `SEGGER_RTT_Write(0, ...)` 就是 0） |
| `RTT_LOG_DURATION` | 否 | `15` | 录制秒数（`--reset` 时是**总窗口**，复位占掉开头一两秒） |
| `RTT_LOG_DIR` | 否 | `logs` | 输出目录（相对项目根） |

命令行参数覆盖 `RTT_LOG_DURATION` / `RTT_CHANNEL` / 输出文件 / 复位开关。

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
| 5 | `--reset` 传了，但复位失败 |
| 6 | `--reset` 传了，但 `JLINK_BIN` 没配 / 文件不存在 |
| 99 | `project.env.bat` 加载失败 |

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `01_Build_Automation/rtt_logger_bat/rtt_logger.bat`（本文件）、`03_Helper_Libraries/rtt_logger_ps1/rtt_logger.ps1`、`03_Helper_Libraries/common_bat/common.bat` |
| 仓库内可选文件 | `03_Helper_Libraries/rtt_conf_check_ps1/rtt_conf_check.ps1`（缓冲配置体检）、`03_Helper_Libraries/jlink_run_ps1/jlink_run.ps1`（复位会话） |
| 项目本地必填文件 | `.scripts\project.env.bat`、`.scripts\lib\common.bat`、`.scripts\lib\rtt_logger.ps1` |
| 外部工具依赖 | `JLinkRTTLogger.exe`（随 J-Link 软件包安装）、`JLink.exe`（仅 `--reset`）、PowerShell 5.1+ |
| Bundle 根 | `.scripts\rtt_logger.bat` + `.scripts\lib\rtt_logger.ps1` + `.scripts\lib\common.bat` |
| 复制后清单 | 见文末 [Transplant checklist](#transplant-checklist) |

## 已知问题

- **RTT Viewer、IAR 调试会话与本脚本互斥**（探针同时只能挂一个调试客户端）。
  但 logger 和 `flash.bat` / 复位会话**可以**同时挂 —— 复位那几秒两者共存，实测可行。
- Logger 是"边跑边录"：只包含录制窗口内产生的内容。目标复位后 RTT 上行缓冲被清空，
  复位前的数据取不回来 —— 这正是 `--reset` 存在的原因。
- **上行缓冲的大小决定丢什么**：`SEGGER_RTT_MODE_NO_BLOCK_SKIP` 下缓冲放不下时**整块新数据直接消失**
  （不覆盖旧数据）；`SEGGER_RTT_MODE_NO_BLOCK_TRIM` 下改成"截短到能写下的长度"，不会整块消失。
  关键是**上电突发**要装得下：突发占满缓冲时，紧跟着的心跳会被整段丢掉（表现为日志开头断几拍）。
  用 `lib\rtt_conf_check.ps1` 可以查出工程当前用的值。
- **别靠加大缓冲解决"上电打印太多"**：把缓冲调大只是换大容器，掩盖真问题。
  真修法是减少上电输出 / 把输出摊开。
- `--out` 给的是相对路径时，相对当前工作目录，不是相对项目根。

## 未来工作

- 多通道同时录制（一次运行多个 logger 进程）。
- 录制结束后自动把文件追加到 `.scripts\reports\daily\`。

## Transplant checklist

```bat
copy rtt_logger.bat  <项目>\.scripts\
copy rtt_logger.ps1  <项目>\.scripts\lib\
copy common.bat      <项目>\.scripts\lib\
copy rtt_conf_check.ps1 <项目>\.scripts\lib\
REM 在 project.env.bat 里设置 JLINK_RTT_LOGGER / JLINK_DEVICE
<项目>\.scripts\rtt_logger.bat --duration 10
type <项目>\logs\rtt_*.log
```

最后两条必须能看到文件内容（不为空），否则退出码会是非 0。

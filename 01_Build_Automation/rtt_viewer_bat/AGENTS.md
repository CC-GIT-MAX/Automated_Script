# AGENTS.md — rtt_viewer.bat

## 用途

启动 SEGGER 的 `JLinkRTTViewer.exe`，把 `project.env.bat` 里的芯片型号、接口、速度直接带进去，不用每次会话手动在 GUI 里选。

这是**人工观察**工具：脚本负责把窗口开起来并自动连接，RTT 数据本身由目标板上的 SEGGER RTT 控制块提供。

**要落盘就用 `rtt_logger.bat`**，别在 Viewer 里点 `Terminal → Logging → Start Terminal Logging`：
Viewer 的 logging 是 GUI 专属的，脚本点不了、也无法无人值守；
官方 `JLinkRTTLogger.exe` 才是带命令行的那个（见 `01_Build_Automation/rtt_logger_bat/AGENTS.md`）。

## 调用方式

在项目根目录：

```bat
.scripts\rtt_viewer.bat                   REM 打开并自动连接
.scripts\rtt_viewer.bat --no-autoconnect  REM 只打开窗口，不自动连接
```

## 输入

从 `.scripts\project.env.bat` 读（脚本本地的默认值在括号里）：

| 变量 | 必填 | 默认 | 用途 |
|---|---|---|---|
| `JLINK_RTT_VIEWER` | 是 | - | `JLinkRTTViewer.exe` 的绝对路径 |
| `JLINK_DEVICE` | 是 | - | **精确的** J-Link device 名，例如 `YTM32B1MD14G0MLHT`（族名会让 Viewer 弹选择框，见「已知问题」） |
| `JLINK_IF` | 否 | `SWD` | 接口（`SWD` / `JTAG` / `FINE` / `USB`） |
| `JLINK_SPEED` | 否 | `4000` | 接口速度，kHz |

## 输出

一个 `JLinkRTTViewer.exe` 窗口（GUI 程序，脚本不等它退出）。

退出码：

| 码 | 含义 |
|---|---|
| 0 | 窗口已启动 |
| 1 | `JLINK_RTT_VIEWER` 在磁盘上不存在，或启动失败 |
| 2 | `JLINK_RTT_VIEWER` 没配 |
| 3 | `JLINK_DEVICE` 没配 |
| 99 | `lib\common.bat` loader 失败 |

## 命令行参数

脚本调用的是：

```
JLinkRTTViewer.exe --device <device> --interface <if> --speed <kHz> --autoconnect <0|1>
```

这几个长选项名是从 `JLinkRTTViewer.exe` 的二进制字符串表里核出来的（同族短选项是 `-d` / `-if` / `-s` / `-a`）。

**接口值用小写**：Viewer 内置的接口词表是 `swd` / `jtag` / `fine` / `usb`，所以脚本把 `project.env.bat` 里的大写 `SWD` / `JTAG` / `FINE` / `USB` 映射成小写再传。

## 依赖

- `.scripts\lib\common.bat`（env loader）
- `.scripts\project.env.bat`（配置）
- J-Link 安装带 `JLinkRTTViewer.exe`
- 目标板正在运行，且镜像里有 SEGGER RTT 控制块（见 PITFALLS 13）

## 已知问题

- **窗口开着但没有输出**，通常不是脚本的问题，而是目标板里跑的还是仓库自带的 `segger_rtt_stub`（它不实现 RTT 协议）。要先按 [烧录与 RTT 观察](../../05_Documentation/operation_guides/11-flash.md) 换成官方 `SEGGER_RTT.{h,c}`。
- **`JLINK_DEVICE` 必须写精确的 J-Link device 名**。实测：`YTM32B1MD14G0MLHT` → 静默连上，终端里出实时数据；
  `YTM32B1MD1`（族名）→ Viewer 弹 "J-Link V7.86b Device Selection" 对话框，卡在那儿等人点。
  和 `flash.bat` 不同，Viewer 不做前缀匹配。
- **探针被占用**：J-Link 同一时刻只能服务一个客户端。如果 IAR 调试器、`flash.bat` 或
  `rtt_logger.bat` 正连着，Viewer 连不上。烧录后想立刻看输出，用 `flash.bat --no-run`，
  或者先断开 IAR 调试会话。
- **`--autoconnect` 的值语法**没有官方文档，脚本按 `0` / `1` 传。实测 Viewer 不在 stdout 报未知选项，所以如果连不上，先在 GUI 里手动点 Connect 验证参数本身是对的。
- Viewer 把自己的设置存在 `JLinkRTTViewerSettings.ini`，改了 GUI 里的选择会覆盖命令行给的参数。
- **用 PowerShell `Start-Process` 启动，不要用 cmd 的 `start`。** `start` 会把继承的 stdout 管道交给 GUI 子进程，任何捕获输出的调用方（Codex、CI、`| Tee-Object`）会一直阻塞到窗口关闭 —— 实测阻塞 35 秒。`Start-Process` 完全脱离，0.46 秒返回。

## 后续工作

- 加 `--channel <n>` 传 RTT 通道
- 加 `--rttaddr <addr>` 指定控制块地址（跳过搜索；Viewer 支持这个选项，控制块地址可以从 `.map` 里的
  `_SEGGER_RTT` 符号拿到，例如 `0x1fff'bd68`）
- 烧录后自动拉起 Viewer（`flash.bat --open-rtt`），需要先解决探针占用问题

## 依赖清单（复制此脚本时一起搬）

`rtt_viewer.bat` 是 `JLinkRTTViewer.exe` 的薄包装，依赖链跟 `flash.bat` 一样。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `01_Build_Automation/rtt_viewer_bat/rtt_viewer.bat` | `<PROJECT_ROOT>\.scripts\rtt_viewer.bat` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 项目配置（必填，要含 `JLINK_RTT_VIEWER` / `JLINK_DEVICE`） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`（仅模板） | `<PROJECT_ROOT>\.scripts\project.env.bat` |
| RTT sidecar（可选，推荐） | `05_Documentation/templates/app_rtt_log.h`、`rtt/*` | 项目内任意目录（放 RTT API 头与 stub） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `JLinkRTTViewer.exe` | 路径在 `JLINK_RTT_VIEWER`；SEGGER J-Link 软件包 | 显示 RTT 输出 |
| `cmd.exe` | Windows 默认 | 脚本宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\rtt_viewer_bat\rtt_viewer.bat" .scripts\rtt_viewer.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
```

## 移植后验证

```bat
test -f .scripts\rtt_viewer.bat                REM 入口脚本存在
test -f .scripts\lib\common.bat               REM env loader 存在
findstr /C:"JLINK_RTT_VIEWER" .scripts\project.env.bat   REM 路径已填
findstr /C:"JLINK_DEVICE" .scripts\project.env.bat      REM 芯片型号已填
.scripts\rtt_viewer.bat                        REM 窗口打开，退出码 0
```

见 `flash.bat`（同属 J-Link 工具链）、`common.bat`（env loader）、`new_project.bat`（推荐用一站式装整栈）。

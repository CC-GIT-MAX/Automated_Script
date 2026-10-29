# AGENTS.md — jlink_device.ps1

## 用途

把 `project.env.bat` 里的 `JLINK_DEVICE` 解析成 **J-Link 精确的 device 名**，让烧录全程不需要人工点选。

**手工工具**，`flash.bat` **不**调用它 —— 原因见下面的「为什么不自动调用」。

为什么需要它：`JLINK_DEVICE` 常常填的是 IAR 的芯片名或者芯片族名（例如 `YTM32B1MD1`）。
J-Link 会按前缀自己挑一个匹配的 device；**匹配到多个时它会弹选择框**
（`Please specify device / core. <Default>: ...` + `Type '?' for selection dialog`），
批量脚本会被卡住。这个 helper 用 J-Link 自己的设备表（`ExpDevList`）先把名字定死。

### 为什么不自动调用

`ExpDevList` 会**刷新 J-Link 的设备数据库**。别的 J-Link 工具（J-Flash、J-Link RTT Viewer）
看到设备表变了会重新校验自己工程里选的芯片，选的型号这个版本不认识时就弹
"Device Selection" 对话框 —— 用户的烧录脚本就这样被拖出一个要手动点的框。

所以 `flash.bat` 只用官方的 `-device` 命令行参数下发芯片，不碰设备表。
需要确认精确型号时，手工跑一次这个 helper，把名字写进 `project.env.bat` 即可。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File jlink_device.ps1 `
  -JLinkBin <JLink.exe> -Device <JLINK_DEVICE> [-OutFile <结果文件>]
```

## 输入

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `-JLinkBin` | 是 | - | `JLink.exe` 路径。用来跑 `ExpDevList` 导出设备表（不连目标） |
| `-Device` | 是 | - | 配置里的芯片名 |
| `-OutFile` | 否 | 空 | 把解析出的精确 device 名写到这个文件（无 BOM UTF-8，无换行）。`flash.bat` 用它取值 |

## 解析规则

| 情况 | 结果 |
|---|---|
| 完全匹配 | 直接用，退出码 0 |
| 只匹配到一个前缀 | 用那一个，打印"这不是 J-Link 的名字"提示，退出码 0 |
| 匹配到多个前缀 | 用列表里的第一个（**和 J-Link 自己挑的一样**），把候选全列出来提示去配置里写死，退出码 0 |
| 一个都匹配不到 | 报错并列出用法，退出码 3 |
| 设备表读不出来（JLink 起不来 / 超时） | 打印 `[WARN]`，退出码 1 —— 调用方可以退回配置里的原名 |

设备表来自 J-Link DLL 自己：让 `JLink.exe` 跑一个只含 `ExpDevList <list.txt>` 的
commander 脚本，把 DLL 的设备表导出来。设备表每一行长这样，取第 2 个引号字段当 device 名：

    "YTMicro", "YTM32B1MD14G0MLHT", "Cortex-M33", {0x00000000, 0x00080000}, {0x1FFF8000, 0x00010000}

## 输出

stdout 是纯 ASCII 的状态行：

    [jlink] Device  : YTM32B1MD14G0MLHT (resolved from 'YTM32B1MD1')
    [jlink] Warning: 'YTM32B1MD1' matches 2 devices:
                      YTM32B1MD14G0MLHT
                      YTM32B1MD14G0MLLT
                      J-Link would ask which one to use. Put the exact name
                      into JLINK_DEVICE in project.env.bat to pin the chip.

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 解析成功，精确名字已写进 `-OutFile` |
| 1 | 设备表拿不到（调用方可以退回配置里的原名继续） |
| 3 | 配置里的名字一个 device 都匹配不上 |

## 用法建议

1. 先跑一次，把输出的精确名字抄进 `project.env.bat` 的 `JLINK_DEVICE`
2. 之后 `flash.bat` 就用这个精确名字，不再有歧义，也不需要再跑本 helper
3. 跑之前先关掉 J-Flash / RTT Viewer 等其它 J-Link 工具，免得它们弹框

## 依赖

| 依赖 | 说明 |
|---|---|
| `JLink.exe`（`JLINK_BIN`） | 只跑 `ExpDevList`，不连目标、不碰 flash |
| Windows PowerShell 5.1+ | 解析设备表 |

## 已知问题

- **多个候选时选第一个**。本机实测 J-Link 自己也选第一个（`YTM32B1MD1` → `YTM32B1MD14G0MLHT`），
  两边一致。但这是"和 J-Link 一致"，不是"和你的板子一致" —— 芯片封装有区别时要在
  `project.env.bat` 里写死精确名字。
- **设备表每次重新导出**，约 0.5 s、1 MB 临时文件（用完即删）。
- 只认 J-Link 的 device 名。IAR 的 Options > Device 名字不算。

## 后续工作

- 支持 `--pick <n>`：候选多于一个时按序号选，不用改配置
- 支持在 `project.env.bat` 里写备用型号

## 依赖清单（复制此脚本时一起搬）

`jlink_device.ps1` 是叶子 helper，**不**依赖其它仓库文件，但调用它的 `flash.bat` 必须能找到它。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/jlink_device_ps1/jlink_device.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_device.ps1` |
| 调用方（必填） | `01_Build_Automation/flash_bat/flash.bat` | `<PROJECT_ROOT>\.scripts\flash.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `JLink.exe` | 路径在 `JLINK_BIN`；需要支持 `ExpDevList`（V6 以上） | 导出设备表 |
| PowerShell | 5.1+ on Windows | 解析设备表 |

**移植命令（cmd，在新项目根跑）**

    mkdir .scripts\lib 2>nul
    copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_device_ps1\jlink_device.ps1" .scripts\lib\jlink_device.ps1

## 移植后验证

    test -f .scripts\lib\jlink_device.ps1                     REM helper 在位
    powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_device.ps1 -JLinkBin "D:\IAR_AND_JLINK\JLink\JLink.exe" -Device YTM32B1MD1
    REM 期望：打印解析出的精确 device 名，退出码 0
    .scripts\flash.bat                                          REM 端到端：退出码 0

见 `flash.bat`（用 `-device` 下发芯片）、`jlink_result.ps1`（判定烧录结果时也会打印实际使用的芯片）。

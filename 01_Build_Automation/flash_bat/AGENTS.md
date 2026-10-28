# AGENTS.md — flash.bat

## 用途

包装 `JLink.exe` 把最近一次 IAR 编译产物烧到目标芯片。完整 JLink 交互写到 `flash_logs\flash_<ts>.log`。

`flash.bat` **自己不会**调 `build.bat`。调用方需要先有一份退出码为 0 的 `build_logs\build_*.log`。这条规则是为了防止用过期的镜像去覆盖 Flash。

## 调用方式

在项目根目录：

```bat
.scripts\flash.bat                       REM 烧录 + 复位运行
.scripts\flash.bat --verify              REM 烧录 + 跟镜像校验
.scripts\flash.bat --no-run              REM 只下载，不复位
```

## 输入

从 `.scripts\project.env.bat` 读（脚本本地的默认值在括号里）：

| 变量 | 必填 | 默认 | 用途 |
|---|---|---|---|
| `JLINK_BIN` | 是 | - | **J-Link Commander**（`JLink.exe`）的绝对路径 |
| `JLINK_DEVICE` | 是 | - | J-Link device 名，例如 `YTM32B1MD1` |
| `JLINK_IF` | 否 | `SWD` | 接口（`SWD` / `JTAG` / `FINE` / ...） |
| `JLINK_SPEED` | 否 | `4000` | 接口速度，kHz |
| `JLINK_FLASH_FILE` | 否 | `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>` | 镜像路径覆盖，相对项目根 |
| `IAR_OUTPUT_EXT` | 否 | `.out` | 镜像扩展名（`.hex` / `.elf` / `.bin` 等） |
| `FLASH_LOG_DIR` | 否 | `flash_logs` | 写 `flash_*.log` 的目录 |
| `KEEP_LOGS` | 否 | `5` | 日志目录保留几个文件（`0` = 全留） |

## 输出

- `flash_logs\flash_<yyyyMMdd_HHmmss>.log` — 完整 JLink 会话日志
- 退出码反映 JLink 结果，见下表

烧录跑完后调 `.scripts\lib\prune_logs.ps1`，把 `flash_logs\flash_*.log` 里最旧的删掉，
只留最新的 `KEEP_LOGS` 个。helper 不在时跳过清理，不影响烧录。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 烧录成功（且 `--verify` 时校验通过） |
| 1 | JLink 返回非零（看日志） |
| 2 | 用了 `--verify` 但日志里没有 "Verification successful" |
| 3 | 配置 / 路径错误（缺 `JLINK_*`、镜像找不到） |
| 4 | `JLINK_BIN` 在磁盘上不存在 |
| 99 | `lib\common.bat` loader 失败 |

## JLink 调用方式

脚本写一个 JLink Commander 脚本到 `%TEMP%`，然后跑：

```
JLink.exe -device <JLINK_DEVICE> -if <JLINK_IF> -speed <JLINK_SPEED> ^
          -autoconnect 1 -CommanderScript "<tmp>.jlink"
```

Commander 文件每行一条命令：`connect`、`loadfile "<image>"`、可选 `verify`、可选 `r`、`exit`。这样不会有任何交互式 prompt，日志完整。

**`JLINK_BIN` 必须指向 Commander，不能指向 J-Flash。** J-Flash（`JFlash.exe`）是另一个程序，命令行接口完全不同：它不认 `-autoconnect` / `-CommanderScript`，要用它得先做 `.jflash` 工程文件并换成 `-auto` 一套参数。J-Flash 的路径单独记在 `JLINK_JFLASH`，那个字段只用于人工烧录，脚本不调用。

如果 `JLINK_FLASH_FILE` 为空，镜像自动发现于：

```
<PROJECT_ROOT>\<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>
```

## 依赖

- `.scripts\lib\common.bat`（env loader）
- `.scripts\project.env.bat`（配置）
- J-Link 安装带 `JLink.exe`
- 之前一次成功的 build（产物要存在）
- `iarbuild.exe` 按 `IAR_*` 变量推断路径产出了镜像

## 已知问题

- **J-Link 版本对 Commander 命令的拼写有差异**。脚本目标版本是 `JLINK_BIN` 路径下的那个。看到 "command not recognized"，跑一次 `flash_logs\flash_*.log` 检查 JLink 版本。
- **不是所有 MCU 在 SWD 4000 kHz 都能枚举**。`JLINK_SPEED` 降到 `100` 看看。
- **多核调试**不在脚本范围。本脚本固定目标 core 0；要跨核改 commander 文件。
- **复位行为因 MCU 而异**。默认 `r` 是 reset and halt。要先 halt 后让 RTT Viewer 抢 attach，用 `--no-run`。
- `--verify` 后的 `findstr` 只查 "Verification successful"。新版 JLink 文案可能不同，脚本会报 exit 2——先看日志再判断。

## 后续工作

- 加 `--address <start>` 支持部分 Flash
- 加 `--erase-chip` 标志（换 Flash layout 时有用）
- 给 flash 流水生成 `flash_summary.md`（按会话一行，给日报用）

## 依赖清单（复制此脚本时一起搬）

`flash.bat` 是 `JLink.exe` 的薄包装。复用 `build.bat` 已经用过的 env loader，给 `project.env.bat` 加 JLINK 字段就齐了。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `01_Build_Automation/flash_bat/flash.bat` | `<PROJECT_ROOT>\.scripts\flash.bat` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 日志清理 helper | `03_Helper_Libraries/prune_logs_ps1/prune_logs.ps1` | `<PROJECT_ROOT>\.scripts\lib\prune_logs.ps1` |
| 项目配置（必填，要含 `JLINK_*`） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`（仅模板） | `<PROJECT_ROOT>\.scripts\project.env.bat` |
| 烧录镜像的产出（必填） | `01_Build_Automation/build_bat/build.bat` | `<PROJECT_ROOT>\.scripts\build.bat`（先于 flash 跑） |
| RTT sidecar（可选，推荐） | `05_Documentation/templates/app_rtt_log.h`、`rtt/*` | 项目内任意目录（放 RTT API 头与 stub） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `JLink.exe` | 路径在 `JLINK_BIN`；通常 ≥ V6 | 跑 Commander 脚本 |
| PowerShell | Windows 5.1+ | 时间戳 |
| `cmd.exe` | Windows 默认 | 脚本宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
REM 1. 复制 flash.bat 到 .scripts\
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\flash_bat\flash.bat" .scripts\flash.bat

REM 2. 复制 flash.bat 的传递依赖（与 build.bat 相同）
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat" .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat

REM 3. 在 project.env 加 JLINK_*（其它字段已存在）
notepad .scripts\project.env.bat
```

## 移植后验证

```bat
where jlink                       REM 可选检查（不要求与 JLINK_BIN 同一）
test -f .scripts\flash.bat        REM 入口脚本存在
test -f .scripts\build.bat        REM 镜像产出脚本存在
test -f .scripts\lib\common.bat   REM env loader 存在
test -f .scripts\project.env.bat  REM 配置存在
findstr /C:"JLINK_BIN" .scripts\project.env.bat      REM JLINK_BIN 已填
findstr /C:"JLINK_DEVICE" .scripts\project.env.bat   REM JLINK_DEVICE 已填
.scripts\build.bat build          REM 镜像已产出，退出码 0
.scripts\flash.bat                REM flash 退出码 0；flash_logs\flash_*.log 存在
.scripts\flash.bat --verify       REM flash+verify 退出码 0；日志含 "Verification successful"
```

见 `build.bat`（`flash.bat` 消费的镜像产出）、`common.bat`（env loader）、`new_project.bat`（推荐用一站式装整栈）。

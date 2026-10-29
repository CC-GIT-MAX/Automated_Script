# AGENTS.md — flash.bat

## 用途

包装 `JLink.exe` 把最近一次 IAR 编译产物烧到目标芯片。完整 JLink 交互写到 `flash_logs\flash_<ts>.log`。

芯片型号取自 `project.env.bat` 的 `JLINK_DEVICE`，脚本全程不弹任何选择框：JLink 的 stdin 被重定向到
空文件，即使设备名有歧义导致 J-Link 想让操作员选芯片，它也拿不到答案，只能取默认值继续。
芯片用官方批量参数 `-device` 下发，commander 脚本里**不**写 `device` 命令 —— 那条命令会打开选择对话框。
J-Link 会话由 `lib\jlink_run.ps1` 起，带**硬超时**：万一弹出对话框或目标不再应答 SWD，
脚本不会挂死，而是到点强制结束并说明原因。
芯片型号没被配置锁死（日志里出现 `Please specify device` 或 `No valid device has been selected`）时，
脚本判为失败（退出码 3）并提示怎么改配置。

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
| `JLINK_DEVICE` | 是 | - | 芯片型号，用 J-Link 的 device 名（`YTM32B1MD14G0MLHT`）。族名（`YTM32B1MD1`）也能烧，但 J-Link 会自己挑，挑哪个不由你决定 |
| `JLINK_IF` | 否 | `SWD` | 接口（`SWD` / `JTAG` / `FINE` / ...） |
| `JLINK_SPEED` | 否 | `4000` | 接口速度，kHz |
| `JLINK_TIMEOUT` | 否 | `300` | J-Link 会话超时秒数。超时即杀掉并报错，避免卡在对话框上 |
| `JLINK_FLASH_FILE` | 否 | `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>` | 镜像路径覆盖，相对项目根 |
| `IAR_OUTPUT_EXT` | 否 | `.out` | 镜像扩展名（`.hex` / `.elf` / `.bin` 等） |
| `FLASH_LOG_DIR` | 否 | `flash_logs` | 写 `flash_*.log` 的目录 |
| `KEEP_LOGS` | 否 | `5` | 日志目录保留几个文件（`0` = 全留） |

## 输出

- `flash_logs\flash_<yyyyMMdd_HHmmss>.log` — 完整 JLink 会话日志
- `lib\jlink_result.ps1` 打印结果摘要（实际使用的芯片、烧录范围、verify 阶段耗时）
- 退出码反映 JLink 结果，见下表

烧录跑完后调 `.scripts\lib\prune_logs.ps1`，把 `flash_logs\flash_*.log` 里最旧的删掉，
只留最新的 `KEEP_LOGS` 个。helper 不在时跳过清理，不影响烧录。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 烧录成功（且 `--verify` 时校验通过） |
| 1 | 烧录失败（看日志） |
| 2 | `--verify` 时校验没通过（读回比对失败，或日志里既没有 verify 阶段也没有"内容已一致"） |
| 3 | 配置 / 路径错误（缺 `JLINK_*`、镜像找不到、`JLINK_DEVICE` 有歧义导致 JLink 弹选择框、helper 缺失） |
| 4 | `JLINK_BIN` 在磁盘上不存在 |
| 99 | `lib\common.bat` loader 失败 |

## JLink 调用方式

脚本写一个 JLink Commander 脚本到 `%TEMP%`，然后跑：

```
JLink.exe -device <JLINK_DEVICE> -if <JLINK_IF> -speed <JLINK_SPEED> ^
          -autoconnect 1 -CommanderScript "<tmp>.jlink" < nul
```

Commander 文件每行一条命令：`ExitOnError 1`、`connect`、`loadfile "<image>"`、可选 `r`、`exit`。
会话由 `lib\jlink_run.ps1` 起：stdin 接一个空文件（任何提问都拿不到答案），并带硬超时
（`JLINK_TIMEOUT`，默认 300 秒）—— 万一弹了对话框或目标不应答，到点强制结束而不是挂死。

**Commander 没有 `verify` 命令。** 读回比对是 `loadfile` 内部的一个阶段，下载统计里能看到：

```
J-Link: Flash download: Total: 21.241s (Prepare: 0.024s, Compare: 2.898s, Erase: 5.834s,
                                      Program: 11.029s, Verify: 1.441s, Restore: 0.013s)
O.K.
```

`Verify:` 那一段就是"烧完再读回来跟镜像比"。单独发一条 `verify` 只会得到 `Unknown command.`，并把真正
的结果盖掉（旧版本脚本就是这么误报 verify 失败的）。命令表可以自己查：`JLink.exe` 里敲 `?`。

**还有一种正常情况**：片内内容已经和镜像一样，J-Link 比对后跳过下载，只打印

```
J-Link: Flash download: Bank 0 @ 0x00000000: Skipped. Contents already match
O.K.
```

这时没有下载统计、也就没有 `Verify:` 字段 —— 但 compare 阶段已经比对过，内容是一致的，
**算校验通过**。别把它当失败（旧版本脚本就是在这里误报的）。

**`JLink.exe` 的退出码恒为 0**，失败时也是 0。所以结果不看退出码，看日志：`lib\jlink_result.ps1`
负责判断芯片型号、烧录是否完成、verify 阶段有没有跑。

## 芯片型号怎么定的

`JLINK_DEVICE` 常见两种写法：

| 配置里的值 | J-Link 设备表 | 结果 |
|---|---|---|
| `YTM32B1MD14G0MLHT`（精确名） | 精确命中 | 直接用，脚本无感 |
| `YTM32B1MD1`（族名 / IAR 名字） | 命中 `YTM32B1MD14G0MLHT` 和 `YTM32B1MD14G0MLLT` 两个 | J-Link 按前缀自己挑一个（挑哪个不由你决定）；日志里会打出它实际选的型号，和配置不一致时给一行提示 |
| 拼错 | 一个都不命中 | J-Link 会弹选择框 → 结果判为失败（退出码 3） |

芯片用官方批量参数 `-device` 下发，commander 脚本里**不**写 `device` 命令：

```
JLink.exe -device YTM32B1MD14G0MLHT ... -CommanderScript <file>
```

`device` 命令在 Commander 里是交互用的（`device ?` 直接弹选择框），批量模式下不要用。

**不要在自动流程里导出设备表**（`ExpDevList`）：那会刷新 J-Link 的设备数据库，
让 J-Flash / RTT Viewer 这类工具重新校验自己工程里的芯片，选的型号这个版本不认识时就弹出
"Device Selection" 对话框，把用户的烧录脚本拖出一个要手动点的框。
想确认精确型号，手工跑一次 `lib\jlink_device.ps1`（见它的手册），把结果抄进 `project.env.bat`。

**`JLINK_BIN` 必须指向 Commander，不能指向 J-Flash。** J-Flash（`JFlash.exe`）是另一个程序，命令行接口完全不同：它不认 `-autoconnect` / `-CommanderScript`，要用它得先做 `.jflash` 工程文件并换成 `-auto` 一套参数。J-Flash 的路径单独记在 `JLINK_JFLASH`，那个字段只用于人工烧录，脚本不调用。

如果 `JLINK_FLASH_FILE` 为空，镜像自动发现于：

```
<PROJECT_ROOT>\<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>
```

## 依赖

- `.scripts\lib\common.bat`（env loader）
- `.scripts\lib\jlink_run.ps1`（起 J-Link 会话，带超时）
- `.scripts\lib\jlink_result.ps1`（日志判定：芯片型号 / 烧录结果 / verify 阶段）
- `.scripts\project.env.bat`（配置）
- J-Link 安装带 `JLink.exe`
- 之前一次成功的 build（产物要存在）
- `iarbuild.exe` 按 `IAR_*` 变量推断路径产出了镜像

## 已知问题

- **J-Link 版本对 Commander 命令的拼写有差异**。脚本目标版本是 `JLINK_BIN` 路径下的那个。看到 "command not recognized"，跑一次 `flash_logs\flash_*.log` 检查 JLink 版本。
- **`JLINK_DEVICE` 填 IAR 的芯片名会"看起来能用"**。`YTM32B1MD1` 不是 J-Link 的 device 名，J-Link 会
 按前缀自己挑一个（`YTM32B1MD14G0MLHT` / `YTM32B1MD14G0MLLT` 两个候选）。脚本会把日志里 J-Link 实际
 选中的型号打出来；配置名和实际型号不一致时会给一行提示。把配置改成精确的 J-Link device 名就锁死了。
- **设备名有歧义时 J-Link 会弹选择框**（`Please specify device / core. <Default>: ...` +
 `Type '?' for selection dialog`）。stdin 是空的，它取默认值继续跑，但结果判为失败（退出码 3），
 因为此时芯片型号不是配置说了算。改配置里的精确名字即可。
- **别的 J-Link 工具会弹自己的设备框**。J-Flash / RTT Viewer / YT Config Tool 开着的时候，
 它们可能因为设备表刷新弹 "Device Selection"，跟本脚本无关但会挡住操作员。跑自动烧录前先关掉它们。
- **目标不再应答 SWD 时会挂到超时**。板子跑起应用后可能让调试口失效，这时要么给板子复位/断电重启，
 要么用 `--no-run` 让 CPU 停在断点上（SWD 保持可用）。
- **不是所有 MCU 在 SWD 4000 kHz 都能枚举**。`JLINK_SPEED` 降到 `100` 看看。
- **多核调试**不在脚本范围。本脚本固定目标 core 0；要跨核改 commander 文件。
- **复位行为因 MCU 而异**。默认 `r` 是 reset and halt。要先 halt 后让 RTT Viewer 抢 attach，用 `--no-run`。
- **`--verify` 判的是 J-Link 自己的读回比对**（`loadfile` 的 `Verify:` 阶段），不是另起一次独立读回。
 想更强的校验，可以在 `jlink_result.ps1` 之外另做 `SaveBin` 回读比对。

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
| J-Link 会话 runner（必填） | `03_Helper_Libraries/jlink_run_ps1/jlink_run.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_run.ps1` |
| 芯片型号核对工具（可选，手工用） | `03_Helper_Libraries/jlink_device_ps1/jlink_device.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_device.ps1` |
| 日志判定 helper（必填） | `03_Helper_Libraries/jlink_result_ps1/jlink_result.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_result.ps1` |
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
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1" .scripts\lib\jlink_run.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1" .scripts\lib\jlink_result.ps1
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
.scripts\flash.bat --verify       REM flash+verify 退出码 0；日志含 "Verify:" 且 loadfile 后是 "O.K."
```

见 `build.bat`（`flash.bat` 消费的镜像产出）、`common.bat`（env loader）、`new_project.bat`（推荐用一站式装整栈）。

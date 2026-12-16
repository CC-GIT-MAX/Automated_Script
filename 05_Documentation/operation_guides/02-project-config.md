# 项目参数配置：project.env.bat

## 用途

`.scripts\project.env.bat` 保存当前项目的 IAR 路径、工程文件、Configuration、项目名称和日志目录。它由所有编译和报告脚本共同读取。

## 操作步骤

```powershell
notepad .\.scripts\project.env.bat
```

至少确认以下字段：

```bat
set "PROJECT_ROOT="
set "PROJECT_NAME=MyProject"
set "MCU_FAMILY=YTM32B1MD1"
set "IAR_BIN=D:\IAR_AND_JLINK\IAR_IDE\common\bin\iarbuild.exe"
set "IAR_PROJECT_SUBPATH=EWARM"
set "IAR_PROJECT_FILE=MyProject.ewp"
set "IAR_CONFIG=FLASH"
set "LOG_DIR=build_logs"
```

其中 `PROJECT_NAME` / `BOARD_NAME` / `IAR_PROJECT_FILE` / `IAR_PROJECT_SUBPATH` / `MCU_FAMILY` 这 5 个字段在 bootstrap 时会**自动探测并填好**（见[新项目初始化](01-new-project.md#项目身份自动探测)）。手填只需要关注：

```bat
set "IAR_BIN=D:\IAR_AND_JLINK\IAR_IDE\common\bin\iarbuild.exe"
set "JLINK_BIN=D:\IAR_AND_JLINK\JLink\JLink.exe"
set "JLINK_JFLASH=D:\IAR_AND_JLINK\JLink\JFlash.exe"
set "JLINK_RTT_VIEWER=D:\IAR_AND_JLINK\JLink\JLinkRTTViewer.exe"
set "JLINK_DEVICE=YTM32B1MD1"
set "IAR_CONFIG=FLASH"
set "IAR_PARALLEL=1"
set "KEEP_LOGS=5"
```

`PROJECT_ROOT` **留空即可** —— 默认由 `.scripts\` 的位置推导（它的父目录就是项目根）。
只有当项目被移动、或者 `.scripts\` 放在项目树之外时，才在这里填绝对路径；
填了不存在的路径会自动回退到默认值。

`IAR_PARALLEL` 一般留空（用 IAR 默认并行度）。**如果编译偶发报
`[Su007]: Unable to open the command file` 或 `could not open file "...o.iar_deps" for writing`**，
把它设成 `1` 走串行即可 —— 那是 IAR 9.x 的 ninja 后端在并行编译时的竞争（`_tracking/PITFALLS.md` entry 18）。

`KEEP_LOGS` 控制每个日志目录（`build_logs\` / `flash_logs\`）保留几个文件，默认 `5`。
`0` = 全部保留。

`IAR_WARN_BASELINE` / `IAR_ERROR_BASELINE` 是**编译质量门禁的基线**：改动前那棵树编译出来的
warning / error 数。编译后如果 warning 变多、或者有 error，`build.bat` 就失败（退出码 5）。
默认值 `0` / `0`，也就是"不许新增 warning、error 必须是 0"。第一次接入时在干净树上编译一次，
把打印出来的计数填进去即可。详见[自动编译](03-build.md#质量门禁不能新增-warningerror-必须是-0)。

三个 J-Link 程序是**三个不同的 exe**，别混：

| 字段 | 程序 | 谁用 |
|---|---|---|
| `JLINK_BIN` | `JLink.exe`（J-Link **Commander**） | `flash.bat` 用 `-CommanderScript` 驱动它烧录 —— **必须是 Commander** |
| `JLINK_JFLASH` | `JFlash.exe`（J-Flash GUI） | 人工烧录用，脚本不调用 |
| `JLINK_RTT_VIEWER` | `JLinkRTTViewer.exe` | （可选）手工打开 `JLinkRTTViewer.exe` 看实时 RTT 输出；模板不提供 rtt_viewer.bat |

把 `JLINK_BIN` 指到 `JFlash.exe` 会让 `flash.bat` 直接失效：J-Flash 不认 `-autoconnect` / `-CommanderScript`，要用它得先做 `.jflash` 工程文件。

`JLINK_SERIAL` 是**可选**的探针序列号，**一台 PC 上接了多个 J-Link 时必须填**：

| 字段 | 值 | 说明 |
|---|---|---|
| `JLINK_SERIAL` | 探针 S/N（如 `69403113`） | 选"接了板子那一个"探针。`flash.bat` 传成 `JLink.exe -SelectEmuBySN`，RTT logger 传成 `JLinkRTTLogger.exe -USB`。**留空 = 不选探针**（单探针场景的默认行为） |

不填会怎样：SEGGER 工具发现多个仿真器时会停下来问"用哪一个"，而脚本给它的 stdin 是空文件、
没人能回答 ⇒ 进程一直等到超时被杀，日志 0 字节（stdout 是块缓冲，被杀时内容全丢）。
怎么找 S/N：设备管理器里 J-Link 那个 USB 节点的 ID 末尾就是；或跑一次只含 `connect`/`exit` 的
commander 脚本，输出里有 `S/N:`（再看 `VTref`：接了板子约 3.3 V，空探针 0 V）。

`JLINK_DEVICE` 填的是 **J-Link Commander 里的 device 名**，不是 IAR 的 Options > Device 名。两者经常不一样：
本仓库示例芯片的 IAR 名是 `YTM32B1MD1`，J-Link 名是 `YTM32B1MD14G0MLHT`（同族还有 `YTM32B1MD14G0MLLT`）。

- 芯片用官方批量参数 `-device <JLINK_DEVICE>` 下发，commander 脚本里不写 `device` 命令，
  所以**烧录全程不需要点选择框**。
- 填族名（`YTM32B1MD1`）也能烧：J-Link 按前缀自己挑一个，挑哪个不由你决定；日志里会打出它
  实际选的型号，和配置不一致时多一行提示。名字一个都匹配不上时 J-Link 会弹选择框 →
  脚本判为失败（退出码 3），**不烧**，不会烧到别的芯片上去。
- 想彻底锁死，就在配置里写精确名字（`YTM32B1MD14G0MLHT`）。封装不同（MLHT / MLLT）时尤其要写死。
- **RTT Viewer 只认精确名**：族名会让它弹 "Device Selection" 对话框（`flash.bat` 那条路能容忍族名，
  Viewer 不能）。所以这个字段按精确名填。
- 查准确名字：手工跑一次 `.scripts\lib\jlink_device.ps1 -JLinkBin <JLink.exe> -Device <名字>`，
  它会打印精确的 device 名。**不要**把这个 helper 放进自动流程：导出设备表会刷新 J-Link 的
  设备库，让 J-Flash / RTT Viewer 这类工具弹自己的设备选择框。

## AGENTS.md 的输入也在这个文件里

项目根的 `AGENTS.md` 是**生成的**。所有需要人工确认的内容集中在 `project.env.bat` 末尾的
`AGENTS_*` 字段里：

```bat
set "AGENTS_IMPORTS=C:\Users\25237\.codex\AGENTS.md"
set "AGENTS_PROJECT_TYPE=车载 BCM 控制器"
set "AGENTS_CODE_STANDARD=MISRA-C 2012 + C99"
set "AGENTS_EXTRA_SYMBOLS="
set "AGENTS_EXTRA_INCLUDES="
set "AGENTS_REVIEW_AREAS="
set "AGENTS_NOTES="
```

| 字段 | 用途 |
|---|---|
| `AGENTS_IMPORTS` | 分号分隔的绝对路径，生成时把文档内联进 AGENTS.md |
| `AGENTS_PROJECT_TYPE` | 一句话项目描述 |
| `AGENTS_CODE_STANDARD` | 代码标准 |
| `AGENTS_EXTRA_SYMBOLS` | 额外的 Defined Symbols（追加到自动读出的后面） |
| `AGENTS_EXTRA_INCLUDES` | 额外的包含路径 |
| `AGENTS_REVIEW_AREAS` | 必须 senior review 的模块（留空用默认清单） |
| `AGENTS_NOTES` | 自由备注 |

每个字段"一般填什么"和可选项清单见
[AGENTS.md 字段填写说明](../fill_in_checklist/AGENTS_FIELDS.md)。

> **注意**：`project.env.bat` 要保持 **ASCII**。LF 行尾 + `set` 值里有中文会让 cmd 解析错乱，
> 表现为脚本报 `'xxx' is not recognized`（PITFALLS 17）。中文说明写在 `.md` 里，别写进 env 文件。

改完重跑：

```powershell
.\.scripts\generate_agents.bat             # 只按配置重新生成
.\.scripts\generate_agents.bat --agent     # 生成 + 让 Codex 用 codebase-onboarding 补齐代码分析段
```

详见[新项目快速指引](00-quick-start.md#第-3-步--填-projectenvbat-里的-agents_-字段2-分钟)。

## 如何确认参数

- `IAR_BIN`：在 IAR 安装目录搜索 `iarbuild.exe`，通常位于 `common\bin`。
- `IAR_PROJECT_SUBPATH`：从项目根目录到 `.ewp` 所在目录的相对路径。
- `IAR_PROJECT_FILE`：`.ewp` 文件名，不包含目录。
- `IAR_CONFIG`：IAR 顶部 Configuration 下拉框中的名称，例如 `FLASH`，大小写保持一致。
- `MCU_FAMILY`：芯片型号，例如 `YTM32B1MD1`；供 Codex 理解上下文。

自动探测的字段对不对，看 bootstrap 的输出行：

```
[OK]   PROJECT_NAME         = p2532_FUSA
[OK]   BOARD_NAME           = p2532_FUSA
[OK]   IAR_PROJECT_FILE     = p2532_FUSA.ewp
[OK]   IAR_PROJECT_SUBPATH  = EWARM
[OK]   MCU_FAMILY           = YTM32B1MD1
```

不对就手动改。**注意：每次重新 bootstrap 都会把这 5 个字段刷回探测结果**，改完想保留就加 `--no-sync-env`，或者改完就别再跑 bootstrap。

## 验证

```powershell
Test-Path $env:CD\.scripts\project.env.bat
.\.scripts\build.bat clean
```

如果脚本能打印正确的 IAR project、Config 和 Mode，说明配置已被读取。

## 安全要求

此文件含本机路径，默认在 `.gitignore` 中。执行 `git status` 时不应看到它。

## 常见问题

- `IAR project file not found`：检查 `IAR_PROJECT_SUBPATH` 与 `IAR_PROJECT_FILE` 拼接结果。
- `iarbuild.exe not found`：检查 `IAR_BIN`，不要填写 IAR IDE 主程序路径。
- `Not enough input arguments`：通常缺少 `IAR_CONFIG`。
- `Configuration ... not found`：打开 IAR 确认实际 Configuration 名称。

## 依赖文件清单与移植

`project.env.bat` 是所有编译和报告脚本的公共配置文件，本身不是一个可执行脚本，但属于被依赖最多的文件。

### 复制位置与目标

| 仓库内源文件 | 目标项目中的部署路径 |
|---|---|
| `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` | `.scripts\project.env.bat` |

### 一次性移植

在已部署好 `lib\common.bat` 的项目中执行：

```bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
notepad .scripts\project.env.bat
```

### 移植后验证

```bat
test -f .scripts\project.env.bat                       REM 文件存在
type .scripts\project.env.bat | findstr IAR_BIN         REM 至少含 IAR_BIN
test -f .scripts\lib\common.bat                        REM 调用者存在
.scripts\build.bat clean                               REM common.bat 可加载此 env
```


# AGENTS.md — new_project.bat

## 用途

引导一个新项目接入 agent 自动化。**不做默认脚本部署**：脚本按 `script_manifest.json` 的 profile 选择部署，未传 `--profile` 时一个脚本都不拷贝（只准备 `.scripts\project.env.bat` / `agents.imports.txt`、`AGENTS.md`、`.gitignore` 和可选 RTT sidecar）。选中的 profile 会按 `requires` 自动带出关联脚本（如 `fix-build` 带出 `build.bat` 与 `lib\agent_cli.ps1`）。部署结果写入 `.scripts\scripts.manifest`，后续 `update.bat` 只同步该清单内的脚本。

## 调用方式

在**新项目**根目录：

```bat
REM 列出可用 profile（不创建任何文件）
C:\path\to\template\new_project.bat --list-profiles

REM 按 profile 部署（逗号分隔可组合多个；没有默认部署）
C:\path\to\template\new_project.bat --profile fix-build,update
C:\path\to\template\new_project.bat --profile iar-jlink,update
```

参数：

| 参数 | 作用 |
|---|---|
| `--profile <name[,name...]>` | 要部署的 profile（逗号分隔，可重复传）；每个 profile 自动带出 `requires` 依赖。不传则**不部署任何脚本** |
| `--list-profiles` | 只打印 `script_manifest.json` 中的 profile 列表并退出 |
| `--no-sync-env` | 不做项目身份自动探测，也不刷新 `project.env.bat` 里的派生字段 |
| `--private` | 私有模式：`.scripts\` 和生成的 `AGENTS.md` 全部留在本地，不进版本库（`.gitignore` 里加 `.scripts/` 和 `AGENTS.md`）。个人定制调试脚本用这个 |

如果 `.scripts\` 已经存在，会提示：

```
[WARN] .scripts\ already exists. Files will be overwritten.
Continue? [Y,N]
```

选 `Y` 覆盖，`N` 中止。

## 输入

- 当前工作目录（新项目根）
- 模板目录（本脚本所在的目录）

## 输出

新项目里会出现：

- `.scripts\<profile 选中的脚本及依赖闭包>` — 仅当传 `--profile` 时按 `script_manifest.json` 拷贝
- `.scripts\scripts.manifest` — 记录本次 `profiles` 与展开后的 `scripts`，供 `update.bat` 按清单同步
- `.scripts\agents.imports.txt` — 从 `05_Documentation\templates\agents.imports.txt` 创建（如果还没有）
- `.scripts\project.env.bat` — 从 `project.env.bat.example` 创建（如果还没有）
- `AGENTS.md`（项目根）— 从模板拷（如果还没有）
- `AGENTS.md`（项目根）— **由生成器产出**（见下）
- `.gitignore` — 更新（加 `build_logs\` / `flash_logs\` / `logs\` / RTT sidecar 条目，以及 **`.scripts\` 的共享清单白名单**，见下"`.scripts\` 只入库两个清单"）
- `app_rtt_log.h` + `rtt\segger_rtt_stub.{h,c}` + `rtt\rtt_config.h`（仅当 `05_Documentation\templates\` 存在、**且项目里没有官方 SEGGER_RTT.h** 时；见下"RTT sidecar 的条件生成"）

## `.scripts\` 只入库两个清单

`.scripts\` 是**脚本仓安装到本机的产物**（真源在 `Automated_Script_Summary`），脚本本体不入库 —— 改了脚本仓再重装即可。
随仓入库的只有两个**工程级清单**：

| 文件 | 为什么必须入库 |
|---|---|
| `.scripts\agents.imports.txt` | 团队共享的导入清单，`generate_agents.ps1` 据此内联文档到 `AGENTS.md` |
| `.scripts\scripts.manifest` | 本工程装了哪些 profile / 脚本。`update.bat` 按它同步；丢了就静默退回 legacy 硬编码清单 |

`.gitignore` 写的规则（两种风格通用，见 WORKSPACE_MANAGEMENT.md §10.5）：

```gitignore
!/.scripts          # 放行 .scripts 目录
/.scripts/*         # 但 .scripts 里的东西仍然排除
!/.scripts/agents.imports.txt   # 只放行这两个共享清单
!/.scripts/scripts.manifest
```

- **不要写成 `.scripts/`** —— 那会把两个清单一起排除，团队共享的导入清单就没了。
- `project.env.bat` / `reports\` / `backup\` 都在 `.scripts\` 下面，被 `/.scripts/*` 一并排除，不需要单独写规则。
- 白名单式 `.gitignore`（第一行 `/*`）**必须**有 `!/.scripts` 这一行：父目录被 `/*` 排除后 git 不再进入该目录，里面的 `!` 规则永远不生效。

**实现坑（已踩）**：这几行以 `!` 开头，而 cmd 的**延迟展开会把未配对的 `!` 吃掉** —— 脚本主体是 `setlocal enabledelayedexpansion`，直接 `echo !/.scripts` 写出去的是 `/.scripts`（`!` 没了），白名单规则静默失效。
所以 `:GITIGNORE_BLOCK` 整段包在 `setlocal DisableDelayedExpansion` / `endlocal` 之间（这段里没有 `!VAR!` 展开需求）。
**改这段时别把 `!` 相关的行挪到 `endlocal` 之后。**

## 项目身份自动探测

脚本在拷完脚本、准备好 `project.env.bat` 之后，会调 `03_Helper_Libraries\detect_project_ps1\detect_project.ps1` 扫描项目树，把下面这几个**派生字段**填进去：

| 字段 | 来源 |
|---|---|
| `PROJECT_NAME` | `Exe\` 目录下 `*.hex` 的文件名（去扩展名） |
| `BOARD_NAME` | 同上 |
| `IAR_PROJECT_FILE` | 同上 + `.ewp` |
| `IAR_PROJECT_SUBPATH` | 命中的 `.ewp` 相对项目根的目录 |
| `MCU_FAMILY` | `project.yct` 的 `project.family` 字段 |

多个 `.hex` 时优先选**能与项目里某个 `.ewp` 同名**的那个，并在 stdout 列出全部候选。

`project.env.bat` 已存在时**只刷新上面这 5 个字段**，其余字段（`IAR_BIN` / `JLINK_*` / `IAR_CONFIG` / `LOG_DIR` / `RTT_LOG_ENABLE` 等）一个字节都不动。回写用 ISO-8859-1 做字节级替换，用户加的中文注释不会被重新编码。

检测不到（没有 `Exe\*.hex`、没有 `project.yct`）时打 `[WARN]` 并且**不动** `project.env.bat`。

## PROJECT_ROOT 的确定

- **默认** = 脚本运行所在的目录（`%CD%`）。`.scripts\` 就建在这里。
- `project.env.bat` 里可以写 `set "PROJECT_ROOT=..."` 指向别处 —— 用于项目被移动、
  或者 `.scripts\` 放在项目树之外的情况。脚本会读它并在控制台打
  `[INFO] project.env.bat points PROJECT_ROOT at <path>`。
- 覆盖值**为空或路径不存在**时回退到默认（模板里默认就是空值，那是常态）。
- 分工：**文件拷到哪** = 脚本运行目录；**分析哪棵树**（身份探测、生成 AGENTS.md、
  RTT sidecar、`.gitignore`）= 生效后的 `PROJECT_ROOT`。

## RTT sidecar 的条件生成

RTT sidecar（`rtt\segger_rtt_stub.{h,c}` + `rtt\rtt_config.h` + `app_rtt_log.h`）是给"还没有官方 RTT"的项目用的占位实现：它不实现 SEGGER RTT 协议，RTT Viewer 看不到内容。

脚本在拷 sidecar 前先探测官方实现：

1. `for /d` 扫 `<PROJECT_ROOT>\app\*`，看哪个子目录里有 `SEGGER_RTT.h`（覆盖 `app\Rtt`、`app\Main` 等常见布局）；
2. 再看 `<PROJECT_ROOT>\rtt\SEGGER_RTT.h`（有人按旧文档把官方文件放进了 `rtt\`）。

命中任意一个就打印 `[SKIP] Official SEGGER RTT already integrated: <path>`，**不生成** `rtt\`、**不生成** `app_rtt_log.h`、**不往** `.gitignore` 写 RTT 规则。需要强制生成时加 `--force-rtt-stub`。

这样避免的正是 `GD32A511_MCAL_Verify` 上的事故：旧版无条件生成 `rtt\` stub，项目又把官方源码集成到 `app\Rtt\`，结果仓库里同时躺着 `rtt\`（重复、被 gitignore、不进镜像）和 `app\Rtt\`（官方、编译进镜像）两个 RTT 目录。

## AGENTS.md 是生成的，不是拷的

bootstrap 不再从 `05_Documentation\AGENTS_md\AGENTS.md` 拷一份空模板，而是调用
`02_Template_Management\generate_agents_bat\generate_agents.ps1` 生成。

生成器把三类信息合起来：

- **人工确认的部分** → 全在 `.scripts\project.env.bat` 的 `AGENTS_*` 字段里（项目类型、代码标准、
  额外宏/包含路径、review 范围、备注、`AGENTS_IMPORTS` 要导入的文档清单）；
- **从 IAR 工程自动读的** → Defined Symbols、包含路径、链接脚本、IAR 版本、工程分组；
- **从目录树自动读的** → 目录结构表、源码层分布、入口点、是否已集成 SEGGER RTT。

生成结果里有三段标注 `<!-- FILL:MODEL -->` 的内容（代码风格、架构与数据流、测试与验证），
需要模型读代码后填 —— 跑 `.scripts\generate_agents.bat --agent` 即可，它会把
`agents_fill_prompt.md` 经 `lib\agent_cli.ps1` 交给当前 agent CLI，提示词里指定了用 `codebase-onboarding` 技能。

`AGENTS_IMPORTS` 支持导入任意文档（例如全局的 `C:\Users\25237\.codex\AGENTS.md`），
生成时内联到末尾，标题层级自动下移一级。

生成器只覆盖"自己生成过"的文件（带 `AGENTS-GENERATED-BY` 标记）；遇到手工写的会先备份成
`AGENTS.md.<时间戳>.bak`。

## 依赖

- 仓库里 `01_Build_Automation` / `02_Template_Management` / `03_Helper_Libraries` / `04_File_Watcher` / `05_Documentation` 分类下的源
- `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` 作为启动配置
- `03_Helper_Libraries\detect_project_ps1\detect_project.ps1` 做项目身份探测

## 它**不**做的事

- **不会**替你编辑 `project.env.bat`。你得自己填路径（`IAR_BIN`、`JLINK_BIN`、`JLINK_DEVICE` 等）。
- **不会**填 `AGENTS.md` 里的 `[FILL ...]` 占位符。看 [05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md](../../05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md)。
- **不会**自动 commit。你审完自己 `git add`。

## 已知问题

- 目标项目 `.gitignore` 风格不同（`build_logs\` 后面没反斜杠之类）时，追加会看着不一致。手动改一下。
- 脚本用 Windows `xcopy` 递归拷 `lib\`，WSL / Git Bash 不一定可用。要 bootstrap 就走 cmd 或 PowerShell。
- **每次 bootstrap 都会重新刷新 `project.env.bat` 的 5 个派生字段。** 如果你手动改了 `PROJECT_NAME` 之类，下一次 bootstrap 会覆盖回去 —— 想保留就加 `--no-sync-env`。
- 身份探测依赖 `Exe\` 这个目录名约定。镜像放在 `Output\` / `Bin\` 下的项目检测不到，会打 `[WARN]` 并保留示例值。
- `rtt\` 和 `app_rtt_log.h` 只在 stub sidecar **真的生成了**时写进 `.gitignore`，而且用 `/rtt/`、`/app_rtt_log.h` 锚定仓库根。不锚定的 `rtt/` 在 Windows 大小写不敏感下会连 `app\Rtt\` 一起忽略，把官方 SEGGER 源码挡在仓库外（`GD32A511_MCAL_Verify` 踩过，见 PITFALLS）。要把官方实现提交进仓库，就直接放进参与编译的目录（如 `app\Rtt\`），不要往 `rtt\` 里塞。
- **括号块里的 `echo` 正文不能出现未转义的 `(` / `)`。** cmd 在执行前先解析整个 `if (...) (...) else (...)` 块，未转义的括号会被当成块结构符号，触发 `. was unexpected at this time.` 之类的 parse 错误。**parse 错误会让整个 `if` 语句一行都不执行**（包括 `else` 分支），所以症状看起来跟出错的行毫无关系 —— 2026-10-27 在 `p2532_FUSA` 上就是这么表现为"前半段成功、后半段全没跑"。
  - 写法一（仓库现有风格）：`echo [OK] Refreshed ... ^(rtt_config.h was preserved^).`
  - 写法二（整段加双引号）：`echo "[OK] Refreshed ... (rtt_config.h was preserved)."`
  - 只有双引号能保护括号，反引号、撇号都不能。
  - 改完必须在临时空目录里跑一次，确认输出**以 `[DONE] Bootstrap completed.` 结尾且退出码为 0**。只看到中间的 `[OK]` 行不算跑完。

## 后续工作

- 幂等：`.scripts\project.env.bat` 已存在时永远不覆盖（现在只对这一个文件做了，其他文件仍然会覆盖）
- 加 `--dry-run` 标志，只列要拷什么
- 加 `--no-gitignore` 标志，给没有 git 的项目

## 依赖清单（复制此脚本时一起搬）

`new_project.bat` 是**分发 bootstrapper**——按定义它读整个仓库。单独复制它没意义；脚本本身就是 bundle。

要把它移植到另一台机器的 `D:\templates\` 镜像位置，整个 `Automated_Script_Summary/` 树一起 `Copy-Item -Recurse` 即可。Bootstrap 由仓库 on-disk layout 驱动。

| 槽位 | 仓库内源 | 备注 |
|---|---|---|
| 入口脚本 | `02_Template_Management/new_project_bat/new_project.bat` | 其它路径用 `%~dp0` 和 `..\..` 解析 |
| 脚本清单（必填） | `script_manifest.json` | 定义 scripts / profiles / requires；按 `--profile` 解析部署清单 |
| 清单工具（必填） | `02_Template_Management/script_manifest_tools/manifest_tools.ps1` | 解析 profile、拷贝脚本、写 `.scripts\scripts.manifest` |
| 必填模板源（运行时检查） | 见下表 | 缺文件时打印 `[ERROR] Required template file missing` 然后 exit 1 |

**脚本读到的模板源（按脚本自身常量）**

| 模板源路径（相对仓库根） | 部署到目标项目的位置 |
|---|---|
| `01_Build_Automation/build_bat/build.bat` | `.scripts\build.bat` |
| `01_Build_Automation/fix_build_bat/fix_build.bat` | `.scripts\fix_build.bat` |
| `01_Build_Automation/flash_bat/flash.bat` | `.scripts\flash.bat` |
| `03_Helper_Libraries/common_bat/common.bat` | `.scripts\lib\common.bat` |
| `03_Helper_Libraries/agent_cli_ps1/agent_cli.ps1` | `.scripts\lib\agent_cli.ps1` |
| `03_Helper_Libraries/rtt_conf_check_ps1/rtt_conf_check.ps1` | `.scripts\lib\rtt_conf_check.ps1` |
| `03_Helper_Libraries/prune_logs_ps1/prune_logs.ps1` | `.scripts\lib\prune_logs.ps1` |
| `05_Documentation/templates/agents.imports.txt` | `.scripts\agents.imports.txt`（仅在还不存在时） |
| `03_Helper_Libraries/detect_project_ps1/detect_project.ps1` | 不部署 —— 只在 bootstrap 时从模板侧调用 |
| `04_File_Watcher/auto_build_watcher_ps1/auto_build_watcher.ps1` | `.scripts\auto_build_watcher.ps1` |
| `02_Template_Management/update_bat/update.bat` | `.scripts\update.bat` |
| `02_Template_Management/generate_agents_bat/generate_agents.bat` | `.scripts\generate_agents.bat` |
| `02_Template_Management/generate_agents_bat/generate_agents.ps1` | `.scripts\generate_agents.ps1` |
| `02_Template_Management/generate_agents_bat/agents_template.md` | `.scripts\agents_template.md` |
| `02_Template_Management/generate_agents_bat/agents_fill_prompt.md` | `.scripts\agents_fill_prompt.md` |
| `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `.scripts\project.env.bat`（仅在还不存在时） |
| `02_Template_Management/generate_agents_bat/generate_agents.ps1` | 不部署 —— bootstrap 时从模板侧调用 |
| `02_Template_Management/generate_agents_bat/agents_template.md` | `.scripts\agents_template.md` |
| `02_Template_Management/generate_agents_bat/agents_fill_prompt.md` | `.scripts\agents_fill_prompt.md` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `cmd.exe` | Windows 默认 | 脚本宿主、`xcopy`、`choice`、`findstr` |

**移植命令（PowerShell，在新模板根跑）**

```powershell
# 镜像整个仓库到新位置
Copy-Item -Path "D:\working_file\WorkSpace\scripts\Automated_Script_Summary" `
          -Destination "D:\new-template-location\" -Recurse -Force
```

bootstrap 目标（新项目）**不**属于 bundle——它由对目标跑这个脚本时创建。

## 移植后验证

```bat
REM 1. 确认 21 个模板源都在共享仓库里
for %%F in (
    "01_Build_Automation\build_bat\build.bat"
    "01_Build_Automation\fix_build_bat\fix_build.bat"
    "01_Build_Automation\flash_bat\flash.bat"
    "03_Helper_Libraries\common_bat\common.bat"
    "03_Helper_Libraries\agent_cli_ps1\agent_cli.ps1"
    "03_Helper_Libraries\detect_project_ps1\detect_project.ps1"
    "05_Documentation\templates\agents.imports.txt"
    "04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1"
    "02_Template_Management\update_bat\update.bat"
    "02_Template_Management\generate_agents_bat\generate_agents.bat"
    "02_Template_Management\generate_agents_bat\generate_agents.ps1"
    "02_Template_Management\generate_agents_bat\agents_template.md"
    "02_Template_Management\generate_agents_bat\agents_fill_prompt.md"
    "06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"
) do (
    if not exist "%%~F" echo MISSING %%~F
)

REM 2. 烟囱测试：在一个干净项目上跑一次
mkdir C:\bootstrap-smoke
cd C:\bootstrap-smoke
"D:\path\to\repo\02_Template_Management\new_project_bat\new_project.bat"
dir .scripts                                  REM 入口、helper、env 都在
type .gitignore | findstr "project.env.bat"    REM .gitignore 行存在
type .gitignore | findstr "rtt/"               REM RTT sidecar 被忽略（锚定后的 /rtt/）
dir rtt                                        REM stub 三件套在

REM 2b. 官方 RTT 已集成的项目：不该再出 rtt\
mkdir C:\bootstrap-smoke-official\app\Rtt
echo.> C:\bootstrap-smoke-official\app\Rtt\SEGGER_RTT.h
cd C:\bootstrap-smoke-official
"D:\path\to\repo\02_Template_Management\new_project_bat\new_project.bat" --no-sync-env
REM 期望：控制台出现 [SKIP] Official SEGGER RTT already integrated
REM 期望：dir rtt 报"找不到文件"，dir app_rtt_log.h 同样不存在
```

REM 3. 身份探测确实生效（在一个真实项目里跑）
"D:\path\to\repo\02_Template_Management\new_project_bat\new_project.bat"
type .scripts\project.env.bat | findstr "PROJECT_NAME="
REM 期望：PROJECT_NAME 已经被改成项目真实名字，不是示例里的 Flexcan_Wakeup_Demo

见 `update_scripts.bat`（给已存在项目重做同样拷贝清单）、`01_Build_Automation/` 与 `02_Template_Management/` 下的所有 entry（它们是被分发的文件）。

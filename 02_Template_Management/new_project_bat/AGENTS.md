# AGENTS.md — new_project.bat

## 用途

引导一个新项目接入 Codex 自动化。把核心脚本（`build` / `fix_build` / `flash` / `lib/` / 报告包装 / watcher）拷到目标项目的 `.scripts\`，从示例创建一份 `project.env.bat`，拷 `AGENTS.md`，更新 `.gitignore`，以及把 RTT 模板（`app_rtt_log.h` + `rtt\*`）拷到项目根（前提是仓库里有这些模板）。

## 调用方式

在**新项目**根目录：

```bat
C:\path\to\template\new_project.bat
```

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

- `.scripts\build.bat` — 从模板拷
- `.scripts\fix_build.bat` — 从模板拷
- `.scripts\flash.bat` — 从模板拷
- `.scripts\lib\common.bat` — 从模板拷
- `.scripts\daily_report.bat` / `weekly_report.{bat,ps1}` / `monthly_report.{bat,ps1}` — 从模板拷
- `.scripts\auto_build_watcher.ps1` — 从模板拷
- `.scripts\update.bat` — 从模板拷
- `.scripts\project.env.bat` — 从 `project.env.bat.example` 创建（如果还没有）
- `AGENTS.md`（项目根）— 从模板拷（如果还没有）
- `.gitignore` — 更新（加 `project.env.bat` / `build_logs\` / `flash_logs\` / `.scripts\reports\` / `.scripts\backup\`）
- `app_rtt_log.h` + `rtt\segger_rtt_stub.{h,c}` + `rtt\rtt_config.h`（仅当 `05_Documentation\templates\` 存在时）

## 依赖

- 仓库里 `01_Build_Automation` / `02_Template_Management` / `03_Helper_Libraries` / `04_File_Watcher` / `05_Documentation` 分类下的源
- `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` 作为启动配置

## 它**不**做的事

- **不会**替你编辑 `project.env.bat`。你得自己填路径（`IAR_BIN`、`JLINK_BIN`、`JLINK_DEVICE` 等）。
- **不会**填 `AGENTS.md` 里的 `[FILL ...]` 占位符。看 [05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md](../../05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md)。
- **不会**自动 commit。你审完自己 `git add`。

## 已知问题

- 目标项目 `.gitignore` 风格不同（`build_logs\` 后面没反斜杠之类）时，追加会看着不一致。手动改一下。
- 脚本用 Windows `xcopy` 递归拷 `lib\`，WSL / Git Bash 不一定可用。要 bootstrap 就走 cmd 或 PowerShell。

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
| 必填模板源（运行时检查） | 见下表 | 缺文件时打印 `[ERROR] Required template file missing` 然后 exit 1 |

**脚本读到的模板源（按脚本自身常量）**

| 模板源路径（相对仓库根） | 部署到目标项目的位置 |
|---|---|
| `01_Build_Automation/build_bat/build.bat` | `.scripts\build.bat` |
| `01_Build_Automation/fix_build_bat/fix_build.bat` | `.scripts\fix_build.bat` |
| `01_Build_Automation/flash_bat/flash.bat` | `.scripts\flash.bat` |
| `03_Helper_Libraries/common_bat/common.bat` | `.scripts\lib\common.bat` |
| `02_Template_Management/daily_report_bat/daily_report.bat` | `.scripts\daily_report.bat` |
| `02_Template_Management/weekly_report_bat/weekly_report.bat` | `.scripts\weekly_report.bat` |
| `02_Template_Management/weekly_report_bat/weekly_report.ps1` | `.scripts\weekly_report.ps1` |
| `02_Template_Management/monthly_report_bat/monthly_report.bat` | `.scripts\monthly_report.bat` |
| `02_Template_Management/monthly_report_bat/monthly_report.ps1` | `.scripts\monthly_report.ps1` |
| `04_File_Watcher/auto_build_watcher_ps1/auto_build_watcher.ps1` | `.scripts\auto_build_watcher.ps1` |
| `02_Template_Management/update_bat/update.bat` | `.scripts\update.bat` |
| `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `.scripts\project.env.bat`（仅在还不存在时） |
| `05_Documentation/AGENTS_md/AGENTS.md` | 项目根 `AGENTS.md`（仅在还不存在时） |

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
REM 1. 确认 12 个模板源都在共享仓库里
for %%F in (
    "01_Build_Automation\build_bat\build.bat"
    "01_Build_Automation\fix_build_bat\fix_build.bat"
    "01_Build_Automation\flash_bat\flash.bat"
    "03_Helper_Libraries\common_bat\common.bat"
    "02_Template_Management\daily_report_bat\daily_report.bat"
    "02_Template_Management\weekly_report_bat\weekly_report.bat"
    "02_Template_Management\weekly_report_bat\weekly_report.ps1"
    "02_Template_Management\monthly_report_bat\monthly_report.bat"
    "02_Template_Management\monthly_report_bat\monthly_report.ps1"
    "04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1"
    "02_Template_Management\update_bat\update.bat"
    "06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"
    "05_Documentation\AGENTS_md\AGENTS.md"
) do (
    if not exist "%%~F" echo MISSING %%~F
)

REM 2. 烟囱测试：在一个干净项目上跑一次
mkdir C:\bootstrap-smoke
cd C:\bootstrap-smoke
"D:\path\to\repo\02_Template_Management\new_project_bat\new_project.bat"
dir .scripts                                  REM 入口、helper、env 都在
type .gitignore | findstr "project.env.bat"    REM .gitignore 行存在
```

见 `update_scripts.bat`（给已存在项目重做同样拷贝清单）、`01_Build_Automation/` 与 `02_Template_Management/` 下的所有 entry（它们是被分发的文件）。

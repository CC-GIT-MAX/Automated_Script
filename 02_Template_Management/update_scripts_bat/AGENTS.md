# AGENTS.md — update_scripts.bat

## 用途

模板到项目同步的核心。检测模板和目标项目之间哪些文件不一样，可选地备份，然后拷新版本过来。

**真正干活的脚本**就是这个；项目里的 `.scripts\update.bat` 是调用它的薄包装。

**Manifest 模式**：如果项目里有 `.scripts\scripts.manifest`（由 `new_project.bat --profile ...` 生成），
本脚本会改调 `02_Template_Management\script_manifest_tools\manifest_tools.ps1 -Action Sync`，
只同步清单里的脚本及 `requires` 依赖闭包，不再使用下面的 legacy 硬编码清单；没有该清单的旧项目继续走 legacy 清单。

## 调用方式

```bat
C:\path\to\template\update_scripts.bat                 REM dry-run
C:\path\to\template\update_scripts.bat --apply         REM apply
C:\path\to\template\update_scripts.bat --apply --no-backup   REM CI 模式
```

必须在**目标项目根目录**跑（用 `%CD%`）。

## 输入

- 当前工作目录 = 目标项目根
- `TEMPLATE_DIR`（由包装 `update.bat` 设置，或自动检测为 `%~dp0`）

## 输出

- 控制台显示每个被跟踪文件的 `[SAME]` / `[DIFF]` / `[NEW]` 状态
- `.scripts\backup\<TIMESTAMP>\` — 即将被覆盖的文件的备份
- `.scripts\` 里的文件被更新

## 管理的文件（硬编码显式列表）

| 模板源 | 项目目标 |
|---|---|
| `build.bat` | `.scripts\build.bat` |
| `flash.bat` | `.scripts\flash.bat` |
| `rtt_logger.bat` | `.scripts\rtt_logger.bat` |
| `lib\rtt_logger.ps1` | `.scripts\lib\rtt_logger.ps1` |
| `lib\rtt_conf_check.ps1` | `.scripts\lib\rtt_conf_check.ps1` |
| `lib\agent_cli.ps1` | `.scripts\lib\agent_cli.ps1` |
| `generate_agents.bat` | `.scripts\generate_agents.bat` |
| `generate_agents.ps1` | `.scripts\generate_agents.ps1` |
| `agents_template.md` | `.scripts\agents_template.md` |
| `agents_fill_prompt.md` | `.scripts\agents_fill_prompt.md` |
| `fix_build.bat` | `.scripts\fix_build.bat` |
| `lib\common.bat` | `.scripts\lib\common.bat` |
| `lib\prune_logs.ps1` | `.scripts\lib\prune_logs.ps1` |
| `lib\jlink_result.ps1` | `.scripts\lib\jlink_result.ps1` |
| `lib\jlink_run.ps1` | `.scripts\lib\jlink_run.ps1` |
| `lib\jlink_inject.ps1` | `.scripts\lib\jlink_inject.ps1` |
| `lib\iar_log_check.ps1` | `.scripts\lib\iar_log_check.ps1` |
| `auto_build_watcher.ps1` | `.scripts\auto_build_watcher.ps1` |

共 **18** 个文件（legacy 清单；带 `scripts.manifest` 的新项目走 manifest 模式，按项目选定脚本同步）。`.scripts\update.bat` **不在**清单里 —— 它含 per-machine 的
`TEMPLATE_DIR`，且运行中自覆盖有风险；模板更新 `update.bat` 时需要手工复制到项目 `.scripts\`。
`.scripts\agents.imports.txt` 是团队可编辑清单，也**不在**同步覆盖清单里（`new_project.bat` 只在缺失时创建）。
报告套件（`daily_report.bat` / `weekly_report.*` / `monthly_report.*`）、`lib\jlink_device.ps1`
保留在模板仓作为**可选工具**，但不在默认部署/同步清单里，需要时手工复制。

## 自检：比对条数必须和受管文件数一致

脚本在比对阶段和应用阶段各数一次处理过的文件数：

- **期望值**从环境变量算出来 —— `(Get-ChildItem Env: | Where-Object { $_.Name -like 'FILE_*_DST' }).Count`。
  它从**同一批 `FILE_*_DST` 变量**推导，不是第二份手工维护的清单，所以不会和上面的表脱节。
- **实际值**由 `:CHECK_ONE` / `:APPLY_ONE` 里的 `set /a` 计数器累加。

两个数对不上就 `[FAIL]` 并**拒绝报数**、退出码 1。

为什么需要它：cmd 在 LF 行尾的批处理文件里用字节偏移跟踪位置，`call :label`
返回后会跳到**错误的行**，于是比对阶段会**静默跳过或重复**几条 ——
"Summary: N to update" 会是错的，而退出码还是 0。
行尾改成 CRLF 之后这类问题不再发生（见 `_tracking/PITFALLS.md` entry 34），
但自检留着做第二道防线：**万一控制流再出问题，要响亮地失败，不能报个错的数字。**

## 这个文件必须是 CRLF

cmd.exe 用字节偏移跟踪批处理文件的位置，偏移算术假定行尾是 CRLF。
**LF-only 的 `.bat` 里，`call :label` / `goto :EOF` 会跳到错误的行**，
表现为：状态行数对不上、个别文件消失、结论行打印两遍、退出码仍是 0。

仓库根的 `.gitattributes` 用 `*.bat text eol=crlf` 钉死了这一条。
**不要手工把 `.bat` 改回 LF。**

## 保留的文件（永不覆盖）

- `.scripts\project.env.bat`（per-project 配置）
- `.scripts\agents.imports.txt`（团队导入清单，内容由项目维护）
- `.scripts\update.bat`（wrapper 本体，运行中不自覆盖）
- 任何 `.scripts\` 里不在管理清单的文件

## 为什么要显式列文件清单？

我们**不**扫模板目录，原因：

- `for %%F in (...)` + `%%~pF` 会剥掉盘符，断 `if` 比较
- 自动发现嵌套文件很脆弱
- 硬编码清单可审计

## 把新文件加到同步清单

打开本脚本，找这 4 对段：

1. 变量定义：`set "FILE_NEW_SRC=..."` 和 `set "FILE_NEW_DST=..."`
2. 扫描段：`call :CHECK_ONE "%FILE_NEW_SRC%" "%FILE_NEW_DST%" "new.bat"`
3. 应用段：`call :APPLY_ONE "%FILE_NEW_SRC%" "%FILE_NEW_DST%" "new.bat"`
4. 备份段：加一行 `if exist ... copy /Y ...`
5. 更新本 AGENTS.md 的 `管理的文件` 段

## 已知问题

- 哈希比较走 PowerShell helper（`lib\compare_hash.ps1`），每次启动加 ~200ms 延迟。8 个文件可接受。
- `--no-backup` 在生产环境危险。只在 CI 用。

## 后续工作

- 通过配置文件支持更多文件（例如 `template_files.txt` 列出要同步什么）
- 加 `--diff` 模式，打印 git-diff 风格的输出

## 依赖清单（复制此脚本时一起搬）

`update_scripts.bat` 是**模板到项目的同步引擎**。它恰好读一个 helper（`compare_hash.ps1`）和 `new_project.bat` 部署的同一份管理脚本。

| 槽位 | 仓库内源 | 运行时路径（从共享模板调时） |
|---|---|---|
| 入口脚本 | `02_Template_Management/update_scripts_bat/update_scripts.bat` | `<TEMPLATE_DIR>\update_scripts.bat` |
| 哈希 helper（必填） | `03_Helper_Libraries/compare_hash_ps1/compare_hash.ps1` | `<TEMPLATE_DIR>\..\..\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1`（由 `%~dp0\..\..\...` 解析） |
| 17 个受管源文件（按显式清单读） | 见上方「管理的文件」表；模板源表见下 | -- |

**脚本读到的模板源（按脚本自身 `%FILE_*_SRC%` 变量）**

| 模板源路径（从 `update_scripts.bat` 所在目录解析） |
|---|
| `..\..\01_Build_Automation\build_bat\build.bat` |
| `..\..\01_Build_Automation\flash_bat\flash.bat` |
| `..\..\01_Build_Automation\rtt_logger_bat\rtt_logger.bat` |
| `..\..\03_Helper_Libraries\rtt_logger_ps1\rtt_logger.ps1` |
| `..\..\03_Helper_Libraries\rtt_conf_check_ps1\rtt_conf_check.ps1` |
| `..\..\03_Helper_Libraries\agent_cli_ps1\agent_cli.ps1` |
| `..\generate_agents_bat\generate_agents.bat` |
| `..\generate_agents_bat\generate_agents.ps1` |
| `..\generate_agents_bat\agents_template.md` |
| `..\generate_agents_bat\agents_fill_prompt.md` |
| `..\..\01_Build_Automation\fix_build_bat\fix_build.bat` |
| `..\..\03_Helper_Libraries\common_bat\common.bat` |
| `..\..\03_Helper_Libraries\prune_logs_ps1\prune_logs.ps1` |
| `..\..\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1` |
| `..\..\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1` |
| `..\..\03_Helper_Libraries\jlink_inject_ps1\jlink_inject.ps1` |
| `..\..\03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1` |
| `..\..\04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1` |

> 报告套件（daily/weekly/monthly）、`lib\jlink_device.ps1` 仍保留在模板仓作为可选工具，
> 但不在 `update_scripts.bat` 的显式清单里，不会被默认同步/重装。

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows | 调 `compare_hash.ps1` |
| `cmd.exe` | Windows 默认 | 脚本宿主、`copy /Y`、`dir /b /od /a-d` |

**移植命令（cmd，从将拥有共享模板的机器跑）**

```bat
REM 入口脚本和它的哈希 helper 是你唯一需要的文件；
REM 管理源文件按相对路径读，所以**必须**保留仓库目录结构（不要拍平到单层）。
mkdir D:\my-template
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\update_scripts_bat\update_scripts.bat" D:\my-template\update_scripts.bat
REM 哈希 helper 必须放在脚本预期的相对路径：
mkdir D:\my-template\03_Helper_Libraries\compare_hash_ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1" D:\my-template\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1
```

如果镜像整个仓库（`Copy-Item -Recurse`），所有相对路径自动解析——这是**首选**移植方式。

## 移植后验证

```bat
REM 1. 两个文件都在预期的相对位置
dir <TEMPLATE_DIR>\update_scripts.bat
dir <TEMPLATE_DIR>\..\..\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1

REM 2. 在一个临时项目上跑 dry-run
mkdir C:\sync-smoke
cd C:\sync-smoke
mkdir .scripts
"<TEMPLATE_DIR>\update_scripts.bat"                  REM dry-run；每个文件应该有 SAME/DIFF/NEW
"<TEMPLATE_DIR>\update_scripts.bat" --apply          REM 拷到 .scripts\
dir .scripts                                          REM build.bat / fix_build.bat 等存在
dir .scripts\lib                                       REM common.bat 存在
```

见 `compare_hash.ps1`（被 `powershell` 调的 helper）、`update.bat`（指向本脚本的薄包装）、`new_project.bat`（用同一份管理文件清单）。

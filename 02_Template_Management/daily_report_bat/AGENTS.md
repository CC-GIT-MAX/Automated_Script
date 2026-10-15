# AGENTS.md — daily_report.bat

## 用途

为当前项目生成一份单日工作报告，落到 `.scripts\reports\daily\YYYY-MM-DD.md`。预填日期、项目名、MCU 家族、作者，以及带分节标题（Done / In Progress / Blocked / Tomorrow / Notes）的模板。用户随后编辑文件填内容。

它是 `weekly_report.bat` 和 `monthly_report.bat` 合成周/月报的**真实来源**。

## 调用方式

```bat
.scripts\daily_report                       REM 创建今天的日报
.scripts\daily_report 2026-07-13            REM 创建指定日期的日报
.scripts\daily_report --regen               REM 重新生成今天的日报
.scripts\daily_report --append "fixed UART"  REM 追加一行到今天的日报
```

跑完后会用默认编辑器（Notepad）打开文件，用户立刻可以编辑。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 成功 |
| 3 | reports 目录不可写 |
| 99 | common.bat loader 失败 |

## 输入

- `.scripts\project.env.bat` —— 项目身份（`PROJECT_NAME` / `MCU_FAMILY`）
- 可选日期参数 `YYYY-MM-DD`
- 可选 `--regen` / `--append "<text>"` 标志

## 输出

- `.scripts\reports\daily\YYYY-MM-DD.md` —— 日报文件
- stdout 上的指令 / 状态

## 依赖

- `lib\common.bat`（项目 env loader）
- PowerShell 在 PATH（日期格式）
- NOTEPAD 或默认文本编辑器（创建后 `start ""`）

## 已知问题

- 脚本**不**自动检测 git commits（旧版有，解析器太脆弱被砍了）。用 `--append` 手动加。
- 脚本**不** commit 任何东西；审完自己 commit。
- `--append` 在文件末尾**没**换行时不会先写换行。要追加时自己先空一行。

## 自定义模板

打开 `daily_report.bat` 找 `:WRITE_FILE` 段（接近文件末尾）。改分节标题和占位符。**保持分节名稳定**——`weekly_report.bat` 和 `monthly_report.bat` 在合成时会找 `## Done` / `## In Progress` / `## Blocked / Risks` / `## Tomorrow''s Plan` 这些 pattern。

## 后续工作

- 从 J-Link RTT / 串口日志自动填（读最近一份日志）
- 从 PR 列表自动填（`gh pr list --author @me`）
- 钩到 `auto_build_watcher.ps1`，build 通过 / 失败时盖一个时间戳到日报
- 加 `--interactive` 模式，逐节问用户填什么

## 依赖清单（复制此脚本时一起搬）

要在新项目里用 `daily_report.bat`，复制下面的文件。它是自包含纯批处理脚本，没有 `.ps1` 配套。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `02_Template_Management/daily_report_bat/daily_report.bat` | `<PROJECT_ROOT>\.scripts\daily_report.bat` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 项目配置（必填） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `<PROJECT_ROOT>\.scripts\project.env.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+（Windows 默认） | 日期验证正则与 today() |
| `cmd.exe` | Windows 默认 | 脚本宿主 |
| 默认文本编辑器 | Notepad（或其它设为默认的） | 创建后打开日报 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\daily_report_bat\daily_report.bat" .scripts\daily_report.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat"                 .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"   .scripts\project.env.bat
```

## 移植后验证

```bat
test -f .scripts\daily_report.bat    REM 入口脚本存在
test -f .scripts\lib\common.bat      REM env loader 存在
test -f .scripts\project.env.bat     REM 项目身份变量已设
.scripts\daily_report                REM 创建 .scripts\reports\daily\<今天>.md
.scripts\daily_report 2026-07-15     REM 显式日期能跑
.scripts\daily_report --regen        REM 覆盖标志能跑
.scripts\daily_report --append "smoke-test entry"   REM append 标志能跑
dir .scripts\reports\daily           REM 至少一个 .md 文件存在
```

见 `common.bat`（env loader）、`weekly_report.bat` + `weekly_report.ps1`（读 daily 输出）、`monthly_report.bat` + `monthly_report.ps1`。

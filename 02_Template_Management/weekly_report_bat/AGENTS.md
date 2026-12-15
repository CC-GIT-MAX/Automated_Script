# AGENTS.md — weekly_report.bat

## 用途

薄批处理包装，调配套的 `weekly_report.ps1` PowerShell 脚本。收集日期范围内的日报，合成一份周报（管理层友好的：Done / In Progress / Blockers / Plan / Statistics）。

这是**取代手写飞书周报**的机制。周五下午跑一遍，review 输出，copy-paste 到飞书。

## 调用方式

```bat
.scripts\weekly_report                              REM 本周（周一到周日）
.scripts\weekly_report --from 2026-07-06 --to 2026-07-12   显式日期范围
.scripts\weekly_report --no-agent                   跳过 agent，只用手动模板
```

默认范围是**当前 ISO 周，周一到周日**（在 PowerShell 里算，与本机 locale 无关）。

## 这个目录里的文件

| 文件 | 用途 |
|---|---|
| `weekly_report.bat` | 批处理包装（你调它） |
| `weekly_report.ps1` | PowerShell 脚本（干活的） |
| `AGENTS.md` | 本文件 |

PowerShell 脚本负责：

- 日期运算（当前周周一）
- 文件过滤（哪些 daily 落在范围内）
- agent 调用（如果可用）
- 报告拼装（header + 合成 body + 源 daily 内容）
- 写文件

## 为什么要 PowerShell 配套？

之前的纯批处理版遇到严重 cmd 解析器问题：

- 嵌套 `if / for / goto` 在 `>` 重定向块里
- `findstr /R` 的 `$` / `\` 正则处理
- delayed-expansion 与 `if` 求值

PowerShell 配套让脚本**可靠得多**，代价多一个解释器跳转。批处理包装只是胶水。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 成功 |
| 99 | common.bat loader 失败 |
| 3 | 日期参数无效 |
| 其它 | PowerShell 报错 |

## 输入

- `.scripts\project.env.bat`（通过 `lib\common.bat`）
- `.scripts\reports\daily\*.md`（要被合成的 daily）
- `--from YYYY-MM-DD --to YYYY-MM-DD`（可选）
- `--no-agent`（可选，跳过 agent 合成）

## 输出

- `.scripts\reports\weekly\weekly_<FROM>_to_<TO>.md`

## 依赖

- `lib\common.bat`（env loader）
- `lib\agent_cli.ps1`（调用当前 harness 的 agent CLI；除非传 `--no-agent`）
- PowerShell 5.1+（Windows 自带）

## Agent 调用方式

```
lib\agent_cli.ps1 -ProjectRoot <PROJECT_ROOT> -Sandbox read-only ^
  -Prompt "Read the file at <TMP_INPUT> and synthesize a weekly report in Markdown.
   Write ONLY the synthesized report to stdout..."
```

由 `agent_cli.ps1` 按当前 harness 拼出对应 CLI 命令（MiniMax Code → `mcode exec`，Codex → `codex exec`，Claude → `claude -p`，DeepSeek Harness → `dsh headless`）。prompt 限定 agent **只输出到 stdout**，所以合成结果能干净地重定向。

## 回退行为

agent CLI 不可用、返回非零、或没产出输出时，脚本回退到**手动模板**（带 `## Done This Week` / `## In Progress` 这种占位符）。用户自己填。即使没有 agent CLI 也能用。

## 已知问题

- 默认 Mon-Sun 假设 ISO 周。如果公司用 Sun-Sat（美国）传 `--from` / `--to`。
- agent 偶尔返回 exit 0 但 stdout 是空。脚本同时检查文件存在 + 内容。
- 源 daily 段在 `## Source:` 下 append 便于审计，文件会比典型报告长。要分享时把 source 段删掉。

## 编辑 `.ps1`

要改 prompt、分节标题或合成行为，编辑 `weekly_report.ps1`。批处理包装不用动。

## 后续工作

- 加 `--feishu` 模式直接发到飞书 webhook
- 加 `--out file.md` 写到自定义位置
- 加统计：每个大类的工时（需要时间追踪集成）

## 依赖清单（复制此脚本时一起搬）

`weekly_report.bat` 是薄包装；真活是同目录的 `weekly_report.ps1`。两个文件要一起走。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `02_Template_Management/weekly_report_bat/weekly_report.bat` | `<PROJECT_ROOT>\.scripts\weekly_report.bat` |
| 配套 worker（必填） | `02_Template_Management/weekly_report_bat/weekly_report.ps1` | `<PROJECT_ROOT>\.scripts\weekly_report.ps1` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| agent CLI helper（可选，`--no-agent` 之外需要） | `03_Helper_Libraries/agent_cli_ps1/agent_cli.ps1` | `<PROJECT_ROOT>\.scripts\lib\agent_cli.ps1` |
| 项目配置（必填） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `<PROJECT_ROOT>\.scripts\project.env.bat` |
| 输入数据 | `.scripts\reports\daily\YYYY-MM-DD.md` | （由 `daily_report.bat` 产生） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows（`$PSVersionTable.PSVersion`） | 跑配套 `.ps1` |
| 当前 harness 的 agent CLI（`mcode`/`codex`/`claude`/`dsh`） | 可选；`agent_cli.ps1 -CheckOnly` | 合成周报摘要 |
| `cmd.exe` | Windows 默认 | 脚本宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\weekly_report_bat\weekly_report.bat" .scripts\weekly_report.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\weekly_report_bat\weekly_report.ps1" .scripts\weekly_report.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat"                .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"  .scripts\project.env.bat
```

## 移植后验证

```bat
test -f .scripts\weekly_report.bat   REM 包装存在
test -f .scripts\weekly_report.ps1   REM 配套存在；同目录
test -f .scripts\lib\common.bat      REM env loader 存在
test -f .scripts\project.env.bat     REM 项目身份已设
.scripts\daily_report 2026-07-13     REM 至少先造一份 daily
.scripts\weekly_report --no-agent --from 2026-07-13 --to 2026-07-13   REM 模板路径能跑
.scripts\weekly_report --no-agent   REM 默认范围（Mon-Sun）能跑
dir .scripts\reports\weekly          REM 输出 markdown 已写
```

见 `daily_report.bat`（产生输入数据）、`common.bat`（env loader）、`monthly_report.bat` + `monthly_report.ps1`（下一步聚合）。

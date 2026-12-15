# AGENTS.md — monthly_report.bat

## 用途

薄批处理包装，调配套的 `monthly_report.ps1` PowerShell 脚本。把日期范围内的日报 + 周报喂给当前 harness 的 agent CLI（经 `lib\agent_cli.ps1`），合成一份**月**管理报告。agent 不可用或失败时回退到手动模板。

## 调用方式

```bat
.scripts\monthly_report                          REM 本月
.scripts\monthly_report 2026-07                  显式月份（YYYY-MM）
.scripts\monthly_report --from 2026-07-01 --to 2026-07-31   显式范围
.scripts\monthly_report --no-agent               跳过 agent，只用手动模板
```

传 `2026-07` 时脚本自动算 `--from 2026-07-01` 和 `--to 2026-07-31`（通过 PowerShell `AddMonths(1).AddDays(-1)` 正确处理 28/29/30/31 天的月）。

## 这个目录里的文件

| 文件 | 用途 |
|---|---|
| `monthly_report.bat` | 批处理包装（你调它） |
| `monthly_report.ps1` | PowerShell 脚本（干活的） |
| `AGENTS.md` | 本文件 |

## 为什么要 PowerShell 配套？

和 `weekly_report.bat` 同样的原因：纯批处理版遇到严重的解析器问题（嵌套 `if / for / goto` 在 `>` 重定向块里）。PowerShell 对这种工作更可靠。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 成功 |
| 3 | 日期参数无效 |
| 99 | common.bat loader 失败 |
| 其它 | PowerShell 报错 |

## 输入

- `.scripts\project.env.bat`（通过 `lib\common.bat`）
- `.scripts\reports\daily\*.md`（必须有）
- `.scripts\reports\weekly\*.md`（可选，存在则包含）
- `YYYY-MM` 参数 或 `--from` / `--to`

## 输出

- `.scripts\reports\monthly\monthly_YYYY-MM.md`

## 数据流

```
daily/*.md  --+                              +-- output.md (header + body)
              |                              |
weekly/*.md --+--> monthly_report.ps1 --(agent 或手动模板)--> +-- ## Source: (源条目 append)
```

## Agent 调用方式

```
lib\agent_cli.ps1 -ProjectRoot <PROJECT_ROOT> -Sandbox read-only ^
  -Prompt "Read the file at <TMP_INPUT> and synthesize a monthly report in Markdown.
   Write ONLY the synthesized report to stdout..."
```

由 `agent_cli.ps1` 按当前 harness 拼出对应 CLI 命令（MiniMax Code → `mcode exec`，Codex → `codex exec`，Claude → `claude -p`，DeepSeek Harness → `dsh headless`）。

期望的分节标题是：`Executive Summary`、`Major Accomplishments`、`In-Progress Initiatives`、`Blockers and Risks`、`Statistics`、`Trends and Observations`、`Plan for Next Month`。

## 回退行为

和 `weekly_report.bat` 一样：agent 不可用 / 返回非零 / 没产出时，脚本写手动模板带占位符。报告还能用——只是没合成。

## 已知问题

- 如果范围内 daily 和 weekly 都不存在，手动模板生成但为空。脚本**不**中止。
- `## Source: Weekly Reports` 段可能和 daily 内容重叠（因为周报已含 daily）。分享前修一下。
- 月份范围按**服务器本地时区**，不是项目的时区。跨时区时传 `--from` / `--to`。

## 编辑 `.ps1`

要改 prompt、分节标题或合成行为，编辑 `monthly_report.ps1`。批处理包装不用动。

## 后续工作

- 从月报统计自动画趋势图
- 加 `--no-source` 标志，跳过源条目 append 让分享更干净
- 加项目对比模式，跨项目生成月报汇总

## 依赖清单（复制此脚本时一起搬）

`monthly_report.bat` 是薄包装；真活是同目录的 `monthly_report.ps1`。两个文件要一起走。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `02_Template_Management/monthly_report_bat/monthly_report.bat` | `<PROJECT_ROOT>\.scripts\monthly_report.bat` |
| 配套 worker（必填） | `02_Template_Management/monthly_report_bat/monthly_report.ps1` | `<PROJECT_ROOT>\.scripts\monthly_report.ps1` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| agent CLI helper（可选，`--no-agent` 之外需要） | `03_Helper_Libraries/agent_cli_ps1/agent_cli.ps1` | `<PROJECT_ROOT>\.scripts\lib\agent_cli.ps1` |
| 项目配置（必填） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `<PROJECT_ROOT>\.scripts\project.env.bat` |
| 输入数据 | `.scripts\reports\daily\*.md` 和 `weekly\*.md` | （由上游产生） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows | 跑配套 `.ps1`（日期运算、聚合） |
| 当前 harness 的 agent CLI（`mcode`/`codex`/`claude`/`dsh`） | 可选；`agent_cli.ps1 -CheckOnly` | 合成月报摘要 |
| `cmd.exe` | Windows 默认 | 脚本宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\monthly_report_bat\monthly_report.bat" .scripts\monthly_report.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\monthly_report_bat\monthly_report.ps1" .scripts\monthly_report.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat"                  .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"    .scripts\project.env.bat
```

## 移植后验证

```bat
test -f .scripts\monthly_report.bat  REM 包装存在
test -f .scripts\monthly_report.ps1  REM 配套存在；同目录
test -f .scripts\lib\common.bat      REM env loader 存在
test -f .scripts\project.env.bat     REM 项目身份已设
.scripts\monthly_report --no-agent 2026-07             REM 月份参数能跑
.scripts\monthly_report --no-agent --from 2026-07-01 --to 2026-07-31   REM 显式范围能跑
.scripts\monthly_report --no-agent   REM 默认范围（本月）能跑
dir .scripts\reports\monthly         REM 输出 markdown 已写
```

见 `daily_report.bat`、`weekly_report.bat` + `weekly_report.ps1`（上游数据源）、`common.bat`（env loader）。

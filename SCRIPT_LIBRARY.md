# SCRIPT_LIBRARY.md — 脚本库统一管理与 AI 检索目录

> 本仓库的脚本库**主要供 AI 使用**：先查库再干活，能复用就移植，不重复造轮子。
> 机器可读清单是 [`script_manifest.json`](script_manifest.json)；本文件是统一管理文档（用途说明、检索流程、准入条件、profile 与脚本目录）。

## 1. AI 使用流程（强制）

在**新建任何自动化脚本前**，按顺序检索脚本库：

1. 读 [`script_manifest.json`](script_manifest.json)（脚本 `id` / `source` / `target` / `requires` / `description` 与 `profiles`）。
2. 读本文件（`SCRIPT_LIBRARY.md`）确认用途与所属 profile。
3. 可用命令行检索/展开依赖：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\02_Template_Management\script_manifest_tools\manifest_tools.ps1 -Action Catalog -RepoRoot .
   powershell -NoProfile -ExecutionPolicy Bypass -File .\02_Template_Management\script_manifest_tools\manifest_tools.ps1 -Action ListProfiles -RepoRoot .
   powershell -NoProfile -ExecutionPolicy Bypass -File .\02_Template_Management\script_manifest_tools\manifest_tools.ps1 -Action Resolve -RepoRoot . -Profiles "fix-build"
   ```
4. **有匹配脚本**：优先移植/部署，不要重写一份。
   - 新项目：`new_project.bat --profile <profile[,profile...]>`（会把 `requires` 依赖闭包一起部署，并写 `.scripts\scripts.manifest`）。
   - 已有项目：按 `script_manifest.json` 的 `source -> target` 复制目标脚本及 `requires` 闭包文件（保持目标目录布局）；已存在 `scripts.manifest` 的项目后续用 `update.bat` 同步。
5. **没有匹配脚本**：才在模板仓新建；如果该脚本是项目里反复使用、且能抽象成通用的能力，**必须上收到脚本库**（按 §2 准入），不得只留在单个项目里。

> 关联脚本必须一起选中/一起移植（通过 `requires` 自动闭包），例如 `fix-build` 会同时带出 `build.bat` 和 `lib\agent_cli.ps1`；`jlink-inject` 会带出 `jlink_run.ps1`；`reports` 会带出 `agent_cli.ps1`。

## 2. 入库准入条件（可复用性要求）

只有**全部满足**以下条件才允许加入脚本库：

1. **高可复用性**：不写死项目名、绝对路径、芯片型号、CAN ID/引脚等工程专有值；这些必须来自 `.scripts\project.env.bat`、命令行参数或调用方输入。
2. **有统一文档**：脚本目录必须有 per-script `AGENTS.md`（用途 / 调用方式 / 输入输出 / 依赖清单 / 已知问题 / Transplant checklist），并在本文件登记用途说明。
3. **已登记 manifest**：在 `script_manifest.json` 的 `scripts` 中给出 `source`、`target`、`requires`、`description`，并加入至少一个 `profiles`（关联依赖写进 `requires`，不能靠手工记）。
4. **自包含依赖**：所需 helper 一起声明在 `requires` 里；不依赖模板仓里的私有文件或未登记脚本。
5. **可验证**：按 per-script `AGENTS.md` 的 Transplant checklist 或最小冒烟测试验证通过（退出码/产物符合预期），并在 `_tracking/CHANGELOG.md` 记录。
6. **未满足以上条件**（项目专用、只有一次性用途、无文档、未登记 manifest）的脚本不得留在脚本库中；项目专用脚本留在项目自身目录并明确标注不可复用。

## 3. Profiles（按需选择一个或多个；无默认部署）

`new_project.bat --profile <name[,name...]>`：逗号分隔（cmd 下请把列表写在同一参数串内；也支持多次 `--profile`）。`all` 表示选择全部脚本。

| Profile | 作用 | 包含脚本（含 requires 闭包） |
|---|---|---|
| `iar-build` | IAR compile + warning/error quality gate | build, common, iar_log_check, prune_logs |
| `jlink-flash` | J-Link flash download + verify | flash, common, jlink_run, jlink_result, prune_logs |
| `rtt-logger` | J-Link RTT logger capture + RTT buffer check | rtt_logger, common, rtt_logger_ps1, rtt_conf_check, jlink_run |
| `generate-agents` | Generate project AGENTS.md (with --agent support) | generate_agents_bat, generate_agents_ps1, agents_template, agents_fill_prompt, agent_cli, common |
| `fix-build` | Compile-fix loop (pulls build + agent_cli) | fix_build, build, agent_cli, common, iar_log_check, prune_logs |
| `watcher` | Save-triggered build watcher | auto_build_watcher, build, fix_build, agent_cli, common, iar_log_check, prune_logs |
| `reports` | Daily / weekly / monthly report scripts | daily_report, weekly_report_bat, weekly_report_ps1, monthly_report_bat, monthly_report_ps1, common, agent_cli |
| `jlink-diag` | Optional manual J-Link device-name resolver | jlink_device |
| `jlink-inject` | Runtime fault injection via J-Link | jlink_inject, jlink_run |
| `dslogic` | DSLogic 逻辑分析仪采集 + 离线协议解码 | dslogic_bat, dslogic_tool_py |
| `update` | Project-local template update wrapper | update |
| `iar-jlink` | Combined IAR build + J-Link flash + RTT logger | iar-build + jlink-flash + rtt-logger 的并集（10 个脚本） |

## 4. 可移植脚本目录（由 `script_manifest.json` 生成）

| id | 目标路径（项目内） | 作用说明 | requires | 所属 profile |
|---|---|---|---|---|
| `common` | `.scripts/lib/common.bat` | 加载 project.env.bat、解析 PROJECT_ROOT 与公共默认值（所有脚本的基础依赖） | - | fix-build, generate-agents, iar-build, iar-jlink, jlink-flash, reports, rtt-logger, watcher |
| `iar_log_check` | `.scripts/lib/iar_log_check.ps1` | 解析 IAR 构建日志的告警/错误总数并执行质量门禁 | - | fix-build, iar-build, iar-jlink, watcher |
| `prune_logs` | `.scripts/lib/prune_logs.ps1` | 按保留数量清理构建/烧录日志目录 | - | fix-build, iar-build, iar-jlink, jlink-flash, watcher |
| `jlink_run` | `.scripts/lib/jlink_run.ps1` | 以硬超时运行 J-Link Commander 会话脚本，防止弹窗/挂死 | - | iar-jlink, jlink-flash, jlink-inject, rtt-logger |
| `jlink_result` | `.scripts/lib/jlink_result.ps1` | 解析 J-Link 会话日志，判定烧录/校验结果与设备是否被固定 | - | iar-jlink, jlink-flash |
| `jlink_device` | `.scripts/lib/jlink_device.ps1` | 手工把模糊芯片名解析为 J-Link 精确 device 名（ExpDevList 诊断） | - | jlink-diag |
| `jlink_inject` | `.scripts/lib/jlink_inject.ps1` | 通过 J-Link 执行运行时寄存器/内存故障注入（依赖 jlink_run） | jlink_run | jlink-inject |
| `dslogic_bat` | `.scripts/dslogic.bat` | DSLogic 工具的项目入口（从 project.env.bat 取解释器与 sigrok-cli 路径） | dslogic_tool_py | dslogic |
| `dslogic_tool_py` | `.scripts/lib/dslogic_tool.py` | DSLogic 逻辑分析仪采集/波形导出/离线协议解码（pydsview + sigrok-cli） | - | dslogic |
| `rtt_logger_ps1` | `.scripts/lib/rtt_logger.ps1` | J-Link RTT Logger 限时录制实现，判定控制块与数据是否收到 | jlink_run | iar-jlink, rtt-logger |
| `rtt_conf_check` | `.scripts/lib/rtt_conf_check.ps1` | 检查 SEGGER_RTT_Conf.h 上行缓冲大小与写入模式 | - | iar-jlink, rtt-logger |
| `agent_cli` | `.scripts/lib/agent_cli.ps1` | 按当前 harness（mcode/codex/claude/dsh）调用对应 agent CLI | - | fix-build, generate-agents, reports, watcher |
| `build` | `.scripts/build.bat` | IAR 编译入口：抓取日志、质量门禁、日志清理 | common, iar_log_check, prune_logs | fix-build, iar-build, iar-jlink, watcher |
| `flash` | `.scripts/flash.bat` | J-Link 烧录+校验入口：检查镜像、超时运行、日志判定 | common, jlink_run, jlink_result, prune_logs | iar-jlink, jlink-flash |
| `rtt_logger` | `.scripts/rtt_logger.bat` | RTT 录制入口：采集日志，支持 --reset 抓开机段 | common, rtt_logger_ps1, rtt_conf_check, jlink_run | iar-jlink, rtt-logger |
| `fix_build` | `.scripts/fix_build.bat` | 编译失败自动修复循环：build.bat + 当前 agent（经 agent_cli） | build, agent_cli | fix-build, watcher |
| `generate_agents_ps1` | `.scripts/generate_agents.ps1` | 生成项目根 AGENTS.md：读取 env/.ewp/源码树并保留模型填充段 | agents_template, agents_fill_prompt, agent_cli | generate-agents |
| `generate_agents_bat` | `.scripts/generate_agents.bat` | generate_agents 包装入口，支持 --agent 交给当前 agent 补段 | common, generate_agents_ps1, agents_template, agents_fill_prompt | generate-agents |
| `agents_template` | `.scripts/agents_template.md` | 项目 AGENTS.md 骨架模板（含 FILL:MODEL 段） | - | generate-agents |
| `agents_fill_prompt` | `.scripts/agents_fill_prompt.md` | 让 agent 补齐 AGENTS.md 代码分析段的提示词模板 | - | generate-agents |
| `auto_build_watcher` | `.scripts/auto_build_watcher.ps1` | 监听源码保存并触发 build.bat / fix_build.bat | build, fix_build | watcher |
| `daily_report` | `.scripts/daily_report.bat` | 创建/追加每日工作报告 Markdown | common | reports |
| `weekly_report_bat` | `.scripts/weekly_report.bat` | 周报生成入口（可选调用当前 agent 合成） | common, weekly_report_ps1 | reports |
| `weekly_report_ps1` | `.scripts/weekly_report.ps1` | 周报生成引擎：汇总区间日报并可选调用 agent 合成 | agent_cli | reports |
| `monthly_report_bat` | `.scripts/monthly_report.bat` | 月报生成入口（可选调用当前 agent 合成） | common, monthly_report_ps1 | reports |
| `monthly_report_ps1` | `.scripts/monthly_report.ps1` | 月报生成引擎：汇总月内日报/周报并可选调用 agent 合成 | agent_cli | reports |
| `update` | `.scripts/update.bat` | 项目内模板同步包装：定位模板仓并调用 update_scripts.bat（`autoSync=false`，手工同步） | - | update |

> 模板侧治理/脚手架工具（`new_project.bat`、`update_scripts.bat`、`manifest_tools.ps1`、`detect_project.ps1`、`compare_hash.ps1`、`aggregate_known_issues.ps1` 等）不属于可移植脚本目录，不从 profile 部署。`rtt_viewer.bat` 已从模板仓移除。

### 4.1 文档脚手架与模板（不通过 profile 部署）

以下条目用于新工程接入文档体系，**不是可部署脚本**，但同样受脚本库统一管理：

| 路径 | 作用说明 |
|---|---|
| `02_Template_Management/project_docs_scaffold/scaffold_project_docs.ps1` | 新工程接入文档体系：建 `docs\`、写七份文档骨架 + `PROJECT_META.psd1`、git init、登记工作区路由表、跑聚合 |
| `02_Template_Management/project_docs_scaffold/audit_project_docs.ps1` | 文档体系入库自查（绝对路径 / 工程外路径 / 死链 / 聚合幂等） |
| `02_Template_Management/project_docs_scaffold/templates/INDEX.md` | 工程文档入口索引模板 |
| `02_Template_Management/project_docs_scaffold/templates/STATUS.md` | 工程进度看板模板 |
| `02_Template_Management/project_docs_scaffold/templates/DECISIONS.md` | 决策台账模板 |
| `02_Template_Management/project_docs_scaffold/templates/KNOWN_ISSUES.md` | 已知问题记录模板 |
| `02_Template_Management/project_docs_scaffold/templates/WRITEBACK_RULES.md` | 文档回写规则模板 |
| `02_Template_Management/project_docs_scaffold/templates/PRECHECK_CHECKLIST.md` | 上板前判据四问卡片模板（`agents_template.md` §10 引用） |
| `02_Template_Management/project_docs_scaffold/templates/NOTES.md` | `文件:行号 → 结论` 读码笔记模板（`agents_template.md` §10 引用） |
| `02_Template_Management/project_docs_scaffold/templates/PROJECT_META.psd1` | 芯片归属声明模板（聚合脚本按它分组） |

> 使用方式：通过 MCP 工具 `scaffold_project_docs` / `audit_project_docs`（薄壳调用上述 PS1），或直接运行 PS1；详见 `02_Template_Management/project_docs_scaffold/AGENTS.md`。

## 5. 新增/上收脚本的步骤

1. 先按 §1 检索；确认无重复后才新建。
2. 在模板仓对应分类目录写脚本，按根 `AGENTS.md` 规则（ASCII/CRLF、cmd 怪癖等），并去除项目专有硬编码。
3. 写 per-script `AGENTS.md`（6 段约定 + 依赖清单 + `## Transplant checklist`）。
4. 在 `script_manifest.json` 的 `scripts` 注册（`source`、`target`、`requires`、`description`），并加入合适的 `profiles`（或在现有 profile 的 `scripts`/`includes` 中引用）。
5. 在本文件 §4 更新目录表，并在 `_tracking/CHANGELOG.md` 记录。
6. 跑最小冒烟验证（`manifest_tools.ps1 -Action Resolve/Deploy` + checklist），确认 `new_project.bat --profile ...` 与 `update.bat`（manifest 模式）都能正确部署/同步。

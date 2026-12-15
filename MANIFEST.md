# MANIFEST.md — 完整文件索引

> 自动生成的仓库文件索引。需要找具体文件时用它当速查表。

## 根目录文件

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | 规则总册（通用规则 + 贡献指南） |
| `README.md` | 仓库总览与快速链接 |
| `_REPOSITORY_STRUCTURE.md` | 仓库如何组织、如何新增脚本 |
| `MANIFEST.md` | 本文件 |
| `SCRIPT_LIBRARY.md` | 脚本库统一管理与 AI 检索目录（检索流程、入库准入、profile、脚本目录） |
| `script_manifest.json` | 机器可读脚本清单（scripts / profiles / requires） |
| `.gitignore` | git 忽略规则 |

## 01_Build_Automation/

| 文件 | 用途 |
|---|---|
| `build_bat/build.bat` | 包装 `iarbuild`，抓日志 |
| `build_bat/AGENTS.md` | `build.bat` 手册 |
| `fix_build_bat/fix_build.bat` | 编译失败后 Codex 自动修复循环 |
| `fix_build_bat/AGENTS.md` | `fix_build.bat` 手册 |
| `flash_bat/flash.bat` | 用 JLink.exe 把 IAR 镜像烧录到芯片，抓日志 |
| `flash_bat/AGENTS.md` | `flash.bat` 手册 |
| `rtt_logger_bat/rtt_logger.bat` | 用官方 `JLinkRTTLogger.exe` 把实板 RTT 输出录成文件 |
| `rtt_logger_bat/AGENTS.md` | `rtt_logger.bat` 手册 |

## 02_Template_Management/

| 文件 | 用途 |
|---|---|
| `new_project_bat/new_project.bat` | 引导新项目 |
| `new_project_bat/AGENTS.md` | `new_project.bat` 手册 |
| `generate_agents_bat/generate_agents.bat` | 生成项目根目录的 `AGENTS.md` |
| `generate_agents_bat/generate_agents.ps1` | `AGENTS.md` 生成引擎（读 env + .ewp + 目录树） |
| `generate_agents_bat/agents_template.md` | `AGENTS.md` 骨架模板 |
| `generate_agents_bat/agents_fill_prompt.md` | 让 Codex 用 codebase-onboarding 补齐代码分析段的提示词 |
| `generate_agents_bat/AGENTS.md` | 生成器手册 |
| `update_scripts_bat/update_scripts.bat` | 模板到项目的同步（核心） |
| `update_scripts_bat/AGENTS.md` | `update_scripts.bat` 手册 |
| `update_bat/update.bat` | 项目内调用 `update_scripts.bat` 的薄包装 |
| `update_bat/AGENTS.md` | `update.bat` 手册 |
| `script_manifest_tools/manifest_tools.ps1` | 解析根 `script_manifest.json`：按 profile 部署脚本、按项目 `scripts.manifest` 同步 |
| `script_manifest_tools/AGENTS.md` | 清单工具手册 |
| `project_docs_scaffold/scaffold_project_docs.ps1` | 新工程接入文档体系：建 `docs\` 骨架、git init、登记路由表、跑聚合 |
| `project_docs_scaffold/audit_project_docs.ps1` | 文档体系入库自查（绝对路径 / 工程外路径 / 死链 / 聚合幂等） |
| `project_docs_scaffold/AGENTS.md` | 接入脚手架手册 |
| `project_docs_scaffold/templates/PRECHECK_CHECKLIST.md` | 上板前判据四问卡片模板（`agents_template.md` §10 引用） |
| `project_docs_scaffold/templates/NOTES.md` | `文件:行号 → 结论` 读码笔记模板（`agents_template.md` §10 引用） |
| `project_docs_scaffold/templates/*.md` | 其余文档模板（INDEX / STATUS / DECISIONS / KNOWN_ISSUES / WRITEBACK_RULES）与 `PROJECT_META.psd1` |

## 03_Helper_Libraries/

| 文件 | 用途 |
|---|---|
| `common_bat/common.bat` | 加载 `project.env.bat`、规范化路径 |
| `common_bat/AGENTS.md` | `common.bat` 手册 |
| `compare_hash_ps1/compare_hash.ps1` | SHA256 文件比较 |
| `compare_hash_ps1/AGENTS.md` | `compare_hash.ps1` 手册 |
| `prune_logs_ps1/prune_logs.ps1` | 日志保留：每个日志目录只留最近 N 个 |
| `prune_logs_ps1/AGENTS.md` | `prune_logs.ps1` 手册 |
| `detect_project_ps1/detect_project.ps1` | 从项目树推导 `PROJECT_NAME` / `BOARD_NAME` / `IAR_PROJECT_FILE` / `MCU_FAMILY` |
| `detect_project_ps1/AGENTS.md` | `detect_project.ps1` 手册 |
| `jlink_result_ps1/jlink_result.ps1` | 读 J-Link 会话日志判定烧录结果 / verify 结果 / 实际使用的芯片 |
| `jlink_result_ps1/AGENTS.md` | `jlink_result.ps1` 手册 |
| `jlink_device_ps1/jlink_device.ps1` | 把 `JLINK_DEVICE` 解析成精确的 J-Link device 名（手工核对用） |
| `jlink_device_ps1/AGENTS.md` | `jlink_device.ps1` 手册 |
| `jlink_run_ps1/jlink_run.ps1` | 跑 J-Link Commander 会话，带硬超时（防弹框挂死） |
| `jlink_run_ps1/AGENTS.md` | `jlink_run.ps1` 手册 |
| `jlink_inject_ps1/jlink_inject.ps1` | 运行时故障注入：按地址/值/延迟写 32 位寄存器（参数化 jlink 会话） |
| `jlink_inject_ps1/AGENTS.md` | `jlink_inject.ps1` 手册 |
| `agent_cli_ps1/agent_cli.ps1` | 按当前 harness（mcode/codex/claude/dsh）调用对应 agent CLI |
| `agent_cli_ps1/AGENTS.md` | `agent_cli.ps1` 手册 |
| `iar_log_check_ps1/iar_log_check.ps1` | 编译质量门禁：读 IAR 日志比对 warning/error 基线 |
| `iar_log_check_ps1/AGENTS.md` | `iar_log_check.ps1` 手册 |
| `rtt_logger_ps1/rtt_logger.ps1` | 起 RTT Logger 限时录制，并判定"连上没 / 有没有数据" |
| `rtt_logger_ps1/AGENTS.md` | `rtt_logger.ps1` 手册 |

## 04_File_Watcher/

| 文件 | 用途 |
|---|---|
| `auto_build_watcher_ps1/auto_build_watcher.ps1` | 文件保存即触发构建 |
| `auto_build_watcher_ps1/AGENTS.md` | watcher 手册 |

## 05_Documentation/

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | 文档目录概览 |
| `AGENTS_md/AGENTS.md` | per-project `AGENTS.md` 模板 |
| `README_md/README.md` | 用户面向的快速上手 |
| `codex_prompt_library/codex_prompt_library.md` | 所有 Codex 提示词 |
| `fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md` | 新项目配置检查清单 |
| `fill_in_checklist/AGENTS_FIELDS.md` | `project.env.bat` 的 `AGENTS_*` 字段填写说明与可选项 |
| `templates/app_rtt_log.h` | per-project 统一日志 API（`RTT_LOG_*` 宏） |
| `templates/rtt/segger_rtt_stub.h` | RTT stub 头（API 与 SEGGER_RTT 一致） |
| `templates/rtt/segger_rtt_stub.c` | RTT stub 实现（需要替换为官方 SEGGER_RTT） |
| `templates/rtt/rtt_config.h.example` | per-project RTT 配置模板 |
| `templates/AGENTS.md` | `templates` 目录手册 |
| `templates/agents.imports.txt` | 每个项目根 `AGENTS.md` 内联引用的共享规则入口 |
| `operation_guides/11-flash.md` | 烧录 + JLink RTT Viewer 操作流程 |
| `operation_guides/12-self-driven-flow.md` | codex 自驱工作流操作流程 |
| `agent_integration/AGENTS.md` | agent 集成目录总览 |
| `agent_integration/skills/embedded-automation/SKILL.md` | agent skill：触发条件 + 按功能类型分的工具路由表 |
| `agent_integration/skills/embedded-automation/references/script_catalog.md` | 全量入口脚本、参数、退出码语义（分类唯一来源） |
| `agent_integration/skills/embedded-automation/references/mcp_tools.md` | MCP 三个 tool 的参数契约与失败码速查 |
| `agent_integration/install_skills.bat` | 把 skill 分发到 Codex / Claude / agents（幂等） |
| `agent_integration/install_skills.ps1` | 分发逻辑（建链接或复制） |

## 06_Project_Examples/

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | 样例目录概览 |
| `YTM32B1MD1_FlexCAN/build.bat` | 示例项目的 `build.bat` |
| `YTM32B1MD1_FlexCAN/fix_build.bat` | 示例项目的 `fix_build.bat` |
| `YTM32B1MD1_FlexCAN/flash.bat` | 示例项目的 `flash.bat` |
| `YTM32B1MD1_FlexCAN/project.env.bat` | 示例项目的 env 配置 |
| `YTM32B1MD1_FlexCAN/lib/common.bat` | 示例项目的 `common.bat` |

## _tracking/（原名 07_Tracking）

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | tracking 文件夹概览 |
| `TODO.md` | 待办任务（按优先级排序） |
| `IMPROVEMENTS.md` | 后续想法 |
| `CHANGELOG.md` | 变更日志（按日期） |

> **说明**：`07_Tracking/` 在 2026-07-13 改名为 `_tracking/`，遵循「meta 文件加下划线前缀」的约定。

## 总文件数

- 脚本：21 个（不含 `06_Project_Examples/` 下的样例副本）：build / flash / RTT 4 个，template / report 10 个，helper 6 个，watcher 1 个
- AGENTS.md：29 个（1 根 + 20 per-script + 4 分类 + 4 doc）
- 文档：4 个（README、AGENTS 模板、提示词库、填写清单）外加 `05_Documentation/templates/` 下的 per-project RTT 模板
- 跟踪：3 个（TODO、IMPROVEMENTS、CHANGELOG）

## 操作手册

| 文件 | 用途 |
|---|---|
| `05_Documentation/operation_guides/README.md` | 中文用户入口与推荐工作流 |
| `05_Documentation/operation_guides/00-quick-start.md` | 新项目 5 分钟速通（装脚本 → 填配置 → 跑通首次编译） |
| `05_Documentation/operation_guides/01-new-project.md` | 引导新项目 |
| `05_Documentation/operation_guides/02-project-config.md` | 配置 `project.env.bat` |
| `05_Documentation/operation_guides/03-build.md` | 跑 IAR 编译 |
| `05_Documentation/operation_guides/04-fix-build.md` | 跑 Codex 自动修复编译错误的循环 |
| `05_Documentation/operation_guides/05-daily-report.md` | 生成日报 |
| `05_Documentation/operation_guides/06-weekly-report.md` | 生成周报 |
| `05_Documentation/operation_guides/07-monthly-report.md` | 生成月报 |
| `05_Documentation/operation_guides/08-update-scripts.md` | 预览、应用、回滚脚本更新 |
| `05_Documentation/operation_guides/09-auto-build-watcher.md` | 启动保存即编译 |
| `05_Documentation/operation_guides/10-helper-scripts.md` | 内部 helper 与配套脚本说明 |
| `05_Documentation/operation_guides/11-flash.md` | 烧录 + JLink RTT Viewer 操作流程 |
| `05_Documentation/operation_guides/12-self-driven-flow.md` | codex 自驱工作流操作流程 |

## Per-script 依赖清单

每个 per-script `AGENTS.md` 和每个 `05_Documentation/operation_guides/` 条目都包含「依赖清单 / 依赖文件清单与移植」段，列出要复制的文件和验证步骤。规则在根 `AGENTS.md` 的 `### 6. Dependency Packaging` 段。

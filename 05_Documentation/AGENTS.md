# AGENTS.md — 05_Documentation 目录概览

> 这个目录里放着**随模板分发**的所有文档。

| 子目录 | 内容 | 何时更新 |
|---|---|---|
| `AGENTS_md/` | per-project `AGENTS.md` 模板（带 `[FILL ...]` 占位符） | 新增协作规则时 |
| `README_md/` | 用户面向的主 README | 工作流变更时 |
| `codex_prompt_library/` | 所有用到的 Codex 提示词（编译修复、代码审查等） | 新增提示词时 |
| `fill_in_checklist/` | 填 `project.env.bat` 和 `AGENTS.md` 占位符的 P0/P1/P2/P3 清单 | 新增必填字段时 |
| `operation_guides/` | 每个脚本的中文操作流程 | 脚本的语法、行为、路径、排错变更时 |
| `templates/` | per-project 模板（统一日志 API `app_rtt_log.h`、RTT stub） | 模板变更时 |
| `agent_integration/` | agent 集成：skill 源、脚本功能分类登记、MCP 薄壳的分工说明、分发脚本 | 脚本分类、命令、判据或 MCP tool 变更时 |

## 文档版本管理

文档**和脚本一起**走版本控制，不单独发版。改脚本行为时，要在同一 commit 里更新对应文档，CHANGELOG.md 也写明。

## 文档被谁消费

- per-project `AGENTS.md` 会被 Codex CLI/Desktop 在该项目里工作时读，是 Codex 必须遵守的规则
- `README.md` 是新用户入口，Codex 不读
- `codex_prompt_library.md` 是 copy-paste 参考；脚本里调到的提示词也内嵌在脚本里
- `AGENTS_FILL_IN_CHECKLIST.md` 是新项目搭建时的一次性辅助
- `operation_guides/README.md` 是用户跑脚本的主入口
- `agent_integration/skills/embedded-automation/SKILL.md` 会被 Codex / Claude Code 当作 skill 加载，
  让 agent 按需求自己选工具；里面的路由表与 `references/script_catalog.md` 的分类必须同步

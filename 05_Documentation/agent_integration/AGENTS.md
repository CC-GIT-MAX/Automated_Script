# AGENTS.md — 05_Documentation/agent_integration

> 这个目录把本仓库的脚本栈**暴露给 agent**：让 Codex / Claude Code（两者在本机都跑
> MiniMax-M3）能用自然语言触发这些工具，而不用人手敲命令。

| 子目录 / 文件 | 内容 | 何时更新 |
|---|---|---|
| `skills/embedded-automation/SKILL.md` | agent 的触发条件 + 按功能类型分的路由表 | 脚本分类、命令、判据变化时 |
| `skills/embedded-automation/references/script_catalog.md` | **全量入口脚本的功能分类登记**（唯一分类来源） | 新增/重命名/下线入口脚本时 |
| `skills/embedded-automation/references/mcp_tools.md` | MCP tool 的参数契约与失败码速查 | MCP server 的 tool 签名变化时 |
| `install_skills.bat` | 把 skill 源分发到 Codex / Claude / agents 三端（幂等建符号链接） | 分发路径变化时 |

## 与外部工程的关系

MCP 壳（结构化 tool）不在本仓库，在
`D:\working_file\WorkSpace\tools\myself_mcp\mcp-automation-stack\`（独立 git 仓库，
与 `mcp-embedded-flash` 同级）。它是**薄壳**：底层只调本仓库部署到项目的 `.scripts\*.bat`，
不复制任何脚本逻辑。

职责边界：

| 工程 | 管什么 |
|---|---|
| `mcp-automation-stack`（本方案的 MCP） | 编译、烧录+校验、RTT 录制 —— 走 `.scripts\` 脚本栈 |
| `mcp-embedded-flash`（既有 MCP） | 串口会话、日志流、pattern 匹配、读编译日志 |

## 两条必须同步的清单

改脚本分类时，**同一个 commit 里**同步这两处，否则 agent 会拿到过期路由：

1. `skills/embedded-automation/references/script_catalog.md`（分类登记，唯一来源）
2. `skills/embedded-automation/SKILL.md` 的路由表（agent 读）

## 文档版本管理

跟仓库其它文档一样走版本控制，不单独发版。改脚本行为时同 commit 更新本目录对应文件，
并写 `_tracking\CHANGELOG.md`。

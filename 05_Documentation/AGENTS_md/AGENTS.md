# AGENTS.md — 项目协作规则（生成说明）

> **项目根目录的 `AGENTS.md` 现在是自动生成的，不要手工编辑。**

## 谁来生成

`02_Template_Management\generate_agents_bat\generate_agents.ps1`（部署到项目里是
`.scripts\generate_agents.ps1`）。`new_project.bat` 在 bootstrap 时会调它，
你也可以随时重跑：

```powershell
.\.scripts\generate_agents.bat             # 只按配置重新生成
.\.scripts\generate_agents.bat --codex     # 生成后让 Codex 用 codebase-onboarding 补齐代码分析段
```

## 数据从哪来

| 来源 | 提供什么 |
|---|---|
| `.scripts\project.env.bat` 的 `AGENTS_*` 字段 | **唯一需要人工确认的地方**：项目类型、代码标准、额外宏/包含路径、review 范围、备注、要导入的文档 |
| `.scripts\project.env.bat` 的其它字段 | 项目代号、板级、MCU、IAR 路径、Configuration、J-Link 设备 |
| IAR 工程文件（`.ewp`） | Defined Symbols、包含路径、链接脚本、IAR 版本、工程分组 |
| 源码目录树 | 目录结构表、源码层分布、入口点、是否已集成 SEGGER RTT |
| `AGENTS_IMPORTS` 列出的文档 | 原样内联到生成结果末尾（例如全局 `C:\Users\25237\.codex\AGENTS.md`） |

## 还要人工做的两件事

1. **填 `project.env.bat` 里的 `AGENTS_*` 字段。** 留空不会瞎猜，会在生成结果里留一条
   "待补充" 占位，并注明该改哪个字段。
2. **跑一次 `--codex`。** 生成结果里有三段标注 `<!-- FILL:MODEL -->` 的内容
   （代码风格、架构与数据流、测试与验证），需要模型读代码后填。
   `agents_fill_prompt.md` 就是给模型用的提示词，也可以直接贴给 Codex。

## 覆盖保护

生成器只在目标文件**不存在**、或**带有 `AGENTS-GENERATED-BY` 标记**时直接覆盖。
遇到不是自己生成的文件，会先备份成 `AGENTS.md.<时间戳>.bak` 再写，并打印 `[WARN]`。

## 相关文档

- [新项目快速指引](../operation_guides/00-quick-start.md)
- [新项目初始化](../operation_guides/01-new-project.md)
- [项目参数配置](../operation_guides/02-project-config.md)
- `02_Template_Management/generate_agents_bat/AGENTS.md` —— 生成器手册

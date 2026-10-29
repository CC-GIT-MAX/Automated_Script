# AGENTS.md — 06_Project_Examples

这个目录展示了一个跑过 `new_project.bat` 并填好配置的**完整可参考项目**长什么样。

## 子目录

- `YTM32B1MD1_FlexCAN/` — Yuntu Microelectronics YTM32B1MD1，FlexCAN Wakeup Demo。仓库所有脚本的 reference project。

## 怎么用这些样例

- 跟你的项目比一比，看所有文件是否齐
- 当 sanity check：layout 对吗？env 变量填了吗？
- 报 bug 时指明用哪个样例项目能复现

## 样例里的文件

```
YTM32B1MD1_FlexCAN/
|-- build.bat              # 模板的副本
|-- fix_build.bat          # 模板的副本
|-- flash.bat              # 模板的副本
|-- project.env.bat        # 实际配置（YTM32 路径）
`-- lib/
    |-- common.bat         # 模板的副本
    |-- iar_log_check.ps1  # 模板的副本（build.bat 的 warning/error 门禁）
    `-- prune_logs.ps1     # 模板的副本（build/flash 的日志保留）
```

这是**最小**集合。实际项目还会有 `AGENTS.md` 和首次构建时创建的 `build_logs/`。

> 副本与模板保持同步（2026-10-29 起）：模板脚本改了结构，这里的副本一并更新，
> 免得样例里留着旧写法（比如参数解析的 `goto` 回跳 —— 见 `PITFALLS.md` entry 23）。

## 与 codex 自驱工作流的关系

本目录是 `new_project.bat` 给**新项目**拷贝 `project.env.bat` 时用的人工参考；它**不**是 codex 自驱工作流的"功能参考库"。

codex 在自驱流程中不会读这个目录，也不会从这里取任何"成熟实现"做模板——这一点由 `codex_prompt_library.md` §12 + `05_Documentation/operation_guides/12-self-driven-flow.md` 共同保证。

如果你想给 codex 提供参考实现，**在用户的实际需求里贴 URL**，或者在项目根 `.codex/AGENTS.md` 里加一段"参考项目"清单。本目录保持"部署参考"角色，不与"功能参考"混淆。

## 加新示例的流程

见 `_index.md` 的"如何加新示例"小节。提交时人工审，AGENTS.md 不要混入"功能参考"。

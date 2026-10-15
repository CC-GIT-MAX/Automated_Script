# AGENTS.md — 07_Tracking

这个目录跟踪**自动化系统的状态**：待办、未来想法、历史变更。

## 文件

- `TODO.md` — 待办任务（按优先级排序）
- `IMPROVEMENTS.md` — 后续想法（未承诺）
- `CHANGELOG.md` — 仓库每次变更的按日期日志
- `PITFALLS.md` — 踩过的坑，改脚本前必读

## 约定

- 开始任务时在 `TODO.md` 那行加 `[WIP]`
- 完成任务时从 `TODO.md` 删掉，加到 `CHANGELOG.md`
- 想法在 `IMPROVEMENTS.md`，直到它被某个具体计划认领才挪到 `TODO.md`
- `CHANGELOG.md` 用 `## YYYY-MM-DD -- <一句话摘要>` 起头，后面是 bullet

# IMPROVEMENTS.md — 后续想法

> 这些是想法，不是承诺。想法变成具体计划时挪到 `TODO.md` 开始做。

## 多项目编排

- 一个总览 dashboard，列出所有用这套脚本的项目、最近一次 build 状态、远程触发 `fix_build.bat` 的能力
- 估计要一个共享状态文件或一个小 web 服务

## 更智能的 Codex 集成

- 现在 Codex 每次收一次性的 prompt。改成 `codex exec resume` 的持久会话，连贯性更好
- 加 `--mode=plan` 标志：先让 Codex 出修复计划，用户确认后再应用

## 测试基础设施

- 这些脚本目前没有自动化测试。加一个 `tests/` 目录：
  - `test_common.bat` — 验证 `project.env.bat` 解析边界
  - `test_compare_hash.ps1` — 验证哈希函数正确性
  - `test_update_scripts.bat` — 对一个假项目跑 update，验证 backup/apply 行为
- 还需要一个 mock IAR 工程（一个只会 echo 成功/失败的 `.ewp`）

## 配置即代码

- 现在 `project.env.bat` 是手工编辑的。可以从 IAR 工程文件（`.ewp` 是 XML）自动抽：
  - Defined symbols
  - Include paths
  - Config names
- 让 `new_project.bat` 少一步手工

## 性能

- `compare_hash.ps1` 每个文件调一次（每次 ~200ms 开销）。项目文件多时缓存到 `.sha256` 侧车文件，只在 mtime 变了时重算

## 跨平台

- 现在仅 Windows（cmd batch + IAR）。WSL/Linux 移植要：
  - shell 脚本替代 `.bat`
  - gcc-arm-none-eabi 替代 IAR
  - POSIX `find` 替代 PowerShell `FileSystemWatcher`

## 文档

- 自动生成 `MANIFEST.md`，列出每个文件和用途
- 从 per-script `AGENTS.md` 的 frontmatter 自动生成脚本索引
- 加一张「速查卡」（一页可打印摘要）

## 用户体验

- 包装所有脚本的 PowerShell module（`Import-Module CodexIAR`）
- 脚本名的 Bash/Zsh completion
- 简单的 TUI 菜单选动作

## 报告

- 跨项目聚合 build 统计：成功率、常见 error 类型、平均 fix 轮数
- Feishu/Lark 周报（见 `TODO.md` P1）
- build 成功 / 失败时发 Slack/Feishu 通知

## Codex 相关

- OpenAI 发新模型时自动更新 Codex 提示词库
- 给脚本加 `--explain` 标志：打印会用的 Codex prompt，不真调

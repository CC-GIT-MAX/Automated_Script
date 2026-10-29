# TODO.md — 待办任务

> 任务清单。**开始一个任务时**，在旁边加 `[WIP]`。**完成时**，从本文件删掉，加一行到 `CHANGELOG.md`。

## P0 -- Critical（先做这些）

- [ ] **在第二真实项目上验证 `build.bat flash` 全链路**（不要用 `YTM32B1MD1_FlexCAN` reference）。确认：`flash.bat` 写入了预期镜像，`--verify` 返回 0，`flash_logs/flash_*.log` 里 `loadfile` 后面是单独的 `O.K.`，且 `J-Link: Flash download:` 那行要么含 `Verify:`（烧了并读回比对），要么是 `Skipped. Contents already match`（片内已一致，compare 阶段已比对）（2026-10-28 起判据改成这个 —— Commander 没有 `verify` 命令，`Verification successful` 是 J-Flash 的措辞，见 PITFALLS 20），per-project 的 `.scripts\update.bat --apply` 在首次跑时不会删 `flash.bat`。Owner: TBD, est. 2 hours.

- [ ] **确认 RTT Viewer 在真实会话里能看到项目输出。** **部分完成（2026-10-27）**：官方 RTT 7.86b 已集成进 `p2532_FUSA`（文件在 `app\Main\`、已登记进 `.ewp`、编译通过、控制块落在 RAM）。剩下的是硬件验证：接板子 → `.scripts\build.bat flash` → `.scripts\rtt_viewer.bat`，确认 channel-0 buffer 在滚动。注意官方实现把控制块 ID 反向存放，所以"镜像里搜不到 `SEGGER RTT`"是正常的。其它项目按 `_tracking/PITFALLS.md` entry 13 的四步流程集成。Owner: TBD, est. 1 hour.

- [ ] **决定是否把 `fix_build.bat` 和 `auto_build_watcher.ps1` 扩到烧录步骤。** 现在两者都到 `build.bat build` 成功就停，新的 `flash.bat` 是手工调或通过 `build.bat flash` 触发。如果项目要看 flash 结果，prompt 和退出码管道需要计划扩展。Owner: TBD, est. 1 hour.
  目前只在 YTM32B1MD1 FlexCAN 上测过。需要验证它能在不同 layout 的项目上工作（例如 STM32CubeMX 生成的项目，或 Keil MDK 项目）。-- Owner: TBD, est. 2 hours

- [ ] **把 `auto_build_watcher.ps1` 接到一次真实编辑会话。** 在真实 PowerShell 窗口里开 watcher，在 IAR 或 VSCode 里改代码，确认 build 自动触发。留意缺失的依赖。-- Owner: TBD, est. 2 hours

- [ ] **把 `weekly_report.ps1` / `monthly_report.ps1` 加到 `_REPOSITORY_STRUCTURE.md` 和根 `MANIFEST.md`**，让仓库拓扑反映当前状态。`.ps1` 配套是 reports suite 的一部分，应该列出来。-- Owner: TBD, est. 30 min

- [ ] **在第二真实 IAR 项目上验证操作手册。** 不用 FlexCAN reference project，跟 new-project / configuration / build / report 各篇指南走一遍；不清晰的步骤写到 `PITFALLS.md`。-- Owner: TBD, est. 1 hour

## P1 -- Important

- [ ] **用真实 Codex 合成端到端测试 reports suite。** 现在测试用 `--no-codex`（手动模板）。验证 Codex 路径真能从 daily 合成报告，Codex 不可用时回退到手动模板也能跑。-- Owner: TBD, est. 1 hour

- [ ] **给 `daily_report.bat` 加 git 检测 / commit 自动填。** 旧版 daily_report 试过读 `git log` 预填 "Today's Commits" 段。实现被砍了因为解析器太脆。用 weekly/monthly 用的 PowerShell 风格重做。-- Owner: TBD, est. 1 hour

- [ ] **给 `weekly_report.ps1` 加 `--feishu` 模式。** 传飞书 webhook URL 时，合成报告发到群 bot（不写或同时写）`.scripts\reports\weekly\`。-- Owner: TBD, est. 2 hours

- [ ] **决定是否移除现有的 `update_bat/update.bat` 包装。** 项目内包装指向 `C:\Users\25237\Documents\Codex\...`——这个路径是机器特定的。要么改成自动发现机制，要么文档化 per-project 编辑步骤。-- Owner: TBD, est. 30 min

- [ ] **集中化 `--no-codex` 标志翻译。** 现在在 `weekly_report.bat` 和 `monthly_report.bat` 里重复。挪到共用的 `lib\translate_args.bat`（或直接到 `lib\common.bat`）。-- Owner: TBD, est. 1 hour

- [ ] **给 `jlink_result.ps1` 加真正的二次读回校验。** 现在 `--verify` 判的是 J-Link 自己在 `loadfile` 里的 `Verify:` 阶段（读回比对），不是独立第二次读回。想更强的话：`SaveBin` 把 flash 区读回来，跟镜像逐字节比（`.out` 是 ELF32，可以自己解 program header 拿到每段的地址和内容）。同时加 `-ExpectDevice <name>`：配置名和实际芯片不一致时判失败，而不是只打一行提示。-- Owner: TBD, est. 3 hours

- [ ] **给批处理脚本加 PITFALLS 自动化检查。** 加一个 smoke-test/lint 脚本，检测重复 label、BOM 字节、缺失配套 PowerShell 文件、`if () (...)` 内的 `exit /b`、括号块内 `echo` 的未转义 `(` / `)`（PITFALLS 14）。最后一项要能区分"块内未转义"和"顶层普通 echo"—— 顶层 `echo` 带括号是安全的。-- Owner: TBD, est. 2 hours


## P2 -- Nice to have

- [ ] **审计 per-script 依赖清单 vs `new_project.bat` / `update_scripts.bat`。** 2026-07-15 加了规则后，每个脚本都列了它依赖的文件。走一遍清单表，确认 `new_project.bat` / `update_scripts.bat` 真的拷贝了每个文件；任何不一致都是这些脚本的 bug（不是清单的）。-- Owner: TBD, est. 1 hour

## P2 -- Nice to have

- [ ] **脚本里加彩色输出。** 用 ANSI 转义码（chcp 65001 已经启用）显示绿色 `[OK]`、红色 `[FAIL]`、黄色 `[WARN]`。PowerShell 配套现在输出已经够干净了，不太紧急。-- Owner: TBD, est. 1 hour

- [ ] **`build.bat` 加 GCC ARM 工具链支持。** 把 `IAR_BIN` 调用换成可配置的工具链命令。从 `project.env.bat` 读 `TOOLCHAIN=iar|gcc|keil`。-- Owner: TBD, est. 3 hours

- [ ] **CI workflow（.github/workflows/test.yml）。** 每次 push 跑 smoke test：拷模板到 temp 目录，对假项目跑 `new_project.bat`，跑 `update.bat` 验证 diff 为空。-- Owner: TBD, est. 4 hours


- [ ] **从月报统计自动画趋势图。** -- Owner: TBD, est. 3 hours

- [ ] **跨项目月报汇总。** 生成一份覆盖多项目的月报。-- Owner: TBD, est. 4 hours

## P3 -- Future ideas

看 `IMPROVEMENTS.md` 看完整清单。一些亮点：

- 浏览所有项目 build 日志的 Web UI
- 通过聊天命令触发 `fix_build.bat` 的 Slack/Feishu bot
- 后台跑 watcher 的 VSCode 扩展
- 整项目的静态分析（每周批跑）

## P0 -- 2026-10-15 codex self-driven flow 跟进

- [ ] **在第二真实 IAR 项目上验证 Section 12 master prompt 端到端。** 在不是 YTM32B1MD1_FlexCAN 的项目上跑 `fill_in_checklist.md` B++ 的 4 步启用流程，然后抛一个小需求（"add UART DMA 256-byte double buffer"），确认 codex 跑通全部 5 步、退出码正确、写了日报条目。Owner: TBD, est. 2 hours.
- [ ] **确认 daily 追加 + weekly 合成链路。** Section 12 跑完一次成功后，周末跑 `.scripts\weekly_report.bat`，确认合成周报里有新加的 daily 条目。Owner: TBD, est. 1 hour.
- [ ] **决定 `06_Project_Examples/_index.md` 新增的审核流程。** 现在索引是手工维护；考虑新示例项目是否需要单独的 PR 评审或本 TODO 里的清单。Owner: TBD, est. 30 min.
- [ ] **决定是否给 Codex CLI 加 `web_search` / `gh search` 默认行为的 feature flag。** 一些自驱流程可能完全禁止外部网络调用；现在根 `AGENTS.md` 的硬约束只覆盖本地文件 mutation，不覆盖工具使用。如果有用户要，加 `CODEX_NETWORK=off` env 开关到 `project.env.bat`。Owner: TBD, est. 1 hour.

## 重要：改代码前先看这些

改任何批处理脚本前，**先读 `_tracking/PITFALLS.md`**。它文档化了开发过程中踩过的坑，避免重复踩。重要规则（也在根 `AGENTS.md`）：

- 用 `goto :LABEL` + 单一 `exit /b`，**永远不要**在 `if () (...)` 里 `exit /b`
- `findstr /R` 正则有严重限制 —— 任何非平凡的 pattern 用 PowerShell
- 嵌套 `if` 在 `for` 里在 `>` 重定向块内之前先单独测试
- 复杂逻辑（日期计算、文件过滤、文件迭代）**用 PowerShell** —— 批处理包装只是胶水

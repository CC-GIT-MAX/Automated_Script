---
name: embedded-automation
description: Use when building, compiling, flashing, verifying, or observing an embedded IAR/J-Link project through the project's .scripts stack (build.bat, flash.bat, rtt_logger.bat, report scripts). Trigger on requests like "编译一下/构建工程/build the firmware", "烧录/烧写/下载固件到板子/flash", "校验镜像/verify", "抓实板打印/录 RTT 日志/看板上输出", "生成日报周报月报", "给新项目装脚本". Prefer the structured MCP tools build_project / flash_project_image / capture_rtt_logs when they are available, and fall back to running the .scripts commands directly otherwise. NOT for serial console log streaming (use the embedded-flash MCP open_serial/read_serial) and not for GUI-only RTT observation.
---

# Embedded Automation (IAR + J-Link 脚本栈)

本 skill 让你按需求**自己判断**该调本项目的哪个工具、怎么调、怎么判成败。
所有动作最终都落到项目里的 `.scripts\*.bat`（唯一事实来源），命令都在**项目根目录**执行。

## 先看这三条硬约束

1. **一个 J-Link 探针同时只能服务一个客户端。** RTT Viewer、IAR 调试会话、
   `flash.bat`、`rtt_logger.bat` 互斥。烧录前先确认没有别的客户端连着。
2. **烧录和抓日志都需要板子在位、固件已跑起来。** 板子没上电或停在调试器里，
   烧录会超时、抓日志会返回"目标上没有 RTT 控制块"。
3. **编译和烧录分两步调。** 先 `build_project` 再 `flash_project_image`，
   这样校验参数不会被绕过。`build.bat flash` 也能链式跑完，但它不做读回校验，
   MCP tool 路线拿到的信息更全（verify 结果、设备型号、日志路径都是结构化的）。

## 路由表（按功能类型）

分类的完整登记见 `references/script_catalog.md`。命令前的 `.scripts\` 是项目里的相对路径。

### 构建类

| 需求 | 调什么 | 成功判据 |
|---|---|---|
| 编译工程 | `.scripts\build.bat build` | `[OK]  Build succeeded.`，退出码 0 |
| 清理 / 全量重建 / 增量 | `.scripts\build.bat clean` / `rebuild` / `make` | 退出码 0 |
| 编译失败想让 agent 自动修 | `.scripts\fix_build.bat 1` | `[OK] Build passed after N attempts.`（**会改源码**，改完必须看 `git diff`） |
| 保存即自动编译 | `.scripts\auto_build_watcher.ps1` | `Watching for file changes...` |

退出码：`0` 成功 / `1` 失败 / `3` 配置或路径错 / `4` 找不到 IAR 工程 /
`5` **质量门禁不通过**（warning 超过 `IAR_WARN_BASELINE` 或出现 error），**或门禁无法验证**
（日志缺汇总行、门禁 helper 缺失）/ `99` env 加载失败。
退出码 5 时按日志里的新增 warning/error 修源码，直到 warning ≤ 基线且 error = 0。

**门禁有三态，别把"没判"当"判过了"：**

| 情况 | 输出 | 怎么读 |
|---|---|---|
| 门禁执行了且通过 | `[OK]  Build succeeded.` | 这次 warning ≤ 基线、error = 0 |
| 没东西可编（`make` 空转 / `clean`） | `[OK]  Build succeeded. (... quality gate not evaluated)` | **门禁没跑**，不等于通过 |
| 该判却判不了 | `[FAIL] ... the warning/error gate could not be verified.` | 退出码 5，按失败处理 |

**判断门禁真的跑过**：看构建日志里有没有 `Total number of warnings:` 那一行。
增量 `make` 空转时日志只有 `Build is up to date`、没有汇总行 —— 这种结果**不能**
当作"门禁通过"的证据；要确认门禁，看全量 `build` / `rebuild` 的日志。

### 烧录类

| 需求 | 调什么 | 成功判据 |
|---|---|---|
| 烧进芯片并校验 | `.scripts\flash.bat --verify` | `[OK] Flash succeeded.` + `[OK] Verify passed.` |
| 只烧不复位 | `.scripts\flash.bat --no-run` | `[OK] Flash succeeded.` |

芯片型号来自 `project.env.bat` 的 `JLINK_DEVICE`（**精确**的 J-Link device 名），
脚本全程不弹选择框。退出码：`0` 成功 / `1` 烧录失败 / `2` 校验不通过 /
`3` 配置或镜像问题 / `4` `JLINK_BIN` 不存在。

### 观测类

| 需求 | 调什么 | 成功判据 |
|---|---|---|
| 把实板打印录成文件 | `.scripts\rtt_logger.bat --duration 30` | `[OK] RTT capture finished.`，产出 `logs\rtt_<ts>.log` |
| 边看边抓（指定文件/通道） | `.scripts\rtt_logger.bat --duration 30 --channel 0 --out logs\run.log` | 同上 |

`rtt_logger.bat` 退出码：`0` 录到数据 / `1` logger 程序没配 / `2` 目标上没有 RTT 控制块 /
`3` 连上了但窗口内无数据 / `4` 没生成文件。录到的是**录制窗口内**的数据；目标复位后清空。

### 报告类

| 需求 | 调什么 | 成功判据 |
|---|---|---|
| 今日日报 | `.scripts\daily_report.bat` | `[OK] Created ...\reports\daily\<日期>.md` |
| 追加一行日报 | `.scripts\daily_report.bat --append "改完了 CAN 唤醒"` | `[OK] Appended to ...` |
| 周报 | `.scripts\weekly_report.bat`（`--from` / `--to` / `--no-agent`） | `[OK] Generated ...\reports\weekly\...` |
| 月报 | `.scripts\monthly_report.bat 2026-07` | `[OK] Generated ...\reports\monthly\monthly_2026-07.md` |

### 故障注入类

| 需求 | 调什么 | 成功判据 |
|---|---|---|
| 运行时改一个 32 位寄存器（造故障、验恢复） | `.scripts\lib\jlink_inject.ps1 -Addr <地址> -Value <值>` | 回读值与写入一致 |

- `-AtMs <毫秒>` 指定写入延迟，`-Reset` 写完复位目标。
- **注入期间探针被占**，不能并行跑 `rtt_logger` / `flash.bat`，只能串行。
- 地址和值放参数里，不要改脚本。
- `jlink_inject.ps1` 只在 **profile `jlink-inject`** 下才部署；项目里没有这个文件时，
  先按"先检索脚本库"一节确认 profile，再 `update.bat --apply` 补齐，**不要临时手写一个**。

### 工程引导类

| 需求 | 调什么 | 成功判据 |
|---|---|---|
| 给新项目装脚本栈 | 从目标项目根跑 `<仓库>\02_Template_Management\new_project_bat\new_project.bat` | `[DONE] Bootstrap completed.` |
| **把新工程接进文档体系** | `scaffold_project_docs(workspace_root, project_path, ...)` | 返回 `success=true`，`written_files` 里有五份文档 |
| **入库前自查**（绝对路径/工程外路径/死链/幂等） | `audit_project_docs(project_root, workspace_root)` | 返回 `passed=true` |
| 从模板同步脚本 | `<仓库>\02_Template_Management\update_scripts_bat\update_scripts.bat --apply` | `[DONE] Scripts updated.` |
| 重新生成项目 AGENTS.md | `.scripts\generate_agents.bat`（`--agent` 让 agent 补代码分析段） | `[OK] ...` |

> `scaffold_project_docs` / `audit_project_docs` 的实现不在插件里，而在脚本仓
> `<仓库>\02_Template_Management\project_docs_scaffold\`（插件只是薄壳）。
> 脚本仓没 clone 到 `<workspace>\scripts\Automated_Script_Summary` 时，
> 这两个 tool 返回 `SCAFFOLD_SCRIPT_MISSING`，此时直接跑同名的 `.ps1` 即可。

## MCP tool 优先

高频三类有结构化 MCP tool，**优先用 tool**（返回退出码、判据、日志路径，
不用自己解析 cmd 输出）；MCP 不可用时才回退上面表里的命令。

| 需求 | 首选 tool | tool 不可用时回退 |
|---|---|---|
| 编译 | `build_project(project_root, mode)` | `.scripts\build.bat build` |
| 烧录 + 校验 | `flash_project_image(project_root, verify=true)` | `.scripts\flash.bat --verify` |
| 录 RTT 日志 | `capture_rtt_logs(project_root, duration_s=30)` | `.scripts\rtt_logger.bat --duration 30` |
| 新工程接入 | `scaffold_project_docs(workspace_root, project_path)` | `<仓库>\02_Template_Management\project_docs_scaffold\scaffold_project_docs.ps1` |
| 入库自查 | `audit_project_docs(project_root, workspace_root)` | `<仓库>\02_Template_Management\project_docs_scaffold\audit_project_docs.ps1` |

tool 的参数契约与返回字段见 `references/mcp_tools.md`。

## 与 embedded-flash 的分工（别挑错）

| 需求 | 用哪个 |
|---|---|
| 编译、烧录+校验、RTT 录制 | **本 skill 的脚本 / `mcp-automation-stack`** |
| 串口会话、串口日志流、关键字匹配、读编译日志 | **`mcp-embedded-flash`** 的 `open_serial` / `read_serial` / `close_serial` / `match_patterns` / `read_build_log` |

同一需求两边都能做时：烧录 → `flash_project_image`；抓串口日志 → `open_serial` + `read_serial`。
不要用 `embedded-flash` 的 `flash_firmware` 代替 `flash_project_image` —— 前者不锁芯片型号、
不做读回校验、不认 `project.env.bat` 的配置。

## 先检索脚本库，再决定移植或新建（强制）

脚本仓 `Automated_Script_Summary` 的脚本库**主要供 AI 使用**。需要自动化脚本（编译/烧录/RTT/报告/修复/故障注入等）时，按下面的顺序决定，**不要先动手写**：

### 1. 先看本项目已有的入口

本项目 `.scripts\` 下已装了哪些脚本由所选 profile 决定，清单在 `.scripts\scripts.manifest`；
参数、退出码与成功判据查 `references/script_catalog.md`。已有能覆盖需求的脚本就直接用它。

### 2. 需要新能力时先检索脚本库

```bat
REM 脚本仓根：优先环境变量 SCRIPT_REPO_ROOT，未设置时用本机默认路径
set "SCRIPT_REPO_ROOT=D:\working_file\WorkSpace\scripts\Automated_Script_Summary"

REM 全量目录（脚本 id / 目标路径 / 依赖 / 说明）
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_REPO_ROOT%\02_Template_Management\script_manifest_tools\manifest_tools.ps1" -Action Catalog -RepoRoot "%SCRIPT_REPO_ROOT%"

REM 可选 profile 列表
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_REPO_ROOT%\02_Template_Management\script_manifest_tools\manifest_tools.ps1" -Action ListProfiles -RepoRoot "%SCRIPT_REPO_ROOT%"

REM 某个 profile 会带出哪些脚本（含 requires 依赖闭包）
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_REPO_ROOT%\02_Template_Management\script_manifest_tools\manifest_tools.ps1" -Action Resolve -RepoRoot "%SCRIPT_REPO_ROOT%" -Profiles "fix-build"
```

机器可读清单是 `<脚本仓根>\script_manifest.json`，人类可读目录与入库准入条件是
`<脚本仓根>\SCRIPT_LIBRARY.md`。脚本仓没 clone 到本机时，先 clone 或让用户指路径。

### 3. 有匹配脚本 → 优先移植，不重写

- 新项目：`<脚本仓根>\02_Template_Management\new_project_bat\new_project.bat --profile <name[,name...]>`
  （自动带出 `requires` 依赖闭包，并写 `.scripts\scripts.manifest`；**不传 `--profile` 一个脚本都不部署**）。
- 已有项目：`.scripts\update.bat --apply`（按本项目的 `scripts.manifest` 同步）。

### 4. 没有匹配脚本 → 才新建

如该能力在项目里反复使用且通用，必须按 `SCRIPT_LIBRARY.md` §2 上收入库：
去除项目专有硬编码 + per-script `AGENTS.md`（含依赖清单 / Transplant checklist）+
在 `script_manifest.json` 注册并加入 profile + 登记 `SCRIPT_LIBRARY.md` +
通过最小验证并记 `_tracking\CHANGELOG.md`。
**无文档、未登记 manifest 或可复用性不足的脚本不得存入脚本库**（留在项目里并标明不可复用）。

## 参考

- `references/script_catalog.md` —— 全量入口脚本、参数、退出码语义
- `references/mcp_tools.md` —— 三个 MCP tool 的参数与返回字段
- `references/dependencies.md` —— **新项目用这套工具的依赖清单**（skill 本身零依赖，
  项目要装脚本栈 + 填 env；MCP 可选）
- 模板仓 `SCRIPT_LIBRARY.md` / `script_manifest.json` —— 可移植脚本的统一目录、profile 与准入规则

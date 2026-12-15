# AGENTS.md — fix_build.bat

## 用途

编译失败后自动修复的循环。调 `build.bat`；失败时通过 `lib\agent_cli.ps1` 调**当前运行的 agent CLI** 读最新日志并提出「一次只改 1 个文件」的修复建议。一直循环到 build 通过或达到 `MAX_RETRY` 上限。

这个脚本**取代了过去把 build 错误粘到聊天窗口的工作流**。

## 调用方式

```bat
.scripts\fix_build.bat              REM 默认最多 5 轮
.scripts\fix_build.bat 3            REM 最多 3 轮
.scripts\fix_build.bat 8            REM 最多 8 轮
```

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 编译通过（在重试预算内） |
| 1 | 用完全部重试，编译仍然失败 |
| 2 | 当前 harness 的 agent CLI 不在 PATH（可用 `AGENT_HARNESS` / `AGENT_BIN` 覆盖） |
| 3 | 配置错误（缺 `project.env.bat`、`build.bat`、`lib\agent_cli.ps1` 等） |

## 输入

- `.scripts\build.bat` — 实际编译脚本
- `.scripts\project.env.bat` — 配置（通过 `build.bat` 间接读）

## 输出

- `build_logs/build_*.log` — 编译日志（由 `build.bat` 写）
- agent 修复输出（打到 stdout，可能含 diff）
- 最终退出码（见上表）

## 依赖

- `.scripts\build.bat`（必须存在）
- `.scripts\lib\agent_cli.ps1`（必须存在；按当前 harness 选 CLI：`mcode` / `codex` / `claude` / `dsh`）
- 当前 harness 的 CLI 在 PATH（或通过 `AGENT_HARNESS` / `AGENT_BIN` 指定）
- agent 必须能以 workspace-write 模式写 `<PROJECT_ROOT>`

## Agent 调用方式

脚本把下面的任务交给 `lib\agent_cli.ps1 -Sandbox workspace-write`，由它按当前 harness
拼出对应命令（MiniMax Code → `mcode exec --cwd ...`，Codex → `codex exec -C ... -s workspace-write`，
Claude → `claude -p --permission-mode acceptEdits`，DeepSeek → `dsh headless`）：

```
"Read the IAR build log at <LOG_PATH>. Project is <PROJECT_NAME> on MCU <MCU_FAMILY>.
 Fix the compile errors following AGENTS.md rules. Constraints: do not modify
 startup_*.s / startup_*.c; do not modify *.icf / *.sct linker scripts; do not
 modify .ewp / .eww project files; change at most 1 file per cycle; do not commit;
 print final git diff summary."
```

提示词里的硬约束（不动 startup/icf/ewp、每次最多 1 个文件、不 commit）是**第二道防线**——调用方的 sandbox/权限限定写工作区，提示词进一步限定 agent 能动什么。

## 已知问题

- agent 可能"修"了不想要的东西。每次成功后看 `git diff` 复核。
- 触发 rate limit 时 agent 返回非零。脚本**故意**继续 verify build（可能部分修复已经够）。
- 提示词是统一模板。项目级约束编辑本脚本里的 `-Prompt` 字符串。

## 自定义 agent 提示词

用编辑器打开本脚本，找 `lib\agent_cli.ps1` 调用的 `-Prompt` 字符串。可以加项目级约束，例如：

```
"Do not modify anything under driver/can/ (CAN stack is being reviewed separately).
 Do not change pin_mux.c (board-specific, hardware-verified)."
```

## 后续工作

- 加 `--dry-run` 让 Codex 只出修复计划，不应用
- 加 `--show-diff` 让成功路径也打印 diff
- 加指标日志：每修一次的尝试数、长期成功率

## 依赖清单（复制此脚本时一起搬）

`fix_build.bat` 仅在 `build.bat` 跑通后才有意义——它继承 `build.bat` 的所有依赖 + Codex CLI。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `01_Build_Automation/fix_build_bat/fix_build.bat` | `<PROJECT_ROOT>\.scripts\fix_build.bat` |
| 调用的 `build.bat`（必填） | `01_Build_Automation/build_bat/build.bat` | `<PROJECT_ROOT>\.scripts\build.bat` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 项目配置（必填） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `<PROJECT_ROOT>\.scripts\project.env.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `codex` CLI | `where codex` 能解析；见 `https://github.com/openai/codex` | 读日志，建议源码改动 |
| PowerShell | 5.1+（Windows 默认） | `build.bat` 用它生成时间戳 |
| `cmd.exe` | Windows 默认 | 脚本宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\fix_build_bat\fix_build.bat"  .scripts\fix_build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat"        .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat"      .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
```

## 移植后验证

```bat
where codex                          REM Codex CLI 在 PATH
test -f .scripts\fix_build.bat       REM 入口脚本存在
test -f .scripts\build.bat           REM build.bat（被它调）存在
test -f .scripts\lib\common.bat      REM helper 存在
test -f .scripts\project.env.bat     REM 配置存在
.scripts\build.bat build             REM 编译基线通过
.scripts\fix_build.bat 1             REM Codex 跑一轮；exit 0 或看 git diff
git status --short                   REM 复核 Codex 的改动
```

见 `build.bat`（每轮都调）、`common.bat`（env loader）、`auto_build_watcher.ps1`（会调它）。

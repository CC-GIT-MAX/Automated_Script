# AGENTS.md — 03_Helper_Libraries/agent_cli_ps1

## What it does

在自动化脚本里调用**当前正在运行的 agent harness 的 CLI**，而不是写死 `codex`。
用于 `fix_build.bat` 的编译自修循环、`generate_agents.ps1 -Agent` 的模型补齐、
以及 `weekly_report.ps1` / `monthly_report.ps1` 的报告合成。

支持的 harness：

| harness | CLI 命令 | 无交互调用 |
|---|---|---|
| `minimax` | `mcode` | `mcode exec --cwd <root> --prompt-mode coding <prompt>` |
| `codex` | `codex` | `codex exec --skip-git-repo-check -C <root> -s <sandbox> <prompt>` |
| `claude` | `claude` | `claude -p <prompt>`（workspace-write 时加 `--permission-mode acceptEdits`） |
| `deepseek` | `dsh` | `dsh headless <prompt>` |

## How to call it

```bat
REM 检查当前 harness 的 CLI 是否存在（0 = 找到，2 = 没找到，3 = 参数错）
powershell -NoProfile -ExecutionPolicy Bypass -File ".scripts\lib\agent_cli.ps1" -ProjectRoot "%CD%" -CheckOnly

REM 执行任务（workspace-write 可改工程文件；read-only 只读取）
powershell -NoProfile -ExecutionPolicy Bypass -File ".scripts\lib\agent_cli.ps1" -ProjectRoot "%CD%" -Sandbox workspace-write -Prompt "读编译日志并修复"
```

## Inputs / outputs

- 输入：`-ProjectRoot`（必填）、`-Prompt`（非 CheckOnly 必填）、`-Sandbox`（`workspace-write` / `read-only`，默认 `workspace-write`）、`-CheckOnly`。
- 输出：`-CheckOnly` 打印 `[agent] harness=<name> cli=<path>`；执行模式把 CLI 的 stdout/stderr 透传给调用方，退出码为 CLI 的退出码。
- 环境变量覆盖：
  - `AGENT_HARNESS=minimax|codex|claude|deepseek` — 强制指定 harness；
  - `AGENT_BIN=<path-or-command>` — 强制指定 CLI 可执行文件。

## Harness 识别顺序

1. `AGENT_HARNESS` 显式覆盖；
2. 环境变量标记：`MCODE_*` → minimax、`CLAUDECODE` / `CLAUDE_CODE_*` → claude、`CODEX_*` → codex、`DSH_*` / `DEEPSEEK_HARNESS` → deepseek；
3. 父进程链：`MiniMax Code.exe` / `mcode`、`codex.exe`、`claude.exe`、`DeepSeek Harness.exe` / `dsh`；
4. 以上都识别不到时，按 `mcode` → `codex` → `claude` → `dsh` 的顺序选 PATH 上第一个可用的 CLI。

**注意**：识别到当前 harness 后不会静默换用别的 harness。例如在 MiniMax Code 会话里 `mcode`
不可用时会直接退出码 2 并提示配置 `AGENT_BIN`；需要跨 harness 调用时显式设置 `AGENT_HARNESS`。

## Dependencies

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `03_Helper_Libraries/agent_cli_ps1/agent_cli.ps1`（本文件） |
| 项目本地必填文件 | 无（由调用方传入 `-ProjectRoot`） |
| 外部工具依赖 | 当前 harness 对应的 CLI：`mcode` / `codex` / `claude` / `dsh`；PowerShell 5.1+ |
| Bundle 根 | `.scripts\lib\agent_cli.ps1` |
| 复制后清单 | `powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\agent_cli.ps1 -ProjectRoot . -CheckOnly` 返回 0 |

## Known issues

- MiniMax Code CLI 官方 Windows 安装器（`irm https://filecdn.minimax.chat/public/install.ps1 | iex`）
  会装到 `%USERPROFILE%\.minimax-code\mcode.cmd`；脚本会自动探测该路径，即使当前 shell 的 PATH 尚未刷新也能找到。
  也可用 `AGENT_BIN` 显式指定可执行文件。
- Claude 的 `acceptEdits` 只自动接受文件编辑；需要执行 shell 命令时由调用方在 prompt 中约束或由用户配置权限。

## Transplant checklist

```bat
copy agent_cli.ps1 <项目>\.scripts\lib\agent_cli.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File <项目>\.scripts\lib\agent_cli.ps1 -ProjectRoot <项目> -CheckOnly
echo %ERRORLEVEL%
```

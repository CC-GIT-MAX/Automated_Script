# 依赖清单（把本 skill 用到新项目上）

> 按"少了会怎样"分四层。第 1 层是本 skill 自己的依赖，第 2 层是项目侧的，
> 第 3 层是 MCP（可选），第 4 层是硬件。

## 1. Skill 本身 —— 无代码依赖

| 项 | 内容 |
|---|---|
| 文件 | `SKILL.md`、`references/script_catalog.md`、`references/mcp_tools.md`（3 个，UTF-8 **无 BOM** + LF） |
| 分发位置（四选一，按宿主） | Codex → `~/.codex/skills/embedded-automation/`；MiniMax Code → `~/.minimax/skills/embedded-automation/`；Claude CLI → `$CLAUDE_CONFIG_DIR/skills/embedded-automation/`（本机 `D:\software_download\Claude\cli\data\skills`）；Claude Desktop → `D:\software_download\Claude\desktop-data\.claude\skills\` |
| 分发工具 | 模板仓库的 `05_Documentation\agent_integration\install_skills.bat`（幂等，复制模式） |
| 外部依赖 | **无**。不需要 Python、不需要联网、不需要 MCP、不需要硬件 |

没有 MCP 时 agent 会退回直接跑 `.scripts\*.bat`，功能不缺，只是结果要自己解析退出码。

## 1b. 脚本仓定位（AI 检索脚本库用）

| 项 | 内容 |
|---|---|
| 环境变量 | `SCRIPT_REPO_ROOT` —— 指向脚本仓根目录（该目录下有 `script_manifest.json` 与 `SCRIPT_LIBRARY.md`） |
| 本机默认值 | `D:\working_file\WorkSpace\scripts\Automated_Script_Summary` |
| 检索命令 | `manifest_tools.ps1 -Action Catalog \| ListProfiles \| Resolve -RepoRoot <脚本仓根>` |
| 移植方式 | 新项目：`new_project.bat --profile <name[,name...]>`；已有项目：`.scripts\update.bat --apply` |

> 换机器时只改 `SCRIPT_REPO_ROOT`（或用默认路径），skill 与项目脚本都不用动。
> 脚本仓没在本机时，先 clone，或让用户指出路径。

## 2. 项目侧脚本栈 —— 必需

skill 路由表里的每条命令都指向项目里的 `.scripts\`。这些文件由
`new_project.bat` 一次性装好（它也是"工程引导类"路由表里的入口）。

| 项 | 内容 |
|---|---|
| 项目本地必填文件 | 按 `--profile` 部署：`iar-jlink` = `.scripts\build.bat` / `flash.bat` / `rtt_logger.bat` / `auto_build_watcher.ps1` / `generate_agents.bat` / `update.bat`，以及 `.scripts\lib\` 下的 `common.bat` / `agent_cli.ps1` / `iar_log_check.ps1` / `jlink_result.ps1` / `jlink_run.ps1` / `rtt_logger.ps1` / `rtt_conf_check.ps1` / `prune_logs.ps1`；另加 `.scripts\project.env.bat` 与 `.scripts\scripts.manifest`。**不传 `--profile` 时一个脚本都不部署**；报告套件需 `--profile reports`，`lib\jlink_device.ps1` 需 `jlink-diag` |
| 模板仓库侧（不在项目里） | `02_Template_Management\new_project_bat\new_project.bat`、`02_Template_Management\update_scripts_bat\update_scripts.bat`、`02_Template_Management\script_manifest_tools\manifest_tools.ps1` |

### `project.env.bat` 必需且必须改的键

`new_project.bat` 会从模板复制一份 env，工具路径已填好，**下面这些必须按项目改**：

| 键 | 模板值 | 新项目要做什么 |
|---|---|---|
| `JLINK_DEVICE` | `YTM32B1MD14G0MLHT` | 换成目标芯片的**精确** J-Link device 名（族名会让 J-Link 弹选择框） |
| `IAR_PROJECT_FILE` | `Flexcan_Wakeup_Demo.ewp` | 换成真实 `.ewp` 文件名 |
| `IAR_CONFIG` | `FLASH` | 换成 IAR 里的 Configuration 名（大小写敏感） |
| `IAR_WARN_BASELINE` / `IAR_ERROR_BASELINE` | `0` / `0` | 先在干净树上编译一次，把实测 warning / error 数填进去 |
| `PROJECT_NAME` / `MCU_FAMILY` / `BOARD_NAME` | 模板值 | `new_project.bat` 会自动探测，探测不到就手填 |

只读、不改硬件的键（`JLINK_BIN` / `JLINK_RTT_VIEWER` / `JLINK_RTT_LOGGER` / `IAR_BIN` /
`JLINK_IF` / `JLINK_SPEED` / `RTT_CHANNEL` / `RTT_LOG_DURATION` / `RTT_LOG_DIR`）
在本机默认可用，**换机器才要改**。

### 固件侧

RTT 相关功能要求镜像里编进官方 SEGGER RTT（`SEGGER_RTT.c` / `SEGGER_RTT.h` /
`SEGGER_RTT_Conf.h` / `SEGGER_RTT_printf.c`）并登记进 `.ewp`，
且 `PRINTF()` 走 `SEGGER_RTT_Write(0, ...)`（channel 0）。
没集成的话 `capture_rtt_logs` 会返回 `RTT_NO_CONTROL_BLOCK`。

## 3. MCP（可选，装了才有结构化返回）

| 项 | 内容 |
|---|---|
| server 源码 | `D:\working_file\WorkSpace\tools\myself_mcp\mcp-automation-stack\`（独立 git 仓库） |
| 外部工具依赖 | Python ≥ 3.10、`uv`、`mcp` 包（首次 `uv sync` 需要联网） |
| 注册 | Codex：`~/.codex/config.toml` 的 `[mcp_servers.automation-stack]`；Claude：`claude mcp add automation-stack -s user -- <仓库>\run-server.cmd` |
| 运行时依赖 | 每个 tool 调 `<project_root>\.scripts\project.env.bat` + 对应的 `.bat`；`project_root` 由调用方传入，无全局状态 |

**换机器要改的硬编码路径**（本 skill 内共两处）：

1. 本文件里的 server 源码路径；
2. `references/mcp_tools.md` 开头那句 server 路径。

### 在其它宿主里注册（MiniMax Code 等）

不同宿主的 MCP 配置格式不一样，但**参数写法是同一个坑**：`args` 是数组，
**每个参数一个元素**。把整条命令塞进一个元素、再用逗号分隔，客户端会当成
一个参数传给可执行文件，server 起不来（实测：`[FAIL] ...`）。

MiniMax Code（表单 / JSON 两种模式）：

```json
{
  "automation-stack": {
    "transport": "stdio",
    "command": "uv",
    "args": [
      "--directory",
      "D:/working_file/WorkSpace/tools/myself_mcp/mcp-automation-stack",
      "run",
      "mcp-automation-stack"
    ],
    "enabled": true
  }
}
```

不依赖 PATH 的写法（`cmd.exe` + 包装器；JSON 里反斜杠要双写）：

```json
{
  "automation-stack": {
    "transport": "stdio",
    "command": "C:\\WINDOWS\\system32\\cmd.exe",
    "args": [
      "/c",
      "D:\\working_file\\WorkSpace\\tools\\myself_mcp\\mcp-automation-stack\\run-server.cmd"
    ],
    "enabled": true
  }
}
```

**没有 skill 机制的宿主**（MiniMax Code 等）拿不到本 skill 的路由表，
只能靠 MCP tool 的 description + server 的描述字段。所以注册时**把描述填上**，
并写明 `project_root` 传"含 `.scripts\` 的那层项目目录"——模型不会自己推断。

### MiniMax Code 的实际配置位置与格式

MiniMax Code 3.1.7 内嵌 **pi** 运行时，配置在用户目录：

| 内容 | 位置 |
|---|---|
| MCP 配置 | `C:\Users\25237\.minimax\mcp.json` |
| skill 根（用户级） | `C:\Users\25237\.minimax\skills\` |
| skill 根（项目级） | `<项目根>\.minimax\skills\` |
| 已连接 server 的工具清单 | `C:\Users\25237\.minimax\mcp-runtime-names.json`（`tools` 为空 = 还没连上） |

`mcp.json` 的真实 schema（**`type`，不是表单里那个"传输方式"字段名**）：

```json
{
  "mcpServers": {
    "automation-stack": {
      "type": "stdio",
      "enabled": true,
      "configured": true,
      "builtin": false,
      "description": "Embedded IAR/J-Link project automation. build_project - compile the project ... Pass project_root = the project folder that contains .scripts\\.",
      "command": "uv",
      "args": [
        "--directory",
        "D:/working_file/WorkSpace/tools/myself_mcp/mcp-automation-stack",
        "run",
        "mcp-automation-stack"
      ]
    }
  }
}
```

**加完 MCP / skill 后要重启 MiniMax Code**：它在启动时读 `mcp.json` 和 skill 目录，
运行中改文件不会热加载。判断是否真的生效：看 `mcp-runtime-names.json` 里
该 server 的 `tools` 数组有没有出现三个 tool。

## 3b. 已验证的启动方式

以下三种都能完成 MCP 握手并列出 3 个 tool（2026-10-29 实测）：

| 命令 | 参数 |
|---|---|
| `D:\software_download\Hermes\bin\uv.exe` | `--directory` `D:/.../mcp-automation-stack` `run` `mcp-automation-stack` |
| `C:\WINDOWS\system32\cmd.exe` | `/c` `D:\...\mcp-automation-stack\run-server.cmd` |
| `uv`（靠 PATH，用户级 `D:\software_download\Hermes\bin`） | 同第一行 |

## 4. 硬件

| 操作 | 需要 |
|---|---|
| `build_project` | IAR + `.ewp`，不需要板子 |
| `flash_project_image` | J-Link 探针 + 板子在位 + 固件已烧过 |
| `capture_rtt_logs` | J-Link 探针 + 板子在位 + 固件在跑 |
| 报告类 / 工程引导类 | 只要脚本栈，不需要板子 |

一个探针同时只能服务一个客户端：RTT Viewer、IAR 调试会话、`flash.bat`、
`rtt_logger.bat` 互斥。

## 换机器的检查清单

```bat
REM 1. 分发 skill
<仓库>\05_Documentation\agent_integration\install_skills.bat

REM 2. 装 MCP server 依赖（首次要联网）
cd /d D:\working_file\WorkSpace\tools\myself_mcp\mcp-automation-stack
uv sync --extra dev

REM 3. 改本文件与 references\mcp_tools.md 里的 server 路径

REM 4. 注册 MCP
claude mcp add automation-stack -s user -- D:\...\mcp-automation-stack\run-server.cmd
```

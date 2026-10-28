# AGENTS.md — build.bat

## 用途

包装 `iarbuild` 来编译 IAR 工程。把 stdout+stderr 重定向到 `build_logs/` 下带时间戳的日志文件。返回 IAR 的退出码。

## Build + Flash 链

`build.bat flash` 是对 `build.bat build` 与兄弟脚本 `flash.bat` 的薄封装：

1. 跑 `build.bat build`（退出码存在 `%RC%` 里）；
2. 如果 `%RC% == 0`，调 `%~dp0flash.bat`，把 `%RC%` 覆盖成它的退出码；
3. 末尾统一 `endlocal & exit /b %RC%`——哪个步骤最后设置 `%RC%`，谁就是最终退出码。

这是已经配好 `.scripts\flash.bat` 的项目的推荐入口。链式行为：**只有 build 成功才会调 flash**。完整烧录流程见 [flash.bat AGENTS.md](../flash_bat/AGENTS.md) 和 [operation_guides/11-flash.md](../../05_Documentation/operation_guides/11-flash.md)。

## 调用方式

项目里已经放了 `.scripts\build.bat` 后：

```bat
.scripts\build.bat                  REM 默认 build（按 IAR 配置里的 FLASH/Debug）
.scripts\build.bat build            REM 显式 build
.scripts\build.bat clean            REM 清中间文件
.scripts\build.bat rebuild          REM full rebuild (same as build)
.scripts\build.bat make             REM 增量 make
```

## 输入

从 `.scripts\project.env.bat` 读：

- `IAR_BIN` — `iarbuild.exe` 的完整路径
- `IAR_PROJECT_SUBPATH` — 放 `.ewp` 的目录
- `IAR_PROJECT_FILE` — `.ewp` 文件名
- `IAR_CONFIG` — build configuration 名（大小写敏感）
- `LOG_DIR` — 写日志的目录（默认 `build_logs`）
- `IAR_PARALLEL` — 可选。并行编译的进程数上限（例如 `1` = 串行）。留空 = IAR 默认
- `KEEP_LOGS` — 每个日志目录保留几个日志文件（默认 `5`，`0` = 全留）

## 输出

- `build_logs/<MODE>_<TIMESTAMP>.log` — 完整 IAR 输出
- 退出码 = IAR 退出码（0 = 成功，非 0 = 失败）

## 日志保留

build 跑完后调 `.scripts\lib\prune_logs.ps1`，把 `build_logs\<mode>_*.log` 里
最旧的删掉，只留最新的 `KEEP_LOGS` 个。
统计范围是**整个日志目录**（`build` / `clean` / `make` / `rebuild` 的日志一起排），
所以目录里最多就是 `KEEP_LOGS` 个文件，不会越攒越多。
控制台会打印一行 `[OK] Log retention: kept the newest N file(s), removed M old one(s)`。
helper 不在时跳过清理，不影响构建。

## 依赖

- `.scripts\project.env.bat`（配置）
- `.scripts\lib\common.bat`（加载 env，规范化路径）
- IAR 命令行 build 工具（`iarbuild.exe`）
- PowerShell（用来生成时间戳）

## 已知问题

- **IAR 9.x 不支持 `--log` flag** — 我们用 stdout/stderr 重定向代替。
- **wmic 在 Win10 22H2+ 已弃用** — 时间戳改用 PowerShell `(Get-Date)`。
- Win10 1709 及更早版本，长路径（>260 字符）会失败。
- **IAR 9.x 的 ninja 后端在并行编译时会偶发 `.rsp` 竞争** — 日志里是
  `[Su007]: Unable to open the command file "...o.rsp"` 或
  `could not open file "...o.iar_deps" for writing`。
  设 `IAR_PARALLEL=1` 走串行可以稳定避开（慢一些）。
- **一次失败的 build 会留下 `ninja.exe` 僵尸，独占锁住 `<config>\.ninja_log`**，
  之后每次 build 都报 `opening build log: Permission denied`。
  脚本现在会在 build 之前检测这个锁并给出可操作的提示（退出码 4），
  避免"报 Permission denied 但根因在别处"。详见 `_tracking/PITFALLS.md` entry 18。

## 后续工作

- 加 GCC ARM 工具链支持（替换 `iarbuild` 调用，env 模式保留）
- 加 `--quiet` 标志，关掉脚本 banner
- 加 ANSI 颜色输出（绿色 OK、红色 FAIL）

## 依赖清单（复制此脚本时一起搬）

要在新项目里用 `build.bat`，复现下面这个 on-disk layout 并拷贝列出的文件。拷完跑一遍末尾的 `移植后验证` 段。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `01_Build_Automation/build_bat/build.bat` | `<PROJECT_ROOT>\.scripts\build.bat` |
| env loader（必填） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 日志清理 helper | `03_Helper_Libraries/prune_logs_ps1/prune_logs.ps1` | `<PROJECT_ROOT>\.scripts\lib\prune_logs.ps1` |
| 项目配置（per-project，gitignored） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`（仅模板） | `<PROJECT_ROOT>\.scripts\project.env.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `iarbuild.exe` | 路径在 `project.env.bat` 的 `IAR_BIN` 里 | 编译 IAR 工程 |
| PowerShell | `powershell.exe` 5.1+ on Windows（默认） | ASCII 时间戳生成 |
| `cmd.exe` | Windows 默认 | 脚本宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat"        .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat"      .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
```

然后编辑 `.scripts\project.env.bat`，填 `IAR_BIN` / `IAR_PROJECT_SUBPATH` / `IAR_PROJECT_FILE` / `IAR_CONFIG` / `PROJECT_NAME` / `MCU_FAMILY`。

## 移植后验证

```bat
test -f .scripts\build.bat          REM 入口脚本存在
test -f .scripts\lib\common.bat     REM helper 存在
test -f .scripts\project.env.bat    REM 配置存在
type .scripts\project.env.bat       REM 确认 IAR_BIN 指向真实的 iarbuild.exe
.scripts\build.bat build            REM 退出码必须为 0
.scripts\build.bat clean            REM 退出码必须为 0
dir .scripts\build_logs             REM 日志目录已创建
```

见 `fix_build.bat`（会调本脚本）、`common.bat`（被本脚本加载的 helper）。

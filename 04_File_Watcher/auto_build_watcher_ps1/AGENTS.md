# AGENTS.md — auto_build_watcher.ps1

## 用途

PowerShell 脚本，监听源码树里的 `.c` / `.h` / `.cpp` / `.s` 文件变更。保存时自动调 `.scripts\build.bat build`。失败时问用户要不要调 `.scripts\fix_build.bat` 让 Codex 修。

消除手工的"保存 → 切到终端 → 跑 build"循环。

## 调用方式

在项目根的一个专用 PowerShell 窗口里：

```powershell
.\.scripts\auto_build_watcher.ps1
```

让窗口保持打开。`Ctrl+C` 停。

## 输入

- 工作目录必须含 `.scripts\build.bat` 和 `.scripts\fix_build.bat`
- 监听这些子目录（相对项目根）：
  - `app/`、`board/`、`platform/`、`middleware/`、`rtos/`
  - 任何缺失的目录静默跳过

## 输出

- 控制台输出每次保存的 build 状态
- 与 `build.bat` / `fix_build.bat` 同样的输出文件（`build_logs\build_*.log` 等）

## 行为

| 文件事件 | 动作 |
|---|---|
| `.c` / `.h` / `.cpp` / `.s` 保存 | 等 3 秒（去抖）→ 跑 `build.bat` |
| Build 成功 | 打 `[OK] Build succeeded` |
| Build 失败 | 提示：`Invoke codex to fix? (y/N)` → 输 Y，跑 `fix_build.bat 5` |

## 依赖

- PowerShell 5.0+（用 `System.IO.FileSystemWatcher`）
- `.scripts\build.bat`（必填）
- `.scripts\fix_build.bat`（可选，只有修代码提示时才需要）

## 已知问题

- **很多编辑器会触发多个 save 事件**（写临时文件、rename 到目标）。我们用 3 秒去抖，但手速很快的人仍可能多触发一次。
- **带特殊字符的文件路径** 可能让 watcher 困惑。用你的典型源码路径测一下。
- **超大目录树**（10000+ 文件）可能让 watcher 变慢。我们递归监听，但只监听已知子目录。
- **网络盘**对 FileSystemWatcher 不可靠。本地 SSD/NVMe 推荐。

## 后续工作

- 加 `--no-fix-prompt` 标志，失败时自动跑 `fix_build.bat`
- 加 `--watch=path1,path2` 标志，自定义监听路径
- 只在有 uncommitted changes 时 build（git status 检查）
- 加状态栏 / 系统托盘图标

## 依赖清单（复制此脚本时一起搬）

`auto_build_watcher.ps1` 在**目标项目里**跑（不是共享仓库的 utility）。它调 `.scripts\build.bat`，确认后调 `.scripts\fix_build.bat`。移植**整**个 automation stack，不只是这一个文件。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `04_File_Watcher/auto_build_watcher_ps1/auto_build_watcher.ps1` | `<PROJECT_ROOT>\.scripts\auto_build_watcher.ps1` |
| 调用的 `build.bat`（必填） | `01_Build_Automation/build_bat/build.bat` | `<PROJECT_ROOT>\.scripts\build.bat` |
| 调用的 `fix_build.bat`（fix 提示时必填） | `01_Build_Automation/fix_build_bat/fix_build.bat` | `<PROJECT_ROOT>\.scripts\fix_build.bat` |
| env loader（传递依赖） | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 项目配置（传递依赖） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` | `<PROJECT_ROOT>\.scripts\project.env.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.0+（`System.IO.FileSystemWatcher` 和 event handler） | watcher 进程本身 |
| `codex` CLI | `where codex` | 仅在用户接受修代码提示时用 |
| IAR 工具链 | 与 `build.bat` 相同 | 间接通过 `build.bat` |

**移植命令（cmd，在新项目根跑）**

```bat
REM 1. 复制 watcher 入口
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1" .scripts\auto_build_watcher.ps1

REM 2. 复制它会调用的 build / fix / common / env（每个都有自己的依赖链）
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat"     .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\fix_build_bat\fix_build.bat" .scripts\fix_build.bat
mkdir .scripts\lib
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat"     .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
```

推荐路径：用 `new_project.bat`（或 `update_scripts.bat`）装整栈，再在它上面跑 watcher。

## 移植后验证

```powershell
# 1. watcher 文件存在
Test-Path .\.scripts\auto_build_watcher.ps1

# 2. 它会调的 build 路径能跑
cmd /c ".\.scripts\build.bat build"                    # exit 0

# 3. 至少一个默认监听目录在项目里
Test-Path .\app; Test-Path .\board; Test-Path .\platform
Test-Path .\middleware; Test-Path .\rtos               # 任何一个存在就够

# 4. PowerShell 版本够新
$PSVersionTable.PSVersion                              # Major >= 5

# 5. 烟囱测试 watcher 跑 30s
powershell -NoProfile -ExecutionPolicy Bypass -File .\.scripts\auto_build_watcher.ps1
# 30s 后 Ctrl+C；确认 "Auto-build watcher started" banner 出现
```

见 `build.bat`（每次保存都调）、`fix_build.bat`（失败 + 用户选 Y 时调）、`new_project.bat`（推荐用一站式装整栈）。

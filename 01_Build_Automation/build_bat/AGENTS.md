# AGENTS.md — build.bat

## 用途

包装 `iarbuild` 来编译 IAR 工程。把 stdout+stderr 重定向到 `build_logs/` 下带时间戳的日志文件。

**成功判据有两道**：IAR 的退出码必须是 0；并且**不能新增 warning、error 必须是 0**
（质量门禁，见下）。两道都过才算成功。

## Build + Flash 链

`build.bat flash` 是对 `build.bat build` 与兄弟脚本 `flash.bat` 的薄封装：

1. 设 `DO_FLASH_AFTER=1`，**前向跳转**进 `:SUB_BUILD`（编译 + 质量门禁）；
2. 所有编译结局（成功 / 门禁不通过 / 门禁无法验证 / 编译失败）都汇到 `:POST_BUILD`；
3. `:POST_BUILD` 里若 `DO_FLASH_AFTER=1` 且 `%RC%==0`，调 `%~dp0flash.bat`，
   把 `%RC%` 覆盖成它的退出码；
4. 末尾统一 `endlocal & exit /b %RC%`——哪个步骤最后设置 `%RC%`，谁就是最终退出码。

链式行为：**只有 build 成功才会调 flash**。完整烧录流程见
[flash.bat AGENTS.md](../flash_bat/AGENTS.md) 和
[operation_guides/11-flash.md](../../05_Documentation/operation_guides/11-flash.md)。

> **两个曾经让这条链彻底跑不起来的坑，现在都堵上了：**
>
> 1. **`IAR_MODE` 的赋值时机**。`flash` 是**本脚本自己的模式名**，不是 iarbuild 的
>    命令。链里的编译步骤必须用 `iarbuild -build`，否则命令行变成
>    `iarbuild <proj> -flash FLASH`，iarbuild 报 `Unknown command "-"`，退出码 31。
>    现在 `:SUB_FLASH` 显式把 `IAR_MODE` 覆盖成 `build`。
> 2. **`call :SUB_BUILD` 会把环境拆了**。编译步骤的出口是 `:DONE`，那里有
>    `endlocal & exit /b %RC%`；被 `call` 进来时，`endlocal` 会连 `%RC%` 一起销毁，
>    回到调用点后 `if not %RC% EQU 0` 读到空值。现在**不用 `call :label`**，
>    改成一个标志位 + 前向跳转。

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
- `IAR_WARN_BASELINE` — 允许的 warning 上限（改动前的 warning 数 X1）。默认 `0`
- `IAR_ERROR_BASELINE` — 允许的 error 上限（改动前的 error 数 Y1）。默认 `0`
- `KEEP_LOGS` — 每个日志目录保留几个日志文件（默认 `5`，`0` = 全留）

## 输出

- `build_logs/<MODE>_<TIMESTAMP>.log` — 完整 IAR 输出
- 退出码：

| 码 | 含义 |
|---|---|
| 0 | IAR 退出码 0 **且** 质量门禁通过（或门禁不适用，见下） |
| 1 | IAR 退出码非 0（编译错误） |
| 3 | `.ewp` 找不到 |
| 4 | 残留 `ninja.exe` 锁住了 IAR 的 build log |
| 5 | 编译过了，但**质量门禁**没过（新增 warning，或有 error），**或门禁无法验证** |
| 99 | `lib\common.bat` 加载失败 |

## 质量门禁（warning / error）

判据是"**有没有比改动前多**"，不是"是不是零"：

```
X2 = 这次编译的 warning 数    X1 = IAR_WARN_BASELINE（改动前的 warning 数）
Y2 = 这次编译的 error 数      Y1 = IAR_ERROR_BASELINE（改动前的 error 数）

X2 > X1  或  Y2 > Y1   →  失败（退出码 5）
X2 <= X1 且 Y2 <= Y1   →  通过
```

两个基线默认都是 `0`，也就是"不许新增 warning、error 必须是 0"。
基线应该取**改动之前**那棵树编译出来的计数。

判定由 `lib\iar_log_check.ps1` 读 IAR 日志末尾的汇总行完成：

```
Total number of errors: 0
Total number of warnings: 2
```

门禁不通过时它会打印新增的 warning 原文，并给出该往 `project.env.bat` 里写的基线行。
**脚本不会自动改 `project.env.bat`** —— 要接受当前状态，自己把那行抄进去。

### 门禁有三种结果，不要把"没判"当成"判过了"

`clean` 模式不编译，没有汇总行，跳过门禁。增量 `make` 如果一个文件都不用重编，
IAR 报 `Build is up to date`，同样没有汇总行。这两种情况下**门禁根本没有执行**，
脚本会明确说出来，而不是假装通过：

```
[OK]  Build succeeded. (nothing recompiled -- quality gate not evaluated)
```

真正判不了（编过东西、日志却没有汇总行，或者门禁 helper 缺失）时，脚本**失败**
（退出码 5），因为**无法验证的门禁不等于通过的门禁**：

```
[FAIL] Build finished, but the warning/error gate could not be verified.
```

| 情况 | 退出码 | 输出 |
|---|---|---|
| 门禁执行了，且通过 | 0 | `[OK]  Build succeeded.` |
| 门禁执行了，且不通过 | 5 | `[FAIL] ... the warning/error gate rejected it.` |
| 没东西可编（`make` 空转 / `clean`） | 0 | `[OK]  Build succeeded. (... quality gate not evaluated)` |
| 该判却判不了（日志缺汇总行 / helper 缺失） | 5 | `[FAIL] ... the warning/error gate could not be verified.` |

**要确认门禁真的跑过，看全量 `build` / `rebuild` 的日志。** 增量 `make` 的日志
只有一行 `Build is up to date`，里面没有 `Total number of warnings:`，说明这次
没有产生新的计数 —— 不能拿它当"门禁通过"的证据。

## 日志保留

build 跑完后调 `.scripts\lib\prune_logs.ps1`，把 `build_logs\<mode>_*.log` 里
最旧的删掉，只留最新的 `KEEP_LOGS` 个。
统计范围是**整个日志目录**（`build` / `clean` / `make` / `rebuild` 的日志一起排），
所以目录里最多就是 `KEEP_LOGS` 个文件，不会越攒越多。
控制台会打印一行 `[OK] Log retention: kept the newest N file(s), removed M old one(s)`。
helper 不在时跳过清理，不影响构建。

## 依赖

- `.scripts\project.env.bat`（配置，含 `IAR_WARN_BASELINE` / `IAR_ERROR_BASELINE`）
- `.scripts\lib\common.bat`（加载 env，规范化路径）
- `.scripts\lib\iar_log_check.ps1`（质量门禁：读日志里的 warning/error 计数并比对基线）
- IAR 命令行 build 工具（`iarbuild.exe`）
- PowerShell（用来生成时间戳）

## 已知问题

- **这个文件里不要用 `call :label`**。历史上 cmd 的标签查找在这个文件里失灵过
  （`call :CHECK_NINJA_LOCK` 报 "The system cannot find the batch label specified"），
  残留 ninja 的检查因此**内联**在主流程里，只用 `goto`。
  （`update_scripts.bat` 里大量 `call :label` 是好的 —— 同一个坑不是全局的，
  但这个文件里已经踩过，别再把子程序加回来。）
  > **2026-10-30 更新**：当时的真正根因是**行尾**，不是标签查找本身。
  > 仓库的 `.bat` 当时全是 LF，cmd 的字节偏移算术在 LF 下会算错，`call :label`
  > 返回后跳到错误的行。现在 `.bat` 一律 CRLF（`_tracking/PITFALLS.md` entry 34），
  > `call :label` 在同样的位置是稳的。但**保持只用 `goto` 仍然是好习惯** ——
  > 本文件现在一个 `call :label` 都没有，flash 链也改成了标志位 + 前向跳转。
- **本文件必须是 CRLF 行尾**。LF 会让 cmd 跳到错误的行，而且**不报错**。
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
| 质量门禁 helper（必填） | `03_Helper_Libraries/iar_log_check_ps1/iar_log_check.ps1` | `<PROJECT_ROOT>\.scripts\lib\iar_log_check.ps1` |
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
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1"      .scripts\lib\iar_log_check.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
```

然后编辑 `.scripts\project.env.bat`，填 `IAR_BIN` / `IAR_PROJECT_SUBPATH` / `IAR_PROJECT_FILE` / `IAR_CONFIG` / `PROJECT_NAME` / `MCU_FAMILY`。

## 移植后验证

```bat
test -f .scripts\build.bat          REM 入口脚本存在
test -f .scripts\lib\common.bat     REM helper 存在
test -f .scripts\lib\iar_log_check.ps1     REM 质量门禁 helper 存在
test -f .scripts\project.env.bat    REM 配置存在
type .scripts\project.env.bat       REM 确认 IAR_BIN 指向真实的 iarbuild.exe
.scripts\build.bat build            REM 退出码必须为 0
.scripts\build.bat clean            REM 退出码必须为 0
dir .scripts\build_logs             REM 日志目录已创建
```

见 `fix_build.bat`（会调本脚本）、`common.bat`（被本脚本加载的 helper）。

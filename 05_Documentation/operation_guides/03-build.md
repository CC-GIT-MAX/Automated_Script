# IAR 自动编译：build.bat

## 用途

调用 `iarbuild.exe` 编译 IAR 工程，并把完整输出保存到 `build_logs\`。

## 前置条件

- 已完成 `project.env.bat` 配置。
- IAR Command Line Build Utility 可以运行。
- 在项目根目录执行。

## 命令

```powershell
.\.scripts\build.bat
.\.scripts\build.bat build
.\.scripts\build.bat clean
.\.scripts\build.bat rebuild
.\.scripts\build.bat make
```

| 模式 | 作用 |
|---|---|
| 无参数 / `build` | 标准编译 |
| `clean` | 清理中间文件 |
| `rebuild` | 全量重新编译（与 `build` 等价） |
| `make` | 增量构建 |

## 执行过程

1. `common.bat` 读取项目配置。
2. 拼接 `.ewp` 完整路径。
3. 检查 `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\.ninja_log` 有没有被残留的 `ninja.exe` 独占
   （有就报可操作的错误并退出码 4，见「常见问题」）。
4. 生成时间戳日志名。
5. 执行 `iarbuild <project> -<mode> <config> [-parallel N]`。
6. 返回 IAR 的退出码。
7. **质量门禁**：IAR 退出码为 0 时，再读日志里的 warning / error 计数，和基线比对
   （见下节）。不通过就把退出码换成 5。

## 输出与成功标志

日志示例：`build_logs\build_20260714_091500.log`。

| 退出码 | 含义 |
|---|---|
| 0 | IAR 退出码 0 **且** 质量门禁通过 |
| 1 | IAR 编译失败（有 error） |
| 3 | `.ewp` 找不到 |
| 4 | 残留 `ninja.exe` 锁住了 IAR 的 build log |
| 5 | 编译过了，但质量门禁没过（新增 warning，或有 error） |
| 99 | `lib\common.bat` 加载失败 |

出现失败时先打开最新日志：

```powershell
Get-ChildItem .\build_logs\*.log | Sort-Object LastWriteTime -Descending | Select-Object -First 1
```

## 质量门禁：不能新增 warning，error 必须是 0

IAR 的退出码只反映 error —— **warning 照常返回 0**。所以脚本额外加一道门禁，
判断这次编译有没有比改动前更差：

```
X2 = 这次的 warning 数     X1 = 改动前的 warning 数（基线）
Y2 = 这次的 error 数       Y1 = 改动前的 error 数（基线）

X2 > X1  或  Y2 > Y1   →  失败（退出码 5）
X2 <= X1 且 Y2 <= Y1   →  通过
```

基线写在 `project.env.bat`：

```bat
set "IAR_WARN_BASELINE=2"
set "IAR_ERROR_BASELINE=0"
```

两个默认值都是 `0`，也就是"**不许新增 warning、error 必须是 0**"。
基线取**改动之前**那棵树编译出来的计数；第一次接入时，先在干净树上编译一次，
把打印出来的计数填进去。

门禁不通过时输出长这样：

```
[iar] warnings: 2 (baseline 0)   errors: 0 (baseline 0)
[FAIL] New warnings: 2 > 0 (baseline).
       Fix them and build again. The offending lines:
       D:\...\StartupTest.c(429) : Warning[Pe223]: function "PRINTF" declared implicitly
[HINT] To accept the current state as the new baseline, set in project.env.bat:
         set "IAR_WARN_BASELINE=2"
```

**脚本不会自动改 `project.env.bat`**。要接受当前状态，把 `[HINT]` 里那行抄进去；
不想接受，就去修代码里的 warning。

计数来自 IAR 日志末尾的汇总行：

```
Total number of errors: 0
Total number of warnings: 2
```

`clean` 模式不编译、没有汇总行，跳过门禁。

## 日志保留

`project.env.bat` 里的 `KEEP_LOGS` 控制每个日志目录保留几个文件（默认 `5`，`0` = 全留）：

```bat
set "KEEP_LOGS=5"
```

每次 build 跑完，最旧的会被删掉，控制台打印一行：

```
[OK] Log retention: kept the newest 5 file(s), removed 2 old one(s): build_...log, ...
```

统计范围是**整个日志目录**（`build` / `clean` / `make` / `rebuild` 的日志一起排），
所以目录里最多 `KEEP_LOGS` 个文件。烧录日志（`flash_logs\`）同理。

## 常见问题

- **`[ERROR] A leftover ninja.exe is holding the IAR build log`（退出码 4）**
  上一次 build 失败后留下了 `ninja.exe`，它独占锁住了 IAR 的 build log。
  先清掉再重跑：

  ```powershell
  tasklist /FI "IMAGENAME eq ninja.exe"
  taskkill /IM ninja.exe /F        # 确认命令行是本项目的再杀
  .\.scripts\build.bat build
  ```

- **`[Su007]: Unable to open the command file "....o.rsp"` 或
  `could not open file "....o.iar_deps" for writing`**
  IAR 9.x 的 ninja 后端并行编译时的竞争。设 `IAR_PARALLEL=1` 走串行可以稳定避开：

  ```bat
  set "IAR_PARALLEL=1"
  ```

  写进 `.scripts\project.env.bat` 即可。两条都记在 `_tracking/PITFALLS.md` entry 18。

- IAR 命令能单独运行但脚本失败：检查带空格路径是否完整写在变量中。
- 日志为空：检查日志目录写权限。
- Configuration 错误：回到[项目参数配置](02-project-config.md)。
- 编译错误需要自动处理：继续阅读[agent 自动修复](04-fix-build.md)。

## 进阶：build 后接 flash（`build.bat flash`）

`build.bat` 增加了一个 `flash` 子命令，效果是：「先跑 `build.bat build`，退出码为 0 才调 `.scripts\flash.bat`；任何一步失败，退出码就是那一步的退出码，不出现前面的成功掩盖后面的失败」。完整的烧录与 RTT 准备在 [烧录与 RTT 观察](11-flash.md) 里讲。

```powershell
.scripts\build.bat flash           # build 成功后自动调 flash.bat
.scripts\build.bat build           # 单独跑
.scripts\flash.bat --verify        # 单独跑烧录 + verify
```

`flash.bat` 自身不会主动编译镜像——它假设你（或 `build.bat flash`）刚刚成功编译过了。这条设计是怕无意中用上一份过期镜像覆盖 Flash。

如果你的项目还没有 `flash.bat`，先跑一次 `update_scripts.bat --apply` 把它装上，或者从[烧录与 RTT 观察](11-flash.md)的「依赖文件清单与移植」段手动复制。

## 依赖文件清单与移植

要在一个新项目中使用 `build.bat`，复制下列三个文件即可形成一个最小可用包：

### 复制位置与目标

| 仓库内源文件 | 目标项目中的部署路径 |
|---|---|
| `01_Build_Automation\build_bat\build.bat` | `.scripts\build.bat` |
| `03_Helper_Libraries\common_bat\common.bat` | `.scripts\lib\common.bat` |
| `03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1` | `.scripts\lib\iar_log_check.ps1` |
| `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` | `.scripts\project.env.bat` |

### 一次性移植命令

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat" .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1" .scripts\lib\iar_log_check.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
notepad .scripts\project.env.bat
```

### 移植后验证

```bat
test -f .scripts\build.bat                                  REM 主入口存在
test -f .scripts\lib\common.bat                             REM 环境加载器存在
test -f .scripts\project.env.bat                            REM 配置存在
type .scripts\project.env.bat | findstr IAR_BIN             REM 含 IAR 路径
test -f .scripts\lib\iar_log_check.ps1                      REM 质量门禁 helper 存在
.scripts\build.bat build                                    REM 退出码必须为 0
.scripts\build.bat clean                                    REM 退出码必须为 0
```

外部工具：`iarbuild.exe`（IAR 命令行构建工具，路径在 `IAR_BIN` 中）、PowerShell（生成时间戳）。


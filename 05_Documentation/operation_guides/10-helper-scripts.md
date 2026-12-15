# 内部辅助脚本

这些文件由用户入口脚本自动调用，正常情况下不需要直接运行。

## common.bat

位置：项目中的 `.scripts\lib\common.bat`。

作用：定位项目根目录、加载 `.scripts\project.env.bat`、提供公共变量。`build.bat`、`fix_build.bat` 和报告包装器依赖它。

故障表现：配置文件缺失或变量为空。处理方式是先检查[项目参数配置](02-project-config.md)，不要把项目参数硬编码进 `common.bat`。

## compare_hash.ps1

位置：共享仓库 `03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1`。

作用：比较两个文件的 SHA256，向更新器输出 `SAME` 或差异结果。它由 `update_scripts.bat` 调用。

调试示例：

```powershell
& "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1" "file-a" "file-b"
```

## jlink_result.ps1

位置：项目中的 `.scripts\lib\jlink_result.ps1`。

作用：读 J-Link Commander 的会话日志，判断这次烧录成功没有、实际用的是哪个芯片、verify（读回比对）
阶段跑没跑。`JLink.exe` 的退出码恒为 0 —— 失败也是 0 —— 所以只能看日志。

它由 `flash.bat` 在烧录结束后调用，把退出码透传：0 成功 / 1 烧录失败 / 2 校验失败 / 3 芯片没被配置锁死。

调试示例：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_result.ps1 `
  -LogFile .\flash_logs\flash_20261028_113830.log -ConfigDevice YTM32B1MD1 -RequireVerify
```

## jlink_run.ps1

位置：项目中的 `.scripts\lib\jlink_run.ps1`。

作用：跑一次 J-Link Commander 会话，带**硬超时**。由 `flash.bat` 调用。

存在的理由：`JLink.exe` 可能永远不返回 —— 卡在模态对话框（"Device Selection"）上，或者目标不再
应答 SWD。批量脚本卡在那里等鼠标点击比直接失败更糟，所以到点强制结束。

## jlink_device.ps1

位置：项目中的 `.scripts\lib\jlink_device.ps1`。

作用：把 `project.env.bat` 里的 `JLINK_DEVICE` 解析成 J-Link 精确的 device 名。它让 J-Link 跑
`ExpDevList` 导出 DLL 的设备表（只导表，不连目标），按"精确 → 唯一前缀 → 多个前缀取第一个"定出名字。

**这是手工工具，`flash.bat` 不调用它。** 导出设备表会刷新 J-Link 的设备数据库，让 J-Flash /
RTT Viewer 这类工具重新校验自己工程里的芯片，选的型号这个版本不认识时它们就弹选择框 ——
用户的烧录脚本会被拖出一个要手动点的框。

手工跑一次，把精确名字抄进 `project.env.bat`，之后就不用再跑了：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_device.ps1 `
  -JLinkBin "D:\IAR_AND_JLINK\JLink\JLink.exe" -Device YTM32B1MD1
```

## weekly_report.ps1 / monthly_report.ps1

位置：项目 `.scripts\`。它们负责日期计算、日报采集、agent 调用和 Markdown 写入；对应 `.bat` 负责加载项目配置并翻译 `--from`、`--to`、`--month`、`--no-agent` 参数。

用户应运行：

```powershell
.\.scripts\weekly_report.bat
.\.scripts\monthly_report.bat
```

只有在调试 PowerShell 内部实现时才直接执行 `.ps1`，且必须提供 `-ProjectRoot` 等参数。

## rtt_logger.ps1

位置：项目中的 `.scripts\lib\rtt_logger.ps1`。由 `rtt_logger.bat` 调用。

作用：起官方的 `JLinkRTTLogger.exe`，录一段固定时长，把 RTT 流写成主机文件，
并根据 Logger 自己的 stdout 判断"到底连上没、有没有数据"。

为什么不用 RTT Viewer：Viewer 的 logging 是 GUI 专属
（`Terminal → Logging → Start Terminal Logging`），脚本点不了；Logger 才有命令行：

```bat
JLinkRTTLogger.exe -Device <dev> -If <if> -Speed <kHz> -RTTChannel <n> <输出文件>
```

固件侧因此**不需要**额外的日志缓存 —— RTT 是流式的，调试器直接读走数据。

退出码：`0` 录到数据 / `1` Logger 程序不存在 / `2` 目标上没有 RTT 控制块 /
`3` 连上但窗口内无数据 / `4` Logger 没生成文件。

## 维护要求

修改任何 helper 前先阅读根 `AGENTS.md` 和 `_tracking\PITFALLS.md`，并重新验证所有调用它的用户入口脚本。

## 依赖文件清单与移植（helper 自身 + 使用它的入口脚本）

helper 不是独立运行的脚本，移植时必须连同其调用方一起复制。

### common.bat

| 仓库内源文件 | 部署路径 |
|---|---|
| `03_Helper_Libraries\common_bat\common.bat` | `.scripts\lib\common.bat` |
| `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` | `.scripts\project.env.bat` |
| `01_Build_Automation\build_bat\build.bat` | `.scripts\build.bat`（至少一个调用方） |

### compare_hash.ps1

| 仓库内源文件 | 部署路径 |
|---|---|
| `03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1` | `<TEMPLATE_DIR>\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1`（与 `update_scripts.bat` 的相对路径一致） |

### jlink_result.ps1

| 仓库内源文件 | 部署路径 |
|---|---|
| `03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1` | `.scripts\lib\jlink_result.ps1` |
| `01_Build_Automation\flash_bat\flash.bat` | `.scripts\flash.bat`（调用方，必须一起复制） |

### jlink_run.ps1

| 仓库内源文件 | 部署路径 |
|---|---|
| `03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1` | `.scripts\lib\jlink_run.ps1` |
| `01_Build_Automation\flash_bat\flash.bat` | `.scripts\flash.bat`（调用方，必须一起复制） |

### jlink_device.ps1

| 仓库内源文件 | 部署路径 |
|---|---|
| `03_Helper_Libraries\jlink_device_ps1\jlink_device.ps1` | `.scripts\lib\jlink_device.ps1` |

### weekly_report.ps1 / monthly_report.ps1

| 仓库内源文件 | 部署路径 |
|---|---|
| `02_Template_Management\weekly_report_bat\weekly_report.ps1` | `.scripts\weekly_report.ps1`（与 `.bat` 同目录） |
| `02_Template_Management\monthly_report_bat\monthly_report.ps1` | `.scripts\monthly_report.ps1`（与 `.bat` 同目录） |

### rtt_logger.ps1

| 仓库内源文件 | 部署路径 |
|---|---|
| `03_Helper_Libraries\rtt_logger_ps1\rtt_logger.ps1` | `.scripts\lib\rtt_logger.ps1` |
| `01_Build_Automation\rtt_logger_bat\rtt_logger.bat` | `.scripts\rtt_logger.bat`（调用方，必须一起复制） |

### 一次性移植命令

```bat
REM common.bat 与一个调用方（build.bat）的最小包
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat" .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
```

```bat
REM compare_hash.ps1：必须放在与 update_scripts.bat 相对路径匹配的位置
mkdir "<TEMPLATE_DIR>\03_Helper_Libraries\compare_hash_ps1" 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1" "<TEMPLATE_DIR>\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1"
```

```bat
REM jlink_result.ps1：flash.bat 的判定 helper
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1" .scripts\lib\jlink_result.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\flash_bat\flash.bat" .scripts\flash.bat
```

```bat
REM jlink_run.ps1：J-Link 会话 runner
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1" .scripts\lib\jlink_run.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\flash_bat\flash.bat" .scripts\flash.bat
```

```bat
REM jlink_device.ps1：芯片型号核对工具（可选，手工用）
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_device_ps1\jlink_device.ps1" .scripts\lib\jlink_device.ps1
```

### 移植后验证

```bat
test -f .scripts\lib\common.bat                       REM common.bat 就位
test -f .scripts\build.bat                            REM 调用方存在
.scripts\build.bat build                              REM 调用方可加载 common.bat
dir "<TEMPLATE_DIR>\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1"
"<TEMPLATE_DIR>\update_scripts.bat"                   REM dry-run 成功
test -f .scripts\lib\jlink_result.ps1                REM helper 就位
.scripts\flash.bat --verify                           REM 端到端：退出码 0
test -f .scripts\lib\jlink_run.ps1                    REM J-Link 会话 runner 就位
```


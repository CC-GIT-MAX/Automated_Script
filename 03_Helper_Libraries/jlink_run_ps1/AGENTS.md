# AGENTS.md — jlink_run.ps1

## 用途

跑一次 J-Link Commander 会话，带**硬超时**。由 `flash.bat` 调用。

为什么需要它：`JLink.exe` 可能永远不返回 —— 卡在模态对话框上（"Device Selection"），
或者目标不再应答 SWD。批量脚本卡在那里等鼠标点击，比直接失败更糟。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File jlink_run.ps1 `
  -JLinkBin <JLink.exe> -Script <commander .jlink> -LogFile <日志> `
  [-Device <名字>] [-If <swd|jtag>] [-Speed <kHz>] [-Timeout <秒>] `
  [-SerialNumber <S/N>]
```

## 输入

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `-JLinkBin` | 是 | - | `JLink.exe` 路径 |
| `-Script` | 是 | - | commander 脚本（`.jlink`）路径，由 `flash.bat` 生成 |
| `-LogFile` | 是 | - | J-Link 的 stdout/stderr 写到这里；目录不存在会先建 |
| `-Device` | 否 | 空 | 芯片型号，用官方批量参数 `-device` 下发。留空则不传 |
| `-If` | 否 | `SWD` | 接口 |
| `-Speed` | 否 | `4000` | 接口速度 kHz |
| `-Timeout` | 否 | `300` | 超时秒数，下限 5 秒 |
| `-SerialNumber` | 否 | 空 | **探针 S/N**，映射为 `JLink.exe` 的 `-SelectEmuBySN <SN>`。留空则不传（见"已知问题"里的多探针坑） |

## 输出

- J-Link 的完整输出落在 `-LogFile`（stdout + stderr 合并）
- stdout 打印 `[jlink] J-Link exited with code <n>`，超时时打印 `[FAIL] ...` 和原因

## 退出码

| 码 | 含义 |
|---|---|
| 0 | J-Link 结束，退出码 0 |
| 1 | J-Link 结束，退出码非 0 |
| 2 | 超时，被杀掉（`flash.bat` 映射成退出码 1） |
| 3 | `JLink.exe` 或 commander 脚本不存在（`flash.bat` 映射成退出码 3） |

## 依赖

| 依赖 | 说明 |
|---|---|
| `JLink.exe`（`JLINK_BIN`） | 必须是 Commander，不是 J-Flash |
| Windows PowerShell 5.1+ | 起进程 + 等超时 |

## 已知问题

- **超时期间 J-Link 不会自己清理现场**，被强杀后探针由驱动重新接管。短时间重试没问题。
- **日志是块缓冲的**：J-Link 退出（或被杀）时才落盘。被杀时可能只留下部分内容。
  ⇒ 卡死时日志 0 字节是"被 kill 的缓冲全丢"，**不代表 J-Link 一个字都没打印**。
- 不做**芯片**选择：`-device` 传什么就是什么，J-Link 自己的芯片选择对话框不在这里处理。
- **多个 J-Link 同时在场时必须给 `-SerialNumber`**：SEGGER 工具会停下来问"用哪个仿真器"，
  而这里的 stdin 是一个空文件、没人能回答 ⇒ 进程一直等到超时被杀，日志 0 字节。
  根因与实测见本工程 `docs/STATUS.md` §40.7、`docs/KNOWN_ISSUES.md`（2026-12-16 记录）。
- **stdin 必须是一个空行，不能是 0 字节文件**：Commander 会打印 `JTAGConf>` 并把**下一行**读作链位置答案。
  0 字节 stdin 触发 EOF 后，commander 脚本的下一行（`loadfile`）被当成答案吃掉 ——
  闪存根本没写，但退出码仍是 0（假成功）。

## 后续工作

- 超时后自动重试一次（有些板子第一次连接会失败）
- 支持"连接下复位"（connect under reset）以对付不再应答 SWD 的目标

## 依赖清单（复制此脚本时一起搬）

`jlink_run.ps1` 是叶子 helper，**不**依赖其它仓库文件，但调用它的 `flash.bat` 必须能找到它。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/jlink_run_ps1/jlink_run.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_run.ps1` |
| 调用方（必填） | `01_Build_Automation/flash_bat/flash.bat` | `<PROJECT_ROOT>\.scripts\flash.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `JLink.exe` | 路径在 `JLINK_BIN` | 跑 commander 脚本 |
| PowerShell | 5.1+ on Windows | 起进程 / 等超时 |

**移植命令（cmd，在新项目根跑）**

    mkdir .scripts\lib 2>nul
    copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1" .scripts\lib\jlink_run.ps1

## 移植后验证

    test -f .scripts\lib\jlink_run.ps1                     REM helper 在位
    powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_run.ps1 -JLinkBin "D:\IAR_AND_JLINK\JLink\JLink.exe" -Script .scripts\fake.jlink -LogFile %TEMP%\jl_probe.log -Timeout 10
    REM 期望：要么打印退出码，要么打印超时信息；两种都不该把脚本挂死
    .scripts\flash.bat --verify                            REM 端到端：退出码 0

见 `flash.bat`（调用它）、`jlink_result.ps1`（判定这次会话的结果）。

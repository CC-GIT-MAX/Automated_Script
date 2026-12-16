# AGENTS.md — jlink_inject.ps1

## What it does

运行时故障注入：通过 J-Link 在**指定时刻**往**指定地址**写一个 32 位值，
可先复位再等 `-AtMs` 后写，写完回读一次并恢复运行。

为什么需要它：每一轮验证都手写一个 `.jlink` 文件（注入 / 恢复 / 延迟注入 / 复位）。
参数化后只改 `-Addr` / `-Value` / `-AtMs` 即可；延迟注入（故障保持到收口）也能一条命令写完。

## How to call it

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File jlink_inject.ps1 `
  -JLinkBin <JLink.exe> -Addr 0x48010000 -Value 0x00000200 `
  [-AtMs 1500] [-Reset] [-Device <名字>] [-If JTAG] [-Speed 4000] `
  [-LogFile <日志>] [-Timeout <秒>]
```

例子（GD32A511_MCAL_Verify 的 CAN0 无 ACK 注入 —— 拉高 PE9/CAN0_STB）：

```powershell
# reset, run the app, wait 1.5 s, then set GPIOE bit9
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_inject.ps1 `
  -JLinkBin "D:\IAR_AND_JLINK\JLink\JLink.exe" -Device GD32A511BZ -If JTAG -Speed 4000 `
  -Addr 0x48010000 -Value 0x00000200 -AtMs 1500 -Reset -LogFile logs\inject.log

# restore
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_inject.ps1 `
  -JLinkBin "D:\IAR_AND_JLINK\JLink\JLink.exe" -Device GD32A511BZ -If JTAG -Speed 4000 `
  -Addr 0x48010000 -Value 0x00000000 -LogFile logs\restore.log
```

生成的 Commander 脚本：

```
ExitOnError 1
connect
r            (only with -Reset)
g            (only with -Reset)
Sleep <AtMs> (only when AtMs > 0)
h
w4 <Addr>, <Value>
mem32 <Addr> 1
g
exit
```

## Inputs

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `-JLinkBin` | 是 | - | `JLink.exe` 路径 |
| `-Addr` | 是 | - | 要写的 32 位寄存器地址（如 `0x48010000`） |
| `-Value` | 是 | - | 要写入的 32 位值（如 `0x00000200`） |
| `-AtMs` | 否 | `0` | 写之前等多少毫秒（配合 `-Reset` 用于延迟注入） |
| `-Reset` | 否 | 关 | 先 `r` 复位再 `g` 运行，然后等 `-AtMs` 再写 |
| `-Device` | 否 | 空 | 芯片型号，透传给 `jlink_run.ps1` |
| `-If` | 否 | `JTAG` | 接口，透传给 `jlink_run.ps1` |
| `-Speed` | 否 | `4000` | 接口速度 kHz，透传给 `jlink_run.ps1` |
| `-LogFile` | 否 | `%TEMP%\jlink_inject_<ts>.log` | J-Link 输出日志 |
| `-Timeout` | 否 | `0`（自动） | 超时秒数；自动取 `ceil(AtMs/1000)+60`，不小于它 |
| `-SerialNumber` | 否 | 空 | 探针 S/N，透传给 `jlink_run.ps1`（→ `JLink.exe -SelectEmuBySN`）。**PC 上接了多个 J-Link 时必填**，否则 Commander 会卡在"选哪个仿真器"上直到超时 |

## Outputs

- J-Link 完整输出落在 `-LogFile`
- stdout 打印 `[inject] addr=... value=... at_ms=... reset=0/1`、回读行、`[inject] done, exit=<n>`

## Exit code

| 码 | 含义 |
|---|---|
| 0 | Commander 结束，退出码 0 |
| 1 | Commander 结束，退出码非 0 |
| 2 | 超时被杀（由 `jlink_run.ps1` 返回） |
| 3 | `JLink.exe` 或同目录的 `jlink_run.ps1` 不存在 |

## Dependencies

| 依赖 | 说明 |
|---|---|
| `lib\jlink_run.ps1` | 同目录；带硬超时跑 Commander，本脚本通过 `&` 调用它 |
| `JLink.exe` | 必须是 Commander，不是 J-Flash |
| Windows PowerShell 5.1+ | — |

## Known issues

- **探针独占**：`-AtMs` 睡眠期间 J-Link 会话一直占着探针，**不能同时跑 `rtt_logger.bat`**；
  注入与抓取必须串行（先注入，再抓）。
- 不做读-改-写：`-Value` 是**绝对写入值**。要置位 / 清位请自己先读（`mem32` 看日志里的回读行）
  再算新值，避免把同寄存器的其它位冲掉。
- 时长为毫秒级 `Sleep`，1~2 ms 的抖动属正常。

## Future work

- 支持 `-SetBits` / `-ClearBits` 做读-改-写
- 支持一次脚本里多个注入点（同一会话内多个时间点）

## Dependencies list (copy together)

`jlink_inject.ps1` 不是叶子：它调用同目录的 `jlink_run.ps1`（必须一起搬）。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/jlink_inject_ps1/jlink_inject.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_inject.ps1` |
| 被调用 helper（必填） | `03_Helper_Libraries/jlink_run_ps1/jlink_run.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_run.ps1` |

**External tool dependencies**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `JLink.exe` | 路径在 `project.env.bat` 的 `JLINK_BIN` | 跑 commander 脚本 |
| PowerShell | 5.1+ on Windows | 生成脚本 / 起进程 |

**Transplant commands (cmd, run in the new project root)**

    mkdir .scripts\lib 2>nul
    copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_inject_ps1\jlink_inject.ps1" .scripts\lib\jlink_inject.ps1
    copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1" .scripts\lib\jlink_run.ps1

## Transplant checklist

1. `.scripts\lib\jlink_inject.ps1` 与 `.scripts\lib\jlink_run.ps1` 都在位
2. 跑一次立即写：`jlink_inject.ps1 -JLinkBin <...> -Addr 0x48010000 -Value 0x00000000`
   → 退出码 0，日志里有回读行
3. 跑一次延迟注入：`-Reset -AtMs 1500`，确认日志里 `Sleep 1500` 生效且耗时对得上
4. 跑完后用 `.scripts\rtt_logger.bat` 抓一段，确认固件行为符合预期
5. 确认没有把 `.jlink` 文件写进工程仓库（生成物在 `%TEMP%`）

见 `jlink_run.ps1`（被本脚本调用）、`flash.bat`（同样走 `jlink_run.ps1`）。

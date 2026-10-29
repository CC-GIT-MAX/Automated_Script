# AGENTS.md — jlink_result.ps1

## 用途

读一份 J-Link Commander 会话日志，判断这次烧录到底成没成、用的哪个芯片、verify 阶段跑没跑。

由 `flash.bat` 在 JLink 跑完之后调用。**不是**独立工具，正常不直接跑。

为什么需要它：`JLink.exe` 的退出码恒为 0 —— 命令写错、下载失败、校验不一致，进程照样返回 0。
唯一可信的证据在日志里，只能靠解析日志。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File jlink_result.ps1 `
  -LogFile <JLink 日志> [-ConfigDevice <JLINK_DEVICE>] [-RequireVerify]
```

## 输入

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `-LogFile` | 是 | - | J-Link 会话日志路径（`flash_logs\flash_<ts>.log`）。文件不存在或为空时直接判失败 |
| `-ConfigDevice` | 否 | 空 | `project.env.bat` 里的 `JLINK_DEVICE`。只用来对比"J-Link 实际选的芯片"，不一致时打一行提示 |
| `-RequireVerify` | 否 | 关 | 打开后，verify 阶段没跑或比对不一致都判失败（退出码 2） |

## 判定依据

| 日志里的东西 | 含义 |
|---|---|
| `Device "xxx" selected.` | J-Link 实际使用的芯片型号 |
| `Please specify device ...` / `Type '?' for selection dialog` | J-Link 认为设备名有歧义，要操作员选芯片 —— 芯片没被配置锁死 |
| `J-Link>loadfile` 到下一个 `J-Link>` 之间的块 | 这次下载的过程与结果 |
| 块里单独的 `O.K.` 行 | 下载完成（`Connecting to J-Link via USB...O.K.` 这种不算） |
| 块里 `failed` / `error` / `Unknown command` / `cannot` | 下载过程报错 |
| `J-Link: Flash download: Total: ... Verify: 1.441s ...` | 读回比对阶段（`loadfile` 内部的 Verify 阶段） |
| `J-Link: Flash download: Bank 0 @ ...: Skipped. Contents already match` | 片内内容已与镜像一致，J-Link 跳过下载（compare 阶段已经比对过） |

## 输出

stdout 是纯 ASCII 的状态行，正常时形如：

```
[jlink] Device  : YTM32B1MD14G0MLHT
[jlink] Note    : JLINK_DEVICE=YTM32B1MD1 is not a J-Link device name;
                  J-Link resolved it to YTM32B1MD14G0MLHT. Put the exact name in
                  project.env.bat to pin the chip.
[jlink] Flash   : J-Link: Flash download: Bank 0 @ 0x00000000: 2 ranges affected (240640 bytes)
[jlink] Result  : O.K.
[jlink] Verify  : read-back compare ran (1.441s)
```

失败时打 `[FAIL] ...` 并说明原因，最后给出日志路径。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 烧录成功（带 `-RequireVerify` 时校验也通过） |
| 1 | 烧录失败：日志里没有 `loadfile`、`loadfile` 块里报错、或块里没有 `O.K.` |
| 2 | 校验失败：verify 阶段报不匹配，或日志里既没有 verify 阶段也没有"内容已一致" |
| 3 | 芯片没被配置锁死：J-Link 弹了设备选择框 |

`flash.bat` 把这三个码直接透传成自己的 1 / 2 / 3。

## 依赖

无外部依赖。只用 Windows PowerShell 5.1+ 的 `Get-Content` 和正则。

## 已知问题

- **只认 Commander 的英文日志**。`JLink.exe` 的输出语言是英文的；换成其它语言或用 J-Flash GUI 的日志
  都不适用。
- **`O.K.` 是唯一的成功标记**。不同 J-Link 版本的措辞若变了，需要改这里 —— 先看一份失败日志再改，
 别猜。
- **verify 判的是 J-Link 自己的比对**：要么是 `loadfile` 里的 `Verify:` 读回比对阶段，要么是
  `Contents already match`（片内已一致，J-Link 跳过下载）。都不是独立的第二次读回。
- 只看 `loadfile` 块里的错误。连接阶段的告警（比如 cache 提示）不算失败。

## 后续工作

- 加 `-ExpectDevice <name>`：配置名和实际芯片不一致时判失败，而不是只打提示
- 支持 J-Flash 的日志格式
- 支持读回比对（`SaveBin` + 与镜像逐字节比较），做真正的二次校验

## 依赖清单（复制此脚本时一起搬）

`jlink_result.ps1` 是叶子 helper，**不**依赖其它仓库文件，但调用它的 `flash.bat` 必须能找到它。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/jlink_result_ps1/jlink_result.ps1` | `<PROJECT_ROOT>\.scripts\lib\jlink_result.ps1` |
| 调用方（必填） | `01_Build_Automation/flash_bat/flash.bat` | `<PROJECT_ROOT>\.scripts\flash.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows | 解析日志 |
| `cmd.exe` | Windows 默认 | `.bat` 包装宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1" .scripts\lib\jlink_result.ps1
```

`flash.bat` 用 `%~dp0lib\jlink_result.ps1` 找它；**找不到直接退出码 3**（没有它就没法判断烧录结果）。

## 移植后验证

```bat
test -f .scripts\lib\jlink_result.ps1              REM helper 在位
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_result.ps1 -LogFile .scripts\flash_logs\flash_*.log
REM 上一条对通配符不生效，用真实文件名：
dir /b .scripts\flash_logs\flash_*.log
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\jlink_result.ps1 -LogFile <上面那个文件> -RequireVerify
echo %ERRORLEVEL%                                    REM 期望 0
.scripts\flash.bat --verify                          REM 端到端：退出码 0
```

见 `flash.bat`（调用它）、`update_scripts.bat`（同步它）。

# 烧录与 RTT 观察：flash.bat 与 JLink RTT

## 用途

在 `build.bat build` 之后，把刚生成的镜像烧录到芯片并开机运行；通过 JLink RTT Viewer 读取项目代码打印，验证改动是否生效。

## 前置条件

- `.scripts\project.env.bat` 已填好 `JLINK_BIN` / `JLINK_DEVICE` / `JLINK_IF`（默认 SWD）/ `JLINK_SPEED`（默认 4000）。参考[项目参数配置](02-project-config.md)。
- IAR 工程已经成功编译（`build_logs\` 里有最近的 `build_<ts>.log`，退出码 0）。
- J-Link 驱动和固件已就绪（JLink.exe 能识别到设备）。
- 项目源码里 `#include "app_rtt_log.h"`，把原先的 `printf` / 自定义日志改为 `RTT_LOG(...)` / `RTT_LOG_W(...)` / `RTT_LOG_E(...)` / `RTT_LOG_HEX(...)`。

## 一次性配置

### 1. 部署项目代码侧 RTT 头文件

`new_project.bat` 已经把模板拷贝到项目里（`<PROJECT_ROOT>\rtt\` + `<PROJECT_ROOT>\app_rtt_log.h`）。如果拷贝后改了模板，需要手动同步：

```powershell
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\app_rtt_log.h" <PROJECT_ROOT>\app_rtt_log.h
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\*"      <PROJECT_ROOT>\rtt\
```

不要放在 `<PROJECT_ROOT>\app\rtt\`：Windows 文件系统大小写不敏感，它会和官方源码目录 `app\Rtt\` 合并成同一个文件夹。

如果项目已经把官方 SEGGER RTT 编进镜像，`new_project.bat` 会跳过这一节（见下一节），此时不用再补 stub。

### 2. 决定是否走真实 RTT Viewer

仓库里 `rtt\segger_rtt_stub.{h,c}` 是 **占位实现**，只会把日志写进一个内部环形 buffer，**JLink RTT Viewer 看不到任何东西**。

要真正在 RTT Viewer 里看到日志，需要集成 SEGGER 官方 RTT（4 个文件：`SEGGER_RTT.c` / `SEGGER_RTT.h` / `SEGGER_RTT_Conf.h` / `SEGGER_RTT_printf.c`）。步骤：

1. 从 [SEGGER RTT 官方仓库](https://github.com/SEGGERMicro/RTT/releases) 下载最新 Release zip，或者从 J-Link 安装目录 `Samples\RTT\` 复制。
2. 把 4 个文件放进**参与编译的源码目录**，例如 `app\Rtt\`。**不要**放进 `rtt\` —— 那是被 gitignore 的生成物目录，默认不参与编译。
3. 在 `.ewp` 里登记 `.c` 文件（`<file><name>$PROJ_DIR$\..\app\Rtt\SEGGER_RTT.c</name></file>` 这种形式），并把该目录加进 Include Paths，让 `#include "SEGGER_RTT.h"` 能解析。
4. 重新编译。项目代码直接用官方 API（`SEGGER_RTT_printf(0, ...)`），不需要再改 `app_rtt_log.h`。

> **不要把官方源码和 stub 生成的 `rtt\` 并存。** `new_project.bat` 会先查 `app\*\SEGGER_RTT.h` 和 `rtt\SEGGER_RTT.h`，命中就跳过 stub sidecar（`rtt\` + `app_rtt_log.h` 都不生成），并打印 `[SKIP] Official SEGGER RTT already integrated`。确实需要 stub 时加 `--force-rtt-stub`。
>
> 历史事故：旧版 `new_project.bat` 无条件生成 `rtt\` stub，项目又按本文档把官方源码放进 `app\Rtt\`，最后同时留下 `rtt\`（重复、不参与编译、被 gitignore）和 `app\Rtt\`（官方、进镜像）两个目录。清理时删掉 `rtt\` 和无人引用的 `app_rtt_log.h`，只保留 `app\Rtt\`。

### 3. 切换 RTT 日志开关

`rtt_config.h` 里定义：

```c
#define RTT_LOG_ENABLE  1   /* 启用 RTT_LOG_* 宏；改为 0 整段编译丢弃 */
```

把它从模板拷过来后改名：

```powershell
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\rtt_config.h.example" <PROJECT_ROOT>\rtt\rtt_config.h
```

## 命令

在项目根目录下：

```powershell
.scripts\build.bat build         # 先编译
.scripts\flash.bat               # 烧录 + 复位运行
.scripts\flash.bat --verify      # 烧录 + JLink verify
.scripts\flash.bat --no-run      # 只下载并停在断点，给 RTT Viewer 留 attach 时间
.scripts\build.bat flash         # 等价于上面两步串联
```

`build.bat flash` 等价于：

```
build.bat build
  └─ 退出码 0 才继续
  └─ flash.bat
```

任何一个环节失败，链路退出码就是那一步的退出码；前一阶段的成功不会掩盖后一阶段的失败。

## 执行流程（flash.bat）

1. `lib\common.bat` 加载 `project.env.bat`，再次校验 `JLINK_BIN` / `JLINK_DEVICE`。
2. 推断烧录镜像路径，默认 `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>`，也可在 `project.env.bat` 用 `JLINK_FLASH_FILE` 覆盖（相对项目根）。
3. JLink.exe 调用形式：

   ```
   JLink.exe -device <JLINK_DEVICE> -if <JLINK_IF> -speed <JLINK_SPEED> ^
             -autoconnect 1 -CommanderScript "%TEMP%\agent_jlink_*.jlink" < nul
   ```

   commander 脚本里逐行写 `ExitOnError 1`、`connect`、`loadfile "<image>"`、可选 `r`、`exit`。
   **不写 `device` 命令** —— 那条命令在 Commander 里是交互用的，会打开选择对话框。
4. 会话由 `lib\jlink_run.ps1` 起：J-Link 的标准输入接一个空文件（任何提问都拿不到答案），
   并且带硬超时（`JLINK_TIMEOUT`，默认 300 秒）。万一弹出对话框、或者目标不再应答 SWD，
   脚本到点强制结束并说明原因，**不会挂死等鼠标点击**。
5. 全量 JLink 输出落到 `flash_logs\flash_<yyyyMMdd_HHmmss>.log`。
6. 判定结果看日志，不看退出码（`JLink.exe` 退出码恒为 0，失败也是 0）。`lib\jlink_result.ps1`
   负责判断：实际用的哪个芯片、下载有没有完成、verify 阶段跑没跑。

### 关于 `--verify`

**J-Link Commander 没有 `verify` 命令。** 读回比对是 `loadfile` 内部的一个阶段，下载统计里能看到：

```
J-Link: Flash download: Total: 21.241s (Prepare: 0.024s, Compare: 2.898s, Erase: 5.834s,
                                      Program: 11.029s, Verify: 1.441s, Restore: 0.013s)
O.K.
```

`Verify:` 那一段就是"烧完读回来跟镜像比"。所以 `--verify` 的含义是：
**要求 J-Link 的读回比对阶段确实跑了并且整段下载成功**；比对不通过返回退出码 2。

还有一种正常情况：片内内容已经和镜像一样，J-Link 比对后跳过下载：

```
J-Link: Flash download: Bank 0 @ 0x00000000: Skipped. Contents already match
O.K.
```

这时没有下载统计、也就没有 `Verify:` 字段，但 compare 阶段已经比对过、内容一致，**算校验通过**
（脚本打印 `Verify : target flash already matches the image`）。

> 旧版本脚本往 commander 脚本里多写了一行 `verify`，JLink 回一句 `Unknown command.`，脚本又去日志里
> 找 J-Flash 才有的 `Verification successful`，于是明明烧录成功却报 verify 失败。这条已经修掉。

### 关于芯片型号

`JLINK_DEVICE` 用的是 **J-Link Commander 里的 device 名**，不是 IAR 的 Options > Device 名。
两者常常不一样：本仓库示例芯片的 IAR 名是 `YTM32B1MD1`，J-Link 名是 `YTM32B1MD14G0MLHT`。

- 芯片用官方批量参数 `-device <JLINK_DEVICE>` 下发，commander 脚本里**不**写 `device` 命令，
  所以**全程不需要点选择框**。
- 填了 IAR 的名字（`YTM32B1MD1`）也能烧：J-Link 按前缀自己挑一个（挑哪个不由你决定），
  日志里会打出它实际选的型号，和配置不一致时多一行提示。想锁死就把精确名字写进配置。
- 名字拼错了，J-Link 会弹选择框（日志里有 `Please specify device` 或
  `No valid device has been selected`）→ 结果判为失败（退出码 3），**不烧**。
- **跑自动烧录前先关掉 J-Flash / RTT Viewer / 其它 J-Link 工具**。它们可能因为设备表刷新
  弹出自己的 "Device Selection" 对话框，把操作员拖进去点半天 —— 那不是本脚本的框。

查 J-Link 支持的 device 名：打开 `JLink.exe`，敲 `?` 看命令表；或手工跑一次
`.scripts\lib\jlink_device.ps1`（导出设备表并解析出精确名字，**不要**放进自动流程，
导表会刷新设备库并让别的 J-Link 工具弹框）。

## RTT Viewer 侧流程

1. 打开 SEGGER J-Link 配套的 `JLinkRTTViewer.exe`（路径在 `project.env.bat` 的 `JLINK_RTT_VIEWER`），
   手动填写芯片型号、接口和速度并连接（模板不再提供 rtt_viewer.bat 包装脚本）。
2. Connection: `SWD`、Speed `4000`、Device 与 `JLINK_DEVICE` 一致。
   **`JLINK_DEVICE` 必须是精确的 J-Link device 名**（例如 `YTM32B1MD14G0MLHT`）。
   填族名（`YTM32B1MD1`）的话 Viewer 认不出来，会弹 "Device Selection" 对话框卡在那儿等人点 ——
   实测过。填对了就静默连上，控制块是自动定位的（不需要 `--rttaddr`）。
3. 目标板要在跑，且镜像里带**官方** `SEGGER_RTT.{h,c}`（控制块在 RAM 里）。
   用仓库自带的 `segger_rtt_stub` 是看不到的 —— 它不实现 RTT 协议。
4. 立刻跑：

   ```powershell
   .scripts\flash.bat        # reset-and-run
   ```

   窗口里就会滚动看到日志。

实测（`p2532-hd`，官方 RTT + `SEGGER_RTT_Init()` + channel 0）：
JLinkRTTViewer 连接后终端 0 出现实时数据
（`FUEL_TAR_STEPS=0` / `POWER_STATE=2...` / `Can2_Tx_Log.mailbox_all_full_cnt` 计数持续增长），
状态栏显示 "RTT Viewer connected."。控制块地址可从 `.map` 的 `_SEGGER_RTT` 符号拿到
（该工程是 `0x1fff'bd68`），需要时用 Viewer 的 `--rttaddr` 直接指定。

### 把实板打印数据落成文件（RTT Logger）

RTT Viewer 只在窗口里显示；7.86b 的 Viewer 的 logging 是 **GUI 专属**
（`Terminal → Logging → Start Terminal Logging`），文件名只存在
`C:\Users\<user>\AppData\Roaming\SEGGER\JLinkRTTViewerSettings.ini` 的 `[Logging]` 段，
没有命令行开关，脚本没法自动开始 / 结束录制。

同一个 J-Link 软件包里还有 **`JLinkRTTLogger.exe`（RTT Logger）** —— 官方"RTT 落盘"的命令行工具：

```bat
JLinkRTTLogger.exe -Device YTM32B1MD14G0MLHT -If SWD -Speed 4000 -RTTChannel 0 <输出文件>
```

最后一个位置参数就是输出文件。`.scripts\rtt_logger.bat` 就是它的封装：

```powershell
.scripts\rtt_logger.bat                     # 录 15 秒 -> logs\rtt_<ts>.log
.scripts\rtt_logger.bat --duration 30
.scripts\rtt_logger.bat --channel 1
.scripts\rtt_logger.bat --out logs\my_run.log
.scripts\rtt_logger.bat --reset             # 挂载 → 复位 → 续录（开机段要完整就用这个）
.scripts\rtt_logger.bat --reset --reset-wait 20
```

**固件侧要做什么**：RTT 是流式的，调试器通过 SEGGER RTT 自带的上行缓冲把数据读走，
应用里**不要**再放一份日志环形缓冲（那是白占 RAM，而且复位即清、还丢早期数据）。

但**上电那一刻打印的东西必须装得进上行缓冲**。缓冲是个环形结构，
目标复位会清空它；一段"突发"（上电时一口气打印的那些行）是**按固件产生的速度写进去的**，
host 还没来得及抽走 —— 装不下的那部分**整段被丢掉**（`SEGGER_RTT_MODE_NO_BLOCK_SKIP` 下）。

```c
/* app/Config/SEGGER_RTT_Conf.h —— SEGGER 默认值，不要随手改大 */
#define BUFFER_SIZE_UP                 (1024)
#define SEGGER_RTT_MODE_DEFAULT        SEGGER_RTT_MODE_NO_BLOCK_SKIP
```

⇒ **正确的修法是减小上电突发，不是加大缓冲。**
把缓冲从 1 KB 调到 4 KB 只是把容器换大，**掩盖**了"上电打印太多"这个真问题；
真问题不解决，批次一多、突发一变大，迟早还是会撑爆。

判断有没有撑爆，看两个数：
- 上电突发实测占多少字节（`日志里第一段心跳之前的所有行`）；
- `BUFFER_SIZE_UP` 减去它还剩多少余量。

实测本工程：突发 **1017 B** / 缓冲 1024 B ⇒ **只剩 7 B 余量**，
上电后头几条心跳（9~10 B/条）直接塞不进去 → **被整段丢掉**。

`.scripts\rtt_logger.bat` 每次录制前会自动跑 `lib\rtt_conf_check.ps1` 报出工程里的实际配置，
logger 自己的 stdout 也会打印通道的实际大小（`Size:  1024 bytes`），两个对不上就说明配置被覆盖了。

判据（脚本自己看 Logger 的 stdout）：

| 现象 | 退出码 | 含义 |
|---|---|---|
| `Searching for RTT Control Block...OK.` + 文件非空 | 0 | 录到了 |
| 没有控制块 | 2 | 板子没跑 RTT 版本的固件 / 目标已停住 |
| 连上了但窗口内 0 字节 | 3 | 目标这段时间没打印 |
| 复位失败 | 5 | `--reset` 传了但复位没成功 |
| 没给 `JLINK_BIN` | 6 | `--reset` 传了但工程没配 `JLINK_BIN` |

注意：

- **目标复位会清空 RTT 上行缓冲**，复位前打印的内容等 logger 挂上来时已经没了 ⇒
  "先烧录再录日志"天然抓不到开机那段。要开机段就用 `--reset`：
  logger 先挂上，再用 J-Link 跑 `connect` / `r` / `g` / `exit` 复位并放行目标。
  这两个会话会**同时挂在同一个探针上**（实测可行），别把它理解成"一个探针只能一个客户端"。
- 但 **RTT Viewer / IAR 调试会话与 recorder 仍然互斥** —— 录制前先关掉。
- 录到的是**录制窗口内**的数据。

如果 RTT Viewer 显示 "No RTT block found"：

- `--no-run` 重新下载，让 CPU 停在复位后；先在 Viewer 里 attach，再手动在 IDE / JLinkExe 里 `g` 让它跑。
- 或者把 `RTT_LOG_ENABLE` 临时改成 0，发布版都是直接退化成空宏，避免渲染延迟。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 烧录成功；`--verify` 时校验也通过 |
| 1 | 烧录失败（看 flash log）|
| 2 | `--verify` 时校验没通过（读回比对不匹配，或日志里既没有 verify 阶段也没有"内容已一致"） |
| 3 | 配置缺失 / 镜像找不到 / `JLINK_DEVICE` 有歧义导致 JLink 弹选择框 / helper 缺失 |
| 4 | `JLINK_BIN` 路径不存在 |
| 99 | `lib\common.bat` 加载失败 |

## 常见问题

**Q: JLink 报 `Failed to read register` 或 DLL warning。**
A: `JLINK_SPEED` 默认 4000 kHz 对部分 MCU 太高。降到 1000 或 100 重试。

**Q: RTT Viewer 弹出 "J-Link V7.86b Device Selection" 对话框，要手动点。**
A: `JLINK_DEVICE` 填的是族名（`YTM32B1MD1`）而不是精确的 J-Link device 名。改成
`YTM32B1MD14G0MLHT` 之类的精确名就不会弹了。（`flash.bat` 那边族名能烧，Viewer 这边不行。）

**Q: 烧录成功但 RTT Viewer 一片空白。**
A: 当前项目里还是 `segger_rtt_stub` 占位实现，没接 SEGGER 官方 RTT。参考上文**一次性配置 / 2. 决定是否走真实 RTT Viewer**。

**Q: 明明烧成功了，`--verify` 却报退出码 2。**
A: 打开 `flash_logs\flash_*.log` 看 `J-Link: Flash download:` 那几行。`Verify: 1.441s` 说明读回比对
跑了；没有这一行说明 J-Link 没做比对（换版本或换命令试试）。另外 `--verify` 判的是 J-Link 自己的
读回比对，不是另起一次独立读回。

**Q: 跑烧录时弹出了 "J-Link V7.86b Device Selection" 对话框，要手动点。**
A: 那是**别的** J-Link 工具弹的（J-Flash / RTT Viewer / YT Config Tool）。它的工程里选的芯片
这个 J-Link 版本不认识，一旦设备表被刷新它就弹框。跑自动烧录前把这些工具关掉；
另外别在自动流程里导出设备表（`ExpDevList`），那正是触发刷新的动作。

**Q: 报 "J-Link did not finish within N s"（退出码 1）。**
A: J-Link 在超时内没结束。两种常见原因：弹了对话框（关掉其它 J-Link 工具），或者目标不再应答
SWD（板子跑起应用后调试口可能失效 —— 给板子复位/断电重启，或用 `--no-run` 让 CPU 停在断点）。

**Q: 报 "J-Link asked to select the chip interactively"（退出码 3）。**
A: `JLINK_DEVICE` 填的名字有歧义，J-Link 自己挑了一个默认型号。把 `project.env.bat` 里的
`JLINK_DEVICE` 改成精确的 J-Link device 名（`JLink.exe` 的 device 列表里能查到的那个）。

**Q: 烧到了别的芯片型号上。**
A: 日志开头 `Device "xxx" selected.` 那一行是 J-Link 实际用的型号。跟配置对不上就说明配置名是
别名，按上一条改成精确名字。

**Q: `build.bat flash` 总是先退出码 3，flash.bat 都没跑。**
A: build 本身失败（退出码会被 build.bat 透传）。先单独 `build.bat build` 看 `build_logs\` 最新日志。

**Q: 想烧不同的镜像（hex 而非 out）。**
A: `project.env.bat` 里加 `set "IAR_OUTPUT_EXT=.hex"`，或者显式 `set "JLINK_FLASH_FILE=FW\FLASH\Exe\your_image.hex"`。

## 安全原则

- 任何 `--verify` 通过或人工成功烧录后跑一次 `git status --short`，确认 RTT 模板切换/源代码改动是预期的。
- `project.env.bat` 已被 `new_project.bat` 注入 `.gitignore`，不要动它。
- 烧录成功但 RTT 没输出 = 99% 是还在用 `segger_rtt_stub`（占位实现，RTT Viewer 看不到）。按上文"决定是否走真实 RTT Viewer"把官方 4 个文件放进参与编译的目录（如 `app\Rtt\`）并登记进 `.ewp`，不要再改 `app_rtt_log.h`。

## 依赖文件清单与移植

`flash.bat` 是 `build.bat` 的姊妹脚本：相同的 helper、同样的 `project.env.bat`、四个新增字段。

### 复制位置与目标

| 仓库内源文件 | 目标项目中的部署路径 |
|---|---|
| `01_Build_Automation\flash_bat\flash.bat` | `.scripts\flash.bat` |
| `03_Helper_Libraries\common_bat\common.bat` | `.scripts\lib\common.bat` |
| `03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1` | `.scripts\lib\jlink_run.ps1` |
| `03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1` | `.scripts\lib\jlink_result.ps1` |
| `03_Helper_Libraries\jlink_device_ps1\jlink_device.ps1` | `.scripts\lib\jlink_device.ps1`（可选，手工核对型号用） |
| `01_Build_Automation\build_bat\build.bat` | `.scripts\build.bat`（flash 的镜像来源，先于 flash 跑） |
| `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` | `.scripts\project.env.bat`（含 JLINK_* 示例） |
| `05_Documentation\templates\app_rtt_log.h` | 项目根 `<PROJECT_ROOT>\app_rtt_log.h`（官方 RTT 已集成时不需要） |
| `05_Documentation\templates\rtt\*` | 项目根 `rtt\`（保留 stub；不要放 `app\rtt\`，会与 `app\Rtt\` 合并） |
| `05_Documentation\templates\rtt\rtt_config.h.example` | 项目根 `rtt\rtt_config.h`（重命名掉 .example 后缀） |

### 一次性移植命令

```bat
REM 1. 拷贝 flash.bat 入口
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\flash_bat\flash.bat" .scripts\flash.bat

REM 2. 拷贝 build.bat + lib\common.bat（同 build.bat 链路）
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat" .scripts\build.bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_run_ps1\jlink_run.ps1" .scripts\lib\jlink_run.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\jlink_result_ps1\jlink_result.ps1" .scripts\lib\jlink_result.ps1
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat

REM 3. 拷贝项目源码侧的 RTT 模板（官方 SEGGER RTT 已集成时可跳过整段）
mkdir rtt 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\app_rtt_log.h" app_rtt_log.h
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\*" rtt\
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\rtt_config.h.example" rtt\rtt_config.h

REM 4. 编辑 project.env.bat，加 JLINK_BIN / JLINK_DEVICE（其它字段已存在）
notepad .scripts\project.env.bat
```

### 移植后验证

```bat
test -f .scripts\flash.bat                                REM flash.bat 入口存在
test -f .scripts\lib\common.bat                           REM lib 帮助存在
test -f .scripts\lib\jlink_run.ps1                         REM J-Link 会话 runner 存在
test -f .scripts\lib\jlink_result.ps1                     REM 日志判定 helper 存在
findstr /C:"JLINK_BIN"   .scripts\project.env.bat         REM JLINK_BIN 已填
findstr /C:"JLINK_DEVICE" .scripts\project.env.bat        REM JLINK_DEVICE 已填
.scripts\build.bat build                                  REM 编译退出码 0
.scripts\flash.bat                                        REM 烧录退出码 0
dir flash_logs                                            REM 烧录日志存在
.scripts\flash.bat --verify                               REM 验证退出码 0；日志含 "Verify:" 且 loadfile 后是 "O.K."
```

外部工具：`JLink.exe`（路径在 `JLINK_BIN` 中）、`JLinkRTTViewer.exe`（人工观察）、PowerShell 5.1+（时间戳）。

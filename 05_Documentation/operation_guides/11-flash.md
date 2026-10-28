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

`new_project.bat` 已经把模板拷贝到项目里。如果拷贝后改了模板，需要手动同步：

```powershell
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\app_rtt_log.h" <PROJECT_ROOT>\app\app_rtt_log.h
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\*"      <PROJECT_ROOT>\app\rtt\
```

在 IAR 工程的 Include Paths 里加上 `<PROJECT_ROOT>\app`。

### 2. 决定是否走真实 RTT Viewer

仓库里 `rtt\segger_rtt_stub.{h,c}` 是 **占位实现**，只会把日志写进一个内部环形 buffer，**JLink RTT Viewer 看不到任何东西**。

要真正在 RTT Viewer 里看到日志，需要把 SEGGER 官方 RTT Release 里的 `SEGGER_RTT.h` 和 `SEGGER_RTT.c` 替换这两个文件。步骤：

1. 从 [SEGGER RTT 官方仓库](https://github.com/SEGGERMicro/RTT/releases) 下载最新 Release zip，或者从 J-Link 安装目录 `Samples\RTT\` 复制。
2. 把官方 `SEGGER_RTT.h` / `SEGGER_RTT.c` 放到项目的 `rtt\` 下，覆盖 `segger_rtt_stub.{h,c}`。
3. 重新编译。`app_rtt_log.h` 不需要改，因为它只用 `SEGGER_RTT_Init / _printf / _Write` 这几个 API。

### 3. 切换 RTT 日志开关

`rtt_config.h` 里定义：

```c
#define RTT_LOG_ENABLE  1   /* 启用 RTT_LOG_* 宏；改为 0 整段编译丢弃 */
```

把它从模板拷过来后改名：

```powershell
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\rtt_config.h.example" <PROJECT_ROOT>\app\rtt\rtt_config.h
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
             -autoconnect 1 -CommanderScript "%TEMP%\codex_jlink_*.jlink"
   ```

   commander 脚本里逐行写 `connect`、`loadfile "<image>"`、可选 `verify`、可选 `r`、`exit`，避免任何交互对话框。
4. 全量 JLink 输出落到 `flash_logs\flash_<yyyyMMdd_HHmmss>.log`。
5. `--verify` 时脚本额外检查日志里是否包含 `Verification successful`。JLink 退出码 0 但找不到该字符串时返回 2，提醒人工核查（某些 JLink 版本措辞有差异）。

## RTT Viewer 侧流程

1. 打开 SEGGER J-Link 配套的 `JLinkRTTViewer.exe`（路径在 `project.env.bat` 的 `JLINK_RTT_VIEWER`）。
   直接跑 `.scripts\rtt_viewer.bat` 就能把窗口拉起来，芯片型号、接口、速度会自动带进去。
2. Connection: `SWD`、Speed `4000`、Device 与 `JLINK_DEVICE` 一致。
3. 启动 Viewer 并按它的提示点 OK。Viewer 自动定位 RTT 控制块。
4. 立刻跑：

   ```powershell
   .scripts\flash.bat        # reset-and-run
   ```

   窗口里就会滚动看到日志。

如果 RTT Viewer 显示 "No RTT block found"：

- `--no-run` 重新下载，让 CPU 停在复位后；先在 Viewer 里 attach，再手动在 IDE / JLinkExe 里 `g` 让它跑。
- 或者把 `RTT_LOG_ENABLE` 临时改成 0，发布版都是直接退化成空宏，避免渲染延迟。

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 烧录成功；`--verify` 时校验也通过 |
| 1 | JLink.exe 返回非零（看 flash log）|
| 2 | `--verify` 但日志缺 `Verification successful`，需人工核查 |
| 3 | 配置缺失或镜像文件找不到 |
| 4 | `JLINK_BIN` 路径不存在 |
| 99 | `lib\common.bat` 加载失败 |

## 常见问题

**Q: JLink 报 `Failed to read register` 或 DLL warning。**
A: `JLINK_SPEED` 默认 4000 kHz 对部分 MCU 太高。降到 1000 或 100 重试。

**Q: 烧录成功但 RTT Viewer 一片空白。**
A: 当前项目里还是 `segger_rtt_stub` 占位实现，没接 SEGGER 官方 RTT。参考上文**一次性配置 / 2. 决定是否走真实 RTT Viewer**。

**Q: `findstr /C:"Verification successful"` 在新版本 JLink 里找不到。**
A: flash.bat 会把这种情况当退出码 2 处理。打开 `flash_logs\flash_*.log`，人工看结尾。如果其实是成功了，更新一下 `flash.bat` 的查找串，或者不要加 `--verify`。

**Q: `build.bat flash` 总是先退出码 3，flash.bat 都没跑。**
A: build 本身失败（退出码会被 build.bat 透传）。先单独 `build.bat build` 看 `build_logs\` 最新日志。

**Q: 想烧不同的镜像（hex 而非 out）。**
A: `project.env.bat` 里加 `set "IAR_OUTPUT_EXT=.hex"`，或者显式 `set "JLINK_FLASH_FILE=FW\FLASH\Exe\your_image.hex"`。

## 安全原则

- 任何 `--verify` 通过或人工成功烧录后跑一次 `git status --short`，确认 RTT 模板切换/源代码改动是预期的。
- `project.env.bat` 已被 `new_project.bat` 注入 `.gitignore`，不要动它。
- 烧录成功但 RTT 没输出 = 99% 是 SEGGER stub 没替换，不要再改 `app_rtt_log.h`，按上文流程替换 `rtt\segger_rtt_stub.{h,c}`。

## 依赖文件清单与移植

`flash.bat` 是 `build.bat` 的姊妹脚本：相同的 helper、同样的 `project.env.bat`、四个新增字段。

### 复制位置与目标

| 仓库内源文件 | 目标项目中的部署路径 |
|---|---|
| `01_Build_Automation\flash_bat\flash.bat` | `.scripts\flash.bat` |
| `03_Helper_Libraries\common_bat\common.bat` | `.scripts\lib\common.bat` |
| `01_Build_Automation\build_bat\build.bat` | `.scripts\build.bat`（flash 的镜像来源，先于 flash 跑） |
| `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` | `.scripts\project.env.bat`（含 JLINK_* 示例） |
| `05_Documentation\templates\app_rtt_log.h` | 项目内任意源目录（如 `<PROJECT_ROOT>\app\app_rtt_log.h`） |
| `05_Documentation\templates\rtt\*` | 项目内 `rtt\`（保留 stub） |
| `05_Documentation\templates\rtt\rtt_config.h.example` | 项目内 `rtt\rtt_config.h`（重命名掉 .example 后缀） |

### 一次性移植命令

```bat
REM 1. 拷贝 flash.bat 入口
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\flash_bat\flash.bat" .scripts\flash.bat

REM 2. 拷贝 build.bat + lib\common.bat（同 build.bat 链路）
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat" .scripts\build.bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat

REM 3. 拷贝项目源码侧的 RTT 模板（按实际工程布局调整目标目录）
mkdir app\rtt 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\app_rtt_log.h" app\app_rtt_log.h
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\*" app\rtt\
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\templates\rtt\rtt_config.h.example" app\rtt\rtt_config.h

REM 4. 编辑 project.env.bat，加 JLINK_BIN / JLINK_DEVICE（其它字段已存在）
notepad .scripts\project.env.bat
```

### 移植后验证

```bat
test -f .scripts\flash.bat                                REM flash.bat 入口存在
test -f .scripts\lib\common.bat                           REM lib 帮助存在
findstr /C:"JLINK_BIN"   .scripts\project.env.bat         REM JLINK_BIN 已填
findstr /C:"JLINK_DEVICE" .scripts\project.env.bat        REM JLINK_DEVICE 已填
.scripts\build.bat build                                  REM 编译退出码 0
.scripts\flash.bat                                        REM 烧录退出码 0
dir flash_logs                                            REM 烧录日志存在
.scripts\flash.bat --verify                               REM 验证退出码 0；日志含 "Verification successful"
```

外部工具：`JLink.exe`（路径在 `JLINK_BIN` 中）、`JLinkRTTViewer.exe`（人工观察）、PowerShell 5.1+（时间戳）。

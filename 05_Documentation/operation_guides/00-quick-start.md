# 新项目快速指引（5 分钟速通）

> 目标：在一个**全新的 IAR 项目**上，把这套自动化脚本装好并跑通第一次编译。
> 只想知道"敲哪几条命令" → 直接看 [第 1 节](#1-5-分钟速通)。
> 每条命令的详细参数在 [第 6 节](#6-日常命令速查) 和各篇分册指南里。

---

## 1. 5 分钟速通

### 第 1 步 —— 装脚本（1 分钟）

在**目标项目根目录**（放源码和 `.ewp` 的那一层）打开 PowerShell：

```powershell
cd "D:\working_file\WorkSpace\Project\<厂商>\<项目名>"
& "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\new_project_bat\new_project.bat" --list-profiles
& "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\new_project_bat\new_project.bat" --profile iar-jlink,update
```

**没有默认脚本部署**：不传 `--profile` 时不会拷贝任何脚本，只会准备 `.scripts\project.env.bat` / `agents.imports.txt` / `AGENTS.md` / `.gitignore` / 可选 RTT sidecar。profile 列表定义在 `script_manifest.json`，详见 `05_Documentation\operation_guides\01-new-project.md`。

看到这几行就成了：

```
[OK] Created .scripts\project.env.bat
[DONE] Bootstrap completed.
```

脚本已经帮你做完这些事：

- 建好 `.scripts\`，按 `--profile` 选中的脚本及其 `requires` 依赖闭包拷进去（`iar-jlink,update` = 编译/烧录/RTT 栈 + 同步包装；报告套件要另加 `reports`）
- 从示例生成 `.scripts\project.env.bat`
- 生成项目根 `AGENTS.md`（含"选脚本顺序 / 规则优先级 / 硬约束"三节）
- 往 `.gitignore` 里加好 `build_logs/`、`flash_logs/`、`logs/`、`rtt/`、`app_rtt_log.h` 等运行产物条目，
  并把 `.scripts\` 设成**只入库两个共享清单**（`agents.imports.txt` + `scripts.manifest`），脚本副本本身不入库
- **自动探测项目身份**：扫 `Exe\*.hex` 和 `project.yct`，把 `PROJECT_NAME` / `BOARD_NAME` / `IAR_PROJECT_FILE` / `IAR_PROJECT_SUBPATH` / `MCU_FAMILY` 填好

### 第 2 步 —— 填剩下的配置（2 分钟）

打开 `.scripts\project.env.bat`，只改这几行（其余 bootstrap 已经填好了）：

```bat
set "IAR_BIN=D:\IAR_AND_JLINK\IAR_IDE\common\bin\iarbuild.exe"
set "JLINK_BIN=D:\IAR_AND_JLINK\JLink\JLink.exe"
set "JLINK_JFLASH=D:\IAR_AND_JLINK\JLink\JFlash.exe"
set "JLINK_RTT_VIEWER=D:\IAR_AND_JLINK\JLink\JLinkRTTViewer.exe"
set "JLINK_RTT_LOGGER=D:\IAR_AND_JLINK\JLink\JLinkRTTLogger.exe"
set "JLINK_DEVICE=<J-Link Commander 里的 device 名，例如 YTM32B1MD14G0MLHT>"
set "JLINK_IF=SWD"
set "JLINK_SPEED=4000"
set "IAR_CONFIG=<IAR 里的 Configuration 名，大小写敏感>"
```

> `JLINK_BIN` 必须是 **J-Link Commander**（`JLink.exe`），不能填 `JFlash.exe`。
> `flash.bat` 用 `-CommanderScript` 驱动它，J-Flash 是另一个程序，填错直接烧录失败。

### 第 3 步 —— 填 `project.env.bat` 里的 `AGENTS_*` 字段（2 分钟）

项目根的 `AGENTS.md` **是自动生成的**，不用手写。生成器把三处信息合起来：

- 人工确认的部分 → 全在 `.scripts\project.env.bat` 的 `AGENTS_*` 字段
- 编译器相关的部分 → 从 IAR 工程文件 `.ewp` 直接读（Defined Symbols、包含路径、链接脚本、版本）
- 项目代码相关的部分 → 由模型用 `codebase-onboarding` 技能读代码后填

你要做的只有两件事：

**① 填 `AGENTS_*` 字段**（留空会留"待补充"占位，不会瞎猜）：

| 字段 | 填什么 |
|---|---|
| `AGENTS_PROJECT_TYPE` | 一句话项目描述 |
| `AGENTS_CODE_STANDARD` | 团队代码标准，例如 `MISRA-C 2012 + C99` |
| `AGENTS_IMPORTS` | 要内联进 AGENTS.md 的文档，分号分隔。例如 `C:\Users\25237\.codex\AGENTS.md` |
| `AGENTS_REVIEW_AREAS` | 必须 senior review 的模块（不填用默认清单） |
| `AGENTS_NOTES` | 自由备注 |

每个字段的完整说明和可选项清单见
[AGENTS.md 字段填写说明](../fill_in_checklist/AGENTS_FIELDS.md)。

> `project.env.bat` 要保持 **ASCII** —— LF 行尾 + `set` 值里有中文会让 cmd 解析错乱（PITFALLS 17）。
> 中文选项在 `.md` 文档里，env 里写英文/拼音写法。

**② 跑一次 `--agent`**，让模型补齐代码分析段：

```powershell
.\.scripts\generate_agents.bat --agent
```

它会先把 AGENTS.md 按配置重新生成一遍，再把 `agents_fill_prompt.md` 交给 `codex exec`，
提示词里指定了用 `codebase-onboarding` 技能，只填 `<!-- FILL:MODEL -->` 标注的三段
（代码风格、架构与数据流、测试与验证），其它内容一个字不动。

### 第 4 步 —— 跑通第一次编译（1 分钟）

```powershell
.\.scripts\build.bat build
```

成功标志：`[OK]  Build succeeded.`，同时 `build_logs\build_<时间戳>.log` 里出现 `Total number of errors: 0`。

编译失败想让 Codex 试修：

```powershell
.\.scripts\fix_build.bat 1
```

（参数是最大重试轮数。**改完一定看 `git diff`** —— 它会改源码。）

### 第 5 步 —— 烧录 + 看日志

```powershell
.\.scripts\build.bat flash          REM 编译 + 烧录 + 复位运行
.\.scripts\flash.bat --verify       REM 只烧当前镜像并校验
.\.scripts\rtt_logger.bat           REM 把实时输出录成 logs\rtt_<ts>.log
```

烧录完探针就被占用了，RTT Viewer 连不上。要看输出就：**先烧录（带复位运行），再开 Viewer**；或者烧录时加 `--no-run`，先不占探针。

要**归档**测试数据用 `rtt_logger.bat`（官方 `JLinkRTTLogger.exe`）：RTT Viewer 的 logging 是 GUI 专属的，
没法脚本化，Logger 才有命令行。固件侧不需要为此加任何缓存。

---

## 2. 装完之后项目长什么样

```
<项目根>\
|-- .scripts\              脚本栈（由 --profile 决定装哪些）
|   |-- build.bat          编译                       [iar-build]
|   |-- flash.bat          烧录                       [jlink-flash]
|   |-- rtt_logger.bat     把 RTT 输出录成文件        [rtt-logger]
|   |-- fix_build.bat      编译失败让 agent 修        [fix-build]
|   |-- auto_build_watcher.ps1  保存即自动编译         [watcher]
|   |-- generate_agents.bat 重新生成 AGENTS.md        [generate-agents]
|   |-- update.bat         从模板同步脚本             [update]
|   |-- scripts.manifest   本项目装了哪些 profile / 脚本（同步依据）
|   |-- lib\common.bat     配置加载器
|   |-- lib\rtt_logger.ps1 RTT Logger 后端
|   `-- project.env.bat    本机配置（gitignore，不提交）
|-- AGENTS.md              项目说明书（生成物，含选脚本与守规则条款）
|-- build_logs\            编译日志（gitignore）
|-- flash_logs\            烧录日志（gitignore）
|-- app_rtt_log.h          RTT 宏封装（gitignore）
`-- rtt\                   RTT 实现（gitignore）
```

> 报告脚本（`daily_report.bat` / `weekly_report.*` / `monthly_report.*`）和 `lib\jlink_device.ps1` 不在默认部署里，需要时加 `--profile reports` 或 `jlink-diag`。
>
> 上面的 `[xxx]` 是**提供该脚本的 profile 名**。`new_project.bat --profile iar-jlink,update` 只装
> `build` / `flash` / `rtt_logger` / `update` 及其依赖；`fix_build.bat`、`auto_build_watcher.ps1`、
> `generate_agents.bat` 需要另外加 `--profile fix-build` / `watcher` / `generate-agents`。
> 装完先 `dir .scripts` 看实际有什么，再对照项目根 `AGENTS.md` 的 §10 / §11 使用。

---

## 3. 必须手填的东西（对照表）

bootstrap 能自动填的和不能自动填的，分清楚能省很多时间。

| 字段 / 位置 | 谁来填 | 备注 |
|---|---|---|
| `PROJECT_NAME` / `BOARD_NAME` | **自动** | 来自 `Exe\*.hex` 文件名 |
| `IAR_PROJECT_FILE` | **自动** | hex 名 + `.ewp` |
| `IAR_PROJECT_SUBPATH` | **自动** | `.ewp` 所在目录 |
| `MCU_FAMILY` | **自动** | 来自 `project.yct` 的 `project.family` |
| `IAR_BIN` | 手填 | `iarbuild.exe` 全路径 |
| `IAR_CONFIG` | 手填 | 大小写敏感 |
| `JLINK_BIN` | 手填 | J-Link **Commander** |
| `JLINK_JFLASH` | 手填 | J-Flash GUI，脚本不调用 |
| `JLINK_RTT_VIEWER` | 手填 | （可选）手工打开 JLinkRTTViewer 的路径 |
| `JLINK_RTT_LOGGER` | 手填 | RTT 输出落盘（`rtt_logger.bat` 用） |
| `JLINK_DEVICE` | 手填 | J-Link Commander 里的 device 名（**不是** IAR 的 Options > Device 名） |
| `JLINK_IF` / `JLINK_SPEED` | 确认 | 默认 SWD / 4000 |
| `JLINK_FLASH_FILE` | 一般不用 | 留空则自动从 `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME>.out` 找 |
| `AGENTS.md` 的 `[FILL:]` | 手填 | 见第 3 步 |
| `AGENTS_*`（env 里 7 个字段） | **手填** | AGENTS.md 生成器的输入，见第 3 步 |
| `KEEP_LOGS` | 一般留空 | 每个日志目录保留几个文件，默认 5（`0` = 全留） |

**自动探测没生效怎么办**：控制台会打 `[WARN] No *.hex found under any Exe\ directory` 或 `[WARN] No 'family' field found in project.yct`。前者说明镜像不在叫 `Exe` 的目录里（可能是 `Output\` / `Bin\`），后者说明项目没有 `project.yct`。这时候手动填就行。

**每次 bootstrap 都会重刷那 5 个自动字段**。手动改过想保留，加 `--no-sync-env`：

```powershell
& "...\new_project.bat" --no-sync-env
```

---

## 4. 新项目最容易踩的 5 个坑

### ① 自动编译 watcher 不监听你的全部源码目录

`auto_build_watcher.ps1` 写死了监听 `app`、`board`、`platform`、`middleware`、`rtos`。
如果你的项目用别的目录名（比如 `Mcal`、`SafLib`、`Drivers`），**改 `Mcal` 里的代码不会触发自动编译**。

改法：编辑 `.scripts\auto_build_watcher.ps1` 的 `$watchedDirs` 数组，加上你的目录名。

### ② `.scripts\update.bat` 找不到模板仓

它会从脚本自身所在目录**逐级向上**查找包含 `scripts\*\02_Template_Management\update_scripts_bat\update_scripts.bat` 的祖先目录。
仓库不在 `<工作区>\scripts\` 下时才会报 `[ERROR] Could not locate the template folder automatically.`。

改法：设置环境变量 `TEMPLATE_DIR` 指向模板仓的 `02_Template_Management\update_scripts_bat` 目录：

```bat
set "TEMPLATE_DIR=D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\update_scripts_bat"
```

### ③ RTT Viewer 窗口一直是空的

因为项目里默认放的是仓库自带的 `segger_rtt_stub` —— 它只往进程内的 ring buffer 写，**不实现 SEGGER RTT 协议**，
镜像能烧成功、Viewer 就是没有内容。

改法：集成官方 SEGGER RTT。**不是**把文件拷进 `rtt\` 就完事 —— `rtt\` 是生成物目录，默认不参与编译。四步：

1. 拿到官方 4 个文件：`SEGGER_RTT.c`、`SEGGER_RTT.h`、`SEGGER_RTT_Conf.h`、`SEGGER_RTT_printf.c`
   （J-Link 安装目录的 `Samples\RTT`，或 SEGGER 官方下载页）。
2. 放进**参与编译的源码目录**，例如 `app\Main\`。
3. 在 IAR 工程文件（`.ewp`）里登记 `<file>` 条目。
4. 把该目录加进 include path（IAR：Options → C/C++ Compiler → Preprocessor → Additional include directories）。

然后代码里直接用官方 API：

```c
#include "SEGGER_RTT.h"
SEGGER_RTT_printf(0, "hello %d\r\n", value);   /* 必须 channel 0 */
```

**别让 stub 和官方实现同时参与编译** —— 两边都定义 `SEGGER_RTT_Init` / `SEGGER_RTT_printf`，链接期会报重复符号。

完整的验证断言见 [`_tracking/PITFALLS.md` entry 13](../../_tracking/PITFALLS.md)；烧录侧的步骤见 [烧录与 RTT 观察](11-flash.md)。

### ④ `rtt\` 和 `app_rtt_log.h` 被 gitignore 了

只有 stub sidecar **真的生成了**，bootstrap 才会把 `/rtt/` 和 `/app_rtt_log.h` 加进 `.gitignore`；两条都用 `/` 锚定仓库根，不会误伤 `app\Rtt\`。

项目已经集成官方 SEGGER RTT 时，`new_project.bat` 不会生成这两个路径、也不写这两条规则。要把官方实现提交进仓库，就放进参与编译的目录（如 `app\Rtt\`），不要往 `rtt\` 里塞。

### ⑤ J-Link 探针一次只能服务一个客户端

IAR 调试器、`flash.bat`、RTT Viewer 三者互斥。同时开两个的表现是第二个连不上或者读到垃圾数据。

常规顺序：**build → flash（含复位运行）→ 关掉占用者 → 开 RTT Viewer**。

---

## 5. 日常命令速查

全部在**项目根目录**执行。

| 目的 | 命令 | 成功标志 |
|---|---|---|
| 编译 | `.\.scripts\build.bat build` | `[OK]  Build succeeded.` |
| 清理 | `.\.scripts\build.bat clean` | - |
| 重新编译 | `.\.scripts\build.bat rebuild` | `[OK]  Build succeeded.` |
| 增量编译 | `.\.scripts\build.bat make` | - |
| 编译 + 烧录 | `.\.scripts\build.bat flash` | `[OK] Flash succeeded.` |
| 只烧当前镜像 | `.\.scripts\flash.bat` | `[OK] Flash succeeded.` |
| 烧录 + 校验 | `.\.scripts\flash.bat --verify` | `[OK] Verify passed.` |
| 烧录但不复位 | `.\.scripts\flash.bat --no-run` | `[OK] Flash succeeded.` |
| Codex 修编译错 | `.\.scripts\fix_build.bat 1` | `[OK] Build passed after N attempt(s).` |
| 录 RTT 输出到文件 | `.\.scripts\rtt_logger.bat --duration 30` | `[OK] RTT capture finished.` |
| 生成今日日报 | `.\.scripts\daily_report.bat` | `[OK] Created ...\reports\daily\<日期>.md` |
| 追加一条日报 | `.\.scripts\daily_report.bat --append "改完了 CAN 唤醒"` | `[OK] Appended to ...` |
| 重写今日日报 | `.\.scripts\daily_report.bat --regen` | `[OK] Created ...` |
| 生成周报 | `.\.scripts\weekly_report.bat` | 产出 `.scripts\reports\weekly\weekly_<区间标记>.md` |
| 生成月报 | `.\.scripts\monthly_report.bat 2026-07` | 产出 `.scripts\reports\monthly\monthly_2026-07.md` |
| 周报/月报不带 Codex | 加 `--no-agent` | 产出手工模板 |
| 保存即自动编译 | `.\.scripts\auto_build_watcher.ps1` | `Watching for file changes...` |
| 从模板同步脚本 | `.\.scripts\update.bat` | 先问 `Apply these changes? (y/N)` |
| 同步并跳过备份 | `.\.scripts\update.bat --apply --no-backup` | `[DONE] Scripts updated.` |

> 表里带"（可选 profile）"的命令，项目里没有对应脚本就是没装那个 profile —— 按第 1 步的
> `--profile` 补装即可，不要手写替代脚本。

退出码约定（各脚本一致）：`0` 成功，`3` 配置/路径错，`4` 外部工具找不到，`99` 配置加载器失败。`fix_build.bat` 另有 `1` = 重试耗尽、`2` = 找不到 `codex`。

---

## 6. 遇到问题看哪篇

| 场景 | 去看 |
|---|---|
| 装不上 / 装到一半报错 | [新项目初始化](01-new-project.md) |
| 配置项不知道填什么 | [项目参数配置](02-project-config.md) |
| 编译相关 | [IAR 自动编译](03-build.md) |
| 想让 Codex 修编译错误 | [Codex 自动修复](04-fix-build.md) |
| 报告怎么生成 | [日报](05-daily-report.md) / [周报](06-weekly-report.md) / [月报](07-monthly-report.md) |
| 模板更新、回滚 | [更新与回滚](08-update-scripts.md) |
| 保存代码自动编译 | [自动编译 watcher](09-auto-build-watcher.md) |
| 烧录、校验、看 RTT | [烧录与 RTT 观察](11-flash.md) |
| 让 Codex 接管整条流程 | [自驱工作流](12-self-driven-flow.md) |
| 脚本报了看不懂的错 | [`_tracking/PITFALLS.md`](../../_tracking/PITFALLS.md) |

---

## 7. 自检清单

装完挨个过一遍，全绿就能正常用了：

- [ ] `.scripts\project.env.bat` 存在，且 `git status` 里看不到它（被 `/.scripts/*` 忽略）
- [ ] `git ls-files .scripts` 只输出 `agents.imports.txt` 和 `scripts.manifest`，没有 `.bat` / `lib\`
- [ ] `.scripts\build.bat build` 返回 0，`build_logs\` 里有对应日志
- [ ] `project.env.bat` 里 `IAR_WARN_BASELINE` / `IAR_ERROR_BASELINE` 填的是改动前的计数
      （第一次接入时先在干净树上编译一次，把打印出来的 warning / error 数填进去）
- [ ] `project.env.bat` 里 `IAR_PROJECT_FILE` 指向你真实的 `.ewp`（不是示例项目的）
- [ ] `project.env.bat` 里 `JLINK_DEVICE` 是 J-Link 的精确 device 名（烧录输出里 "Device ... selected" 那一行会和它对上）
- [ ] `.scripts\flash.bat --verify` 返回 0（**这一步需要接板子**）
- [ ] 项目根 `AGENTS.md` 是生成出来的（带 `AGENTS-GENERATED-BY` 标记）
- [ ] `AGENTS.md` 里没有 `<!-- FILL:MODEL -->` 残留（跑过一次 `--agent`）
- [ ] `.scripts\update.bat` 能定位到模板仓（默认自动向上查找；必要时设 `TEMPLATE_DIR`）
- [ ] `.scripts\auto_build_watcher.ps1` 的 `$watchedDirs` 覆盖了你所有的源码目录

---

## 依赖文件清单与移植

本指引覆盖的是**按 profile 选择性部署**（`new_project.bat --profile ...`，部署结果记录在 `.scripts\scripts.manifest`）。所有脚本都在仓库里，运行时只依赖目标项目的 `.scripts\`。

### 复制位置与目标

| 仓库内源文件 | 目标项目中的部署路径 |
|---|---|
| `02_Template_Management\new_project_bat\new_project.bat` | 不部署（留在模板侧，从项目根运行） |
| `01_Build_Automation\build_bat\build.bat` | `.scripts\build.bat` |
| `01_Build_Automation\fix_build_bat\fix_build.bat` | `.scripts\fix_build.bat` |
| `01_Build_Automation\flash_bat\flash.bat` | `.scripts\flash.bat` |
| `01_Build_Automation\rtt_logger_bat\rtt_logger.bat` | `.scripts\rtt_logger.bat` |
| `03_Helper_Libraries\rtt_logger_ps1\rtt_logger.ps1` | `.scripts\lib\rtt_logger.ps1` |
| `03_Helper_Libraries\common_bat\common.bat` | `.scripts\lib\common.bat` |
| `03_Helper_Libraries\detect_project_ps1\detect_project.ps1` | 不部署（bootstrap 时从模板侧调用） |
| `02_Template_Management\daily_report_bat\daily_report.bat` | `.scripts\daily_report.bat` |
| `02_Template_Management\weekly_report_bat\weekly_report.bat` | `.scripts\weekly_report.bat` |
| `02_Template_Management\weekly_report_bat\weekly_report.ps1` | `.scripts\weekly_report.ps1` |
| `02_Template_Management\monthly_report_bat\monthly_report.bat` | `.scripts\monthly_report.bat` |
| `02_Template_Management\monthly_report_bat\monthly_report.ps1` | `.scripts\monthly_report.ps1` |
| `04_File_Watcher\auto_build_watcher_ps1\auto_build_watcher.ps1` | `.scripts\auto_build_watcher.ps1` |
| `02_Template_Management\update_bat\update.bat` | `.scripts\update.bat` |
| `06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat` | `.scripts\project.env.bat`（若不存在则拷贝） |
| `02_Template_Management\generate_agents_bat\generate_agents.bat` | `.scripts\generate_agents.bat` |
| `02_Template_Management\generate_agents_bat\generate_agents.ps1` | `.scripts\generate_agents.ps1` |
| `02_Template_Management\generate_agents_bat\agents_template.md` | `.scripts\agents_template.md` |
| `02_Template_Management\generate_agents_bat\agents_fill_prompt.md` | `.scripts\agents_fill_prompt.md` |
| `05_Documentation\templates\app_rtt_log.h` | 项目根目录 `app_rtt_log.h` |
| `05_Documentation\templates\rtt\*` | 项目根目录 `rtt\` |

### 一次性移植到新的模板位置

```powershell
Copy-Item -Path "D:\working_file\WorkSpace\scripts\Automated_Script_Summary" `
          -Destination "<NEW_TEMPLATE_DIR>\" -Recurse -Force
```

### 移植后验证

```powershell
# 1. 模板文件齐全
test-path "<NEW_TEMPLATE_DIR>\02_Template_Management\new_project_bat\new_project.bat"
test-path "<NEW_TEMPLATE_DIR>\03_Helper_Libraries\detect_project_ps1\detect_project.ps1"
test-path "<NEW_TEMPLATE_DIR>\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat"

# 2. 在干净目录跑一次 bootstrap（按需选择 profile）
cd C:\bootstrap-smoke
& "<NEW_TEMPLATE_DIR>\02_Template_Management\new_project_bat\new_project.bat" --profile iar-jlink,update
# 期望输出以 [DONE] Bootstrap completed. 结尾

# 3. 选中的脚本与 scripts.manifest 就位
dir .scripts

# 4. gitignore 规则齐了（.scripts 只放行两个共享清单）
type .gitignore | findstr /C:"/.scripts/*"
type .gitignore | findstr /C:"!/.scripts/agents.imports.txt"
type .gitignore | findstr /C:"!/.scripts/scripts.manifest"

# 5. 只有清单入库，脚本副本没有入库
git ls-files .scripts
```

> 只想要**单个**脚本？每篇分册指南末尾都有该脚本自己的「依赖文件清单与移植」段，不必克隆整个仓库。

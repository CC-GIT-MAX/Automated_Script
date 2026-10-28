# CHANGELOG.md -- 仓库变更历史

> 最新条目在前。每条 entry 是带日期的 summary，下面用 bullet 列出改了什么、为什么。

## 2026-10-27 -- new_project.bat: 未转义括号导致 bootstrap 中途 parse 失败

**Context**: 在真实项目 `p2532_FUSA` 上首次跑 `new_project.bat`，脚本输出 `. was unexpected at this time.` 并以 255 退出。前面已经拷完 `.scripts\`、建好 `project.env.bat` 和 `AGENTS.md`，但 RTT sidecar 拷贝、`.gitignore` 更新、结尾的 `[DONE]` 全部没执行 —— 属于"看起来成功、其实只做了一半"的最坏形态。

**What changed**:

- `02_Template_Management/new_project_bat/new_project.bat` 的 RTT sidecar 块里，`echo [OK] Refreshed RTT stub + API header (rtt_config.h was preserved).` 改成 `^(rtt_config.h was preserved^)`。cmd 在解析括号块时把未转义的 `(` / `)` 当成块结构符号，`(` 与 `)` 之间的文字被拿去当命令解析，剩下的 `.` 成了孤立 token。已用最小复现脚本确认：转义写法通过，未转义写法报同样的错。
- `_tracking/PITFALLS.md` 加了 entry `14. 括号块里 echo 的正文含未转义括号`，含 root cause、两种修法（`^(` 转义 / 整段加双引号）、以及"必须以 `[DONE]` 结尾 + 退出码 0 作为完成判据"的验证步骤。
- `02_Template_Management/new_project_bat/AGENTS.md` 的「已知问题」加了对应 prevention 规则。
- `_tracking/TODO.md` 里已有的 P1 lint 任务（"给批处理脚本加 PITFALLS 自动化检查"）补上了"括号块内未转义括号"这一检测项。

**验证**: 在临时空目录里完整跑 `new_project.bat`，输出以 `[DONE] Bootstrap completed.` 结尾、退出码 0、`.gitignore` 5 条规则齐全；再在 `p2532_FUSA` 上重跑一次，同样跑完。

## 2026-10-27 -- new_project.bat: 项目身份自动探测 + RTT sidecar 进 .gitignore

**Context**: 在真实项目 `p2532_FUSA` 上跑完 bootstrap 后，`project.env.bat` 里仍然是 YTM32B1MD1 FlexCAN 示例的占位值（`PROJECT_NAME=Flexcan_Wakeup_Demo`、`IAR_PROJECT_FILE=Flexcan_Wakeup_Demo.ewp`），直接 `build.bat` 会报"IAR project file not found"。手工填容易填错，也没法批量套用到新项目。同时 `rtt\` + `app_rtt_log.h` 是从模板拷出来的生成物，不该进版本库。

**What changed**:

- 新增 `03_Helper_Libraries/detect_project_ps1/detect_project.ps1`：扫描项目树推导 5 个派生字段 —— `PROJECT_NAME` / `BOARD_NAME` 来自 `Exe\*.hex` 的文件名，`IAR_PROJECT_FILE` 是它加 `.ewp`，`IAR_PROJECT_SUBPATH` 是命中的 `.ewp` 相对项目根的目录，`MCU_FAMILY` 来自 `project.yct` 的 `project.family`。多个 hex 时优先选能与项目里 `.ewp` 同名的那个，并把全部候选打到 stdout。
- `02_Template_Management/new_project_bat/new_project.bat`：加参数解析（新增 `--no-sync-env`）；`project.env.bat` 准备好之后调用 helper；`.gitignore` 增加 `rtt/` 和 `app_rtt_log.h`。
- 回写 `project.env.bat` 用 ISO-8859-1 做 Latin-1 一一对应的字节替换 —— 用户加的中文注释不会被重新编码（GBK 也不会被当成 UTF-8 读坏）。只有那 5 个派生字段会被改，其余字段一个字节不动。
- 新增 `03_Helper_Libraries/detect_project_ps1/AGENTS.md`；更新 `02_Template_Management/new_project_bat/AGENTS.md`、`MANIFEST.md`、`05_Documentation/operation_guides/01-new-project.md`、`02-project-config.md`。

**验证**: `p2532_FUSA` 上 bootstrap 后，`project.env.bat` 自动变成 `PROJECT_NAME=p2532_FUSA` / `IAR_PROJECT_FILE=p2532_FUSA.ewp` / `IAR_PROJECT_SUBPATH=EWARM` / `MCU_FAMILY=YTM32B1MD1`；`.scripts\build.bat build` 随后真实跑通 IAR 编译（0 error / 2 warning，exit 0）。空目录 bootstrap 走 `[WARN]` 分支且不动 env 文件，exit 0。回写前后逐字节 diff 确认只改了 3 行。

## 2026-10-27 -- J-Link 三个程序的路径分开配置 + 新增 rtt_viewer.bat

**Context**: `project.env.bat` 里只有一个 `JLINK_BIN`，注释写着"JLink.exe 的路径"，但实际值指向一个不存在的 `D:\IAR_AND_JLINK\JLink_V812\JLink.exe`。用户实际用的是同目录下的 `JFlash.exe`（GUI 烧录）和 `JLinkRTTViewer.exe`（RTT 窗口），这三个是**三个不同的程序**，塞在一个字段里迟早出事。同时 RTT Viewer 的路径此前只以"打开 JLinkRTTViewer.exe"的形式散落在文档里，没有落到配置里。

**What changed**:

- `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`（模板）：`JLINK_BIN` 修正为 `D:\IAR_AND_JLINK\JLink\JLink.exe`（**J-Link Commander**，`flash.bat` 用 `-CommanderScript` 驱动它）；新增 `JLINK_JFLASH`（`JFlash.exe`，人工烧录，脚本不调用）和 `JLINK_RTT_VIEWER`（`JLinkRTTViewer.exe`）。注释写清三者的区别。
- 新增 `01_Build_Automation/rtt_viewer_bat/rtt_viewer.bat`：拉起 RTT Viewer，把 `JLINK_DEVICE` / `JLINK_IF` / `JLINK_SPEED` 带进去。命令行选项名（`--device` / `--interface` / `--speed` / `--autoconnect`）是从 `JLinkRTTViewer.exe` 的二进制字符串表里核出来的；接口值按工具内置词表转小写（`swd` / `jtag` / `fine` / `usb`）。
- 启动方式用 PowerShell `Start-Process` 而不是 cmd 的 `start`：cmd 的 `start` 会把继承的 stdout 管道交给 GUI 子进程，导致任何捕获输出的调用方（Codex、CI、管道）一直阻塞到窗口关闭。实测 `start` 下阻塞 35 s，`Start-Process` 下 0.46 s 返回。
- `new_project.bat` 和 `update_scripts.bat` 的显式清单加入 `rtt_viewer.bat`。
- 文档：新增 `rtt_viewer_bat/AGENTS.md`；更新 `flash_bat/AGENTS.md`（写明 `JLINK_BIN` 必须是 Commander）、`new_project_bat/AGENTS.md`、`update_scripts_bat/AGENTS.md`、`MANIFEST.md`、操作指南 01 / 02 / 11。

**验证**: `p2532_FUSA` 上 `.scripts\rtt_viewer.bat` 正常拉起 Viewer（退出码 0，0.46 s 返回，进程在跑），`--no-autoconnect` 与缺配置的错误分支均返回对应退出码。三个路径在磁盘上都存在。

## 2026-10-27 -- 新项目快速指引 + daily_report.bat 日期取值 bug 修复

**Context**: 用户要"新项目使用这套脚本的快速指引"。动手前先在真实项目 `p2532_FUSA` 上把报告链路跑一遍，发现 `daily_report.bat` 建出来的日报文件名是 `.md` 而不是 `2026-10-27.md` —— 脚本自己的退出码是 0，完全看不出错。

**What changed**:

- 修 `02_Template_Management/daily_report_bat/daily_report.bat`：取当天日期的 `for /f` 没把命令用单引号包起来，cmd 把 `powershell -NoProfile -Command "..."` 当成要读的文件名，循环体一次都没执行，日期变量保持为空。改用 `build.bat` / `flash.bat` 的写法（反斜杠转义内层双引号）。修复后正确产出 `2026-10-27.md`。
- `_tracking/PITFALLS.md` 加了 entry `15. for /f 里的命令没加引号 -> 变量静默为空`，含四种引号写法的对照表，以及"for 循环体没执行时脚本仍返回 0"这个陷阱。
- 新增 `05_Documentation/operation_guides/00-quick-start.md`：新项目 5 分钟速通（装脚本 → 填配置 → 跑通首次编译），含日常命令速查表、自动探测 vs 手填字段对照表、5 个新项目必踩的坑、自检清单、依赖清单与移植段。链接加到 `05_Documentation/operation_guides/README.md`（阅读顺序第 0 项）、根 `README.md`、`MANIFEST.md`。

**验证**: `daily_report.bat` 在 `p2532_FUSA` 上产出 `2026-10-27.md`（319 字节，退出码 0）。`for /f` 的四种引号写法做了最小复现对照，确认只有"单引号 + 反斜杠转义"和"单引号 + 单引号"两种正确。快速指引里的每条命令签名都对着脚本源码核过（build / fix_build / flash / rtt_viewer / daily / weekly / monthly / update / watcher 的参数与成功标志、报告输出文件名）。

## 2026-10-27 -- 官方 SEGGER RTT 集成到 p2532_FUSA + build.bat rebuild 模式修复

**Context**: 用户提供了 SEGGER 官方 RTT 库（来自同代码族的 VX11-a5 项目 `ADD_JLINK_PRINTF` 分支 commit `8257d04a`），要求按那个用法集成到 `p2532_FUSA`。仓库自带的 `rtt/segger_rtt_stub.{h,c}` 是占位实现，不实现 RTT 协议，Viewer 永远看不到东西。

**What changed**:

- **`p2532_FUSA` 项目侧**（不是模板仓库）：
  - 官方 4 个文件 `SEGGER_RTT.c` / `SEGGER_RTT.h` / `SEGGER_RTT_Conf.h` / `SEGGER_RTT_printf.c`（RTT 7.86b）拷到 `app\Main\`，与 VX11 的 `Sources\Main\` 对应 —— `app\Main` 已经在 `CCIncludePath2` 里，`#include "SEGGER_RTT.h"` 直接可解析。
  - `EWARM\p2532_FUSA.ewp` 的 **Main** group 里登记 4 个 `<file>` 条目（照 VX11 那个 commit 的做法）。
  - `app\main.c` 在 CubeMX 的 `USER CODE BEGIN 1` 段加 `SEGGER_RTT_Init()` + 一条启动打印；开关 `APP_RTT_ENABLE` 默认为 1，量产在 IAR Defined Symbols 里置 0 即可编掉。
  - 项目根 `AGENTS.md` 加 "## 5. 调试输出：J-Link RTT" 一节，写清只用 channel 0、以及不要再用 stub 那套。
  - **编译验证**：0 error / 2 warning。`.map` 里 `_SEGGER_RTT` 落在 `0x1FFFC3C0`（RAM 段 `0x1fff'8400..0x2000'76ff`），`SEGGER_RTT_Init` / `SEGGER_RTT_printf` 有 Code 符号，镜像里正序 `"SEGGER RTT"` **0 处**、反序 `"TTR REGGES"` 1 处。
- **模板仓库侧**：
  - `01_Build_Automation/build_bat/build.bat`：`rebuild` 之前映射到 `iarbuild -rebuild`，而 **iarbuild 没有这个命令**（只有 `-clean` / `-build` / `-make` / `-jsondb` / `-ninja` / `-cstat_analyze`），一跑就报 `ERROR, Unknown command: "-rebuild" is not a valid command`。改为映射到 `-build`（iarbuild 的 `-build` 本来就是全量重建重链接）。同步改 `build_bat/AGENTS.md`、`05_Documentation/README_md/README.md`、操作指南 03 的措辞。
  - `_tracking/PITFALLS.md` entry 13 修正：原文说"断言 `SEGGER_RTT_Init()` 编译后紧跟的 4 字节是 `SEGGER RTT`"**对 RTT 7.86b 是错的** —— 官方实现故意把控制块 ID **反向**存放（`_aInitStr[] = "\0\0\0\0\0\0TTR REGGES"`，逐字节倒着写进 `acID`），就是为了不让 J-Link 在 flash 里误搜到控制块。改成四条正确的断言，并补上"官方实现要三步才能生效（源码目录 + .ewp 登记 + include path）"和"别让 stub 和官方实现同时参与编译"。
  - `05_Documentation/templates/rtt/segger_rtt_stub.{h,c}` 和 `templates/app_rtt_log.h` 的注释：原文说"把官方文件覆盖到 `rtt\` 就行、项目代码不用动"是错的（`rtt\` 不参与编译、而且 `app_rtt_log.h` 链的是 `rtt/segger_rtt_stub.h`）。改成实测过的 6 步流程。
  - `05_Documentation/templates/AGENTS.md` 的"RTT 调用链"第 5 步同步更正。
  - 操作指南 `00-quick-start.md` 的"坑 ③"换成实测过的四步集成流程。

**验证**: `p2532_FUSA` 全量 `build.bat rebuild` 通过（0 error / 2 warning），`SEGGER_RTT.c` 与 `SEGGER_RTT_printf.c` 确实参与了编译。`build.bat rebuild` 修完后退出码 0。

## 2026-10-27 -- AGENTS.md 改成自动生成：人工只填 project.env.bat 的 AGENTS_* 字段

**Context**: 用户反馈"每个新项目里的 AGENTS.md 要填的东西太繁杂"。原设计是 bootstrap 拷一份
带 `[FILL: ...]` 占位符的模板，然后人工逐项填 —— 编译器约束（宏、包含路径）这些本来就能从
IAR 工程文件直接读，代码风格/架构/测试这些本来就该由模型分析代码得出，只有少数"人知道、
机器猜不到"的事实才需要人工确认。

**What changed**:

- 新增 `02_Template_Management/generate_agents_bat/`：
  - `generate_agents.ps1` —— 生成引擎。数据来自三处：`.scripts\project.env.bat` 的 `AGENTS_*` 字段（人工）、
    IAR `.ewp`（Defined Symbols / 包含路径 / 链接脚本 / IAR 版本 / 工程分组）、源码目录树（目录结构 / 源码层 / 入口点 / 是否已集成 RTT）。
  - `agents_template.md` —— 骨架模板（`{{PLACEHOLDER}}` 槽位）。
  - `agents_fill_prompt.md` —— 给模型用的提示词，指定用 `codebase-onboarding` 技能，只填 `<!-- FILL:MODEL -->` 标注的三段。
  - `generate_agents.bat` —— 薄包装，支持 `--codex`（生成后调 `codex exec`）。
  - `AGENTS.md` —— 生成器手册。
- `project.env.bat` 模板新增 `AGENTS_*` 区块：`AGENTS_IMPORTS` / `AGENTS_PROJECT_TYPE` / `AGENTS_CODE_STANDARD` /
  `AGENTS_EXTRA_SYMBOLS` / `AGENTS_EXTRA_INCLUDES` / `AGENTS_REVIEW_AREAS` / `AGENTS_NOTES`。
  **这是唯一需要人工确认的地方**；留空不会瞎猜，会在生成结果里留"待补充"占位并注明改哪个字段。
- **导入文档**：`AGENTS_IMPORTS` 支持分号分隔的绝对路径（例如 `C:\Users\25237\.codex\AGENTS.md`），
  生成时内联到末尾，标题层级自动下移一级（围栏内的 `#` 注释不会被误改）。文件读不到就跳过并 `[WARN]`。
- **覆盖保护**：只在目标文件不存在、或带 `AGENTS-GENERATED-BY` 标记时直接覆盖；手工写的文件先备份成
  `AGENTS.md.<时间戳>.bak` 再写。
- `new_project.bat` 不再拷 `05_Documentation\AGENTS_md\AGENTS.md`，改成调生成器；四个生成器文件拷进 `.scripts\`。
- `update_scripts.bat` 的显式清单加入这四个文件。
- `05_Documentation\AGENTS_md\AGENTS.md` 从"待填模板"改成"生成说明"。
- 文档：新增 `02_Template_Management/generate_agents_bat/AGENTS.md`；更新 `MANIFEST.md`、
  `new_project_bat/AGENTS.md`、`update_scripts_bat/AGENTS.md`、操作指南 00 / 02。
- `_tracking/PITFALLS.md` 加了 entry `16. 含中文的 .ps1 没有 BOM -> PowerShell 5.1 按 ANSI 读，解析直接失败`。

**验证**: `p2532_FUSA` 上 bootstrap 后生成的 `AGENTS.md`（17.7 KB，UTF-8 BOM + LF）：
项目背景、目录结构（5 行）、IAR 分组（按源码层聚合成 4 行）、入口点、Defined Symbols
（`CPU_YTM32B1MD1` / `YTM32B1MD1`，从 `.ewp` 读出）、包含路径（从 `.ewp` 读出）、
链接脚本、调试输出（自动检测到 `app/Main/SEGGER_RTT.h` 并确认已登记进 `.ewp`）、
以及内联的全局 `C:\Users\25237\.codex\AGENTS.md`。三段 `FILL:MODEL` 占位保留给模型填。

## 2026-10-27 -- AGENTS.md 接入 c-coding-style + AGENTS_* 字段补选项说明

**Context**: 用户要求两件事 —— ① 新生成的代码风格遵守 `c-coding-style` 技能；
② `project.env.bat` 里新增的 `AGENTS_*` 字段要补上"一般填什么"的备注，并列出几个可选项。

**What changed**:

- **代码风格接入**：
  - `agents_template.md` 的第 6 节拆成两段 —— "新写代码的硬约束"（生成器产出，自动指向 `c-coding-style` 技能）
    和 "现有代码的实际写法"（模型产出）。
  - `generate_agents.ps1` 自动在本机查找技能文件（`~/.codex/skills/` 与 `~/.agents/skills/` 下的
    `c-coding-style` / `c-coding-standard`），找到就把路径写进 AGENTS.md 的硬约束段。
  - `agents_fill_prompt.md` 要求模型写"代码风格"段时**先读该技能的硬规则**，
    并如实写出**现有代码与规范的差异**（老代码常常不合规，不能把不合规描述成"本项目风格"）。
  - `AGENTS_CODE_STANDARD` 默认值改成 `c-coding-style`。
- **`AGENTS_*` 字段补齐说明和选项**：
  - `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` 的 `AGENTS_*` 区块，每个字段后面加了
    "一般填什么"和可选项清单。
  - 新增 `05_Documentation/fill_in_checklist/AGENTS_FIELDS.md` —— 中文版完整说明 + 中文选项对照表
    （env 文件里的值建议用英文/拼音写法）。
- **修掉一个把整条工具链打挂的坑**（PITFALLS 17）：给 env 模板的 `AGENTS_*` 注释写了中文选项之后，
  `project.env.bat` 一加载就炸 —— **LF 行尾的 UTF-8 批处理文件，只要 `set` 的值里有中文，
  cmd 就会解析错乱并开始执行注释片段**（报 `'xxx' is not recognized`）。
  最小复现矩阵：纯 ASCII（LF/CRLF 都正常）；中文只在 `REM` 里（都正常）；中文在 `set` 的值里
  （**LF 炸，CRLF 正常**）。修法：env 模板改回 ASCII（中文选项挪进新的 `.md`），
  并让 `generate_agents.ps1` 和 `detect_project.ps1` 在发现"非 ASCII + 裸 LF"时自动转 CRLF 并 `[WARN]`。

**验证**: `p2532_FUSA` 上 env 文件用 `cmd /c "call ... && echo ENV_OK"` 加载干净；
重新生成后 AGENTS.md 的 §6 同时包含自动生成的硬约束段（带技能绝对路径）和模型填的实际写法段，
模型内容重跑不丢。

## 2026-10-28 -- build.bat: 并行度可配 + 残留 ninja.exe 防护

**Context**: `p2532_FUSA` 上出现一类新失败 —— 日志里是
`[Su007]: Unable to open the command file "...o.rsp"` 或
`could not open file "...o.iar_deps" for writing`，而且**之后每一次 build 都失败**，
报的还是另一种看不懂的 `opening build log: Permission denied`。

**What changed**:

- `01_Build_Automation/build_bat/build.bat`：
  - 支持 `IAR_PARALLEL`（写在 `project.env.bat` 里）。非空时给 `iarbuild` 传 `-parallel N`。
  - build 之前检测 `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\.ninja_log` 是否被别的进程独占。
    被占用就打印 `[ERROR] A leftover ninja.exe is holding the IAR build log` + 手工处置命令，退出码 4。
- `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`：新增 `IAR_PARALLEL` 字段（留空 = IAR 默认）。
- `_tracking/PITFALLS.md` 加了 entry `18. IAR 9.x 的 ninja 后端并行编译竞争 + 残留 ninja.exe 锁死后续所有 build`。
- 文档：`01_Build_Automation/build_bat/AGENTS.md`、操作指南 03 补 `IAR_PARALLEL` 与残留进程处置。

**根因**: IAR 9.x 用 ninja 驱动编译，并行时 `.o.rsp` 命令文件还没释放就被 `iccarm` 打开
（`[Su007]`）。失败后 ninja 常常不退出，**独占**锁住 `.ninja_log`，于是后续每次 build 都
`opening build log: Permission denied` —— 越失败越锁死，看上去像"改了代码就编不过"。
实测同一份代码树：并行连续 4 次失败，`-parallel 1` 一次通过（0 error / 2 warning）；
杀掉残留 ninja 后立刻编译通过。

**验证**: `p2532_FUSA` 设 `IAR_PARALLEL=1` 后连续两次 `build.bat build` 退出码 0，
无残留 `ninja.exe` / `iarbuild.exe` / `iccarm.exe`；人为留下一个持锁的 ninja 时，
`build.bat` 正确报出残留进程提示并返回 4，而不是含糊的 Permission denied。

## 2026-10-28 -- env 解析的三个坑（CRLF 的 $ / 贪婪 key / Latin-1 乱码）

**Context**: 在 `p2532_FUSA` 的 `project.env.bat` 里写了一条中文备注
（`AGENTS_NOTES`，内容含 `RTT_PRINTF_DEBUG_EN=0`），生成的 `AGENTS.md` 里却显示"暂无额外备注"。
排查后发现三个独立的坑叠在一起，**每一个都不报错，只是静默读空**。

**What changed**:

- `generate_agents.ps1` 与 `detect_project.ps1` 的 env 解析正则改成
  `(?m)^[ \t]*set[ \t]+"([A-Za-z_][A-Za-z0-9_]*)=([^"\r\n]*)"[ \t]*\r?$`：
  - key 用明确的字符类，贪婪的 `[^"]+` 不再把值里的 `=` 吞掉
    （原来 `AGENTS_NOTES` 的 key 被解析成 `AGENTS_NOTES=量产时加 RTT_PRINTF_DEBUG_EN`）；
  - 结尾加 `\r?` —— .NET 多行 `$` 匹配 `\n` 之前而不是 `\r\n` 之前，
    **CRLF 的 env 文件原来一行都匹配不上**（25 个字段全丢）。
- env 的**内容按 UTF-8 读**（值才是对的 Unicode），CRLF 规范化改成**逐字节**做
  （只补 `\r`，不重编码非 ASCII 字节）。原来用 Latin-1 读 + Latin-1 写，中文会被截成 `?`。
- `_tracking/PITFALLS.md` 加了 entry `19. 解析 project.env.bat 的三个正则/编码坑`。

**验证**: `p2532_FUSA` 的 env（UTF-8 无 BOM、CRLF、含中文备注）解析出 25 个字段，
中文备注在生成的 `AGENTS.md` 第 9 节正确显示；env 仍能被 cmd 干净加载（`ENV_OK`），
`build.bat build` 退出码 0。

## 2026-10-28 -- 日志保留策略：KEEP_LOGS（默认 5）

**Context**: 需求 —— "在 project.env 中设置保存最近的编译/打印 log 文件数，默认 5 个"。

**What changed**:

- 新增 `03_Helper_Libraries/prune_logs_ps1/prune_logs.ps1`：按 `LastWriteTime` 降序，
  保留最新的 N 个，删掉更旧的。删不掉只打印 `[WARN]`，不中断脚本；`-DryRun` 只报不删。
- `project.env.bat` 模板新增 `KEEP_LOGS=5`（`0` = 全部保留），并在注释里说明取值含义。
- `common.bat` 给 `KEEP_LOGS` 兜底默认值 5（旧项目没有这个字段也能工作）。
- `build.bat` / `flash.bat` 跑完后调用清理：
  - 统计范围是**整个日志目录**（`build` / `clean` / `make` / `rebuild` 的日志一起排），
    所以目录里最多 `KEEP_LOGS` 个文件；
  - flash 清理 `flash_logs\flash_*.log`；
  - 控制台打印 `[OK] Log retention: kept the newest N file(s), removed M old one(s)`；
  - helper 不在时**跳过清理**，不影响构建。
- `new_project.bat` 把 helper 部署到 `.scripts\lib\prune_logs.ps1`；
  `update_scripts.bat` 的显式清单加入它。
- 文档：新增 `prune_logs_ps1/AGENTS.md`；更新 `build_bat/AGENTS.md`、`flash_bat/AGENTS.md`、
  `new_project_bat/AGENTS.md`、`update_scripts_bat/AGENTS.md`、`MANIFEST.md`、
  操作指南 02 / 03、00-quick-start。

**验证**: `p2532_FUSA` 上先造 7 个旧日志 + 27 个既有日志（合计 34），跑一次
`build.bat build` → 编译成功（0 error / 2 warning）、`[OK] Log retention: kept the newest 5
file(s), removed 29 old one(s)`，日志数收敛到 5；再跑一次仍是 5。

## 2026-10-28 -- PROJECT_ROOT 可在 project.env.bat 里提前设置

**Context**: 需求 —— "ProjectRoot 应以 .scripts 为默认路径，在 project.env 文件中提前设置"。

**What changed**:

- `03_Helper_Libraries/common_bat/common.bat`：
  - `PROJECT_ROOT` 的默认值改为显式的 `_DEFAULT_PROJECT_ROOT`（= `.scripts\` 的父目录，
    用 `pushd`/`popd` 解析，`\..\` 段被规范化掉）。
  - `project.env.bat` 里可以写 `set "PROJECT_ROOT=..."` 覆盖它；**空值或路径不存在都会回退到默认值**
    （模板里默认就是空值，那是最常见的情况 —— 之前的写法在空值时不会回退，
    会让 `PROJECT_ROOT` 变成空串）。
- `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`：文件靠前位置新增
  `set "PROJECT_ROOT="`，注释说明什么时候需要填、留空即自动推导。
- `02_Template_Management/new_project_bat/new_project.bat`：bootstrap 时读一次
  `project.env.bat`，取出生效的 `PROJECT_ROOT` 用于**分析哪棵树**
  （身份探测、生成 `AGENTS.md`）；**文件仍拷到脚本运行目录**。覆盖生效时打
  `[INFO] project.env.bat points PROJECT_ROOT at <path>`。
- 文档：`common_bat/AGENTS.md`、`new_project_bat/AGENTS.md`、操作指南 02。

**验证**: 构造"脚本目录"与"项目目录"分离的布局 —— `.scripts\` 放在 `tools\`，env 里
`PROJECT_ROOT` 指向 `proj\`：bootstrap 打 `[INFO] project.env.bat points PROJECT_ROOT at ...`，
身份探测在 `proj\` 里找到 `Exe\mycar.hex`（生成的 AGENTS.md 里项目代号 = `mycar`），
`AGENTS.md` / `.gitignore` / `rtt\` 都写到 `proj\`。三种取值都验过：
有效路径 → 生效；空值 → 回退默认；不存在的路径 → 回退默认。

## 2026-07-16 -- Encoding fix: UTF-8 BOM on Chinese .md files

**Context**: 用户报修 operation guides 和其它文档的中文乱码。字节本身是合法的 UTF-8，但 Windows 工具（Notepad、某些 Markdown 渲染器）不自动 sniff UTF-8，加上 Windows PowerShell 5.1 的 `Set-Content -Encoding utf8` 写的是无 BOM 的 UTF-8，编辑器回退到 GBK 解码产生乱码。次要原因：同一次写的混合 CRLF/LF 行尾破坏了 Git 的行尾一致性。

**What changed**：

- 全部含中文的 `.md` 文件（16 个）按 **UTF-8 + BOM** 与 **LF-only** 行尾重写。清单：
  `AGENTS.md`、`_tracking/CHANGELOG.md`、`_tracking/IMPROVEMENTS.md`、
  `05_Documentation/README_md/README.md`、
  `05_Documentation/codex_prompt_library/codex_prompt_library.md`、
  `05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md`、
  `05_Documentation/operation_guides/0*.md` 全部 10 个、
  `05_Documentation/operation_guides/README.md`。
- 这次会话碰过的其它 `.md`（16 个）归一化到 **UTF-8 无 BOM** 与 **LF-only** 行尾，让 Git 不再报 `CRLF will be replaced by LF`、保持仓库约定。
- `_tracking/PITFALLS.md` 加了 entry `11. PowerShell Set-Content -Encoding utf8 在 Windows PowerShell 5.1 上不加 BOM`，记录根因、预防、安全 pattern 与验证。
- 后续（同一天 2026-07-16）发现第二个缺陷：`Set-Content -Encoding ascii` 静默吞掉 4 个文件里的 CJK 字节。恢复了 `README.md`（第 14 行 `[操作手册]` 链接 + 1 段追加）、`MANIFEST.md`、`_REPOSITORY_STRUCTURE.md`、`5_Documentation/operation_guides/AGENTS.md` 里丢失的中文字符。`_tracking/PITFALLS.md` 加了 entry 12 覆盖 `Encoding ascii` 这条规则。

## 2026-07-15 -- Per-script dependency packaging rules

**Context**: 用户要求每个 automation 脚本都要写明**必须**一起搬走的文件，这样**单个**脚本可以移植到新项目（或新机器），不用克隆整个仓库或反推调用图。

**What changed**：

- 根 `AGENTS.md` 加了新的强制规则：`### 6. Dependency Packaging (self-contained script bundles)`。定义了清单字段（仓库内必填文件、项目本地必填文件、外部工具、bundle 根、复制后清单）和更新触发条件。
- 每个 per-script `AGENTS.md`（`01_Build_Automation`、`02_Template_Management`、`03_Helper_Libraries`、`04_File_Watcher` 下共 11 个文件）加了 `## Dependency manifest (transplant this script by copying)` 表格，末尾给 `## Transplant checklist` 的验证命令。
- 每份中文操作指南（`05_Documentation/operation_guides/` 下 11 个文件）加了 `## 依赖文件清单与移植` 段，里面有清单表、`一次性移植命令` 块、`移植后验证` 块。
- `05_Documentation/operation_guides/AGENTS.md` 文档化了指南目录的规则。
- `05_Documentation/operation_guides/README.md` 顶部加了一段说明指向各篇指南的"依赖文件清单与移植"段，以及一行整体镜像仓库的命令。
- `README.md`、`MANIFEST.md`、`_REPOSITORY_STRUCTURE.md` 链到新规则，提醒贡献者改脚本时同步更新清单。

**清单驱动的规则**：清单里列出但 `new_project.bat` / `update_scripts.bat` 实际没复制的文件，被视为**这些脚本的 bug**（不是清单过期）。

## 2026-07-14 -- Reports suite complete + PowerShell companion pattern

- 新增 `05_Documentation/operation_guides/`，每个用户工作流配一份中文指南：bootstrap、配置、build、fix_build、daily_report、weekly_report、monthly_report、update_scripts、auto_build_watcher、helper_scripts，外加烧录/自驱专题。
- 引入 `.bat` + `.ps1` 配套模式：`weekly_report.bat` 调 `weekly_report.ps1`，`monthly_report.bat` 调 `monthly_report.ps1`。批处理只做参数翻译和 `common.bat` 加载；日期计算、文件收集、Codex 调用、Markdown 写入都放在 PowerShell 里。
- 解决了之前"Reports suite initial attempt"里嵌套 `if / for / goto` 在 `>` 重定向块里时 cmd 解析器炸的问题。
- 在 5 个分类下加了 per-script `AGENTS.md`（8 个新 AGENTS.md），按"用途 / 调用 / 输入输出 / 依赖 / 已知问题 / 后续工作 / 依赖清单 / 移植后验证"8 段写。
- 更新 `update_scripts.bat` 同步清单到 8 项，加 `FILE_*_PS1` 配套。
- 根 `README.md` 加"快速链接"段；`_REPOSITORY_STRUCTURE.md` 加"per-script 依赖包"段。
- `_tracking/PITFALLS.md` 加 1-10 条覆盖：缓存 `%~dp0`、不在批处理里写复杂逻辑、`exit /b` 不能在 `()` 块内、避开 `findstr /R`、避开重定向块嵌套、CLI flag 翻译、路径从仓库真实 layout 解析、检测重复脚本块、保持批处理 encoding 与行尾、退出码 0 不是充分证据。
- `_tracking/CHANGELOG.md`、`_tracking/TODO.md`、`_tracking/IMPROVEMENTS.md` 初始化本次会话的状态。
- 后续 PITFALLS entry 11、12 在 7-16 加上，覆盖 `Set-Content -Encoding utf8` 不加 BOM 与 `Set-Content -Encoding ascii` 静默吞非 ASCII 这两个 PowerShell 5.1 编码坑。

## 2026-07-13 -- Reports suite initial attempt

**Context**: 用户要求日报、周报、月报脚本。

**What was added**：

- `02_Template_Management/daily_report_bat/{daily_report.bat, AGENTS.md}`
- `02_Template_Management/weekly_report_bat/{weekly_report.bat, AGENTS.md}`
- `02_Template_Management/monthly_report_bat/{monthly_report.bat, AGENTS.md}`

**Why it was replaced**：

纯批处理版遇到严重 cmd 解析器问题（嵌套 `if / for / goto` 在 `>` 重定向块里、`findstr /R` 正则处理 `$` 和反斜杠、delayed-expansion 与 `if` 交互）。这些不重做的话报告脚本不可靠。在 2026-07-14 改成"`.bat` 薄包装 + `.ps1` 干活的"配套模式。

## 2026-07-13 -- Initial commit and reorganization

**Context**: `Automated_Script_Summary` 仓库的首次提交。

**What was included**：

- `01_Build_Automation/build_bat/build.bat` -- 包装 `iarbuild`
- `01_Build_Automation/fix_build_bat/fix_build.bat` -- 编译失败自修循环
- `02_Template_Management/new_project_bat/new_project.bat` -- 新项目 bootstrap
- `02_Template_Management/update_scripts_bat/update_scripts.bat` -- 模板到项目同步
- `02_Template_Management/update_bat/update.bat` -- 项目内薄包装
- `03_Helper_Libraries/common_bat/common.bat` -- env loader
- `03_Helper_Libraries/compare_hash_ps1/compare_hash.ps1` -- 文件哈希 helper
- `04_File_Watcher/auto_build_watcher_ps1/auto_build_watcher.ps1` -- 文件保存即构建

**Categories**: 7 个顶层分类目录（01-07），按职责分。

**Lessons baked in**（这些后来被证明不完整 —— 完整集合见 `_tracking/PITFALLS.md`）：

1. `.bat` 文件必须是 ASCII、无 BOM、输出里不要有中文
2. 每个批处理脚本顶部 `chcp 65001 > nul`
3. 用 `goto :LABEL` + 单一 `exit /b`，不要在 `if () (...)` 里 `exit /b`
4. `update_scripts.bat` 用显式文件清单（不要 `%%~pF` 路径匹配）
5. 用 PowerShell 哈希 helper，不用 `fc`（for 循环里 errorlevel 传播有问题）
6. 用 `codex exec`（不要顶层 `codex`）跑非交互模式
7. 用 `-C <PROJECT_ROOT> -s workspace-write` 让 Codex 能编辑项目文件
8. 覆盖前一定要备份
9. 永远不要覆盖 `project.env.bat`（per-project 配置）

## 2026-10-15 -- Add flash + JLink RTT sidecar

**Context**: 用户要求加 `build -> flash -> run` 闭环，让新代码改完不离开工作流就能在 JLink RTT Viewer 里观察。本 commit 在 `build.bat` 旁加一个兄弟脚本 `flash.bat`、项目侧 RTT 日志 API（`app_rtt_log.h` 加占位 `segger_rtt_stub.{h,c}`），以及一份中文操作流程。

**What changed**：

- `01_Build_Automation/flash_bat/flash.bat` + `AGENTS.md`：JLink commander 驱动的包装；JLink 报成功才退 0。沿用 `build.bat` 的退出码管道（`goto :DONE` + 单一 `exit /b`，开头缓存 `%~dp0`，ASCII-only 控制台输出，`findstr` 只在 0 退出后查字面量 "Verification successful"）。
- `01_Build_Automation/build_bat/build.bat`：加 `flash` 子命令。`build.bat flash` 先跑 `build`，build 退出 0 才调 `flash.bat`；最终退出码是产生它的步骤的退出码。其它子命令（build/clean/rebuild/make）不变。
- `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`：加 `--- Flash + RTT ---` 区块，含 `JLINK_BIN` / `JLINK_DEVICE` / `JLINK_IF`（默认 SWD）/ `JLINK_SPEED`（默认 4000）/ `FLASH_LOG_DIR` / `RTT_LOG_ENABLE`，加 `IAR_OUTPUT_EXT` 让镜像自动发现。
- `02_Template_Management/new_project_bat/new_project.bat`：把 `flash.bat` 跟 `build.bat` 一起拷；条件性拷 RTT sidecar（`app_rtt_log.h` + `rtt/segger_rtt_stub.{h,c}` + `rtt_config.h.example -> rtt_config.h`），`.gitignore` 加 `flash_logs/`。
- `02_Template_Management/update_scripts_bat/update_scripts.bat`：显式 8 项同步清单扩到 9 项，加 `FILE_FLASH_SRC/DST`（变量段、扫描/应用/备份三元组都加），退出码运算同步（移植清单段加 `flash.bat`）。
- `05_Documentation/templates/`：新目录，含 `app_rtt_log.h`（公共 RTT_LOG_* 宏，`RTT_LOG_ENABLE == 0` 时全 no-op）、`rtt/segger_rtt_stub.h` + `.c`（占位实现写进静态 ring buffer；明确**不**是 SEGGER RTT 协议）、`rtt/rtt_config.h.example`、以及 `AGENTS.md` 文档化官方 `SEGGER_RTT` 替换路径。
- `05_Documentation/operation_guides/11-flash.md`：新中文指南，覆盖前置条件、一次性 RTT 配置、`build.bat flash` 链、JLink commander 脚本形态、RTT Viewer 流程、退出码、常见失败、依赖与移植包。
- `05_Documentation/operation_guides/03-build.md`：加 `## 进阶：build 后接 flash` 段链到 11-flash。
- `05_Documentation/operation_guides/README.md`：阅读顺序加 11-flash，日常流程例子里加烧录行。
- `05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md`：P0 加 `JLINK_*` 行；P1 加 `B+. 烧录与 RTT` 子段说明 stub 换 SEGGER_RTT 以及 `RTT_LOG_ENABLE` 默认。
- `05_Documentation/codex_prompt_library/codex_prompt_library.md`：新 1.4 prompt `烧录错误修复（含 RTT 校验）`；2.1 RTT 行重写为多选；第 9 节加 `⚠️ 必须二审` 行覆盖 `JLINK_*` 烧录配置。
- `MANIFEST.md`：`01_Build_Automation/`、`05_Documentation/`、`06_Project_Examples/`、总文件数都加；`## Operation Guides` 列 11-flash。
- `_REPOSITORY_STRUCTURE.md`：第 2 节加 `01_Build_Automation/flash_bat/` 行；第 11 节 footer 加 flash 规范位置行。
- `_tracking/TODO.md`：P0 加第二项目全链路验证、真实 RTT Viewer 会话、是否扩 `fix_build.bat` 到烧录三件事。
- 三个 per-script `AGENTS.md` 文件（`flash.bat/AGENTS.md`、以及之前的 `build_bat/AGENTS.md`、`new_project_bat/AGENTS.md`、`update_scripts_bat/AGENTS.md`）：每个都文档化其依赖清单和覆盖 `flash.bat` 与 RTT sidecar 的移植清单。

**Encoding**: 所有新增和修改文件遵循仓库约定 —— 中文 `.md` 用 UTF-8 BOM + LF；ASCII `.bat` / `.ps1` / `.md` 用 UTF-8 无 BOM + LF。结束前逐文件字节审计过。

**Verification**: `git diff --check` 干净；`.bat` 第一行 `chcp 65001 > nul`；`flash.bat` 退出码反映 JLink 结果；`build.bat flash` 链式正确（build 3 -> 跳过 flash；build 0 -> flash 结果）。RTT sidecar 以占位形式发出，替换为官方 SEGGER_RTT 是文档化的两文件替换，源码侧无需改动。

## 2026-10-15 -- Add codex 5-step self-driven workflow master prompt

**Context**: 用户希望 codex 在单次会话里，听到需求后跑完整条链（`codex 写代码 -> build -> 失败自修 -> flash -> RTT 验证 -> 日报`），不需要用户每步驱动。本 commit 在已有工具栈之上加调度者层（master prompt + 中文手册 + 06 索引说明 + 根 AGENTS 硬约束）。

**What changed**：

- `05_Documentation/codex_prompt_library/codex_prompt_library.md`：新 `## 12. 端到端自驱工作流` 段。5 步 SOP（理解需求 -> 计划 -> 修改 -> 验证 -> 报告），含硬约束，外加"12.3 怎么用这个 prompt"指引。既有 §1-11 不动。
- `05_Documentation/operation_guides/12-self-driven-flow.md`：新中文手册，覆盖前置条件、4 步启用流程（把 master prompt 拷到 `.codex/AGENTS.md`、替换 RTT stub、基线 build/flash、明确提交触发）、会话示例、故障排查、安全原则、`依赖文件清单与移植` 块。`operation_guides/README.md` 阅读顺序在 11 之后插入 12。
- `06_Project_Examples/_index.md`：新文件，说明 06 是 `new_project.bat` 拷 env 模板到新项目用的，**不是** codex 自驱的"功能参考库"。含一个"加新示例"小 SOP。
- `06_Project_Examples/AGENTS.md`：加 `## 与 codex 自驱工作流的关系` 段，并指向 `_index.md`。
- `AGENTS.md`（根）：新顶级章节 `## codex 自驱工作流禁止条款（硬约束）` 插在 `## Git workflow` 之前。**仅**列两条硬约束：跑完必须把摘要追加到 `<PROJECT_ROOT>\.scripts\reports\daily\YYYY-MM-DD.md`（通过 `daily_report.bat --append` 或同等手段），**不要** commit；自驱流程**不动** `06_Project_Examples/`。其它"不 commit/push" / "不动 startup/icf/ewp" / "单 cycle 1 文件"等不在本次硬约束内，由各 per-script 约束和 master prompt 自身约束承载。
- `05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md`：新 `## B++ 想让 codex 接管整条流程` 段，4 步启用加验收。
- `_tracking/TODO.md`：P0 跟进：第二项目验证 §12 端到端、daily/weekly 合成链路验证、`06_Project_Examples/_index.md` 审核流程检查。

**Encoding**: 所有新增和修改文件遵循仓库约定 —— 中文 .md 用 UTF-8 BOM + LF；ASCII .md 用 UTF-8 无 BOM + LF。逐文件字节审计过。

**Verification**: §12 自包含（不依赖外部 prompt）；`12-self-driven-flow.md` `依赖文件清单与移植` 块完整；根 AGENTS 硬约束与 §12 prompt 互引；fill_in_checklist `B++` 与手册镜像。

# CHANGELOG.md -- 仓库变更历史

> 最新条目在前。每条 entry 是带日期的 summary，下面用 bullet 列出改了什么、为什么。

## 2026-12-18 -- CODEOWNERS 在本机内网实例实测未观察到效果（原因待查）；保护机制实际只有 CI 那一层

**Context**: 保护机制落地后要验证「CODEOWNERS + CI 校验」到底哪一半真的生效。
在 p2532-hd 上推分支 + 开 MR 实测。
（同日复核：原结论写成「完全不生效」下得过重，已收紧为「未观察到效果，原因待查」，见下方 What changed。）

**What changed**:

- **实测结论：CODEOWNERS 在本机内网 GitLab（192.168.80.233:9090）上未观察到任何效果，原因尚未定位。**
  探针 MR !95 的**目标分支上已放** `.gitlab/CODEOWNERS`、改动含根 `_INDEX.md`：GitLab 既不自动把
  code owner 加为审核人，`/approvals` 端点也没有任何规则。
  - 已排除：文件位置（`.gitlab/` 与仓库根都试过）、规则语法（`**/` 按官方 globstar 语义跨层级、含零层）。
  - 未查清：① 许可层级 —— CODEOWNERS 是 **Premium/Ultimate** 功能，`/api/v4/version` 401、项目接口 404，
    现有 token 权限不足；② 强制审批要求**目标分支受保护**并勾选「Code owner approval」，查不到受保护分支配置；
    ③ GitLab 拿**目标分支**的 CODEOWNERS 比对改动文件，而该文件**尚未进入默认分支 `main`** ——
    所以 MR !94（target=`main`）本身不是有效探针。
  - ⇒ 结论只能写「未观察到效果、原因待查」，**不能写成「不生效」**；合并进 `main` 后必须重测。
- **CI 校验那一层确认生效**：runner `yuntu-3`（Windows/pwsh）上 `index-check` 正常执行、
  退出码正确传递，并当场抓出一行过期索引（`.gitlab-ci.yml` 行数没跟上）把流水线判失败；
  同步行数后再跑即通过（18 份索引 / 195 行 / 0 问题）。
- p2532-hd 的 `.gitlab/CODEOWNERS` 注释、`docs/KNOWN_ISSUES.md` 新增条目、
  `docs/STATUS.md` §5 记录实测结论；skill 与本文件同步。

**踩到的坑**:

1. **CODEOWNERS 未必生效，必须开一个 MR 实测。** 验证手法：建一个只碰目标文件的小 MR，
   **不设 reviewer_ids**，看 GitLab 会不会自动把 code owner 加为审核人；
   再看 `/approvals` 有没有规则。测完把探针 MR 关掉、分支删掉。
2. **清空 reviewer 再看会不会自动加回，这个测法不成立** —— 显式传 `reviewer_ids` 可能直接
   覆盖掉 code owner 同步，看起来像「不生效」，其实是测法有歧义。要用新建 MR 的方式测。
3. **目标分支上必须已经有 CODEOWNERS**，否则测的是「没有该文件」而不是「规则不生效」。
   位置有优先级（仓库根 > `docs/` > `.gitlab/`），只留一份；路径不以 `/` 开头按 globstar 处理，
   匹配任意层级；`*_INDEX.md` 会额外匹配 `ABC_INDEX.md` 之类，别用。

## 2026-12-18 -- 修 CI 校验 job 的 YAML 锚点错误（流水线 failed 且 0 个 job 的真因）

**Context**: 保护机制推到 p2532-hd 后，流水线 44791 直接 **failed 且一个 job 都没有** ——
这不是某个 job 跑挂了，是 `.gitlab-ci.yml` 解析失败，job 根本没创建。

**What changed**:

- **CI job 的 script 改成块标量**：`- & powershell ...` 里的 `&` 被 YAML 当成**锚点标记**，
  而 `&` 与名字之间有空格 → 解析报错
  `did not find expected alphabetic or numeric character while scanning an anchor`。
  改成 `- |` 块标量后，`&` 回到 PowerShell 调用运算符的语义，脚本整段交给 runner 的 PowerShell 执行。
- AGENTS.md 里的 CI 片段同步修正，并补上这条坑。

**踩到的坑**:

1. **YAML 列表项里不能裸写 `&`。** 想调用可执行文件，要用块标量 `|` 把 `& xxx ...` 包起来。
2. **「流水线 failed + 0 个 job」= 配置没解析成功**，不是 job 失败 —— 别去查 runner 或脚本。
3. **改 CI 配置后用 `GET /projects/:id/ci/lint` 验**（MCP 工具 `validate_project_ci_lint`，
   支持 `content_ref` 直接读远端分支上的文件）。本地脚本会误报：它把 stages 首项的行尾注释
   当成了 stage 名，报了个根本不存在的「stage=review 不在 stages 里」。

## 2026-12-18 -- 索引校验口径修正：保护机制的文件本身也要占索引行

**Context**: 保护机制落地后发现一个**会在提交那一刻炸**的缺口：
`verify_index.ps1` 按 `git ls-files` 取期望集合（只含已入库文件），
而 `.gitlab-ci.yml`、`.gitlab/CODEOWNERS`、`tools/index/verify_index.ps1` 是**新增且尚未入库**的文件。
一旦提交，它们变成受版本管理的文件却没有任何索引行 → CI 立刻报「索引缺这一行」。

**What changed**:

- **期望集合改为 `git ls-files` + `git ls-files --others --exclude-standard`**
  （已入库 + 未入库但未被忽略）。提交前本地就能查出缺行；提交后 `--others` 为空，
  集合与纯 `ls-files` 完全一致，**CI 行为不变**。
- **`file_index.ps1`（`Scan`/`Parts`/`Diff`）改用同一套口径** ——
  agent 拿到的清单与 CI 的期望集合天然对齐，不会两边打架。
- **MCAL_Verify 补齐索引**：新增 `.gitlab/_INDEX.md`（CODEOWNERS）与 `tools/index/_INDEX.md`
  （verify_index.ps1），工程根 `_INDEX.md` 补 `.gitlab-ci.yml` 行与两个目录条目
  → 71 份索引 / 444 行 / 0 问题。

**踩到的坑**:

1. **保护机制的文件本身也是受版本管理的文件**，不能豁免。豁免掉就等于把缺口推迟到提交那一刻。
2. **`git ls-files --others --exclude-standard` 会把没入库的 `_INDEX.md` 也列出来** ——
   但 `_INDEX.md` 已在 `Test-Excluded` 里排除，不会自我扰动。

## 2026-12-18 -- 目录级索引的保护机制：CODEOWNERS + CI 校验

**Context**: 用户问「`_INDEX.md` 如何约束不被随意修改？提交后被其他人获取如何避免被修改？」

**先纠正前提**: Git **没有文件级只读** —— `.gitignore`、`skip-worktree`、`assume-unchanged`
只保护自己那一份工作副本，对别人无效。能做到的上限是「改动必须经 owner 审批才能进主干」
+「改坏的在合入前被机器挡住」。

**What changed**:

- **新增 `03_Helper_Libraries/file_index_ps1/verify_index.ps1`**（只读，给 CI 用）：
  | 检查 | 说明 |
  |---|---|
  | 覆盖 | 每个入库文件都有一行索引，索引里没有多余行 |
  | 行数 | 索引里的行数与源文件实际行数一致 |
  | 格式 | 每行 3 个单元格、描述非空、无本机绝对路径 |
  | 粒度 | 行数 > 300 的必须带第二行内部要点，≤ 300 的不得带 |
  | 导航 | 「上级导航」指向的 `_INDEX.md` 必须真实存在 |
  退出码 **0 = 通过 / 1 = 不通过**；`-SkipIfNoIndex` 让尚未建索引的仓跳过，不阻断流水线。
  它**不**判定描述写得对不对 —— 那是语义判断，靠 CODEOWNERS + review。
- **CODEOWNERS**：两仓加 `.gitlab/CODEOWNERS`，内容 `**/_INDEX.md  @chencong`。
  必须用 `**/` 跨层级（`*_INDEX.md` 只匹配仓库根）；强制审批是 GitLab Premium/Ultimate 功能，
  CE 版本只当建议 reviewer —— 配完要开一个 MR 试一次才知道是否生效。
- **CI job**：p2532-hd 加进现有 `.gitlab-ci.yml`（stage: review），MCAL_Verify 新建 `.gitlab-ci.yml`。
- **校验脚本随仓入库**（`tools/index/verify_index.ps1`），CI 不依赖外部仓库；
  白名单式 `.gitignore` 的 p2532-hd 放行了 `!/tools` 与 `!/.gitlab`（**字节追加，原 1550 字节逐字节未变**）。

**踩到的两个坑**:

1. **中间层目录没有自己的索引。** 只有子目录、自身没有入库文件的目录（如 `app/Common/`）
   在 git 里不存在，因此不会生成 `_INDEX.md`。这类目录的「上级导航」必须指向**最近的、实际有
   索引的祖先目录**（`app/Common/inc/_INDEX.md` → `app/_INDEX.md`），否则导航链断、CI 报
   「上级导航指向不存在的文件」。中间层目录的职责写在**工程根 `_INDEX.md` 的目录导航表**里。
2. **PowerShell 方法调用里的 `-f` 必须加括号。** `$list.Add("{0} {1}" -f $a, $b)` 会被解析成
   `Add(("{0} {1}" -f $a), $b)` —— 逗号先被当成方法参数分隔符，格式串占位符比参数多，
   抛 `Index must be greater than or equal to zero and less than the size of the argument list`。
   正确写法 `$list.Add(("{0} {1}" -f $a, $b))`。

## 2026-12-18 -- 文件索引改为**目录级**：每个目录一份 `_INDEX.md`

**Context**: 上一版做的是**一张平铺总表** —— p2532-hd 的 193 个文件挤在一个 `INDEX.md` 里，
122 KB、**十万 token 量级**。用户指出：*"一个 INDEX 文件的内容太多，包含了路径下所有文件的信息，
一次输入的信息太多，会不会导致输入大量无用信息？关键信息被降权重？"* —— **判定成立**：
真正与当前任务相关的可能只有 3 行，其余全是噪声，注意力被摊薄是必然的。

**What changed**:

- **索引形态：一张平铺总表 → 每个目录一份 `_INDEX.md`**（工程根那份是导航 + 快速定位提示）。
  - 一份索引只列**直属下一层**（本层文件表 + 子目录一行）—— 递归列全部后代会让根索引又变全量。
  - 粒度：**一行职责**；**行数 > 300** 的文件才补第二行内部要点（`<br>` 连接）。
  - 文件名用 **`_INDEX.md`** 不叫 `INDEX.md`：工程里普遍已有 `docs\INDEX.md`（工程文档入口），
    同目录同名会冲突，而且那个是真源文档、不能覆盖。
- **脚本三处改造**：
  | 改动 | 为什么 |
  |---|---|
  | `Test-Excluded` 排除 `_INDEX.md` | 否则索引自己进下一轮扫描，变成永远补不完的"新增文件"缺口，自我扰动 |
  | `Merge` 改为**递归**收各仓所有 `_INDEX.md` | 只读 `<仓库>\INDEX.md` 的话，目录级方案下工作区总表几乎为空 |
  | `Parts` 改为**按目录**切分（`## DIR <目录>` + 「文件名\t行数」） | 产出单位就是"一个目录一份 `_INDEX.md`" |
- **新增 skill `project-file-index`**（MCode + Claude CLI + codex 三端共用同一份）：
  `SKILL.md` + `references/worker-prompt.md`（worker 提示词模板、特殊文件读法表）+
  `references/verify.md`（校验命令、gitignore 字节追加、编码行尾约定）。
- **试点改在 `MCAL_Verify`**（441 文件 / 69 目录）上做 —— p2532-hd 那版是旧形态，不作数。

**规模对照**: 上一版否掉"每目录一份"时算的是**全工作区 37 个仓的 12,412 个目录**；
现在只做 8 个自维护工程，共约 **470 个目录**，量差 26 倍，结论自然不同。

**Why**: 索引的目标是"agent 只读需要的那点信息"。一张总表无论写多细，输入量都是全量；
分目录后一次查找 = 根导航（20~90 行）+ 目标目录（20~125 行）= 40~200 行，小两个数量级。

**Risk**: 单批子 agent 的文件数超过 60 会被 Token Plan 限额截断（实测报错 2056，任务直接 failed）
—— `Parts` 的批数要按**目录数**选，不是按文件数。


## 2026-12-17 -- 新增 `file_index_ps1`：让 agent 一次 grep 就定位到"哪个文件是干什么的"

**Context**: 同一个会话前面已经说明过文档位置和作用，过一段时间再用时又找不到了。
根因是长会话会被压缩成摘要，摘要有损，这类散点最先掉；而"让 agent 逐个读文件"也不现实。

**规模实测（决定了方案）**: 工作区 37 个仓、51,478 个已跟踪文件、12,412 个目录
（`EVA_WP\eva` 一个仓就占 38,699 个文件、`Project\CC\TripPlanner` 占 4,471 个目录）。
按字面"每个文件夹一份 INDEX.md" = 12,412 个新文件进 git，且多数索引的是 `Obj\*.dir\`、
`BrowseInfo\` 这种生成物目录。

**方案反转过一次**: 第一版是脚本用正则抽文件头（Doxygen `@brief` / 厂商模板头 `Description:`）
当"作用"，全量跑 16 秒就出 3,745 行索引 —— 但用户明确否掉：*"机器提取不准确，依赖文档中的自述"*。
文件头注释经常是模板复制或过时版本，按它填出来的索引看着齐全其实不准。
⇒ 改成：**"作用"由 agent 真读代码后写，脚本只做机械的那部分**。

**What changed**:

- **新增 `03_Helper_Libraries/file_index_ps1/`**（`file_index.ps1` + `repos.json` + `roles.json` + `AGENTS.md`）：
  | 模式 | 干什么 | 写哪里 |
  |---|---|---|
  | `Scan` | 扫工程，存清单 + 行数 + 内容指纹（SHA1 前 16 位） | `shared\file_index_scan\`（本机） |
  | `Diff` | 与上次扫描对比，报新增 / 删除 / 内容变更三类缺口 | 控制台（不动任何索引） |
  | `Skeleton` | 打印当前清单的表格骨架 | 控制台 |
  | `Parts` | 把清单切成 N 份，每行「路径\t行数」 | `shared\file_index_parts\`（本机） |
  | `Merge` | 从各仓 `INDEX.md` 拼工作区总表 | `shared\FILE_INDEX.md`（本机） |
  - **脚本永不写 `INDEX.md`**（`Merge` 只拼表）—— 索引正文由 agent 写，是真源。
  - 由此得到**稳定性约束**：索引正文只在 agent 主动改写时变。文件改了、删了、加了 →
    索引一个字不动，只出现在 `Diff` 缺口报告里。指纹按**内容**算，不按 mtime。
  - 只索引**入库**文件；排除构建产物与本机私有目录（`Obj`/`Exe`/`List`/`BrowseInfo`/`OUTPUT`/
    `.metadata`/`.vscode`/`logs`…）与备份目录。
  - **不执行 git commit、不推送、不改 Git 身份。**
- 8 个自维护工程（p2532-hd / p2532_FUSA / MCAL_Verify / DEMO_PJ / Z211\mcu /
  hv160_geely4.0 / BOOT1_PJ / BOOT2_PJ）已建指纹快照；
  白名单式 `.gitignore` 的两个仓（p2532-hd、BOOT1_PJ）补了 `!/INDEX.md` 放行规则
  （**字节追加，原有字节未变**）。

**验证**: `Scan` 全量 8 个仓 3,745 文件约 16 秒；紧接着 `-Mode Diff` 报"无缺口"（指纹链路自洽）；
两个白名单仓 `git check-ignore --no-index -- INDEX.md` 已不再被忽略。

**已知坑（写在这里，别再踩）**:

- `New-Object System.Collections.Generic.List[object]` 会报 "Argument types do not match"
  —— 用 `[System.Collections.Generic.List[object]]::new()`。
- PowerShell 双引号字符串里的 **反引号是转义符**（`` ` `` + `$` 会把 `$` 吃掉），
  markdown 的代码块标记写在双引号字符串里要改用单引号 + `-f`。
- hashtable 不能用 `$h.PSObject.Properties` 枚举键（枚举的是它自己的成员）——
  用 `$h.ContainsKey()` / `$h[$key]`。
- 有的仓同时存在 `README.md` 和 `ReadME.md`：快照存**数组**、比对用**大小写敏感字典**
  （`Dictionary[string,object]` + `StringComparer.Ordinal`），否则撞名或静默吞一个。
- 快照的 mtime 用 ticks（Int64），JSON 往返后类型变了就不能直接 `-eq` 比大小。

## 2026-12-17 -- 新增 DSLogic 逻辑分析仪工具（dslogic profile）

**What changed**:

- **新增 `03_Helper_Libraries/dslogic_tool_py/dslogic_tool.py`**：DSLogic Plus 的采集 / 波形导出 /
  离线协议解码工具，六个子命令 `devices` / `capture` / `info` / `decoders` / `decode` / `selftest`。
  采集走 DSView 的 Python 绑定 `pydsview`，解码走 `sigrok-cli`。
  选这条路是因为两者互补：sigrok-cli **连不上**本机 DSLogic Plus（USB PID_0034 不在它的
  `dreamsourcelab-dslogic` 驱动白名单里，`--scan` 恒为 0 设备），但解码器全集有 131 个；
  pydsview 能认设备、能采能导，但没有解码器 API。所以 pydsview 采集导出 VCD，sigrok-cli 离线解码。
- **新增 `03_Helper_Libraries/dslogic_bat/dslogic.bat`**：项目入口，从 `project.env.bat` 的
  `DSLOGIC_PYTHON` / `DSLOGIC_SIGROK` 槽位取解释器与 sigrok-cli 路径。
  它**直接 call project.env.bat**而不是经 `lib/common.bat`：common.bat 硬性要求 IAR 工具链槽位，
  没有 IAR 构建的工程会被 `exit /b 99` 挡掉，而这个工具是仪器工具，任何工程都要能用。
- **`script_manifest.json` 注册 `dslogic_bat` / `dslogic_tool_py` 与 `dslogic` profile**；
  `SCRIPT_LIBRARY.md` 的 profile 表与目录表同步登记。

**踩过的坑（都写进 per-script AGENTS.md 了）**:

- 阈值电压要用 `Config.VTH`（30072，float，伏）；`Config.THRESHOLD`（30071）是枚举**索引**，
  拿它写 1.65 会把配置写坏。
- 激活设备必须 `ctx.activate_device(handle)`；`ctx.get_device()` 收的是索引，传 handle 必失败。
- `res.num_samples` 在 LOGIC 模式恒为 0，真实样本数是 `len(res.channel_data(0))`。
- `channel_data(pos)` 的 `pos` 是启用通道数组里的位置，不是物理通道号，要按 `res.channel_indices` 映射。
- VCD 的 timescale 必须等于采样周期：sigrok 从 timescale 反推采样率，写错就整体错一个数量级
  （1 MHz 被读成 1 GHz）。`Exporter.to_vcd` 默认 `1ns`，必须显式传。工具因此只接受能整除 1e6 的速率。
- **sigrok 退出码不可信**：解码器启动失败时它仍返回 0，只是 stdout 为空、stderr 有 `ChannelError`。
  工具单独判空输出，并在解码前先 `--show` 核对文件里的通道名，给出"哪个通道不存在、实际有哪些"。
- 字节级输出只能走 `--protocol-decoder-jsontrace`；`-A <annotation>` 各种写法都报 not found。
- 通道绑定必须用完整名 `logic.CHn`；用短名 `CH0` 报 `No channel with name "CH0" found`。
- 16 通道时 1M 样本会空返回，500k 正常；工具按 `8000000 / 通道数` 自动收敛并打印 clamped 提示。

**验证**：真机 DSLogic Plus 上 CH0=PA09 采 1 MHz / 0.2 s，`captured=200704 ok`，
`ch0(PA09) high=0 low=200704 edges=0`（与 J-Link 读 `GPIOA_IN=0` 一致）；
`sigrok-cli --show` 从导出的 VCD 反推出 `Samplerate: 1000000`；合成 SPI VCD 解出 `A5`。

## 2026-12-17 -- dslogic 工具：新增触发采集与波形分析

- **触发采集**：`capture` 新增 `--trigger <ch>=<R|F|1|0|X|C>` 与 `--trigger-pos`。
  用 pydsview 的 `TriggerConfig`（`ds_trigger_*`，设备级全局设置）在 `activate_device()` 之后、
  `capture()` 之前武装；采集后用 `res.trigger_pos` 判断有没有命中，没命中打印
  `WARN trigger ... did not fire`。用途：抓"开机那一瞬"这种一次性波形（先武装，再复位板子）。
- **波形分析**：新增 `analyze` 子命令，解析 VCD，输出每个有变化的通道的 transitions /
  rises / 频率 / 占空比。周期取上升沿间隔的中位数，高电平取每周期高电平时间的中位数，
  采集窗口首尾截断半个周期不会带偏结果。用途：把 DSView 测出的频率/占空比和固件自己的
  DWT 测量值对拍。
- **selftest 从 3 项扩到 4 项**：合成 SPI 解码 / 时基映射 / 合成 PWM 测量（50 kHz、25%）/ 真机采集。
- **文档**：`dslogic_tool_py/AGENTS.md` 同步新增参数、输出、已知问题（触发是全局设置、
  没命中不报错、analyze 按整周期算）、移植清单里的子命令数量。

**Encoding**: `dslogic_tool.py` 保持 ASCII + LF；中文 `.md` 用 UTF-8 BOM + LF。

**Verification**: 离线自检 4/4 PASS（合成 PWM 测量 50 kHz / 25%）；真机自检 4/4 PASS
（DSLogic Plus，CH0 采到 20480 样本），两种方式退出码都是 0，最后一行 `selftest ok`。
**真机触发验证**: 用"先武装、后复位"在 PA9 上做了三轮（`--trigger 0=F` / `0=R` / `0=C`）——
触发确实命中、触发点在缓冲 50%、没命中时采集等到超时；
但 **`R`/`F`/`C` 三者行为一致**（都命中同一个上升沿），已写进 per-script 手册的已知问题。

## 2026-12-16 -- 脚本栈四个真缺陷：空清单、干跑落盘、清单格式漂移、watcher 永不编译

**What changed**:

- **`new_project.bat` 不选 profile 时不再写空清单**：
  `manifest_tools.ps1` 的 Deploy 分支在 `-Profiles` 为空时打印提示与 profile 列表后直接 `exit 0`，
  不再写出一份 `profiles`/`scripts` 都是空数组的 `scripts.manifest`。
  空清单会让 `update_scripts.bat` 进入 Manifest mode 并按 0 个脚本同步，还永远不再回退 legacy 清单。
  `new_project.bat` 的收尾提示也改成按清单是否存在条件打印（无清单时提示用 `--profile` 部署）。
- **`update.bat` 不带 `--apply` 也不再改文件**：
  `manifest_tools.ps1` 的 Sync 用 `if (-not ($answer -match '^(?i)y$'))` 取代
  `if ($answer -notmatch '^(?i)y$')`。`Read-Host` 在没有交互 stdin 时返回 `$null`，
  而 `$null -notmatch '...'` 返回的是**空值**（falsy），原来的 Aborted 分支根本进不去，
  干跑会直接备份并覆盖脚本 —— 违反了 `update_scripts.bat` 的 "Dry-run by default" 约定。
- **`update_scripts.bat`：清单存在但 `scripts` 为空时回退 legacy 清单**：
  先读出清单的 `scripts` 元素个数，为 0 就打 `[WARN]` 并落到 legacy 分支，
  不再按空清单同步 0 个脚本。
- **`.scripts\scripts.manifest` 不再被整文件重排**：
  清单是**入库的共享文件**，但 Deploy 走 pwsh、Sync 走 powershell.exe，
  两者的 `ConvertTo-Json` 缩进与换行都不一样（2 空格 LF vs 4 空格对齐 CRLF），
  于是每次 `--apply` 同步都留下一个"内容没变、整文件变"���假 diff。
  改成由 `Write-ProjectManifest` 写固定版式（2 空格缩进、LF、UTF-8 无 BOM、末尾换行），
  Deploy 与 Sync 共用，同一份内容在两个 PowerShell 版本下逐字节相同。
- **`auto_build_watcher.ps1` 真正监听 `Sources/`**：
  `$watchedDirs` 增加 `Sources`（只增项，原有 5 项保留）；p2532-hd 的源码在 `Sources/`，
  原来的 `app`/`board`/`platform`/`middleware`/`rtos` 一个都不存在，watcher 会静默跳过全部目录。
- **修掉 watcher 的 debounce 作用域 bug（原来 watcher 永远不编译）**：
  `Register-ObjectEvent -Action` 的动作体在自己的作用域里运行，`$script:lastBuild` 在那里读出来是 `$null`，
  `$now - $null` 抛"找不到 op_Subtraction 的重载"把事件动作掐断，`build.bat` 一次都不会被调用，
  而且异常被事件作业吞掉、控制台连报错都没有。debounce 状态改用 hashtable
  （`$watchState`），动作体按非限定名取到、改的是同一个对象，状态能跨事件保留。

**验证**：

- 全新工程不传 `--profile`：`.scripts` 下只有 `agents.imports.txt` 与 `project.env.bat`，不再生成清单；
  带 `--profile iar-jlink,update`：清单 `profiles` = 2 项、`scripts` = 10 项 id，JSON 结构不变。
- 临时工程里跑 `update.bat`：不带 `--apply` 时打印 `Aborted.` 且**没有 backup 目录**、
  脚本与清单 SHA256 均未变；带 `--apply`、交互输入 `y` 两条路径都正常同步。
- 同一份清单分别用 pwsh 7 与 powershell.exe 5.1 写出 → sha 相同；
  新序列化器的输出与 `GD32A511_MCAL_Verify` 已入库的那份逐字节相同（该工程以后同步不会再 churn）；
  `p2532-hd` 的清单一次性归一化后连续同步 sha 不变。
- watcher 在 `p2532-hd` 实跑：输出 `Watch : app, board, platform, middleware, rtos, Sources`；
  用同步过去的同一份文件在隔离沙箱实测，`build.bat` 恰被调用 2 次
  （首次触发、3 秒后再触发，中间那次被 debounce 掉）——修复前是 0 次。

## 2026-12-16 -- J-Link 调用链支持"按序列号选探针"（`JLINK_SERIAL`）

**What changed**:

- **`jlink_run.ps1` 新增 `-SerialNumber`**：非空时透传 `JLink.exe` 的官方批量参数
  `-SelectEmuBySN <SN>`；空值 = 不传（行为与之前完全一致）。
- **`rtt_logger.ps1` 新增 `-SerialNumber`**：透传给 `JLinkRTTLogger.exe` 的 `-USB <SN>`，
  **同时**透传给复位那一步的 `JLink.exe`（`-SelectEmuBySN`）——
  两个工具必须指向同一个探针，否则 logger 挂的和复位用的不是同一支。
- **`flash.bat` / `rtt_logger.bat`**：从 `project.env.bat` 读新的 `JLINK_SERIAL` 槽并透传；
  表头多打一行 `Probe : S/N <sn>`（未配置时打 `auto`），一眼能看出这次选了哪支探针。
- **`jlink_inject.ps1` 一并加 `-SerialNumber`**：它调用同一个 `jlink_run.ps1`，
  不透传的话多探针场景同样会挂（故障注入流程一起卡住）。
- **env 模板**（`06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat`）新增
  `set "JLINK_SERIAL="` 与配套注释段；`new_project.bat` 从这里拷贝模板，新工程自动带上这个槽。
- **文档同步**：两个 helper 的 `AGENTS.md`（参数表 + 已知问题）、
  `05_Documentation\operation_guides\02-project-config.md`（env 字段说明）。

**Why**：

- **多个 J-Link 同时在场时，SEGGER 工具会停下来问"用哪个仿真器"**，
  而脚本给的 stdin 是空文件、没人能回答 ⇒ 进程一直等到超时被杀，
  **日志 0 字节**（stdout 块缓冲，被杀时内容全丢），看起来像"探针坏了"。
- 实测与复现：`GD32A511_MCAL_Verify` 工程，PC 上接两支 J-Link
  （S/N `69403113` = V9 / VTref 3.296V 接板子；S/N `601012352` = V11 / VTref 0V 空），
  `flash.bat --verify` 连挂 4 次、手工单跑 `JLink.exe` 也零输出 + 40 s 超时；
  加上 `-SelectEmuBySN 69403113` 后**立刻**连上并完成烧录 + 读回校验。
  详见该工程 `docs/STATUS.md` §40.7 与 `docs/KNOWN_ISSUES.md`（2026-12-16 记录）。

**踩坑记录（写进 `jlink_run.ps1` 注释）**：

- **stdin 必须是"一个空行"（2 字节），不能是 0 字节文件**。Commander 会打印 `JTAGConf>`
  并把**下一行**读作链位置答案；0 字节 stdin 触发 EOF 后，
  commander 脚本的下一行（`loadfile`）被当成答案吃掉 ——
  **闪存根本没写，但退出码仍是 0**（假成功，极易误判）。

## 2026-12-15 -- `.scripts\` 只入库两个共享清单（脚本副本退出版本库）

**What changed**:

- **`new_project.bat` 的 `.gitignore` 生成逻辑从黑名单改成白名单**：
  原来写 `.scripts/project.env.bat` / `.scripts/reports/` / `.scripts/backup/` 三条黑名单，
  现在写四条 —— `!/.scripts` + `/.scripts/*` + `!/.scripts/agents.imports.txt` +
  `!/.scripts/scripts.manifest`。
  脚本副本是**本机私有安装**（真源在脚本仓），只有工程级的两个共享清单随工程走：
  `agents.imports.txt`（AGENTS.md 生成依据）与 `scripts.manifest`（`update.bat` 的同步依据，
  丢了会静默退回 legacy 硬编码清单）。
  每条规则**逐行** `findstr /X /C:` 精确判重，已有部分规则的工程只追加缺失行。
- **`--private` 分支独立成段**：私有模式仍写 `.scripts/` + `AGENTS.md` 两条黑名单，
  什么都不入库。
- **踩坑修复：cmd 延迟展开会吃掉未配对的 `!`**。脚本主体是
  `setlocal enabledelayedexpansion`，直接 `echo !/.scripts` 写出去的是 `/.scripts`
  —— 白名单**静默失效**。整段 `:GITIGNORE_BLOCK` 已包进 `setlocal DisableDelayedExpansion`，
  别把 `!` 行挪到 `endlocal` 之后。
- **实测**：全新项目 / 预置白名单式 `.gitignore` / `--private` 三场景各跑真实脚本，
  再用真实 `git ls-files` 核对跟踪结果；重复运行不产生重复行。
- **文档同步**：`new_project_bat/AGENTS.md`、`operation_guides/01-new-project.md`、
  `operation_guides/00-quick-start.md`、`README_md/README.md` 统一改成新规则表述；
  `_tracking/PITFALLS.md` 加第 36 条（`!` 被吞的坑）。

## 2026-12-15 -- 新项目里的 AI 怎么选脚本、怎么守规则

**What changed**:

- **`agents_template.md` 新增固定节「11. 自动化脚本与脚本库使用规则」**（不放进 `FILL:MODEL` 占位区）：
  选脚本顺序（先看本项目 `.scripts\` 已有入口 → 需要新能力时先检索脚本库 → 有匹配就移植不重写 →
  没有才新建）、
  规则优先级（本文件 > `.scripts\agents.imports.txt` 内联的团队文档 > 用户级/工作区级 `AGENTS.md` > skill）、
  硬约束（不手改 `.scripts\` 副本、不写死本机绝对路径、不擅自 commit）。
  每个工程 `generate_agents.bat` 生成的 `AGENTS.md` 都会带上这一节。
- **skill `embedded-automation` 的「先检索脚本库」从原则变成可执行步骤**：给出
  `manifest_tools.ps1 -Action Catalog | ListProfiles | Resolve` 的完整命令行、`SCRIPT_REPO_ROOT`
  环境变量与本机默认路径、`references/dependencies.md` 新增 §1b「脚本仓定位」。
  四个宿主（Codex / MiniMax Code / Claude CLI / Claude Desktop）的已安装副本此前是旧版、缺这条规则，
  已用 `install_skills.bat` 重新分发并校验 4 份内容一致。
- **工作区根 `AGENTS.md` 路由表新增一行**：「要新的自动化脚本」→ 先检索脚本库再移植，
  给出 `SCRIPT_LIBRARY.md` / `script_manifest.json` 与检索命令入口。
- **文档纠正与现行 profile 机制冲突的旧描述**：`00-quick-start.md`（项目结构图与"脚本已经帮你做完这些事"）、
  `01-new-project.md`（生成文件清单）、`references/dependencies.md`（项目本地必填文件）、
  `references/script_catalog.md`（`new_project.bat` 条目）统一改为"按 `--profile` 部署"，
  报告套件 / `jlink_device.ps1` 明确为可选 profile。
- **两个实际项目重新生成 `AGENTS.md`**（`GD32A511_MCAL_Verify` / `p2532-hd`）：
  先 `update.bat --apply` 同步新模板，再 `generate_agents.bat` 重生成，
  §10/§11 到位且已填的模型段落逐字保留（diff 63 行全为新增，无删除）。

## 2026-12-15 -- 验证与排查规程进 AGENTS 模板 + jlink_inject 故障注入 helper

**What changed**:

- **`agents_template.md` 新增固定节「10. 验证与排查规程」**（不放进 `FILL:MODEL` 占位区）：
  验证分两档（短跑 ≤30 s 只看行为行 / 长跑才看结论行）、上板前判据四问（瞬时量 /
  极性反相 / 回读不可得 / 采样相位锁死）、故障注入用 `jlink_inject.ps1`、攒批编译、
  勘察笔记落 `docs\NOTES.md`、长抓取后台化。每个工程 `generate_agents.bat` 生成的
  `AGENTS.md` 都会带上这一节。
- **新增 `03_Helper_Libraries/jlink_inject_ps1/jlink_inject.ps1`（配套 `AGENTS.md`）** ——
  参数化运行时故障注入：`-Addr -Value -AtMs -Reset` 生成 Commander 脚本、调同目录
  `jlink_run.ps1` 带硬超时执行，写完回读一次。`script_manifest.json` 已加 `jlink_inject`
  条目（`requires: ["jlink_run"]`）与 `jlink-inject` profile；`update_scripts.bat` 的
  legacy 同步清单补上 `lib\jlink_inject.ps1`（18 个文件）。
- **`project_docs_scaffold` 新增两份文档模板**：`PRECHECK_CHECKLIST.md`（判据四问卡片）、
  `NOTES.md`（`文件:行号 → 结论` 读码笔记），并加进 `scaffold_project_docs.ps1` 的
  `$TemplateNames`（五份 → 七份）。

## 2026-12-15 -- agent CLI 适配与模板同步/配置修复

**What changed**:

- **新增 `03_Helper_Libraries/agent_cli_ps1/agent_cli.ps1`（配套 `AGENTS.md`）** —— 按当前 harness
  自动选择 CLI：MiniMax Code → `mcode exec --cwd ... --prompt-mode coding`、Codex → `codex exec ... -s <sandbox>`、
  Claude → `claude -p ...`（workspace-write 时 `--permission-mode acceptEdits`）、DeepSeek Harness → `dsh headless`。
  支持 `AGENT_HARNESS` / `AGENT_BIN` 覆盖；通过 env 标记 + 父进程链识别当前 harness，识别到后不静默换 harness。
- `fix_build.bat`、`generate_agents.ps1`、`weekly_report.ps1`、`monthly_report.ps1` 改为经 `lib\agent_cli.ps1`
  调用当前 agent；`generate_agents.bat` 的 `--codex` 改为 `--agent`，周报/月报 `--no-codex` 改为 `--no-agent`；
  脚本内通用的 Codex 措辞/临时文件前缀统一改为 agent（仅保留真实 harness 名、`.codex\skills` 等实际路径）。
- **同步缺口修复**：`update_scripts.bat` 受管清单补上 `auto_build_watcher.ps1` 与 `lib\agent_cli.ps1`（共 24 个文件）；
  `new_project.bat` 增加 `lib\agent_cli.ps1` 部署，并在缺失时从 `05_Documentation/templates/agents.imports.txt`
  创建 `.scripts\agents.imports.txt`；`update.bat` 运行前 `pushd` 到项目根，不再依赖调用方 `%CD%`。
- **缺陷修复**：`rtt_logger.bat` 的 `--reset` 提示行 `)` 转义为 `^)`；避免提前闭合 `if` 块导致
  `--reset-wait` 脱离条件打印。示例工程 `06_Project_Examples/.../fix_build.bat` 同步新实现并补 `lib\agent_cli.ps1`。
- 文档：`fix_build` / `generate_agents` / 周报月报 / `update_scripts` / `new_project` 的 AGENTS.md 与操作指南
  同步新参数、依赖与 `agent_cli.ps1` 说明。
- **默认部署清单精简**：`new_project.bat` 与 `update_scripts.bat` 不再默认部署
  `daily_report.bat`、`weekly_report.*`、`monthly_report.*`、`lib\jlink_device.ps1`
  （受管文件 24→17、模板源 28→21）；报告套件与 `lib\jlink_device.ps1` 的源文件仍保留在模板仓作为可选工具。
  `rtt_viewer_bat/`（`rtt_viewer.bat` + `AGENTS.md`）已从模板仓整目录移除，相关 MANIFEST / skill / 操作指南引用同步清理；
  实时查看 RTT 直接用 `JLinkRTTViewer.exe`，录日志用 `rtt_logger.bat`。
  `generate_agents.ps1` 生成的 RTT 说明与 `flash.bat` 注释同步去掉对已删除脚本的引用。
- **manifest/profile 部署方案落地**：新增根 `script_manifest.json`（`scripts` + `profiles` + `requires` 依赖闭包）
  与 `02_Template_Management/script_manifest_tools/manifest_tools.ps1`（`ListProfiles` / `Resolve` / `Deploy` / `Sync`）。
  `new_project.bat` 改为按 `--profile <name[,name...]>` 部署（支持 `--list-profiles`；**不传 profile 时不部署任何脚本**，
  只准备 env / agents.imports / AGENTS.md / .gitignore / RTT sidecar）并写 `.scripts\scripts.manifest`；
  `update_scripts.bat` 检测到 `scripts.manifest` 时按清单同步（只同步已选脚本及依赖闭包，未选脚本不会被加回），
  旧项目无 manifest 时继续走 legacy 硬编码清单。并发新增的 `jlink_inject.ps1` 已纳入 manifest
  （profile `jlink-inject`，`requires: ["jlink_run"]`）。
- **AI 脚本库治理**：新增 `SCRIPT_LIBRARY.md`（AI 检索/复用流程、可复用准入条件、profile 与 25 个可移植脚本统一目录）；
  `script_manifest.json` 为每个脚本补 `description`；`manifest_tools.ps1` 增加 `-Action Catalog` 检索全部脚本；
  根 `AGENTS.md` 与 `embedded-automation` skill 明确“先检索脚本库→有则按 manifest/profile 移植、无则新建并可复用者必须上收起
  入库（需 per-script AGENTS.md、manifest 登记、统一文档说明、可复用性审查、验证通过）”。

## 2026-12-14 -- 新增 `iar_debug_state_ps1`：让 IAR 调试会话状态不再污染暂存区

**Context**: 每次拉下工程、用 IAR 打开并调出 Call Stack / Registers / Live Watch / Locals 窗口，
暂存区就冒出一批"变化"；拉代码之后还得把调试配置重新调一遍。

**根因（本地实测，不是猜的）**:

- IAR 打开工程就会重写 `<工程>\EWARM\settings\` 下的调试会话文件；开调试窗口还会重写 `*.dbgdt`
  （`<WindowStorage>` 里就是 `WIN_LOCALS` / `WIN_QUICK_WATCH` / `WIN_REGISTER_*`）。
- 这些文件里写的是**每个人自己的机器信息**（IAR 安装路径、源码浏览路径、窗口位置），
  却被 git 跟踪着 → 一开工程就"变化"；别人提交的新版本 pull 下来还会覆盖本地配置。
- 实测排除掉的两个"伪解法"：`core.autocrlf=true` / `input`、`.gitattributes` 的 `text=auto eol=lf`
  **都治不了** —— IAR 用 CRLF 重写后 `git status` 照样报"已修改"（`git diff` 却是空的）。
  只有让文件**脱离索引**才是可靠解法。

**What changed**:

- **新增 `03_Helper_Libraries/iar_debug_state_ps1/iar_debug_state.ps1`** —— 移出 IAR 调试会话状态的
  唯一实现（配套 `AGENTS.md`）。三种模式：
  - `Report`（默认，只看不改）：报哪些文件属于调试会话状态、还跟踪着吗、忽略规则够不够。
  - `Apply`：备份 → 补 `.gitignore` 规则 → `git rm --cached`（文件留在磁盘上）。
  - `Local`：**只在本机**用 `git update-index --skip-worktree` 藏起来 + 写 `.git/info/exclude`，
    给改不了仓库的别人的仓用。
  - 判定表（按扩展名）：`*.dbgdt` `*.dnx` `*.wsdt` `*.crun` `*.reggroups`
    `*.cspy.bat` `*.cspy.ps1` `*.jlink` `*.xcl`。
  - 忽略规则够不够，用**探针路径**判（造一个不存在的 `EWARM/settings/__iar_probe__.<ext>` 丢给
    `git check-ignore`），不看已跟踪文件 —— 老文件可能早就移出索引，但规则仍缺着。
  - `.gitignore` 追加时**沿用原文件编码**（UTF-8 / GBK 都试），避免中文注释变乱码。
  - 脚本**不执行 commit**、不推送。
- `02_Template_Management/project_docs_scaffold/scaffold_project_docs.ps1` —— 新工程接入时
  **自动带上**同一套 IAR 规则块（`Add-GitignoreRules` 新增 `-Blocks` 参数，靠块首行标记做幂等）。

**验证**:

- 临时 bare remote 实测：`git rm --cached` 之后，本地那份文件**不会被后续 `git pull` 删掉**
  （含"远端删除该文件"的情况）→ 本地调试配置能留住。
- 四个仓实测（`BOOT1_PJ` / `BOOT2_PJ` / `Z211\mcu` / `hv160_geely4.0`）：
  移出跟踪 77 个文件 + 补 `.gitignore` 规则后，**模拟 IAR 重写 `.dbgdt`，`git status` 不再出现任何相关条目**。
- 脚手架连跑两次，IAR 规则块只写一遍（1532 字节不变）。

**已知坑（写在这里，别再踩）**:

- `.gitignore` 对已跟踪文件无效，老文件必须 `git rm --cached` 才真正出库。
- `Local` 模式的 skip-worktree：别人提交了这些文件的新版本时，本机 `git pull` 会报
  "本地改动会被覆盖"，先 `git update-index --no-skip-worktree <文件>` 再 pull。
- `*.xcl` 一网打尽（cspy 配置 + BrowseInfo 中间文件）。同一个仓里还跟踪着 `.o` / `.pbi` / `.map` /
  `.hex` / `.ninja*` 的话，**重新编译一次照样会让暂存区变化** —— 那是构建产物清理，不归本脚本管。

## 2026-12-14 -- 根治 `update.bat` 的本机硬编码路径；回流两个漂移的脚本

**Context**: 排查"新工程会不会带硬编码路径"时发现两个真问题：

1. `02_Template_Management/update_bat/update.bat`（`new_project.bat` 拷给每个新工程的那份）
   把 `TEMPLATE_DIR` 写死成 `D:\working_file\WorkSpace\scripts\...` —— 只在这台机器上成立。
   别人 clone 工程后跑 `.scripts\update` 直接 `[ERROR] Template not found`，脚本分发能力失效。
   （`_tracking/TODO.md` 里挂过这条待办，但描述的路径是更早的 `C:\Users\25237\Documents\Codex\...`，
   已经过期。）
2. 脚本仓与工程内的副本漂移：`rtt_conf_check.ps1` 整个目录**没入库**
   （`new_project.bat:73` / `update_scripts.bat:130` 都引用它 → 别人 clone 脚本仓后
   建工程会报 `Required template file missing` 直接中止）；`generate_agents.ps1` 则在
   MCAL_Verify 里多了一条 MCAL 红线、没回流到真源。

**What changed**:

- `02_Template_Management/update_bat/update.bat` —— **去掉全部本机路径**，改成
  **自动发现**：从自身所在目录（`<工程根>\.scripts\`）逐级向上找第一个满足
  `<祖先>\scripts\<仓库名>\02_Template_Management\update_scripts_bat\update_scripts.bat`
  的祖先目录（那就是工作区根），再调 `update_scripts.bat`。
  - 跨深度可用：`<根>\Project\<厂商>\<工程>\`（4 层）与 `<根>\Project\<厂商>\<系列>\<工程>\`（5 层）都实测通过。
  - `TEMPLATE_DIR` 环境变量仍然优先，可覆盖自动发现的结果。
  - 找不到时报明确的 `[ERROR]` 并给出 `set TEMPLATE_DIR=...` 的用法，退出码 1。
  - **坑**：父目录推导必须用 `%%~fI`，不能用 `%%~dpI` —— 后者会**多跳一层**，
    5 层深的工程会被跳过工作区根（`D:\working_file\WorkSpace\Project\XTD\JAC_p2532\p2532-hd\.scripts\`
    一路跳到 `D:\working_file\`）。盘根时 `%%~fI` 形如 `D:\`（带尾斜杠），用
    `%_DRV%\` 比较来判顶，否则会死循环。
- `02_Template_Management/update_bat/AGENTS.md` —— 同步重写：讲清自动发现规则、
  覆盖方式、以及**为什么它不能进 `update_scripts.bat` 的同步清单**
  （它是调用者本身，cmd 运行时占用着这个文件，覆盖必然失败）。
- `03_Helper_Libraries/rtt_conf_check_ps1/rtt_conf_check.ps1` —— 回流 MCAL_Verify 那份：
  合流重复的双语文件头（中文快速使用手册 + "为什么需要这个检查"的原理），
  编码统一成 UTF-8 BOM + LF；**整个目录纳入版本控制**（原先只有工作区里有，
  别人 clone 不到）。
- `02_Template_Management/generate_agents_bat/generate_agents.ps1` —— MCAL 红线改成
  **按工程条件生成**：只有工程根下确实有 `Mcal/` 或 `SafLib/` 目录时才加，
  免得非 MCAL 工程背一条用不上的规则。同时在原红线后面加一条：
  **MCAL 确需改动必须写进本工程 `docs\KNOWN_ISSUES.md`**（现象 / 根因 / 为什么配置绕不开 /
  改了什么 / 验证证据），没留痕视为未完成。
- `_tracking/TODO.md` —— 收掉"决定是否移除 `update_bat/update.bat` 包装"那条
  （已按"自动发现机制"根治，描述里的路径本就过期）。

**Verified**:

- `update.bat` 四份（脚本仓真源 + `p2532-hd` + `p2532_FUSA` + `GD32A511_MCAL_Verify`）
  逐字节一致，SHA256 `82B3FF85...`。
- 三个工程跑 `.scripts\update.bat` 均自动定位到模板仓（4 层 / 5 层深度都验过）。
- 三个工程跑 `.scripts\update.bat --apply` 后，`.scripts` 与脚本仓真源**逐文件一致**。
- 重新生成 `AGENTS.md`：MCAL_Verify 与 p2532_FUSA（有 `Mcal/`）带上两条 MCAL 红线，
  p2532-hd（无 `Mcal/`）不带。

## 2026-12-09 -- 新增 project_docs_scaffold：把新工程接进工作区文档体系

**Context**: 工作区（`D:\working_file\WorkSpace`）已经有一套"工程真源 + 派生视图 + 规范正本"的
文档体系（见 `docs/KNOWN_ISSUES_FORMAT.md` 与工作区总纲 §10），但**新工程接入全是手工活**：
建 `docs\`、写四份文档、补 `.gitignore`、`git init`、在工作区 `AGENTS.md` 登记路由表、
跑聚合脚本 —— 任何一步漏了，后面就会漂移。新工程一多，人工就不可靠了。

**What changed**:

- 新增 `02_Template_Management/project_docs_scaffold/`：
  - `scaffold_project_docs.ps1`：接入实现。校验工作区根（必须同时含 `Project\` 与 `shared\`）→
    建 `docs\` → 写五份文档骨架 → 往 `.gitignore` 补 `/AGENTS.md` 与 `/docs/UM-*.pdf` →
    `git init` → 在工作区 `AGENTS.md` 工程路由表加一行 → 在工作区根跑聚合脚本刷新派生视图。
    默认全量执行，`-DryRun` 只报告计划。
  - `audit_project_docs.ps1`：入库自查（工作区总纲 §9 的可执行版本）——绝对路径、
    工程外相对路径、相对链接死链、聚合幂等。**只读**。
  - `templates/`：五份文档骨架（`INDEX` / `STATUS` / `DECISIONS` / `KNOWN_ISSUES` /
    `WRITEBACK_RULES`）。
  - `AGENTS.md`：目录说明。
- 模板 `KNOWN_ISSUES.md` 里**不放 `###` 开头的示例行**：聚合脚本把每条 `###` 行都当条目，
  **不跳过注释块和代码块**。条目骨架示例只放 `WRITEBACK_RULES.md`（脚本不解析它）。
- 自查脚本的"工程外相对路径"扫描**排除已带归属说明的合法写法**（占位 + 归属说明 /
  派生视图声明），否则工作区总纲 §3.1 允许的写法会被误报。
- 自查脚本用 `git ls-files --cached --others --exclude-standard` 取文件：
  **刚接入、只 `git init` 过还没 commit 的工程也有内容可查**。
- `05_Documentation/agent_integration/skills/embedded-automation/`：
  `SKILL.md` 与 `references/mcp_tools.md` 加 `scaffold_project_docs` / `audit_project_docs`
  两个 tool 的路由与参数契约；已用 `install_skills.ps1` 分发到 4 个 Agent 平台。
- MCP 插件 `tools/myself_mcp/mcp-automation-stack`（**独立仓，非本仓**）：
  新增 `scaffold_project_docs` / `audit_project_docs` 两个 tool 作**薄壳**，
  实现仍在本仓（该仓有远端，跨公司/家同步；插件仓没有远端）。

## 2026-12-03 -- new_project.bat 不再生成重复的 rtt\ stub（RTT sidecar 条件生成）

**Context**: `GD32A511_MCAL_Verify` 里同时躺着 `rtt\`（`segger_rtt_stub.{h,c}` +
`rtt_config.h`，被 gitignore、没进 `.ewp`、无源码引用）和 `app\Rtt\`（官方 SEGGER RTT 4 个
文件，已登记进 `.ewp`、编进镜像）。`rtt\` 是 `new_project.bat` 无条件生成的 sidecar，
`app\Rtt\` 是后来按手册手动集成的官方实现 —— 两条来源各自都对，叠加即重复。
顺带确认：`mcp-automation-stack` 只读 `.scripts\project.env.bat` 并执行 `.scripts\*.bat`，
不生成任何目录，不是这两个目录的来源。

**What changed**:

- `02_Template_Management/new_project_bat/new_project.bat`:
  - 生成 RTT sidecar 前先探测官方实现：`for /d` 扫 `app\*\SEGGER_RTT.h`，再查
    `rtt\SEGGER_RTT.h`；命中就打印 `[SKIP] Official SEGGER RTT already integrated: <path>`，
    跳过 `rtt\` 与 `app_rtt_log.h`。新增 `--force-rtt-stub` 覆盖该行为。
  - `.gitignore` 的 RTT 规则改为**仅在实际生成 sidecar 时**写入，且用 `/rtt/`、
    `/app_rtt_log.h` 锚定仓库根 —— 裸 `rtt/` 在 Windows 大小写不敏感下会连 `app\Rtt\`
    一起忽略，把官方源码挡在仓库外。
- `05_Documentation/operation_guides/11-flash.md`:
  - 删掉"把官方 `SEGGER_RTT.h`/`.c` 放进 `rtt\` 覆盖 stub"这条错误指引，改成放进
    **参与编译**的目录（如 `app\Rtt\`）+ `.ewp` 登记 + include path，并写明不要与 `rtt\` 并存。
  - 部署表和"一次性移植命令"统一到项目根 `rtt\`，明确禁止 `app\rtt\`（会与 `app\Rtt\` 合并）。
- `05_Documentation/templates/AGENTS.md`、`02_Template_Management/new_project_bat/AGENTS.md`：
  同步判据、`--force-rtt-stub` 与 `.gitignore` 锚定规则，并加烟囱测试步骤。
- `_tracking/PITFALLS.md`：新增 entry 35，记录"stub 与官方 RTT 并存"的成因与防法。

**验证**:

- 三个临时项目实测：空项目生成 `rtt\` 三件套 + `/rtt/` 规则；含 `app\Rtt\SEGGER_RTT.h`
  的项目打印 `[SKIP]`、不生成 `rtt\` / `app_rtt_log.h`、`.gitignore` 不写 RTT 规则；
  加 `--force-rtt-stub` 恢复正常生成。
- 另测 `rtt\SEGGER_RTT.h`（旧布局）同样被识别，且不会被 stub 覆盖。

## 2026-10-29 -- agent 集成：脚本栈变成 agent 可自主调用的工具（skill 路由 + 薄 MCP 壳）

**Context**: 用户想让 Codex、Claude Code（本机两者都跑 MiniMax-M3）在收到自然语言需求时
**自己判断该不该用、用哪个**本仓库的工具，而不是人手敲命令。本机已有两块可复用资产：
`mcp-embedded-flash`（Python MCP + 集中的流程主文档 `AGENTS.embedded-loop.md`），
以及各 agent 的 skill 机制（Codex `~/.codex/skills`、Claude `$CLAUDE_CONFIG_DIR/skills`）。

**What changed**:

- **Skill 源**（新增 `05_Documentation/agent_integration/`）：
  - `skills/embedded-automation/SKILL.md` —— frontmatter 的 description 承载"该不该用"
    （IAR 编译 / 烧录 / 校验 / RTT 日志 / 报告 / 初始化项目等中英文触发词，并声明
    "串口日志流请用 embedded-flash"），正文是按**功能类型**分五类的路由表
    （构建 / 烧录 / 观测 / 报告 / 工程引导），每类给命令、成功判据、退出码语义和硬约束
    （探针互斥、需板在位）。
  - `skills/embedded-automation/references/script_catalog.md` —— 全量入口脚本分类登记
    （**唯一分类来源**，改分类必须与 SKILL.md 同步）。
  - `skills/embedded-automation/references/mcp_tools.md` —— MCP tool 的参数契约与失败码速查。
  - `skills/embedded-automation/references/dependencies.md` —— 新项目用这套工具的依赖清单：
    skill 本身零依赖，项目侧要装脚本栈 + 填 env，MCP 可选，附换机器检查清单。
  - `install_skills.bat` / `.ps1` —— 幂等分发到 Codex、Claude CLI、Claude Desktop、agents
    四处。本机**没有建符号链接的权限**，实际用复制（`-Mode Copy` 为默认）。
- **MCP 薄壳**（新增独立仓库
  `D:\working_file\WorkSpace\tools\myself_mcp\mcp-automation-stack\`）：
  Python + `mcp` SDK + uv + pytest，工程约定与 `mcp-embedded-flash` 完全对齐
  （`types.Tool` 手写 schema、`{"success":...}` 返回、统一错误信封
  `{code, category, message, details}`、`src/` 布局）。
  三个 tool：`build_project` / `flash_project_image` / `capture_rtt_logs`。
  - **不引入第二个项目配置**：直接读项目自己的 `.scripts\project.env.bat`。
  - **薄壳**：底层只调现有 `.scripts\*.bat`，不复制任何脚本逻辑。
  - `mode` 不含 `flash`：编译与烧录分两次调用，避免绕过 verify 参数。
  - 与 `mcp-embedded-flash` 的分工写进 skill 与文档：烧录→本 server，串口流→embedded-flash。
- **注册**：Codex `~/.codex/config.toml` 加 `[mcp_servers.automation-stack]`；
  Claude Code 用 `claude mcp add automation-stack -s user -- ...\run-server.cmd`。
  `run-server.cmd` 是包装器，因为 `claude mcp add` 拒绝以 `--` 开头的参数。
- **分发目标修正**：最初同时分发到 `~/.codex/skills` 和 `~/.agents/skills`，
  而 Codex 两个目录都扫 → skill 列表里出现**两条**同名 skill。
  已去掉 `~/.agents/skills` 这一层（一个 skill 只放一层，见 PITFALLS 32）。

**验证**：

- `uv run pytest` —— 23 passed（env 解析、bat runner、三个 tool 的返回映射）。
- 实机冒烟（`p2532-hd`）：`build_project` → `warnings=2`（=基线）、`errors=0`、
  `gate_passed=true`；`flash_project_image(verify=true)` → `device=YTM32B1MD14G0MLHT`、
  `verified=true`；`capture_rtt_logs(duration_s=8)` → 1258 B 实板日志。
- MCP 端到端：客户端 initialize → 列出三个 tool → 实际调用 `capture_rtt_logs` 成功。
- 分发：四端 `SKILL.md` + `references/` 结构完整。
- **Claude 实测能发现该 skill**：一句自然语言提问，模型直接答出 skill 的 description 前 40 字。

## 2026-10-29 -- RTT 日志改用官方 RTT Logger（撤掉固件里的 8 KB RAM 日志区）+ 清掉 cmd 回跳 goto

**Context**: 用户指出 RTT Viewer 自带的 logging 本来就能落盘，不该在固件里再开一块缓存占 RAM。
复核后确认：RTT Viewer 7.86b 的 logging 只有 GUI 菜单（`Terminal → Logging → Start Terminal Logging`），
文件名只存在 `JLinkRTTViewerSettings.ini` 的 `[Logging]` 段里，**没有命令行开关**；
但同一个 J-Link 软件包里还有 `JLinkRTTLogger.exe`（RTT Logger），它就是官方"RTT 落盘"的命令行工具。

**What changed**:

- **应用侧（`p2532-hd`）**：`app\Cluster\Communication\printf.c` / `printf.h`
  - 删掉上一条 entry 引入的 `g_LogStore`（16 字节头 + 8 KB 环形缓冲）和 `LOG_STORE_Clear()`；
    `PRINTF` 现在只往 RTT / UART2 送，固件侧零额外 RAM。
  - `.map` 里已查不到 `g_LogStore` 符号。SEGGER RTT 自带的 1 KB 上行缓冲保留
    （那是 RTT 协议必需的，调试器靠它读数据，不是额外缓存）。
- **仓库侧**：
  - 新增 `03_Helper_Libraries\rtt_logger_ps1\rtt_logger.ps1`：起 `JLinkRTTLogger.exe`，
    限时录制，从它自己的 stdout 判断"连上没 / 有没有数据"（`Searching for RTT Control Block...OK.`、
    `Output file:`、`Data written:`）。
  - 新增 `01_Build_Automation\rtt_logger_bat\rtt_logger.bat`：用户入口，
    输出 `logs\rtt_<ts>.log`；参数 `--duration` / `--channel` / `--out`。
  - 删除 `01_Build_Automation\log_dump_bat\` 和 `03_Helper_Libraries\jlink_memdump_ps1\`
    （RAM 读回方案整体废弃）；`new_project.bat` / `update_scripts.bat` 的显式清单同步替换。
  - `project.env.bat` 模板新增 `JLINK_RTT_LOGGER` / `RTT_CHANNEL` / `RTT_LOG_DURATION` / `RTT_LOG_DIR`。
- **cmd 脚本稳健化**（同一轮发现的真 bug，见 PITFALLS 23–26）：
  - `update_scripts.bat --apply` 报 `The system cannot find the batch label specified - PARSE_ARGS`
    —— cmd 的**回跳** `goto`（标签在当前行之上）在特定字节偏移下会找不到标签。
    所有模板脚本的参数解析改成 `for %%A in (%*) do (...)`，重试循环改成 `for /l`，
    `build.bat` 的 `:DONE` 收尾标签挪到文件末尾（让所有 `goto :DONE` 变成前跳）。
  - `fix_build.bat` 的 `echo ... attempt(s).` 在 `for` 块里被 `)` 提前闭合 → 改文案。
  - `findstr /R` 没有 `^`/`$` 锚点 → 月报/日报的日期匹配从来没生效过 → 改用 `\<` `\>`。
  - `for %%A in (%*)` 的 `%%A` 保留引号 → 取值一律改用 `%%~A`。
- **文档**：`11-flash.md`（落盘方案改写）、`00-quick-start.md`（新增命令与配置项）、
  `10-helper-scripts.md`（新增 `rtt_logger.ps1`）、`MANIFEST.md`、
  `rtt_viewer_bat/AGENTS.md`；新增两个 per-script 手册。
- **示例目录**：`06_Project_Examples/YTM32B1MD1_FlexCAN/` 下的脚本副本同步成模板
  （`build.bat` / `fix_build.bat` / `lib\common.bat`），并补上同步后 `build.bat`
  会引用的 `lib\iar_log_check.ps1` / `lib\prune_logs.ps1`。全仓库已无回跳 goto。

**验证**（`p2532-hd` 实板）：

- 编译：2 warning / 0 error（基线 2 / 0）→ 门禁通过，exit 0；`.map` 里没有 `g_LogStore`。
- 烧录：`flash.bat --verify` → `[OK] Verify passed.`（读回比对 1.625 s），exit 0，无弹框。
- 抓日志：`rtt_logger.bat --duration 12` → `logs\rtt_20261029_113504.log`（1846 B），
  内容是实板真实输出（`p2532-hd boot: RTT channel 0 ready` / `[SAFLIB] SafLib Runtime Test: ...` /
  实时 `FUEL_*`、`POWER_STATE`），exit 0。
- 脚本回归：`build.bat build`、`flash.bat --verify`、`fix_build.bat 1`、
  `daily_report.bat --append "..." 2026-01-01`、`weekly_report.bat --no-codex --from ... --to ...`、
  `monthly_report.bat --no-codex 2026-01`、`rtt_logger.bat --duration 6 --out ...` 全部 exit 0。

## 2026-10-29 -- 实板打印数据落盘：应用侧 RAM 日志区 + log_dump.bat

**Context**: 用户选了方案 B —— "应用端落盘"，让测试中实板的打印数据能变成主机上的文件，
而不是只在 RTT Viewer 窗口里滚。板上没有 FAT/SD 文件系统，内部 flash 的分区归 bootloader 和
升级流程管（`EWARM\FLASH\List\JAC_P2532.map` 的 PLACEMENT SUMMARY 里 IVT / BSS / CODE_RAM
都是按 bootloader 约定摆的），所以日志只能放 RAM。

**What changed**:

- **应用侧（`p2532-hd`）**：`app\Cluster\Communication\printf.c` / `printf.h`
  - 新增全局日志区 `g_LogStore`（`log_store_t`：16 字节头 magic/length/overflow/start
    + 8 KB 环形缓冲），`PRINTF` 的每个字节除了送 RTT/UART2，也写一份进去。
  - 环形缓冲：写满后覆盖**最旧**的字节，保留最近的日志（`overflow` 记录被覆盖的字节数）。
  - 符号必须是全局的，`static` 不会出现在 IAR 的 `.map` 全局符号表里，主机就找不到地址。
- **仓库侧**：
  - 新增 `03_Helper_Libraries/jlink_memdump_ps1/jlink_memdump.ps1`：按 `.map` 里的符号
    找地址和大小，用 J-Link 的 `savebin` 把那段内存读回来，按环形缓冲拼回顺序、去掉 NUL，
    写成 UTF-8 文本。
    **坑**：`SaveBin` 的长度参数按**十六进制**解释（传 `8208` 会读 `0x8208` = 33288 字节）。
  - 新增 `01_Build_Automation/log_dump_bat/log_dump.bat`：用户入口，输出 `logs\log_<ts>.txt`。
  - 部署链路：`new_project.bat` / `update_scripts.bat` 的显式清单加入
    `lib\jlink_memdump.ps1` 和 `log_dump.bat`；`.gitignore` 增加 `logs/`。
  - 文档：新增两个 per-script 手册；更新 `11-flash.md`（"把实板打印数据落成文件"）、
    `MANIFEST.md`。

**验证**（`p2532-hd` 实板）：应用改完 → 编译（2 warning / 0 error，门禁通过）→ 烧录（exit 0，
读回比对 1.594 s）→ `.scripts\log_dump.bat` → `logs\log_20261029_110054.txt`，
内容是实板真实输出（开头 `[SAFLIB] SafLib Runtime Test: Start ...`，结尾实时 `FUEL_*` /
`POWER_STATE`），退出码 0。
## 2026-10-29 -- build.bat 编译质量门禁（不许新增 warning）+ 修掉失效的标签调用

**Context**: 用户要求 build 脚本按"改动前 vs 改动后"的 warning / error 数判定成败：
`X2 > X1 || Y2 > 0` 即失败，要一直修到 `X2 <= X1 && Y2 = 0`。
顺带发现 `build.bat` 每次都打印 `The system cannot find the batch label specified -
CHECK_NINJA_LOCK` —— 残留 ninja 检测那个子程序**从来没执行过**（加进去就坏，两个真实项目都复现）。

**What changed**:

- 新增 `03_Helper_Libraries/iar_log_check_ps1/iar_log_check.ps1`：读 IAR 日志末尾的
  `Total number of warnings: N` / `Total number of errors: N`，和基线比对。
  不通过时打印新增 warning 原文，并给出该抄进配置的基线行。退出码 0/1/2（2 = 日志里没有汇总行）。
- `01_Build_Automation/build_bat/build.bat`：
  - IAR 退出码 0 之后跑质量门禁；不通过则退出码 **5**（编译错误仍是 1，`.ewp` 缺失 3，ninja 锁 4）；
  - `clean` 模式没有汇总行，跳过门禁；
  - **残留 ninja 的检查改为内联**，不再用 `call :CHECK_NINJA_LOCK`（那个调用在 cmd 里找不到标签）；
    `call :PRUNE_LOGS` 也改成 `goto` 流程，这个文件里不再有 `call :label`。
- 配置新增 `IAR_WARN_BASELINE` / `IAR_ERROR_BASELINE`（默认 0 / 0 = 不许新增 warning、error 必须为 0），
  写进 `06_Project_Examples` 的 env 模板。
- 部署链路：`new_project.bat` / `update_scripts.bat` 的显式清单加入 `lib\iar_log_check.ps1`。
- 文档：新增 `iar_log_check_ps1/AGENTS.md`；更新 `build_bat/AGENTS.md`（判据 + 退出码表 +
  "别在这里用 `call :label`"）、操作指南 `03-build.md`（质量门禁段）、`02-project-config.md`、
  `00-quick-start.md`、`codex_prompt_library.md`（自驱流程里退出码 5 同样要修）、`MANIFEST.md`。
- `_tracking/PITFALLS.md` 加 entry `22. cmd 的 call :label 在长文件里会找不到标签`（含全部实测条件）。

**验证**（`p2532-hd`，该工程当前 2 warning / 0 error）:
- 基线 2 → `[iar] warnings: 2 (baseline 2) errors: 0 (baseline 0)` + `[OK] Build succeeded.`，退出码 0；
- 基线 0 → `[FAIL] New warnings: 2 > 0` + 两条 warning 原文 + `[HINT]` 基线行，退出码 **5**；
- `call :label` 的报错消失，ninja 残留检测恢复生效。
## 2026-10-29 -- RTT Viewer 取日志实测通过 + 私有模式（生成物全部留在本地）

**Context**: 用户要求验证 `rtt_viewer.bat` 能否正常取日志（测试项目 `p2532-hd`，MCU 上电在跑、
手动已确认能打印），并追加两条要求：实际项目里本套工具生成的东西**一律不进版本库**（用途是
个人定制的私有调试脚本）；复核最新文档与注释是否都更新到了。

**What changed**:

- **实测 RTT 取日志（`p2532-hd`）**：先 `new_project.bat` 装脚本，`project.env.bat` 里
  `JLINK_DEVICE` 填精确名 `YTM32B1MD14G0MLHT`。`.scripts\rtt_viewer.bat` 退出码 0，
  Viewer 自动连接、控制块自动定位，终端 0 出现实时数据
  （`FUEL_TAR_STEPS` / `POWER_STATE` / `Can2_Tx_Log.mailbox_all_full_cnt` 计数持续增长），
  状态栏 "RTT Viewer connected."。项目侧本来就是官方 `SEGGER_RTT.{h,c}`（`app\Main\`），
  控制块符号 `_SEGGER_RTT` 在 `0x1fff'bd68`，`SEGGER_RTT_Init()` + channel 0。
- **新发现：RTT Viewer 只认精确的 device 名**。`--device YTM32B1MD14G0MLHT` 静默连上；
  `--device YTM32B1MD1`（族名）会弹 **"J-Link V7.86b Device Selection"** 对话框卡住等人点 ——
  和用户先前截图里那个弹窗一模一样。`flash.bat` 那条路能容忍族名（自己挑一个），
  Viewer 不能。已写进 `rtt_viewer.bat` 头注释、`rtt_viewer_bat/AGENTS.md`、
  `11-flash.md`、`02-project-config.md`，示例 env 的 `JLINK_DEVICE` 也从族名改成精确名。
- **`new_project.bat` 新增 `--private`**：`.gitignore` 追加 `.scripts/` 和 `AGENTS.md`，
  脚本与生成的文档全部留在本地；`--no-sync-env` 行为不变。文档写在
  `01-new-project.md`（含"已在版本库里的旧脚本要 `git rm -r --cached .scripts` 取消跟踪一次"）
  和 `new_project_bat/AGENTS.md`。
- **两个真实项目落地私有模式**：`p2532-hd`（新装，纯新增 .gitignore 规则）和
  `p2532_FUSA`（`.scripts\` 17 个文件 + 根 `AGENTS.md` 之前已跟踪，用
  `git rm -r --cached` 取消跟踪，**磁盘文件保留**）。两个项目的 `git status` 里
  已不再出现 `.scripts/` 或 `AGENTS.md`。
- **文档/注释复核**：`rtt_viewer.bat`、`rtt_viewer_bat/AGENTS.md`、env 模板、
  `11-flash.md`、`02-project-config.md`、`01-new-project.md`、`new_project_bat/AGENTS.md`
  全部对齐到当前实现与实测结论。
- `_tracking/PITFALLS.md` 加 entry `21. RTT Viewer 只认精确的 J-Link device 名`。

**验证**: `--private` 在临时目录跑 `new_project.bat --private`，`.gitignore` 出现
`.scripts/` 与 `AGENTS.md`；RTT 实测见上（截图确认终端数据在滚动）。
## 2026-10-28 -- flash.bat: J-Link 没有 verify 命令导致的假失败 + 烧录全程免人工点选

**Context**: 在 `p2532_FUSA` 上跑 `.scripts\flash.bat --verify`，烧录其实成功了，脚本却报
`[FAIL] JLink reported exit 0 but the log does not contain "Verification successful"`，退出码 2。
用户随后又报"弹出 J-Link Device Selection 对话框，要手动点才能烧录"。三个独立问题叠在一起：

1. **J-Link Commander 没有 `verify` 命令**。脚本往 commander 脚本里写了一行 `verify`，JLink 回
   `Unknown command.`；脚本转而去日志里找 `Verification successful` —— 那是 **J-Flash** 的措辞，
   Commander 永远不会打印。于是"命令失败"和"烧录成功"同时成立，脚本只看见了后者。
2. **JLink.exe 的退出码恒为 0**，命令写错、下载失败、校验不一致都是 0。"退出码 0"不能当成
   "JLink 说成功了"。
3. **弹框来自别的 J-Link 工具**（用户当时开着 J-Flash）：`MD14.jflash` 里
   `ChipName = "YTMicro YTM32B1MD14G0MLHT"`，而这个 J-Link 版本自带的设备表里没有该型号，
   设备库一刷新它就弹 "Device Selection" + "Target device settings"。
4. **片内内容已与镜像一致时**，J-Link 打印
   `J-Link: Flash download: Bank 0 @ 0x00000000: Skipped. Contents already match` + `O.K.`，
   不下载、不打印下载统计，所以没有 `Verify:` 字段 —— 但 compare 阶段其实已经比对过。

**What changed**:

- 新增 `03_Helper_Libraries/jlink_result_ps1/jlink_result.ps1`：读 J-Link 会话日志并判定结果。
  认得 `Device "xxx" selected.`（实际用的芯片）、`Please specify device` /
  `Type '?' for selection dialog` / `No valid device has been selected`（芯片没被配置锁死）、
  `loadfile` 块里单独一行的 `O.K.`（下载完成）、`Verify: 1.441s`（读回比对阶段）、
  `Contents already match`（片内已一致，compare 阶段已比对）。退出码 0/1/2/3 直接透传成
  `flash.bat` 的 0/1/2/3。
- 新增 `03_Helper_Libraries/jlink_run_ps1/jlink_run.ps1`：跑 J-Link 会话，stdin 接空文件
  （任何提问都拿不到答案）、带硬超时（`JLINK_TIMEOUT`，默认 300 秒）。弹了对话框或目标不再
  应答 SWD 时，脚本到点强制结束并说明原因，不再挂死等鼠标点击。
- `01_Build_Automation/flash_bat/flash.bat`：
  - commander 脚本去掉 `verify` 行，改成 `ExitOnError 1` + `connect` + `loadfile` + `r` + `exit`；
  - **去掉 `device <name>` 命令**（Commander 里那是交互用的，`device ?` 直接弹选择框），
    芯片只用官方批量参数 `-device` 下发；
  - **不再在自动流程里导出设备表**（`ExpDevList`）—— 那正是刷新设备库、让 J-Flash 弹框的动作；
  - 结果改由 `lib\jlink_result.ps1` 判日志，不再看 JLink 退出码。
- 新增 `03_Helper_Libraries/jlink_device_ps1/jlink_device.ps1`（**手工工具，不自动调用**）：
  导出 J-Link 设备表，把 `JLINK_DEVICE` 解析成精确 device 名，供人工确认型号；
  多个候选时取的那个与 J-Link 自己挑的一致（实测 `YTM32B1MD1` → `YTM32B1MD14G0MLHT`）。
- 部署链路：`new_project.bat` / `update_scripts.bat` 的显式清单加入 `lib\jlink_result.ps1`、
  `lib\jlink_run.ps1`、`lib\jlink_device.ps1`。
- 文档：新增 `jlink_result_ps1` / `jlink_run_ps1` / `jlink_device_ps1` 三个 per-script 手册；
  更新 `flash_bat/AGENTS.md`、操作指南 `00-quick-start` / `02-project-config` /
  `10-helper-scripts` / `11-flash`、`06_Project_Examples` 的 env 模板注释、`MANIFEST.md`。
- `_tracking/PITFALLS.md` 加 entry `20. J-Link Commander 没有 verify 命令，且退出码恒为 0`。

**验证**: `p2532_FUSA` 上 `.scripts\flash.bat --verify` 实机退出码 0，全程无弹框，输出
`[jlink] Verify : target flash already matches the image (compare phase)` +
`[OK] Flash succeeded.` + `[OK] Verify passed.`；另用假 J-Link 跑完整 `flash.bat` 流程覆盖
5 个场景（正常下载 / 内容已一致 / 校验不匹配 / 没走到 loadfile / 超时），退出码分别是
0 / 0 / 2 / 1 / 1。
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

## 2026-10-30 -- 构建质量门禁改成三态："没判"不再被当成"判过了"

**Context**: 在 `p2532-hd` 项目上验证 `embedded-automation` skill + `mcp-automation-stack` 时发现误判。增量 `make` 一个文件都不用重编时，IAR 只打 `Build is up to date`，日志里没有 warning/error 汇总行。旧实现里 `iar_log_check.ps1` 返回 2（读不到计数），`build.bat` 只打一句 `[WARN]` 就走成功分支，输出 `[OK]  Build succeeded.`、退出码 0；MCP 侧 `gate_passed = exit_code == 0` 也落回 `True`。**门禁根本没执行，却报成了门禁通过。** 更糟的是反过来的情况：日志被截断或 IAR 改了输出格式，同样读不到汇总行，旧代码照样静默放行 —— "判不了"被当成了"判过了"。

**What changed**：

- `03_Helper_Libraries/iar_log_check_ps1/iar_log_check.ps1`：新增退出码 **3 = 没重编任何文件**（识别 IAR 的 `Build is up to date` / `Nothing to do`），与退出码 **2 = 该判却判不了** 区分开。新增 `Test-NoOpBuild` 辅助函数。退出码 2 语义收紧为"异常"，不再是"无法判断就放过"。
- `01_Build_Automation/build_bat/build.bat`：门禁分支重写。helper 退出码 3 → 走新的 `:GATE_NOT_APPLICABLE`，输出 `[OK]  Build succeeded. (nothing recompiled -- quality gate not evaluated)`，退出码 0；helper 退出码 2 → `:GATE_CANNOT_VERIFY`，输出 `[FAIL] ... could not be verified`，**退出码 5**；门禁 helper 缺失 → `:GATE_NO_HELPER`，同样**退出码 5**（无法验证 ≠ 通过）。`clean` 模式新增 `:CLEAN_OK` 分支，输出 `[OK]  Clean done. (no compilation -- quality gate not evaluated)`，不再谎称 "Build succeeded"。所有 `goto` 目标保持为**前向跳转**（PITFALLS 23）。
- `01_Build_Automation/build_bat/AGENTS.md`：退出码表补上"或门禁无法验证"；新增「门禁有三种结果，不要把"没判"当成"判过了"」小节，含四态对照表和"要确认门禁真的跑过，看全量 build/rebuild 的日志"的判据。
- `03_Helper_Libraries/iar_log_check_ps1/AGENTS.md`：退出码表补上 2 / 3 的区分与 `build.bat` 的映射表；已知问题补上"空构建识别依赖 IAR 英文提示，措辞变了会退化成退出码 2（方向安全但需要更新匹配串）"。
- `_tracking/PITFALLS.md`：新 entry **33**「门禁的"没判"被当成"判过了"」，含 Symptom / Root cause / Prevention / Safe pattern / 验证方法。
- `05_Documentation/agent_integration/skills/embedded-automation/`（skill 源）：`SKILL.md` 路由表补上 build.bat 的三态门禁语义和"看日志有没有汇总行"的判据；`references/mcp_tools.md` 补 `gate_passed` 的三态定义和新增的 `gate_note` 字段；`references/script_catalog.md` 同步退出码表。

**Encoding**: 遵循仓库约定 —— 中文 `.md`（`AGENTS.md`、`CHANGELOG.md`、`PITFALLS.md`）用 UTF-8 BOM + LF；ASCII `.bat` / `.ps1` 用 UTF-8 无 BOM + LF。改完逐文件字节审计过，BOM 与行尾均未破坏。

**Verification**: `p2532-hd` 上跑 `build.bat make`（空转）→ 输出 `Build succeeded. (nothing recompiled -- quality gate not evaluated)`、退出码 0，日志无汇总行；`build.bat build`（全量）→ 正常判门禁、退出码 0、`warnings: 2 (baseline 2)`；`build.bat clean` → 输出 `Clean done.`。MCP 侧 `build_project` 在 make 模式下返回 `gate_passed: null` + `gate_note`，不再是 `true`；单测 26 passed。

## 2026-10-30 -- Fix the LF line endings that made cmd jump to the wrong line

**Context**: 在 `p2532-hd` 上验证同步脚本时发现 `update_scripts.bat --apply` 报的
`Summary: 1 to update` 与实际改动数不符。单独跑 dry-run 更明显：结论行打印两遍、
21 个受管文件打印出 22 行状态、其中 2 个文件整个消失、顺序也是乱的 ——
**退出码 0，零报错**。查下来根因是 **`.bat` 文件用了 LF 行尾**：cmd.exe 在批处理文件里
用**字节偏移**跟踪读到哪里，这个算术假定行尾是 CRLF。LF-only 的文件里，
`call :label` / `goto :EOF` 的跳转落点算错，返回后从错误的行继续执行 ——
静默跳过几条又重复几条。落点取决于文件内容，所以**改一行就换一个坏法**。

对照实验（同一个文件，只改行尾）：LF 原版 22 行状态 / 19 个唯一条目 / 3 次结论行；
LF + 插一行 22 / 19 / 3；**CRLF 原版 21 / 21 / 1**；**CRLF + 插一行 21 / 21 / 1**。
CRLF 是结构性正确，不是偏移碰巧对上了。仓库根 `AGENTS.md` 的编码规则里本来就写着
`.bat` 用 CRLF（entry 9），但实际入库的 18 个 `.bat` 全是 LF —— 规则被违反了。

**What changed**：

- **仓库根新增 `.gitattributes`**：`*.bat text eol=crlf` + `* text=auto eol=lf`。
  仓库里存 LF、checkout 出来是 CRLF —— diff 干净，工作树正确。只改工作树不配这个文件
  是白干：别人 clone 出来还是 LF。
- **18 个 `.bat` 全部转成 CRLF**（ASCII、无 BOM 不变）：`01_Build_Automation/`、
  `02_Template_Management/`、`03_Helper_Libraries/`、`06_Project_Examples/` 下的
  `build.bat` / `flash.bat` / `fix_build.bat` / `rtt_logger.bat` / `rtt_viewer.bat` /
  `common.bat` / `daily_report.bat` / `weekly_report.bat` / `monthly_report.bat` /
  `generate_agents.bat` / `new_project.bat` / `update_scripts.bat` / `update.bat` /
  `install_skills.bat` / `project.env.bat`。
- **`update_scripts.bat` 加自检**：比对阶段和应用阶段各自数一次处理过的条数，
  和"期望条数"比对 —— 期望值从**环境变量**推导
  （`(Get-ChildItem Env: | Where-Object { $_.Name -like 'FILE_*_DST' }).Count`），
  不是第二份手工清单，所以不会和文件表脱节。对不上就 `[FAIL]` 并**拒绝报数**。
  目的：万一控制流再出问题，要响亮地失败，不能报个错的数字。
- **`update_scripts.bat` 的 `管理的文件` 表订正**（15 条 → 实际的 21 条），并写明
  `.scripts\update.bat` 不在清单里（它含 per-machine 路径）。
- **`update.bat`（项目内薄包装）修复**：它指向的模板路径
  `C:\Users\25237\Documents\Codex\...` 早已失效，`new_project.bat` 会把这个坏包装
  拷给每个新项目。改成**环境变量优先**（`if not defined TEMPLATE_DIR`），
  默认值指向本机真实模板位置，错误提示里给出两种改法。
- **`build.bat` 的 flash 链修复**（同步验证时发现，与行尾无关，是既有缺陷）：
  - `IAR_MODE` 的赋值时机 —— `flash` 是本脚本自己的模式名，**不是 iarbuild 的命令**。
    链里的编译步骤之前会跑成 `iarbuild <proj> -flash FLASH`，iarbuild 报
    `Unknown command "-"`，退出码 31。现在 `:SUB_FLASH` 显式把 `IAR_MODE` 覆盖成 `build`。
  - `call :SUB_BUILD` → 编译出口 `:DONE` 的 `endlocal` 会把 `%RC%` 一起销毁，
    回到调用点后 `if not %RC% EQU 0` 读到空值。现在改成 `DO_FLASH_AFTER` 标志位 +
    全部**前向跳转**（本文件已无任何 `call :label`）。
- **文档**：根 `AGENTS.md` 编码规则补上"`.bat` 必须 CRLF"；
  `_tracking/PITFALLS.md` 新增 **entry 34**（LF 行尾 → cmd 跳错行，含对照实验表），
  并给 entry 22 / entry 23 补交叉引用 —— 那两条把"标签查找不可靠 / 回跳不可靠"
  当成了根因，真实根因是行尾；
  `build_bat/AGENTS.md`、`update_scripts_bat/AGENTS.md`、`update_bat/AGENTS.md`
  三个 per-script 手册同步；
  skill 的 `SKILL.md` 改掉"build.bat 不带 flash 模式"这句已经过时的话。

**Encoding**: 遵循仓库约定 —— 中文 `.md` 用 UTF-8 BOM + LF；ASCII `.bat` / `.ps1`
用 UTF-8 无 BOM，`.bat` **行尾 CRLF**、`.ps1` 行尾 LF。逐文件字节审计过。

**Verification**: `update_scripts.bat` dry-run 输出 21 条唯一状态 + 1 次结论行，
`Summary: 10 to update` 与实际 CRLF 变更数吻合；`--apply` 后项目 `.scripts` 下
所有 `.bat` 均为纯 CRLF（`CRLF=N / LFonly=0`）；`.scripts\update.bat` 转发实测通过；
`build.bat` 的 build / make / clean / flash **四种模式实测全部 exit 0**，
flash 链输出 `[OK] Build + Flash succeeded.`；`flash.bat --verify` 实测通过。



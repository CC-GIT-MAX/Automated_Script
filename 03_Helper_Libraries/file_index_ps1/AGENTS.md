# AGENTS.md — file_index_ps1

## 用途

给工作区的工程建**目录级文件索引**：每个目录一份 `_INDEX.md`，agent 从工程根逐级下钻，
只读需要的那一两份就定位到文件 —— 不用为了找一条信息把几十个文件读进上下文。

**索引里的"作用"由 agent 真读代码后写。** 脚本只做机械的那部分（清单、行数、内容指纹、缺口报告）。

## 形态：目录级，不是一张平铺总表

| 层 | 位置 | 谁写 | 入库 |
|---|---|---|---|
| 目录级 | `<目录>\_INDEX.md` | **agent 读代码后写** | ✅ 随仓入库 |
| 工程导航 | `<工程根>\_INDEX.md` | agent | ✅ 随仓入库 |
| 工作区总表 | `<工作区根>\shared\FILE_INDEX.md` | 脚本 `Merge` 拼出来 | ❌ 本机派生视图 |

**为什么不是一张平铺总表**：p2532-hd 的 193 个文件平铺成一张表是 122 KB，**十万 token 量级**；
真正与当前任务相关的可能只有 3 行，其余全是噪声 —— 关键信息被摊薄。
分目录后一次查找只读 40~200 行（根导航 20~90 行 + 目标目录 20~125 行），小两个数量级。

工作区总表的用途是**按关键词 grep 完整路径**（跨工程），不是整读。

## 三条硬约束

1. **脚本永不写索引正文**（`Merge` 只拼表）。索引里的每一行只在 agent 主动改写时才变 ⇒
   "改个文件索引就整份变一遍"从机制上就不可能发生。
2. **"作用"由 agent 读代码后判断**，以**代码实际行为**为准；文件头注释与实现冲突时以实现为准并注明差异。
3. **一份索引只列直属下一层**（本层文件 + 子目录一行）。递归列全部后代会让根索引又变全量。

> 曾经的方案是脚本用正则抽文件头当"作用"，用户明确否掉：*"机器提取不准确，依赖文档中的自述"*。
> 曾经的方案是**一张平铺总表**，用户也否掉：*"一个 INDEX 文件的内容太多……关键信息被降权重"*。

## 三个角色

| 角色 | 谁做 | 产出 | 写索引吗 |
|---|---|---|---|
| 机械清单 | 本脚本 | 文件清单 + 行数 + 内容指纹（SHA1 前 16 位） | **永不写** |
| 语义描述 | **agent**（读代码后写） | 每个文件一行职责；>300 行的补一行内部要点 | ✅ 唯一写者 |
| 缺口检测 | 本脚本 `-Mode Diff` | 新增 / 删除 / 内容变更 三张待办清单 | 永不写 |
| 工作区总表 | 本脚本 `-Mode Merge` | 递归收各仓 `_INDEX.md` 拼出的派生视图 | 永不写 |

**真源 / 派生**：各目录的 `_INDEX.md` 是真源（agent 写，随仓入库）；
`<工作区根>\shared\FILE_INDEX.md` 是派生视图（脚本拼，本机不入库）。

## 调用方式

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File file_index.ps1 `
    -WorkspaceRoot <工作区根> [-RepoPath <工程路径>...] `
    [-Mode Scan|Diff|Skeleton|Parts|Merge] [-Parts 8] [-RepoFilter <名字片段>] [-Json]
```

| 模式 | 干什么 | 写哪里 |
|---|---|---|
| `Scan` | 扫工程，存清单 + 指纹快照 | `shared\file_index_scan\<仓>.json`（本机） |
| `Diff` | 与上次扫描对比，报三类缺口 | 控制台（不动任何索引） |
| `Skeleton` | 打印当前清单的表格骨架 | 控制台 |
| `Parts` | **按目录**把清单切成 N 份 | `shared\file_index_parts\<仓>.dN.txt`（本机） |
| `Merge` | **递归**收各仓 `_INDEX.md` 拼总表 | `shared\FILE_INDEX.md`（本机） |

`Parts` 产出的每份清单格式：

```
## DIR <相对工程根的目录路径>
文件名<TAB>行数
```

## 校验：`verify_index.ps1`（只读，给 CI 用）

独立的只读校验脚本，**只判定机器可判定的部分**，不碰索引正文。

| 检查 | 说明 |
|---|---|
| 覆盖 | 每个受版本管理的文件（已入库 + 未入库但未被忽略）都有一行索引；索引里没有多余行 |
| 行数 | 索引里的行数与源文件实际行数一致 |
| 格式 | 每行 3 个单元格（split 后 5 段）、描述非空、无本机绝对路径 |
| 粒度 | 行数 > 300 的必须带第二行内部要点（`<br>`），≤ 300 的不得带 |
| 导航 | 「上级导航」指向的 `_INDEX.md` 必须真实存在 |

退出码 **0 = 通过 / 1 = 不通过**；`-SkipIfNoIndex` 让尚未建索引的仓跳过（不阻断流水线）。

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File verify_index.ps1 -RepoRoot <工程根> -SkipIfNoIndex
```

**它不检查描述写得对不对** —— 那属于语义判断，靠 review（注意：2026-12-18 实测，本机内网 GitLab 实例上
`.gitlab/CODEOWNERS` **未观察到任何效果、原因待查**，不会自动加 code owner 为审核人，所以这层只能靠人看）。

CI 里这样用（注意 PowerShell 不会自动把外部命令退出码变成 job 失败）：

```yaml
index-check:
  stage: review
  script:
    - |
      & powershell -NoProfile -ExecutionPolicy Bypass -File tools/index/verify_index.ps1 -RepoRoot . -SkipIfNoIndex
      if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  tags:
    - yuntu-windows-docker
```

脚本随仓入库（`tools/index/verify_index.ps1`），CI 不依赖外部仓库；
改这份脚本后要**同步分发**到各仓（源在这里，分发目录是各仓 `tools\index\`）。

## agent 侧的流程

1. `Parts` 按目录切清单 → 每个子 agent 一份。**单批文件数控制在 60 以内** ——
   超过会被 Token Plan 限额截断，子 agent 直接 failed（实测报错 2056）。
2. 子 agent 逐个读代码 → 在**每个目录**下写一份 `_INDEX.md`。
3. 工程根 `_INDEX.md` 补「全部子目录导航」+「快速定位提示」两节。
4. `Merge` 生成工作区总表。
5. 以后代码变了 → `Diff` 报缺口 → 只补缺口那几行。

完整流程（含 worker 提示词模板、校验命令、坑清单）见 skill `project-file-index`。

## 目录索引的格式规范

```markdown
# Sources/Cluster/Communication —— 文件索引

> 本文件由 agent 阅读代码后手工维护，脚本 `file_index.ps1` 不会改写它。
> 上级导航：`Sources/Cluster/_INDEX.md`

## 本层文件（12 个）
| 文件 | 作用 | 行数 |
|---|---|---|
| `COMM_CAN.c` | CAN 控制器初始化、报文周期发送、超时监控与 Bus-Off 处理。 | 1254 |
| `COMM_CALIBRATE.c` | 标定串口协议、EEPROM 读写与音乐/屏固件刷写。<br>UART0 收帧后按字节累加和校验…… | 750 |

## 子目录
- `Sub/` —— 子目录职责一句话（M 个文件）
```

| 项 | 要求 |
|---|---|
| 描述粒度 | **一行职责**；**行数 > 300** 的文件才补第二行内部要点，用 `<br>` 连接 |
| 文件名 | 只写本目录下的文件名，不带目录前缀 |
| 行数 | 直接抄清单里的数字 |
| 竖线 | 描述里禁止出现 `|`，会破坏表格 |
| 绝对路径 | 禁止出现本机绝对路径（入库红线） |
| 子目录节 | 相对当前目录的路径 + 一句话职责 + 该目录文件数；没有就写「（无）」 |

## 文件口径

期望集合 = **已入库**（`git ls-files`）**+ 未入库但未被忽略**（`git ls-files --others --exclude-standard`）。

带上后者的原因：保护机制的文件（`.gitlab-ci.yml`、`.gitlab/CODEOWNERS`、`tools/index/verify_index.ps1`）
是在入库前写好的，如果校验只认已入库文件，就要等提交那一刻才暴露「索引缺行」，CI 直接红。
纳入之后，提交前本地就能查出来；提交后 `--others` 为空，集合与纯 `ls-files` 完全一致，CI 行为不变。

`file_index.ps1`（`Parts` / `Scan` / `Diff`）用的是同一套口径，agent 拿到的清单与 CI 校验的期望集合天然对齐。

## 排除规则

不索引的东西不写进索引 —— 它们只会让索引变脏：

- 目录名命中：`Obj` `Exe` `List` `BrowseInfo` `OUTPUT` `build_logs` `flash_logs` `logs`
  `.metadata` `.vscode` `.scripts` `.agents` `node_modules` `__pycache__`
- 路径片段命中：`/EWARM/FLASH/`、`/build/`、`/Build/`、`/node_modules/`
- 名字命中：`*_backup`、`*_bak`、`*-backup`、`*.backup`
- **`_INDEX.md` 自身** —— 否则索引会进下一轮扫描的"新增文件"缺口，自我扰动
  （`docs\INDEX.md` 不在此列：它是工程文档，照常入索引）

外部 vendor 整包（`EVA_WP\eva` 38,699 文件、`Project\CC\TripPlanner`）**不在 `repos.json` 清单里**。

## 已知问题

- **索引会过期**：文件增删改之后要重跑 `Diff` 看缺口，由 agent 决定补不补。
  索引头部记着生成时间与基准提交，可据此判断新鲜度。
- **指纹按内容算**（SHA1），不按 mtime —— 只改时间戳、只换行尾都不算变更。
- **索引文件叫 `_INDEX.md` 不叫 `INDEX.md`** —— 工程里普遍已有 `docs\INDEX.md`（工程文档入口），
  同目录同名会冲突，那个是真源文档不能覆盖。
- **有的仓同时存在 `README.md` 和 `ReadME.md`**：快照用**数组 + 大小写敏感字典**
  （`StringComparer.Ordinal`），当成对象属性会撞名（`Add-Member` 直接报错）。
- **白名单式 `.gitignore`（首行 `/*`）**：git 不能重新包含被排除父目录下的文件 →
  要逐目录 `git check-ignore --no-index -- <目录>/_INDEX.md` 验证（退出码 1 = 未被忽略）。
  `!/Sources` 会带整棵子树，Sources 下天然 OK；`/settings/*` 这类要单独补放行规则。
- **PowerShell 双引号串里的反引号是转义符** —— 命令里要出现 markdown 反引号时用单引号串。
- **保护机制的文件本身也要占索引行** —— `.gitlab-ci.yml`、`.gitlab/CODEOWNERS`、`tools/index/verify_index.ps1`
  要在各自目录的索引里各占一行，工程根导航还要补 `.gitlab/`、`tools/index/` 两个目录条目。
  少了就报「索引缺这一行」。
9. **YAML 列表项里不能裸写 `&`。** `- & powershell ...` 里的 `&` 被 YAML 当成**锚点标记**，
   而 `&` 与名字之间有空格 → 解析直接失败，报 `did not find expected alphabetic or numeric character while scanning an anchor`。
   GitLab 上的表现是**流水线 failed 且一个 job 都没有**（配置没解析成功，job 根本没创建），不是某个 job 跑挂了。
   要调用可执行文件，用块标量 `|` 把 `& powershell ...` 整段放进去 —— 此时 `&` 是 PowerShell 调用运算符，不是 YAML 锚点。
   改完用 `GET /projects/:id/ci/lint`（MCP 工具 `validate_project_ci_lint`）验，别靠本地脚本猜。

## Transplant checklist

```powershell
copy file_index.ps1 repos.json <工作区>\scripts\...\03_Helper_Libraries\file_index_ps1\
pwsh -NoProfile -ExecutionPolicy Bypass -File file_index.ps1 -WorkspaceRoot <工作区根> -Mode Scan
```

跑完检查：① `shared\file_index_scan\` 下每个仓一个 json；② `-Mode Diff` 报"无缺口"；
③ 逐目录 `git check-ignore --no-index -- <目录>/_INDEX.md` 退出码非 0（没被忽略）。

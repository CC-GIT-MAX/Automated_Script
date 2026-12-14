# AGENTS.md — iar_debug_state_ps1

## 用途

把 IAR 的**调试会话状态**文件从 git 索引里移出去，让"打开工程 / 打开调试窗口"不再让暂存区反复变化，
同时**不动你本地的调试配置**（窗口布局、寄存器组、调试器设置都留在磁盘上）。

## 背景：为什么这些文件不能进版本库

IAR 打开工程时会重写 `<工程>\EWARM\settings\` 下的调试会话文件；再打开 Call Stack / Registers /
Live Watch / Locals 等调试窗口，还会重写 `*.dbgdt`（里面是 `<WindowStorage>`，记着每个窗口的位置和大小）。

这些文件里写的是**每个人自己的机器信息**：

| 文件 | 内容 | 谁在改 |
|---|---|---|
| `*.dbgdt` | 调试窗口布局（Call Stack / Registers / Live Watch / Locals） | 开调试窗口时重写 |
| `*.dnx` | 调试器高级设置，**含本机 IAR 安装路径** | 开工程时重写 |
| `*.wsdt` | 工作区设置，含本机源码浏览路径 | 开工程时重写 |
| `*.crun` | C-SPY 运行 / 日志过滤设置 | 开工程时重写 |
| `*.reggroups` | 寄存器组（Registers 窗口内容） | 开工程时重写 |
| `*.cspy.bat` / `*.cspy.ps1` | cspy 启动脚本，**含本机 IAR 安装路径** | 开工程时重写 |
| `*.jlink` | J-Link 配置 | 开工程时重写 |
| `*.xcl` | cspy 驱动 / 链接配置（含本机路径）、BrowseInfo 中间文件 | 开工程 / 编译时重写 |

它们进了版本库会同时坏两件事：

1. **暂存区反复变化** —— 你打开一次工程，`git status` 就多出几条"变化"，内容其实是你自己机器的路径和窗口位置。
2. **每次拉代码都要重新配置** —— 别人的版本把仓库里的那份覆盖回你本地，你调好的窗口布局、寄存器组全没了。

反过来，**工程设置本体必须继续入库**，否则协作者 clone 下来打开工程，编译选项就跟提交方不一致：

| 文件 | 内容 | 入库？ |
|---|---|---|
| `*.ewp` | 各配置的编译 / 链接 / 预处理 options | ✅ 必须 |
| `*.ewd` | 调试器设置（不含窗口状态、不含绝对路径） | ✅ 必须 |
| `*.ewt` / `*.eww` | 工作区文件 | ✅ 必须 |
| `*.dep` / `*.icf` | 依赖 / 链接、flash loader 脚本 | ✅ 必须 |

### 本机实测过的三件事（别再重复踩）

1. **`git rm --cached` 不会让你丢本地配置** —— 文件留在磁盘上；后续 `git pull`（含远端删除该文件的
   情况）**不会**删掉你本地那份。前提是改动已经 commit，否则 pull 会拿"暂存的删除"当待合并内容。
2. **`.gitattributes` / `core.autocrlf` 治不了这个噪音** —— 实测 `autocrlf=true`、`autocrlf=input`、
   加 `* text=auto eol=lf`，IAR 用 CRLF 重写文件后 `git status` 照样报"已修改"（`git diff` 却是空的）。
   只有让文件**脱离索引**才是可靠解法。
3. **`.gitignore` 对已跟踪文件无效** —— 老文件留在索引里，必须 `git rm --cached` 才真正出库；
   而 gitignore 规则只挡住**新增**的文件。

## 调用方式

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File iar_debug_state.ps1 `
    -RepoPath <工程根或仓根> [-Mode Report|Apply|Local] [-NoBackup] [-Json]
```

- `-RepoPath`：工程目录或仓目录都行，脚本向上找含 `.git` 的那一级当仓根。
- `-Mode Report`（默认）：**只看不改**。报哪些文件属于调试会话状态、现在还跟踪着吗、忽略规则够不够。
- `-Mode Apply`：**备份 → 补 `.gitignore` 规则 → `git rm --cached`**。文件留在磁盘上，只是不再跟踪。
- `-Mode Local`：**只在本机藏起来**，不改仓库内容。给别人的仓用。

### 三种模式什么时候用

| 模式 | 改仓库吗 | 适用 |
|---|---|---|
| `Report` | 不改 | 先看清楚再决定 |
| `Apply` | 改（`.gitignore` + 索引） | 自己负责的仓：一次改好，团队都受益 |
| `Local` | 只改本机索引标记 + `.git/info/exclude` | 别人的仓：改不了仓库，就在自己机器上让它别烦人 |

`Local` 模式的做法是 `git update-index --skip-worktree`：索引内容不变（暂存区不变），git 不再关心这些文件的本地改动。
代价是**别人提交了这些文件的新版本时，本机 `git pull` 会报"本地改动会被覆盖"**；
届时先 `git update-index --no-skip-worktree <文件>` 再 pull，pull 完可以重新 `--skip-worktree`。

## 输入 / 输出

- 读：仓里的已跟踪文件列表（`git ls-files`）、`.gitignore`（按原编码读，追加时沿用同一编码）。
- 写（`Apply`）：`.gitignore`（追加规则块）、git 索引（`git rm --cached`）。
- 写（`Local`）：git 索引的 skip-worktree 标记、`.git/info/exclude`（仅本机，不入库）。
- 备份（`Apply`）：被移出索引的文件先复制到 `<gitdir>\iar_debug_backup\<yyyyMMdd-HHmmss>\`，
  保留原有相对路径；`-NoBackup` 可关掉。
- **脚本不执行 `git commit`**，改动全部留在 working tree / index，由人自己审。

退出码：

| 码 | 含义 |
|---|---|
| 0 | 处理完成（或本来就干净） |
| 1 | `git rm --cached` / `update-index` 失败 |
| 2 | 路径不在任何 git 仓里 |

## 规则块长什么样

追加到 `.gitignore` 末尾（编码沿用原文件：UTF-8 或 GBK 都行）：

```
# ---- IAR 调试会话状态（per-developer，不入版本库）----
# ...（逐条说明哪个文件是什么）
*.dbgdt
*.dnx
*.wsdt
*.crun
*.reggroups
*.cspy.bat
*.cspy.ps1
*.jlink
*.xcl
```

脚本用**探针路径**判断规则够不够（造一个还不存在的 `EWARM/settings/__iar_probe__.<ext>` 丢给
`git check-ignore`），而不是看已跟踪文件 —— 已跟踪文件可能早就移出索引了，但忽略规则仍然缺着，
IAR 重新生成的新文件照样会冒成未跟踪文件。

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `03_Helper_Libraries/iar_debug_state_ps1/iar_debug_state.ps1`（本文件） |
| 项目本地必填文件 | 无（纯参数化 helper） |
| 外部工具依赖 | PowerShell 5.1+、`git`（需在 PATH） |

## 已知问题

- 判定表是**按扩展名**的。如果工程用了自定义的 IAR 设置文件名（例如 `*.mycfg`），脚本认不出来，
  得手工加进 `$PerDeveloperPatterns`。
- `*.xcl` 一网打尽：cspy 驱动配置和 BrowseInfo 中间文件都算。BrowseInfo 那批是**编译产物**，
  移出跟踪是合理的；但同一个仓里如果还跟踪着 `.o` / `.pbi` / `.map` / `.hex` / `.ninja*`，
  重新编译一次照样会让暂存区变化 —— 那是另一件事（构建产物清理），本脚本不管。
- `Local` 模式用的是 skip-worktree，**别人改了这些文件时本机 pull 会失败**（见上文）。
- 脚本不做 `git commit`、不推送、不改 Git 身份。

## 未来工作

- 加 `-WhatIf` 语义（现在是 `-Mode Report` 等价物）。
- 支持按工程定制判定表（比如某个工程确实需要入库 `.reggroups`）。

## Transplant checklist

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File iar_debug_state.ps1 -RepoPath <项目> -Mode Report
pwsh -NoProfile -ExecutionPolicy Bypass -File iar_debug_state.ps1 -RepoPath <项目> -Mode Apply
git -C <项目> status --porcelain     # 期望：只有这些文件的"删除" + .gitignore 的修改
```

commit 之前提醒两件事：

1. 暂存区里的"删除"就是本次要提交的内容（移出跟踪），**不是**误删 —— 磁盘上的文件都还在。
2. 提交并推送后，团队成员再拉代码，本地调试配置**不会被覆盖**，也不需要重新配置。

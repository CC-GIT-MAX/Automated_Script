# AGENTS.md — Automated Script Summary（ROOT）

> 本文件是仓库里**所有脚本的规则总册**。
> 每个脚本子目录有自己的 `AGENTS.md`，写本脚本专属的规则。
> 不确定时：根 AGENTS.md 是基线；per-script AGENTS.md 在基线之上加具体规则。

---

## 仓库定位

本仓库是所有 Agent-automation 脚本（跨嵌入式 IAR 以及其它项目）的**汇总、版本控制、治理中心**。脚本按下面的顶层目录组织：

| 文件夹 | 用途 |
|---|---|
| `01_Build_Automation/` | 各项目的 build + compile-fix 脚本（部署到每个项目的 `.scripts\`） |
| `02_Template_Management/` | bootstrap 新项目（`new_project_bat`）、**新工程接入文档体系**（`project_docs_scaffold`）、同步本模板的更新 |
| `03_Helper_Libraries/` | 上面这些脚本共用的 `.bat` / `.ps1` helper |
| `04_File_Watcher/` | 保存即自动 build 的 PowerShell 脚本 |
| `05_Documentation/` | `AGENTS.md` 模板、提示词库、填写清单、agent 集成（skill / MCP 路由） |
| `06_Project_Examples/` | 一个完整可工作的示例（YTM32B1MD1 FlexCAN） |
| `_tracking/` | `TODO.md`、`IMPROVEMENTS.md`、`CHANGELOG.md`（下划线前缀表示这是元数据，不是脚本） |

> **关于仓库组织方式以及如何新增脚本 / 分类，详见**
> **[`_REPOSITORY_STRUCTURE.md`](_REPOSITORY_STRUCTURE.md)** —— 那是"新脚本放哪里"问题的真相。

---

## 跟踪（先看这些）

- **`_tracking/TODO.md`** —— 待办任务，按优先级排序
- **`_tracking/IMPROVEMENTS.md`** —— 后续增强想法
- **`_tracking/CHANGELOG.md`** —— 变更历史

---

## 通用脚本规则（适用于本仓库**所有**脚本）

这些规则不可妥协。它们来自开发过程中的真实 bug（完整"踩过的坑"列表见 `CHANGELOG.md`）。

### 1. 编码与输出

- 每个 `.bat` 脚本第一行必须是 `chcp 65001 > nul`（UTF-8 输出）
- 脚本输出**用 ASCII**（英文）。非 ASCII / 中文写在 `AGENTS.md` 和 `README.md` 里，**不要**写在脚本输出里。理由：cmd 代码页不匹配会让中文乱码。
- 文件编码必须是 **ASCII（无 BOM）**。如果用 PowerShell 写 `.bat`，用 `-Encoding ascii`（**不要**用 `-Encoding utf8`，会加 BOM，断 cmd 解析）。
- **`.bat` 的行尾必须是 CRLF**。cmd.exe 在批处理文件里用**字节偏移**跟踪读到哪里，
  这个偏移算术假定行尾是 CRLF。LF-only 的 `.bat` 里，`call :label` / `goto :EOF`
  会跳到**错误的行** —— 静默跳过或重复执行，退出码还是 0。详见
  `_tracking/PITFALLS.md` entry 34。仓库根的 `.gitattributes` 已经用
  `*.bat text eol=crlf` 钉死，**不要**手工把 `.bat` 改回 LF。
- **例外**：`05_Documentation/agent_integration/skills/**` 下的 `.md`（agent skill 源）用
  **UTF-8 无 BOM**。skill 的 frontmatter 靠文件头三个字符是 `---` 来识别，
  带 BOM 的文件在严格 loader 上会被判成"没有 frontmatter"。该目录下的 `.md` 允许含中文。

### 2. 脚本架构

- 用 `goto :LABEL` + 末尾**单一** `exit /b`。**不要**在 `if () (...)` 块内用 `exit /b`。理由：chcp 65001 + 嵌套 `if` + `exit` 会触发解析器报错 `''. was unexpected at this time.''`。
- 读配置的脚本**必须**通过 `call "%~dp0lib\common.bat"` 加载 `project.env.bat`。理由：`call project.env`（不带 `.bat`）静默什么也不做，因为 cmd 只执行 `.bat` / `.cmd` 扩展名的文件。
- 项目级配置（路径、MCU 家族、项目名）放在 `project.env.bat`。这个文件在任何使用本脚本的项目里**都**被 `.gitignore` 掉，因为它可能含绝对路径和项目密钥。

### 3. shell 工具的怪癖

这些是开发过程中踩到的 cmd / PowerShell 怪点。修复已经写进脚本——别再退回老样子。

- **永远不要**用 `for %%F in (...)` + `%%~pF`（仅路径展开）。它会剥掉盘符，断 `if` 路径比较。用**显式文件列表**配变量（见 `update_scripts.bat` 的写法）。
- **永远不要**在 `for (...)` 块里用 `fc /B ... >nul 2>&1` 后跟 `if errorlevel 1`。errorlevel 不可靠传播。用 PowerShell helper（`compare_hash.ps1`）把结果写到临时文件。
- **永远不要**在 `for /f "usebackq"` 的 backticks 里包 `powershell`。子 cmd shell 不继承 PATH，会报 `The system cannot find the file powershell.`。改用普通 `powershell ... > tmp.txt` 然后 `set /p` 读。
- **永远不要**用 `wmic` 取时间戳。Win10 22H2+ 弃用了它，而且经常返回空。改用 `powershell -Command "(Get-Date).ToString('...')"`。
- **永远不要**在脚本里直接用 `Get-FileHash`。某些 PowerShell 5.1 环境里它不存在。用 .NET 的 `[System.Security.Cryptography.SHA256]` 类直接算。
- **永远不要**在 `for (...)` 块内用 `call :label`（子例程）。cmd 解析器找不到 label。改成 inline。

### 4. Agent 集成

所有脚本对外的 agent 调用一律通过 `agent_cli.ps1`（仓库源 `03_Helper_Libraries/agent_cli_ps1/agent_cli.ps1`，项目部署在 `.scripts\lib\agent_cli.ps1`），**不要**在单个脚本里写死某个 harness 的命令：

- 当前会话是 MiniMax Code → `mcode exec --cwd <PROJECT_ROOT> --prompt-mode coding ...`
- 当前会话是 Codex → `codex exec --skip-git-repo-check -C "<PROJECT_ROOT>" -s workspace-write ...`
- 当前会话是 Claude Code → `claude -p ...`（写工作区时带 `--permission-mode acceptEdits`）
- 当前会话是 DeepSeek Harness → `dsh headless ...`

当前 harness 由 env 标记（`MCODE_*` / `CODEX_*` / `CLAUDECODE` / `DSH_*`）和父进程链识别；也可用 `AGENT_HARNESS` 或 `AGENT_BIN` 显式覆盖。识别到当前 harness 后**不允许静默改用别的 harness**。

agent 用于 compile-fix 的 prompt 必须包含硬约束：

- "Do not modify startup_*.s / startup_*.c"
- "Do not modify *.icf / *.sct linker scripts"
- "Do not modify .ewp / .eww project files"
- "Change at most 1 file per cycle"
- "Do not commit"

**永远不要**在自动化脚本里直接写顶层 `codex` 命令——统一走 `agent_cli.ps1`。

### 5. 安全保证（任何"会改文件"的脚本必须遵守）

- **永远不要**自动覆盖 `project.env.bat`（per-project 配置）。
- **总是**在覆盖前备份到 `.scripts\backup\<timestamp>\`。
- **总是**支持 dry-run 模式（默认），加 `--apply` 才真改。
- **永远不要**删除项目里有、模板里没有的文件。

### 6. 依赖打包（自包含脚本 bundle）

每个 per-script `AGENTS.md` 与 `05_Documentation/operation_guides/` 每个条目**必须**声明一份**显式依赖清单**，以便把脚本移植到新项目（或新机器）时只需复制列出的文件。

一份**用户**只想要跑**一个**脚本时，**永远不应该**被迫克隆整个仓库或者反推调用图。

**必填清单字段**（每个 per-script `AGENTS.md` 必须以单张表格或列表形式出现）：

| 字段 | 含义 |
|---|---|
| 仓库内必填文件 | 脚本读 / 调 / `copy /Y` 的**每个**其它仓库文件，给出相对仓库根的路径 |
| 项目本地必填文件 | 脚本从它部署到的项目里读的每个文件（例如 `.scripts\project.env.bat`） |
| 外部工具依赖 | 脚本调用的非仓库二进制（`iarbuild.exe`、当前 agent CLI（`mcode`/`codex`/`claude`/`dsh`）、PowerShell 版本等） |
| Bundle 根（复制出时） | 移植时复现的精确目录布局——例如 `.scripts\build.bat` + `.scripts\lib\common.bat` |
| 复制后清单 | 复制后验证的最小步骤（例如"跑一次 `build.bat build` 确认 exit 0"） |

**规则：**

- 依赖列表**必须**从脚本源码派生（看 `call`、`powershell -File`、`copy`、`%FILE_*_SRC%` 引用）。不要猜。
- "Bundle 根"要复现**磁盘布局**，不是仓库里的源树布局。例子：`weekly_report.bat` 在仓库里是 `weekly_report_bat/`，但部署时配套的 `weekly_report.ps1` 必须**同目录**，不是 `weekly_report_bat/`。
- 当依赖是另一个脚本时，那个脚本自己的依赖清单**也**必须满足（传递闭包）。文档化一行 "see also"。
- per-script `AGENTS.md` **必须**末尾带 `## Transplant checklist` 段，列 3-6 条具体验证命令。
- 仓库根 `05_Documentation/operation_guides/` 里的中文指南**必须**含 `## 依赖文件清单与移植` 段，含同张表 + 字面 `copy` / `xcopy` 命令 + 移植后验证。

**更新触发**（何时该修订清单）：

- 新增、改名、删除脚本读 / 调的文件
- `new_project.bat` 或 `update_scripts.bat` 里的部署布局变了
- 增加了新的外部工具依赖（例如换编译器）
- 加了新的配套脚本（`.bat` + `.ps1` 对）

清单是"这个脚本出去时要带什么"的**唯一真相**。如果 `new_project.bat` 或 `update_scripts.bat` 没复制清单里列的文件，那就是这些脚本的 **bug**。

## Per-script AGENTS.md 约定

每个脚本目录必须有自己的 `AGENTS.md`，包含：
1. **What it does** — 1-2 句话总结
2. **How to call it** — 精确命令语法，加例子
3. **Inputs / outputs** — 脚本读 / 写哪些文件
4. **Dependencies** — 它调哪些其它脚本 / helper
5. **Known issues** — 哪些还没工作，绕路是什么
6. **Future work** — 计划了但还没做的

根 `AGENTS.md`（本文件）是规则册。Per-script `AGENTS.md` 是操作手册。两份都要读。

## 脚本库检索、复用与准入（AI 必读）

本仓库的脚本库主要给 AI 使用：**先检索脚本库，再决定移植还是新建**。

- 新任务需要自动化脚本时，先读 [`script_manifest.json`](script_manifest.json) 与 [`SCRIPT_LIBRARY.md`](SCRIPT_LIBRARY.md)，并可用
  `02_Template_Management/script_manifest_tools/manifest_tools.ps1 -Action Catalog / ListProfiles / Resolve -Profiles <name>` 检索。
- 有匹配脚本：优先移植，不重复实现；按 manifest 的 `source -> target` 并带齐 `requires` 依赖闭包。新项目用
  `new_project.bat --profile <name[,name...]>`（无默认部署）；已有 `scripts.manifest` 的项目用 `update.bat` 同步。
- 没有匹配脚本：才在模板仓新建。关联脚本必须用 manifest 的 `requires` 绑定（例如 `fix_build` 绑定 `build` + `agent_cli`），
  不能只在文档里口口相传。
- **项目里反复使用且通用的脚本必须上收入库**：先抽象掉项目专有路径/芯片/ID/硬编码 → 补 per-script `AGENTS.md`
  （含依赖清单与 `## Transplant checklist`）→ 在 `script_manifest.json` 注册并加入 profile → 在 `SCRIPT_LIBRARY.md` 登记 →
  通过最小验证并记 `CHANGELOG.md`。**没有统一文档、未登记 manifest、或可复用性不足的脚本不允许存入脚本库**；
  项目专用脚本留在项目自身目录并标明不可复用。

## 如何新增脚本（总结）

完整细节见 [`_REPOSITORY_STRUCTURE.md`](_REPOSITORY_STRUCTURE.md) 与 [`SCRIPT_LIBRARY.md`](SCRIPT_LIBRARY.md)。要点：

1. **先检索**：按 `script_manifest.json` / `SCRIPT_LIBRARY.md` 确认没有可复用脚本；有则移植，不重写
2. **规划**：开 issue 或在 `_tracking/TODO.md` 加一条
3. **选分类**：顶层目录怎么选（看上表）
4. **写脚本**：按本文件的所有规则，去除项目专有硬编码
5. **加 `AGENTS.md`**：在脚本目录里，按上面的 6 段约定 + 依赖清单 + Transplant checklist
6. **登记脚本库**：在 `script_manifest.json` 的 `scripts` 加 `source/target/requires/description`，加入合适的 `profiles`；在 `SCRIPT_LIBRARY.md` 目录表登记
7. **加一行**到 `_tracking/CHANGELOG.md`（带日期）
8. **如果改了 bootstrap/同步行为**：改 `new_project.bat` / `update_scripts.bat` 并按 manifest 方案验证；模板侧工具才需要手工改同步逻辑
9. **Commit + push** 到远端

## Git workflow

```bash
git add -A
git commit -m "Add <script_name>: <one-line summary>"
git push origin main
```

提交前**总是**：

- 跑 smoke test（如果改动涉及 per-project 脚本）
- 看 `git diff` 确认只改了预期文件
- 更新 `_tracking/CHANGELOG.md`

## agent 自驱工作流禁止条款（硬约束）

当 agent 在用户的一次会话中按 `codex_prompt_library.md` §12 五步 SOP 自主完成"改代码 → 编译 → 烧录 → 验证 → 报告"时，仅以下两条是硬约束（其它都是经验，不进入硬约束）。

- 跑完**必须**把摘要追加到 `<PROJECT_ROOT>\.scripts\reports\daily\YYYY-MM-DD.md`（通过 `daily_report.bat --append` 或同等手段）；**不要** commit。
- 自驱流程**不动** `06_Project_Examples/`——那是 `new_project.bat` 给人照抄 env 字段的本地模板，不是 agent 调研源。

## Pointers

- **`SCRIPT_LIBRARY.md`** —— 脚本库统一管理文档：AI 检索流程、复用/准入规则、profile 与全部脚本目录
- **`script_manifest.json`** —— 机器可读脚本清单（source/target/requires/description/profiles）
- **`_REPOSITORY_STRUCTURE.md`** —— 仓库如何组织、如何新增脚本
- **`README.md`** —— 用户面向的快速上手
- **`MANIFEST.md`** —— 文件索引
- **`05_Documentation/AGENTS.md`** —— 文档目录总览
- **`05_Documentation/README_md/README.md`** —— 模板的正式 README
- **`05_Documentation/AGENTS_md/AGENTS.md`** —— per-project `AGENTS.md` 模板
- **`05_Documentation/codex_prompt_library/codex_prompt_library.md`** —— 我们用到的所有 agent 提示词（文件名沿用历史路径）
- **`05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md`** —— 填 `project.env.bat` 和 `AGENTS.md` 占位符的清单
- **`05_Documentation/agent_integration/AGENTS.md`** —— agent 集成目录（skill 路由表、脚本功能分类、MCP 壳的分工）
- **`_tracking/TODO.md`** —— 待办任务
- **`_tracking/IMPROVEMENTS.md`** —— 后续增强
- **`_tracking/CHANGELOG.md`** —— 变更历史
- **`_tracking/PITFALLS.md`** —— 改脚本前必读

---

**最后更新**：2026-10-15
**维护者**：见 git log

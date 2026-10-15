# 脚本操作手册实现计划

> **给 agentic worker 看：** 必需 sub-skill：用 superpowers:subagent-driven-development（推荐）或 superpowers:executing-plans，按 task 一步步实现本计划。步骤用 checkbox（`- [ ]`）跟踪。

**目标：** 修好分类仓库的新项目 bootstrap，给每个自动化脚本写一份详细操作流程文档。

**架构：** `new_project.bat` 从带编号的仓库分类解析源，部署稳定的 `.scripts` 运行时 layout。文档索引给每个用户脚本一份专题指南，配套/helper 脚本作为内部依赖文档。根索引和 tracking 文件把指南暴露出来并打版本。

**技术栈：** Windows batch、PowerShell 5+、Markdown、Git、IAR `iarbuild`、Codex CLI。

---

### Task 1: 修 bootstrap 路径

**文件：**
- 改：`02_Template_Management/new_project_bat/new_project.bat`
- 改：`02_Template_Management/new_project_bat/AGENTS.md`

- [ ] 在校验前先定义好分类仓库的源路径。
- [ ] 拷贝 build / fix / report / helper / updater / configuration / AGENTS 模板文件到临时目标项目。
- [ ] 重新 bootstrap 时保留已有的 `project.env.bat`。
- [ ] 验证所有部署文件都存在，`.gitignore` 含运行时排除项。

### Task 2: 创建操作指南集

**文件：**
- 新建：`05_Documentation/operation_guides/README.md`
- 新建：`05_Documentation/operation_guides/01-new-project.md`
- 新建：`05_Documentation/operation_guides/02-project-config.md`
- 新建：`05_Documentation/operation_guides/03-build.md`
（其它按"完整的 10 篇 + 烧录 1 篇 + 自驱 1 篇"共 12 篇继续新建——见后续任务）

- [ ] 每篇指南包含：用途、前置条件、命令、步骤、参数、输出、成功标志、常见问题、依赖文件清单与移植。
- [ ] 写中文手册（命令、路径、变量、终端输出保留英文）。
- [ ] `05_Documentation/operation_guides/README.md` 列出推荐阅读顺序 + 一段"日常流程"示例。

### Task 3: 模板管理与同步脚本

**文件：**
- 改：`02_Template_Management/new_project_bat/AGENTS.md`
- 改：`02_Template_Management/update_scripts_bat/AGENTS.md`
- 改：`02_Template_Management/update_bat/AGENTS.md`
- 改：`02_Template_Management/daily_report_bat/AGENTS.md`
- 改：`02_Template_Management/weekly_report_bat/AGENTS.md`
- 改：`02_Template_Management/monthly_report_bat/AGENTS.md`

- [ ] 写每篇 AGENTS.md 包含：用途、调用、参数、输出、依赖、已知问题、后续工作、依赖文件清单与移植。
- [ ] 验证 `update_scripts.bat` 同步清单 8 项（缺一即 bug）。

### Task 4: 操作手册交叉链接

- [ ] 在 `01_Build_Automation/*/AGENTS.md` 里加 "operation_guides" 段，链接到对应中文指南。
- [ ] 在 `02_Template_Management/*/AGENTS.md` 里加链接。
- [ ] 在 `03_Helper_Libraries/*/AGENTS.md`、`04_File_Watcher/*/AGENTS.md` 里加链接。

### Task 5: 根索引文件

**文件：**
- 改：`README.md`
- 改：`MANIFEST.md`
- 改：`_REPOSITORY_STRUCTURE.md`
- 改：`AGENTS.md`（根）

- [ ] 三个根索引文件加 11 篇指南 + 12 个 per-script AGENTS 的引用。
- [ ] 根 `AGENTS.md` 加一节说明「依赖打包」规约（自我包含包）。
- [ ] 在 README.md 加 "## 快速链接" 段。

### Task 6: 跟踪与约定

**文件：**
- 改：`_tracking/CHANGELOG.md`
- 改：`_tracking/TODO.md`
- 改：`_tracking/IMPROVEMENTS.md`
- 改：`_tracking/PITFALLS.md`
- 新建：`_tracking/AGENTS.md`

- [ ] 7-13 之后到 7-16 之前的工作分阶段写 CHANGELOG entry。
- [ ] 把 7-13 之前就完成的 cleanup 工作写一条 `Initial commit and reorganization` entry。
- [ ] `_tracking/AGENTS.md` 解释 TODO/IMPROVEMENTS/CHANGELOG/PITFALLS 四个文件的用法。

### Task 7: 全仓库审计

- [ ] 对所有新建 / 改过的 `.bat` / `.ps1` 跑 "ASCII-only output + `chcp 65001 > nul` 头行 + 单一 `exit /b`" 审计。
- [ ] 验证每个 per-script `AGENTS.md` 的"依赖清单"段齐全。
- [ ] 在 `_tracking/CHANGELOG.md` 加 7-15 的 "per-script dependency packaging" entry。
- [ ] 在 `_tracking/PITFALLS.md` 加 "PITFALLS 自动化检查" 段：duplicate label / BOM 字节 / 缺失 `.ps1` 配套 / `if () (...)` 内的 `exit /b`。

### Task 8: 烧录验证 + JLink RTT

- [ ] 新建 `01_Build_Automation/flash_bat/flash.bat` + `AGENTS.md`。
- [ ] 新建 `05_Documentation/templates/{app_rtt_log.h, rtt/segger_rtt_stub.{h,c}, rtt/rtt_config.h.example}`。
- [ ] `build.bat` 加 `flash` 子命令。
- [ ] `new_project.bat` 加拷贝清单；`update_scripts.bat` 加 `FILE_FLASH_*` 同步变量。
- [ ] 新建 `05_Documentation/operation_guides/11-flash.md`。
- [ ] `project.env.bat.example` 加 `JLINK_*` / `RTT_LOG_ENABLE`。
- [ ] 在 `_REPOSITORY_STRUCTURE.md` 第 2 节加 `flash_bat/` 行。

### Task 9: codex 端到端自驱工作流

- [ ] `codex_prompt_library.md` 新增 §12 5 步 SOP（理解需求 → 计划 → 修改 → 验证 → 报告）。
- [ ] 新建 `05_Documentation/operation_guides/12-self-driven-flow.md`。
- [ ] 根 `AGENTS.md` 新增顶级章节"codex 自驱工作流禁止条款（硬约束）"——目前仅保留最后两条：daily 报告追加 + 不动 `06_Project_Examples/`。
- [ ] 新建 `06_Project_Examples/_index.md` 澄清 06 是部署参考、不是 codex 调研源。
- [ ] `05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md` 加 `B++` 启用清单。

### Task 10: 全项目翻译

- [ ] 所有英文 .md 文档转为中文（保留命令、路径、变量、英文术语）。
- [ ] `06_Project_Examples/AGENTS.md` 我之前加了中文段"与 codex 自驱工作流的关系"，整篇翻成中文。
- [ ] `_tracking/CHANGELOG.md` entry 标题保留英文（commit log 风格），body 翻译成中文。
- [ ] `_tracking/PITFALLS.md` entry 标题保留英文，body 翻译成中文。
- [ ] 根 `AGENTS.md` 自驱工作流禁止条款只保留最后两条硬约束。

### 验收清单

- [ ] 新项目的 `new_project.bat` 在一个干净项目上跑通
- [ ] 12 篇操作指南都能在浏览器里读到，命令都能复制粘贴
- [ ] 每个 per-script `AGENTS.md` 6 段齐全
- [ ] `git status` 干净、`git diff` 跟预期一致
- [ ] `git push` 后 GitLab/GitHub 渲染 `.md` 没乱码
- [ ] CHANGELOG 时间线连贯，TODOs 都有 owner

# project_docs_scaffold — 新工程接入

把一个新工程接进本工作区的**文档体系**：建 `docs\`、写七份文档骨架、
建 git 仓、在工作区 `AGENTS.md` 登记路由表、刷新芯片级派生视图。

对应工作区总纲 `docs\WORKSPACE_MANAGEMENT.md` §10「新工程接入清单」。

## 为什么实现放在这里（不在 MCP 插件里）

| 仓 | 远端 | 跨设备同步 | 放什么 |
|---|---|---|---|
| **本仓**（脚本仓） | ✅ 有（个人 GitHub 账户） | ✅ 公司 ↔ 家 | **实现 + 模板**（本目录） |
| MCP 插件 `tools\myself_mcp\mcp-automation-stack` | ❌ 无 | ❌ | **薄壳**：只调用本目录的 PS1 |

插件的定位是"薄壳"——它不重复实现动作，只把这里的 PS1 暴露成 MCP 工具。
把实现放在有远端的脚本仓，插件丢了也能在本机直接跑 PS1，
换一台机器（公司/家）clone 脚本仓后照样能用。

## 文件

| 文件 | 作用 |
|---|---|
| `scaffold_project_docs.ps1` | 接入实现（建结构、写文档、git init、登记路由表、跑聚合） |
| `audit_project_docs.ps1` | 入库自查（绝对路径 / 工程外路径 / 死链 / 聚合幂等） |
| `templates\*.md` | 七份文档骨架（`INDEX` / `STATUS` / `DECISIONS` / `KNOWN_ISSUES` / `WRITEBACK_RULES` / `PRECHECK_CHECKLIST` / `NOTES`） |
| `templates\PROJECT_META.psd1` | 芯片归属声明（第八份文件，聚合脚本按它分组） |

## 用法

```powershell
# 先预览（不落盘）
pwsh -NoProfile -File scaffold_project_docs.ps1 `
    -WorkspaceRoot D:\working_file\WorkSpace `
    -ProjectPath GD_Micro\GD32A511_NewProj `
    -ProjectName GD32A511_NewProj -Chip GD32A511 `
    -Role "单模块试验工程" -DryRun

# 真做
pwsh -NoProfile -File scaffold_project_docs.ps1 ... （去掉 -DryRun）

# 入库前自查
pwsh -NoProfile -File audit_project_docs.ps1 `
    -ProjectRoot D:\working_file\WorkSpace\Project\XTD\GD32A511_DEMO_PJ `
    -WorkspaceRoot D:\working_file\WorkSpace
```

`ProjectPath` 相对路径按「相对 `<工作区根>\Project\`」解释，也接受绝对路径。
工作区根必须同时含 `Project\` 与 `shared\`，否则报错退出（不建任何目录）。

## 模板的三个坑（改模板前先看）

1. **`KNOWN_ISSUES.md` 模板里不能出现 `###` 开头的行。**
   聚合脚本把每一条 `###` 开头的行都当成一个条目，**不跳过注释块和代码块**。
   所以条目骨架示例只放在 `WRITEBACK_RULES.md`（脚本不解析它），
   `KNOWN_ISSUES.md` 里用文字描述指向它。
2. **`WRITEBACK_RULES.md` 模板可以放 `###` 示例行**（脚本只解析 `KNOWN_ISSUES.md`）。
3. **`PROJECT_META.psd1` 模板里的 `{{CHIP}}` 会被替换成数组字面量**
   （`@('GD32A511')` / `@('A','B')` / `@()`），不是裸字符串。
   写完脚本会立刻 `Import-PowerShellDataFile` 验一遍：解析失败 = 芯片归属丢失，
   本工程的条目会进未归类视图。

## 芯片归属（`PROJECT_META.psd1`）

派生视图按芯片分组，归属写在**工程仓内**，随仓入库：

```powershell
@{ Chip = @('GD32A511') }     # 多个：@('GD32A511', 'YTM32B1MD1')
```

写工作区根而不是工程仓是错的 —— 工作区根不是 git 仓库，
别人 clone 后在自己机器上没有那张映射表，聚合出来是空视图。

## 与 `new_project.bat` 的分工

| 谁 | 管什么 |
|---|---|
| `new_project.bat` | `.scripts\` 自动化栈、日志目录等**运行期**产物 |
| `scaffold_project_docs.ps1` | `docs\` 七份文档、`/AGENTS.md` 与 `/docs/UM-*.pdf` 两条 **入库红线** 规则 |

两边的 `.gitignore` 写入都用"整行精确匹配"判重（`findstr /X` 同款），
各写各的规则，不会互相覆盖。

### `-NoGitignore` 什么时候必须加

本脚本改 `.gitignore` 是**整体重写**（读全文 → 追加规则 → 写回）。
两种文件会被它破坏，必须加 `-NoGitignore` 自己手工加规则：

1. **白名单式** `.gitignore`（第一行 `/*` + 逐条 `!`）—— 追加规则会插到白名单尾部，
   语义可能与原意冲突；
2. **含非 UTF-8 字节**的 `.gitignore` —— 重写会破坏原有编码。

## 维护提醒

- 改了模板 → 已在库的新工程**不会**自动更新（模板只在接入那一刻用一次）。
  要改已接入工程的文档，手改那个工程的 `docs\`。
- 改了本目录的脚本 → 跑 `update_scripts.bat` 把更新分发到各工程的 `.scripts\`。

# AGENTS.md — aggregate_known_issues_ps1

## 用途

把散落在各工程 `docs\KNOWN_ISSUES.md` 里的"已知问题"汇总成**按芯片分组**的派生视图，
让同芯片的其它工程能直接看到别人的踩坑记录，不用重复踩。

**真源在工程内**（各工程 `docs\KNOWN_ISSUES.md` + `docs\PROJECT_META.psd1`，
两者都随工程仓入库）；本脚本**只读真源**，输出到工作区根的 `shared\chips\<芯片>\`。
**绝不要手改聚合产物** —— 下次跑脚本会被覆盖。

## 芯片归属从哪来

每个工程在**自己的仓内**用 `docs\PROJECT_META.psd1` 声明归属芯片：

```powershell
@{
    Chip = @('GD32A511')      # 可以写多颗：@('GD32A511','YTM32B1MD1')
}
```

脚本按这个声明分组：

| 情况 | 去哪 |
|---|---|
| 声明了芯片 | `shared\chips\<芯片名>\` |
| 声明了多颗 | 每颗都进一份，条目在该芯片视图里各出现一次 |
| 没声明 / 声明为空 / 文件语法错 | `shared\unclassified\`，**不污染任何芯片视图** |

> **为什么归属写在工程仓里，不写在工作区根**：工作区根不是 git 仓库，
> 在那儿放一张"工程 → 芯片"映射表，别人 clone 后在自己机器上没有那张表 →
> 聚合出**空视图**。归属必须和它描述的东西（工程真源）待在一起。

`psd1` 是 PowerShell 数据文件，`Import-PowerShellDataFile` 只读受限语言（纯数据），
**不会执行任意代码**。

## 调用方式

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File aggregate_known_issues.ps1 -WorkspaceRoot <工作区根>
```

在**工作区根**执行。`-WorkspaceRoot` 不给时脚本会自己向上找同时含 `Project\` 与
`shared\` 的祖先目录。

| 参数 | 作用 |
|---|---|
| `-WorkspaceRoot <目录>` | 工作区根（默认自动探测） |
| `-Chip <芯片名>` | **筛选器**：只聚合这几颗芯片（留空 = 全部，按声明分组） |
| `-OutputDir <目录>` | 覆盖输出目录（只能配合单个 `-Chip` 使用） |
| `-Quiet` | 只输出错误 |

⚠️ **多颗芯片用逗号分隔**（`-Chip A,B`）。不要重复传同名参数
（`-Chip A -Chip B`）—— PowerShell 的参数绑定器会直接报"多次指定了参数"并拒绝调用，
脚本根本跑不起来。这是 PowerShell 自身的限制，不是脚本缺陷。

## 输入 / 输出

**输入**：各工程 `docs\KNOWN_ISSUES.md`（UTF-8，兼容 BOM）+ 同目录的 `docs\PROJECT_META.psd1`。

**输出**（写到 `<工作区根>\shared\`）：

```
shared\chips\<芯片名>\KNOWN_ISSUES.md          ← 完整清单（按作用域分组）
shared\chips\<芯片名>\KNOWN_ISSUES_SUMMARY.md  ← 摘要，给 AGENTS_IMPORTS 内联用
shared\unclassified\{KNOWN_ISSUES.md,KNOWN_ISSUES_SUMMARY.md}  ← 未声明归属的工程
```

**只写派生视图，不改任何源文件**，重复跑结果完全一致（幂等）。

工程改了归属或被移出工作区后，它原来那份视图会被**自动清空**（打印
`[INFO] 清理过期视图：...`），避免旧视图继续显示已经不属于它的条目。
清理只碰 `shared\chips\*` 与 `shared\unclassified`，不动 `shared\README.md`。

## 退出码与告警

正常结束打印 `[OK] 来源数 / 条目数 / 合并条目数`。

| 告警 | 含义 |
|---|---|
| `ID 撞号` | 同一个 ID 落在两个不同条目上，后者已自动改名，人工去源文件改掉 |
| `ID 不一致` | 同一组来源写了不同 ID，取其中第一个作显示 ID |
| `作用域不一致` | 同一组来源的作用域不同，聚合取最通用的那个 |
| `同一文件内 ID 重复` | 同一个源文件里同一个 ID 写了多次，要合并成一条 |
| `疑似重复` | 指纹不同但标题相似度 ≥ 0.60，人工判断是不是同一个坑 |
| `没有任何工程声明芯片 X` | `-Chip` 筛到了没有工程声明的芯片，该芯片的视图不会生成 |
| `有 N 个工程没声明芯片归属` | 这些工程的条目进了未归类视图 |

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `03_Helper_Libraries/aggregate_known_issues_ps1/aggregate_known_issues.ps1`（本文件） |
| 仓库内相关文件 | `docs/KNOWN_ISSUES_FORMAT.md`（条目格式与聚合规则的**规范正本**） |
| 项目本地必填文件 | `<工程根>\docs\KNOWN_ISSUES.md`、`<工程根>\docs\PROJECT_META.psd1` |
| 外部工具依赖 | PowerShell 5.1+ |
| Bundle 根 | **不入库** —— 脚本留在脚本仓，在工作区根直接跑 |

> 派生视图**不入库**：工作区根不是 git 仓库，派生视图只在本机存在。
> 别人 clone 工程后在自己的工作区跑一次本脚本即可重建。

## 已知问题

- **条目格式不能出现 `###` 开头的行**（模板里也不许放 `###` 示例行）——
  脚本把每条 `###` 行都当条目，**不跳过注释块和代码块**。
- **聚合键是标题指纹，不是人工写的 ID**。多人协作时人工编号必然撞号，
  按 ID 合并会把两个不同的坑混成一条（误合并比知识分裂更危险）。
  同一个坑在多个工程出现时，**标题写成一致**才会自动合并。
- `-OutputDir` 只能配合**单个** `-Chip` 用；多颗芯片各自输出到自己的目录。
- 脚本**不修改任何源文件**；条目 ID 撞号之类的问题只能人工去源文件改。

## 未来工作

- 条目 ID 分配规则化（目前 ID 只是显示，身份靠标题指纹）。
- 派生视图支持按作用域过滤。

## Transplant checklist

本脚本**不进项目**（它是工作区级的，留在脚本仓）。

```powershell
# 在工作区根执行
pwsh -NoProfile -ExecutionPolicy Bypass -File <脚本仓>\03_Helper_Libraries\aggregate_known_issues_ps1\aggregate_known_issues.ps1 -WorkspaceRoot <工作区根>

# 只看某颗芯片
pwsh -NoProfile -ExecutionPolicy Bypass -File <脚本仓>\...\aggregate_known_issues.ps1 -WorkspaceRoot <工作区根> -Chip GD32A511
```

跑完检查 `shared\chips\<芯片>\KNOWN_ISSUES.md` 是否生成、条目数是否符合预期。
入库自查（绝对路径 / 工程外路径 / 死链 / 幂等）用
`02_Template_Management/project_docs_scaffold/audit_project_docs.ps1`。
# 仓库结构 — 脚本如何组织

> 本文定义**仓库如何组织**以及**如何新增脚本**时遵循的一致规则。读这份之前先读 `AGENTS.md`（根）了解每个脚本必须遵守的规则。

## 1. 顶层布局

```
Automated_Script_Summary/
|-- AGENTS.md                       (规则总册)
|-- README.md                       (仓库入口)
|-- MANIFEST.md                     (文件索引)
|-- _REPOSITORY_STRUCTURE.md        (本文件)
|-- _tracking/                      (TODO / IMPROVEMENTS / CHANGELOG / PITFALLS)
|
|-- 01_Build_Automation/            (封装编译流程的脚本)
|-- 02_Template_Management/         (引导新项目、同步模板的脚本)
|-- 03_Helper_Libraries/            (其它脚本共用的 helper)
|-- 04_File_Watcher/                (响应文件系统事件的脚本)
|-- 05_Documentation/               (per-project 模板与提示词库)
|-- 06_Project_Examples/            (完整样例)
|
|-- (future) 08_*, 09_*, 10_* ...   (新分类)
`-- (future) NN_<ToolChain>_*       (新工具链，详见第 3 节)
```

### 文件夹命名约定

- 数字前缀（`01_`、`02_` ...）= **脚本分类**（跨工具链通用）
- 下划线前缀（`_tracking`、`_REPOSITORY_STRUCTURE`）= **元数据**（不是脚本）
- 文件夹名用 `PascalCase_with_underscores`
- 数字统一两位、零填充（保证排序时整齐）

## 2. 当前分类（01-07）

| # | 文件夹 | 内容 | 例子 |
|---|---|---|---|
| 01 | `01_Build_Automation/` | 封装构建工具的脚本 | `build.bat`、`fix_build.bat`、`flash.bat` |
| 02 | `02_Template_Management/` | 引导新项目、同步模板的脚本 | `new_project.bat`、`update_scripts.bat` |
| 03 | `03_Helper_Libraries/` | 其它脚本共用的 helper | `common.bat`、`compare_hash.ps1` |
| 04 | `04_File_Watcher/` | 文件系统事件处理器 | `auto_build_watcher.ps1` |
| 05 | `05_Documentation/` | 模板、提示词库、检查清单 | `AGENTS.md`、`README.md`、提示词库 |
| 06 | `06_Project_Examples/` | 完整样例 | `YTM32B1MD1_FlexCAN/` |
| 07 | `07_Tracking/` | TODO / IMPROVEMENTS / CHANGELOG | （见 `_tracking/` 段） |

**注意**：`07_Tracking/` 和 `_tracking/` 同时存在。`07_` 前缀让它在数字排序中跟其它分类对齐，下划线前缀说明它是 meta，不是脚本。两种风格选一种，**后续统一用 `_tracking/`**。

## 3. 新增脚本

### 第 1 步：确定分类

问自己：「这个脚本的主要职责是什么？」

| 职责 | 放哪里 |
|---|---|
| 封装构建工具、抓日志 | `01_Build_Automation/` |
| 引导新项目、同步模板 | `02_Template_Management/` |
| 共用 helper | `03_Helper_Libraries/` |
| 响应文件系统事件 | `04_File_Watcher/` |
| per-project 模板（AGENTS.md、README、提示词库） | `05_Documentation/` |
| 完整样例 | `06_Project_Examples/` |

**都不合适**？看第 5 节建新分类。

### 第 2 步：选目录名

目录名 = **脚本文件名（去掉扩展名）**。

- `weekly_report.bat` 放在 `01_Build_Automation/weekly_report_bat/weekly_report.bat`（驼峰转蛇形）

这样设计的好处：

- 文件管理器里能按字典序排
- `find` / `ls` 容易搜
- 目录名跟里面的脚本对应（默认一个目录一个脚本）

### 第 3 步：往目录里放正确的文件

每个脚本目录必须包含：

| 文件 | 是否必填 | 用途 |
|---|---|---|
| `<script>.bat`（或 `.ps1`） | **必填** | 脚本本身 |
| `AGENTS.md` | **必填** | per-script 手册（参考根 `AGENTS.md` 写哪些段） |
| `README.md` | 可选 | 只在脚本需要长篇文档时加（一般 AGENTS.md 就够） |
| `tests/` | 可选 | 自动化测试 |
| `examples/` | 可选 | 例子调用与预期输出 |

### 第 4 步：更新 tracking 文件

- 在 `_tracking/CHANGELOG.md` 加一行（带日期）
- 如果这个 task 在 `TODO.md` 里，从那里删掉
- 如果脚本改了 bootstrap 流程（被 `new_project.bat` 拷贝）：
  - 改 `02_Template_Management/new_project_bat/new_project.bat` 加上它
  - 改 `02_Template_Management/update_scripts_bat/update_scripts.bat` 同步它

### 第 5 步：提交 + 推送

```bash
git status
git add -A
git commit -m "Add <script_name>: <one-line summary>"
git push
```

## 4. 新增分类（08、09、...）

出现以下情况时新建顶层分类：

- 你有 **3 个以上**脚本，共享同一个新职责
- 现有的 01-06 分类都不合适（或者会变得太拥挤）

**命名**：`NN_<CategoryName>/`，NN 是下一个可用数字。

**分类级 `AGENTS.md` 约定**：每个分类目录应该有一个顶层的 `AGENTS.md` 说明这个分类放什么。参考 `05_Documentation/AGENTS.md`。

## 5. 新增工具链或领域

如果你要为**不同工具链**（比如 GCC ARM、Keil MDK、ESP-IDF）写脚本，约定：

```
<NN>_<ToolChainName>/
    build/
        <script_name>/
    fix/
        <script_name>/
    helper/
        <script_name>/
    docs/
        ...
    examples/
        ...
```

**例子**：GCC ARM 工具链

```
08_GCC_ARM/
    build/
        arm_make_bat/         (arm-none-eabi-make 包装)
    fix/
        arm_fix_bat/          (compile-fix 循环)
    helper/
        arm_common_bat/       (gcc 专用环境加载器)
    docs/
        AGENTS_md/            (gcc 专属规则)
    examples/
        stm32cube_project/    (完整样例)
```

**重要**：不要把不同工具链的脚本混在一起。如果一个脚本同时支持 IAR 和 GCC ARM，就放 `_shared/`（见下节），或者在每个工具链下各放一份并做工具链特有的微调。

## 6. `_shared/` — 跨工具链脚本

**所有**工具链都能用的脚本（不是 IAR 专属或 GCC 专属）放这里：

```
_shared/
    prompt_libraries/         (通用 Codex 提示词)
    output_formatters/        (通用 pretty-printer)
    ...
```

判断标准：脚本里**不**包含工具链特定的路径或命令 → 放 `_shared/`。包含了 → 放特定工具链下。

## 7. 命名约定汇总

| 项 | 约定 | 例子 |
|---|---|---|
| 顶层目录 | `NN_Name/`（PascalCase） | `01_Build_Automation/` |
| Meta 目录 | `_Name/`（下划线前缀） | `_tracking/` |
| 脚本目录 | `<script_name>_<ext>/` | `build_bat/`、`fix_build_bat/` |
| 脚本文件名 | 保留大小写 | `build.bat`、`auto_build_watcher.ps1` |
| AGENTS.md | 全大写 | `AGENTS.md` |
| README.md | 全大写 | `README.md` |
| 备份目录（per-project） | `backup/`（全小写） | `06_Project_Examples/.../backup/` |

## 8. 「一个目录一个脚本」规则

**默认**：每个脚本独立一个目录。

**例外**：紧密相关的脚本可以共用一个目录，如果：

- 它们总是被一起用
- 它们是同一工具的变体（比如 `build.bat` 和 `build.ps1`，同一任务在两个 shell 下的实现）
- 目录名是按**概念**命名的，不是按单个脚本

例子：`01_Build_Automation/iarbuild_wrappers/` 可以放 `build.bat`、`build_verbose.bat`、`build_quiet.bat`，它们都是同一 wrapper 的不同变体。

## 9. 版本号

仓库里**没有**给单个脚本单独打版本号。Git 历史 + CHANGELOG.md 是真相。

**如果需要发布稳定版本**（比如 v1.0.0）：

- 在仓库根加一个 `VERSION` 文件
- 给 commit 打 tag：`git tag v1.0.0`
- 在 CHANGELOG.md 记录这个版本

**向后兼容**：

- 改脚本名 = breaking change（用脚本的人会断）
- 改脚本所在目录 = breaking change
- 加新可选 flag = 非 breaking
- 改 bug = 非 breaking（但要在 CHANGELOG 写）

## 10. 快速决策树

```
我想新增一个自动化脚本，放哪里？

  这个脚本是工具链专属（IAR / GCC / Keil）？
    YES -> 它适合某个已有分类（01-06）吗？
             YES -> <那个分类>/<script_name>_<ext>/
             NO  -> 建 08_<新工具链>/ 并按第 5 节来
    NO  -> 它是其它脚本共用的 helper 吗？
             YES -> _shared/<script_name>_<ext>/
             NO  -> 新建一个顶层分类。
```

```
我想新增文档（AGENTS.md、README 等），放哪里？

  是单个脚本专属的？
    YES -> <脚本目录>/ (跟脚本放一起)
  是某个分类的（例如所有 03_Helper_Libraries）？
    YES -> <分类>/AGENTS.md（脚本上层一级）
  是 per-project 模板（要被 copy 到项目里）？
    YES -> 05_Documentation/ (这样 new_project.bat 可以 copy)
  是仓库级别的（规则、约定）？
    YES -> 仓库根（AGENTS.md、README.md、MANIFEST.md、本文件）
```

## 11. 反模式

- **不要**把多个无关的脚本塞同一个目录
- **不要**在同一脚本目录里混工具链
- **不要**在目录名里用空格或特殊字符
- **不要**跳过写 per-script `AGENTS.md`——未来的你（或接手的人）会忘掉脚本干嘛的
- **不要**在仓库根加新文件，除非这文件管整仓库
- **不要**改既有脚本的路径或名字而不写 CHANGELOG（会断下游用户）

## 12. Per-script 依赖包

每个脚本目录的 `AGENTS.md` 必须包含一个**依赖清单**段，并在末尾给一个**Transplant checklist**。对应的中文指南在 `05_Documentation/operation_guides/` 下，必须包含「依赖文件清单与移植」段，里面有 `copy` / `xcopy` / PowerShell `Copy-Item` 命令，以及「移植后验证」段。

完整规则见根 `AGENTS.md` 第 `### 6. Dependency Packaging (self-contained script bundles)` 段。规则改的时候同步审一遍所有指南。

**对烧录脚本（flash）的特殊约定**：把 wrapper 放到 `01_Build_Automation/<flash_bat>/<flash>.bat`（调 `JLink.exe` 的那个），然后同步加进 `new_project_bat` 和 `update_scripts_bat` 的拷贝清单里。Per-project 的 `.scripts\flash.bat` 配 `build.bat flash` 是规范位置；`flash.bat` 自己**不**调 `build.bat`。

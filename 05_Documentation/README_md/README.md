# Codex IAR 自动化模板

面向 IAR Embedded Workbench 项目的可移植「构建 + 编译失败自修」自动化，集成 OpenAI Codex CLI。

---

## 目录

1. [这个模板提供什么](#1-这个模板提供什么)
2. [新项目 5 分钟上手](#2-新项目-5-分钟上手)
3. [日常用法](#3-日常用法)
4. [模板升级后更新现有项目](#4-模板升级后更新现有项目)
5. [向模板新增自动化脚本](#5-向模板新增自动化脚本)
6. [参考资料](#6-参考资料)

---

## 1. 这个模板提供什么

**bootstrap 后每个项目里都会有的文件：**

| 文件 / 文件夹 | 用途 |
|---|---|
| `.scripts/build.bat` | 包装 `iarbuild`，把日志抓到 `build_logs/` |
| `.scripts/fix_build.bat` | 编译失败时调 Codex 自动修 |
| `.scripts/lib/common.bat` | 共用 helper（加载 `project.env.bat`） |
| `.scripts/lib/compare_hash.ps1` | SHA256 哈希 helper（给 `update.bat` 用） |
| `.scripts/project.env.bat` | **per-project 配置**（gitignore，自己编辑） |
| `.scripts/update.bat` | 项目内拉取模板更新的薄包装 |
| `AGENTS.md` | 给 Codex 看的团队协作规则 |
| `build_logs/` | 自动创建，gitignore |

**留在模板目录、不下发到项目的文件：**

| 文件 | 用途 |
|---|---|
| `new_project.bat` | 新项目一键 bootstrap |
| `update_scripts.bat` | 真正的更新逻辑（被 `.scripts\update.bat` 调用） |
| `project.env.bat.example` | 填 `project.env.bat` 时参考 |
| `AGENTS.md` | 单一来源，bootstrap 时拷到项目 |
| `README.md` | 本文件 |

---

## 2. 新项目 5 分钟上手

### 前置条件

开始前确认：

- [ ] **IAR Embedded Workbench** 已装（任意 8.x / 9.x 版本）
- [ ] 项目里有 IAR `.ewp` 文件（例如 `EWARM/MyProject.ewp`）
- [ ] 知道 IAR 的 **Build Configuration 名**（在 IAR 工程下拉框里能看到：`Debug` / `Release` / `FLASH` 等）
- [ ] **Codex CLI** 已装且 `codex` 在 `PATH`（跑 `where codex` 验证）

### 第 1 步：定位模板

模板在本机某个目录，例如：

```
C:\Users\25237\Documents\Codex\2026-07-13\codex-cli\outputs\template\
```

bootstrap 之后项目本身不依赖这个路径。

### 第 2 步：在项目根打开终端

```bat
cd D:\path\to\my-new-project
```

通过列 IAR 工程确认你在对的位置：

```bat
dir EWARM\MyProject.ewp
```

### 第 3 步：跑 bootstrap

```bat
C:\path\to\template\new_project.bat
```

会看到：

```
============================================================
 Bootstrap Codex automation into:
 D:\path\to\my-new-project
============================================================
Copying scripts...
[OK] Created .scripts\project.env.bat
[OK] Appended entries to .gitignore
```

脚本会做：

- 创建 `.scripts\` 目录
- 拷贝 `build.bat`、`fix_build.bat`、`lib\`
- 从模板创建 `.scripts\project.env.bat`
- 更新 `.gitignore`：加 `build_logs\` 等运行产物条目，并把 `.scripts\` 设成**只入库两个共享清单**
  （`agents.imports.txt` + `scripts.manifest`），脚本副本本身不入库

### 第 4 步：编辑 `project.env.bat`

打开 `.scripts\project.env.bat`，按你本机路径填：

```bat
set "PROJECT_NAME=MyProject"
set "MCU_FAMILY=STM32F407"
set "IAR_BIN=C:\Program Files\IAR Systems\Embedded Workbench 9.40\common\bin\iarbuild.exe"
set "IAR_PROJECT_FILE=MyProject.ewp"
set "IAR_CONFIG=FLASH"
```

详细的 `project.env.bat` 字段表见 `.scripts\project.env.bat` 顶部注释。

### 第 5 步：第一次构建

```bat
.scripts\build.bat build
```

如果成功（退出码 0），整个链路就 OK 了。

---

## 3. 日常用法

### 普通构建

```bat
.scripts\build.bat            REM 默认 build
.scripts\build.bat rebuild    REM full rebuild (same as build)
.scripts\build.bat clean      REM 只清中间文件
```

### 编译失败自修

```bat
.scripts\fix_build.bat         REM 默认最多 5 轮
.scripts\fix_build.bat 8       REM 最多 8 轮
```

失败时自动调 Codex 读最新 build log 改源码。`fix_build.bat` 的 prompt 里有硬约束：不改启动文件、链接脚本、IAR 工程文件，一次最多改 1 个文件，不 commit。

### 生成报告

```bat
.scripts\daily_report.bat                       REM 今天的日报
.scripts\daily_report.bat 2026-07-13            REM 补 13 号的
.scripts\daily_report.bat --append "Done"       REM 追加一行
.scripts\weekly_report.bat                      REM 周报（用 Codex 合成）
.scripts\monthly_report.bat 2026-07             REM 月报
```

详细用法见 `05_Documentation/operation_guides/` 下的中文操作手册。

### 保存即编译

在一个 PowerShell 窗口里跑（项目根目录）：

```powershell
.\.scripts\auto_build_watcher.ps1
```

`.c` / `.h` 文件保存时自动 build；失败会问你要不要 Codex 自修。

---

## 4. 模板升级后更新现有项目

```powershell
.\.scripts\update                REM dry-run，列出差异
.\.scripts\update --apply        REM 应用
.\.scripts\update --apply --no-backup   REM CI 模式
```

`project.env.bat` 永远不会被覆盖。

---

## 5. 向模板新增自动化脚本

1. 选分类（01-06），参考 `_REPOSITORY_STRUCTURE.md`
2. 把脚本放到 `<分类>/<script_name>_<ext>/`
3. 同一目录加 `AGENTS.md`（按 6 段规范）
4. 更新 `MANIFEST.md` 表格
5. 如果脚本属于 bootstrap 流程（被 `new_project.bat` 拷贝），同步改 `new_project.bat` 和 `update_scripts.bat`
6. 在 `_tracking/CHANGELOG.md` 加一行
7. commit

---

## 6. 参考资料

- `AGENTS.md`（仓库根）— 全仓库规则总册
- `_REPOSITORY_STRUCTURE.md` — 仓库组织
- `MANIFEST.md` — 文件索引
- `05_Documentation/operation_guides/` — 中文操作手册
- `05_Documentation/codex_prompt_library/codex_prompt_library.md` — Codex 提示词库
- `05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md` — 新项目配置检查清单
- `_tracking/PITFALLS.md` — 踩过的坑（改脚本前必读）

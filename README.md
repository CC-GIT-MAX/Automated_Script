# Automated Script Summary（自动化脚本汇总）

集中托管、版本受控的 Codex 自动化脚本仓库，覆盖嵌入式（IAR 等）项目以及其它需要同类工具链的工程。

## 快速链接

- **[AGENTS.md](AGENTS.md)** — 全仓库规则总册（先读这份）
- **[_REPOSITORY_STRUCTURE.md](_REPOSITORY_STRUCTURE.md)** — 仓库如何组织、如何新增脚本
- **[_tracking/TODO.md](_tracking/TODO.md)** — 待办任务
- **[_tracking/IMPROVEMENTS.md](_tracking/IMPROVEMENTS.md)** — 后续想法
- **[_tracking/CHANGELOG.md](_tracking/CHANGELOG.md)** — 变更历史
- **[MANIFEST.md](MANIFEST.md)** — 文件索引
- **[新项目快速指引](05_Documentation/operation_guides/00-quick-start.md)** — 5 分钟把整套脚本装到新项目并跑通第一次编译
- **[操作手册](05_Documentation/operation_guides/README.md)** — 每个脚本的详细步骤、参数、排错方法

## 仓库里都有什么

```
Automated_Script_Summary/
|-- AGENTS.md                       (规则总册)
|-- README.md                       (本文件)
|-- MANIFEST.md                     (文件索引)
|-- _REPOSITORY_STRUCTURE.md        (仓库组织说明)
|
|-- 01_Build_Automation/            (build.bat / fix_build.bat / flash.bat)
|-- 02_Template_Management/         (new_project.bat / update_scripts.bat / update.bat)
|-- 03_Helper_Libraries/            (common.bat / compare_hash.ps1)
|-- 04_File_Watcher/                (auto_build_watcher.ps1)
|-- 05_Documentation/               (AGENTS.md 模板、README、提示词库)
|-- 06_Project_Examples/            (YTM32B1MD1 FlexCAN 参考样例)
|
`-- _tracking/                      (TODO / IMPROVEMENTS / CHANGELOG / PITFALLS)
```

数字前缀的目录（`01_` ~ `06_`）是**脚本分类**。下划线前缀的目录（`_tracking`、`_REPOSITORY_STRUCTURE`）是**元数据**。完整命名规则见 [_REPOSITORY_STRUCTURE.md](_REPOSITORY_STRUCTURE.md)。

每个子目录都有自己的 `AGENTS.md`，写本脚本专属的规则。

## 这个仓库怎么用

这是一个**汇总 + 治理 + 分发**性质的仓库，**不是运行时**。真正的脚本要部署到目标项目的 `.scripts\` 目录下使用——通过运行 `new_project.bat` 或 `update.bat` 完成。

如果要在新项目里启用这套自动化，看 [05_Documentation/README_md/README.md](05_Documentation/README_md/README.md) 里的 step-by-step 指南。

## 新增脚本流程

见 [_REPOSITORY_STRUCTURE.md](_REPOSITORY_STRUCTURE.md)。要点：

1. 选好分类（01-06，或者新开 07+）
2. 把脚本放到 `<分类>/<script_name>_<ext>/` 下
3. 同一目录里加 `AGENTS.md`
4. 在 `_tracking/CHANGELOG.md` 加一行
5. 如果脚本属于 bootstrap 流程（被 `new_project.bat` 拷贝），需要同步更新 `new_project.bat` 和 `update_scripts.bat`

## Git 工作流

```bash
git status                    # 看哪些文件改了
git add -A                    # 暂存全部
git commit -m "Describe change"
git push origin main
```

推送前自检：

- [ ] `_tracking/CHANGELOG.md` 加了今天这行
- [ ] `_tracking/TODO.md` 里完成的事项已挪到 CHANGELOG.md
- [ ] 所有改动的脚本对应的 per-script `AGENTS.md` 也同步更新
- [ ] per-script `AGENTS.md` 遵循 6 段规范

## 仓库信息

- **Remote**: `git@github.com-personal:CC-GIT-MAX/Automated_Script.git`
- **Local path**: `D:\working_file\WorkSpace\scripts\Automated_Script_Summary`
- **Created**: 2026-07-13

## 脚本依赖包（per-script bundle）

每个脚本都自带显式的依赖清单（在它的 per-script `AGENTS.md` 里有英文版，在对应的 `05_Documentation/operation_guides/*.md` 里有中文「依赖文件清单与移植」段）。如果只想在项目里用**单个**脚本，照那张表复制即可；要用整套就直接 `Copy-Item -Recurse` 整个仓库，或者跑 `new_project.bat`。

规则定义在根 `AGENTS.md` 的 `### 6. Dependency Packaging (self-contained script bundles)` 段。

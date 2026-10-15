# MANIFEST.md — 完整文件索引

> 自动生成的仓库文件索引。需要找具体文件时用它当速查表。

## 根目录文件

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | 规则总册（通用规则 + 贡献指南） |
| `README.md` | 仓库总览与快速链接 |
| `_REPOSITORY_STRUCTURE.md` | 仓库如何组织、如何新增脚本 |
| `MANIFEST.md` | 本文件 |
| `.gitignore` | git 忽略规则 |

## 01_Build_Automation/

| 文件 | 用途 |
|---|---|
| `build_bat/build.bat` | 包装 `iarbuild`，抓日志 |
| `build_bat/AGENTS.md` | `build.bat` 手册 |
| `fix_build_bat/fix_build.bat` | 编译失败后 Codex 自动修复循环 |
| `fix_build_bat/AGENTS.md` | `fix_build.bat` 手册 |
| `flash_bat/flash.bat` | 用 JLink.exe 把 IAR 镜像烧录到芯片，抓日志 |
| `flash_bat/AGENTS.md` | `flash.bat` 手册 |

## 02_Template_Management/

| 文件 | 用途 |
|---|---|
| `new_project_bat/new_project.bat` | 引导新项目 |
| `new_project_bat/AGENTS.md` | `new_project.bat` 手册 |
| `update_scripts_bat/update_scripts.bat` | 模板到项目的同步（核心） |
| `update_scripts_bat/AGENTS.md` | `update_scripts.bat` 手册 |
| `update_bat/update.bat` | 项目内调用 `update_scripts.bat` 的薄包装 |
| `update_bat/AGENTS.md` | `update.bat` 手册 |

## 03_Helper_Libraries/

| 文件 | 用途 |
|---|---|
| `common_bat/common.bat` | 加载 `project.env.bat`、规范化路径 |
| `common_bat/AGENTS.md` | `common.bat` 手册 |
| `compare_hash_ps1/compare_hash.ps1` | SHA256 文件比较 |
| `compare_hash_ps1/AGENTS.md` | `compare_hash.ps1` 手册 |

## 04_File_Watcher/

| 文件 | 用途 |
|---|---|
| `auto_build_watcher_ps1/auto_build_watcher.ps1` | 文件保存即触发构建 |
| `auto_build_watcher_ps1/AGENTS.md` | watcher 手册 |

## 05_Documentation/

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | 文档目录概览 |
| `AGENTS_md/AGENTS.md` | per-project `AGENTS.md` 模板 |
| `README_md/README.md` | 用户面向的快速上手 |
| `codex_prompt_library/codex_prompt_library.md` | 所有 Codex 提示词 |
| `fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md` | 新项目配置检查清单 |
| `templates/app_rtt_log.h` | per-project 统一日志 API（`RTT_LOG_*` 宏） |
| `templates/rtt/segger_rtt_stub.h` | RTT stub 头（API 与 SEGGER_RTT 一致） |
| `templates/rtt/segger_rtt_stub.c` | RTT stub 实现（需要替换为官方 SEGGER_RTT） |
| `templates/rtt/rtt_config.h.example` | per-project RTT 配置模板 |
| `templates/AGENTS.md` | `templates` 目录手册 |
| `operation_guides/11-flash.md` | 烧录 + JLink RTT Viewer 操作流程 |
| `operation_guides/12-self-driven-flow.md` | codex 自驱工作流操作流程 |

## 06_Project_Examples/

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | 样例目录概览 |
| `YTM32B1MD1_FlexCAN/build.bat` | 示例项目的 `build.bat` |
| `YTM32B1MD1_FlexCAN/fix_build.bat` | 示例项目的 `fix_build.bat` |
| `YTM32B1MD1_FlexCAN/flash.bat` | 示例项目的 `flash.bat` |
| `YTM32B1MD1_FlexCAN/project.env.bat` | 示例项目的 env 配置 |
| `YTM32B1MD1_FlexCAN/lib/common.bat` | 示例项目的 `common.bat` |

## _tracking/（原名 07_Tracking）

| 文件 | 用途 |
|---|---|
| `AGENTS.md` | tracking 文件夹概览 |
| `TODO.md` | 待办任务（按优先级排序） |
| `IMPROVEMENTS.md` | 后续想法 |
| `CHANGELOG.md` | 变更日志（按日期） |

> **说明**：`07_Tracking/` 在 2026-07-13 改名为 `_tracking/`，遵循「meta 文件加下划线前缀」的约定。

## 总文件数

- 脚本：9 个（覆盖 build / template / helper / watcher；新增的 `flash_bat` 在 `01_Build_Automation` 下）
- AGENTS.md：15 个（1 根 + 9 per-script + 3 分类 + 2 doc；含新增的 `flash_bat` 和 `templates`）
- 文档：4 个（README、AGENTS 模板、提示词库、填写清单）外加 `05_Documentation/templates/` 下的 per-project RTT 模板
- 跟踪：3 个（TODO、IMPROVEMENTS、CHANGELOG）

## 操作手册

| 文件 | 用途 |
|---|---|
| `05_Documentation/operation_guides/README.md` | 中文用户入口与推荐工作流 |
| `05_Documentation/operation_guides/01-new-project.md` | 引导新项目 |
| `05_Documentation/operation_guides/02-project-config.md` | 配置 `project.env.bat` |
| `05_Documentation/operation_guides/03-build.md` | 跑 IAR 编译 |
| `05_Documentation/operation_guides/04-fix-build.md` | 跑 Codex 自动修复编译错误的循环 |
| `05_Documentation/operation_guides/05-daily-report.md` | 生成日报 |
| `05_Documentation/operation_guides/06-weekly-report.md` | 生成周报 |
| `05_Documentation/operation_guides/07-monthly-report.md` | 生成月报 |
| `05_Documentation/operation_guides/08-update-scripts.md` | 预览、应用、回滚脚本更新 |
| `05_Documentation/operation_guides/09-auto-build-watcher.md` | 启动保存即编译 |
| `05_Documentation/operation_guides/10-helper-scripts.md` | 内部 helper 与配套脚本说明 |
| `05_Documentation/operation_guides/11-flash.md` | 烧录 + JLink RTT Viewer 操作流程 |
| `05_Documentation/operation_guides/12-self-driven-flow.md` | codex 自驱工作流操作流程 |

## Per-script 依赖清单

每个 per-script `AGENTS.md` 和每个 `05_Documentation/operation_guides/` 条目都包含「依赖清单 / 依赖文件清单与移植」段，列出要复制的文件和验证步骤。规则在根 `AGENTS.md` 的 `### 6. Dependency Packaging` 段。

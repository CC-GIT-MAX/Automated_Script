# AGENTS.md — script_manifest_tools

## 用途

`manifest_tools.ps1` 解析模板仓根目录的 `script_manifest.json`，支持：

- `Catalog`：列出全部脚本的 id / target / requires / 所属 profile / description（AI 检索脚本库入口）；
- `ListProfiles`：列出可用 profile；
- `Resolve`：打印某个 profile 展开依赖后的脚本列表（调试/校验用）；
- `Deploy`：把选定 profile 及其**传递依赖**（`requires`）拷贝到项目 `.scripts\`，并写入项目级 `.scripts\scripts.manifest`；
- `Sync`：读取项目 `.scripts\scripts.manifest`，只同步清单中列出的脚本（含依赖闭包）；默认 dry-run，`-Apply` 实际复制，`-NoBackup` 跳过备份。

**没有默认部署**：`Deploy` 必须给 `-Profiles`（可为空表示一个脚本都不部署），模板仓新增脚本时只需加到 `script_manifest.json` 与对应 profile，无需改 `new_project.bat`。关联脚本通过 `requires` 形成依赖闭包，例如 `fix_build` 自动带出 `build` 和 `lib/agent_cli.ps1`。

## 调用方式

```bat
REM 列出 profile
powershell -NoProfile -ExecutionPolicy Bypass -File script_manifest_tools\manifest_tools.ps1 ^
  -Action ListProfiles -RepoRoot "D:\path\to\template"

REM 按 profile 部署（示例：fix-build,update）
powershell -NoProfile -ExecutionPolicy Bypass -File script_manifest_tools\manifest_tools.ps1 ^
  -Action Deploy -RepoRoot "D:\path\to\template" -ProjectRoot "D:\path\to\project" -Profiles "fix-build,update"

REM 按项目 scripts.manifest 同步（dry-run / --apply 由 update_scripts.bat 传 -Apply）
powershell -NoProfile -ExecutionPolicy Bypass -File script_manifest_tools\manifest_tools.ps1 ^
  -Action Sync -RepoRoot "D:\path\to\template" -ProjectRoot "D:\path\to\project" [-Apply] [-NoBackup]
```

## 输入 / 输出

- 输入：`-RepoRoot`（模板仓根，含 `script_manifest.json`）、`-Action`；`Deploy`/`Sync` 需 `-ProjectRoot`；`Deploy`/`Resolve` 需 `-Profiles`（逗号或分号分隔，支持 `all`）。
- 输出：控制台 `[OK]/[DIFF]/[NEW]/[SAME]/[SKIP]` 状态；`Deploy` 写 `.scripts\scripts.manifest`（记录 `profiles` 与展开后的 `scripts`）；`Sync -Apply` 在 `.scripts\backup\<timestamp>\` 备份被覆盖的文件。
- 退出码：`0` 成功，`1` 错误（未知 profile/脚本、源文件缺失、manifest 缺失等）。

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `script_manifest.json`、`02_Template_Management/script_manifest_tools/manifest_tools.ps1`（本目录）、所有被选中 profile 引用的脚本源 |
| 项目本地必填文件 | `Deploy` 不需要；`Sync` 需要 `<project>\.scripts\scripts.manifest` |
| 外部工具依赖 | PowerShell 5.1+（`ConvertFrom-Json`、.NET SHA256） |
| Bundle 根 | 模板仓内保持 `script_manifest.json` + `02_Template_Management/script_manifest_tools\manifest_tools.ps1` 的相对布局 |
| 复制后清单 | `manifest_tools.ps1 -Action ListProfiles -RepoRoot <repo>` 返回 0 且列出 profiles |

## 已知问题

- `update` 脚本在 manifest 里标记 `"autoSync": false`：`Deploy` 会拷贝 `update.bat`，`Sync` 只打印 `[SKIP]` 不自动覆盖（避免运行中的 `update.bat` 自覆盖）；更新该脚本需手工复制。
- 现有旧项目没有 `.scripts\scripts.manifest`，`update_scripts.bat` 会继续走 legacy 硬编码清单路径；新建项目一律走 manifest 路径。

## Transplant checklist

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File manifest_tools.ps1 -Action ListProfiles -RepoRoot <repo>
powershell -NoProfile -ExecutionPolicy Bypass -File manifest_tools.ps1 -Action Resolve -RepoRoot <repo> -Profiles "fix-build"
```

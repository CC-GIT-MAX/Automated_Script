# AGENTS.md — compare_hash.ps1

## 用途

PowerShell helper，用 SHA256 比较两个文件。返回 `SAME` 或 `DIFF`（出错时返回 `MISSING_SRC` / `MISSING_DST`）到 stdout。

`update_scripts.bat` 用它做可靠的文件 diff，避免用 `fc`（`fc` 在 cmd 的 `for` 循环里有 errorlevel 传播问题）。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File compare_hash.ps1 <file1> <file2>
```

## 输入

- `$File1`（必填）— 第一个文件路径
- `$File2`（必填）— 第二个文件路径

## 输出

- `SAME` — 两个文件 SHA256 哈希相同
- `DIFF` — 两个文件哈希不同
- `MISSING_SRC` — 第一个文件不存在（退出码 1）
- `MISSING_DST` — 第二个文件不存在（退出码 1）

## 为什么不直接用 `Get-FileHash`？

`Get-FileHash` 在某些 PowerShell 5.1 环境里缺失（特别是系统精简镜像）。本脚本用 .NET 的 `[System.Security.Cryptography.SHA256]` 类直接计算，绕开 cmdlet 依赖。

## 退出码

- 0 — 成功（`SAME` 或 `DIFF`）
- 1 — 缺文件（`MISSING_SRC` 或 `MISSING_DST`）

## 依赖

无外部依赖（只用了 .NET 内置类）。

## 已知问题

- 第一次跑 SHA256 计算有 ~200ms 启动延迟（`SHA256.Create()` + `ReadAllBytes`）。在 `update_scripts.bat` 里每次扫 9 个文件，可接受。
- 大文件会全量读入内存（`ReadAllBytes`）。当前最大文件约 50KB，没问题。如果以后要 diff 巨型镜像，改用流式 hash（`SHA256.TransformBlock`）。

## 后续工作

- 改用 `System.IO.Hashing` 包的增量 hash，支持大文件
- 加 `--quiet` 模式，只退 exit code 不打 stdout

## 依赖清单（复制此脚本时一起搬）

`compare_hash.ps1` 是叶子 helper，**不**依赖任何其它仓库文件，但 `update_scripts.bat` 必须能用 `powershell -File` 调它。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/compare_hash_ps1/compare_hash.ps1` | `<TEMPLATE_DIR>\..\..\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1`（由 `update_scripts.bat` 的相对路径解析） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows（`$PSVersionTable.PSVersion`） | `System.Security.Cryptography.SHA256` 来自 .NET |

**移植命令（cmd，从新模板根跑）**

```bat
REM 哈希 helper 必须放在 update_scripts.bat 预期的相对路径
mkdir <TEMPLATE_DIR>\03_Helper_Libraries\compare_hash_ps1 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1" <TEMPLATE_DIR>\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1
```

如果镜像整个仓库（`Copy-Item -Recurse`），相对路径自动解析。

## 移植后验证

```powershell
# 1. helper 在 update_scripts.bat 预期的位置
Test-Path <TEMPLATE_DIR>\..\..\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1

# 2. 直接调用能跑
powershell -NoProfile -ExecutionPolicy Bypass -File compare_hash.ps1 compare_hash.ps1 compare_hash.ps1
# 期望 stdout: SAME, exit 0

powershell -NoProfile -ExecutionPolicy Bypass -File compare_hash.ps1 compare_hash.ps1 nonexistent.txt
# 期望 stdout: MISSING_DST, exit 1
```

# 3. update_scripts.bat 能用它
"<TEMPLATE_DIR>\update_scripts.bat" --apply
dir .scripts                                          REM 文件已拷贝
```

见 `update_scripts.bat`（通过 `powershell -File` 调它）。

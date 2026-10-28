# AGENTS.md — prune_logs.ps1

## 用途

日志保留策略：把日志目录里**最旧的**若干个文件删掉，只留下最近的 N 个。

由 `build.bat`（编译日志）和 `flash.bat`（烧录日志）在跑完之后调用，
N 来自 `.scripts\project.env.bat` 的 `KEEP_LOGS`（默认 5，`0` = 全部保留）。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File prune_logs.ps1 `
  -LogDir <日志目录> -Keep <保留个数> [-Pattern <文件名通配>] [-DryRun]
```

## 输入

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `-LogDir` | 是 | - | 日志目录。目录不存在时静默退出（退出码 0） |
| `-Keep` | 否 | 5 | 保留最新的几个。`0` = 全部保留；负数 = 全部保留 |
| `-Pattern` | 否 | `*.log` | 文件名通配符。`build.bat` 传 `<mode>_*.log`，`flash.bat` 传 `flash_*.log` |
| `-DryRun` | 否 | - | 只打印会删哪些，不真删 |

## 输出

stdout 是纯 ASCII 的状态行：

```
[OK] Log retention: kept the newest 5 file(s), removed 3 old one(s): build_20261027_101010.log, ...
[WARN] Could not remove xxx.log: <原因>
[DRY-RUN] Would remove 3 old log file(s): ...
```

没有文件要删时**不打印任何东西**（退出码 0）。

## 排序与删除范围

- 按 `LastWriteTime` **降序**排，最新的在前；保留前 N 个，其余删除。
- 只删 `-LogDir` **这个目录里**、匹配 `-Pattern` 的**文件**（不递归、不碰子目录）。
- 本次刚生成的日志一定是最新的，不会被自己删掉。
- 删除失败（文件被占用等）只打印 `[WARN]`，不中断脚本。

## 退出码

- 0 —— 完成（没有可删的也算成功）
- 1 —— 参数不对

## 依赖

无外部依赖，只用 .NET 内置类和 Windows PowerShell 5.1+ 的 `Get-ChildItem` / `Remove-Item`。

## 已知问题

- **同秒生成的日志排序可能不稳**。`LastWriteTime` 精度到秒，一秒内生成多个日志时
  保留哪几个不确定。日志文件名里带时间戳，介意的话可以把 `-Pattern` 换成按名字排序的逻辑
  （当前实现没做）。
- `-Keep 0` 表示**全部保留**，不是"一个都不留" —— 想清空请直接删目录。
- 脚本不会清理 `daily\` / `weekly\` / `monthly\` 报告目录，那些是 `.md` 不是 `.log`，
  由用户自己按需归档。

## 后续工作

- 支持"按总大小上限保留"（比如日志目录不超过 50 MB）
- 支持把被删的日志打包成一个 zip 再删

## 依赖清单（复制此脚本时一起搬）

`prune_logs.ps1` 是叶子 helper，**不**依赖任何其它仓库文件，但调用它的 `.bat` 必须能找到它。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/prune_logs_ps1/prune_logs.ps1` | `<PROJECT_ROOT>\.scripts\lib\prune_logs.ps1` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows | 枚举与删除 |
| `cmd.exe` | Windows 默认 | `.bat` 包装宿主 |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\prune_logs_ps1\prune_logs.ps1" .scripts\lib\prune_logs.ps1
```

`build.bat` / `flash.bat` 会用 `%~dp0lib\prune_logs.ps1` 找它；**找不到就跳过清理**
（不会导致构建失败）。

## 移植后验证

```bat
test -f .scripts\lib\prune_logs.ps1        REM helper 在位
findstr /C:"KEEP_LOGS" .scripts\project.env.bat   REM 配置项在

REM 造几个假日志，验证只留最新的 2 个
mkdir .scripts\logs_test 2>nul
for %%F in (a b c) do echo x> .scripts\logs_test\build_%%F.log
powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\prune_logs.ps1 -LogDir .scripts\logs_test -Keep 2 -Pattern "build_*.log"
dir .scripts\logs_test                       REM 只剩 2 个
```

见 `build.bat` / `flash.bat`（调用它）、`common.bat`（给 `KEEP_LOGS` 兜底默认值）。

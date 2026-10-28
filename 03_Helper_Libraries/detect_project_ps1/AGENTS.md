# AGENTS.md — detect_project.ps1

## 用途

PowerShell helper，扫描项目目录树，推导出**项目身份字段**并写回 `project.env.bat`。

推导规则：

| 目标字段 | 来源 |
|---|---|
| `PROJECT_NAME` | `Exe\` 目录下 `*.hex` 的文件名（去掉扩展名） |
| `BOARD_NAME` | 同上 |
| `IAR_PROJECT_FILE` | 同上 + `.ewp` |
| `IAR_PROJECT_SUBPATH` | 命中的 `.ewp` 相对于项目根的目录 |
| `MCU_FAMILY` | `project.yct` 里 `project.family` 字段 |

`.hex` 的取名规则：优先选**能与项目里某个 `.ewp` 同名**的那个；匹配不上时取文件名最短的一个，并在 stdout 打出 `[WARN]` 列出全部候选。`Backup of *.ewp` 这类备份文件不参与匹配。

`new_project.bat` 在拷完脚本、创建好 `project.env.bat` 之后调用它。`project.env.bat` 已存在时**只刷新上面这 5 个派生字段**，其余字段（`IAR_BIN` / `JLINK_*` / `IAR_CONFIG` / `LOG_DIR` / `RTT_LOG_ENABLE` 等用户字段）一个字节都不动。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File detect_project.ps1 -ProjectRoot <项目根> [-EnvFile <project.env.bat 路径>]
```

不带 `-EnvFile` 时只做检测、把结果打到 stdout，不写任何文件。

## 输入

- `-ProjectRoot`（必填）—— 项目根目录。脚本以它为基准做递归扫描。
- `-EnvFile`（可选）—— 要回写的 `project.env.bat`。

扫描时跳过这些目录：`.git`、`.scripts`、`build_logs`、`flash_logs`、`reports`、`backup`。

## 输出

stdout 是纯 ASCII 的状态行：

```
[INFO] Detecting project identity under <root>
[WARN] Multiple .hex basenames found: a, b -- using 'a' (matched IAR project file a.ewp)
[OK]   PROJECT_NAME         = p2532_FUSA
[OK]   BOARD_NAME           = p2532_FUSA
[OK]   IAR_PROJECT_FILE     = p2532_FUSA.ewp
[OK]   IAR_PROJECT_SUBPATH  = EWARM
[OK]   MCU_FAMILY           = YTM32B1MD1
[OK]   project.env.bat updated (3 field(s) changed).
```

检测不到时给 `[WARN]` 并且**不动** `project.env.bat`（例如项目还没有 `Exe\*.hex`）。

## 为什么用 ISO-8859-1 做回写

回写必须**字节级安全**：`project.env.bat` 可能被用户加过中文注释，编码可能是 GBK。用 UTF-8 读写会把这些字节改掉。

所以脚本用 `[System.Text.Encoding]::GetEncoding(28591)`（ISO-8859-1）做 **Latin-1 字节 ↔ char 一一对应**的编解码：读进来再写回去，未被修改的字节保证逐字节相同，不存在重新编码。被替换的 value 本身是纯 ASCII。

## 退出码

- 0 —— 检测完成（检测不到东西也是 0，只是打 `[WARN]`）
- 1 —— `-ProjectRoot` 不存在，或 `-EnvFile` 指向的文件不存在

## 依赖

无外部依赖。只需要 Windows PowerShell 5.1+ 和 .NET 内置类（`System.Text.Encoding`、`System.IO.File`）。

## 已知问题

- 递归扫描整个项目树。`EWARM\FLASH\BrowseInfo` 那种 IAR 浏览信息缓存目录文件很多，实测在 p2532_FUSA（约 1.2 万个文件）上整个脚本跑 1.3 秒。更大的仓库会线性变慢。
- `Get-ChildItem -Recurse` 不跟随 junction，但会进 symlink 目录。极端情况下可能重复扫描。
- `project.yct` 的 `family` 优先用 `ConvertFrom-Json` 解析 `project.family`；解析失败（比如文件带尾逗号）时回退到正则 `"family"\s*:\s*"([^"]+)"`。
- 不识别 `Exe` 之外的输出目录约定。如果某个项目把镜像放在 `Output\` 或 `Bin\`，脚本会找不到 hex，需要改 `$exeDirs` 那段。

## 后续工作

- 支持从 `.eww`（workspace 文件）推断 `IAR_CONFIG` 的候选配置名
- 支持 `.hex` 之外的镜像格式（`.bin` / `.out`）
- 把候选 hex 的消歧规则做成可配置（现在是"优先匹配 `.ewp` 同名"）

## 依赖清单（复制此脚本时一起搬）

`detect_project.ps1` 是叶子 helper，**不**依赖任何其它仓库文件，但 `new_project.bat` 必须能用 `powershell -File` 调它。

| 槽位 | 仓库内源 | 目标位置 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/detect_project_ps1/detect_project.ps1` | `<TEMPLATE_DIR>\..\..\03_Helper_Libraries\detect_project_ps1\detect_project.ps1`（由 `new_project.bat` 的相对路径解析） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows（`$PSVersionTable.PSVersion`） | `System.Text.Encoding.GetEncoding(28591)`、`System.IO.File` |

**移植命令（cmd，从新模板根跑）**

```bat
mkdir <TEMPLATE_DIR>\03_Helper_Libraries\detect_project_ps1 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\detect_project_ps1\detect_project.ps1" <TEMPLATE_DIR>\03_Helper_Libraries\detect_project_ps1\detect_project.ps1
```

镜像整个仓库（`Copy-Item -Recurse`）时相对路径自动解析。

## 移植后验证

```powershell
# 1. helper 在 new_project.bat 预期的位置
Test-Path <TEMPLATE_DIR>\..\..\03_Helper_Libraries\detect_project_ps1\detect_project.ps1

# 2. 直接调用能跑，且能看出检测结果
powershell -NoProfile -ExecutionPolicy Bypass -File detect_project.ps1 -ProjectRoot D:\path\to\project
# 期望 stdout: [INFO] + 每个检测到的字段一行

# 3. 写回是字节级安全的：回写前后 diff，只应该看到被改的那几行
Copy-Item .scripts\project.env.bat $env:TEMP\env_before.bat
powershell -NoProfile -ExecutionPolicy Bypass -File detect_project.ps1 -ProjectRoot D:\path\to\project -EnvFile .scripts\project.env.bat
Compare-Object (Get-Content $env:TEMP\env_before.bat) (Get-Content .scripts\project.env.bat)
```

见 `new_project.bat`（通过 `powershell -File` 调它）。

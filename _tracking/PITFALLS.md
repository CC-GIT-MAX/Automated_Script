# PITFALLS.md -- 自动化开发踩过的坑

这个文件记录开发自动化套件时反复出现的失败。改任何 `.bat` 或 `.ps1` 文件前先读一遍。每次问题调试花了长时间，或可能在另一个脚本里再次出现时，就新加一条。

## Entry Format

每条 entry 应该包含：

- **Symptom**: 用户或命令看到了什么
- **Root cause**: 实际的技术原因
- **Prevention**: 防止再次发生的规则
- **Safe pattern**: 必要时的最小例子

## 11. PowerShell `Set-Content -Encoding utf8` 在 Windows PowerShell 5.1 上不加 BOM

- **Symptom**: 一个刚写的含中文的 `.md` 文件（用 Notepad、某些 Markdown 渲染器等不自动 sniff UTF-8 的工具）显示乱码（比如 `鏂伴』鐩` 而不是 `新项`），同一个文件在 VSCode 里看着正常。
- **Root cause**: Windows PowerShell 5.1 的 `Set-Content -Encoding utf8` 写的是**没有 BOM 的 UTF-8**。Windows 下默认代码页是 GBK / 936（中文系统）。当编辑器看不到 BOM、也不跑显式的 UTF-8 sniff 时，会 fallback 到系统代码页，把 UTF-8 字节当 GBK 解码，产生乱码。次要原因：同一次 `Set-Content` 用的是 LF 行尾，可能让默认 CRLF 的工具出问题，也让 Git（`core.autocrlf=input` + 混合行尾）看到 `CRLF will be replaced by LF` 警告。
- **Prevention**:
  - 仓库里所有含中文的 `.md` 文件，**始终**用发 BOM 的 UTF-8 编码：

    ```powershell
    `$utf8Bom = New-Object System.Text.UTF8Encoding(`$true)
    [System.IO.File]::WriteAllText(`$path, `$text, `$utf8Bom)
    ```

  - 每次写都把行尾归一化到 LF（LF 是仓库约定 —— `git config core.autocrlf=input`）。
  - 这条规则只针对 `.md`。根 `AGENTS.md` 里禁止 BOM 是针对 `.bat`（会断 `cmd` 解析），不针对 `.md`。
  - 不确定时，在 PowerShell 里跑这个验证再认定文件做完：

    ```powershell
    `$b = [System.IO.File]::ReadAllBytes(`$path)
    "BOM=`$(`$b.Length -ge 3 -and `$b[0] -eq 0xEF -and `$b[1] -eq 0xBB -and `$b[2] -eq 0xBF)"
    [System.Text.Encoding]::UTF8.GetString(`$b).Substring(0, 80)
    ```
- **Safe pattern**（在 Windows PowerShell 上写中文 Markdown 文件）：

  ```powershell
  `$utf8Bom = New-Object System.Text.UTF8Encoding(`$true)   # 发 BOM
  `$text = (`$content -replace "`r`n", "`n") -replace "`r", "`n"   # 归一到 LF
  [System.IO.File]::WriteAllText(`$path, `$text, `$utf8Bom)
  ```
- **Verification**: 文件以 `EF BB BF` 三个字节（BOM）开头，紧接着是 `23 20 ...`（Markdown 的 `#`）。任何尊重 BOM 的工具都按 UTF-8 解码；忽略 BOM 的工具仍然得到正确的 UTF-8 字节序列，因为 LF-only 行尾不会破坏多字节 CJK 序列。
- **本仓库里必须保持 UTF-8 BOM 的文件**（任何含 CJK 的 `.md`）：`AGENTS.md`、`_tracking/CHANGELOG.md`、`_tracking/IMPROVEMENTS.md`、`05_Documentation/README_md/README.md`、`05_Documentation/codex_prompt_library/codex_prompt_library.md`、`05_Documentation/fill_in_checklist/AGENTS_FILL_IN_CHECKLIST.md`、`_tracking/CHANGELOG.md`、`_tracking/IMPROVEMENTS.md`、以及 `05_Documentation/operation_guides/*.md` 全部 11 个。
- **必须保持 ASCII / 不加 BOM 的文件**（仓库已有规则，因为内容是英文）：所有 `.bat`、`.ps1`、以及 per-script `AGENTS.md` 在 `01_Build_Automation`、`02_Template_Management`、`03_Helper_Libraries`、`04_File_Watcher` 下；`05_Documentation/AGENTS.md`、`05_Documentation/operation_guides/AGENTS.md`、`06_Project_Examples/AGENTS.md`、根 `MANIFEST.md`、`README.md`、`_REPOSITORY_STRUCTURE.md`、以及 `_tracking/AGENTS.md`、`PITFALLS.md`、`TODO.md`。

## 12. PowerShell `Set-Content -Encoding ascii` 会**静默吞掉**非 ASCII 字节

- **Symptom**: 一个用 `Set-Content -Encoding ascii` 追加的文件，中文 / em-dash / smart-quote 等字符变成了 `?` 占位符。文件其余部分读着正常。UTF-8 / UTF-16 重编码也救不回来——字节已经丢了。
- **Root cause**: `Encoding ascii`（即 `[System.Text.ASCIIEncoding]`）无法表示任何高于 `0x7F` 的 code point。PowerShell 写一个含这类字符的字符串时，每个不可表示的字符被替换成 `?`（ASCII 0x3F）。没有警告、没异常、没 `[?]` 标记。
- **Prevention**: **永远不要**给可能含非 ASCII 字节的文件用 `-Encoding ascii`。本仓库文件的规则：

  | 文件内容 | 用什么 encoding |
  |---|---|
  | 纯 ASCII | `utf8NoBom = New-Object System.Text.UTF8Encoding(`$false)` |
  | 含 CJK / 扩展 Latin / em-dash / smart-quote / box-drawing | `utf8Bom = New-Object System.Text.UTF8Encoding(`$true)`（同时加上 BOM，Windows Notepad 不会乱码） |
  | `.bat` 文件（按根 `AGENTS.md`） | **永远不要**用 UTF-8 BOM —— `cmd` 会炸。保持 ASCII-only。 |

  ```powershell
  # 错的（静默腐蚀非 ASCII）：
  `$content | Set-Content -LiteralPath `$path -Encoding ascii -NoNewline

  # 对 ASCII Markdown 正确：
  `$utf8NoBom = New-Object System.Text.UTF8Encoding(`$false)
  [System.IO.File]::WriteAllText(`$path, `$content, `$utf8NoBom)

  # 对含 CJK 的 Markdown 正确：
  `$utf8Bom = New-Object System.Text.UTF8Encoding(`$true)
  [System.IO.File]::WriteAllText(`$path, `$content, `$utf8Bom)
  ```
- **Verification**（每次可能含非 ASCII 的写操作后跑）：

  ```powershell
  `$b = [System.IO.File]::ReadAllBytes(`$path)
  `$t = [System.Text.Encoding]::UTF8.GetString(`$b)
  (`$t.ToCharArray() | Where-Object { [int]`$_ -gt 0x7F }).Count   # 应该等于你写入的非 ASCII 数
  if (`$t -match '\?\?+') { Write-Warning 'Suspicious ??? sequence -- non-ASCII may have been stripped' }
  ```
- **本仓库的真实 bug（2026-07-15 session）**：`README.md`、`MANIFEST.md`、`_REPOSITORY_STRUCTURE.md`、`05_Documentation/operation_guides/AGENTS.md` 都被 `Set-Content -Encoding ascii -NoNewline` 追加过。`依赖文件清单与移植` 这段中文、还有原始 `[操作手册]` / `每个脚本的详细步骤、参数和排错方法` 这些链接标签，都被静默换成 `?`。靠 6 个文件的逐字节 audit 才逮到：README.md 的 HEAD CJK 字符数比 WORK 多 21。修法：用 UTF-8 读文件，做 `Replace('????...', '依赖...')`，用 `UTF8Encoding(`$true)` 重写。

## Maintenance Rule

发现新坑时：

1. 先在这个文件里记下来再关任务
2. 在相关脚本目录的 `AGENTS.md` 加一条 prevention 规则（如果是脚本特定的）
3. 在 CHANGELOG.md 加一个带日期的 summary
4. 在 TODO.md 加 follow-up（如果 prevention 还没自动化）

## 1. 在参数解析前先缓存 `%~dp0`

- **Symptom**: 包装脚本说它相邻的 `.ps1` 文件不存在，可文件明明在 `.scripts\` 里。
- **Root cause**: 在基于 label 的 `shift` / `goto` 参数循环后，`%~dp0` 可能从改变后的参数上下文展开，而不是原始脚本路径。
- **Prevention**: 进入任何解析循环前把 `%~dp0` 拷到变量。
- **Safe pattern**:

```bat
@echo off
chcp 65001 > nul
set "_SCRIPT_DIR=%~dp0"
setlocal
:PARSE
if "%~1"=="" goto :DONE
shift
goto :PARSE
:DONE
powershell -File "%_SCRIPT_DIR%worker.ps1"
```

## 2. 复杂逻辑别写在批处理里

- **Symptom**: 错误如 `> was unexpected at this time.`、`( was unexpected at this time.`，或无关片段被当成命令解释。
- **Root cause**: cmd 在执行前解析带括号的块。嵌套的 `for` / `if`、重定向、管道、转义、延迟展开、生成出来的文本——这些交互很脆弱。
- **Prevention**: `.bat` 只做薄 launcher。日期计算、文件收集、过滤、报告合成、JSON、多行输出——这些扔到 `.ps1`。

## 3. 不要在带括号的块里 `exit /b`

- **Symptom**: 脚本从意外上下文退出，或 cmd 在闭合括号附近报解析错。
- **Root cause**: 在嵌套 `if (...)` / `for (...)` 里 `exit /b` 很难用 cmd 的 parse-time expansion 推理。
- **Prevention**: 设个 exit code，跳到单一 `:DONE` label，再统一 exit。

```bat
if not exist "%REQUIRED_FILE%" (
    echo [ERROR] Required file is missing.
    set "EXIT_CODE=1"
    goto :DONE
)

:DONE
endlocal & exit /b %EXIT_CODE%
```

## 4. 避免 `findstr /R` 处理非平凡的 pattern

- **Symptom**: 正则换到其它引擎能跑，到了 `findstr` 就漏掉合法行、或者匹配到意外文本。
- **Root cause**: `findstr /R` 只支持一小撮非标准正则子集；引号和转义跟 PowerShell / .NET regex 不一样。
- **Prevention**: 任何超出简单字面搜索的东西都用 PowerShell 的 `Select-String` 或 `[regex]`。

## 5. 重定向输出块里别嵌套块

- **Symptom**: 用 `( ... ) > output.md` 生成 Markdown 文件，嵌套 `for` 或 `if` 时就挂。
- **Root cause**: cmd 先把完整重定向块解析完，所以特殊字符和嵌套控制结构可能改外层命令。
- **Prevention**: 用 PowerShell `Set-Content` / `Add-Content` 写报告文件，或只重定向单个简单的 `echo` 命令。

## 6. CLI flag 翻译给 PowerShell

- **Symptom**: 调 `powershell -File worker.ps1 --no-codex` 报 unknown parameter 错或把值吃掉。
- **Root cause**: PowerShell 参数绑定期望声明过的参数名，比如 `-NoCodex`，不是 GNU 风格 kebab-case flag。
- **Prevention**: 让 `.bat` 包装把公开 CLI flag 翻译成 PowerShell 参数名，再启 worker。

## 7. 路径从仓库真实 layout 解析

- **Symptom**: `Template incomplete. Missing build.bat.`，可文件在仓库别处。
- **Root cause**: 脚本假设所有模板文件都在自己旁边的扁平目录，而仓库把它们放在分类 / 脚本目录里。
- **Prevention**: 路径变量从当前脚本目录和文档化的仓库树来定义。**先**定义路径变量，**再**检查它们。

```bat
set "FILE_BUILD_SRC=%TEMPLATE_DIR%\..\..\01_Build_Automation\build_bat\build.bat"
set "COMPARE_SCRIPT=%TEMPLATE_DIR%\..\..\03_Helper_Libraries\compare_hash_ps1\compare_hash.ps1"
```

## 8. 检测意外重复的脚本块

- **Symptom**: header、`setlocal`、参数解析、初始化出现两次；改一段不影响实际执行的那段。
- **Root cause**: 文本式重写插入了新块但没删原块。
- **Prevention**: 脚本式编辑后看 `git diff`，搜唯一 label 比如 `:PARSE_ARGS`、`:DONE`、`setlocal`。每个顶层 label 或初始化块正常应该只出现一次。

## 9. 保持批处理 encoding 和行尾

- **Symptom**: `'t' is not recognized`、中文输出乱码、`@echo off` 之前有不可见字符。
- **Root cause**: UTF-8 BOM、混合代码页、不兼容的行尾写进了批处理文件。
- **Prevention**: 批处理源码和输出保持 ASCII-only，`.bat` 写成无 BOM 的 ASCII，用 CRLF 行尾。把中文文档放到 Markdown，不要放在命令输出里。

## 10. 把退出码 `0` 当充分证据

- **Symptom**: 包装返回成功但重定向失败、或真正的 build 命令根本没跑。
- **Root cause**: 末尾无害的命令覆盖了失败命令的 `%ERRORLEVEL%`，或 build 开始前日志就写好了。
- **Prevention**: 立刻捕获 build 命令的退出码，验证期望的日志存在，并核对日志里包含 IAR build 结果再报成功。

## 13. `05_Documentation/templates` 里的 SEGGER_RTT Stub **不**接 RTT 协议

- **Symptom**: 项目代码调 `RTT_LOG(...)`（或 `SEGGER_RTT_printf(0, ...)`），镜像 build 成功、烧录到芯片，但 `JLinkRTTViewer.exe` 看到的是空白 buffer（"No RTT block found" 或纯空）。调 `segger_rtt_stub_read()` 的单元测试甚至能过，给人一切正常的错觉。
- **Root cause**: `05_Documentation/templates/rtt/segger_rtt_stub.{h,c}` 是**占位**实现，让 API 表面在没有 J-Link 的主机上也能链接。它把内容写进一个进程内 ring buffer，**不**实现 JLink RTT Viewer 期望的 SEGGER RTT 控制块协议。stub 让本地 `printf`-style 跟踪能用，但 RTT Viewer 的实时输出在 stub 被替换前**永远**不可见。
- **Prevention**:
  - 把 `segger_rtt_stub.{h,c}` 当脚手架：在依赖真实 RTT 输出前，把它们换成 J-Link `Samples\RTT` 或 https://github.com/SEGGERMicro/RTT/releases 的官方 `SEGGER_RTT.{h,c}`（license 跟 J-Link 自带一致）。
  - 验证替换：debug build 设 `RTT_LOG_ENABLE=1`，断言 `SEGGER_RTT_Init()` 编译后紧跟的 4 字节是 `"SEGGER RTT"`，地址约 `0x20000000`（官方实现把这段写在 `_SEGGER_RTT.aInit[0]`；stub 没这个结构）。
  - 切到官方实现后，任何项目侧的 log 调用必须用 channel 0（默认）。channel 1+ 还要在 `main()` 里 `SEGGER_RTT_ConfigUpBuffer` 才行。
- **Safe pattern**:
  1. 用 stub build：项目编译，`RTT_LOG("boot")` 在 `segger_rtt_stub_read()` 排空中能看到，RTT Viewer 看不到 —— 这是**预期**的。
  2. 把官方 `SEGGER_RTT.h` / `SEGGER_RTT.c` 放到项目的 `rtt/`，覆盖 stub。
  3. 重新 build，**不动** `RTT_LOG_ENABLE` 和源码。JLink RTT Viewer 现在能看到同样的 `RTT_LOG("boot")` —— 如果看不到，核对 `JLINK_DEVICE` 和连接速度（`JLINK_SPEED=4000` 对一些 SWD MCU 太激进）。
- **本仓库有意以 stub 形态分发的文件**：`05_Documentation/templates/rtt/segger_rtt_stub.h`、`05_Documentation/templates/rtt/segger_rtt_stub.c`，加上 `app_rtt_log.h`，其注释指向用户的替换流程。
- **文档交叉引用**：`05_Documentation/operation_guides/11-flash.md` 段 "## 一次性配置 / 2. 决定是否走真实 RTT Viewer" 带操作员走 drop-in 流程。`05_Documentation/templates/AGENTS.md` 解释 API 契约。

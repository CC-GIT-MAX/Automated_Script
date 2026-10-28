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

## 14. 括号块里 `echo` 的正文含未转义括号 -> `. was unexpected at this time.`

- **Symptom**：`new_project.bat` 跑到一半输出 `. was unexpected at this time.`，退出码 255。前面已经打印过 `[OK] Created project AGENTS.md`，但**后面的步骤全部没执行** —— RTT sidecar 没拷，`.gitignore` 没更新，末尾的 `[DONE] Bootstrap completed.` 也没打印。
- **Root cause**：cmd 在执行前先解析整个 `if (...) (...) else (...)` 块。块内 `echo` 正文里**既没加引号也没转义**的 `(` / `)` 会被当成块结构符号，而不是普通文本。两种失败形态：
  - `(` 被当成嵌套命令的开头，它和 `)` 之间的文字被拿去当命令解析；
  - `)` 提前闭合了块，尾巴上的文字变成一个孤立 token。

  本仓库命中的那行是 `echo [OK] Refreshed RTT stub + API header (rtt_config.h was preserved).` —— `(` 之后的 `rtt_config.h was preserved` 被当成命令，`)` 闭合嵌套，剩下一个孤立的 `.`，于是报 `. was unexpected at this time.`。**注意这是 parse-time 错误**：整个 `if` 语句（包括 `else` 分支）一行都不执行，所以失败点看起来跟报错行毫无关系。
- **Prevention**：括号块里 `echo` 的正文出现 `(` 或 `)` 时，二选一：
  - 用 `^(` / `^)` 转义 —— 仓库现有写法（`daily_report.bat` 的 `^(%MCU_FAMILY%^)`、`update_scripts.bat` 的 `^(new^)`）；
  - 或者把整段文本包进双引号 —— 实测 `"quoted (paren) text"` 在块内是安全的，cmd 匹配块分隔符时尊重引号。

  两种都有效；转义写法更贴近仓库现有风格。注意**只有双引号能保护括号**，反引号、撇号都不能。
- **Safe pattern**：

  ```bat
  if 1==1 (
      echo [OK] Refreshed RTT stub + API header ^(rtt_config.h was preserved^).
  )
  ```

- **Verification**：改完 `.bat` 后，在临时空目录里跑一次完整 bootstrap，确认输出**以 `[DONE] Bootstrap completed.` 结尾**且退出码为 0。只看到前半段的 `[OK]` 行不足以证明脚本跑完了 —— parse 错误会把后面整段吃掉。
- **本仓库的真实 bug（2026-10-27 session）**：`02_Template_Management/new_project_bat/new_project.bat` 的 RTT sidecar 块里那行未转义的 `echo`，在真实项目 `p2532_FUSA` 上首次 bootstrap 时触发。修法是加 `^(` / `^)`。

## 15. `for /f` 里的命令没加引号 -> 变量静默为空

- **Symptom**：`daily_report.bat` 打印 "The system cannot find the file powershell."，然后在 `.scripts\reports\daily\` 下建出一个**没有名字**的 `.md`（日期变成了空字符串）。脚本退出码还是 0。
- **Root cause**：`for /f` 的命令必须用单引号包起来。写成

  ```bat
  for /f "delims=" %%D in (powershell -NoProfile -Command "(Get-Date).ToString('yyyy-MM-dd')") do set "TARGET_DATE=%%D"
  ```

  时，cmd 把 `powershell -NoProfile -Command "..."` 整个当成**要读取的文件名**。文件不存在 → 报错 → `for` 循环体一次都不执行 → 变量保持为空 → 下游拿空串当文件名，就建出了 `.md`。

  引号写法本身也有坑：`for /f ('...')` 里的内容 cmd 是**从第一个 `'` 到最后一个 `'` 原样**取出来交给子命令的，所以：

  | 写法 | 子命令实际收到 | 结果 |
  |---|---|---|
  | `in (powershell ...)` | 整段被当成文件名 | 报错，变量为空 |
  | `in ('powershell ... ToString(''yyyy-MM-dd'')')` | `ToString(''yyyy-MM-dd'')` | PowerShell 解析错误，stdout 为空，变量仍为空 |
  | `in ('powershell ... ToString('yyyy-MM-dd')')` | `ToString('yyyy-MM-dd')` | 正确 |
  | `in ('powershell ... ToString(\"yyyy-MM-dd\")')` | argv 解析后是 `ToString("yyyy-MM-dd")` | 正确（`build.bat` / `flash.bat` 用的就是这种） |

- **Prevention**：用 `build.bat` / `flash.bat` 的写法（反斜杠转义内层双引号）：

  ```bat
  for /f "delims=" %%T in ('powershell -NoProfile -Command "(Get-Date).ToString(\"yyyyMMdd_HHmmss\")"') do set "TS=%%T"
  ```

  写完立刻单独验证：把 `do set "TS=%%T"` 临时换成 `do echo %%T` 跑一次，看有没有值。
- **陷阱**：**`for` 循环体一次都没执行时，整个脚本照样返回 0。** 所以"脚本退出码是 0"完全不能证明变量取到了值。一定要检查产物本身（文件名对不对、内容里该有的字段在不在）。
- **本仓库的真实 bug（2026-10-27 session）**：`02_Template_Management/daily_report_bat/daily_report.bat` 取当天日期那行就是上面第一种写法。首次在 `p2532_FUSA` 上跑日报，建出了 `.md` 而不是 `2026-10-27.md`。已按 `build.bat` 的写法修好。

## 16. 含中文的 `.ps1` 没有 BOM -> PowerShell 5.1 按 ANSI 读，解析直接失败

- **Symptom**：`generate_agents.ps1` 里明明写着合法 PowerShell，`powershell -File` 却报一堆莫名其妙的语法错误：

  ```
  At ...\generate_agents.ps1:225 char:2
  - 改启动文件 / 中断向量表 / 链接脚本（`*.icf` / `*.sct`）—— **必须**由 senior 工程师 review
   ~                 ~~~~
  Missing expression after unary operator '-'.
  ```

  而用 `[Parser]::ParseFile()` 检查却报 `PARSE OK`（因为那次是用 .NET 按 UTF-8 读的）。
- **Root cause**：**Windows PowerShell 5.1 在文件没有 BOM 时按 ANSI（中文系统是 GBK）读 `.ps1`**。
  UTF-8 的中文字节被按 GBK 解码成乱码，有些字节组合会被解析成语法符号（引号、反引号、运算符），
  于是整段字符串结构被破坏。`ParseFile()` 走的是 .NET 默认编码（UTF-8），所以看不出问题。
- **Prevention**：
  - 含中文的 `.ps1` **必须存成 UTF-8 with BOM**。仓库其它 `.ps1`（`compare_hash.ps1` 等）之所以是
    ASCII 无 BOM，是因为它们没有中文。规则见 PITFALLS 11 的编码表。
  - 验证：

    ```powershell
    $b = [IO.File]::ReadAllBytes($p)
    "BOM=$($b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)"
    ```

  - **别用 `[Parser]::ParseFile()` 当语法检查**：它按 UTF-8 读，绕过了 5.1 的 ANSI 假设。要模拟真实执行：

    ```powershell
    powershell -NoProfile -ExecutionPolicy Bypass -File $p -?   REM 或直接跑，看有没有 ParserError
    ```

- **附带坑：markdown 反引号和 PowerShell 转义符冲突。** 双引号字符串里 `` ` `` 是转义符，
  所以 markdown 的代码围栏（三个反引号）会被吃掉。带反引号的文本一律用**单引号**字符串写。
  单引号里反引号是字面量，但也**不做变量插值** —— 需要插值就用 `-f` 格式串：

  ```powershell
  ('- IAR 工程里{0}登记这些文件' -f $word)
  ```

- **本仓库的真实 bug（2026-10-27 session）**：`02_Template_Management/generate_agents_bat/generate_agents.ps1`
  第一次写成无 BOM 的 UTF-8，生成 AGENTS.md 时报上面那串语法错误。修法：存成 UTF-8 with BOM，
  并把所有带反引号的中文片段改成单引号字符串。

## 17. `.bat` 的 `set` 行里有中文 + LF 行尾 -> cmd 解析错乱，开始执行注释片段

- **Symptom**：跑 `.scripts\build.bat` 或任何会 `call project.env.bat` 的脚本时，冒出一堆
  莫名其妙的报错：

  ```
  't' is not recognized as an internal or external command,
  'ROJECT_TYPE' is not recognized as an internal or external command,
  '�规范.md' is not recognized as an internal or external command,
  ```

  被执行的是 `project.env.bat` 里 **REM 注释的片段**。脚本退出码 99（env loader 失败），
  但错误信息完全指不到真正的原因。
- **Root cause**：**LF 行尾的 UTF-8 批处理文件，只要 `set` 的值里有非 ASCII 字符，cmd 就会解析错乱。**
  最小复现矩阵（同一份内容，只改行尾和中文位置）：

  | 内容 | LF | CRLF |
  |---|---|---|
  | 纯 ASCII | 正常 | 正常 |
  | 中文只在 `REM` 注释里 | 正常 | 正常 |
  | 中文在 `set` 的**值**里 | **炸** | 正常 |

  也就是说：`REM` 行里的中文相对安全（cmd 整行跳过，不参与解析），
  但**被执行的行**里有中文就有风险，而且错位的位置和文件长度有关 —— 小文件测不出来，
  换个长文件或加一行就复现。
- **Prevention**：
  - **`.bat` / `project.env.bat` 保持 ASCII-only**（根 `AGENTS.md` 的老规矩就是这么定的）。
    需要中文的说明放 `.md` 文档，`.bat` 里只留 ASCII 提示 + 文档路径。
  - 确实要写中文值时，**文件必须是 CRLF**。
  - `generate_agents.ps1` 和 `detect_project.ps1` 都会检查 env 文件：有非 ASCII 且存在裸 LF 时，
    自动转成 CRLF 并打印 `[WARN]`。这只是兜底 —— 用户手改 env 之后、下次跑脚本之前仍可能踩到。
  - **验证**（改完 env 必跑）：

    ```bat
    REM 把 env 当批处理加载一遍，报错就说明解析有问题
    cmd /c "call .scripts\project.env.bat && echo ENV_OK"
    ```

    或者直接看有没有 `'xxx' is not recognized`。
- **本仓库的真实 bug（2026-10-27 session）**：给 `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`
  的 `AGENTS_*` 注释写了中文选项（"车载 BCM 控制器" 等），结果 `p2532_FUSA` 的 env 文件加载即炸，
  所有脚本全挂。修法：注释改回 ASCII，中文选项挪到
  `05_Documentation/fill_in_checklist/AGENTS_FIELDS.md`（`.md` 不受 cmd 解析影响）。

## 18. IAR 9.x 的 ninja 后端并行编译竞争 + 残留 ninja.exe 锁死后续所有 build

- **Symptom**：

  1. 某次 build 失败，日志里是
     `[Su007]: Unable to open the command file "...\Obj\<group>.dir\<file>.o.rsp"`
     或 `Error[Ms003]: could not open file "...\Obj\<group>.dir\<file>.o.iar_deps" for writing`；
  2. **之后每一次 build 都失败**，而且报的是另一种看不懂的错：
     `opening build log: Permission denied`；
  3. `tasklist` 里能看到 `ninja.exe` / `iarbuild.exe` / `iccarm.exe` 一直挂着不退出。
- **Root cause**：**两件事叠在一起。**

  **① 并行竞争。** IAR 9.x 用 ninja 驱动编译。ninja 把编译命令写进 `<file>.o.rsp`，
  再调 `iccarm -f <file>.o.rsp`。并行时，`.rsp` 还没被完全释放就被 iccarm 打开，
  报 `[Su007]`。**串行编译（`-parallel 1`）不会复现** —— 实测同一份代码树，
  并行时连续 4 次失败，`-parallel 1` 一次通过（0 error / 2 warning）。

  **② 残留进程把后续 build 全部毒死。** ninja 会**独占**锁住
  `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\.ninja_log`。build 失败后 ninja 常常不退出，
  于是下一次 `iarbuild` 打开自己的 build log 时被拒 → `opening build log: Permission denied`
  → 这次更快失败 → 又留一个 ninja。**越失败越锁死，看起来像"改了代码就编不过"**。
  实测：杀掉残留 ninja 后，同一份代码立刻编译通过。
- **Prevention**：
  - `project.env.bat` 里设 `IAR_PARALLEL=1` 走串行。慢，但稳定。
  - `build.bat` 现在**在 build 之前**检测 `.ninja_log` 是否被占用，被占用就报
    `[ERROR] A leftover ninja.exe is holding the IAR build log` 并给出手工处置命令，退出码 4。
    这样至少不会再出现"报 Permission denied 但根因在别处"的情况。
  - 真遇到 `[Su007]` 时：先 `taskkill /IM ninja.exe /F`（确认命令行是本项目的），
    再重跑；或者直接上 `IAR_PARALLEL=1`。
- **不要做的事**：不要因为看到 `Permission denied` 就去改 ACL、磁盘空间或源码 —— 磁盘有 400+ GB 空闲，
  ACL 也正常，问题是进程锁。
- **判据**：`Get-CimInstance Win32_Process -Filter "Name='ninja.exe'"` 看有没有残留；
  残留就说明踩到了这条。

## 19. 解析 `project.env.bat` 的三个正则/编码坑

`project.env.bat` 是"人写的配置 + 脚本读的配置"的交界处。用正则解析它有三个独立的坑，
**每一个都表现为"字段静默变空"，不报错**。

### ① `(?m)` 的 `$` 在 CRLF 行尾下匹配不到

`.NET` 的多行 `$` 匹配的是 `\n` **之前**，不是 `\r\n` 之前。所以
`(?m)^[ \t]*set[ \t]+"([^"]+)=(.*)"[ \t]*$` 在 **CRLF 文件上一行都匹配不上** ——
`[ \t]*` 吃掉不了 `\r`，`$` 又不认。

**修法**：结尾加 `\r?`。

### ② 贪婪的 key 分组会把值里的 `=` 吞掉

`"([^"]+)=(.*)"` 里的 `[^"]+` 是贪婪的。值里只要有 `=`，key 就被解析成
`KEY=值的开头`：

```bat
set "AGENTS_NOTES=量产时加 RTT_PRINTF_DEBUG_EN=0 即可关闭"
```

会被解析成 key = `AGENTS_NOTES=量产时加 RTT_PRINTF_DEBUG_EN`、value = `0 即可关闭`。

**修法**：key 用明确的字符类，不要用 `[^"]+`：

```powershell
'(?m)^[ \t]*set[ \t]+"([A-Za-z_][A-Za-z0-9_]*)=([^"\r\n]*)"[ \t]*\r?$'
```

### ③ 用 Latin-1 读 env 会把中文读成乱码

`[System.Text.Encoding]::GetEncoding(28591)`（Latin-1）是**逐字节**映射的，
用它读 UTF-8 文件，字节不丢但**字符是错的**。写回时如果还按 Latin-1 编，
中文会被截成 `?`；如果读的时候按 Latin-1、写到 Markdown 时按 UTF-8，
就成了双重编码的乱码（`RTT éºå¼å¼` 这种）。

**分工**：

| 用途 | 用什么 |
|---|---|
| **读** env 的内容 | UTF-8（`.env` 的约定就是 ASCII 或 UTF-8 无 BOM） |
| **写** env 的字节 | 逐字节操作（只加 `\r`，不动其它字节） |
| **写** Markdown | UTF-8 with BOM |

CRLF 规范化必须**按字节做**，不能"解码 → 替换 → 再编码"：

```powershell
$ms = New-Object System.IO.MemoryStream
for ($i = 0; $i -lt $envBytes.Length; $i++) {
    if ($envBytes[$i] -eq 10 -and ($i -eq 0 -or $envBytes[$i - 1] -ne 13)) { $ms.WriteByte(13) }
    $ms.WriteByte($envBytes[$i])
}
[System.IO.File]::WriteAllBytes($EnvFile, $ms.ToArray())
```

### 为什么这些坑很难发现

三个坑都不抛异常，`Get-EnvValue` 只是返回空串，生成出来的 `AGENTS.md` 里对应字段
变成"待补充"占位 —— 看起来像"用户没填"，其实是**脚本没读到**。

**验证**：

```powershell
# 解析出来的 key 数量应该等于文件里 set 的行数
(Select-String -Path .scripts\project.env.bat -Pattern '^\s*set\s+"' ).Count
```

再逐个 key 对一遍值，特别是**值里带 `=` 的那些**。

- **本仓库的真实 bug（2026-10-28 session）**：`generate_agents.ps1` 和 `detect_project.ps1`
  都中了这三个坑 —— CRLF env 文件解析出 0 个字段、`AGENTS_NOTES` 因为值里有 `=` 被解析错、
  中文备注在生成的 `AGENTS.md` 里变成乱码。三处已按上面的规则修好。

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
  - **官方实现不是"把文件覆盖到 `rtt\`"就完事**，还要三步（漏任何一步都看不到输出）：
    1. 把 `SEGGER_RTT.c` / `SEGGER_RTT.h` / `SEGGER_RTT_Conf.h` / `SEGGER_RTT_printf.c` 放到**参与编译的源码目录**（不是 gitignore 的生成物目录）；
    2. 在 IAR 工程文件（`.ewp`）对应的 group 里加 `<file>` 条目，否则文件不会被编译；
    3. 让 `#include "SEGGER_RTT.h"` 能被解析 —— 把该目录加进 `CCIncludePath2`，或让代码用相对路径包含。
  - **不要让 stub 和官方实现同时参与编译** —— 两边都定义 `SEGGER_RTT_Init` / `SEGGER_RTT_printf`，链接期会报重复符号。
  - **验证替换（2026-10-27 实测修正）**：官方实现**故意把控制块 ID 反向存放**，镜像里搜不到正序的 `"SEGGER RTT"`。`SEGGER_RTT.c` 里写的是：

    ```c
    static const char _aInitStr[] = "\0\0\0\0\0\0TTR REGGES";
    // Copy Id string backwards to make sure that "SEGGER RTT" is not found in
    // initializer memory (usually flash), as this would cause J-Link to
    // "find" the control block at a wrong address.
    for (i = 0; i < sizeof(_aInitStr) - 1; ++i) {
      p->acID[i] = _aInitStr[sizeof(_aInitStr) - 2 - i];
    }
    ```

    所以正确的断言是：

    | 检查 | 期望结果 |
    |---|---|
    | 镜像里搜正序 `"SEGGER RTT"` | **0 处**（官方实现刻意如此；stub 或旧版才有） |
    | 镜像里搜反序 `"TTR REGGES"` | ≥ 1 处（`_aInitStr` 初始化串） |
    | `.map` 里 `_SEGGER_RTT` 的地址 | 落在 RAM 段内（例如 `[0x1fff'8400 .. 0x2000'76ff]`），不是 flash |
    | `.map` 里 `SEGGER_RTT_Init` / `SEGGER_RTT_printf` | 有 Code 符号，且来自 `SEGGER_RTT.o` / `SEGGER_RTT_printf.o` |

    旧版本文档说"断言紧跟的 4 字节是 `SEGGER RTT`"是**错的**，对 7.86b 不成立。
  - 切到官方实现后，任何项目侧的 log 调用必须用 channel 0（默认）。channel 1+ 还要在 `main()` 里 `SEGGER_RTT_ConfigUpBuffer` 才行。
- **Safe pattern**:
  1. 用 stub build：项目编译，`RTT_LOG("boot")` 在 `segger_rtt_stub_read()` 排空中能看到，RTT Viewer 看不到 —— 这是**预期**的。
  2. 把官方 `SEGGER_RTT.h` / `SEGGER_RTT.c` / `SEGGER_RTT_Conf.h` / `SEGGER_RTT_printf.c` 放到**参与编译的源码目录**，并在 `.ewp` 里登记、把该目录加进 include path。
  3. 重新 build，**不动** `RTT_LOG_ENABLE` 和源码。JLink RTT Viewer 现在能看到同样的 `RTT_LOG("boot")` —— 如果看不到，核对 `JLINK_DEVICE` 和连接速度（`JLINK_SPEED=4000` 对一些 SWD MCU 太激进）。
- **本仓库有意以 stub 形态分发的文件**：`05_Documentation/templates/rtt/segger_rtt_stub.h`、`05_Documentation/templates/rtt/segger_rtt_stub.c`，加上 `app_rtt_log.h`，其注释指向用户的替换流程。
- **文档交叉引用**：`05_Documentation/operation_guides/11-flash.md` 段 "## 一次性配置 / 2. 决定是否走真实 RTT Viewer" 带操作员走 drop-in 流程。`05_Documentation/templates/AGENTS.md` 解释 API 契约。

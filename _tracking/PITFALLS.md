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
- **必须保持 ASCII / 不加 BOM 的文件**（仓库已有规则，因为内容是英文）：所有 `.bat`、`.ps1`，以及 `05_Documentation/AGENTS.md`、`05_Documentation/operation_guides/AGENTS.md`、`06_Project_Examples/AGENTS.md`、根 `MANIFEST.md`、`README.md`、`_REPOSITORY_STRUCTURE.md`、以及 `_tracking/AGENTS.md`、`PITFALLS.md`、`TODO.md`。
  - **两个例外**：
    1. **`.md` 不适用本条** —— 含 CJK 的 `.md`（包括 `01_Build_Automation`、`02_Template_Management`、`03_Helper_Libraries` 下的 per-script `AGENTS.md`）按上一条的 **UTF-8 BOM** 规则走。本条曾把 per-script `AGENTS.md` 列进来，与上一条自相矛盾。
    2. **含 CJK 的 `.ps1` 同样按 BOM 规则走**（PowerShell 5.1 读无 BOM 的 UTF-8 中文会按 ANSI 解码，输出乱码）；只有纯英文内容的 `.ps1` 才保持 ASCII 无 BOM。例：`03_Helper_Libraries/rtt_conf_check_ps1/rtt_conf_check.ps1`（中文使用手册头，UTF-8 BOM + LF）。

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

## 20. J-Link Commander 没有 `verify` 命令，而且它的退出码恒为 0

- **Symptom**: `flash.bat --verify` 报
  `[FAIL] JLink reported exit 0 but the log does not contain "Verification successful"`，
  退出码 2。但打开 `flash_logs\flash_*.log` 就发现烧录**完全成功**：
  `loadfile` 后面就是 `O.K.`，中间还夹着一行
  `J-Link>verify` / `Unknown command. '?' for help.`
- **Root cause**: 三件事叠在一起。

  1. **Commander 没有 `verify` 命令**。查命令表：`JLink.exe` 里敲 `?`。跟下载相关的只有
     `LoadFile` / `VerifyBin`（只吃 `.bin` + 显式地址）/ `SaveBin` / `Erase`。
     单独发一条 `verify` 只会得到 `Unknown command.`。
  2. **读回比对是 `loadfile` 内部的一个阶段**，不是独立命令。下载统计里能看到：
     `J-Link: Flash download: Total: 21.241s (Prepare: ..., Compare: ..., Erase: ..., Program: ..., Verify: 1.441s, Restore: ...)`，
     紧接着单独一行 `O.K.`。
  3. **`JLink.exe` 的退出码恒为 0**。命令写错、下载失败、校验不一致，进程照样返回 0。
     所以"退出码 0"不能当成"JLink 说成功了"。

  旧脚本三条全踩：发了不存在的 `verify` 命令 → JLink 回 `Unknown command.` →
  然后去日志里找 `Verification successful`（那是 **J-Flash** 的措辞，Commander 不打印）→
  找不到就判 verify 失败。真实结果是"命令失败"和"烧录成功"同时成立，脚本只看见了后者。
- **Prevention**:
  - **别用 JLink 的退出码判断结果**，解析日志。判定逻辑放在
    `03_Helper_Libraries/jlink_result_ps1/jlink_result.ps1`：认 `loadfile` 块里单独一行的 `O.K.`、
    认 `Verify:` 字段、认块里的 `failed` / `error` / `Unknown command`。
  - **成功标记要带上下文**。`O.K.` 在 connect 阶段也出现过（`Connecting to J-Link via USB...O.K.`），
    所以只能在 `loadfile` 块里找**整行等于** `O.K.` 的那一条，不能全文搜 `O.K.`。
  - **查命令表再写命令**。不确定某个 JLink 版本有没有某条命令，先跑一次
    `JLink.exe -CommanderScript` + `?` 看列表，别照着别的工具（J-Flash）的措辞猜。
- **Safe pattern**:

  ```bat
  REM commander 脚本：读回比对交给 loadfile 自己，不要单独发 verify
  > "%JLINK_SCRIPT%" echo ExitOnError 1
  >> "%JLINK_SCRIPT%" echo connect
  >> "%JLINK_SCRIPT%" echo loadfile "%FLASH_FILE%"
  >> "%JLINK_SCRIPT%" echo exit

  REM stdin 接 NUL：J-Link 弹选择框时取默认值继续，不会把脚本卡死
  "%JLINK_BIN%" -device %JLINK_DEVICE% ... -CommanderScript "%JLINK_SCRIPT%" < nul > "%LOG_FILE%" 2>&1

  REM 结果看日志，不看退出码
  powershell -NoProfile -ExecutionPolicy Bypass -File "%_SCRIPT_DIR%lib\jlink_result.ps1" -LogFile "%LOG_FILE%" -RequireVerify
  ```

- **设备名有歧义时 J-Link 会要人选芯片**: 名字能匹配多个 device 时，Commander 会打印
  `Please specify device / core. <Default>: xxx` + `Type '?' for selection dialog` + `Device>`，
  然后等输入。`< nul` 让它取默认值继续（不阻塞），但这种结果不能算数 —— 芯片型号不是配置说了算，
  本仓库把它判为退出码 3。
- **别靠 J-Link 自己去认芯片名**: 它按前缀挑，多个匹配就弹选择框。配置里写精确的 J-Link device 名
  （`YTM32B1MD14G0MLHT`）最省事。批量下发用官方参数 `-device <名字>`；
  **不要**在 commander 脚本里写 `device <名字>` —— 那条命令是交互用的，`device ?` 直接弹选择框。
- **别在自动流程里导出设备表**（`ExpDevList`）: 那会刷新 J-Link 的设备数据库，让 J-Flash /
  RTT Viewer 这类工具重新校验自己工程里的芯片。选的型号这个 J-Link 版本不认识时，它们就弹
  "Device Selection" + "Target device settings" 对话框 —— 用户的烧录脚本被拖出一个要手动点的框，
  看起来像是脚本自己弹的。查精确型号用手工工具 `jlink_device.ps1`，查完抄进配置。
- **内容已一致时 J-Link 不下载，也就没有 `Verify:` 字段**: 日志是
  `J-Link: Flash download: Bank 0 @ 0x00000000: Skipped. Contents already match` + `O.K.`。
  compare 阶段已经比对过，内容一致 —— **这是校验通过**，不是"没校验"。拿"`Verify:` 字段缺失"
  当失败条件，会把一次成功的烧录报成 verify 失败。
- **J-Link 会话要带超时**: `JLink.exe` 可能卡在模态对话框上，或目标不再应答 SWD（板子跑起应用后
  调试口可能失效）。没有超时的脚本会挂在那一行等鼠标点击 —— 比直接失败更糟。
- **IAR 的芯片名不是 J-Link 的 device 名**: 示例芯片 IAR 叫 `YTM32B1MD1`，J-Link 叫
  `YTM32B1MD14G0MLHT` / `YTM32B1MD14G0MLLT`。填 IAR 的名字能烧（J-Link 按前缀挑一个），
  但挑哪个不由你决定。`project.env.bat` 里填 **J-Link 的精确名字**，日志开头
  `Device "xxx" selected.` 那一行就是它实际用的型号。
- **本仓库的真实 bug（2026-10-28 session）**：`flash.bat` 在 `p2532_FUSA` 上把一次成功的烧录
  报成 verify 失败（退出码 2）。修法：去掉 `verify` 命令、加 `< nul`、结果改由
  `jlink_result.ps1` 判日志。

## 21. J-Link RTT Viewer 只认精确的 device 名，族名会弹选择框

- **Symptom**: `.scripts\rtt_viewer.bat` 拉起的窗口卡在一个 **"J-Link V7.86b Device Selection"**
  对话框上，要手动点一下才能继续。看起来像是"脚本自己弹的框"，其实是参数问题。
- **Root cause**: `JLinkRTTViewer.exe --device <名字>` 不做前缀匹配。
  族名 `YTM32B1MD1` 匹配到多个 device（`YTM32B1MD14G0MLHT` / `YTM32B1MD14G0MLLT`），
  Viewer 无法替你决定，就弹框问。同一台机器上 `flash.bat` 却能用族名烧录 ——
  因为 Commander 的 `-device` 会自己按列表顺序挑一个，不问人。
  两种工具对同一个字段的要求不一样，别拿 flash 的经验套 RTT。
- **Prevention**: `project.env.bat` 的 `JLINK_DEVICE` 写**精确的 J-Link device 名**
  （本仓库示例芯片是 `YTM32B1MD14G0MLHT`）。
  查名字用 `JLink.exe` 的 `?` 命令表，或手工跑 `lib\jlink_device.ps1`。
  写错（一个都不匹配）同样会弹框。
- **Safe pattern**:

  ```bat
  REM project.env.bat
  set "JLINK_DEVICE=YTM32B1MD14G0MLHT"
  ```

- **另外**：Viewer 支持 `--rttaddr <地址>` 直接指定控制块地址（跳过 RAM 搜索）。
  地址从工程的 `.map` 里 `_SEGGER_RTT` 符号拿（本仓库实测工程是 `0x1fff'bd68`）。
- **本仓库的真实 bug（2026-10-29 session）**：`p2532-hd` 首次装脚本时
  `project.env.bat` 沿用了族名，RTT Viewer 弹框。改成精确名后静默连上，
  终端 0 实时出数据。

## 22. cmd 的 `call :label` 在长文件里会找不到标签

- **Symptom**: `build.bat` 每次都打印
  `The system cannot find the batch label specified - CHECK_NINJA_LOCK`，
  紧跟着照常编译、照常报成功 —— 那个子程序（残留 ninja 检测）**根本没执行**。
  同一个文件里的 `call :PRUNE_LOGS` 却是好的，`goto` 的所有目标也都是好的。
- **Root cause**: cmd 自己的标签查找。`call :label` 走的是和 `goto` 不同的查找路径，
  在这个文件里对**某一个**标签失效。实测条件（都指向同一个文件）：
  - 标签位置在字节 4434 附近时找不到，挪到文件开头就找得到；
  - 标签前插 ~28 字节就找得到，插 6 / 10 字节仍然找不到 —— **不是单调的偏移量问题**；
  - 把标签改名（`CHECK_NINJA_LOCK` → `NJLOCK`）就找得到；
  - 同一段内容单独放进一个小文件（76 字节）能找到 —— 和文件大小有关，但不是阈值型的；
  - 括号转义、把括号换成方括号都**没有**用；删掉那一行就正常。
  规则没有定性，**不要依赖 `call :label` 在这种文件里能工作**。

  > **2026-10-30 补充：真正的根因是行尾，不是标签查找。**
  > 上面所有"条件"都是在 **LF 行尾**的 `.bat` 上测出来的。把文件转成 CRLF，
  > `call :label` 在同样的位置、同样的字节偏移下全部正常。
  > 详见 entry 34 —— **先修行尾，再谈要不要绕开 `call :label`**。

- **Prevention**: 需要子程序时优先用 `goto` + 明确的返回点（本仓库的 `goto :DONE` 模式）；
  实在要用 `call :label`，把子程序放在调用点**前面**，或者干脆内联（几行就内联）。
  `update_scripts.bat` 里大量 `call :CHECK_ONE` 是好的 —— 但那是另一个文件，不能拿来推断。
- **Safe pattern**:

  ```bat
  REM 不要这样（在这个文件里会失效）：
  if exist "%NINJA_LOG%" call :CHECK_NINJA_LOCK

  REM 内联，或者用 goto：
  if not exist "%NINJA_LOG%" goto :NINJA_CHECK_DONE
  powershell -NoProfile -Command "..." >nul 2>&1
  if errorlevel 1 set "NINJA_LOCKED=1"
  :NINJA_CHECK_DONE
  ```

- **本仓库的真实 bug（2026-10-29 session）**：`build.bat` 的 ninja 残留检测从加进去那天起
  就没执行过。两个真实项目都复现；把检测内联后报错消失。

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

## 23. cmd 的**回跳** `goto`（目标标签在当前行之上）在特定字节偏移下会找不到标签

- **Symptom**: `update_scripts.bat --apply` 直接报
  `The system cannot find the batch label specified - PARSE_ARGS` 并退出，什么也没干。
  同一个脚本在 `git checkout` 出来的旧版本上完全正常；往标签前插一行 `REM` 又好了。
- **Root cause**: cmd 的标签查找。**前跳** `goto`（标签在当前行之下）没问题；
  **回跳** `goto`（标签在当前行之上，比如 `goto :PARSE_ARGS` 回到参数解析段）需要 cmd
  把批处理文件回卷再扫一遍，这个回卷会落到错误字节位置，于是那一行被跳过。
  实测条件（同一个文件、同一段代码）：
  - 标签在字节 2900 附近时找不到，往前挪 1 行 `REM` 就找得到；
  - 把回跳换成前跳（`goto :PARSE_DONE`）就正常；
  - 文件改成 CRLF 行尾也正常（字节偏移变了）；
  - 最小复现（40 行以内的 `goto :LOOP`）**不复现** —— 和文件内容/长度有关，不是阈值型的。
  规则没有定性，**不要依赖回跳 goto 能工作**。

  > **2026-10-30 补充：真正的根因是行尾，不是回跳本身。**
  > "改成 CRLF 就正常"当时被记成巧合，其实不是巧合：**LF 行尾的批处理文件，
  > cmd 用字节偏移跟踪文件位置，`goto` / `call :label` 的跳转位置会算错**。
  > 转成 CRLF 之后，同一个文件、同样的回跳，全部稳定复现正常。
  > 详见 entry 34 —— **回跳/goto 在 CRLF 下是安全的，行尾才是要修的东西**。

- **Prevention**: 脚本里不要有"跳回上面某个标签"的 `goto`。
  - 参数解析用 `for %%A in (%*) do (...)` 一次扫完，天然没有回跳；
  - 循环用 `for /l`（计数）或 `for /f`（枚举），不要 `goto` 回去；
  - 收尾标签（`:DONE` / `:EXIT`）放在**文件末尾**，让所有 `goto :DONE` 都是前跳；
  - 需要子程序时优先 `goto` + 明确返回点，不要 `call :label`（见 entry 22）。
- **Safe pattern**:

  ```bat
  REM 不要这样（回跳 goto，可能报"cannot find the batch label"）：
  :PARSE_ARGS
  if "%~1"=="" goto :PARSE_DONE
  if /i "%~1"=="--apply" set "APPLY=1"
  shift
  goto :PARSE_ARGS
  :PARSE_DONE

  REM 这样写（没有回跳）：
  for %%A in (%*) do (
      if /i "%%~A"=="--apply" set "APPLY=1"
  )
  ```

  本仓库（2026-10-29）已经把所有模板脚本的回跳 goto 清掉：
  `build.bat` / `flash.bat` / `fix_build.bat` / `rtt_viewer.bat` / `rtt_logger.bat` /
  `daily_report.bat` / `weekly_report.bat` / `monthly_report.bat` /
  `new_project.bat` / `update_scripts.bat`。
  `06_Project_Examples/YTM32B1MD1_FlexCAN/` 下的示例副本还是老结构（自驱流程不改该目录）。

## 24. `for (...) do (` 块里的 `echo` 文本带 `)` 会提前关闭整个块

- **Symptom**: `fix_build.bat` 报 `. was unexpected at this time.`，而且是在**第一次
  编译之前**就报 —— 说明是块解析失败，不是运行时错误。
- **Root cause**: `echo [OK] Build passed after %%A attempt(s).` 里的 `)` 在块内被当成
  **块的结束符**：cmd 在 `attempt(s` 处就闭合了 `for` 块，剩下的 `.` 被当成一条命令，
  于是报 "`.` was unexpected at this time."。
- **Prevention**: 放进 `for` / `if` 块里的 `echo` 文本不要带 `)`；要么改写文案，
  要么写成 `attempt^(s^)` 转义。
- **Safe pattern**:

  ```bat
  for /l %%A in (1,1,%MAX_RETRY%) do (
      echo [OK] Build passed after %%A attempts.        REM 没有括号
      echo [OK] Build passed after %%A attempt^(s^).    REM 或转义
  )
  ```

## 25. `findstr /R` **没有** `^` / `$` 锚点

- **Symptom**: `monthly_report.bat 2026-01` 生成的文件名对，但 `-Month` 参数没生效；
  `daily_report.bat --append "..." 2026-01-01` 忽略日期参数，报告写成了"今天"。
- **Root cause**: `findstr /R` 的正则不是 PCRE：`^` 和 `$` 是**普通字符**，
  模式 `^[0-9][0-9][0-9][0-9]-[0-9][0-9]$` 永远匹配不上（实测 `echo 2026-01 | findstr /R "^[0-9]...$"` 返回 1）。
  `findstr` 的词边界是 `\<` 和 `\>`。
- **Prevention**: 用 `\<` / `\>` 做边界，并且加 `/C:` 把整个模式当成字面量：

  ```bat
  echo %%~A | findstr /R /C:"\<[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]\>" >nul
  ```

  实测：`2026-01-01` 匹配、`abc2026-01-01xyz` 不匹配、`2026-01-0` 不匹配。

## 26. `for %%A in (%*)` 里的 `%%A` **保留**引号，要用 `%%~A`

- **Symptom**: `daily_report.bat --append "parse regression test" 2026-01-01` 报
  `regression was unexpected at this time.`；
  变量里带着引号，套进 `if "%VAR%"==""` 判断就变成 `if not ""parse regression test""==""`，
  引号提前闭合，后面的词被当成命令。
- **Root cause**: `for %%A in (%*)` 的 `%%A` 是 `%*` 展开后的**原始 token**，
  shell 加的引号还在里面（实测 `%%A` = `"parse regression test"`，`%%~A` = `parse regression test`）。
- **Prevention**: 取值一律用 `%%~A`；`%%A` 只用来做整词比较（`if /i "%%~A"=="--flag"`）。

## 27. `New-Item -ItemType SymbolicLink` 的权限错误是**非终止**错误，会"谎报成功"

- **Symptom**: 分发脚本给四个目标全部打印 `[OK] linked`，但事后检查**一个链接都没建成**，
  目标目录根本不存在。同时 stderr 里躺着 `Administrator privilege required for this operation`。
- **Root cause**: `New-Item` 遇到权限问题只写一条错误记录，**不抛异常**。
  脚本里 `$ErrorActionPreference = 'Continue'`（默认值）时，`try { New-Item ... } catch { ... }`
  的 catch 根本不会进，代码继续往下走，于是打印了假的成功。
- **Prevention**:
  - `New-Item ... -ErrorAction Stop` 把错误变成终止错误；
  - 成功后**再验证一次**：`Get-Item -Force` 的 `LinkType` 必须是 `SymbolicLink` / `Junction`；
  - 复制模式也要验证目标里真的有 `SKILL.md`。
- **Safe pattern**:

  ```powershell
  try {
      New-Item -ItemType SymbolicLink -Path $target -Target $source -ErrorAction Stop | Out-Null
      $made = Get-Item -LiteralPath $target -Force
      if ($made.LinkType -ne 'SymbolicLink') { throw "not a link" }
      Write-Output "[OK] linked"
  } catch {
      # fallback: copy
  }
  ```

- **本机现状**: 建符号链接需要管理员或开发者模式，本机没有 → 实际分发用**复制**
  （`-Mode Copy` 为默认）。源改了要重跑 `install_skills.bat`。

## 28. `Copy-Item -Path "src\*" -Recurse` 会把子目录**摊平**

- **Symptom**: skill 复制到目标后，`references/script_catalog.md` 变成了目标根目录下的
  `script_catalog.md`，`SKILL.md` 里的相对链接全部失效。
- **Root cause**: 通配符 + `-Recurse` 组合时，PowerShell 把 `src\references` 当成一项，
  把它的**内容**铺到了目标根，而不是保留 `references/` 这一层。
- **Prevention**: 逐项按字面路径复制：

  ```powershell
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  Get-ChildItem -LiteralPath $source -Force | ForEach-Object {
      Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
  }
  ```

- **Safe pattern**: 复制完断言关键文件在**预期路径**上：
  `Test-Path (Join-Path $target 'references\script_catalog.md')`。

## 29. `claude mcp add` 拒绝以 `--` 开头的参数

- **Symptom**: `claude mcp add automation-stack -s user -- uv --directory D:/... run mcp-automation-stack`
  报 `error: unknown option '--directory'` —— 即使 `--` 之后也一样。
- **Root cause**: Claude Code 的参数解析器把 `--` 之后的 `--directory` 仍当成自己的选项。
- **Prevention**: 把命令包成一个 `.cmd` 包装器，注册时只给一个路径：

  ```bat
  REM run-server.cmd
  uv --directory "%_DIR%" run mcp-automation-stack
  ```

  ```bash
  claude mcp add automation-stack -s user -- "D:\...\mcp-automation-stack\run-server.cmd"
  ```

- **注意**: Codex 的 `config.toml` 用的是 `command = "uv"` + `args = [...]` 数组，
  没有这个限制 —— 但两边用同一个包装器更省心。

## 30. cmd 里 `"%~dp0"` 的尾随反斜杠会吃掉引号

- **Symptom**: `run-server.cmd` 里 `uv --directory "%~dp0" run ...` 报
  `error: 'uv' requires a subcommand but one was not provided`。
- **Root cause**: `"D:\path\"` 里的尾随反斜杠把闭合引号转义掉了，cmd 传给 uv 的参数是坏的。
- **Prevention**: 先把尾随反斜杠去掉再拼路径：

  ```bat
  set "_DIR=%~dp0"
  if "%_DIR:~-1%"=="\" set "_DIR=%_DIR:~0,-1%"
  uv --directory "%_DIR%" run mcp-automation-stack
  ```

## 31. skill 的 `SKILL.md` 用 **UTF-8 无 BOM**

- **Symptom**: 分发到 agent 的 skill 能被 Claude 加载，但换个 loader（或换个版本）就
  "没有 frontmatter"，description 读不出来。
- **Root cause**: frontmatter 靠文件头三个字符是 `---` 来识别。BOM（`EF BB BF`）
  排在它前面，严格的 loader 判定"不是 frontmatter"。Claude Code 2.1.296 能容忍，
  但不能指望所有宿主都容忍。
- **Prevention**: `05_Documentation/agent_integration/skills/**` 下的 `.md` 用
  **UTF-8 无 BOM + LF**（与仓库其它文档"BOM" 的约定相反，这是唯一例外，
  已写进根 `AGENTS.md` 的编码规则）。
- **Safe pattern**: 分发后校验四端的 `SKILL.md` 与源哈希一致、且首字节是 `-`：

  ```powershell
  $b = [System.IO.File]::ReadAllBytes($skill)
  $b[0] -eq 0x2D -and $b[1] -eq 0x2D -and $b[2] -eq 0x2D   # "---"
  ```

- **顺带**: 本机建目录符号链接需要管理员权限，所以 `install_skills.bat` 默认是**复制**
  （`-Mode Copy`）。源改了要重跑分发脚本，脚本会覆盖已有副本。

## 32. 同一个 skill 放两层 → 列表里出现**两条**

- **Symptom**: 在 Codex 里搜 `embedded-automation` 出来两个结果，路径分别是
  `~/.codex/skills/...` 和 `~/.agents/skills/...`。
- **Root cause**: Codex 会**同时**扫 `~/.codex/skills/` 和 `~/.agents/skills/`，
  两处都有同名 skill 就会渲染成两条（没有去重）。
  本机既有 skill 里 `archify`、`c-coding-style`、`multi-star-skill` 也是双份，
  所以这不是新问题，只是新加的 skill 跟着踩了。
- **Prevention**: **一个 skill 只放一层**。
  - Codex → `~/.codex/skills/<name>/`
  - Claude CLI → `$CLAUDE_CONFIG_DIR/skills/<name>/`（本机是
    `D:\software_download\Claude\cli\data\skills`）
  - Claude Desktop → `D:\software_download\Claude\desktop-data\.claude\skills\`
    （CLI 不扫这个目录，放这里不会让 CLI 出现重复）
  - **不要**再放 `~/.agents/skills/`：Codex 也扫它。
  `install_skills.ps1` 的默认目标列表因此只写三层，不含 `.agents\skills`。
- **注意**: skill 列表是**会话启动时**的快照。改了分发目录后，当前会话里仍会显示旧的两条，
  新开一个会话才是干净的一份。

## 34. `.bat` 用了 LF 行尾 → cmd 跳到错误的行，脚本"少做了一半"还不报错

- **Symptom**：`update_scripts.bat --apply` 报 `Summary: 1 to update`，可实际上改了
  **2 个**文件。单独跑一次 dry-run，输出更怪：
  - 结论行 `[OK] All scripts are up to date.` 打印了**两遍**；
  - 21 个受管文件打印出 **22** 行状态，其中 2 个文件**根本没出现**
    （`lib\prune_logs.ps1` 不见了），另 2 个重复出现；
  - 行的顺序也是乱的：中间插了一段 `monthly_report.*`，然后才是 `lib\jlink_*`。
  **最要命的是：退出码 0，没有任何报错。**
- **Root cause**：**`.bat` 文件用了 LF 行尾。**
  cmd.exe 在批处理文件里用**字节偏移**跟踪"当前读到哪"，而它的偏移算术假定行尾是
  CRLF。LF-only 的文件里，`call :label` / `goto :EOF` 的跳转落点会算错，
  于是 `call :CHECK_ONE` 返回后**从错误的行继续执行** —— 跳过几条、又重复几条。
  落点取决于文件内容，所以**改一行就换一个坏法**，无法靠"记住哪个偏移有问题"来绕开。
  仓库根 `AGENTS.md` 的编码规则里本来就写着 `.bat` 用 CRLF（entry 9），
  但实际入库的 18 个 `.bat` **全是 LF** —— 规则被违反了。
- **Prevention**：
  - **`.bat` 一律 CRLF**（entry 9 的规则，本条是它的"为什么"）。
  - 用 `.gitattributes` 钉死，别指望每个开发者的 `core.autocrlf` 设置：

    ```gitattributes
    *.bat text eol=crlf
    * text=auto eol=lf
    ```

    仓库里存 LF，checkout 出来是 CRLF —— diff 干净，工作树正确。
    **只改工作树不配 `.gitattributes` 是白干**：别人 clone 出来还是 LF。
  - **别把症状当病因**。entry 22 / entry 23 把"标签查找不可靠 / 回跳 goto 不可靠"
    当成了根因，于是给出了"不要用 `call :label`""不要回跳"这类绕行建议。
    根因其实是行尾。**先修行尾，再决定要不要重构跳转结构。**
  - **给脚本加自检**，让"控制流被跳过"变成响亮的失败而不是错的数字。
    `update_scripts.bat` 现在把"应比对的文件数"从环境变量
    （`Get-ChildItem Env:FILE_*_DST`）算出来，和实际处理过的条数比对，
    对不上就 `[FAIL]` 并拒绝报数。
- **Safe pattern**（验证某个 `.bat` 的行尾）：

  ```powershell
  $b = [IO.File]::ReadAllBytes($f)
  $crlf = 0; $lf = 0
  for ($i = 0; $i -lt $b.Length; $i++) {
      if ($b[$i] -eq 10) { if ($i -gt 0 -and $b[$i-1] -eq 13) { $crlf++ } else { $lf++ } }
  }
  # CRLF 应等于行数，LFonly 应为 0
  ```

- **对照实验**（同一个文件，只改行尾，其余不动）：

  | 版本 | 状态行数 | 唯一条目 | 结论行 |
  |---|---|---|---|
  | LF 原版 | 22 | **19**（丢 2 个） | 3 |
  | LF + 中间插 1 行 | 22 | **19** | 3 |
  | CRLF 原版 | 21 | 21 | 1 |
  | CRLF + 中间插 1 行 | 21 | **21** | 1 |

  CRLF 下插入一行不会改变行为 —— 说明它是结构性正确，不是偏移碰巧对上了。
- **本仓库的真实 bug（2026-10-30 session）**：在 `p2532-hd` 上验证
  `embedded-automation` skill + `mcp-automation-stack` 时发现。修法：
  仓库加 `.gitattributes`，18 个 `.bat` 全转 CRLF，`update_scripts.bat` 加自检。


## 33. 门禁的"没判"被当成"判过了"

- **Symptom**: 增量编译（`make`）一个文件都不用重编时，IAR 只打一行
  `Build is up to date`，日志里没有 `Total number of warnings:` 汇总行。
  脚本照样打印 `[OK]  Build succeeded.`，退出码 0，MCP 还返回 `gate_passed: true` ——
  看起来像"编译过了，门禁也过了"，实际上**门禁根本没执行**。
  真正危险的是反过来的情况：日志被截断、IAR 改了输出格式，`iar_log_check.ps1`
  读不到汇总行，旧代码只打一句 `[WARN]` 就当成功放行 —— **判不了被当成了判过了**。
- **Root cause**: 旧实现只有"通过 / 不通过"两态，没有"不适用"和"无法验证"这两态。
  - `iar_log_check.ps1` 读不到汇总行时一律返回 2，`build.bat` 把 2 映射成
    `[WARN]` + 退出码 0；
  - MCP 侧 `gate_passed = result.exit_code == 0`，只有当 `warnings`/`errors`
    都非 None 时才用实测值覆盖。于是"没读到计数"直接落回 `True`。
  两处都是同一个错误假设：**没有反证就是通过**。构建工具的门禁恰恰相反 ——
  读不到计数时，什么都不能断言。
- **Prevention**: 门禁拆成三态，每态一个明确的出口，**不允许静默降级**：
  | 情况 | helper 退出码 | `build.bat` 退出码 | 语义 |
  |---|---|---|---|
  | 门禁执行了且通过 | 0 | 0 | 通过 |
  | 门禁执行了且不通过 | 1 | 5 | 不通过 |
  | 没东西可编（`make` 空转 / `clean`） | 3 | 0 | **不适用**，输出必须写明"gate not evaluated" |
  | 该判却判不了（缺汇总行 / helper 缺失） | 2 | 5 | **无法验证** —— 失败，不是通过 |

  MCP 侧 `gate_passed` 同步改成三态（`True` / `False` / `None`），`None` 表示
  "门禁没跑过"。**任何"读不到就是好"的默认都等于把故障藏起来。**
- **Safe pattern**（判定门禁结果时）:

  ```bat
  REM helper: 区分"没重编"和"判不了"
  if ($warnings -lt 0 -or $errors -lt 0) {
      if (Test-NoOpBuild) { Write-Output "[OK] Nothing was recompiled ..."; exit 3 }
      Write-Output "[FAIL] No IAR totals in the log -- cannot judge ..."; exit 2
  }
  ```

  ```python
  # MCP: 没读到计数就是 None，不能是 True
  gate_passed: bool | None = None
  if warnings is not None and errors is not None:
      gate_passed = warnings <= warn_baseline and errors <= error_baseline
  ```

- **验证**: 看日志里有没有 `Total number of warnings:` 那一行 —— 没有就说明这次
  没有产生新的计数，**不能拿它当"门禁通过"的证据**。要确认门禁真的跑过，
  必须看全量 `build` / `rebuild` 的日志。
- **本仓库的真实 bug（2026-10-30 session）**: `p2532-hd` 项目上验证
  `embedded-automation` skill + `mcp-automation-stack` 时发现。修法就是上表：
  `iar_log_check.ps1` 加退出码 3、`build.bat` 把 2 映射成失败并给 3 单独的输出分支、
  MCP 的 `gate_passed` 改成三态并加 `gate_note` 字段。

## 35. RTT stub 与官方 SEGGER_RTT 并存 —— 一个项目留下两个 RTT 目录

- **Symptom**: 项目里同时出现 `rtt\` 和 `app\Rtt\` 两个 RTT 目录。`app\Rtt\` 里是官方
  `SEGGER_RTT.{c,h}` / `SEGGER_RTT_Conf.h` / `SEGGER_RTT_printf.c`（已登记进 `.ewp`、
  编进镜像）；`rtt\` 里是 `segger_rtt_stub.{h,c}` + `rtt_config.h`，被 `.gitignore` 忽略、
  不进 `.ewp`、没有任何源码 `#include` 它 —— 纯冗余。更隐蔽的是 `git status` 里看不到它，
  于是这份重复代码能一直躺着，直到有人数目录才发现。
- **Root cause**: 两条来源各自都对，叠加起来才重复：
  1. `new_project.bat` **无条件**生成 `rtt\` stub sidecar，不管项目里是否已有官方实现；
  2. 项目后续按手册集成官方 RTT 到 `app\Rtt\`，旧版手册还教人放进 `app\rtt\` ——
     Windows 文件系统大小写不敏感，`app\rtt` 和 `app\Rtt` 是**同一个文件夹**。
  放大器：未锚定的 `.gitignore` 规则 `rtt/` 会连 `app\Rtt\` 一起忽略，让官方源码进不了库
  （`GD32A511_MCAL_Verify` 真实踩过，修法见 commit `8fdd86b`）。
- **Prevention**:
  - 生成前先探测官方实现：`app\*\SEGGER_RTT.h` 或 `rtt\SEGGER_RTT.h` 命中就跳过 stub
    （`new_project.bat` 现在这么做，`--force-rtt-stub` 可强制）。
  - `.gitignore` 路径规则**一律用 `/` 锚定仓库根**，不要写裸 `rtt/`。
  - 官方 RTT 只放**参与编译**的目录（`app\Rtt\`、`app\Main\`），不要放被 ignore 的 `rtt\`。
- **Safe pattern**（探测官方实现，命中即跳过 stub）:

  ```bat
  set "RTT_OFFICIAL="
  for /d %%D in ("%PROJECT_ROOT%\app\*") do if exist "%%~fD\SEGGER_RTT.h" if not defined RTT_OFFICIAL set "RTT_OFFICIAL=%%~fD\SEGGER_RTT.h"
  if not defined RTT_OFFICIAL if exist "%PROJECT_ROOT%\rtt\SEGGER_RTT.h" set "RTT_OFFICIAL=%PROJECT_ROOT%\rtt\SEGGER_RTT.h"
  ```

- **验证（2026-12-03 实测）**: 三个临时项目 —— 空项目仍生成 `rtt\` 三件套 +
  `/rtt/` 忽略规则；有 `app\Rtt\SEGGER_RTT.h` 的项目打印
  `[SKIP] Official SEGGER RTT already integrated` 且 `dir rtt` 报"找不到文件"、
  `.gitignore` 不写 RTT 规则；加 `--force-rtt-stub` 恢复生成。另测
  `rtt\SEGGER_RTT.h`（旧布局）同样被识别，且不会被 stub 覆盖。

## 36. cmd 延迟展开吃掉 `!` —— `.gitignore` 白名单"写了但没生效"

- **Symptom**: `.gitignore` 里明明写了 `!/.scripts/agents.imports.txt`，
  `git ls-files` 里那个文件却仍然不在；或者回读 `.gitignore` 看到的是 `/.scripts`
  而不是 `!/.scripts`。白名单规则**看起来写了，实际静默失效** ——
  而且脚本全程 exit 0，没有任何报错。
- **Root cause**: 批处理脚本主体开了 `setlocal enabledelayedexpansion`
  （脚本里到处用 `!VAR!` 展开）。在这个上下文里，`echo !/.scripts` 中的 `!`
  被当成延迟展开的起始符，后面又没有配对的 `!`，于是**整段 `!` 被吞掉**，
  写出去的是 `/.scripts`。`findstr /X /C:"!/.scripts"` 同样受影响 ——
  匹配串里的 `!` 也会被吃掉，于是"判重"永远判不中，规则会被反复追加。
- **Prevention**:
  - 凡是**要写字面 `!` 的行**（`.gitignore` 白名单、`echo` 出来的 `!`），
    必须放在 `setlocal DisableDelayedExpansion` 段里，`endlocal` 之后恢复。
  - 别把 `!` 行挪到 `endlocal` 之后 —— 那就又回到延迟展开生效的老坑。
  - 写完立刻**回读文件**核对，别相信"脚本跑过了"。
- **Safe pattern**:

  ```bat
  setlocal DisableDelayedExpansion
  findstr /X /C:"!/.scripts" "%GITIGNORE%" > nul 2>&1
  if errorlevel 1 echo !/.scripts>> "%GITIGNORE%"
  endlocal
  ```

- **验证**: `type .gitignore | findstr "!"` 能看到 `!` 开头的行，
  再用 `git ls-files .scripts` 确认入库的只有白名单里那两个清单。
  本仓库真实 bug（2026-12-15 session）：`new_project.bat` 的 `.gitignore` 段
  最初在延迟展开开启状态下写白名单，`!` 全被吃掉、规则静默失效。

## 37. 事件动作里 `$script:` 读不到外层变量 —— watcher 监听到了也永远不编译

- **Symptom**: `auto_build_watcher.ps1` 启动了、目录也监听到了，但保存 `.c`/`.h`
  之后**什么都不发生**：没有 "Detected change"，没有编译，脚本输出里连一行报错都没有。
  `build.bat` 一次都没被调用过。
- **Root cause**: `Register-ObjectEvent -InputObject $w -EventName "Changed" -Action $action`
  的动作脚本块**在自己的作用域里执行**。动作体里写 `$script:lastBuild`，
  在那里读出来是 `$null`（不是外层那个变量），于是
  `$now - $script:lastBuild` 抛
  "找不到“op_Subtraction”的参数计数为“2”的重载"（英文版 "no op_Subtraction overload taking 2 arguments"），
  动作在调用 `build.bat` **之前**就被掐断。事件作业会把动作里的异常吞掉，
  所以控制台**完全看不到任何错误** —— 这就是"静默"的来源。
  同一个作用域问题还让 `$script:debounceSeconds` 变成 `$null`，
  于是 debounce 判定 `$elapsed -lt $null` 恒为假，等于没有 debounce。
  注意：**非限定名**的变量（`$buildScript`）能正常取到外层的值，
  只有 `$script:` 这个显式作用域前缀取不到。
- **Prevention**: 跨作用域要共享、并且要能被写回的状态，放进**一个对象**里
  （hashtable / PSCustomObject）：动作体用非限定名拿到这个变量，再改它的属性 ——
  对象是同一个引用，赋值对下一次事件可见。
  不要指望 `$script:` 在事件动作里指回定义它的那个脚本作用域。
- **Safe pattern**:

  ```powershell
  # 外层：状态装进 hashtable
  $watchState = @{ lastBuild = Get-Date 0; debounceSeconds = 3 }

  # 动作体：非限定名取对象，改它的属性
  $action = {
      $now = Get-Date
      $elapsed = ($now - $watchState.lastBuild).TotalSeconds
      if ($elapsed -lt $watchState.debounceSeconds) { return }
      $watchState.lastBuild = $now
      & cmd /c "`"$buildScript`" build" | Out-Null
  }
  ```

- **验证**: 沙箱里放一份会写 marker 文件的桩 `build.bat`，跑 watcher 后改一个
  `Sources\probe.c`，看 marker 有没有出现；连改两次看是不是只触发一次（debounce 生效）。
  本仓库真实 bug（2026-12-16 session）：`auto_build_watcher.ps1` 的 debounce 段
  用的就是 `$script:lastBuild`，watcher 从来没有编译过任何东西。

## 38. `$null -notmatch 'x'` 返回空值 —— 干跑的"中止"分支永远进不去

- **Symptom**: 脚本明明白白写了"干跑默认不落盘"，实际跑下来**照样备份并覆盖文件**。
  `update_scripts.bat` 文件头写着 "Dry-run by default; --apply to actually copy"，
  可是不带 `--apply` 跑一次，输出里直接出现
  "Backed up changed scripts to ..." 和一堆 "[OK] ... (updated)"。
- **Root cause**: PowerShell 的比较运算在 **LHS 为 `$null`** 时返回的不是布尔值，
  而是 `$null` 本身。`$null` 在 `if` 里是 falsy，于是

  ```powershell
  $answer = Read-Host "Apply these changes? (y/N)"      # 没有交互 stdin 时返回 $null
  if ($answer -notmatch '^(?i)y$') { "Aborted."; exit 0 }  # $null -notmatch -> $null -> falsy
  $doApply = $true
  ```

  `if` 判的是**否定比较的结果**，而否定比较结果为 falsy，
  Aborted 分支被跳过 —— 脚本把"读不到输入"当成了"用户同意"。
  实测（stdin 为空）：
  `powershell -NoProfile -Command "$a=Read-Host 'p'; Write-Host ('notmatch=' + ($a -notmatch '^(?i)y$'))"`
  输出 `notmatch=`（空）。
- **Prevention**: **不要拿否定比较的结果直接做分支条件**，改成对匹配结果取反：
  `if (-not ($answer -match '^(?i)y$'))`。`$null -match '...'` 同样是 `$null`，
  而 `-not $null` 是明确的真值，空输入就会正确走进 Aborted。
  凡是 `$x -notmatch ...` / `$x -notlike ...` 直接写在 `if` 里，都要检查 LHS 会不会是 `$null`。
- **Safe pattern**:

  ```powershell
  $answer = Read-Host "Apply these changes? (y/N)"
  if (-not ($answer -match '^(?i)y$')) {
      Write-Output "Aborted."
      exit 0
  }
  ```

- **验证**: 在一个脚本与模板不一致的工程里不带 `--apply` 跑一次同步：应输出 `Aborted.`，
  且 `.scripts` 下**不产生 backup 目录**、脚本与清单的 SHA256 都不变。
  本仓库真实 bug（2026-12-16 session）：`manifest_tools.ps1` 的 Sync 分支。
  legacy 分支用 `set /p` + `if /i not "!CONFIRM!"=="y"`，空值会正确中止，只有 manifest 这条路径有这个问题。

## 39. `ConvertTo-Json` 的缩进与换行随 PowerShell 版本变 —— 入库文件被整文件重排

- **Symptom**: `.scripts\scripts.manifest` 是**入库的共享文件**（每个工程都要带，
  `update.bat` 靠它决定同步哪些脚本），可每次 `update.bat --apply` 之后
  `git status` 里它都是脏的，`git diff` 显示整个文件几十行全变了 ——
  但 `profiles` / `scripts` 的内容一个字都没变。
- **Root cause**: 写这个文件的两条路径跑在**不同的 PowerShell 版本**上：
  `new_project.bat` 用 `powershell.exe`（5.1）或 `pwsh`（7）调 Deploy，
  `update_scripts.bat` 用 `powershell.exe`（5.1）调 Sync。
  而 `ConvertTo-Json` 的输出格式跟版本走：5.1 输出 4 空格缩进 + 对齐冒号 + CRLF，
  7 输出 2 空格缩进 + LF。同一份内容、两个写手、字节不同，
  git 看到的就是"整文件重排"。
  实测同一段 `[ordered]` 字典：
  - powershell.exe 5.1：`    "schemaVersion":  1,`（4 空格缩进，冒号后两个空格，CRLF）
  - pwsh 7：`  "schemaVersion": 1,`（2 空格缩进，冒号后一个空格，LF）
- **Prevention**: **入库文件不能用宿主相关的序列化器写**。
  要么自己写一个固定版式的序列化（推荐），要么至少保证所有写手都是同一个版本。
  换行符也要写死，不要用 `[Environment]::NewLine` —— 那等于把平台差异写进版本库。
- **Safe pattern**:

  ```powershell
  function Write-ProjectManifest([string]$Path, [string[]]$Profiles, [string[]]$Scripts) {
      # 固定版式：2 空格缩进、LF、UTF-8 无 BOM、末尾换行 —— 与宿主版本无关
      $lines = @(
          '{',
          '  "schemaVersion": 1,',
          ('  "profiles": {0},' -f (Format-JsonStringArray $Profiles)),
          ('  "scripts": {0}'   -f (Format-JsonStringArray $Scripts)),
          '}'
      )
      Write-Utf8NoBom $Path (($lines -join "`n") + "`n")
  }
  ```

- **验证**: 同一份清单分别用 `powershell.exe` 和 `pwsh` 写盘，比 SHA256 必须相同；
  再拿输出和**已入库**的那份比（`git show HEAD:.scripts/scripts.manifest` 导出原始字节，
  **别用 `git show | Out-String`** —— PowerShell 的管道会把 LF 重新拼成 CRLF，测出来是假的）。
  本仓库真实 bug（2026-12-16 session）：`manifest_tools.ps1` 的 Deploy 与 Sync 两处写盘点。


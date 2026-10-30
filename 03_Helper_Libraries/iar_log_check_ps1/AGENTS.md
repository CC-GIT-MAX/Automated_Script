# AGENTS.md — iar_log_check.ps1

## 用途

编译质量门禁：读一份 IAR 编译日志，判断这次编译有没有**新增** warning、有没有 error。

由 `build.bat` 在 `iarbuild` 返回 0 之后调用。**不是**独立工具，正常不直接跑。

## 判定规则

```
X2 = 编译后的 warning 数        X1 = 改动前的 warning 数（基线）
Y2 = 编译后的 error 数          Y1 = 改动前的 error 数（基线）

X2 > X1  或  Y2 > Y1   →  失败
X2 <= X1 且 Y2 <= Y1   →  通过
```

基线默认 0 / 0，也就是"**不许新增 warning、error 必须是 0**"。
基线写在 `project.env.bat` 的 `IAR_WARN_BASELINE` / `IAR_ERROR_BASELINE`。

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File iar_log_check.ps1 `
  -LogFile <build 日志> [-WarnBaseline <n>] [-ErrorBaseline <n>]
```

## 输入

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `-LogFile` | 是 | - | IAR 编译日志（`build_logs\build_<ts>.log`） |
| `-WarnBaseline` | 否 | `0` | 允许的 warning 上限（X1） |
| `-ErrorBaseline` | 否 | `0` | 允许的 error 上限（Y1） |

## 输出

stdout 是纯 ASCII 的状态行：

```
[iar] warnings: 2 (baseline 0)   errors: 0 (baseline 0)
[FAIL] New warnings: 2 > 0 (baseline).
       Fix them and build again. The offending lines:
       D:\...\StartupTest.c(429) : Warning[Pe223]: function "PRINTF" declared implicitly
       Log: D:\...\build_logs\build_20261029_100806.log
[HINT] To accept the current state as the new baseline, set in project.env.bat:
         set "IAR_WARN_BASELINE=2"
         set "IAR_ERROR_BASELINE=0"
```

计数取自 IAR 日志末尾的汇总行（最后一条出现的那次）：

```
Total number of errors: 0
Total number of warnings: 2
```

## 退出码

| 码 | 含义 |
|---|---|
| 0 | 门禁通过 |
| 1 | 门禁不通过（有新增 warning 或 error） |
| 2 | 日志里没有 IAR 汇总行，**且这次不是空构建** —— 无法判断 |
| 3 | 这次**没有重编任何文件**（IAR 报 `Build is up to date`），门禁不适用 |

2 和 3 都是"日志里没有汇总行"，但语义完全不同：

- **3 = 没有新东西可判**。IAR 认为工程已经是最新，一个文件都没编，所以不可能产生
  新的 warning。树相对上一次成功编译没有变化。
- **2 = 该判却判不了**。这次编过东西，日志却没有汇总行（IAR 输出格式变了、
  日志被截断、helper 指向了错误的文件）。这是异常，不是"没问题"。

`build.bat` 的映射：

| helper 退出码 | build.bat 退出码 | 含义 |
|---|---|---|
| 0 | 0 | 门禁通过 |
| 1 | 5 | 门禁不通过 |
| 2 | 5 | 门禁**无法验证** —— 不是通过 |
| 3 | 0 | 门禁不适用（没重编），输出会明说"gate not evaluated" |

退出码 3 时 stdout 是：

```
[OK] Nothing was recompiled -- the warning/error gate does not apply.
     IAR reported the project as already up to date; the tree is unchanged.
     Run a full build (build.bat build) to evaluate the gate.
```

## 依赖

无外部依赖，只用 Windows PowerShell 5.1+ 的 `Get-Content` 和正则。

## 已知问题

- **只认 IAR 的英文汇总行**。日志语言或格式变了就读不到计数（退出码 2）。
- **汇总行取最后一条**。IAR 每个工程组打印一次汇总，多工程时只看最后一个。
- **基线不会自动更新**。要接受当前状态，开发者自己改 `project.env.bat`（脚本不写配置文件）。
- **空构建识别依赖 IAR 的英文提示**（`Build is up to date` / `Nothing to do`）。
  IAR 换了措辞，空构建会退化成退出码 2（无法验证），`build.bat` 会失败而不是
  假通过 —— 方向是安全的（宁可失败不可误判通过），但需要更新这里的匹配串。

## 后续工作

- 支持"按 warning 代码分类"的基线（例如只盯 `Pe188` 这种真正碍事的）
- 支持把门禁结果写进日报

## 依赖清单（复制此脚本时一起搬）

`iar_log_check.ps1` 是叶子 helper，**不**依赖其它仓库文件，但调用它的 `build.bat` 必须能找到它。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/iar_log_check_ps1/iar_log_check.ps1` | `<PROJECT_ROOT>\.scripts\lib\iar_log_check.ps1` |
| 调用方（必填） | `01_Build_Automation/build_bat/build.bat` | `<PROJECT_ROOT>\.scripts\build.bat` |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| PowerShell | 5.1+ on Windows | 解析日志 |

**移植命令（cmd，在新项目根跑）**

    mkdir .scripts\lib 2>nul
    copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\iar_log_check_ps1\iar_log_check.ps1" .scripts\lib\iar_log_check.ps1

## 移植后验证

    test -f .scripts\lib\iar_log_check.ps1                    REM helper 在位
    powershell -NoProfile -ExecutionPolicy Bypass -File .scripts\lib\iar_log_check.ps1 -LogFile .scripts\build_logs\build_*.log
    REM 上面这条对通配符不生效，用真实文件名跑；期望退出码 0（基线 0 且无 warning）
    .scripts\build.bat build                                   REM 端到端：有新增 warning 时退出码 5

见 `build.bat`（调用它）、`03-build.md`（操作说明）。

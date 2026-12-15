# 脚本功能分类登记（全量）

> **唯一分类来源。** 新增、重命名或下线入口脚本时必须更新本表，
> 并同步 `SKILL.md` 里的路由表（见 `../../AGENTS.md` 的"两条必须同步的清单"）。
>
> 分类只按**功能类型**分，不额外标注副作用等级；agent 自主调用时的安全边界
> 由 skill 正文里的硬约束保证（探针互斥、需板在位、退出码语义）。

## 一、构建类

| 入口脚本 | 命令（项目根执行） | 成功判据 | 用途 |
|---|---|---|---|
| `build.bat` | `.scripts\build.bat build` | `[OK]  Build succeeded.`，退出码 0 | 编译工程（默认动作）。`mode` ∈ `build`/`clean`/`rebuild`/`make`/`flash` |
| `fix_build.bat` | `.scripts\fix_build.bat 1` | `[OK] Build passed after N attempts.`，退出码 0 | 编译失败后让 agent 按 AGENTS.md 规则自动修，最多 N 轮。**会改源码** |
| `auto_build_watcher.ps1` | `.scripts\auto_build_watcher.ps1` | `Watching for file changes...` | 保存文件即自动编译（长驻进程） |

退出码：`0` 成功 / `1` 编译失败 / `3` 配置或路径错 / `4` IAR 工程找不到 / `5` 质量门禁不通过
（warning 超过基线或出现 error），**或门禁无法验证**（日志缺汇总行、门禁 helper 缺失）/ `99` env 加载失败。

门禁**不适用**时（`make` 空转、`clean` 模式），输出会明写 `quality gate not evaluated`，
退出码仍是 0 —— 但那表示**门禁没跑**，不是门禁通过。判据：构建日志里有
`Total number of warnings:` 才说明这次真的产生了计数。

## 二、烧录类

| 入口脚本 | 命令（项目根执行） | 成功判据 | 用途 |
|---|---|---|---|
| `flash.bat` | `.scripts\flash.bat --verify` | `[OK] Flash succeeded.` + `[OK] Verify passed.`，退出码 0 | 把当前镜像烧进芯片并读回校验。芯片型号取自 `project.env.bat` 的 `JLINK_DEVICE`，全程不弹框 |

参数：`--verify` 加读回比对；`--no-run` 烧完不复位。
退出码：`0` 成功 / `1` 烧录失败 / `2` 校验不通过 / `3` 配置或镜像问题 / `4` `JLINK_BIN` 不存在 / `99` env 加载失败。

## 三、观测类

| 入口脚本 | 命令（项目根执行） | 成功判据 | 用途 |
|---|---|---|---|
| `rtt_logger.bat` | `.scripts\rtt_logger.bat --duration 30` | `[OK] RTT capture finished.`，退出码 0 | 把实板 RTT 输出录成 `logs\rtt_<ts>.log`。官方 `JLinkRTTLogger.exe`，固件侧不需要额外缓存 |

`rtt_logger.bat` 参数：`--duration <秒>` / `--channel <n>` / `--out <文件>`。
退出码：`0` 录到数据 / `1` logger 程序没配或不存在 / `2` 目标上没有 RTT 控制块 /
`3` 连上了但窗口内无数据 / `4` 没生成文件 / `99` env 加载失败。

## 四、报告类

| 入口脚本 | 命令（项目根执行） | 成功判据 | 用途 |
|---|---|---|---|
| `daily_report.bat` | `.scripts\daily_report.bat` | `[OK] Created ...\reports\daily\<日期>.md` | 生成/追加今日日报。`--append "<文字>"` 追加一行；`--regen` 覆盖重写；裸参数 `YYYY-MM-DD` 指定日期 |
| `weekly_report.bat` | `.scripts\weekly_report.bat` | `[OK] Generated ...\reports\weekly\weekly_<区间>.md` | 生成周报。`--from` / `--to` 指定区间，`--no-agent` 产出手工模板 |
| `monthly_report.bat` | `.scripts\monthly_report.bat 2026-07` | `[OK] Generated ...\reports\monthly\monthly_2026-07.md` | 生成月报。参数同上，裸参数是 `YYYY-MM` |

## 五、工程引导类

| 入口脚本 | 命令 | 成功判据 | 用途 |
|---|---|---|---|
| `new_project.bat` | 从目标项目根执行 `<仓库>\02_Template_Management\new_project_bat\new_project.bat --profile <name[,name...]>` | `[DONE] Bootstrap completed.` | 给新项目按 profile 装脚本栈 + 生成 `project.env.bat` + 生成 `AGENTS.md`。**不传 `--profile` 不部署任何脚本**；`--list-profiles` 只打印可选 profile；`--private` 让 `.scripts\` 不进版本库 |
| `update_scripts.bat` | `<仓库>\02_Template_Management\update_scripts_bat\update_scripts.bat --apply` | `[DONE] Scripts updated.` | 从模板同步脚本到项目。默认 dry-run，`--apply` 才真改。项目有 `.scripts\scripts.manifest` 时按 manifest 清单同步，否则走 legacy 清单 |
| `update.bat` | `.scripts\update.bat` | 同上 | 项目内的同步包装：自动向上查找模板仓（找不到时用环境变量 `TEMPLATE_DIR` 覆盖），并先 `pushd` 到项目根 |
| `generate_agents.bat` | `.scripts\generate_agents.bat` | `[OK] ...` | 重新生成项目根 `AGENTS.md`。`--agent` 额外让 agent 补代码分析段 |

## 助手脚本（不是用户入口）

`03_Helper_Libraries\` 下的 `common.bat`、`iar_log_check.ps1`、`jlink_run.ps1`、`jlink_result.ps1`、
`jlink_inject.ps1`、`jlink_device.ps1`、`rtt_logger.ps1`、`rtt_conf_check.ps1`、`prune_logs.ps1`、
`agent_cli.ps1`、`compare_hash.ps1`、`detect_project.ps1`
由上面的入口脚本调用，agent 不直接调（除非排错时手工跑）。

| 助手 | 用途 | 何时直接用 |
|---|---|---|
| `lib\jlink_inject.ps1` | 运行时故障注入：按地址/值/延迟写 32 位寄存器，参数化生成 J-Link Commander 会话 | 排查"某个寄存器状态导致的假象"时；需 `-Addr` / `-Value` / `-AtMs` / `-Reset`，注入期间探针被占，不能并行跑 RTT。**仅 profile `jlink-inject` 部署** |
| `lib\jlink_device.ps1` | 把模糊芯片名解析成精确的 J-Link device 名 | 烧录报"device 名不对"时手工核对一次；日常不需要 |
| `lib\agent_cli.ps1` | 按当前 harness（mcode / codex / claude / dsh）调用对应 agent CLI | 正常由 `fix_build.bat` / `generate_agents.bat` / 报告脚本调用 |

## 项目里装了哪些脚本

以项目 `.scripts\scripts.manifest` 为准（由 `new_project.bat --profile` 生成）：

```powershell
Get-Content .scripts\scripts.manifest
```

里面记录了本次选的 profile 与展开后的脚本清单（含 `requires` 依赖闭包）。
**需要新能力时先检索脚本库再决定移植还是新建** —— 见 `SKILL.md` 的"先检索脚本库"一节。

## 与 MCP tool 的对应关系

MCP `mcp-automation-stack` 只把高频三类包成结构化 tool，其余仍走上面的命令：

| MCP tool | 底层脚本 | 对应分类 |
|---|---|---|
| `build_project` | `build.bat <mode>` | 构建类 |
| `flash_project_image` | `flash.bat --verify` / `--no-run` | 烧录类 |
| `capture_rtt_logs` | `rtt_logger.bat` | 观测类 |

优先级：能用 MCP tool 时用 tool（返回结构化判据），MCP 不可用时回退直接跑 `.scripts\*.bat`。

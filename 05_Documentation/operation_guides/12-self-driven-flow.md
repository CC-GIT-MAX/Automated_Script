# 自驱工作流：让 codex 接管整条链

## 用途

本指南教你怎么在一次 codex 会话里，把"说一句需求 → 改代码 → 编译 → 烧录 → RTT 验证 → 报告"整条链路交给 codex 自主跑完。脚本中心（`Automated_Script_Summary`）已经把工具栈（`build.bat` / `fix_build.bat` / `flash.bat` / `daily_report.bat`）做齐了，这一篇是**调度者**那一层。

## 前置条件

- 项目已经按 [新项目初始化](01-new-project.md) 跑过 `new_project.bat`，`.scripts\` 目录里至少有 `build.bat` / `fix_build.bat` / `flash.bat` / `lib\common.bat` / `project.env.bat`。
- `project.env.bat` 已经填好 `MCU_FAMILY` / `IAR_BIN` / `JLINK_BIN` / `JLINK_DEVICE`（参考 [项目参数配置](02-project-config.md)）。
- IAR 命令行 + JLink 物理链路可用（第一次在第二项目跑前最好先手动 `build.bat build` + `flash.bat --verify` 一次确认 0）。
- `codex --version` 可用；本会话默认能调 `web_search` / `gh search` / `powershell` / `cmd`。

## 启用流程（4 步）

### 1. 复制 master prompt 到项目根

把 `codex_prompt_library.md` 的 `## 12. 端到端自驱工作流` 整段（含 12.1 SOP + 12.2 硬约束）粘到项目根：

```powershell
ni -ItemType Directory -Force -Path .codex | Out-Null
ni -ItemType File -Force -Path .codex\AGENTS.md | Out-Null
notepad .codex\AGENTS.md
```

粘完后**保留** `## 12.` 标题不动，把 `12.1` / `12.2` 整段塞到 `.codex\AGENTS.md` 顶部。codex 在你打开这个项目时会自动读这个文件。

如果只想这次会话用 master prompt，**不要**建 `.codex\AGENTS.md`，改成在 `codex exec` 的提示词里直接贴上 §12 整段：

```powershell
$prompt = Get-Content -Raw "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\codex_prompt_library\codex_prompt_library.md"
$start = $prompt.IndexOf("## 12.")
$section12 = $prompt.Substring($start)
codex exec --skip-git-repo-check -C "$PROJECT_ROOT" -s workspace-write "$section12`n`n用户的实际需求：..."
```

### 2. 替换 RTT stub（仅当你要看 RTT Viewer 输出时）

`rtt\segger_rtt_stub.{h,c}` 是占位实现，**RTT Viewer 看不到任何东西**。要看就按 [烧录与 RTT 观察](11-flash.md) §"一次性配置 / 2. 决定是否走真实 RTT Viewer" 走：把 SEGGER 官方 RTT 覆盖 stub。

### 3. 确认 build / flash 期望退出码

在让 codex 接管前，先手工跑一次：

```powershell
.\.scripts\build.bat build          # 期望 0
.\.scripts\flash.bat --verify       # 期望 0
```

如果任一不返回 0，先按 [IAR 自动编译](03-build.md) / [烧录与 RTT 观察](11-flash.md) 修好再让 codex 接管。

### 4. 明确"提交"触发条件

codex 默认**不** commit / push。等你看完报告（build 0、flash 0、RTT 输出符合预期）后，**显式说**"提交"或"commit"，codex 才会跑 `git add` + `git commit`。本规约来自根 `AGENTS.md` 的 `codex 自驱工作流禁止条款（硬约束）`。

## 会话示例

**用户**：「加 UART DMA 接收 256 字节双缓冲。」

**codex 应有的反应**：

1. 读 `project.env.bat` 拿 `MCU_FAMILY=YTM32B1MD1` / `BOARD_NAME=Flexcan_Wakeup_Demo` / `JLINK_BIN=...` / `JLINK_DEVICE=...` 等。
2. 出方案：例如拆成"新建 `app/uart_dma.h` 接口" + "在 `app/uart_dma.c` 写实现" + "在 `app/CMakeLists.txt` 或 `app/app.icf` 加段"（最后这条**会触发禁动**——它会跳过最后一步或询问用户）。
3. 改 1 个文件，调 `build.bat build`。
4. 失败调 `fix_build.bat 5`，最多 5 轮，每轮 1 文件。
5. 成功调 `flash.bat --verify`。
6. 追加到 `.scripts\reports\daily\<今天>.md`：需求摘要、变更文件清单、build/flash 退出码、RTT 关键输出（如果有）。
7. 把报告发回给你。**不** commit / push。

## 故障排查

**codex 改了启动文件 / 链接脚本 / IAR 工程文件**

`git diff` 看一下哪些文件被改。把误改的 reset 回 `HEAD`（或者 `git checkout -- <file>`），然后检查 `.codex\AGENTS.md` 顶部是否漏了"不动的清单"段落。master prompt 里的硬约束原话是"不动 `startup_*.s/c`、`*.icf/*.sct`、`.ewp/.eww`"，复制时不要删。

**codex 一次改了多个文件**

让它把多余文件 `git restore` 掉，再次确认 `.codex\AGENTS.md` 顶部有"单 cycle 最多改 1 个源文件"这一句。

**烧录成功但 RTT Viewer 没输出**

99% 是项目里还是 `segger_rtt_stub`，没接 SEGGER 官方 RTT。codex 报告里会写"RTT 关键输出：未观察到（项目仍使用 stub）"。按 [烧录与 RTT 观察](11-flash.md) §"一次性配置 / 2. 决定是否走真实 RTT Viewer" 处理。

**烧录失败退出码非 0**

codex 应停手回报。手工 `flash_logs\flash_<ts>.log` 看 JLink 报错，常见原因：JLINK_DEVICE 与板子不匹配、JLINK_SPEED 4000 太高、SWD 接线松了。

**codex 报告里写"build 退出码 0"但你跑 `build.bat build` 失败**

codex 跑的是同一个 `build.bat`，通常这种"假成功"是因为它先调了别的命令盖了 `%ERRORLEVEL%`。让它贴出 `build_logs\build_<ts>.log` 末尾的 IAR 报告行核对。

**codex 直接 commit / push 了**

立刻在会话里说"停，不要 commit"。这是违反了 `AGENTS.md` 的硬约束。`git reset --soft HEAD~1` 退回，重新跑流程。如果 codex 多次违规则这次会话立刻作废、`AGENTS.md` 顶部 hard rule 强化。

## 安全原则

- codex **不** commit / push / `git add` / 创建 PR/MR，除非你本轮明确说"提交 / push / 落地 / 创建 MR"。
- codex **不**改启动文件、链接脚本、IAR 工程文件（`startup_*.s/c`、`*.icf/*.sct`、`.ewp/.eww`）。
- codex 跑完**必须**把摘要追加到 `.scripts\reports\daily\YYYY-MM-DD.md`，但**不动** commit——周报月报靠现有 `weekly_report.bat` / `monthly_report.bat` 链路自动合成。
- 自驱流程**不动** `06_Project_Examples/`：那是 `new_project.bat` 给人照抄 env 字段的本地模板，不是 codex 调研源。

## 依赖文件清单与移植

本手册只是入口；它依赖的几个核心工件在仓库里。

### 复制位置与目标

| 仓库内源文件 | 目标项目中的部署路径 |
|---|---|
| `05_Documentation\codex_prompt_library\codex_prompt_library.md` | **不部署到项目**；用户复制 §12 段到项目根 `.codex\AGENTS.md` 顶部 |
| `05_Documentation\operation_guides\12-self-driven-flow.md` | **不部署到项目**；用户本机查阅 |
| `02_Template_Management\new_project_bat\new_project.bat` | 已有，无需重复拷贝 |

### 一次性移植命令

本手册不需要复制到目标项目——它指导用户**在目标项目根手工建** `.codex\AGENTS.md`：

```powershell
ni -ItemType Directory -Force -Path .codex | Out-Null
ni -ItemType File -Force -Path .codex\AGENTS.md | Out-Null
Get-Content -Raw "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\05_Documentation\codex_prompt_library\codex_prompt_library.md" `
  | Select-String -Pattern '(?ms)^## 12\..*?(?=^## 13\.|\Z)' `
  | ForEach-Object { $_.Matches.Value } `
  | Out-File -FilePath .codex\AGENTS.md -Encoding ascii -NoNewline
```

如果你的 `codex_prompt_library.md` 还没有 §13，第二个正则的 `(?=^## 13\.|\Z)` 会一直匹配到 EOF，行为仍然正确。

### 移植后验证

```powershell
Test-Path .codex\AGENTS.md                           REM .codex\AGENTS.md 存在
(Get-Content .codex\AGENTS.md) -match '^## 12\.'   REM 含 §12 标题
(Get-Content .codex\AGENTS.md) -match '不 commit'   REM 硬约束 "不 commit" 在
codex exec --skip-git-repo-check -C . -s workspace-write "读 .codex\AGENTS.md 第 1 节，告诉我这个项目用什么工具链"  REM codex 真读到了
```

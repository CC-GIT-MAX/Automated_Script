# MCP tool 契约（`mcp-automation-stack`）

> MCP server 源码：`D:\working_file\WorkSpace\tools\myself_mcp\mcp-automation-stack\`
> （独立 git 仓库，与 `mcp-embedded-flash` 同级）。
>
> 三个 tool 都是**无状态**的：每次调用传 `project_root`，server 内部读
> `<project_root>\.scripts\project.env.bat` 拿配置，然后调 `.scripts\*.bat`。
> 没有第二个项目配置文件。

## 公共约定

- 返回一律是 `{"success": true/false, ...}`。
- 失败时 `success=false`，并带错误信封：
  `{"code": str, "category": "BAD_INPUT"|"RETRYABLE"|"DATA"|"INTERNAL", "message": str, "details": {...}}`。
- 工具名在宿主里显示为 `mcp__automation-stack__<tool>`，与 `mcp-embedded-flash` 的同名工具不冲突。

## build_project

编译工程。

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `project_root` | string | 必填 | 项目根目录（含 `.scripts\`） |
| `mode` | string | `build` | `build` / `clean` / `rebuild` / `make`（**不含 `flash`**） |
| `timeout_s` | int | 900 | 超时秒数 |

成功返回：`exit_code`、`mode`、`log_file`、`warnings`、`errors`、
`warn_baseline`、`error_baseline`、`gate_passed`、`gate_note`、`summary`。

`gate_passed` 是**三态**，不是布尔：

| 值 | 含义 | `warnings` / `errors` |
|---|---|---|
| `true` | 门禁执行了，且计数在基线内 | 实测值 |
| `false` | 门禁执行了，且计数超过基线 | 实测值 |
| `null` | **门禁没执行**（没重编任何文件，或 `clean` 模式） | `null` —— 未知，不是 0 |

**`null` 不等于"通过"。** `gate_note` 字段说明当前是哪种情况，例如
`"quality gate not evaluated: the build log has no IAR warning/error totals ..."`。
把 `null` 当成 `true` 会把"没判"误报成"判过了"。

`gate_passed=false` 表示质量门禁不通过（warning 超过基线或出现 error），
此时 `warnings` / `errors` 是实测值，`warn_baseline` / `error_baseline` 是配置里的基线，
`log_file` 里有 IAR 日志。

> 补充：`build.bat` 退出码 5 现在有两种含义 —— 门禁**不通过**，或门禁**无法验证**
> （日志缺汇总行、门禁 helper 缺失）。两者都按失败处理，`log_file` 里能分辨。

## flash_project_image

把当前镜像烧进芯片（可选读回校验）。

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `project_root` | string | 必填 | 项目根目录 |
| `verify` | bool | `true` | 等价 `--verify`：做读回比对 |
| `run` | bool | `true` | 等价 `--no-run` 的反面：烧完复位运行 |
| `timeout_s` | int | 300 | 超时秒数 |

成功返回：`exit_code`、`device`（实际用的芯片型号）、`verified`（是否执行并通过了读回校验）、
`log_file`、`summary`。

## capture_rtt_logs

录一段实板 RTT 输出到文件。

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `project_root` | string | 必填 | 项目根目录 |
| `duration_s` | int | 15 | 录制秒数 |
| `channel` | int | 0 | RTT 上行通道 |
| `out_file` | string | 空 | 输出文件（空则用默认 `logs\rtt_<ts>.log`） |
| `timeout_s` | int | `duration_s + 60` | 超时秒数 |

成功返回：`exit_code`、`out_file`、`bytes`、`channel`、`duration_s`、`tail_lines`
（文件末尾若干行，默认 20 条，便于 agent 判断板子跑到哪一步）。

## scaffold_project_docs

把一个**新工程**接进工作区的文档体系（对应工作区总纲 §10「新工程接入清单」）。

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `workspace_root` | string | 必填 | 工作区根（同时含 `Project\` 与 `shared\`） |
| `project_path` | string | 必填 | 新工程位置；相对路径按「相对 `<workspace>\Project\`」解释，也接受绝对路径 |
| `project_name` | string | 目录名 | 工程名 |
| `role` | string | 空 | 一句话定位，如「单模块试验工程」 |
| `chip` | string | 空 | 芯片型号，决定 `shared\chips\<芯片>\` 派生视图 |
| `summary` | string | 空 | 一句话说明 |
| `stage` | string | 空 | 当前阶段名（显示在 STATUS.md 顶部） |
| `dry_run` | bool | `false` | 只报告计划，不落盘。**默认全量执行** |
| `no_git_init` / `no_register_agents` / `no_aggregate` | bool | `false` | 分别跳过 git init / 路由表登记 / 刷新派生视图 |
| `force` | bool | `false` | 覆盖已存在的文档（默认跳过并报告） |

做了七件事：校验工作区根 → 建 `<工程根>\docs\` → 写五份文档骨架
（`INDEX` / `STATUS` / `DECISIONS` / `KNOWN_ISSUES` / `WRITEBACK_RULES`）→
往 `.gitignore` 补 `/AGENTS.md` 与 `/docs/UM-*.pdf` → `git init` →
在工作区 `AGENTS.md` 的工程路由表加一行 → 在工作区根跑聚合脚本刷新派生视图。

成功返回：`project_root`、`project_name`、`created_dirs`、`written_files`、
`skipped_files`、`gitignore_added`、`git_initialized`、`agents_registered`、
`aggregate_ran`、`warnings`、`next_steps`。

> 实现不在插件里，而在脚本仓
> `02_Template_Management\project_docs_scaffold\scaffold_project_docs.ps1`——
> 插件只是薄壳。脚本仓没 clone 到
> `<workspace>\scripts\Automated_Script_Summary` 时返回 `SCAFFOLD_SCRIPT_MISSING`。

## audit_project_docs

入库自查（工作区总纲 §9「快速自查」的可执行版本）。**只读，不改任何文件。**

| 参数 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `project_root` | string | 必填 | 要查的工程根（git 仓库根） |
| `workspace_root` | string | 必填 | 工作区根；用它定位脚本仓，并做聚合幂等检查 |
| `timeout_s` | int | 600 | 超时秒数 |

跑四条检查：入库文件的**本机绝对路径**、入库 md 的**工程外相对路径**
（已带归属说明的合法写法不算）、md 里的**相对链接死链**、**聚合脚本幂等**。

成功返回：`passed`（bool，全 0 才为 true）、`absolute_paths`、`external_paths`、
`dead_links`、`idempotent`、`warnings`、`summary`。

> `success=true` 表示**工具跑成功**；有没有问题看 `passed`。
> 跑成功但发现了问题，不会报成错误。

## 失败码速查

| code | 含义 | 下一步 |
|---|---|---|
| `CONFIG_NOT_FOUND` | 找不到 `<project_root>\.scripts\project.env.bat` | 确认项目根路径，或先跑 `new_project.bat` |
| `CONFIG_INVALID` | env 文件存在但解析不出关键项 | 检查 `project.env.bat` 格式 |
| `SCRIPT_MISSING` | 找不到 `.scripts\build.bat` 等入口脚本 | 该项目还没装脚本栈 |
| `BUILD_FAILED` | 编译失败（退出码 1） | 看 `log_file`，或改用 `fix_build.bat` |
| `BUILD_GATE_FAILED` | 质量门禁不通过（退出码 5） | 按 `log_file` 里的新增 warning/error 修源码 |
| `FLASH_FAILED` | 烧录失败（退出码 1） | 看 `log_file` |
| `VERIFY_FAILED` | 读回校验不通过（退出码 2） | 看 `log_file` |
| `RTT_NO_CONTROL_BLOCK` | 目标上没有 RTT 控制块（退出码 2） | 板子是否在跑 RTT 版本的固件 |
| `RTT_NO_DATA` | 连上了但录制窗口内无数据（退出码 3） | 目标这段时间没打印，或通道号不对 |
| `SCRIPT_TIMEOUT` | 脚本超时 | 加大 `timeout_s`；探针可能被别的客户端占着 |
| `SCAFFOLD_SCRIPT_MISSING` | 脚本仓没在 `<workspace>\scripts\Automated_Script_Summary` | clone 脚本仓，或用 `-ScriptRepoRoot` 指过去 |
| `SCAFFOLD_FAILED` | 接入脚本自己报错（工作区根不合法、路径越界等） | 看 `details.warnings` 与脚本输出 |

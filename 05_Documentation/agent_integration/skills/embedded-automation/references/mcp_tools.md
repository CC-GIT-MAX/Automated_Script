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

# AGENTS.md 的字段填写说明

> 项目根的 `AGENTS.md` 是**自动生成**的。生成器把三类信息合起来：
> 人工确认的部分（本文档讲的字段）、从 IAR 工程文件自动读的部分、从源码树自动读的部分。
>
> 人工只需要填 `.scripts\project.env.bat` 末尾的 `AGENTS_*` 字段。

## 一个硬约束：`project.env.bat` 必须是 ASCII（除非是 CRLF）

`.bat` 文件被 cmd 解析。**行尾是 LF 的 UTF-8 批处理文件，只要 `set` 的值里有中文，
cmd 就会解析错乱** —— 表现是脚本莫名其妙地执行 env 文件里的注释片段，报
`'xxx' is not recognized as an internal or external command`。

所以：

- **`.env` 文件里的值请用英文或拼音**，选项见下表；
- 如果一定要写中文，**文件必须是 CRLF 行尾**。`.scripts\generate_agents.ps1` 会自动把
  LF 的 env 文件转成 CRLF 并打印 `[WARN]`，但**在那之前跑 `build.bat` 可能已经炸了**；
- `REM` 注释里的中文相对安全，但**不要依赖它** —— 整个文件保持 ASCII 最稳。

## 各字段填什么

### `AGENTS_IMPORTS` —— 要内联进 AGENTS.md 的文档

分号分隔的**绝对路径**。生成时把这些文档的正文原样插到 AGENTS.md 末尾，
标题层级自动下移一级。

可选项：

| 选项 | 用途 |
|---|---|
| `C:\Users\25237\.codex\AGENTS.md` | 全局规约，对所有项目生效 |
| `<团队目录>\代码规范.md` | 团队编码规范 |
| `<团队目录>\硬件接口说明.md` | 硬件接口约定 |
| `<团队目录>\项目架构.md` | 架构说明 |

文件读不到会跳过并打印 `[WARN]`，不会中断生成。

### `AGENTS_PROJECT_TYPE` —— 一句话项目描述

可选项：

| 选项 | 英文写法（推荐直接用这个） |
|---|---|
| 车载 BCM 控制器 | `vehicle BCM controller` |
| 车身控制器 | `body controller` |
| 电机控制器 | `motor controller` |
| 仪表板 | `instrument cluster` |
| 传感器节点 | `sensor node` |
| 通信网关 | `communication gateway` |
| 充电桩 | `EV charger` |

自由填写更好，建议带上版本或阶段：`vehicle BCM controller, production gen 3`。

### `AGENTS_CODE_STANDARD` —— 新代码必须遵守的规范

可选项：

| 选项 | 说明 |
|---|---|
| **`c-coding-style`** | **仓库默认，推荐。** 技能里是 25 条硬规则：命名、布局、控制流、宏、内存安全、并发、Doxygen 注释。违反是 bug，不是风格偏好。已预填 |
| `MISRA-C 2012 + C99` | 团队按 MISRA 走时选这个 |
| `MISRA-C 2012` | 只强调 MISRA |
| `AUTOSAR C` | 按 AUTOSAR 规范 |
| `company internal standard` | 公司内标 |
| `no enforced standard` | 不强制 |

选 `c-coding-style` 时，生成的 AGENTS.md 里会带上"新写代码的硬约束"一节，
写明技能路径（自动在本机查找 `~/.codex/skills/` 和 `~/.agents/skills/`）。

### `AGENTS_EXTRA_SYMBOLS` —— 额外的 Defined Symbols

追加在自动读出的宏之后。可选项：`CPU_YTM32B1MD1`、`USE_HAL_DRIVER`、
`__FPU_PRESENT=1`、`NDEBUG`、自定义宏。

**一般留空** —— 只有 `.ewp` 里没有、但代码确实需要的宏才写。

### `AGENTS_EXTRA_INCLUDES` —— 额外的包含路径

追加在自动读出的路径之后。可选项：

```
$PROJ_DIR$/../Inc
$PROJ_DIR$/../Common/inc
$PROJ_DIR$/../Mcal/Platform/inc
<绝对路径>
```

**一般留空** —— `.ewp` 里通常已经列全了。

### `AGENTS_REVIEW_AREAS` —— 必须 senior review 的模块

可选项（多项用 `;` 或换行分隔）：

| 选项 | 英文写法 |
|---|---|
| 启动文件 | `startup files` |
| 中断向量表 | `interrupt vector table` |
| 链接脚本（`*.icf` / `*.sct`） | `linker scripts (*.icf,*.sct)` |
| `.ewp` 工程文件 | `.ewp project files` |
| Mcal 驱动层 | `Mcal driver layer` |
| SafLib 安全库 | `SafLib safety library` |
| CAN 与诊断协议栈 | `CAN and diagnostics stack` |
| Flash 与 EEPROM 写入 | `Flash and EEPROM writes` |

留空用模板里的默认清单（启动文件 / 中断向量表 / 链接脚本 / `.ewp`）。

### `AGENTS_NOTES` —— 自由备注

追加到生成结果第 9 节。可选项：产线调试注意事项、已知的历史坑、团队特殊约定、
需要交代的项目背景。

## 填完之后

```powershell
.\.scripts\generate_agents.bat             # 只按配置重新生成
.\.scripts\generate_agents.bat --agent     # 生成 + 让 Codex 用 codebase-onboarding 补齐代码分析段
```

重跑不会冲掉模型已经写好的段落（生成器会保留没有占位标记的 `FILL:MODEL` 段）。

## 配套文档

- [新项目快速指引](../operation_guides/00-quick-start.md)
- [项目参数配置](../operation_guides/02-project-config.md)
- `02_Template_Management/generate_agents_bat/AGENTS.md` —— 生成器手册

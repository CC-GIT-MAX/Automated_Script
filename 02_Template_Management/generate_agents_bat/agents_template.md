# AGENTS.md — {{PROJECT_NAME}} Codex 协作规则

<!-- AGENTS-GENERATED-BY: generate_agents.ps1 -->

> 本文件由 `.scripts\generate_agents.ps1` 自动生成，**不要手工编辑**。
> 生成规则：
> - 需要人工确认的内容 → 改 `.scripts\project.env.bat` 里的 `AGENTS_*` 字段，再重跑生成；
> - 需要从代码里分析出来的内容 → 跑 `.scripts\generate_agents.bat --codex`，让 Codex 用
>   `codebase-onboarding` 技能补齐标注了 `<!-- FILL:MODEL -->` 的段落；
> - 其它项目文档 → 在 `project.env.bat` 的 `AGENTS_IMPORTS` 里列出绝对路径，生成时会被内联进来。

---

## 1. 项目背景

| 项 | 值 |
|---|---|
| 项目类型 | {{PROJECT_TYPE}} |
| 项目代号 | {{PROJECT_NAME}} |
| 板级 / 产品线 | {{BOARD_NAME}} |
| MCU 平台 | {{MCU_FAMILY}} |
| 编译器 | IAR Embedded Workbench for ARM {{IAR_VERSION}} |
| 构建工具 | `.scripts\build.bat`（包装 `iarbuild`，日志写到 `{{LOG_DIR}}\`） |
| 代码标准 | {{CODE_STANDARD}} |
| 烧录工具 | J-Link（`{{JLINK_DEVICE}}`，{{JLINK_IF}} @ {{JLINK_SPEED}} kHz） |
| IAR Build Configuration | {{IAR_CONFIG}} |
| IAR 工程文件 | `{{IAR_PROJECT_PATH}}` |

## 2. 目录结构

{{DIR_TABLE}}

### IAR 工程分组

{{GROUP_TABLE}}

### 入口点

{{ENTRY_POINTS}}

## 3. 编译器约束

以下内容直接从 IAR 工程文件（`{{EWP_FILE}}`）读出，**不要凭记忆改**，改了也不会生效。

### 必须定义的宏（Defined Symbols）

```
{{DEFINED_SYMBOLS}}
```

### 包含路径（Include Paths）

```
{{INCLUDE_PATHS}}
```

### 链接脚本

```
{{LINKER_SCRIPT}}
```

### 常见 warning 处理

| Warning | 处理方式 |
|---|---|
| `Pe177` | 修未使用变量，**不要**用 pragma 屏蔽 |
| `Pe167` | 补声明或补头文件 |
| `Pe546` | 确认结构体是否真的需要 packed |
| `Pe144` | 指针比较时显式写类型 |

## 4. 调试输出

{{RTT_SECTION}}

## 5. 模块归属与红线

{{REVIEW_AREAS}}

## 6. 代码风格

### 新写代码的硬约束

{{CODE_STYLE_RULES}}

### 现有代码的实际写法

<!-- FILL:MODEL: 代码风格 -->
<!-- FILL:PLACEHOLDER -->
> **这一节需要 Codex 分析代码后填写。** 运行
> `.scripts\generate_agents.bat --codex`（或把
> `05_Documentation\codex_prompt_library\agents_fill_prompt.md` 交给 Codex），
> 它会用 `codebase-onboarding` 技能读实际代码，替换掉本段。
>
> 至少覆盖：命名风格、缩进/括号风格、注释语言、单位测试放哪、错误处理惯例。
<!-- /FILL:PLACEHOLDER -->

## 7. 架构与数据流

<!-- FILL:MODEL: 架构与数据流 -->
<!-- FILL:PLACEHOLDER -->
> **这一节需要 Codex 分析代码后填写。** 同上，用 `codebase-onboarding` 生成。
>
> 至少覆盖：分层结构、模块之间怎么互相调用、一条典型业务数据从入口到出口经过哪些文件。
<!-- /FILL:PLACEHOLDER -->

## 8. 测试与验证

<!-- FILL:MODEL: 测试与验证 -->
<!-- FILL:PLACEHOLDER -->
> **这一节需要 Codex 分析代码后填写。** 同上。
>
> 至少覆盖：有哪些测试工程/自检用例、怎么跑、需要什么硬件。
<!-- /FILL:PLACEHOLDER -->

## 9. 备注

{{NOTES}}

{{IMPORT_BLOCKS}}

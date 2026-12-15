# AGENTS.md — {{PROJECT_NAME}} Agent 协作规则

<!-- AGENTS-GENERATED-BY: generate_agents.ps1 -->

> 本文件由 `.scripts\generate_agents.ps1` 自动生成，**不要手工编辑**。
> 生成规则：
> - 需要人工确认的内容 → 改 `.scripts\project.env.bat` 里的 `AGENTS_*` 字段，再重跑生成；
> - 需要从代码里分析出来的内容 → 跑 `.scripts\generate_agents.bat --agent`，让当前 agent 用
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
> **这一节需要 agent 分析代码后填写。** 运行
> `.scripts\generate_agents.bat --agent`（或把
> `05_Documentation\codex_prompt_library\agents_fill_prompt.md` 交给当前 agent），
> 它会用 `codebase-onboarding` 技能读实际代码，替换掉本段。
>
> 至少覆盖：命名风格、缩进/括号风格、注释语言、单位测试放哪、错误处理惯例。
<!-- /FILL:PLACEHOLDER -->

## 7. 架构与数据流

<!-- FILL:MODEL: 架构与数据流 -->
<!-- FILL:PLACEHOLDER -->
> **这一节需要 agent 分析代码后填写。** 同上，用 `codebase-onboarding` 生成。
>
> 至少覆盖：分层结构、模块之间怎么互相调用、一条典型业务数据从入口到出口经过哪些文件。
<!-- /FILL:PLACEHOLDER -->

## 8. 测试与验证

<!-- FILL:MODEL: 测试与验证 -->
<!-- FILL:PLACEHOLDER -->
> **这一节需要 agent 分析代码后填写。** 同上。
>
> 至少覆盖：有哪些测试工程/自检用例、怎么跑、需要什么硬件。
<!-- /FILL:PLACEHOLDER -->

## 9. 备注

{{NOTES}}

## 10. 验证与排查规程（模板固定，勿手改）

> 这一节随模板分发，来自 2026-12-15 的实战复盘；每个工程开箱即用。
>
> **前提**：本节命令假定项目已部署对应脚本（`rtt_logger.bat` 来自 profile `rtt-logger` / `iar-jlink`，
> `jlink_inject.ps1` 来自 profile `jlink-inject`）。**先 `dir .scripts` 确认**；缺哪个，
> 按 §11.1 去脚本库移植补齐，不要临时手写替代品。

### 10.1 验证分两档

- **短跑（≤30 s）**：`rtt_logger.bat --duration 30`，只看**行为行**（回调/计数、心跳、复位日志）。
  用来判断"改动生效了没有"，**不判 PASS/FAIL**。
- **长跑**：只有必须看**结论行**（`T,...`）时才跑；例：CAN C1 是 30000 帧 × 10 ms = 300 s。
- 长跑前先把注入 / 恢复动作排好（见 10.3），争取一次到位。

### 10.2 上板前先过判据边界（四问）

1. 这个量是**瞬时量**吗？收口 / 采样那一刻会不会被别的路径改写？
2. 有没有**极性反相 / 回读不可得**？
3. 采样**相位 / 栅格**会不会和被测周期锁死？
4. 怎么**证伪**：什么条件下这条判据会假 PASS / 假 FAIL？

### 10.3 运行时故障注入

- 用 `.scripts\jlink_inject.ps1`（参数化，来自 profile `jlink-inject`），不要每轮手写 `.jlink` 文件。
- J-Link 睡眠期间探针被占，不能同时跑 `rtt_logger`，只能串行。
- 注入 / 恢复的位操作放参数里（地址、值），别写死在脚本里。

### 10.4 其它流程

- 改代码**攒一批**再 `build + flash + rtt`；`build.bat` 门禁交付前跑一次即可。
- 勘察阶段把关键事实写进 `docs\NOTES.md`（`文件:行号 → 结论`），压缩 / 换会话后不重读。
- `--duration` ≥ 60 s 的抓取一律**后台**跑，等待期间写文档 / 审代码。
- 判据模板：`docs\PRECHECK_CHECKLIST.md`；读码笔记模板：`docs\NOTES.md`。

## 11. 自动化脚本与脚本库使用规则（模板固定，勿手改）

> 这一节随模板分发，每个工程开箱即用：让 agent 知道**该调哪个脚本**、**缺脚本时去哪里找**、**规则听谁的**。

### 11.1 选脚本的顺序

1. **本项目已有的入口优先** —— 先看 `.scripts\` 里实际有什么（`dir .scripts`），再看它从哪来：
   - 按 profile 部署的新项目：`.scripts\scripts.manifest` 记录了选中的 profile 与展开后的脚本清单（含依赖闭包），以它为准；
   - 接入较早、走 legacy 清单的项目：没有该文件，实际文件列表以 `.scripts\` 目录为准，同步仍由 `.scripts\update.bat --apply` 完成。
   参数、退出码、成功判据查 agent skill `embedded-automation` 的 `references/script_catalog.md`。
2. **需要新能力时先检索脚本库**，再决定移植还是新建：

   ```bat
   REM 脚本仓根：环境变量 SCRIPT_REPO_ROOT 优先，未设置时用本机默认路径
   powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_REPO_ROOT%\02_Template_Management\script_manifest_tools\manifest_tools.ps1" -Action Catalog -RepoRoot "%SCRIPT_REPO_ROOT%"
   ```

   机器可读清单 `<脚本仓根>\script_manifest.json`，人类可读目录 `<脚本仓根>\SCRIPT_LIBRARY.md`（含入库准入条件）。
   **本机脚本仓的实际路径**见 agent skill `embedded-automation` 的 `references\dependencies.md` §1b，或工作区根 `AGENTS.md` 的路由表。
3. **有匹配就移植，不重写** —— 新项目 `new_project.bat --profile <name[,name...]>`（自动带 `requires` 依赖闭包）；已有项目 `.scripts\update.bat --apply`。
4. **没有匹配才新建** —— 通用、可复用的脚本必须按 `SCRIPT_LIBRARY.md` §2 上收进脚本库（per-script `AGENTS.md` + manifest 注册 + 目录登记 + 最小验证），项目专用的留在项目里并标明不可复用。

### 11.2 规则从哪来（冲突时按此优先级）

1. 本文件（项目根 `AGENTS.md`，生成后不要手改；改配置请改 `.scripts\project.env.bat` 后重跑 `.scripts\generate_agents.bat` —— 该脚本来自 profile `generate-agents`，没部署时用模板仓的 `new_project.bat --profile generate-agents` 补齐）。
2. `.scripts\agents.imports.txt` 内联的团队共享文档（随仓入库，团队一致）。
3. 用户级 / 工作区级 `AGENTS.md`（本机全局约定）。
4. agent skill `embedded-automation`（参数、退出码语义与脚本库检索流程）。

### 11.3 硬约束

- **不要手改 `.scripts\` 下的脚本** —— 那是脚本仓的副本，`update.bat` 会覆盖；要改改脚本仓再同步。
- **不要在项目里写死本机绝对路径** —— 走 `.scripts\project.env.bat` 的配置槽位（该文件已 gitignore）。
- **不要擅自 commit / push** —— 变更留在 working tree，由人审阅。

{{IMPORT_BLOCKS}}

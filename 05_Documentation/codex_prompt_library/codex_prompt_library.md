# 嵌入式工程师 Codex 提示词库

> 直接复制使用，按 [填空] 替换为你项目里的实际值。
> 配合 AGENTS.md 一起使用效果最佳。

---

## 目录

1. [编译错误修复](#1-编译错误修复)
2. [调试日志分析](#2-调试日志分析)
3. [代码审查](#3-代码审查)
4. [单元测试生成](#4-单元测试生成)
5. [飞书周报自动生成](#5-飞书周报自动生成)
6. [Git commit message 生成](#6-git-commit-message-生成)
7. [驱动代码模板](#7-驱动代码模板)
8. [Bug 定位六问法](#8-bug-定位六问法)
9. [Codex 安全使用红线](#9-codex-安全使用红线)

---

## 1. 编译错误修复

### 1.1 单文件编译错误

```
当前文件 [文件路径] 在 IAR XX.X 编译时出现以下错误：

[粘贴 build.err 中的错误信息]

请：
1. 定位错误行号
2. 给出修改后的完整代码段
3. 说明修改原因

约束：
- 不要修改函数签名（除非错误是签名本身）
- 不要触碰 [填写不能改的目录]
- 修改后用 git diff 给我看
```

### 1.2 批量编译错误（推荐配合 build.sh）

```
运行 scripts/build.sh，把编译错误修到通过为止。

约束：
- 单次只改 1 个文件，避免连锁错误
- 改一个文件后必须重跑编译验证
- 累计超过 5 次重试仍失败 → 停下来汇报，不要继续乱改
- 不要修改 BSP/ 下的启动文件 startup_*.s
- 不要修改链接脚本 *.icf
- 给我最终的 git diff 汇总
```

### 1.3 链接错误专项

```
IAR 链接报以下错误：
[粘贴错误]

可能原因：
- 重复定义
- 栈/堆空间不足
- 段未正确放置
- 中断函数未声明

请先 grep 排查重复符号，告诉我哪些是同一函数在多个文件定义。

### 1.4 烧录错误修复（含 RTT 校验）

```
运行以下命令把镜像烧到芯片，并在 RTT Viewer 观察运行日志：

```powershell
cd "$PROJECT_ROOT"
.\.scripts\build.bat build
.\.scripts\build.bat flash --verify        # 等价于 build 成功 + flash + verify
```

如果烧录失败或者 RTT 输出和预期不符，Codex 需要在两个文件之间反复比对：

```
1. 读 $LOG_DIR/build_<ts>.log 和 flash_logs/flash_<ts>.log，挑出第一个非 0 退出的步骤
2. 如果是 JLink 报错，重点核对 JLINK_DEVICE / JLINK_IF / JLINK_SPEED 是否与板子匹配
3. 如果是 RTT 没输出，先确认项目代码用了 app_rtt_log.h 里的 RTT_LOG_* 宏且 RTT_LOG_ENABLE=1，
   再确认 SEGGER_RTT 协议栈不是 stub（占位 stub 不会和 RTT Viewer 通信）
4. 修改源码时只能动 *.c / *.h（启动文件、链接脚本、IAR 工程文件禁止动），
   一次最多改 1 个文件，烧完一次就再观察 RTT 输出

约束：
- 不修改 project.env.bat 里 JLINK_DEVICE / JLINK_BIN 的现有值（必须核对，否则可能烧错芯片）
- 不要替我升级 JLink 驱动
- 不要把 RTT Viewer / JLink Commander 脚本加进代码库
```

```

---

## 2. 调试日志分析

### 2.1 串口日志分析模板

```
这是 [项目名] 在 [测试环境/客户机] 的运行日志。

【基本信息】
- MCU：[型号] @ [频率]MHz
- 固件版本：[git commit hash]
- 编译时间：[build.log 中的时间]

【日志类型】从下面选一个：
    - UART 串口（115200/8N1，TX pin = <脚位>）
    - J-Link RTT Viewer（设备通过 JLink.exe 连接，buffer 上行通道号 = 0）
    - 半主机 / OpenOCD semihosting（IDE 下断点观察）
    - 当前仓库项目用 SEGGER_RTT stub 写日志时，RTT Viewer **看不到**，要先把 rtt/segger_rtt_stub.{h,c} 换成 SEGGER 官方实现才能用 J-Link RTT Viewer 选项

【预期行为】
[描述正常应该发生什么]

【实际表现】
[描述实际看到什么]

【附件】日志文件：logs/run_20250713_1430.log

请：
1. 按时间线梳理关键事件
2. 定位第一个异常点
3. 给出最可能的 3 个根因，按可能性排序
4. 对每个根因给出验证方法和修改建议
```

### 2.2 死机 / HardFault 分析

```
MCU 死机，HardFault 寄存器如下：
- HFSR = 0x[填值]
- CFSR = 0x[填值]
- DFSR = 0x[填值]
- BFAR = 0x[填值]
- PC = 0x[填值]
- LR = 0x[填值]

最近一次打印（死机前）：
[粘贴串口输出]

结合 .map 文件分析，PC 落在哪个函数？调用栈可能是什么样？
```

### 2.3 通讯异常分析（UART/SPI/I2C）

```
UART 通讯异常：
- 波特率配置：MCU 115200，外部设备 115200
- 期望接收：[十六进制数据]
- 实际接收：[十六进制数据]
- 波形：[描述逻辑分析仪看到的波形]

可能原因分析：
- 波特率偏差（晶振误差）
- 帧格式不匹配（数据位/停止位/校验）
- 时序问题
- 电平不匹配

请先检查我的时钟配置 [粘贴 SystemClock_Config() 相关代码]
```

---

## 3. 代码审查

### 3.1 提交前预审

```
按 AGENTS.md 规范审查当前 git diff：

git diff main..HEAD --stat
git diff main..HEAD

重点检查：
1. 命名是否符合规范（小驼峰函数、全大写宏）
2. 是否有未使用变量/函数（IAR Pe177 warning）
3. 错误处理完整性（返回值检查、NULL 指针、数组越界）
4. FreeRTOS 多任务安全（共享资源、临界区）
5. 魔数（时钟分频、延时参数、DAC 参考电压等）
6. 中断函数（不能调用阻塞 API、不能 printf 浮点）
7. 内存使用（栈深度、堆分配）
8. 可重入性

输出格式：按文件分组，每个问题标 [严重/警告/建议]
```

### 3.2 重点模块审查（驱动层）

```
仔细审查 DRV/[模块名]/ 下的所有改动。

检查项：
- 寄存器配置是否与 Reference Manual 章节 [X.Y] 一致
- 中断处理是否清除了所有 pending 位
- DMA 配置：源地址/目标地址/传输长度/模式
- 错误回调是否完整
- 是否有阻塞调用

输出：逐函数分析，每个函数给 1-5 分可信度。
```

### 3.3 性能 / 时序审查

```
审查 [文件路径] 的执行时序：

MCU 频率 [X] MHz，FreeRTOS tick 1ms。

分析：
1. 这个函数最坏情况耗时多少？
2. 是否在中断里调用了它？
3. 是否会被高优先级任务抢占导致超时？
4. 有没有可能进入死循环？

给出优化建议（如果需要）。
```

---

## 4. 单元测试生成

### 4.1 驱动层单元测试（基于 Unity / CMock）

```
为 [文件路径] 编写 Unity + CMock 单元测试。

测试覆盖：
- 正常路径（happy path）
- 边界条件（空指针、零长度、最大长度）
- 错误处理（参数错误、超时、硬件 NAK）
- 资源泄漏（malloc/free 配对）

约束：
- 不依赖硬件（用 mock 替换寄存器读写）
- 不调用 HAL_Delay()，用 mock 时间
- 输出测试用例名称用 test_模块_功能_场景()
```

### 4.2 状态机测试

```
[文件路径] 实现了一个状态机，状态转移图：
[粘贴状态转移图或描述]

请生成测试用例：
- 每个状态的进入条件
- 每个转移的触发事件
- 每个非法转移应该被拒绝
- 状态机卡死（没有出口）的检测
```

---

## 5. 飞书周报自动生成

### 5.1 个人周报（推荐脚本化）

把这段保存为 `scripts/weekly.sh`：

```bash
#!/bin/bash
# 提取本周 git 提交和 PR
git log --since="7 days ago" --author="$(git config user.name)" \
  --pretty=format:"%h %s" > /tmp/my_commits.txt
git log --since="7 days ago" --merges --pretty=format:"%h %s" > /tmp/my_merges.txt

# 调用 Codex 生成周报
codex exec "根据以下 git 提交记录，生成飞书周报。

【本周提交】
$(cat /tmp/my_commits.txt)

【合并记录】
$(cat /tmp/my_merges.txt)

周报格式：
## 本周完成
- [列出已完成项]

## 进行中
- [列出未关闭项]

## 下周计划
- [根据代码 TODO 推测]

## 风险/问题
- [无则写'无']

字数 300 字以内。" > weekly_report.md
```

### 5.2 团队周报汇总

```
把以下个人周报合并成团队周报，按模块分组：

[粘贴多个组员的周报]

输出格式：
## 整体进度
## 各模块进展
  - 模块A：进度 X%，风险 Y
  - 模块B：...
## 下周里程碑
## 资源需求/风险
```

---

## 6. Git commit message 生成

### 6.1 Conventional Commits 风格

```
根据以下 git diff 生成 commit message：

git diff --staged

要求：
- 标题 ≤ 50 字符
- 格式：type(scope): subject
- type 范围：feat / fix / refactor / docs / test / chore
- scope 是模块名（如 uart、spi、power）
- 正文说明 what 和 why，不要写 how
- 关联 issue 编号（如果有）
```

### 6.2 中文 commit（团队习惯）

```
根据 git diff 生成中文 commit 信息：

格式：
[类型] 模块名：简要描述

详细说明（可选）

类型：新增 / 修复 / 优化 / 重构 / 文档 / 测试
```

---

## 7. 驱动代码模板

### 7.1 UART 驱动初始化

```
按 AGENTS.md 规范，实现 UART 驱动初始化函数。

参数：
- UART 实例：[USART1]
- 波特率：[115200]
- 数据位：[8]
- 停止位：[1]
- 校验：[None]
- 流控：[None]
- 引脚：[PA9/PA10]

要求：
- 错误返回 -1，成功返回 0
- 参数检查
- 与 FreeRTOS 兼容（不阻塞）
- Doxygen 注释
```

### 7.2 FreeRTOS 任务封装

```
实现一个 FreeRTOS 任务，封装以下功能：
[描述功能]

要求：
- 栈大小 [X] words
- 优先级 [N]
- 用静态分配（避免 heap fragmentation）
- 优雅退出（响应停止信号）
- 栈溢出监测（configCHECK_FOR_STACK_OVERFLOW = 2）
```

### 7.3 中断回调

```
为 [外设] 写一个中断回调函数：

- 尽量短（us 级）
- 不调用任何阻塞 API
- 不做 printf
- 用 FromISR 后缀的 API
- 用 taskNOTIFY 给任务发消息，不用队列（更快）
```

---

## 8. Bug 定位六问法

当一个 bug 反复出现或难以复现时：

```
用六问法帮我定位这个 bug：

现象：[描述]

1. 第一次出现是什么时候？什么 commit 之后？
2. 触发条件是什么？100% 复现还是偶发？
3. 哪些环境变了（电源、温度、外设型号、固件版本）？
4. 去掉什么条件后 bug 消失？
5. 加什么最小条件后 bug 必现？
6. 同样的代码在哪个模块工作正常、哪个模块不正常？

请基于我的回答给出 3 个最可能的根因和验证方法。
```

---

## 9. Codex 安全使用红线

### ✅ 可以让 Codex 做

- 改应用层业务逻辑
- 写驱动代码框架
- 生成单元测试
- 修编译错误（除启动文件外）
- 审查代码（预审）
- 生成文档 / 周报
- 分析日志 / 波形

### ⚠️ 必须二审

- 改 BSP 下的驱动实现
- 改 FreeRTOS 配置（config 文件）
- 改链接脚本（*.icf / *.sct）
- 改内存映射
- 优化性能关键代码

### 🚫 禁止让 Codex 直接动

- 启动文件 `startup_*.s`
- 中断向量表
- 时钟初始化（PLL）
- 看门狗 / 复位相关
- Bootloader 烧录流程
- 量产烧录参数
- 客户密钥 / 证书

---

## 10. 高频组合工作流

### 10.1 编译-修复循环

```bash
#!/bin/bash
# fix_build.sh — 编译错误自动修复循环
MAX_RETRY=5
for i in $(seq 1 $MAX_RETRY); do
  echo "=== 尝试 $i/$MAX_RETRY ==="
  ./scripts/build.sh 2>&1 | tee build.err
  if [ $? -eq 0 ]; then
    echo "✅ 编译通过"
    exit 0
  fi
  # 把错误喂给 Codex
  codex "看 build.err，按 AGENTS.md 规范修复，单次只改 1 个文件"
  if [ $? -ne 0 ]; then
    echo "❌ Codex 修复失败，需要人工介入"
    exit 1
  fi
done
echo "❌ 达到最大重试次数"
exit 1
```

### 10.2 PR 预审流水线

```bash
#!/bin/bash
# pre_commit_check.sh
echo "=== Codex 代码审查 ==="
codex "按 AGENTS.md 规范审查 \`git diff main..HEAD\`"

echo "=== 编译验证 ==="
./scripts/build.sh

echo "=== 单元测试 ==="
./scripts/run_unity.sh
```

### 10.3 调试日志一键分析

```bash
#!/bin/bash
# analyze_log.sh
codex "分析 logs/$1.log，参考 docs/system_overview.md，
输出：异常点时间线、可能根因、建议下一步"
```

---

## 11. 提示词调优技巧

1. **具体 > 抽象**：写"修 UART 接收中断里 buffer 溢出"而不是"修 bug"
2. **给上下文**：粘贴相关文件路径、相关 commit、相关 issue
3. **约束要硬**："不要改 startup_*.s" 比 "小心点" 有效
4. **要求输出格式**：要 diff、要列表、要 markdown 表格
5. **分步走**：复杂任务拆成多轮 prompt，每轮只问一件事
6. **要求自验证**："修改后运行 X 验证" 而不是 "修改正确即可"

---

**最后更新**：(填写日期)
**配合文件**：`AGENTS.md`

## 12. 端到端自驱工作流

用户说一句需求（"完成我的代码开发需求后编译收录验证"），你**自主调度**本仓库的工具栈完成以下 5 步。任何一步失败立刻停止并回报，不要硬撑。

### 12.1 五步 SOP

**第 1 步 — 理解需求**

- 读 `<PROJECT_ROOT>\.scripts\project.env.bat` 拿 `MCU_FAMILY` / `BOARD_NAME` / `IAR_BIN` / `JLINK_BIN` / `JLINK_DEVICE` 等关键字段。
- 把用户的需求拆成 3-7 个**子任务**；每个子任务写明"涉及哪些文件、改动大致是什么"。
- 如果用户没说要"提交 / push / 落地 / 创建 MR"——把它当没说，**不要主动** commit 或 push。

**第 2 步 — 出方案**

- 用一段话告诉用户你打算改哪些文件、为什么这么改。
- 明确"不会动"的清单：启动文件 `startup_*.s/c`、链接脚本 `*.icf/*.sct`、IAR 工程文件 `.ewp/.eww`。
- 明确预期 build / flash 退出码：都应该是 0。
- build 退出码 **5** 表示"编译过了，但新增了 warning 或有 error" —— 同样要修，不能当成通过。

**第 3 步 — 修改代码**

- **单 cycle 最多改 1 个源文件**。这个循环跑得再多次也是 1 文件/次。
- 不准 commit / push / `git add` / 创建 PR/MR。
- 改完不要立刻 build——等第 4 步一起跑。

**第 4 步 — 跑 build / fix / flash**

```powershell
cd "$PROJECT_ROOT"
.\.scripts\build.bat build            # 退出码必须 0；日志在 build_logs\build_*.log
if ($LASTEXITCODE -ne 0) {
    .\.scripts\fix_build.bat 5        # 最多 5 轮 codex 自修；改 1 文件/轮
    .\.scripts\build.bat build        # 再确认一次
}
if ($LASTEXITCODE -eq 0) {
    .\.scripts\flash.bat --verify     # 烧录 + verify；退出码 0 = 成功
}
```

- build 失败且 fix_build 仍失败 → 停手，把最新 build log 的关键错误段贴回会话，让用户决定。
- flash 失败 → 同样停手，不要试图重烧。
- RTT Viewer（**项目代码侧**已经把 `rtt\segger_rtt_stub.{h,c}` 替换成 SEGGER 官方 RTT）会在你跑 `flash.bat --verify` 之后看到 chip 启动日志。RTT_LOG_* 调用要在 `RTT_LOG_ENABLE=1` 时才编译进二进制。

**第 5 步 — 报告**

- 追加到 `<PROJECT_ROOT>\.scripts\reports\daily\<YYYY-MM-DD>.md`（用 `daily_report.bat --append "..."`）：
  - 需求摘要（一句话）
  - 变更文件清单（每个文件做了什么）
  - build / flash 退出码
  - RTT 关键输出摘抄（1-3 行用户最关心的日志）
- 报告**不** commit。`weekly_report.bat` / `monthly_report.bat` 会在周五 / 月底自动合成周月报。

### 12.2 硬约束（与根 `AGENTS.md` 一致）

- 不动 `startup_*.s/c`、`*.icf/*.sct`、`.ewp/.eww`。
- 单 cycle 最多改 1 个源文件。
- 不 commit / push / `git add` / 创建 PR/MR，除非用户本轮明确说"提交 / push / 落地 / 创建 MR"。
- 不假装跑通了：build 退出码非 0、flash 退出码非 0、或者 RTT 没有任何输出，必须在报告里写明，不要掩盖。

### 12.3 这个 prompt 怎么用

把上面的 "12.1 五步 SOP" + "12.2 硬约束" 整段复制到：

- 项目根 `<PROJECT_ROOT>\.codex\AGENTS.md` 顶部（推荐，长期生效），**或**
- `codex exec` 的提示词顶部（临时一次性）

复制时**不要**改 SOP 五步的顺序、不要删硬约束。可以改提示词用词让会话更顺，但 5 步必须齐全。


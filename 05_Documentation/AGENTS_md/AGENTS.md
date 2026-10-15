# AGENTS.md — 嵌入式项目 Codex 协作规则

> 本文件由 Codex CLI / Codex Desktop 在本项目里工作时自动加载，所有组员必须遵守。

---

## 1. 项目背景

- **项目类型**: [FILL: 例如 车载 BCM 控制器，量产第 3 代]
- **MCU 平台**: [FILL: 例如 STM32F407 / NXP RT1064 / YTM32B1MD1]
- **编译器**: IAR Embedded Workbench for ARM
- **构建工具**: `.scripts/build.bat`（包装 `iarbuild`，日志写到 `build_logs/`）
- **代码标准**: [FILL: 例如 C99 / MISRA-C 2012]
- **烧录工具**: [FILL: J-Link / I-Jet / OpenOCD]
- **IAR Build Configuration**: [FILL: 例如 FLASH / Debug / Release]

## 2. 目录结构

```
project_root/
|-- APP/ 或 app/            # 应用层
|-- BSP/ 或 board/          # 板级支持包
|-- DRV/ 或 platform/       # 驱动
|-- MIDDLEWARE/             # 第三方 / 厂商中间件
|-- INC/ 或 include/        # 公共头文件
|-- EWARM/ 或 iar/          # IAR 工程文件 (*.ewp, *.eww)
|-- .scripts/               # 构建、烧录、测试脚本
|-- build_logs/             # 编译日志（gitignore）
`-- docs/                   # 设计文档
```

**模块归属规则：**

- 改 `BSP/` 或 `board/` 下的代码 —— **必须**先跑 `.scripts/build.bat` + 硬件冒烟测试
- 改启动文件 / 中断向量表 / 链接脚本 —— **必须**有 senior 工程师 review

## 3. 代码风格

### 命名

| 类型       | 规则                         | 例子                |
|------------|------------------------------|---------------------|
| 函数       | lowerCamelCase，模块前缀     | `flexcan_init()`    |
| 变量       | lowerCamelCase               | `rx_buffer_len`     |
| 宏         | UPPER_SNAKE_CASE             | `MAX_RX_SIZE`       |
| 类型定义   | `module_name_t`              | `flexcan_handle_t`  |
| 文件名     | lower_snake_case             | `flexcan_driver.c`  |

### 格式

- 4 空格缩进，不用 Tab
- 行宽 ≤ 100 字符
- Allman 大括号（左括号独占一行）
- 头文件里写 Doxygen 注释

## 4. 编译器约束

### 必须定义的宏（Defined Symbols）

[FILL: 从 IAR 工程 → Options → C/C++ Compiler → Preprocessor 拷过来]
```
[FILL: 例如 STM32F407xx / USE_HAL_DRIVER / __FPU_PRESENT=1]
```

### 包含路径

[FILL: 从 IAR 工程 → Options → C/C++ Compiler → Preprocessor → Additional include directories 拷过来]
```
[FILL: 例如 $PROJ_DIR$\..\Inc]
```

### 常见 warning 处理

| Warning  | 处理方式                                    |
|----------|---------------------------------------------|
| `Pe177`  | 修未使用变量，**不要**用 pragma 屏蔽        |
| `Pe167`  | 补声明或补头文件                            |
| `Pe546`  | 确认结构体是否真的需要 packed               |
| `Pe144`  | 指针比较时显式写类型                        |

# AGENTS.md — 05_Documentation/templates

> per-project 源码模板，由 `new_project.bat` 拷到目标项目。**这里**的模板是只读源；用户编辑发生在项目里的副本，不在仓库里改。

## 里面有什么

| 文件 / 文件夹 | 角色 |
|---|---|
| `app_rtt_log.h`           | 统一日志 API，供项目代码使用。`RTT_LOG_ENABLE=0` 时整段 no-op |
| `rtt/segger_rtt_stub.h`   | API 表面与官方 SEGGER_RTT.h 对齐；项目代码链的就是它 |
| `rtt/segger_rtt_stub.c`   | 占位实现，把日志写进静态环形 buffer。**RTT Viewer 看不到。** 换官方 SEGGER_RTT 才有 RTT Viewer |
| `rtt/rtt_config.h.example`| 项目里改名成 `rtt_config.h`；调 buffer 大小与 `RTT_LOG_ENABLE` |

## RTT 调用链怎么连的

1. 项目里的 `app_rtt_log.h` 在需要打印的地方 `#include`。
2. `app_rtt_log.h` 通过 `rtt/segger_rtt_stub.h` 找到 `SEGGER_RTT_Init / _printf / _Write`。这些符号在 stub 和官方实现下都存在。
3. 任何 `RTT_LOG_*` 宏被调之前，先在 `main()` 里调一次 `app_rtt_log_init()`。
4. stub 的输出可以用 `segger_rtt_stub_read()` 读出（单元测试便利）。官方实现忽略这个钩子，输出走 RTT Viewer。
5. 切到真实 RTT Viewer = 集成官方 SEGGER_RTT（4 个文件）。**不是**把文件丢进 `rtt\` 就完事 —— `rtt\` 是生成物目录，默认不参与编译。正确顺序见 `rtt/segger_rtt_stub.h` 顶部的 "Replacement procedure"：
   1. 官方 4 个文件放进**参与编译的源码目录**（例如 `app\Rtt\`）；
   2. 在 `.ewp` 里登记 `<file>` 条目；
   3. 把该目录加进 include path，让 `#include "SEGGER_RTT.h"` 能解析；
   4. **不要**让 stub 同时参与编译（`SEGGER_RTT_Init` / `SEGGER_RTT_printf` 会重复定义）。

   集成完成后，项目代码直接用官方 API（`SEGGER_RTT_printf(0, ...)`）。`RTT_LOG_*` 宏那套需要额外写一个 `app_rtt_log_init/lock/unlock` 的适配层，放在**参与编译**的目录里，否则新 clone 下来链接不过。

6. `new_project.bat` 检测到官方 RTT 时**不再**生成 stub sidecar：它先查 `app\*\SEGGER_RTT.h` 和 `rtt\SEGGER_RTT.h`，命中就跳过 `rtt\` 和 `app_rtt_log.h`，并打印 `[SKIP] Official SEGGER RTT already integrated`。需要 stub 时显式加 `--force-rtt-stub`。这样不会再出现 `rtt\`（stub，未编译）与 `app\Rtt\`（官方，进镜像）并存的重复目录。

## 官方 SEGGER RTT 集成后的配置要求

仓库里**没有** `SEGGER_RTT_Conf.h` 模板 —— 那是 SEGGER 官方发行版自带的文件，
每个工程自己放一份（通过 `SEGGER_RTT.h` 里的 `#include` 引入）。集成后确认两个值：

```c
#define BUFFER_SIZE_UP                 (1024)                              /* SEGGER 默认值 */
#define SEGGER_RTT_MODE_DEFAULT        SEGGER_RTT_MODE_NO_BLOCK_SKIP       /* SEGGER 默认值 */
```

**不要随手把缓冲调大。** 上行缓冲决定的是"上电那一口气打印的东西装不装得下"：
突发是按固件产生速度写进去的，host 还没抽走，装不下的部分**整段被丢**。
把缓冲从 1 KB 调到 4 KB 只是换大容器，**掩盖**了"上电打印太多"这个真问题。

⇒ 真问题是**上电打印太多**：一个工程不该在一上电就跑完一整轮自检、把结果一口气全打出来。
正确做法是**减少上电输出 / 把输出摊开**，而不是加大缓冲。

`SEGGER_RTT.c` 自带的默认值被 `#ifndef` 包着，而 `SEGGER_RTT_Conf.h` 先被包含，
所以**改 Conf.h 就生效**，不用动 `SEGGER_RTT.c`。

用 `.scripts\lib\rtt_conf_check.ps1` 查工程当前用的值；
`rtt_logger.bat` 每次录制前也会自动查一遍并报出来。

## 何时更新这些模板

- `RTT_LOG_ENABLE` 默认值应匹配团队规约。仓库默认 1（即使 stub 也保留 `RTT_LOG_*` 调用）。
- 加新日志宏（比如 `RTT_LOG_D` debug 版），只改 `app_rtt_log.h`；stub 用通用的 `SEGGER_RTT_printf` 接受格式串。
- stub 行为变了（比如改成纯 no-op），改 `segger_rtt_stub.c` 并在这里文档化。

## RTT_LOG_ENABLE —— 开关

`RTT_LOG_ENABLE` 在 `rtt/rtt_config.h`（项目里的 `.example` 副本）里声明，默认 1。

- 等于 0 时，**所有** `RTT_LOG_*` 变成 `do { } while (0)`。输出指令从 binary 里消失，不占 RAM，stub 也不会被链入。
- 等于 1 时，输出走 `SEGGER_RTT_printf` 解析到的实现：本仓库的 stub（环形 buffer，通过 `segger_rtt_stub_read` 读出）或官方 SEGGER_RTT（J-Link RTT Viewer）。

## 何时把 RTT_LOG_ENABLE 设成 0

- 出厂 / 量产（不要 debug 通道）
- 量产 binary 不能泄 buffer 指针或大小
- 性能基准测试，不要让打印路径扰动时序

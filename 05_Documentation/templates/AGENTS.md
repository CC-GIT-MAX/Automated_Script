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
5. 切到真实 RTT Viewer = 把 `rtt/segger_rtt_stub.{h,c}` 替换成官方 SEGGER_RTT。项目代码**不用动**。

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

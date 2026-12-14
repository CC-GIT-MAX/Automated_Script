# AGENTS.md — rtt_conf_check_ps1

## 用途

读工程里的 `SEGGER_RTT_Conf.h`，把 **RTT 上行缓冲的大小**和 **写入模式**报出来，
让人能拿它跟"上电突发实测占多少字节"对账。这两个值 host 侧看不到，只能从固件源码里读。

## 背景：上电突发必须装得下缓冲

RTT 上行缓冲是个环形结构：

- 目标复位会**清空**它 —— 复位前打印的内容，等 logger 挂上来时已经没了。
- 一段"突发"（上电时一口气打印的那些行）是**按固件产生的速度写进去的**，
  host 还没来得及抽走。缓冲装不下的那部分，在 `SEGGER_RTT_MODE_NO_BLOCK_SKIP`
  下**整段被丢**（官方注释 "all data is dropped"）。
- ⇒ **上电突发必须整体装得下缓冲**，否则开机段会被砍掉尾巴，
  读日志的人看到的是"某个用例好像没跑" ⇒ **假回归**。

判断有没有撑爆，看两个数：

| 量 | 怎么拿 |
|---|---|
| 上电突发字节数 | 抓到的日志里，**第一段心跳之前**的所有行的字节和 |
| 缓冲余量 | `BUFFER_SIZE_UP` − 突发字节数 |

实测本工程：突发 **1017 B** / 缓冲 1024 B ⇒ **只剩 7 B 余量**，
上电后头几条心跳（9~10 B/条）直接塞不进去 → **被整段丢掉**。

### 写模式

| 模式 | 行为 |
|---|---|
| `SEGGER_RTT_MODE_NO_BLOCK_SKIP`（SEGGER 默认） | 放不下就**整块不写**（`Status = 0`），旧数据留着等 host 读 |
| `SEGGER_RTT_MODE_NO_BLOCK_TRIM` | 写不下的部分**截短**（`Status = Avail`），只写能写下的长度 |

TRIM 只改变失效形式，**不能**消除"行被截断"：`SEGGER_RTT_printf` 写不满就中止整条 printf
（`SEGGER_RTT_printf.c:127-133`），两种模式都会中止。

### 不要靠加大缓冲解决

把 `BUFFER_SIZE_UP` 从 1 KB 调到 4 KB 只是**换大容器**，掩盖"上电打印太多"这个真问题；
真问题不解决，批次一多、突发一变大，迟早还是撑爆。
**正确修法是减少上电输出 / 把输出摊开。**

## 调用方式

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File rtt_conf_check.ps1 `
    [-ProjectRoot <工程根>] [-MinUpBuffer 1024] [-ExpectedMode <模式>] [-Quiet]
```

`rtt_logger.bat` 每次录制前会自动调一次（不带 `-Quiet`），把工程当前用的值报出来。

- `-MinUpBuffer`：低于这个值才判为不合格，默认 **1024**（SEGGER 自己的默认值）。
- `-ExpectedMode`：填了就比对模式，不一致只给提示，不判不合格。默认空 = 不比对。

## 输入 / 输出

- 读：工程里的 `SEGGER_RTT_Conf.h`。查找顺序：
  `app\Config\` → `app\Rtt\` → `Config\` → `app\config\` → 全工程递归（排除
  `build_logs` / `flash_logs` / `logs` / `OUTPUT` / `CMake`）。
- 写：不写任何文件，只输出。

退出码：

| 码 | 含义 |
|---|---|
| 0 | 缓冲 ≥ 1024（达标） |
| 1 | 缓冲 < 1024，或宏没解析出来 |
| 2 | 工程里没有 `SEGGER_RTT_Conf.h`（没用官方 SEGGER RTT，或路径特殊） |

## 依赖

| 字段 | 内容 |
|---|---|
| 仓库内必填文件 | `03_Helper_Libraries/rtt_conf_check_ps1/rtt_conf_check.ps1`（本文件） |
| 项目本地必填文件 | 无（纯参数化 helper） |
| 外部工具依赖 | PowerShell 5.1+ |
| Bundle 根 | `.scripts\lib\rtt_conf_check.ps1` |
| 复制后清单 | 见文末 [Transplant checklist](#transplant-checklist) |

## 已知问题

- 只认 `SEGGER_RTT_Conf.h` 这一个文件名。工程把配置写在别的头文件里、或用
  `-D` 在编译选项里覆盖宏，脚本查不到，会报"没找到"（退出码 2），不是误判。
- 解析的是文件里的字面值。如果工程在 `SEGGER_RTT_Conf.h` 之后再用别的方式改这两个宏，
  脚本看不到。交叉验证办法：录制时 logger 的 stdout 会打印通道的实际大小
  （`Size:  1024 bytes`），两个数字不一致就说明有覆盖。
- 脚本**不知道**上电突发多大 —— 突发字节数要自己从抓到的日志里量。

## 未来工作

- 支持扫描工程里所有 `SEGGER_RTT_Conf.h`（目前只取第一个）。
- 支持传入 `-StartupBurstBytes`，由脚本直接算出余量。

## Transplant checklist

```powershell
copy rtt_conf_check.ps1 <项目>\.scripts\lib\
powershell -NoProfile -ExecutionPolicy Bypass -File <项目>\.scripts\lib\rtt_conf_check.ps1 `
    -ProjectRoot <项目根>
```

退出码 0 才算达标；退出码 1 时把缓冲改回 ≥1024，然后重新编译烧录。

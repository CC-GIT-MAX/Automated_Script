# AGENTS.md - dslogic_tool.py

## What it does

把"探针接到某个引脚"之后的全部动作收敛成一条命令：

1. 设置采样率、采集长度、阈值电压
2. 采集并把波形落盘（CSV / VCD / DSL 三种格式）
3. 回读采样信息（实际样本数、时长、每通道高低电平与边沿数）
4. 用 sigrok-cli 的协议解码器离线把波形解成字节
5. 可选：采集前武装触发（`--trigger`），把"开机那一瞬"的一次性波形也抓住
6. 可选：测量波形里每个通道的频率与占空比（`analyze`）

采集走 DSView 的设备库 `pydsview`（DSView 官方 libsigrok4dsl 的 Python 绑定），
解码走 `sigrok-cli`。两者分工：pydsview 能认设备、能采能导，但没有解码器 API；
sigrok-cli 解码器全集很全，但**连不上本机 DSLogic Plus**（USB PID_0034 不在它的
`dreamsourcelab-dslogic` 驱动白名单里，`--scan` 恒为 0 设备），只能当离线解码器用。

## How to call it

```powershell
# 用能 import pydsview 的解释器
& <python> dslogic_tool.py devices

# 采集 CH0（接 PA09）1 MHz / 0.2 s，导出三种格式
& <python> dslogic_tool.py capture --channels 0 --rate 1M --duration 0.2 `
                             --names "0=PA09" --vth 1.65 --out out\pa9 `
                             --formats csv,vcd,dsl

# 回读采样信息
& <python> dslogic_tool.py info --file out\pa9.info.json
& <python> dslogic_tool.py info --file out\pa9.dsl

# 看有哪些协议解码器可用
& <python> dslogic_tool.py decoders
& <python> dslogic_tool.py decoders --name spi

# 离线解码（通道名用 CHn，工具自动补 logic. 前缀）
& <python> dslogic_tool.py decode --file out\pa9.vcd --protocol spi `
                             --bind clk=CH0:mosi=CH1
& <python> dslogic_tool.py decode --file out\pa9.vcd --protocol uart `
                             --pd-options baudrate=115200

# 触发采集：CH1 上升沿触发（先武装，再复位板子）
& <python> dslogic_tool.py capture --channels 0,1 --rate 10M --duration 0.2 `
                             --trigger 1=R --out out\trig

# 测量频率 / 占空比（和固件自己的测量值对拍）
& <python> dslogic_tool.py analyze --file out\pa9.vcd

# 自测
& <python> dslogic_tool.py selftest              # 离线检查 + 真机短采集
& <python> dslogic_tool.py selftest --skip-device # 只跑离线检查
```

## Inputs / outputs

| 参数 | 必填 | 默认 | 含义 |
|---|---|---|---|
| `--channels` | 是 | - | 通道列表，`0` / `0,2` / `2-5` |
| `--rate` | 否 | `1M` | 采样率，`1M` / `25M` / `500k` / 纯数字 |
| `--duration` | 否 | `0.1` | 采集时长（秒）；`--samples` 存在时被覆盖 |
| `--samples` | 否 | `0` | 采样点数，直接给；优先于 `--duration` |
| `--vth` | 否 | `1.65` | 阈值电压（伏） |
| `--out` | 是 | - | 输出路径前缀，实际文件是 `<out>.csv/.vcd/.dsl/.info.json` |
| `--formats` | 否 | `csv,vcd,dsl` | 要导出的格式 |
| `--names` | 否 | 空 | 通道别名，`0=PA09,5=MOSI` |
| `--device` | 否 | 空 | 设备名关键字，默认取第一个非 Demo 设备 |
| `--timeout` | 否 | `60` | 采集超时（秒） |
| `--trigger` | 否 | 空 | 采集前武装触发，如 `1=R`（CH1 上升沿）、`1=R,2=F` |
| `--trigger-pos` | 否 | `50` | 触发点在缓冲区的位置（百分比 0..90） |

输出：

- `<out>.csv` —— 压缩模式（只写变化的行），首列 `Time(s)`，其余列是通道号
- `<out>.vcd` —— VCD，timescale 由采样率自动推导（必须等于采样周期）
- `<out>.dsl` —— DSView 会话文件，可直接拖回 DSView 打开
- `<out>.info.json` —— 采样信息：设备名、采样率、请求/实际样本数、时长、每通道 high/low/edges，
  以及本次采集用的触发条件与触发是否命中

`analyze` 单独跑一个 VCD，输出每个有变化的通道的 transitions / rises / 频率 / 占空比
（`--json` 可再打一份原始值）。

## Exit codes

| 码 | 含义 |
|---|---|
| 0 | 成功 |
| 1 | 参数错误，或 selftest 有检查项失败 |
| 2 | 运行期错误（设备不可用、采集空、解码失败、通道不存在） |

## Dependencies

| 依赖 | 说明 |
|---|---|
| `pydsview` | DSView 官方 Python 绑定（GPL v3）。`pip install pydsview`，自带 Windows 预编译 DLL 与固件 |
| `sigrok-cli` | 离线协议解码器。`DSLOGIC_SIGROK` 环境变量指向可执行文件，否则走 PATH |
| Python | 3.8+ |

## Known issues

- **阈值电压用 `Config.VTH`（30072，float，单位伏）**；`Config.THRESHOLD`（30071）是枚举
  **索引**，拿它写 1.65 会把阈值配置写坏（readback 变成 1）。
- **激活设备必须用 `ctx.activate_device(handle)`**；`ctx.get_device()` 收的是**索引**，
  传 handle 会报 `ds_active_device_by_index(...) failed`。
- **`res.num_samples` 在 LOGIC 模式恒为 0**；真实样本数是 `len(res.channel_data(0))`。
- **通道索引要按 `res.channel_indices` 映射**：`channel_data(pos)` 的 `pos` 是"启用通道数组里的
  位置"，不是物理通道号。只采 CH2/CH5 时 `channel_indices=[2,5]`，`channel_data(0)` 才是 CH2。
- **VCD 的 timescale 必须等于采样周期**：sigrok 从 timescale 反推采样率，写错就整体错一个数量级
  （1 MHz 被读成 1 GHz）。`Exporter.to_vcd` 默认 `timescale="1ns"`，所以必须显式传。
  `_timescale_for_rate()` 只接受能整除 1e6 的采样率（1M/2M/5M/10M/20M/25M/50M/100M 等）；
  3 MHz 这类无法整除的速率会被直接拒绝，而不是悄悄写错。
- **sigrok 退出码不可信**：解码器启动失败（比如绑定了文件里不存在的通道）时 sigrok 仍返回 0，
  只是 stdout 为空、stderr 有 `ChannelError`。工具因此单独判空输出，并在解码前先用
  `--show` 核对文件里的通道名，给出"哪个通道不存在、文件里实际有哪些"。
- **字节级输出必须走 `--protocol-decoder-jsontrace`**：`-A <annotation>` 的各种写法都会报
  `Protocol decoder 'X' not found`；`-O csv` 只出位流。
- **通道绑定要用完整名**：VCD 导入后通道名带 scope 前缀（`logic.CH0`）。用短名 `CH0` 报
  `No channel with name "CH0" found`；拆成多个 `-P` 报 `import by name failed`。
  工具的 `--bind` 收短名并自动补 `logic.` 前缀，多个绑定写在一个参数里用冒号分隔。
- **缓冲区上限随通道数变化**：16 通道时 1M 样本会空返回，500k 正常。工具按
  `8000000 / 通道数` 自动收敛并打印 clamped 提示。
- **DSView 桌面程序开着会占用设备**，采集会失败。采集前先关掉 DSView。
- **触发是设备级全局设置**：`ds_trigger_*` 直接作用在当前激活的设备上，必须在
  `activate_device()` 之后、`capture()` 之前下发；先 `reset()` 再逐通道 `set_channel_trigger()`。
- **触发没命中不会自动报错**：设备照常把自由运行的数据交上来。工具用 `res.trigger_pos`
  判断有没有命中，没命中会打印 `WARN trigger ... did not fire` —— 这种数据不能当成"触发成功"。
  抓"开机那一瞬"这种一次性波形时，先武装再复位板子；抓不到就先看这条 WARN。
- **analyze 的频率/占空比按整周期算**：周期取上升沿间隔的中位数，高电平取每个周期高电平
  时间的中位数，所以采集窗口首尾截断半个周期不会把结果带偏。
  `analyze` 已在 **Exporter 真实导出的 VCD** 上验证过（解析不报错、逐通道给出计数）。
- **触发没命中 = 采集等到超时**：设备会一直等，不会把自由运行的数据当成"触发成功"，
  工具超时后打印 `ERROR capture failed (...); the trigger ... may not have fired`。
  这正是"先武装、后复位"测法成立的前提。
- **触发点落在缓冲的 `--trigger-pos` 处**（默认 50%）⇒ 触发事件前后各 50% 的数据都在窗口里。
- ⚠️ **本机 DSLogic Plus 上 `R` / `F` / `C` 行为一致**：实测 `--trigger 0=F` 与 `--trigger 0=R`
  两轮都命中同一个**上升沿** ⇒ 触发极性字母没按字面生效（实际等价于"该通道任意边沿"）。
  ⇒ **要区分上升/下降沿，只能采集完后再看边沿电平**（`analyze` 或 VCD 里的 `0!`/`1!`）。
  这个行为要在别的机器上重新确认，别直接当成通用结论。

## Future work

- 触发目前只支持简单模式（单通道单条件），多级/串行触发没做。
- 直接出解码后的 CSV / 文本报告，供人工复核。

## Dependencies list (copy together)

`dslogic_tool.py` 是叶子脚本，不依赖本仓库其它脚本。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/dslogic_tool_py/dslogic_tool.py` | `<PROJECT_ROOT>\.scripts\lib\dslogic_tool.py` |

**External tool dependencies**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `pydsview` | `pip install pydsview`（PyPI 0.1.7，GPL v3） | 采集 + 导出 |
| `sigrok-cli` | 路径在环境变量 `DSLOGIC_SIGROK` | 离线协议解码 |
| Python | 3.8+ | 运行时 |

**Transplant commands (cmd, run in the new project root)**

```
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\dslogic_tool_py\dslogic_tool.py" .scripts\lib\dslogic_tool.py
```

## Transplant checklist

1. `.scripts\lib\dslogic_tool.py` 在位
2. `python dslogic_tool.py --help` 打印七个子命令（devices / capture / info / decoders / decode / analyze / selftest）
3. `python dslogic_tool.py devices` 列出 DSLogic Plus
4. `python dslogic_tool.py capture --channels 0 --rate 1M --duration 0.1 --out %TEMP%\dslogic_chk`
   -> 退出码 0，stdout 含 `captured=<n> ok`，`%TEMP%\dslogic_chk.csv/.vcd/.dsl/.info.json` 四个文件都在
5. `sigrok-cli -i %TEMP%\dslogic_chk.vcd --show` 里的 `Samplerate:` 等于第 4 步设的采样率
6. `python dslogic_tool.py selftest --skip-device` 退出码 0，最后一行 `selftest ok`

见 `SCRIPT_LIBRARY.md` 的 `dslogic` profile 说明。

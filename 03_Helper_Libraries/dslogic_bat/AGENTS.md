# AGENTS.md - dslogic.bat

## What it does

DSLogic 工具的**项目入口**。把 `project.env.bat` 里的两个配置槽位接上，然后
把命令行原样转交给 `lib\dslogic_tool.py`：

| 槽位 | 含义 |
|---|---|
| `DSLOGIC_PYTHON` | **必填**。能 `import pydsview` 的解释器全路径（不是普通系统 python） |
| `DSLOGIC_SIGROK` | 可选。`sigrok-cli.exe` 全路径；留空则从 PATH 找 |

## How to call it

```bat
.scripts\dslogic.bat devices
.scripts\dslogic.bat capture --channels 0 --rate 1M --duration 0.2 --names "0=PA09" --out logs\pa9
.scripts\dslogic.bat info --file logs\pa9.info.json
.scripts\dslogic.bat decoders --name spi
.scripts\dslogic.bat decode --file logs\pa9.vcd --protocol spi --bind clk=CH0:mosi=CH1
.scripts\dslogic.bat selftest
```

## Inputs / outputs

- 读：`<PROJECT_ROOT>\.scripts\project.env.bat`（槽位）、`<PROJECT_ROOT>\.scripts\lib\dslogic_tool.py`
- 写：由工具自己决定（波形文件 + `*.info.json`），本脚本不直接写文件
- stdout / stderr：全部转交工具，不做二次加工

## Exit code

| 码 | 含义 |
|---|---|
| 0 | 工具成功 |
| 1 | 工具参数错误，或 `selftest` 有检查项失败 |
| 2 | 工具运行期错误（设备不可用、采集空、解码失败、通道不存在） |
| 96 | `dslogic_tool.py` 不在 `.scripts\lib\` |
| 97 | `DSLOGIC_PYTHON` 未设置或路径不存在 |
| 98 | `project.env.bat` 不存在 |

> 工具的退出码**原样透传**（`exit /b %ERRORLEVEL%`），不要在调用方再包一层。

## Dependencies

| 依赖 | 说明 |
|---|---|
| `lib\dslogic_tool.py` | 被调用的工具本体 |
| `project.env.bat` | 配置槽位来源 |
| `pydsview` / `sigrok-cli` | 外部工具，见 `dslogic_tool_py/AGENTS.md` |

## Known issues

- **不经过 `lib\common.bat`**：`common.bat` 强制要求 `IAR_BIN` / `IAR_PROJECT_FILE` / `IAR_CONFIG`，
  缺一个就 `exit /b 99`。这个工具是仪器工具，必须在**任何**工程里都能用（包括没有 IAR 构建的），
  所以直接 `call "%ENV_FILE%"` 加载 `project.env.bat`（带 `.bat` 扩展名，cmd 才执行它）。
- **DSView 桌面程序开着会占用设备**，`capture` 会失败。采集前先关 DSView。
- `project.env.bat` 里如果同时设了 `DSLOGIC_PYTHON` 和 `DSLOGIC_SIGROK`，本脚本不校验 pydsview
  是否真的能 import —— 真失败时由工具自己报错（`ImportError`），退出码 2。

## Future work

- 支持 `--json` 透传（工具已有 `--json`，本脚本已整段转发，无需额外处理）

## Dependencies list (copy together)

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `03_Helper_Libraries/dslogic_bat/dslogic.bat` | `<PROJECT_ROOT>\.scripts\dslogic.bat` |
| 被调用 helper（必填） | `03_Helper_Libraries/dslogic_tool_py/dslogic_tool.py` | `<PROJECT_ROOT>\.scripts\lib\dslogic_tool.py` |

**External tool dependencies**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `pydsview` | `pip install pydsview`（PyPI 0.1.7，GPL v3） | 采集 + 导出 |
| `sigrok-cli` | 路径在 `project.env.bat` 的 `DSLOGIC_SIGROK` | 离线协议解码 |
| Windows PowerShell / cmd | cmd 5.1+ | 脚本宿主 |

**Transplant commands (cmd, run in the new project root)**

```
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\dslogic_bat\dslogic.bat" .scripts\dslogic.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\dslogic_tool_py\dslogic_tool.py" .scripts\lib\dslogic_tool.py
```

然后在 `.scripts\project.env.bat` 里加两个槽位：

```bat
set "DSLOGIC_PYTHON=C:\path\to\venv\Scripts\python.exe"
set "DSLOGIC_SIGROK=C:\path\to\sigrok-cli.exe"
```

## Transplant checklist

1. `.scripts\dslogic.bat` 与 `.scripts\lib\dslogic_tool.py` 都在位
2. `project.env.bat` 里 `DSLOGIC_PYTHON` 指向的解释器能 `import pydsview`
3. `.scripts\dslogic.bat devices` 退出码 0，输出里有设备名
4. `.scripts\dslogic.bat decode --file <不存在的文件> --protocol spi` **退出码非 0**（验证退出码透传）
5. `.scripts\dslogic.bat selftest` 退出码 0，最后一行 `selftest ok`
6. 确认没有把波形文件写进工程仓库（默认输出到 `logs\` 或 `%TEMP%`）

见 `dslogic_tool_py/AGENTS.md`（工具本体）、`SCRIPT_LIBRARY.md` 的 `dslogic` profile 说明。

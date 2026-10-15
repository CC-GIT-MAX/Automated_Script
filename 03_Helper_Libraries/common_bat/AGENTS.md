# AGENTS.md — common.bat

## 用途

`build.bat` 和 `fix_build.bat` 加载的共用 helper。读 `project.env.bat`（**必须**以 `.bat` 结尾，不能是 `.env`，见已知问题），给缺失的变量设默认值，把 `PROJECT_ROOT` 路径规范化使其不含 `\..\` 段。

## 调用方式

任何需要项目配置的 `.bat` 脚本：

```bat
call "%~dp0lib\common.bat"
if errorlevel 1 exit /b 99
```

调完之后下面这些变量可用：

| 变量 | 来源 | 默认 |
|---|---|---|
| `PROJECT_ROOT` | 规范化的绝对路径 | 必填 |
| `IAR_BIN` | 必填 | -- |
| `IAR_PROJECT_FILE` | 必填 | -- |
| `IAR_CONFIG` | 必填 | -- |
| `IAR_PROJECT_SUBPATH` | 可选 | 无 |
| `IAR_PROJECT_PATH` | 计算得：`PROJECT_ROOT\IAR_PROJECT_SUBPATH\IAR_PROJECT_FILE` | -- |
| `PROJECT_NAME` | 可选 | 文件名去掉 `.ewp` |
| `MCU_FAMILY` | 可选 | `UNSPECIFIED` |
| `BOARD_NAME` | 可选 | `UNSPECIFIED` |
| `LOG_DIR` | 可选 | `build_logs` |
| `LOG_DIR_ABS` | 计算得：`PROJECT_ROOT\LOG_DIR` | -- |
| `FLASH_LOG_DIR` | 可选 | `flash_logs`（`flash.bat` 读） |
| `JLINK_*` | 可选 / 必填（按 `flash.bat` 校验） | -- |

## 输入

- `<PROJECT_ROOT>\.scripts\project.env.bat`

## 输出

- 一组环境变量（见上表）
- 退出码 99：`project.env.bat` 缺失或必填变量未设
- 退出码 0：成功（第二次起调用是 no-op，置 `PROJECT_ENV_LOADED=1`）

## 依赖

无（独立的 `.bat` helper）。

## 已知问题

- **为什么是 `.env.bat` 而不是 `.env`？** cmd **不会**执行非标准扩展名文件里的 `set` 语句。`call project.env` 静默什么也不做，因为 cmd 把 `.env` 当数据处理。`.bat` 后缀必填。
- 路径规范化的 `pushd` / `popd` 依赖当前盘符。在 UNC 路径（\\server\share）上可能不工作。

## 后续工作

- 缓存解析好的 env 到临时文件，避免每次脚本调用都重新解析
- 支持多 env 文件（例如 `project.env.bat` + `local.env.bat` 覆盖开发者本地特有字段）

## 依赖清单（复制此脚本时一起搬）

`common.bat` 是叶子 helper——它**不**依赖仓库里任何其它文件，但**所有其它脚本都依赖它**。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| helper 脚本 | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| 项目配置（运行时必填） | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat`（模板） | `<PROJECT_ROOT>\.scripts\project.env.bat`（per-project） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `cmd.exe` | Windows 默认 | `pushd` / `popd` 做路径规范化；`call` 加载 env |

**移植命令（cmd，在新项目根跑）**

```bat
mkdir .scripts\lib 2>nul
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat
notepad .scripts\project.env.bat
```

## 移植后验证

```bat
test -f .scripts\lib\common.bat         REM helper 存在
test -f .scripts\project.env.bat        REM 配置存在
type .scripts\project.env.bat           REM IAR_BIN 指向真实 iarbuild.exe
.scripts\build.bat build                REM 调用方能加载 common.bat
.scripts\build.bat clean                REM 退出码 0
```

见 `build.bat` / `fix_build.bat` / `flash.bat` 等所有依赖它的脚本。

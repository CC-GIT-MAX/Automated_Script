# AGENTS.md — update.bat（项目内薄包装）

## 用途

项目内的薄包装，知道模板在哪，然后调 `update_scripts.bat` 时把项目当前工作目录传过去。这样用户不用每次都打模板的全路径。

## 调用方式

在项目根：

```bat
.scripts\update                  REM dry-run
.scripts\update --apply          REM apply
.scripts\update --no-backup      REM skip backup
```

## 输入

**不**直接接参数——所有配置在文件头：

```bat
if not defined TEMPLATE_DIR set "TEMPLATE_DIR=C:\path\to\template"
```

`TEMPLATE_DIR` 是**环境变量优先**：先看环境里有没有 `TEMPLATE_DIR`，没有才用上面这行的默认值。
所以有两种改法：

- **改文件里那一行**（一次性，per-machine）；
- **设环境变量**（per-shell，不动文件）：

  ```bat
  set TEMPLATE_DIR=D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\update_scripts_bat
  .scripts\update --apply
  ```

> 仓库里这行的默认值曾经指向一个已经不存在的旧路径
> （`C:\Users\25237\Documents\Codex\...`），导致 `new_project.bat` 拷给每个新项目的包装
> 一装上就是坏的。现在默认指向本机真实模板位置，并用环境变量留了后路。

跑完 `new_project.bat` 后**必须**确认这一行指向本机模板（或设好环境变量）。

## 输出

跟 `update_scripts.bat` 一样（它只是个转发调用）。转发本身的失败（模板路径不对）
由包装报 `[ERROR] Template not found at: ...`，退出码 1。

## 依赖

- `%TEMPLATE_DIR%\update_scripts.bat`
- 间接依赖 `project.env.bat`（项目必须已经 setup 好）

## 已知问题

- `TEMPLATE_DIR` 是**per-machine**配置，不是 per-project。如果项目通过 git 共享，`update.bat` 里可能是别人的路径。**在每台机器上手改一次**，或设环境变量。
- 包装**不**校验 `TEMPLATE_DIR` 指向的脚本是不是本仓库的版本。路径写错就报通用 `[ERROR] Template not found`。
- 本包装**不在** `update_scripts.bat` 的同步清单里 —— 它含 per-machine 路径，被同步覆盖会坏事。要更新它得手动从 `02_Template_Management/update_bat/update.bat` 拷。

## 后续工作

- 加 `[FILL: path to template]` 占位符，grep 友好
- 用项目级配置文件替代硬编码

## 依赖清单（复制此脚本时一起搬）

`update.bat` 是 per-project 薄包装，唯一的工作就是指向某台机器上的 `update_scripts.bat`。这是仓库里最简单的 bundle。

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `02_Template_Management/update_bat/update.bat` | `<PROJECT_ROOT>\.scripts\update.bat` |
| 调用的目标（必填） | `02_Template_Management/update_scripts_bat/update_scripts.bat` | `<TEMPLATE_DIR>\update_scripts.bat`（磁盘上任意位置，路径在 `update.bat` 里硬编码） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `cmd.exe` | Windows 默认 | 脚本宿主、`call`、`%*` 参数转发 |

**移植命令（cmd，在新项目根跑）**

```bat
REM 1. 复制包装
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\02_Template_Management\update_bat\update.bat" .scripts\update.bat

REM 2. 编辑 TEMPLATE_DIR 让它匹配本机
notepad .scripts\update.bat
```

必须编辑：包装里 `set "TEMPLATE_DIR=..."` 这一行含 per-machine 路径。

## 移植后验证

```bat
REM 1. 包装在项目里
test -f .scripts\update.bat

REM 2. TEMPLATE_DIR 改成了真实目录
findstr /C:"TEMPLATE_DIR=" .scripts\update.bat          REM 显示路径

REM 3. 指向的模板文件可达
if not exist "<TEMPLATE_DIR>\update_scripts.bat" (
    echo [ERROR] Template not found - re-edit TEMPLATE_DIR
)

REM 4. dry-run 转发能工作
.scripts\update                                       REM 转发到 update_scripts.bat dry-run
.scripts\update --apply                               REM apply changes
```

见 `update_scripts.bat`（本包装调用的脚本）。把共享模板移到本机新路径时，编辑 `update.bat` 的 `TEMPLATE_DIR`。

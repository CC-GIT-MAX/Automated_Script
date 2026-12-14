# AGENTS.md — update.bat（项目内薄包装）

## 用途

项目内的薄包装：找到模板仓在哪，然后调 `update_scripts.bat`。
用户不用每次都打模板的全路径，也**不用**在任何机器上手改这个文件。

## 调用方式

在项目根：

```bat
.scripts\update                  REM dry-run
.scripts\update --apply          REM apply
.scripts\update --no-backup      REM skip backup
```

## 模板是怎么找到的（自动发现）

包装**不存任何本机绝对路径**。它从自己所在的目录（`<工程根>\.scripts\`）出发，
逐级向上找**第一个**满足下面条件的祖先目录：

```
<祖先>\scripts\<仓库名>\02_Template_Management\update_scripts_bat\update_scripts.bat
```

那个祖先就是**工作区根**。找到之后 `TEMPLATE_DIR` 指向同级的
`update_scripts_bat` 目录，再调 `update_scripts.bat`。

因此：

- **同一份文件在所有工程、所有机器上都能用** —— 不管工程挂在工作区根下第几层
  （`<根>\Project\<厂商>\<工程>\` 是 4 层，`<根>\Project\<厂商>\<系列>\<工程>\` 是 5 层，
  都能找到）。
- `new_project.bat` 拷进去之后**不用再编辑**。
- 脚本仓自己的目录名（`Automated_Script_Summary`）也不写死：找的是 `scripts\*\`
  下面任意一个带模板的仓库。

### 覆盖方式（仍然支持）

环境变量优先于自动发现：

```bat
set TEMPLATE_DIR=path-to-the-folder-holding-update_scripts.bat
.scripts\update --apply
```

找不到模板时包装会打印 `[ERROR] Could not locate the template folder automatically.`
并给出上面这行 `set` 的用法，退出码 1。

> 旧版本把 `TEMPLATE_DIR` 写死成 `D:\working_file\WorkSpace\scripts\...`，
> 那条路径只在这台机器上成立：别人 clone 工程后跑 `.scripts\update` 会直接
> `[ERROR] Template not found`。2026-12-14 改成自动发现根治。

## 输出

跟 `update_scripts.bat` 一样（它只是个转发调用）。转发本身的失败（模板路径不对）
由包装报 `[ERROR]`，退出码 1。

## 依赖

- `%TEMPLATE_DIR%\update_scripts.bat`（自动发现或环境变量指定）
- 间接依赖 `project.env.bat`（项目必须已经 setup 好）

## 已知问题

- 自动发现认的是**工作区布局**（工程在 `<根>\Project\...` 下、脚本仓在 `<根>\scripts\` 下）。
  工程和脚本仓如果**不在同一个工作区根**下（比如脚本仓 clone 到别处），
  自动发现会失败 —— 这时用 `TEMPLATE_DIR` 环境变量指过去。
- 包装**不**校验找到的 `update_scripts.bat` 是不是本仓库的版本。
  路径指错时报的是通用的 `[ERROR] Template not found`。

## 本包装为什么不在同步清单里

`update_scripts.bat` 的同步清单（`FILE_*_SRC` / `FILE_*_DST`）**刻意不含** `update.bat`：

- **它是调用者本身。** `update.bat` 调 `update_scripts.bat`，而后者反过来要把
  `update.bat` 覆盖回项目里 —— cmd 运行时**正占用着这个文件**，覆盖会失败
  （"文件正被另一进程使用"）。
- 它现在也不含 per-machine 定制了，所以覆盖本身没坏处；卡住的纯粹是"文件被占用"。

所以更新它的途径只有两条：

1. `new_project.bat` 建新工程时拷（`new_project.bat:110`）；
2. 手工从 `02_Template_Management/update_bat/update.bat` 拷到已有工程。

改完真源记得**手工同步到已有工程**（本机三个：`p2532-hd` / `p2532_FUSA` /
`GD32A511_MCAL_Verify`），否则各工程版本会漂移。

## 依赖清单（复制此脚本时一起搬）

| 槽位 | 仓库内源 | 目标项目中的运行时路径 |
|---|---|---|
| 入口脚本 | `02_Template_Management/update_bat/update.bat` | `<PROJECT_ROOT>\.scripts\update.bat` |
| 调用的目标（必填） | `02_Template_Management/update_scripts_bat/update_scripts.bat` | `<工作区根>\scripts\<仓库名>\02_Template_Management\update_scripts_bat\`（自动发现） |

**外部工具依赖**

| 工具 | 版本 / 验证方式 | 用途 |
|---|---|---|
| `cmd.exe` | Windows 默认 | 脚本宿主、`call`、`%*` 参数转发 |

## 移植命令（cmd，在新项目根跑）

```bat
copy /Y "<脚本仓>\02_Template_Management\update_bat\update.bat" .scripts\update.bat
```

**不需要**再编辑 `TEMPLATE_DIR`（自动发现）。

## 移植后验证

```bat
REM 1. 包装在项目里
if exist .scripts\update.bat echo OK

REM 2. 干跑一次，看它有没有找到模板仓（第一行应打印模板路径）
.scripts\update

REM 3. 确实没有差异
.scripts\update --apply
```

第二步若报 `Could not locate the template folder automatically`，
说明工程不在标准工作区布局下 —— 用 `TEMPLATE_DIR` 环境变量指过去。
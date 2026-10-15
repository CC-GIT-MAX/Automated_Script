# 06_Project_Examples / 项目示例索引

## 这个目录的定位

`06_Project_Examples/` 是**项目部署时人工照抄的 env 字段模板**——`new_project.bat` 把这里的 `project.env.bat` 拷贝到新项目根，让用户**手工照抄** IAR 路径 / JLINK 路径 / device 名等本机特定值。

**它不参与 codex 自驱工作流**——codex 看到用户需求时不会读这个目录、不会拿这里面的实现做参考。原因是这些示例项目通常只展示了 env 配置，不一定展示了"某种外设的成熟实现"。

如果你想让 codex 在自驱时参考某些仓库，把那些仓库的 URL 直接告诉它（在你的需求里贴），或者在 `.codex\AGENTS.md` 里加一段"参考项目"清单。这是用户侧的事，不归这个索引管。

## 当前示例

| 子目录 | MCU 平台 | 用途 | 维护者 |
|---|---|---|---|
| `YTM32B1MD1_FlexCAN/` | YTM32B1MD1 | FlexCAN Wakeup Demo，仓库所有脚本的 reference project | TBD |

## 如何加新示例

1. 在 `06_Project_Examples/<chip_or_board>/<feature>/` 下建目录。
2. 至少包含一个 `project.env.bat`（填好示例值的，含 `IAR_BIN` / `JLINK_BIN` / `JLINK_DEVICE` 等本机特定字段）。
3. 在该子目录的 `AGENTS.md` 里写明：示例项目跑通了哪些脚本、覆盖了哪些边界。
4. 提交时人工审核（`06_Project_Examples/AGENTS.md` 不要混入"功能参考"——这目录只放部署参考）。
5. 更新本索引表格（新增一行；字段保持 `MCU 平台` / `用途` / `维护者`）。

## 不要做的事

- 不要在 `06_Project_Examples/<x>/<y>/` 下放"实现参考代码"，比如一份参考 UART 驱动——这会让 codex 自驱时误把这里当调研源（虽然 prompt 不会让它查这里，但保持目录纯净是稳妥的）。
- 不要把 `project.env.bat` 里指向的本机路径 commit 进去——AGENTS PUBLIC RULES 规定 `project.env.bat` 走 `.gitignore`；本目录下的 `project.env.bat` 是**模板**而非真实配置，要么是仓库演示用（已经 gitignore），要么走提交前脱敏。


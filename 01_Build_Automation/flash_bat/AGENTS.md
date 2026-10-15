# AGENTS.md -- flash.bat

## What it does

Wraps `JLink.exe` to download the most recent IAR build artifact to the
target chip. Logs the full JLink conversation to `flash_logs\flash_<ts>.log`.

`flash.bat` does NOT call `build.bat` by itself. The caller is expected
to have a fresh `build_logs\build_*.log` ending in exit code 0. This rule
exists so that a stale artifact never gets written to Flash by accident.

## How to call it

From the project root:

```bat
.scripts\flash.bat                       REM flash + reset-and-run
.scripts\flash.bat --verify              REM flash + verify against image
.scripts\flash.bat --no-run              REM download only, do not reset
```

## Inputs

Reads `.scripts\project.env.bat` for (script-local defaults in parentheses):

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `JLINK_BIN` | yes | - | Absolute path to `JLink.exe` |
| `JLINK_DEVICE` | yes | - | J-Link device name, e.g. `YTM32B1MD1` |
| `JLINK_IF` | no | `SWD` | Interface (`SWD`, `JTAG`, `FINE`, ...) |
| `JLINK_SPEED` | no | `4000` | Interface speed in kHz |
| `JLINK_FLASH_FILE` | no | `<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>` | Override path to the flash image, relative to project root |
| `IAR_OUTPUT_EXT` | no | `.out` | Image extension (e.g. `.hex`, `.elf`, `.bin`) |
| `FLASH_LOG_DIR` | no | `flash_logs` | Where to write `flash_*.log` |

## Outputs

- `flash_logs\flash_<yyyyMMdd_HHmmss>.log` -- full JLink session log
- exit code reflects JLink result; see the table below

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Flash succeeded (and verify passed, if requested) |
| 1 | JLink returned non-zero (see log) |
| 2 | Verify requested but the log does not contain "Verification successful" |
| 3 | Config / path error (missing `JLINK_*`, image not found) |
| 4 | `JLINK_BIN` does not exist on disk |
| 99 | `lib\common.bat` loader failed |

## How JLink is called

The script writes a small JLink Commander script to `%TEMP%`, then runs:

```
JLink.exe -device <JLINK_DEVICE> -if <JLINK_IF> -speed <JLINK_SPEED> ^
          -autoconnect 1 -CommanderScript "<tmp>.jlink"
```

with the commander file containing one command per line:
`connect`, `loadfile "<image>"`, optional `verify`, optional `r`, `exit`.
This avoids any interactive prompts and produces a complete log.

If `JLINK_FLASH_FILE` is empty, the image is auto-discovered at:

```
<PROJECT_ROOT>\<IAR_PROJECT_SUBPATH>\<IAR_CONFIG>\Exe\<PROJECT_NAME><IAR_OUTPUT_EXT>
```

## Dependencies

- `.scripts\lib\common.bat` (env loader)
- `.scripts\project.env.bat` (config)
- A J-Link installation that ships `JLink.exe`
- A successful prior build (so the image exists)
- `iarbuild.exe` produced the image at the path implied by `IAR_*` vars

## Known issues

- **J-Link version matters.** Commander command spelling varies between major
  versions (the script targets the J-Link Commander found in `JLINK_BIN`).
  If you see "command not recognized", re-run with `-CommanderScript` and
  inspect `flash_logs\flash_*.log`.
- **Not all MCUs enumerate over SWD at 4000 kHz.** Drop `JLINK_SPEED` to
  `100` if you see DLL warnings or "Failed to read register".
- **Multi-core debugging** is out of scope. This script always targets core 0;
  edit the commander file if you need cross-core work.
- **Reset behavior** differs by MCU. The default `r` resets and halts the CPU.
  Use `--no-run` if you want the device halted so RTT Viewer can attach first.
- The `findstr` after `--verify` only checks the literal string
  `Verification successful`. Newer J-Link versions may emit slightly
  different wording; in that case the script reports exit 2 -- inspect the
  log file before declaring a real failure.

## Future work

- Add `--address <start>` for partial flash
- Add `--erase-chip` flag (useful when changing flash layout)
- Generate `flash_summary.md` (one row per flash session) for daily reports

## Dependency manifest (transplant this script by copying)

`flash.bat` is a wrapper around `JLink.exe`. Reuse the same env loader that
`build.bat` already uses; add the JLINK-specific config knobs to
`project.env.bat` and you have a complete bundle.

| Slot | Source in this repo | Runtime path in target project |
|---|---|---|
| Entry script | `01_Build_Automation/flash_bat/flash.bat` | `<PROJECT_ROOT>\.scripts\flash.bat` |
| Env loader (REQUIRED) | `03_Helper_Libraries/common_bat/common.bat` | `<PROJECT_ROOT>\.scripts\lib\common.bat` |
| Project config (REQUIRED, must include `JLINK_*`) | `06_Project_Examples/YTM32B1MD1_FlexCAN/project.env.bat` (template only) | `<PROJECT_ROOT>\.scripts\project.env.bat` |
| Producer of the flash image (REQUIRED) | `01_Build_Automation/build_bat/build.bat` | `<PROJECT_ROOT>\.scripts\build.bat` (run before flashing) |
| RTT sidecar (optional, recommended) | `05_Documentation/templates/app_rtt_log.h`, `rtt/*` | wherever the project keeps its RTT API header and stub |

**External tool dependencies**

| Tool | Version / how to verify | Used for |
|---|---|---|
| `JLink.exe` | Path set in `JLINK_BIN`; >= V6 typically | Commander script execution |
| PowerShell | 5.1+ on Windows | Timestamp |
| `cmd.exe` | Windows default | Script host |

**Transplant command (cmd, run from the new project root)**

```bat
REM 1. Copy flash.bat alongside build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\flash_bat\flash.bat" .scripts\flash.bat

REM 2. Copy flash.bat's transitive dependencies (same as build.bat)
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\03_Helper_Libraries\common_bat\common.bat" .scripts\lib\common.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\01_Build_Automation\build_bat\build.bat" .scripts\build.bat
copy /Y "D:\working_file\WorkSpace\scripts\Automated_Script_Summary\06_Project_Examples\YTM32B1MD1_FlexCAN\project.env.bat" .scripts\project.env.bat

REM 3. Add JLINK_* to project.env (next to IAR_*)
notepad .scripts\project.env.bat
```

Then run `notepad .scripts\project.env.bat` and fill in the four JLINK_* lines
(everything else is per-project and must already be present).

## Transplant checklist

```bat
where jlink                       REM optional sanity check (not the same path as JLINK_BIN)
test -f .scripts\flash.bat        REM entry script exists
test -f .scripts\build.bat        REM image producer exists
test -f .scripts\lib\common.bat   REM env loader exists
test -f .scripts\project.env.bat  REM config exists
findstr /C:"JLINK_BIN" .scripts\project.env.bat      REM JLINK_BIN was filled
findstr /C:"JLINK_DEVICE" .scripts\project.env.bat   REM JLINK_DEVICE was filled
.scripts\build.bat build          REM image was produced; exit 0
.scripts\flash.bat                REM flash exit 0; flash_logs\flash_*.log present
.scripts\flash.bat --verify       REM flash+verify exit 0; log contains "Verification successful"
```

See also: `build.bat` (the image producer this script consumes),
`common.bat` (env loader), `new_project.bat` (recommended installer for the
whole automation stack including flash.bat).
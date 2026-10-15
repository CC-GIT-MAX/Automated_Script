# AGENTS.md -- 05_Documentation/templates

> Per-project source templates that `new_project.bat` copies into the
> target project. Treat the templates as **read-only source** here; user
> edits happen in the project copy, not in this repository.

## What lives here

| File / folder | Role |
|---|---|
| `app_rtt_log.h`           | Unified logging API used by project code. The whole API compiles to a no-op when `RTT_LOG_ENABLE` is 0. |
| `rtt/segger_rtt_stub.h`   | API surface mirroring the official SEGGER_RTT.h; what project code actually links against. |
| `rtt/segger_rtt_stub.c`   | Placeholder implementation that writes to a static ring buffer. **Not visible in RTT Viewer.** Swap with the official SEGGER_RTT release to make it visible. |
| `rtt/rtt_config.h.example`| Rename to `rtt_config.h` in the project copy; tune buffer size and `RTT_LOG_ENABLE`. |

## How the RTT stack is wired

1. The project copy of `app_rtt_log.h` is `#include`d wherever logging is needed.
2. `app_rtt_log.h` resolves through `rtt/segger_rtt_stub.h` to find
   `SEGGER_RTT_Init / _printf / _Write`. These symbols exist whether the
   implementation is the stub or the official release.
3. `app_rtt_log_init()` is called once from `main()` before any RTT_LOG_*
   macro is used.
4. The stub's debug output is observable via `segger_rtt_stub_read()` -- a
   convenience hook for unit tests. The official release ignores this hook
   and uses RTT Viewer instead.
5. Switching to real RTT Viewer output = replace the two
   `rtt/segger_rtt_stub.{h,c}` files with the official SEGGER_RTT release.
   Nothing else in the project needs to change.

## When to update these templates

- The default `RTT_LOG_ENABLE` value should match the team-wide policy. We
  default to 1 (RTT_LOG_* calls compile, even with the stub).
- When adding a new log macro (e.g. `RTT_LOG_D` for "debug"), update
  `app_rtt_log.h` only; the stub provides a generic `SEGGER_RTT_printf`
  that accepts format strings.
- If the stub behavior changes (e.g. switch to a no-op stub for default
  builds), update `segger_rtt_stub.c` and document it here.

## RTT_LOG_ENABLE -- the switch

`RTT_LOG_ENABLE` is declared in `rtt/rtt_config.h` (project copy of the
`.example` template) and defaults to 1.

- When 0, **every** `RTT_LOG_*` call becomes a `do { } while (0)`. Output
  instructions vanish from the binary, no extra RAM is reserved, and the
  stub is not pulled into linking.
- When 1, output goes to whatever `SEGGER_RTT_printf` resolves to: the
  in-tree stub (ring buffer, observable via `segger_rtt_stub_read`) or the
  official SEGGER_RTT (J-Link RTT Viewer).

## When RTT_LOG_ENABLE should be 0

- Ship / release builds (no debug channel).
- Production binaries that must not leak buffer pointers or sizes.
- Benchmarks where you do not want the print path to perturb timing.
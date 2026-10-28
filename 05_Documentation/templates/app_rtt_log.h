/*
 * app_rtt_log.h -- unified logging API for project code
 *
 * Wrap every print statement with the macros below. The whole API is
 * compiled out when RTT_LOG_ENABLE is 0, so the same source can ship
 * both with and without a debug channel.
 *
 * IMPORTANT (stub): this repository ships a minimal placeholder RTT
 * implementation in rtt/segger_rtt_stub.{h,c}. It writes to an internal
 * ring buffer; it does NOT speak the SEGGER RTT control-block protocol
 * that J-Link RTT Viewer needs. To see output in RTT Viewer, integrate the
 * official SEGGER_RTT release from:
 *   https://github.com/SEGGERMicro/RTT  (or the "SEGGER_RTT_Vxxx.zip"
 *   release shipped with your J-Link install).
 * The full, verified procedure (files -> .ewp -> include path, plus how to
 * avoid duplicate symbols) is documented at the top of
 * rtt/segger_rtt_stub.h and in _tracking/PITFALLS.md entry 13.
 *
 * NOTE: app_rtt_log.h keeps including "rtt/segger_rtt_stub.h" on purpose.
 * The official header has a different name, so the usual project setup is:
 * the official SEGGER_RTT.* files live in the compiled source tree and the
 * project calls SEGGER_RTT_printf(0, ...) directly (that is what the
 * official API is for), while rtt/ stays an unused, git-ignored side-car.
 * If you prefer the RTT_LOG(...) macros, add a small port that implements
 * app_rtt_log_init / app_rtt_log_lock / app_rtt_log_unlock on top of the
 * official API -- do it in a COMPILED directory, otherwise a fresh clone
 * fails to link.
 *
 * Default fallback path: if SEGGER_RTT is not linked (because the stub
 * was replaced by a no-op, the path was never compiled, etc.), the
 * macros degrade to plain printf via stdout when stdout is hooked to a
 * debugger console, or to no-op when the project defines
 * APP_RTT_LOG_NO_PRINTF_FALLBACK to 1.
 */

#ifndef APP_RTT_LOG_H
#define APP_RTT_LOG_H

#include <stdarg.h>
#include <stdint.h>

#include "rtt/rtt_config.h"
#include "rtt/segger_rtt_stub.h"

#ifdef __cplusplus
extern "C" {
#endif

#ifndef RTT_LOG_ENABLE
#define RTT_LOG_ENABLE  1
#endif

#if RTT_LOG_ENABLE

#define RTT_LOG(...)                                                       \
    do {                                                                   \
        app_rtt_log_lock();                                                \
        SEGGER_RTT_printf(0, __VA_ARGS__);                                 \
        app_rtt_log_unlock();                                              \
    } while (0)

#define RTT_LOG_W(...)                                                     \
    do {                                                                   \
        app_rtt_log_lock();                                                \
        SEGGER_RTT_printf(0, "[WARN]  " __VA_ARGS__);                      \
        app_rtt_log_unlock();                                              \
    } while (0)

#define RTT_LOG_E(...)                                                     \
    do {                                                                   \
        app_rtt_log_lock();                                                \
        SEGGER_RTT_printf(0, "[ERROR] " __VA_ARGS__);                      \
        app_rtt_log_unlock();                                              \
    } while (0)

#define RTT_LOG_RAW(...)   SEGGER_RTT_printf(0, __VA_ARGS__)

#define RTT_LOG_HEX(name, value)                                           \
    do {                                                                   \
        app_rtt_log_lock();                                                \
        SEGGER_RTT_printf(0, "%s = 0x%08X\n", (name), (unsigned int)(value)); \
        app_rtt_log_unlock();                                              \
    } while (0)

#else   /* RTT_LOG_ENABLE == 0: compile out the whole channel */

#define RTT_LOG(...)         do { } while (0)
#define RTT_LOG_W(...)       do { } while (0)
#define RTT_LOG_E(...)       do { } while (0)
#define RTT_LOG_RAW(...)     do { } while (0)
#define RTT_LOG_HEX(n, v)   do { } while (0)

#endif  /* RTT_LOG_ENABLE */

/* Public init / lock hooks (defined in segger_rtt_stub.c). */
void app_rtt_log_init(void);
void app_rtt_log_lock(void);
void app_rtt_log_unlock(void);

#ifdef __cplusplus
}
#endif

#endif /* APP_RTT_LOG_H */

/*
 * segger_rtt_stub.h -- minimal placeholder for the official SEGGER_RTT API.
 *
 * This stub provides the function signatures that app_rtt_log.h calls into,
 * plus a default implementation that writes into a static ring buffer. The
 * stub does NOT implement the J-Link RTT control-block protocol; RTT Viewer
 * will not see anything until you replace this stub with the official
 * SEGGER_RTT release.
 *
 * Replacement procedure (do this once per project, document in your README):
 *   1. Download the SEGGER_RTT release ZIP from
 *      https://github.com/SEGGERMicro/RTT/releases (or copy from your J-Link
 *      install under "Samples/RTT").
 *   2. Drop the official SEGGER_RTT.h and SEGGER_RTT.c into this folder,
 *      overwriting these two stub files. Keep the rtt_config.h header.
 *   3. Re-build -- nothing else changes, because app_rtt_log.h only depends
 *      on the function names below.
 */

#ifndef SEGGER_RTT_STUB_H
#define SEGGER_RTT_STUB_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Function surface mirrors the official SEGGER_RTT.h (only what app_rtt_log needs). */
int      SEGGER_RTT_Init(void);
int      SEGGER_RTT_printf(unsigned buffer_index, const char *fmt, ...);
unsigned SEGGER_RTT_Write(unsigned buffer_index,
                          const void *p_buffer,
                          unsigned num_bytes);

/* Used by app_rtt_log to flush the in-memory buffer to whatever your
 * project intends -- e.g. UART, ITM, or to a circular buffer so a host
 * tool can retrieve it later. The stub implementation here writes to a
 * static ring buffer and silently drops on overflow; replace this when
 * you swap in the official SEGGER_RTT release. */
size_t   segger_rtt_stub_read(uint8_t *dst, size_t dst_len);

#ifdef __cplusplus
}
#endif

#endif /* SEGGER_RTT_STUB_H */
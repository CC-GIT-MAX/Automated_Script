/*
 * segger_rtt_stub.h -- minimal placeholder for the official SEGGER_RTT API.
 *
 * This stub provides the function signatures that app_rtt_log.h calls into,
 * plus a default implementation that writes into a static ring buffer. The
 * stub does NOT implement the J-Link RTT control-block protocol; RTT Viewer
 * will not see anything until you replace this stub with the official
 * SEGGER_RTT release.
 *
 * Replacement procedure (do this once per project, document in your README).
 * Dropping files into this folder is NOT enough -- this folder is a
 * generated, git-ignored side-car, so nothing here is compiled by default.
 * The verified sequence (2026-10-27, p2532_FUSA) is:
 *   1. Get the official files: SEGGER_RTT.c, SEGGER_RTT.h,
 *      SEGGER_RTT_Conf.h and SEGGER_RTT_printf.c from
 *      https://github.com/SEGGERMicro/RTT/releases (or from your J-Link
 *      install under "Samples/RTT").
 *   2. Put them in a directory that IS compiled -- normally your project's
 *      own source dir (e.g. app\Main\), not this generated side-car.
 *   3. Register them in the IAR project file (<project>.ewp): add one
 *      <file><name>$PROJ_DIR$\..\<your-dir>\SEGGER_RTT.c</name></file>
 *      entry per file, inside an existing group.
 *   4. Make the header reachable: add that directory to the compiler's
 *      include path (IAR: Options > C/C++ Compiler > Preprocessor >
 *      Additional include directories), so project code can do
 *      #include "SEGGER_RTT.h".
 *   5. Do NOT compile this stub at the same time -- both define
 *      SEGGER_RTT_Init / SEGGER_RTT_printf and the link will fail with
 *      duplicate symbols.
 *   6. Re-build, then verify the control block landed in RAM (see
 *      _tracking/PITFALLS.md entry 13 for the exact assertions).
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

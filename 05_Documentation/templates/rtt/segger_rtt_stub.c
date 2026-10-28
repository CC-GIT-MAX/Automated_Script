/*
 * segger_rtt_stub.c -- placeholder implementation of the SEGGER_RTT API.
 *
 * Default behavior:
 *   - SEGGER_RTT_Init()     : one-time init of an internal ring buffer
 *   - SEGGER_RTT_printf()  : formatted write into the ring buffer
 *   - SEGGER_RTT_Write()    : binary write into the ring buffer
 *   - segger_rtt_stub_read(): drain the ring buffer to a host tool
 *
 * The stub is intentionally tiny so projects can compile without linking
 * anything from SEGGER.
 *
 * Replacing it with the official release takes THREE steps, not just a
 * file drop -- see the procedure at the top of segger_rtt_stub.h:
 *   1. official files go into a directory that is actually compiled;
 *   2. register them in the IAR project file (<project>.ewp);
 *   3. add that directory to the compiler include path.
 * This file must then be left OUT of the build, otherwise SEGGER_RTT_Init
 * and SEGGER_RTT_printf end up defined twice.
 *
 * Re-entrancy: all writers go through app_rtt_log_lock / _unlock, so the
 * the RTT_LOG_* macros can be called from any context (main loop, ISR,
 * task). The lock here is a simple interrupt-disabling wrapper because the
 * default MCU project is bare-metal or FreeRTOS -- swap it for your real
 * critical-section primitive if you use a different kernel.
 */

#include "rtt/segger_rtt_stub.h"
#include "rtt/rtt_config.h"

#include <stdarg.h>
#include <stdio.h>
#include <string.h>

#ifndef SEGGER_RTT_STUB_BUFFER_SIZE
#define SEGGER_RTT_STUB_BUFFER_SIZE  1024u
#endif

static uint8_t s_rtt_buffer[SEGGER_RTT_STUB_BUFFER_SIZE];
static size_t  s_rtt_head;     /* write index */
static size_t  s_rtt_tail;     /* read index   */
static size_t  s_rtt_count;    /* bytes in buffer */
static int     s_rtt_inited;

int SEGGER_RTT_Init(void)
{
    s_rtt_head     = 0u;
    s_rtt_tail     = 0u;
    s_rtt_count    = 0u;
    s_rtt_inited   = 1;
    return 0;
}

static size_t ring_free(void)
{
    return SEGGER_RTT_STUB_BUFFER_SIZE - s_rtt_count;
}

static void ring_putc(uint8_t c)
{
    if (ring_free() == 0u) {
        /* Drop on overflow to keep the call site non-blocking. */
        return;
    }
    s_rtt_buffer[s_rtt_head] = c;
    s_rtt_head = (s_rtt_head + 1u) % SEGGER_RTT_STUB_BUFFER_SIZE;
    s_rtt_count++;
}

static void ring_write(const void *src, size_t n)
{
    const uint8_t *p = (const uint8_t *)src;
    for (size_t i = 0u; i < n; ++i) {
        ring_putc(p[i]);
    }
}

int SEGGER_RTT_printf(unsigned buffer_index, const char *fmt, ...)
{
    (void)buffer_index;
    if (!s_rtt_inited) {
        SEGGER_RTT_Init();
    }
    char tmp[128];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(tmp, sizeof(tmp), fmt, ap);
    va_end(ap);
    if (n < 0) {
        return 0;
    }
    if ((size_t)n >= sizeof(tmp)) {
        n = (int)sizeof(tmp) - 1;
    }
    ring_write(tmp, (size_t)n);
    return n;
}

unsigned SEGGER_RTT_Write(unsigned buffer_index,
                          const void *p_buffer,
                          unsigned num_bytes)
{
    (void)buffer_index;
    if (p_buffer == 0 || num_bytes == 0) {
        return 0u;
    }
    if (!s_rtt_inited) {
        SEGGER_RTT_Init();
    }
    size_t to_copy = (num_bytes > ring_free()) ? ring_free() : num_bytes;
    ring_write(p_buffer, to_copy);
    return (unsigned)to_copy;
}

size_t segger_rtt_stub_read(uint8_t *dst, size_t dst_len)
{
    if (!s_rtt_inited || dst == 0) {
        return 0u;
    }
    size_t copied = 0u;
    while (copied < dst_len && s_rtt_count > 0u) {
        dst[copied++] = s_rtt_buffer[s_rtt_tail];
        s_rtt_tail = (s_rtt_tail + 1u) % SEGGER_RTT_STUB_BUFFER_SIZE;
        s_rtt_count--;
    }
    return copied;
}

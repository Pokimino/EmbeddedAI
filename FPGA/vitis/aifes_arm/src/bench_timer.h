#ifndef BENCH_TIMER_H
#define BENCH_TIMER_H

#include <stdint.h>
#include "xil_io.h"

#define GTIMER_BASE 0xF8F00200U

static inline uint64_t bench_timer_ticks(void)
{
    uint32_t hi, lo;
    DATA_SYNC;
    do {
        hi = Xil_In32(GTIMER_BASE + 4U);
        lo = Xil_In32(GTIMER_BASE);
    } while (hi != Xil_In32(GTIMER_BASE + 4U));
    return ((uint64_t)hi << 32) | lo;
}

#endif

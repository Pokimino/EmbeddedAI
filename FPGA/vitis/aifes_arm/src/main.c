#include "xil_printf.h"
#include "mnist_f32.h"
#include "dense_tile_bram.h"
#include "bench_timer.h"
#include "mnist_f32_test.inc"
#include "xparameters.h"
#include <math.h>

void mnist_f32_use_fpga(int enable);

enum { REPEATS = 20, PROFILE_REPEATS = 5, EXPECTED_GROUPS = 122 };

#ifndef BENCH_CPU_HZ
#if defined(XPAR_CPU_CORTEXA9_0_CPU_CLK_FREQ_HZ)
#define BENCH_CPU_HZ XPAR_CPU_CORTEXA9_0_CPU_CLK_FREQ_HZ
#elif defined(XPAR_CPU_CORE_CLOCK_FREQ_HZ)
#define BENCH_CPU_HZ XPAR_CPU_CORE_CLOCK_FREQ_HZ
#else
/* Fallback for the PS clock used by the first ARM benchmark. */
#define BENCH_CPU_HZ 666666666U
#endif
#endif

#define TIMER_HZ (BENCH_CPU_HZ / 2ULL)
static unsigned prescaler;

static unsigned ticks_us(uint64_t ticks)
{
    return (unsigned)(ticks * prescaler * 1000000ULL / TIMER_HZ);
}

static uint64_t print_times(const char *label, const uint64_t *times)
{
    uint64_t sum = 0, min = times[0], max = times[0];
    for (unsigned i = 0; i < REPEATS; ++i) {
        sum += times[i];
        if (times[i] < min)
            min = times[i];
        if (times[i] > max)
            max = times[i];
    }

    xil_printf("%s : moyenne=%u us, min=%u us, max=%u us\r\n",
               label, ticks_us(sum / REPEATS), ticks_us(min), ticks_us(max));
    return sum;
}

int main(void)
{
    float arm[MNIST_CLASSES], hybrid[MNIST_CLASSES];
    uint64_t arm_ticks[REPEATS], hybrid_ticks[REPEATS];
    dense_tile_profile_t total = {0};
    uint64_t hybrid_total = 0;

    uint32_t ctrl = Xil_In32(GTIMER_BASE + 8U);
    Xil_Out32(GTIMER_BASE + 8U, ctrl | 1U);
    prescaler = ((ctrl >> 8) & 0xffU) + 1U;

    xil_printf("\r\nBenchmark MNIST F32 : ARM vs hybride, %d repetitions\r\n",
               REPEATS);
    xil_printf("CPU=%u Hz, diviseur compteur=%u\r\n",
               (unsigned)BENCH_CPU_HZ, prescaler);
    if (mnist_f32_init() != 0) {
        xil_printf("FAIL init AIfES\r\n");
        return 1;
    }

    dense_tile_enable_profile(0);

    // Essai -1 : chauffe les deux chemins.
    for (int i = -1; i < REPEATS; ++i) {
        mnist_f32_use_fpga(0);
        uint64_t t0 = bench_timer_ticks();
        int rc = mnist_f32_predict(test_image, arm);
        uint64_t arm_elapsed = bench_timer_ticks() - t0;
        if (rc != 0 || arm_elapsed == 0) {
            xil_printf("FAIL ARM code=%d ou timer immobile\r\n", rc);
            return 1;
        }

        mnist_f32_use_fpga(1);
        t0 = bench_timer_ticks();
        rc = mnist_f32_predict(test_image, hybrid);
        uint64_t hybrid_elapsed = bench_timer_ticks() - t0;
        if (rc != 0 || hybrid_elapsed == 0 || dense_tile_groups() != EXPECTED_GROUPS) {
            xil_printf("FAIL FPGA code=%d groupes=%u/%d\r\n",
                       rc, dense_tile_groups(), EXPECTED_GROUPS);
            return 1;
        }

        int arm_class = 0, hybrid_class = 0;
        for (int j = 0; j < MNIST_CLASSES; ++j) {
            if (!isfinite(arm[j]) || !isfinite(hybrid[j]) ||
                fabsf(arm[j] - hybrid[j]) > 1e-4f) {
                xil_printf("FAIL scores : index=%d essai=%d\r\n", j, i);
                return 1;
            }
            if (arm[j] > arm[arm_class])
                arm_class = j;
            if (hybrid[j] > hybrid[hybrid_class])
                hybrid_class = j;
        }
        if (arm_class != expected_class || hybrid_class != arm_class) {
            xil_printf("FAIL classes ARM=%d FPGA=%d attendu=%d\r\n",
                       arm_class, hybrid_class, expected_class);
            return 1;
        }

        if (i >= 0) {
            arm_ticks[i] = arm_elapsed;
            hybrid_ticks[i] = hybrid_elapsed;
        }
    }

    const uint64_t arm_sum = print_times("ARM total", arm_ticks);
    const uint64_t hybrid_sum = print_times("Hybride total", hybrid_ticks);
    const unsigned ratio = (unsigned)((100U * arm_sum + hybrid_sum / 2U) / hybrid_sum);
    xil_printf("Rapport ARM / hybride : %u.%02u x\r\n", ratio / 100U, ratio % 100U);

    dense_tile_enable_profile(1);
    xil_printf("Detail hybride : %d repetitions instrumentees\r\n", PROFILE_REPEATS);
    for (int i = 0; i < PROFILE_REPEATS; ++i) {
        const uint64_t t0 = bench_timer_ticks();
        int rc = mnist_f32_predict(test_image, hybrid);
        const uint64_t elapsed = bench_timer_ticks() - t0;
        if (rc != 0 || elapsed == 0 || dense_tile_groups() != EXPECTED_GROUPS) {
            xil_printf("FAIL profil code=%d groupes=%u/%d\r\n",
                       rc, dense_tile_groups(), EXPECTED_GROUPS);
            return 1;
        }
        dense_tile_profile_t p = dense_tile_profile();
        total.load_ticks += p.load_ticks;
        total.wait_ticks += p.wait_ticks;
        total.read_ticks += p.read_ticks;
        hybrid_total += elapsed;
    }

    uint64_t measured = total.load_ticks + total.wait_ticks + total.read_ticks;
    if (measured > hybrid_total) {
        xil_printf("FAIL compteur de temps incoherent\r\n");
        return 1;
    }

    xil_printf("Hybride instrumente : %u us/inference\r\n",
               ticks_us(hybrid_total / PROFILE_REPEATS));
    xil_printf("Chargement BRAM : %u us/inference\r\n",
               ticks_us(total.load_ticks / PROFILE_REPEATS));
    xil_printf("Commande + attente DONE : %u us/inference\r\n",
               ticks_us(total.wait_ticks / PROFILE_REPEATS));
    xil_printf("Lecture resultats : %u us/inference\r\n",
               ticks_us(total.read_ticks / PROFILE_REPEATS));
    xil_printf("Reste du temps hybride : %u us/inference\r\n",
               ticks_us((hybrid_total - measured) / PROFILE_REPEATS));
    xil_printf("PASS benchmark MNIST : scores et groupes valides\r\n");
    return 0;
}

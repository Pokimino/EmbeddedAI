#include "dense_tile_bram.h"
#include "bench_timer.h"
#include <string.h>

#define BRAM_BASE  0x40000000U
#define TILE_BASE  0x43C00000U
#define CTRL       (TILE_BASE + 0x00U)
#define STATUS     (TILE_BASE + 0x04U)
#define N_IN       (TILE_BASE + 0x08U)
#define N_OUT      (TILE_BASE + 0x0CU)
#define Y_BASE     (BRAM_BASE + 0x7000U)

enum { LANES = 8, MAX_INPUTS = 784, POLL_LIMIT = 1000000 };
enum { DONE = 1, BUSY = 2, ERROR = 4 };
static int last_error;
static unsigned completed_groups;
static dense_tile_profile_t profile;
static int profile_enabled;

dense_tile_profile_t dense_tile_profile(void) { return profile; }
void dense_tile_enable_profile(int enable) { profile_enabled = enable != 0; }

void dense_tile_begin_inference(void)
{
    last_error = 0;
    completed_groups = 0;
    profile = (dense_tile_profile_t){0};
}

unsigned dense_tile_groups(void) { return completed_groups; }
int dense_tile_error(void) { return last_error; }

static u32 float_bits(float value)
{
    u32 word;
    memcpy(&word, &value, sizeof word);
    return word;
}

void dense_tile_linear(const aitensor_t *x, const aitensor_t *weights,
                       const aitensor_t *bias, aitensor_t *result)
{
    const unsigned n_in = x->shape[1];
    const unsigned n_out = weights->shape[1];
    const float *input = x->data;
    const float *w = weights->data;
    const float *b = bias ? bias->data : NULL;
    float *y = result->data;

    if (last_error != 0)
        return;

    if (x->dim != 2 || weights->dim != 2 || x->shape[0] != 1 ||
        n_in == 0 || n_in > MAX_INPUTS || weights->shape[0] != n_in) {
        last_error = 1;
        return;
    }

    for (unsigned first = 0; first < n_out; first += LANES) {
        unsigned lanes = n_out - first;
        if (lanes > LANES)
            lanes = LANES;

        if (Xil_In32(STATUS) & BUSY) {
            last_error = 2;
            return;
        }

        uint64_t t_load = profile_enabled ? bench_timer_ticks() : 0;
        UINTPTR addr = BRAM_BASE;
        for (unsigned lane = 0; lane < LANES; ++lane, addr += 4U)
            Xil_Out32(addr, lane < lanes && b ? float_bits(b[first + lane]) : 0U);

        for (unsigned i = 0; i < n_in; ++i) {
            Xil_Out32(addr, float_bits(input[i]));
            addr += 4U;
            for (unsigned lane = 0; lane < LANES; ++lane, addr += 4U) {
                u32 word = lane < lanes
                         ? float_bits(w[i * n_out + first + lane]) : 0U;
                Xil_Out32(addr, word);
            }
        }

        uint64_t t_wait = 0;
        if (profile_enabled) {
            t_wait = bench_timer_ticks();
            profile.load_ticks += t_wait - t_load;
        }

        Xil_Out32(N_IN, n_in);
        Xil_Out32(N_OUT, lanes);
        DATA_SYNC;
        Xil_Out32(CTRL, 1U);
        DATA_SYNC;

        u32 status = 0;
        for (unsigned i = 0; i < POLL_LIMIT; ++i) {
            status = Xil_In32(STATUS);
            if (status & (DONE | ERROR))
                break;
        }

        if ((status & (DONE | BUSY | ERROR)) != DONE) {
            last_error = (status & ERROR) ? 3 : 4;
            return;
        }

        uint64_t t_read = 0;
        if (profile_enabled) {
            t_read = bench_timer_ticks();
            profile.wait_ticks += t_read - t_wait;
        }

        for (unsigned lane = 0; lane < lanes; ++lane) {
            u32 word = Xil_In32(Y_BASE + 4U * lane);
            memcpy(&y[first + lane], &word, sizeof word);
        }
        if (profile_enabled)
            profile.read_ticks += bench_timer_ticks() - t_read;
        ++completed_groups;
    }
}

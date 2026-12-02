#ifndef DENSE_TILE_BRAM_H
#define DENSE_TILE_BRAM_H

#include "aifes_basic.h"
#include <stdint.h>

void dense_tile_begin_inference(void);
unsigned dense_tile_groups(void);
int dense_tile_error(void);

typedef struct {
    uint64_t load_ticks;
    uint64_t wait_ticks;
    uint64_t read_ticks;
} dense_tile_profile_t;

dense_tile_profile_t dense_tile_profile(void);
void dense_tile_enable_profile(int enable);

void dense_tile_linear(const aitensor_t *x, const aitensor_t *weights,
                       const aitensor_t *bias, aitensor_t *result);

#endif

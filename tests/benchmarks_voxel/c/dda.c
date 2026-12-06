/* dda.c — 100k rays walked cell by cell through a 128^3 occupancy bitset.
 *
 * Each ray starts at a random point inside the volume with a random direction
 * in the cube [-1,1]^3, steps through the grid with the standard DDA next-cell
 * rule, and stops at the first solid voxel (or when leaving the volume).
 * The checksum folds the solid cell index and the step count.
 *
 * The occupancy field is seeded by `mix64` so the same cells are solid in
 * every language. F32 arithmetic only uses + - * / sqrt; the ray length uses
 * sqrt exactly, so no libm variance enters the checksum.
 */
#include "voxel.h"

#ifndef X_RAYS
#define X_RAYS 100000
#endif

#include <math.h>
#include <stdlib.h>

enum { N = 128, RAYS = X_RAYS, CELLS = N * N * N };

typedef struct { uint64_t *words; } Dda;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Dda *d = state;
    d->words = xalloc((size_t)(CELLS / 64) * sizeof(uint64_t));
    for (uint32_t i = 0; i < CELLS; i++) {
        if ((mix64(i) & 7ull) == 0) {
            d->words[i >> 6] |= 1ull << (i & 63);
        }
    }
}

/* Occupancy test; index = ((x * N) + y) * N + z. */
static inline int solid(const Dda *d, int x, int y, int z) {
    uint32_t i = ((uint32_t)x * N + (uint32_t)y) * N + (uint32_t)z;
    return (int)((d->words[i >> 6] >> (i & 63)) & 1ull);
}

static uint64_t run(void *state) {
    Dda *d = state;
    Rng rng = { 0x1234 };
    uint64_t h = 0;
    for (int r = 0; r < RAYS; r++) {
        float ox = rng_unit(&rng) * N;
        float oy = rng_unit(&rng) * N;
        float oz = rng_unit(&rng) * N;
        float dx = rng_unit(&rng) * 2.0f - 1.0f;
        float dy = rng_unit(&rng) * 2.0f - 1.0f;
        float dz = rng_unit(&rng) * 2.0f - 1.0f;
        float len = sqrtf(dx * dx + dy * dy + dz * dz);
        if (len < 1e-3f) {
            dx = 1.0f;
            dy = 0.0f;
            dz = 0.0f;
            len = 1.0f;
        }
        dx /= len;
        dy /= len;
        dz /= len;
        /* Keep the direction components away from zero so the next-cell
         * arithmetic never divides by an exact zero. */
        if (fabsf(dx) < 1e-6f) dx = 1e-6f;
        if (fabsf(dy) < 1e-6f) dy = 1e-6f;
        if (fabsf(dz) < 1e-6f) dz = 1e-6f;

        int ix = (int)ox, iy = (int)oy, iz = (int)oz;
        int sx = dx > 0 ? 1 : -1;
        int sy = dy > 0 ? 1 : -1;
        int sz = dz > 0 ? 1 : -1;
        float invx = 1.0f / dx, invy = 1.0f / dy, invz = 1.0f / dz;
        float tdx = fabsf(invx), tdy = fabsf(invy), tdz = fabsf(invz);
        float tx = dx > 0 ? ((float)(ix + 1) - ox) * invx : ((float)ix - ox) * invx;
        float ty = dy > 0 ? ((float)(iy + 1) - oy) * invy : ((float)iy - oy) * invy;
        float tz = dz > 0 ? ((float)(iz + 1) - oz) * invz : ((float)iz - oz) * invz;

        uint32_t steps = 0;
        for (;;) {
            if (solid(d, ix, iy, iz)) {
                uint64_t cell = ((uint64_t)ix * N + (uint64_t)iy) * N + (uint64_t)iz;
                h = hash_add(h, cell | ((uint64_t)steps << 32));
                break;
            }
            if (tx < ty) {
                if (tx < tz) {
                    ix += sx;
                    tx += tdx;
                } else {
                    iz += sz;
                    tz += tdz;
                }
            } else {
                if (ty < tz) {
                    iy += sy;
                    ty += tdy;
                } else {
                    iz += sz;
                    tz += tdz;
                }
            }
            steps++;
            if ((unsigned)ix >= N || (unsigned)iy >= N || (unsigned)iz >= N) {
                h = hash_add(h, 0xffffffffull ^ steps);
                break;
            }
        }
    }
    return h;
}

static void teardown(void *state) {
    Dda *d = state;
    free(d->words);
}

const Case dda_case = { "dda", sizeof(Dda), setup, run, teardown };

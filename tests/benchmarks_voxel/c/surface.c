/* surface.c — exposed-face count of every solid voxel in a 128^3 grid at 75%
 * fill.
 *
 * Solid cells come from `mix64(i) & 3 == 0`-style masking; for each solid cell
 * the six faces are counted when the neighbour is empty (outside counts as
 * empty). The checksum folds the total face count plus per-slice samples.
 */
#include "voxel.h"

#ifndef X_N
#define X_N 128
#endif

#include <stdlib.h>

enum { N = X_N, CELLS = N * N * N };

typedef struct { uint8_t *solid; } Surface;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Surface *s = state;
    s->solid = xalloc(CELLS);
    for (uint32_t i = 0; i < CELLS; i++) {
        /* ~75% fill: three of four low bits set. */
        s->solid[i] = (mix64(i) & 3u) != 0u;
    }
}

static inline int solid_at(const Surface *s, int x, int y, int z) {
    if (x < 0 || y < 0 || z < 0 || x >= N || y >= N || z >= N) return 0;
    return s->solid[((uint32_t)x * N + (uint32_t)y) * N + (uint32_t)z];
}

static uint64_t run(void *state) {
    Surface *s = state;
    uint64_t h = 0;
    uint64_t total = 0;
    for (int x = 0; x < N; x++) {
        uint64_t slice = 0;
        for (int y = 0; y < N; y++) {
            for (int z = 0; z < N; z++) {
                if (!solid_at(s, x, y, z)) continue;
                slice += (uint64_t)(!solid_at(s, x - 1, y, z));
                slice += (uint64_t)(!solid_at(s, x + 1, y, z));
                slice += (uint64_t)(!solid_at(s, x, y - 1, z));
                slice += (uint64_t)(!solid_at(s, x, y + 1, z));
                slice += (uint64_t)(!solid_at(s, x, y, z - 1));
                slice += (uint64_t)(!solid_at(s, x, y, z + 1));
            }
        }
        total += slice;
        h = hash_add(h, slice);
    }
    return hash_add(h, total);
}

static void teardown(void *state) {
    Surface *s = state;
    free(s->solid);
}

const Case surface_case = { "surface", sizeof(Surface), setup, run, teardown };

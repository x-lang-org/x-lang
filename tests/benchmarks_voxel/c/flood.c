/* flood.c — 6-connected breadth-first labelling of a 128^3 grid at 30% fill.
 *
 * A dense grid is seeded by `mix64`; a BFS from a fixed source labels the
 * connected component of solid cells and the checksum folds the label count
 * plus a per-label sample. Queue storage is a flat u32 ring.
 */
#include "voxel.h"

#ifndef X_N
#define X_N 128
#endif

#include <stdlib.h>

enum { N = X_N, CELLS = N * N * N };
/* ~30% fill: (mix64(i) & 255) < 77 */

typedef struct {
    uint8_t *solid;
    uint32_t *queue;
    uint32_t *label;
} Flood;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Flood *f = state;
    f->solid = xalloc(CELLS);
    f->queue = xalloc((size_t)CELLS * sizeof(uint32_t));
    f->label = xalloc((size_t)CELLS * sizeof(uint32_t));
    for (uint32_t i = 0; i < CELLS; i++) {
        /* Low 8 bits avoid signed/unsigned modulo differences across languages. */
        f->solid[i] = (mix64(i) & 255u) < 77u;
    }
}

static uint64_t run(void *state) {
    Flood *f = state;
    for (uint32_t i = 0; i < CELLS; i++) f->label[i] = 0;
    uint64_t h = 0;
    uint32_t next_label = 0;
    uint32_t qhead = 0, qtail = 0;

    /* BFS over every still-unlabelled solid cell. */
    for (uint32_t seed = 0; seed < CELLS; seed++) {
        if (!f->solid[seed] || f->label[seed] != 0) continue;
        next_label++;
        f->label[seed] = next_label;
        qhead = 0;
        qtail = 0;
        f->queue[qtail++] = seed;
        uint32_t count = 0;
        while (qhead < qtail) {
            uint32_t cell = f->queue[qhead++];
            count++;
            uint32_t z = cell % N;
            uint32_t y = (cell / N) % N;
            uint32_t x = cell / (N * N);
            /* six neighbours, in a fixed order */
            uint32_t nb[6];
            nb[0] = x > 0 ? cell - N * N : CELLS;
            nb[1] = x + 1 < N ? cell + N * N : CELLS;
            nb[2] = y > 0 ? cell - N : CELLS;
            nb[3] = y + 1 < N ? cell + N : CELLS;
            nb[4] = z > 0 ? cell - 1 : CELLS;
            nb[5] = z + 1 < N ? cell + 1 : CELLS;
            for (int k = 0; k < 6; k++) {
                uint32_t c = nb[k];
                if (c < CELLS && f->solid[c] && f->label[c] == 0) {
                    f->label[c] = next_label;
                    f->queue[qtail++] = c;
                }
            }
        }
        h = hash_add(h, ((uint64_t)next_label << 32) | (count & 0xffffffffu));
    }
    h = hash_add(h, next_label);
    return h;
}

static void teardown(void *state) {
    Flood *f = state;
    free(f->solid);
    free(f->queue);
    free(f->label);
}

const Case flood_case = { "flood", sizeof(Flood), setup, run, teardown };

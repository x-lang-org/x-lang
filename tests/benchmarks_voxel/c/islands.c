/* islands.c — union-find over 524288 contacts between 65536 bodies,
 * labelled by lowest slot.
 *
 * Contacts connect body pairs; path-halving union-find merges components,
 * then each component receives the smallest slot among its members as its
 * root label. The checksum folds the resulting root labels and component
 * sizes.
 */
#include "voxel.h"

#include <stdlib.h>

enum { BODIES = 65536, CONTACTS = 524288 };

typedef struct {
    uint32_t *parent;
    uint32_t *pair; /* CONTACTS * 2 */
    uint32_t *size;
} Islands;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Islands *s = state;
    s->parent = xalloc((size_t)BODIES * sizeof(uint32_t));
    s->pair = xalloc((size_t)CONTACTS * 2 * sizeof(uint32_t));
    s->size = xalloc((size_t)BODIES * sizeof(uint32_t));
    /* Contacts are seeded once; they never change between repetitions. */
    for (uint32_t i = 0; i < CONTACTS; i++) {
        uint64_t h = mix64(i ^ 0x15a11);
        /* BODIES is a power of two: mask instead of modulo so signed and
         * unsigned languages agree on the operand's value. */
        s->pair[i * 2] = (uint32_t)(h & (BODIES - 1));
        s->pair[i * 2 + 1] = (uint32_t)((h >> 32) & (BODIES - 1));
    }
}

static inline uint32_t find(uint32_t *parent, uint32_t x) {
    while (parent[x] != x) {
        parent[x] = parent[parent[x]]; /* path halving */
        x = parent[x];
    }
    return x;
}

static inline void unite(uint32_t *parent, uint32_t a, uint32_t b) {
    uint32_t ra = find(parent, a);
    uint32_t rb = find(parent, b);
    if (ra == rb) return;
    /* Root by lowest slot so components stay deterministic and cheap. */
    if (ra < rb) {
        parent[rb] = ra;
    } else {
        parent[ra] = rb;
    }
}

static uint64_t run(void *state) {
    Islands *s = state;
    uint32_t *parent = s->parent;
    for (uint32_t i = 0; i < BODIES; i++) parent[i] = i;
    for (uint32_t c = 0; c < CONTACTS; c++) {
        unite(parent, s->pair[c * 2], s->pair[c * 2 + 1]);
    }
    /* One pass collects the member count of each root; roots are then folded
     * with their size. Root ids are the lowest slot in the component. */
    uint32_t *size = s->size;
    for (uint32_t i = 0; i < BODIES; i++) size[i] = 0;
    for (uint32_t i = 0; i < BODIES; i++) {
        uint32_t r = find(parent, i);
        size[r]++;
    }
    uint64_t h = 0;
    uint64_t labeled = 0;
    for (uint32_t i = 0; i < BODIES; i++) {
        if (size[i] != 0) {
            h = hash_add(h, ((uint64_t)i << 32) | size[i]);
            labeled++;
        }
    }
    return hash_add(h, labeled);
}

static void teardown(void *state) {
    Islands *s = state;
    free(s->parent);
    free(s->pair);
    free(s->size);
}

const Case islands_case = { "islands", sizeof(Islands), setup, run, teardown };

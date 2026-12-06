/* colour.c — greedy graph colouring of 524288 contacts so each colour solves
 * in parallel.
 *
 * Every body starts uncoloured. Bodies are visited in slot order; a body
 * takes the smallest colour not used by any already-coloured neighbour.
 * The incidence array is built from the contact pairs, then coloured; the
 * checksum folds colour ids and the per-colour body counts.
 */
#include "voxel.h"

#include <stdlib.h>

enum { BODIES = 65536, CONTACTS = 524288, MAX_COLOURS = 16 };

typedef struct {
    uint32_t *pair;      /* CONTACTS * 2 */
    uint32_t *inc_start; /* BODIES + 1, incidence offsets */
    uint32_t *inc;       /* CONTACTS * 2 neighbour ids */
    uint32_t *colour;    /* BODIES */
} Colour;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Colour *s = state;
    s->pair = xalloc((size_t)CONTACTS * 2 * sizeof(uint32_t));
    s->inc_start = xalloc((size_t)(BODIES + 1) * sizeof(uint32_t));
    s->inc = xalloc((size_t)CONTACTS * 2 * sizeof(uint32_t));
    s->colour = xalloc((size_t)BODIES * sizeof(uint32_t));
    for (uint32_t i = 0; i < CONTACTS; i++) {
        uint64_t h = mix64(i ^ 0xc0f1e);
        s->pair[i * 2] = (uint32_t)(h & (BODIES - 1));
        s->pair[i * 2 + 1] = (uint32_t)((h >> 32) & (BODIES - 1));
    }
    /* Build the undirected incidence table (two passes over the pairs). */
    for (uint32_t i = 0; i <= BODIES; i++) s->inc_start[i] = 0;
    for (uint32_t c = 0; c < CONTACTS; c++) {
        s->inc_start[s->pair[c * 2] + 1]++;
        s->inc_start[s->pair[c * 2 + 1] + 1]++;
    }
    for (uint32_t i = 1; i <= BODIES; i++) s->inc_start[i] += s->inc_start[i - 1];
    uint32_t *fill = xalloc((size_t)BODIES * sizeof(uint32_t));
    for (uint32_t i = 0; i < BODIES; i++) fill[i] = s->inc_start[i];
    for (uint32_t c = 0; c < CONTACTS; c++) {
        uint32_t a = s->pair[c * 2], b = s->pair[c * 2 + 1];
        s->inc[fill[a]++] = b;
        s->inc[fill[b]++] = a;
    }
    free(fill);
}

static uint64_t run(void *state) {
    Colour *s = state;
    uint32_t *colour = s->colour;
    for (uint32_t i = 0; i < BODIES; i++) colour[i] = (uint32_t)-1;
    uint64_t h = 0;
    for (uint32_t b = 0; b < BODIES; b++) {
        uint32_t used = 0; /* bitmask of neighbour colours, colours < 32 */
        for (uint32_t e = s->inc_start[b]; e < s->inc_start[b + 1]; e++) {
            uint32_t nb = s->inc[e];
            uint32_t c = colour[nb];
            if (c != (uint32_t)-1 && c < 32) used |= 1u << c;
        }
        uint32_t c = 0;
        while ((used & (1u << c)) != 0) c++;
        colour[b] = c;
        if (c >= MAX_COLOURS) {
            /* Fold overflow bodies separately so the colour bound is
             * observable without aborting. */
            h = hash_add(h, 0x80000000ull | b);
        }
    }
    uint32_t counts[MAX_COLOURS];
    for (int i = 0; i < MAX_COLOURS; i++) counts[i] = 0;
    for (uint32_t b = 0; b < BODIES; b++) {
        if (colour[b] < MAX_COLOURS) counts[colour[b]]++;
    }
    for (int i = 0; i < MAX_COLOURS; i++) {
        h = hash_add(h, ((uint64_t)i << 32) | counts[i]);
    }
    return h;
}

static void teardown(void *state) {
    Colour *s = state;
    free(s->pair);
    free(s->inc_start);
    free(s->inc);
    free(s->colour);
}

const Case colour_case = { "colour", sizeof(Colour), setup, run, teardown };

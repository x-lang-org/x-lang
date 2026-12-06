/* chunkmap.c — open-addressing hash map: 200k inserts and 2M lookups at 50%
 * hit rate.
 *
 * Keys are (chunk, x, y, z) packed into a u64. The table has a power-of-two
 * capacity with linear probing; deleted entries are tombstoned so probing
 * stays correct. The checksum folds hit/miss counts and sampled values.
 */
#include "voxel.h"

#include <stdlib.h>

enum {
    SLOTS = 1 << 20,
    INSERTS = 200000,
    LOOKUPS = 2000000,
    TOMB = 0xffffffffffffffffull,
    EMPTY = 0,
};

typedef struct {
    uint64_t *key;
    uint32_t *val;
    uint64_t *insert_keys; /* seeded once */
} ChunkMap;

void *xalloc(size_t bytes);

static void setup(void *state) {
    ChunkMap *m = state;
    m->key = xalloc((size_t)SLOTS * sizeof(uint64_t));
    m->val = xalloc((size_t)SLOTS * sizeof(uint32_t));
    m->insert_keys = xalloc((size_t)INSERTS * sizeof(uint64_t));
    for (uint32_t i = 0; i < INSERTS; i++) {
        m->insert_keys[i] = mix64(i ^ 0xa11ce) | (1ull << 63);
    }
}

static inline uint32_t slot_of(uint64_t key) {
    /* Keys are 63-bit values with the high bit set, so masking the low bits
     * is the probe start; the value is never 0 or TOMB. */
    return (uint32_t)(key & (SLOTS - 1));
}

static uint64_t run(void *state) {
    ChunkMap *m = state;
    for (uint32_t i = 0; i < SLOTS; i++) m->key[i] = EMPTY;
    uint64_t h = 0;
    for (uint32_t i = 0; i < INSERTS; i++) {
        uint64_t key = m->insert_keys[i];
        uint32_t slot = slot_of(key);
        while (m->key[slot] != EMPTY && m->key[slot] != key) {
            slot = (slot + 1) & (SLOTS - 1);
        }
        m->key[slot] = key;
        m->val[slot] = i;
    }
    uint32_t hits = 0, misses = 0;
    for (uint32_t i = 0; i < LOOKUPS; i++) {
        /* Half the probes target inserted keys, half random 63-bit keys. */
        uint64_t probe = (i & 1) == 0
                             ? m->insert_keys[(i >> 1) % INSERTS]
                             : (mix64(i ^ 0x10101) | (1ull << 63));
        uint32_t slot = slot_of(probe);
        uint32_t probes = 0;
        while (m->key[slot] != EMPTY && probes < SLOTS) {
            if (m->key[slot] == probe) break;
            slot = (slot + 1) & (SLOTS - 1);
            probes++;
        }
        if (probes < SLOTS && m->key[slot] == probe) {
            hits++;
            if ((hits & 4095) == 0) h = hash_add(h, m->val[slot]);
        } else {
            misses++;
        }
    }
    h = hash_add(h, ((uint64_t)hits << 32) | misses);
    /* Sample five slots to pin the table's final shape. */
    for (uint32_t i = 0; i < 5; i++) {
        h = hash_add(h, m->key[(i * (SLOTS / 5)) % SLOTS]);
    }
    return h;
}

static void teardown(void *state) {
    ChunkMap *m = state;
    free(m->key);
    free(m->val);
    free(m->insert_keys);
}

const Case chunkmap_case = { "chunkmap", sizeof(ChunkMap), setup, run, teardown };

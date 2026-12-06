/* sort.c — deterministic introsort over 2^19 u64 keys.
 *
 * The reference suite compares each language's standard-library sort; a
 * cross-language checksum needs one algorithm, so every lane uses the same
 * introsort (insertion sort below 16 elements, median-of-three pivot,
 * heapsort fallback past 2*log2(n) depth). The comparison order and the
 * sampling stride are identical everywhere.
 */
#include "voxel.h"

#include <stdlib.h>

enum { KEYS = 1 << 19, SAMPLE_STRIDE = 977 };

typedef struct { uint64_t *keys; uint64_t *initial; } Sort;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Sort *s = state;
    s->keys = xalloc(KEYS * sizeof(uint64_t));
    s->initial = xalloc(KEYS * sizeof(uint64_t));
    Rng rng = { 0x5027 };
    /* Keys are signed-positive in every language: X integers are signed
     * 64-bit, so a full-range u64 would order differently there. Masking the
     * high bit keeps C/Zig/Rust/X orderings identical. */
    for (int i = 0; i < KEYS; i++) s->initial[i] = rng_next(&rng) >> 1;
}

static inline void sift_down(uint64_t *a, int root, int n) {
    for (;;) {
        int child = root * 2 + 1;
        if (child >= n) break;
        if (child + 1 < n && a[child] < a[child + 1]) child++;
        if (a[root] >= a[child]) break;
        uint64_t t = a[root];
        a[root] = a[child];
        a[child] = t;
        root = child;
    }
}

static void heapsort_range(uint64_t *a, int n) {
    for (int i = n / 2 - 1; i >= 0; i--) sift_down(a, i, n);
    for (int end = n - 1; end > 0; end--) {
        uint64_t t = a[0];
        a[0] = a[end];
        a[end] = t;
        sift_down(a, 0, end);
    }
}

static void introsort(uint64_t *a, int n, int depth) {
    while (n > 16) {
        if (depth == 0) {
            heapsort_range(a, n);
            return;
        }
        depth--;
        /* median-of-three pivot into a[n-1]. */
        int mid = n / 2;
        if (a[mid] < a[0]) { uint64_t t = a[mid]; a[mid] = a[0]; a[0] = t; }
        if (a[n - 1] < a[0]) { uint64_t t = a[n - 1]; a[n - 1] = a[0]; a[0] = t; }
        if (a[n - 1] < a[mid]) { uint64_t t = a[n - 1]; a[n - 1] = a[mid]; a[mid] = t; }
        uint64_t pivot = a[mid];
        a[mid] = a[n - 1];
        /* Hoare-style partition around `pivot` at a[n-1]. */
        int i = 0, j = n - 2;
        while (i <= j) {
            while (a[i] < pivot) i++;
            while (j >= 0 && a[j] > pivot) j--;
            if (i <= j) {
                uint64_t t = a[i];
                a[i] = a[j];
                a[j] = t;
                i++;
                j--;
            }
        }
        a[n - 1] = a[i];
        a[i] = pivot;
        /* Recurse into the smaller side, loop on the larger one. */
        int left_n = i;
        int right_n = n - i - 1;
        if (left_n < right_n) {
            introsort(a, left_n, depth);
            a += i + 1;
            n = right_n;
        } else {
            introsort(a + i + 1, right_n, depth);
            n = i;
        }
    }
    for (int i = 1; i < n; i++) {
        uint64_t key = a[i];
        int j = i - 1;
        while (j >= 0 && a[j] > key) {
            a[j + 1] = a[j];
            j--;
        }
        a[j + 1] = key;
    }
}

/* depth = 2 * floor(log2(n)) — same rule in every language. */
static int depth_limit(int n) {
    int d = 0;
    while (n > 1) {
        n >>= 1;
        d++;
    }
    return d * 2;
}

static uint64_t run(void *state) {
    Sort *s = state;
    memcpy(s->keys, s->initial, (size_t)KEYS * sizeof(uint64_t));
    introsort(s->keys, KEYS, depth_limit(KEYS));
    uint64_t h = 0;
    for (int i = 0; i < KEYS; i += SAMPLE_STRIDE) h = hash_add(h, s->keys[i]);
    return hash_add(h, s->keys[KEYS - 1]);
}

static void teardown(void *state) {
    Sort *s = state;
    free(s->keys);
    free(s->initial);
}

const Case sort_case = { "sort", sizeof(Sort), setup, run, teardown };

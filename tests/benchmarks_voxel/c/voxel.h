/* voxel.h — suite contract for the voxel-engine benchmark kernels.
 *
 * Every kernel exposes a `const Case`:
 *
 *   setup(state)   allocates and fills the kernel state; not timed.
 *   run(state)     performs the kernel's work once and returns a uint64
 *                  checksum of its results; this is the timed region.
 *   teardown(state) releases the state.
 *
 * Checksums must be identical in every language and stable across repetitions;
 * floating-point results are folded in by their IEEE-754 bit pattern.
 *
 * Protocol: the process takes `[reps] [warmup] [kernel...]`, runs each
 * selected kernel `warmup + reps` times and prints one line per kernel:
 *
 *   name min_ns median_ns checksum_hex
 *
 * where the times are nanoseconds of the fastest/middle timed repetition.
 */
#ifndef VOXEL_VOXEL_H
#define VOXEL_VOXEL_H

#include <stddef.h>
#include <stdint.h>
#include <string.h>

typedef struct {
    const char *name;
    size_t state_size;
    void (*setup)(void *state);
    uint64_t (*run)(void *state);
    void (*teardown)(void *state);
} Case;

/* One `extern const Case <kernel>_case;` per kernel file. main.c references
 * exactly the one selected at build time (`-DKERNEL=<name>`). */

/* splitmix64 finaliser: the single hash used by every kernel's checksum and
 * random stream, so the numbers agree bit-for-bit across languages. */
static inline uint64_t mix64(uint64_t z) {
    z ^= z >> 30;
    z *= 0xbf58476d1ce4e5b9ull;
    z ^= z >> 27;
    z *= 0x94d049bb133111ebull;
    z ^= z >> 31;
    return z;
}

/* Fold `v` into the running checksum `h`. */
static inline uint64_t hash_add(uint64_t h, uint64_t v) { return mix64(h ^ v); }

/* Counter-based generator: seed -> deterministic sequence. */
typedef struct { uint64_t s; } Rng;

static inline uint64_t rng_next(Rng *r) {
    r->s += 0x9e3779b97f4a7c15ull;
    return mix64(r->s);
}

/* Uniform [0, 1) with 24 fractional bits so the value is exact in f32. */
static inline float rng_unit(Rng *r) {
    return (float)(rng_next(r) >> 40) * (1.0f / 16777216.0f);
}

static inline uint32_t f32_bits(float f) {
    uint32_t u;
    memcpy(&u, &f, sizeof u);
    return u;
}

static inline uint64_t f64_bits(double d) {
    uint64_t u;
    memcpy(&u, &d, sizeof u);
    return u;
}

/* Monotonic nanoseconds (clock.c). Kept identical in spirit to the X
 * runtime's x_now_ns: QPC on Windows, CLOCK_MONOTONIC elsewhere. */
int64_t now_ns(void);

/* Zeroed allocation (alloc.c); kernels allocate in setup only. */
void *xalloc(size_t bytes);
#endif /* VOXEL_VOXEL_H */

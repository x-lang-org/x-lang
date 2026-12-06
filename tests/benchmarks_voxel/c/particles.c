/* particles.c — the engine's particle emitter step: 12 emitters of 2048
 * particles, 6 substeps, curves, collision and sub emitters.
 *
 * Each emitter owns its particles; per substep every live particle advances
 * by its velocity, is pulled by a constant curve (drag and gravity), bounces
 * off a floor plane (losing a fraction of its normal speed) and occasionally
 * spawns a child particle from the remaining emitters' slots. The checksum
 * folds sampled positions and velocities by float bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum {
    EMITTERS = 12,
    PER_EMITTER = 2048,
    PARTICLES = EMITTERS * PER_EMITTER,
    SUBSTEPS = 6,
    MAX_AGE = 120,
};

typedef struct {
    Vec3 pos;
    Vec3 vel;
    int age;
    int alive;
} Particle;

typedef struct {
    Particle *parts; /* EMITTERS * PER_EMITTER */
    double rate;     /* per-emitter spawn rate */
    Vec3 origin;
} Emitters;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Emitters *e = state;
    e->parts = xalloc((size_t)PARTICLES * sizeof(Particle));
    for (int em = 0; em < EMITTERS; em++) {
        for (int i = 0; i < PER_EMITTER; i++) {
            uint64_t h = mix64(((uint64_t)em * PER_EMITTER + (uint64_t)i) ^ 0x73a1);
            Particle *p = &e->parts[em * PER_EMITTER + i];
            p->pos = vec3_make((double)(h & 255) * 0.5,
                               (double)((h >> 8) & 255) * 0.5 + 4.0,
                               (double)((h >> 16) & 255) * 0.5);
            p->vel = vec3_make((double)((h >> 24) & 63) * 0.05 - 1.5,
                               (double)((h >> 30) & 63) * 0.1 + 0.5,
                               (double)((h >> 36) & 63) * 0.05 - 1.5);
            p->age = (int)(h & 63);
            p->alive = 1;
        }
    }
}

/* Constants resolve through a small curve table (same in every language). */
static inline Vec3 curve_accel(int age) {
    double drag = -0.02 * (double)(age & 7);
    return vec3_make(drag, -0.15, drag);
}

static uint64_t run(void *state) {
    Emitters *e = state;
    /* Restore the baseline so repetitions are identical. */
    for (int em = 0; em < EMITTERS; em++) {
        for (int i = 0; i < PER_EMITTER; i++) {
            uint64_t h = mix64(((uint64_t)em * PER_EMITTER + (uint64_t)i) ^ 0x73a1);
            Particle *p = &e->parts[em * PER_EMITTER + i];
            p->pos = vec3_make((double)(h & 255) * 0.5,
                               (double)((h >> 8) & 255) * 0.5 + 4.0,
                               (double)((h >> 16) & 255) * 0.5);
            p->vel = vec3_make((double)((h >> 24) & 63) * 0.05 - 1.5,
                               (double)((h >> 30) & 63) * 0.1 + 0.5,
                               (double)((h >> 36) & 63) * 0.05 - 1.5);
            p->age = (int)(h & 63);
            p->alive = 1;
        }
    }
    uint64_t h = 0;
    for (int sub = 0; sub < SUBSTEPS; sub++) {
        for (int em = 0; em < EMITTERS; em++) {
            Particle *base = &e->parts[em * PER_EMITTER];
            for (int i = 0; i < PER_EMITTER; i++) {
                Particle *p = &base[i];
                if (!p->alive) continue;
                Vec3 a = curve_accel(p->age);
                p->vel = vec3_add(p->vel, a);
                p->pos = vec3_add(p->pos, p->vel);
                if (p->pos.y < 0.0) {
                    p->pos.y = 0.0;
                    p->vel.y = -p->vel.y * 0.4;
                }
                p->age++;
                if (p->age > MAX_AGE) {
                    p->alive = 0;
                    /* Sub emitter: respawn the slot as a child with a
                     * deterministic offset from the parent's last position. */
                    Particle *child = &base[(i * 7 + sub) % PER_EMITTER];
                    if (child->alive) {
                        Vec3 self = vec3_make(p->pos.x, p->pos.y + 0.5, p->pos.z);
                        child->vel = vec3_add(child->vel, vec3_scale(self, 0.01));
                    }
                }
            }
        }
        /* Fold the per-substep aggregate of each emitter: sampled particle
         * positions and the live count. */
        for (int em = 0; em < EMITTERS; em++) {
            Particle *base = &e->parts[em * PER_EMITTER];
            int live = 0;
            for (int i = 0; i < PER_EMITTER; i++) {
                if (base[i].alive) live++;
            }
            h = hash_add(h, (uint64_t)live);
            const Particle *s = &base[(sub * 341 + em) % PER_EMITTER];
            h = hash_add(h, f64_bits(s->pos.y));
            h = hash_add(h, f64_bits(s->vel.x));
        }
    }
    return h;
}

static void teardown(void *state) {
    Emitters *e = state;
    free(e->parts);
}

const Case particles_case = { "particles", sizeof(Emitters), setup, run, teardown };

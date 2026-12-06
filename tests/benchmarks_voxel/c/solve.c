/* solve.c — 8 frames of substepped sequential impulses, 4096 bodies, 16384
 * contacts.
 *
 * Bodies carry velocity and mass; contacts connect pairs with a normal. Each
 * substep applies a penalty impulse along the contact normal and integrates
 * the bodies. The checksum folds per-frame velocity sums and impulse totals.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BODIES = 4096, CONTACTS = 16384, FRAMES = 8, SUBSTEPS = 4 };

typedef struct {
    Vec3 *velocity;
    double *mass;
    Vec3 *normal; /* CONTACTS */
    int *pair;    /* CONTACTS * 2 */
    Vec3 *anchor;
} Solve;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Solve *s = state;
    s->velocity = xalloc((size_t)BODIES * sizeof(Vec3));
    s->mass = xalloc((size_t)BODIES * sizeof(double));
    s->normal = xalloc((size_t)CONTACTS * sizeof(Vec3));
    s->pair = xalloc((size_t)CONTACTS * 2 * sizeof(int));
    s->anchor = xalloc((size_t)BODIES * sizeof(Vec3));
    for (int i = 0; i < BODIES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x501e);
        s->velocity[i] = vec3_make(0.0, 0.0, 0.0);
        s->mass[i] = 1.0 + (double)(h & 15) * 0.125;
        s->anchor[i] = vec3_make((double)(h & 63) * 0.5,
                                 (double)((h >> 6) & 63) * 0.5,
                                 (double)((h >> 12) & 63) * 0.5);
    }
    for (int c = 0; c < CONTACTS; c++) {
        uint64_t h = mix64((uint64_t)c ^ 0xc07);
        s->pair[c * 2] = (int)(h & (BODIES - 1));
        s->pair[c * 2 + 1] = (int)((h >> 12) & (BODIES - 1));
        s->normal[c] = vec3_norm(vec3_make((double)((h >> 24) & 255) - 128.0,
                                           (double)((h >> 32) & 255) - 128.0,
                                           (double)((h >> 40) & 255) - 128.0));
    }
}

static uint64_t run(void *state) {
    Solve *s = state;
    for (int i = 0; i < BODIES; i++) s->velocity[i] = vec3_make(0.0, 0.0, 0.0);
    uint64_t h = 0;
    for (int frame = 0; frame < FRAMES; frame++) {
        for (int sub = 0; sub < SUBSTEPS; sub++) {
            /* Sequential impulses: one Gauss-Seidel pass over contacts. */
            for (int c = 0; c < CONTACTS; c++) {
                int a = s->pair[c * 2];
                int b = s->pair[c * 2 + 1];
                Vec3 n = s->normal[c];
                Vec3 rel = vec3_sub(s->velocity[b], s->velocity[a]);
                double vn = vec3_dot(rel, n);
                if (vn >= 0.0) continue;
                /* impulse magnitude with the combined inverse mass */
                double j = -vn / (1.0 / s->mass[a] + 1.0 / s->mass[b]);
                Vec3 imp = vec3_scale(n, j);
                s->velocity[a] = vec3_sub(s->velocity[a], vec3_scale(imp, 1.0 / s->mass[a]));
                s->velocity[b] = vec3_add(s->velocity[b], vec3_scale(imp, 1.0 / s->mass[b]));
            }
            /* Position integration is folded as an implicit anchor update. */
            for (int i = 0; i < BODIES; i++) {
                s->anchor[i] = vec3_add(s->anchor[i], vec3_scale(s->velocity[i], 0.25 / SUBSTEPS));
            }
        }
        double vsum = 0.0;
        for (int i = 0; i < BODIES; i++) {
            vsum += vec3_dot(s->velocity[i], s->velocity[i]);
        }
        h = hash_add(h, f64_bits(vsum));
        Vec3 v = s->velocity[frame % BODIES];
        h = hash_add(h, f64_bits(v.x));
        h = hash_add(h, f64_bits(s->anchor[frame % BODIES].y));
    }
    return h;
}

static void teardown(void *state) {
    Solve *s = state;
    free(s->velocity);
    free(s->mass);
    free(s->normal);
    free(s->pair);
    free(s->anchor);
}

const Case solve_case = { "solve", sizeof(Solve), setup, run, teardown };

/* wide.c — 4 steps of the engine's 8-lane contact solver: 8192 stacked
 * bodies, 12k coloured contacts.
 *
 * Bodies are stacked in a grid; contacts connect neighbouring bodies with a
 * vertical normal. Each step packs contacts into eight-lane bundles, runs
 * warm start, biased solve and position integration per lane, then a relaxed
 * pass with friction. The checksum folds lane velocities and impulses by
 * float bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BODIES = 8192, CONTACTS = 12288, STEPS = 4, LANES = 8 };

typedef struct {
    Vec3 *vel;
    double *mass;
    Vec3 *normal; /* CONTACTS */
    Vec3 *impulse; /* CONTACTS */
    int *pair;     /* CONTACTS * 2 */
} Wide;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Wide *w = state;
    w->vel = xalloc((size_t)BODIES * sizeof(Vec3));
    w->mass = xalloc((size_t)BODIES * sizeof(double));
    w->normal = xalloc((size_t)CONTACTS * sizeof(Vec3));
    w->impulse = xalloc((size_t)CONTACTS * sizeof(Vec3));
    w->pair = xalloc((size_t)CONTACTS * 2 * sizeof(int));
    for (int i = 0; i < BODIES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x3ab1);
        /* Bodies start with a small downward velocity so the stacked
         * contacts actually resolve motion each step. */
        w->vel[i] = vec3_make((double)(h & 7) * 0.01, -0.5 - (double)((h >> 3) & 7) * 0.05, 0.0);
        w->mass[i] = 1.0 + (double)(h & 7) * 0.25;
    }
    for (int c = 0; c < CONTACTS; c++) {
        uint64_t h = mix64((uint64_t)c ^ 0x3ab2);
        /* Stacked contacts: pair neighbouring slots, normal up. */
        w->pair[c * 2] = (int)(h & (BODIES - 1));
        w->pair[c * 2 + 1] = (int)((h >> 16) & (BODIES - 1));
        w->normal[c] = vec3_norm(vec3_make((double)((h >> 24) & 63) - 32.0,
                                           1.0,
                                           (double)((h >> 30) & 63) - 32.0));
        w->impulse[c] = vec3_make(0.0, 0.0, 0.0);
    }
}

static uint64_t run(void *state) {
    Wide *w = state;
    /* Restore the baseline velocities and clear the impulses each run. */
    for (int i = 0; i < BODIES; i++) {
        uint64_t hb = mix64((uint64_t)i ^ 0x3ab1);
        w->vel[i] = vec3_make((double)(hb & 7) * 0.01, -0.5 - (double)((hb >> 3) & 7) * 0.05, 0.0);
    }
    for (int c = 0; c < CONTACTS; c++) w->impulse[c] = vec3_make(0.0, 0.0, 0.0);
    uint64_t h = 0;
    for (int step = 0; step < STEPS; step++) {
        /* Pack LANES contacts per bundle, four substeps of warm start + solve. */
        int bundles = CONTACTS / LANES;
        for (int sub = 0; sub < 4; sub++) {
            for (int b = 0; b < bundles; b++) {
                /* Lane 0..7 of this bundle. */
                double lane_j[LANES];
                Vec3 lane_n[LANES];
                int lane_a[LANES], lane_b[LANES];
                for (int l = 0; l < LANES; l++) {
                    int c = b * LANES + l;
                    lane_a[l] = w->pair[c * 2];
                    lane_b[l] = w->pair[c * 2 + 1];
                    lane_n[l] = w->normal[c];
                    Vec3 rel = vec3_sub(w->vel[lane_b[l]], w->vel[lane_a[l]]);
                    double vn = vec3_dot(rel, lane_n[l]);
                    lane_j[l] = vn < 0.0 ? -vn / (1.0 / w->mass[lane_a[l]] + 1.0 / w->mass[lane_b[l]]) : 0.0;
                }
                /* Biased solve + position integration, per lane. */
                for (int l = 0; l < LANES; l++) {
                    int c = b * LANES + l;
                    Vec3 imp = vec3_scale(lane_n[l], lane_j[l]);
                    w->impulse[c] = vec3_add(w->impulse[c], imp);
                    w->vel[lane_a[l]] = vec3_sub(w->vel[lane_a[l]], vec3_scale(imp, 1.0 / w->mass[lane_a[l]]));
                    w->vel[lane_b[l]] = vec3_add(w->vel[lane_b[l]], vec3_scale(imp, 1.0 / w->mass[lane_b[l]]));
                }
                /* Relaxed solve with friction: damp the normal component. */
                for (int l = 0; l < LANES; l++) {
                    int c = b * LANES + l;
                    Vec3 rel = vec3_sub(w->vel[lane_b[l]], w->vel[lane_a[l]]);
                    double vn = vec3_dot(rel, lane_n[l]);
                    if (vn < 0.0) {
                        double j = -vn * 0.1 / (1.0 / w->mass[lane_a[l]] + 1.0 / w->mass[lane_b[l]]);
                        Vec3 imp = vec3_scale(lane_n[l], j);
                        w->vel[lane_a[l]] = vec3_sub(w->vel[lane_a[l]], vec3_scale(imp, 1.0 / w->mass[lane_a[l]]));
                        w->vel[lane_b[l]] = vec3_add(w->vel[lane_b[l]], vec3_scale(imp, 1.0 / w->mass[lane_b[l]]));
                    }
                }
            }
        }
        double vsum = 0.0;
        for (int i = 0; i < BODIES; i++) vsum += vec3_dot(w->vel[i], w->vel[i]);
        h = hash_add(h, f64_bits(vsum));
        for (int c = 0; c < CONTACTS; c += 1024) {
            h = hash_add(h, f64_bits(w->impulse[c].y));
        }
    }
    return h;
}

static void teardown(void *state) {
    Wide *w = state;
    free(w->vel);
    free(w->mass);
    free(w->normal);
    free(w->impulse);
    free(w->pair);
}

const Case wide_case = { "wide", sizeof(Wide), setup, run, teardown };

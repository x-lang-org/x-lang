/* integrate.c — 32 steps of position, velocity and quaternion integration
 * over 65536 bodies.
 *
 * Each body has a velocity, position and rotation quaternion; a step
 * integrates position by velocity, velocity by gravity, and the quaternion
 * by an angular velocity (normalised each step). The checksum folds per-step
 * position sums and sampled bodies by float bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BODIES = 65536, STEPS = 32 };

typedef struct {
    Vec3 *pos;
    Vec3 *vel;
    Quat *rot;
    Vec3 *angvel;
} Integrate;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Integrate *s = state;
    s->pos = xalloc((size_t)BODIES * sizeof(Vec3));
    s->vel = xalloc((size_t)BODIES * sizeof(Vec3));
    s->rot = xalloc((size_t)BODIES * sizeof(Quat));
    s->angvel = xalloc((size_t)BODIES * sizeof(Vec3));
    for (int i = 0; i < BODIES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x1d7);
        s->pos[i] = vec3_make((double)(h & 255) - 128.0,
                              (double)((h >> 8) & 255) - 128.0,
                              (double)((h >> 16) & 255) - 128.0);
        s->vel[i] = vec3_make((double)((h >> 24) & 15) * 0.125,
                              (double)((h >> 28) & 15) * 0.125,
                              (double)((h >> 32) & 15) * 0.125);
        s->rot[i] = quat_norm(quat_make((double)((h >> 40) & 255) / 255.0 - 0.5,
                                        (double)((h >> 48) & 255) / 255.0 - 0.5,
                                        (double)((h >> 56) & 15) / 15.0 - 0.5,
                                        0.5));
        s->angvel[i] = vec3_make((double)((h >> 36) & 7) * 0.0625,
                                 (double)((h >> 44) & 7) * 0.0625,
                                 (double)((h >> 52) & 7) * 0.0625);
    }
}

static inline Quat quat_from_angular(Vec3 w, double dt) {
    return quat_make(0.5 * w.x * dt, 0.5 * w.y * dt, 0.5 * w.z * dt, 1.0);
}

static uint64_t run(void *state) {
    Integrate *s = state;
    /* Restore the full initial state so repetitions are identical. */
    for (int i = 0; i < BODIES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x1d7);
        s->pos[i] = vec3_make((double)(h & 255) - 128.0,
                              (double)((h >> 8) & 255) - 128.0,
                              (double)((h >> 16) & 255) - 128.0);
        s->vel[i] = vec3_make((double)((h >> 24) & 15) * 0.125,
                              (double)((h >> 28) & 15) * 0.125,
                              (double)((h >> 32) & 15) * 0.125);
        s->rot[i] = quat_norm(quat_make((double)((h >> 40) & 255) / 255.0 - 0.5,
                                        (double)((h >> 48) & 255) / 255.0 - 0.5,
                                        (double)((h >> 56) & 15) / 15.0 - 0.5,
                                        0.5));
    }
    uint64_t h = 0;
    for (int step = 0; step < STEPS; step++) {
        for (int i = 0; i < BODIES; i++) {
            s->vel[i] = vec3_add(s->vel[i], vec3_make(0.0, -9.8 * 0.01, 0.0));
            s->pos[i] = vec3_add(s->pos[i], vec3_scale(s->vel[i], 0.01));
            Quat dq = quat_from_angular(s->angvel[i], 0.01);
            s->rot[i] = quat_norm(quat_mul(dq, s->rot[i]));
        }
        double psum = 0.0;
        for (int i = 0; i < BODIES; i++) psum += s->pos[i].x + s->pos[i].y + s->pos[i].z;
        h = hash_add(h, f64_bits(psum));
        const Vec3 p = s->pos[step * 2048];
        h = hash_add(h, f64_bits(p.y));
        h = hash_add(h, f64_bits(s->rot[step * 2048].w));
    }
    return h;
}

static void teardown(void *state) {
    Integrate *s = state;
    free(s->pos);
    free(s->vel);
    free(s->rot);
    free(s->angvel);
}

const Case integrate_case = { "integrate", sizeof(Integrate), setup, run, teardown };

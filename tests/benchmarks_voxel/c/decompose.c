/* decompose.c — basis from rotation and scale, then scale, rotation, inverse
 * and rotate back, 262144 times.
 *
 * Each body has a rotation quaternion and a scale vector. The kernel builds a
 * basis from them, scales the rows, inverts the scaled basis (orthonormal
 * rotation plus per-axis scale) and rotates sample points back. The checksum
 * folds the reconstructed points and the basis diagonal.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BODIES = 262144 };

typedef struct {
    Quat *rot;
    Vec3 *scale;
} Decompose;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Decompose *d = state;
    d->rot = xalloc((size_t)BODIES * sizeof(Quat));
    d->scale = xalloc((size_t)BODIES * sizeof(Vec3));
    for (int i = 0; i < BODIES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0xdec0);
        d->rot[i] = quat_norm(quat_make((double)(h & 255) / 255.0 - 0.5,
                                        (double)((h >> 8) & 255) / 255.0 - 0.5,
                                        (double)((h >> 16) & 255) / 255.0 - 0.5,
                                        0.5));
        d->scale[i] = vec3_make(0.5 + (double)((h >> 24) & 63) * 0.25,
                                0.5 + (double)((h >> 30) & 63) * 0.25,
                                0.5 + (double)((h >> 36) & 63) * 0.25);
    }
}

static uint64_t run(void *state) {
    Decompose *d = state;
    uint64_t h = 0;
    for (int i = 0; i < BODIES; i++) {
        Basis b = basis_from_quat(d->rot[i]);
        Vec3 s = d->scale[i];
        /* Scaled basis rows. */
        Basis sb = b;
        sb.x = vec3_scale(b.x, s.x);
        sb.y = vec3_scale(b.y, s.y);
        sb.z = vec3_scale(b.z, s.z);
        /* Inverse of rotation+scale: rows reciprocated, then transposed. */
        Basis inv;
        inv.x = vec3_make(sb.x.x / (s.x * s.x), sb.y.x / (s.y * s.y), sb.z.x / (s.z * s.z));
        inv.y = vec3_make(sb.x.y / (s.x * s.x), sb.y.y / (s.y * s.y), sb.z.y / (s.z * s.z));
        inv.z = vec3_make(sb.x.z / (s.x * s.x), sb.y.z / (s.y * s.y), sb.z.z / (s.z * s.z));
        /* Rotate a fixed sample point through the scaled basis and back. */
        Vec3 p = vec3_make(1.0, 2.0, 3.0);
        Vec3 q = basis_mul_vec(sb, p);
        Vec3 r = basis_mul_vec(inv, q);
        h = hash_add(h, f64_bits(q.x));
        h = hash_add(h, f64_bits(q.y));
        h = hash_add(h, f64_bits(q.z));
        h = hash_add(h, f64_bits(r.x));
        h = hash_add(h, f64_bits(r.y));
        h = hash_add(h, f64_bits(r.z));
        h = hash_add(h, f64_bits(sb.x.x));
        h = hash_add(h, f64_bits(sb.y.y));
        h = hash_add(h, f64_bits(sb.z.z));
    }
    return h;
}

static void teardown(void *state) {
    Decompose *d = state;
    free(d->rot);
    free(d->scale);
}

const Case decompose_case = { "decompose", sizeof(Decompose), setup, run, teardown };

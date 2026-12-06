/* raycast.c — closest hit of 1024 rays against 1024 oriented boxes with the
 * engine's slab test.
 *
 * Every box has a half-extent vector and a rotation basis; rays start at
 * deterministic origins and directions. The slab test intersects the ray with
 * each box's local AABB and the nearest positive hit wins. The checksum folds
 * hit/miss counts, the hit box index and the hit distance.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BOXES = 1024, RAYS = 1024 };

typedef struct {
    Vec3 *centre;
    Vec3 *half;
    Basis *basis;
} Raycast;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Raycast *r = state;
    r->centre = xalloc((size_t)BOXES * sizeof(Vec3));
    r->half = xalloc((size_t)BOXES * sizeof(Vec3));
    r->basis = xalloc((size_t)BOXES * sizeof(Basis));
    for (int i = 0; i < BOXES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x5ab7);
        r->centre[i] = vec3_make((double)(h & 255) * 0.5 - 64.0,
                                 (double)((h >> 8) & 255) * 0.5 - 64.0,
                                 (double)((h >> 16) & 255) * 0.5 - 64.0);
        r->half[i] = vec3_make(0.5 + (double)((h >> 24) & 63) * 0.25,
                               0.5 + (double)((h >> 30) & 63) * 0.25,
                               0.5 + (double)((h >> 36) & 63) * 0.25);
        Quat q = quat_norm(quat_make((double)((h >> 42) & 63) / 63.0 - 0.5,
                                     (double)((h >> 48) & 63) / 63.0 - 0.5,
                                     (double)((h >> 54) & 63) / 63.0 - 0.5,
                                     0.75));
        r->basis[i] = basis_from_quat(q);
    }
}

/* Slab test in the box's local frame: origin and direction transformed by the
 * box's inverse basis, and the box reduced to [-half, +half]. */
static int slab_hit(Vec3 origin, Vec3 dir, Vec3 centre, Vec3 half, Basis basis, double *t_hit) {
    /* Local ray: translate to the box centre, then rotate by the transpose
     * of the orthonormal basis (its inverse). */
    Vec3 o = vec3_sub(origin, centre);
    Vec3 lo = vec3_make(basis.x.x * o.x + basis.y.x * o.y + basis.z.x * o.z,
                        basis.x.y * o.x + basis.y.y * o.y + basis.z.y * o.z,
                        basis.x.z * o.x + basis.y.z * o.y + basis.z.z * o.z);
    Vec3 ld = vec3_make(basis.x.x * dir.x + basis.y.x * dir.y + basis.z.x * dir.z,
                        basis.x.y * dir.x + basis.y.y * dir.y + basis.z.y * dir.z,
                        basis.x.z * dir.x + basis.y.z * dir.y + basis.z.z * dir.z);
    double tmin = -1e30, tmax = 1e30;
    for (int axis = 0; axis < 3; axis++) {
        double d = axis == 0 ? ld.x : (axis == 1 ? ld.y : ld.z);
        double o_axis = axis == 0 ? lo.x : (axis == 1 ? lo.y : lo.z);
        double h = axis == 0 ? half.x : (axis == 1 ? half.y : half.z);
        if (d > -1e-9 && d < 1e-9) {
            if (o_axis < -h || o_axis > h) return 0;
        } else {
            double t1 = (-h - o_axis) / d;
            double t2 = (h - o_axis) / d;
            if (t1 > t2) {
                double tmp = t1;
                t1 = t2;
                t2 = tmp;
            }
            if (t1 > tmin) tmin = t1;
            if (t2 < tmax) tmax = t2;
            if (tmin > tmax) return 0;
        }
    }
    if (tmax < 0.0) return 0;
    *t_hit = tmin < 0.0 ? 0.0 : tmin;
    return 1;
}

static uint64_t run(void *state) {
    Raycast *r = state;
    uint64_t h = 0;
    uint32_t hits = 0, misses = 0;
    for (int i = 0; i < RAYS; i++) {
        uint64_t hh = mix64((uint64_t)i ^ 0x9e5);
        Vec3 origin = vec3_make((double)(hh & 255) - 128.0,
                                (double)((hh >> 8) & 255) - 128.0,
                                (double)((hh >> 16) & 255) - 128.0);
        Vec3 dir = vec3_norm(vec3_make((double)((hh >> 24) & 255) - 128.0,
                                       (double)((hh >> 32) & 255) - 128.0,
                                       (double)((hh >> 40) & 255) - 128.0));
        double best = 1e30;
        int best_idx = -1;
        for (int b = 0; b < BOXES; b++) {
            double t;
            if (slab_hit(origin, dir, r->centre[b], r->half[b], r->basis[b], &t) && t < best) {
                best = t;
                best_idx = b;
            }
        }
        if (best_idx >= 0) {
            hits++;
            h = hash_add(h, ((uint64_t)best_idx << 32) | (uint64_t)i);
            h = hash_add(h, f64_bits(best));
        } else {
            misses++;
        }
    }
    return hash_add(h, ((uint64_t)hits << 32) | misses);
}

static void teardown(void *state) {
    Raycast *r = state;
    free(r->centre);
    free(r->half);
    free(r->basis);
}

const Case raycast_case = { "raycast", sizeof(Raycast), setup, run, teardown };

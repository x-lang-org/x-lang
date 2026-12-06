/* transform.c — 8 frames of scene-graph propagation over 65536 nodes: rotate,
 * compose, model-view-projection.
 *
 * Each node stores a local rotation (quaternion), translation and scale, plus
 * a parent index (-1 for roots). A frame updates world transforms from the
 * local ones and folds the model-view-projection product of each world
 * matrix into the checksum by double bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { NODES = 65536, FRAMES = 8 };

typedef struct {
    Quat *rot;
    Vec3 *trans;
    double *scale;
    int *parent;
    Mat4 *world;
    Quat *base_rot;
} Transform;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Transform *t = state;
    t->rot = xalloc((size_t)NODES * sizeof(Quat));
    t->trans = xalloc((size_t)NODES * sizeof(Vec3));
    t->scale = xalloc((size_t)NODES * sizeof(double));
    t->parent = xalloc((size_t)NODES * sizeof(int));
    t->world = xalloc((size_t)NODES * sizeof(Mat4));
    t->base_rot = xalloc((size_t)NODES * sizeof(Quat));
    for (int i = 0; i < NODES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x7fa3);
        t->rot[i] = quat_norm(quat_make((double)(h & 255) / 255.0 - 0.5,
                                        (double)((h >> 8) & 255) / 255.0 - 0.5,
                                        (double)((h >> 16) & 255) / 255.0 - 0.5,
                                        (double)((h >> 24) & 255) / 255.0 - 0.5));
        t->trans[i] = vec3_make((double)((h >> 32) & 255) - 128.0,
                                (double)((h >> 40) & 255) - 128.0,
                                (double)((h >> 48) & 255) - 128.0);
        t->scale[i] = 1.0 + (double)(h >> 56) / 64.0;
        /* Parents point to earlier nodes, forming chains; every 16th root. */
        t->parent[i] = (i % 16 == 0) ? -1 : (i - (i % 16) + (i % 4));
        if (t->parent[i] >= i) t->parent[i] = -1;
    }
    for (int i = 0; i < NODES; i++) t->base_rot[i] = t->rot[i];
}

static inline Mat4 node_matrix(const Quat *rot, const Vec3 *trans, const double *scale) {
    Basis b = basis_from_quat(*rot);
    Mat4 m = mat4_identity();
    m.m[0][0] = b.x.x * *scale; m.m[1][1] = b.y.y * *scale; m.m[2][2] = b.z.z * *scale;
    m.m[0][1] = b.x.y * *scale; m.m[0][2] = b.x.z * *scale;
    m.m[1][0] = b.y.x * *scale; m.m[1][2] = b.y.z * *scale;
    m.m[2][0] = b.z.x * *scale; m.m[2][1] = b.z.y * *scale;
    m.m[3][0] = trans->x;
    m.m[3][1] = trans->y;
    m.m[3][2] = trans->z;
    return m;
}

static uint64_t run(void *state) {
    Transform *t = state;
    /* View-projection, constant across frames. */
    /* Restore the baseline rotations so repetitions are identical. */
    for (int i = 0; i < NODES; i++) t->rot[i] = t->base_rot[i];
    Vec3 eye = vec3_make(0.0, 32.0, 96.0);
    Mat4 view = mat4_look_at(eye, vec3_make(0.0, 0.0, 0.0), vec3_make(0.0, 1.0, 0.0));
    Mat4 proj = mat4_perspective(16.0 / 9.0, 0.875000);
    Mat4 vp = mat4_mul(proj, view);

    uint64_t h = 0;
    for (int frame = 0; frame < FRAMES; frame++) {
        /* World transforms: parents are always earlier, so one pass works. */
        for (int i = 0; i < NODES; i++) {
            Mat4 local = node_matrix(&t->rot[i], &t->trans[i], &t->scale[i]);
            if (t->parent[i] < 0) {
                t->world[i] = local;
            } else {
                t->world[i] = mat4_mul(local, t->world[t->parent[i]]);
            }
        }
        /* Fold the MVP product of every 256th node. */
        for (int i = 0; i < NODES; i += 256) {
            Mat4 mvp = mat4_mul(t->world[i], vp);
            h = hash_add(h, f64_bits(mvp.m[0][0]));
            h = hash_add(h, f64_bits(mvp.m[1][1]));
            h = hash_add(h, f64_bits(mvp.m[2][2]));
            h = hash_add(h, f64_bits(mvp.m[3][3]));
        }
        /* Advance the roots' rotations so frames differ deterministically. */
        for (int i = 0; i < NODES; i += 16) {
            t->rot[i] = quat_norm(quat_mul(t->rot[i], quat_make(0.001, 0.002, 0.003, 0.9999)));
        }
    }
    return h;
}

static void teardown(void *state) {
    Transform *t = state;
    free(t->rot);
    free(t->trans);
    free(t->scale);
    free(t->parent);
    free(t->world);
    free(t->base_rot);
}

const Case transform_case = { "transform", sizeof(Transform), setup, run, teardown };

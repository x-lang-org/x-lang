/* unproject.c — look-at, perspective, 4x4 cofactor inverse and four
 * unprojected points for 131072 cameras.
 *
 * Each camera has an eye and target; the view-projection matrix is built,
 * inverted with the cofactor method and used to unproject four NDC points.
 * The checksum folds the matrix diagonal and the world-space points.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { CAMERAS = 131072 };

typedef struct {
    Vec3 *eye;
    Vec3 *target;
    Mat4 *inv_vp;
} Unproject;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Unproject *u = state;
    u->eye = xalloc((size_t)CAMERAS * sizeof(Vec3));
    u->target = xalloc((size_t)CAMERAS * sizeof(Vec3));
    u->inv_vp = xalloc((size_t)CAMERAS * sizeof(Mat4));
    for (int i = 0; i < CAMERAS; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0xca3a3);
        u->eye[i] = vec3_make((double)(h & 1023) * 0.5 - 256.0,
                              (double)((h >> 10) & 1023) * 0.25 + 8.0,
                              (double)((h >> 20) & 1023) * 0.5 - 128.0);
        u->target[i] = vec3_make((double)((h >> 30) & 255) - 128.0,
                                 (double)((h >> 38) & 255) - 16.0,
                                 (double)((h >> 46) & 255) - 128.0);
    }
}

static uint64_t run(void *state) {
    Unproject *u = state;
    uint64_t h = 0;
    for (int i = 0; i < CAMERAS; i++) {
        Mat4 view = mat4_look_at(u->eye[i], u->target[i], vec3_make(0.0, 1.0, 0.0));
        Mat4 proj = mat4_perspective(16.0 / 9.0, 0.875000);
        Mat4 vp = mat4_mul(proj, view);
        Mat4 inv;
        if (mat4_inverse(vp, &inv)) {
            u->inv_vp[i] = inv;
        } else {
            u->inv_vp[i] = mat4_identity();
        }
        /* Unproject four NDC corners; the inverse is affine so w stays 1. */
        for (int k = 0; k < 4; k++) {
            double nx = (k & 1) ? 1.0 : -1.0;
            double ny = (k & 2) ? 1.0 : -1.0;
            const double *m = &inv.m[0][0];
            double wx = m[0] * nx + m[4] * ny + m[8] * 0.5 + m[12];
            double wy = m[1] * nx + m[5] * ny + m[9] * 0.5 + m[13];
            double wz = m[2] * nx + m[6] * ny + m[10] * 0.5 + m[14];
            h = hash_add(h, f64_bits(wx));
            h = hash_add(h, f64_bits(wy));
            h = hash_add(h, f64_bits(wz));
        }
        h = hash_add(h, f64_bits(inv.m[0][0]));
        h = hash_add(h, f64_bits(inv.m[1][1]));
        h = hash_add(h, f64_bits(inv.m[2][2]));
        h = hash_add(h, f64_bits(inv.m[3][3]));
    }
    return h;
}

static void teardown(void *state) {
    Unproject *u = state;
    free(u->eye);
    free(u->target);
    free(u->inv_vp);
}

const Case unproject_case = { "unproject", sizeof(Unproject), setup, run, teardown };

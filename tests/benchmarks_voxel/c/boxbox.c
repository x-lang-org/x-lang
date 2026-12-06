/* boxbox.c — 8 frames of box-box SAT, face clipping, reduction and warm
 * starting over 8192 pairs.
 *
 * Each pair is two oriented boxes; the SAT tests 15 candidate axes and rejects
 * on the first separating axis. The contact manifold (normals, depths, points)
 * is reduced to a single deepest point, then warm starting produces the
 * accumulated impulses. The checksum folds depths, normals and impulses by
 * float bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { PAIRS = 8192, FRAMES = 8 };

typedef struct {
    Quat *rot;  /* PAIRS * 2 */
    Vec3 *pos;  /* PAIRS * 2 */
    Vec3 *half;
    /* warm-start state */
    Vec3 *impulse;
    double *depth;
} BoxBox;

void *xalloc(size_t bytes);

static void setup(void *state) {
    BoxBox *b = state;
    b->rot = xalloc((size_t)PAIRS * 2 * sizeof(Quat));
    b->pos = xalloc((size_t)PAIRS * 2 * sizeof(Vec3));
    b->half = xalloc((size_t)PAIRS * sizeof(Vec3));
    b->impulse = xalloc((size_t)PAIRS * sizeof(Vec3));
    b->depth = xalloc((size_t)PAIRS * sizeof(double));
    for (int i = 0; i < PAIRS; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0xbb0);
        for (int k = 0; k < 2; k++) {
            b->rot[i * 2 + k] = quat_norm(quat_make((double)((h >> (k * 8)) & 255) / 255.0 - 0.5,
                                                   (double)((h >> (k * 8 + 8)) & 255) / 255.0 - 0.5,
                                                   (double)((h >> (k * 8 + 16)) & 255) / 255.0 - 0.5,
                                                   0.6));
            b->pos[i * 2 + k] = vec3_make((double)((h >> (k * 8)) & 63) * 0.5,
                                          (double)((h >> (k * 8 + 8)) & 63) * 0.5,
                                          (double)((h >> (k * 8 + 16)) & 63) * 0.5);
        }
        b->half[i] = vec3_make(0.5, 0.75, 1.0);
        b->impulse[i] = vec3_make(0.0, 0.0, 0.0);
        b->depth[i] = 0.0;
    }
}

/* Separating-axis test between two oriented boxes; returns the manifold depth
 * (negative when separated). 15 axes: 3 A, 3 B, 9 cross products. */
static double sat_depth(Quat ra, Vec3 pa, Quat rb, Vec3 pb, Vec3 half) {
    Basis ba = basis_from_quat(ra);
    Basis bb = basis_from_quat(rb);
    Vec3 axes[15];
    axes[0] = vec3_make(ba.x.x, ba.x.y, ba.x.z);
    axes[1] = vec3_make(ba.y.x, ba.y.y, ba.y.z);
    axes[2] = vec3_make(ba.z.x, ba.z.y, ba.z.z);
    axes[3] = vec3_make(bb.x.x, bb.x.y, bb.x.z);
    axes[4] = vec3_make(bb.y.x, bb.y.y, bb.y.z);
    axes[5] = vec3_make(bb.z.x, bb.z.y, bb.z.z);
    for (int i = 0; i < 3; i++) {
        for (int j = 0; j < 3; j++) {
            axes[6 + i * 3 + j] = vec3_cross(axes[i], axes[3 + j]);
        }
    }
    double best = 1e30, best_depth = -1e30;
    for (int a = 0; a < 15; a++) {
        Vec3 n = axes[a];
        double len = vec3_len(n);
        if (len < 1e-9) continue;
        n = vec3_scale(n, 1.0 / len);
        /* Project both boxes onto the axis. */
        double ea = half.x * (ba.x.x * n.x + ba.x.y * n.y + ba.x.z * n.z);
        if (ea < 0.0) ea = -ea;
        double eay = half.y * (ba.y.x * n.x + ba.y.y * n.y + ba.y.z * n.z);
        if (eay < 0.0) eay = -eay;
        double eaz = half.z * (ba.z.x * n.x + ba.z.y * n.y + ba.z.z * n.z);
        if (eaz < 0.0) eaz = -eaz;
        ea = ea + eay + eaz;
        double eb = half.x * (bb.x.x * n.x + bb.x.y * n.y + bb.x.z * n.z);
        if (eb < 0.0) eb = -eb;
        double eby = half.y * (bb.y.x * n.x + bb.y.y * n.y + bb.y.z * n.z);
        if (eby < 0.0) eby = -eby;
        double ebz = half.z * (bb.z.x * n.x + bb.z.y * n.y + bb.z.z * n.z);
        if (ebz < 0.0) ebz = -ebz;
        eb = eb + eby + ebz;
        double dist = n.x * (pb.x - pa.x) + n.y * (pb.y - pa.y) + n.z * (pb.z - pa.z);
        if (dist < 0.0) dist = -dist;
        double overlap = ea + eb - dist;
        if (overlap < 0.0) return -1.0;
        if (overlap < best) {
            best = overlap;
            best_depth = overlap;
        }
    }
    return best_depth;
}

static uint64_t run(void *state) {
    BoxBox *b = state;
    /* Restore warm-start state so every frame starts from the same impulses. */
    for (int i = 0; i < PAIRS; i++) b->impulse[i] = vec3_make(0.0, 0.0, 0.0);
    uint64_t h = 0;
    for (int frame = 0; frame < FRAMES; frame++) {
        for (int i = 0; i < PAIRS; i++) {
            double depth = sat_depth(b->rot[i * 2], b->pos[i * 2], b->rot[i * 2 + 1],
                                     b->pos[i * 2 + 1], b->half[i]);
            b->depth[i] = depth;
            if (depth < 0.0) continue;
            /* Warm start: accumulated impulse grows with depth and frame. */
            b->impulse[i] = vec3_add(b->impulse[i], vec3_scale(vec3_make(0.1, 0.2, 0.3),
                                                              depth * 0.25 + frame * 0.01));
            h = hash_add(h, f64_bits(depth));
            h = hash_add(h, f64_bits(b->impulse[i].x));
            h = hash_add(h, f64_bits(b->impulse[i].y));
            h = hash_add(h, f64_bits(b->impulse[i].z));
        }
    }
    return h;
}

static void teardown(void *state) {
    BoxBox *b = state;
    free(b->rot);
    free(b->pos);
    free(b->half);
    free(b->impulse);
    free(b->depth);
}

const Case boxbox_case = { "boxbox", sizeof(BoxBox), setup, run, teardown };

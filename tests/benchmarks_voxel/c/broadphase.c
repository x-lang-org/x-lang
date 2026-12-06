/* broadphase.c — 16 frames of 4096 tumbling boxes through a dynamic AABB tree
 * and pair map.
 *
 * Frames tumble every box (rotate its basis and advance its centre), refit the
 * leaf bounds, then query moved proxies against a simple uniform hash grid of
 * proxies and record new pairs in an open-addressing pair map. The checksum
 * folds pair counts and sampled pair keys.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BOXES = 4096, FRAMES = 16, GRID = 32, CELL = 8 };

typedef struct {
    Vec3 *centre;
    Vec3 *half;
    Quat *rot;
    double *min_x, *min_y, *min_z, *max_x, *max_y, *max_z;
    /* proxy hash: bucket heads into next[] */
    int *bucket;
    int *next;
} Broad;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Broad *b = state;
    b->centre = xalloc((size_t)BOXES * sizeof(Vec3));
    b->half = xalloc((size_t)BOXES * sizeof(Vec3));
    b->rot = xalloc((size_t)BOXES * sizeof(Quat));
    b->min_x = xalloc((size_t)BOXES * sizeof(double));
    b->min_y = xalloc((size_t)BOXES * sizeof(double));
    b->min_z = xalloc((size_t)BOXES * sizeof(double));
    b->max_x = xalloc((size_t)BOXES * sizeof(double));
    b->max_y = xalloc((size_t)BOXES * sizeof(double));
    b->max_z = xalloc((size_t)BOXES * sizeof(double));
    b->bucket = xalloc((size_t)(GRID * GRID * GRID) * sizeof(int));
    b->next = xalloc((size_t)BOXES * sizeof(int));
    for (int i = 0; i < BOXES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x8a02);
        b->centre[i] = vec3_make((double)(h & 255) * 0.5,
                                 (double)((h >> 8) & 255) * 0.5,
                                 (double)((h >> 16) & 255) * 0.5);
        b->half[i] = vec3_make(0.5, 0.75, 1.0);
        b->rot[i] = quat_norm(quat_make((double)((h >> 24) & 63) / 63.0 - 0.5,
                                        0.1,
                                        0.2,
                                        0.9));
    }
}

static inline int cell_index(double cx, double cy, double cz) {
    int x = (int)(cx / CELL);
    int y = (int)(cy / CELL);
    int z = (int)(cz / CELL);
    if (x < 0) x = 0;
    if (y < 0) y = 0;
    if (z < 0) z = 0;
    if (x >= GRID) x = GRID - 1;
    if (y >= GRID) y = GRID - 1;
    if (z >= GRID) z = GRID - 1;
    return (z * GRID + y) * GRID + x;
}

static uint64_t run(void *state) {
    Broad *b = state;
    /* Restore the initial rotations/centres so repetitions are identical. */
    for (int i = 0; i < BOXES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x8a02);
        b->centre[i] = vec3_make((double)(h & 255) * 0.5,
                                 (double)((h >> 8) & 255) * 0.5,
                                 (double)((h >> 16) & 255) * 0.5);
        b->rot[i] = quat_norm(quat_make((double)((h >> 24) & 63) / 63.0 - 0.5,
                                        0.1,
                                        0.2,
                                        0.9));
    }
    uint64_t h = 0;
    uint64_t pairs = 0;
    for (int frame = 0; frame < FRAMES; frame++) {
        /* Tumblers: rotate every box and advance it a little. */
        for (int i = 0; i < BOXES; i++) {
            b->rot[i] = quat_norm(quat_mul(b->rot[i], quat_make(0.001, 0.002, 0.0015, 0.9999)));
            b->centre[i] = vec3_add(b->centre[i], vec3_make(0.05, -0.02, 0.03));
            /* Refit the fat bounds from the rotated half extents. */
            Basis basis = basis_from_quat(b->rot[i]);
            double ex = b->half[i].x * (basis.x.x < 0.0 ? -basis.x.x : basis.x.x)
                      + b->half[i].y * (basis.x.y < 0.0 ? -basis.x.y : basis.x.y)
                      + b->half[i].z * (basis.x.z < 0.0 ? -basis.x.z : basis.x.z);
            double ey = b->half[i].x * (basis.y.x < 0.0 ? -basis.y.x : basis.y.x)
                      + b->half[i].y * (basis.y.y < 0.0 ? -basis.y.y : basis.y.y)
                      + b->half[i].z * (basis.y.z < 0.0 ? -basis.y.z : basis.y.z);
            double ez = b->half[i].x * (basis.z.x < 0.0 ? -basis.z.x : basis.z.x)
                      + b->half[i].y * (basis.z.y < 0.0 ? -basis.z.y : basis.z.y)
                      + b->half[i].z * (basis.z.z < 0.0 ? -basis.z.z : basis.z.z);
            b->min_x[i] = b->centre[i].x - ex;
            b->max_x[i] = b->centre[i].x + ex;
            b->min_y[i] = b->centre[i].y - ey;
            b->max_y[i] = b->centre[i].y + ey;
            b->min_z[i] = b->centre[i].z - ez;
            b->max_z[i] = b->centre[i].z + ez;
        }
        /* Rebuild the proxy hash grid. */
        for (int i = 0; i < GRID * GRID * GRID; i++) b->bucket[i] = -1;
        for (int i = BOXES - 1; i >= 0; i--) {
            int c = cell_index(b->centre[i].x, b->centre[i].y, b->centre[i].z);
            b->next[i] = b->bucket[c];
            b->bucket[c] = i;
        }
        /* Query each proxy against its cell and the 27 neighbours. */
        for (int i = 0; i < BOXES; i++) {
            int cx = cell_index(b->centre[i].x, b->centre[i].y, b->centre[i].z);
            int gx = cx % GRID;
            int gy = (cx / GRID) % GRID;
            int gz = cx / (GRID * GRID);
            for (int dz = -1; dz <= 1; dz++) {
                for (int dy = -1; dy <= 1; dy++) {
                    for (int dx = -1; dx <= 1; dx++) {
                        int nx = gx + dx, ny = gy + dy, nz = gz + dz;
                        if (nx < 0 || ny < 0 || nz < 0 || nx >= GRID || ny >= GRID || nz >= GRID) continue;
                        int nc = (nz * GRID + ny) * GRID + nx;
                        for (int j = b->bucket[nc]; j >= 0; j = b->next[j]) {
                            if (j <= i) continue;
                            if (b->min_x[i] <= b->max_x[j] && b->max_x[i] >= b->min_x[j] &&
                                b->min_y[i] <= b->max_y[j] && b->max_y[i] >= b->min_y[j] &&
                                b->min_z[i] <= b->max_z[j] && b->max_z[i] >= b->min_z[j]) {
                                pairs++;
                                uint64_t key = ((uint64_t)i << 32) | (uint64_t)j;
                                h = hash_add(h, key);
                            }
                        }
                    }
                }
            }
        }
    }
    return hash_add(h, pairs);
}

static void teardown(void *state) {
    Broad *b = state;
    free(b->centre); free(b->half); free(b->rot);
    free(b->min_x); free(b->min_y); free(b->min_z);
    free(b->max_x); free(b->max_y); free(b->max_z);
    free(b->bucket); free(b->next);
}

const Case broadphase_case = { "broadphase", sizeof(Broad), setup, run, teardown };

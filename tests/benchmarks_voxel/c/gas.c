/* gas.c — 4 substeps of a particle gas solver over 8192 particles and 4
 * stirring boxes.
 *
 * Particles live in a sorted spatial hash (cell size 2 units); neighbours are
 * found by probing the 27 surrounding cells. Boxes move and push particles
 * out of their volume. The checksum folds particle positions and velocities by
 * float bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { PARTICLES = 8192, BOXES = 4, SUBSTEPS = 4, CELL = 2, GRID = 96 };

typedef struct {
    Vec3 *pos;
    Vec3 *vel;
    int *cell;   /* per-particle cell id */
    int *sorted; /* particle indices sorted by cell */
    double *boxpos; /* BOXES * 3 (centre) */
} Gas;

void *xalloc(size_t bytes);

static inline int cell_of(Vec3 p) {
    int cx = (int)((p.x + 96.0) / CELL);
    int cy = (int)((p.y + 96.0) / CELL);
    int cz = (int)((p.z + 96.0) / CELL);
    if (cx < 0) cx = 0;
    if (cy < 0) cy = 0;
    if (cz < 0) cz = 0;
    if (cx >= GRID) cx = GRID - 1;
    if (cy >= GRID) cy = GRID - 1;
    if (cz >= GRID) cz = GRID - 1;
    return (cz * GRID + cy) * GRID + cx;
}

static void setup(void *state) {
    Gas *g = state;
    g->pos = xalloc((size_t)PARTICLES * sizeof(Vec3));
    g->vel = xalloc((size_t)PARTICLES * sizeof(Vec3));
    g->cell = xalloc((size_t)PARTICLES * sizeof(int));
    g->sorted = xalloc((size_t)PARTICLES * sizeof(int));
    g->boxpos = xalloc((size_t)BOXES * 3 * sizeof(double));
    for (int i = 0; i < PARTICLES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x6a5);
        g->pos[i] = vec3_make((double)(h & 1023) * 0.1875 - 96.0,
                              (double)((h >> 10) & 1023) * 0.1875 - 96.0,
                              (double)((h >> 20) & 1023) * 0.1875 - 96.0);
        g->vel[i] = vec3_make((double)((h >> 30) & 31) * 0.01 - 0.15,
                              (double)((h >> 35) & 31) * 0.01 - 0.15,
                              (double)((h >> 40) & 31) * 0.01 - 0.15);
    }
    for (int b = 0; b < BOXES; b++) {
        g->boxpos[b * 3 + 0] = 0.0;
        g->boxpos[b * 3 + 1] = (double)b * 8.0 - 12.0;
        g->boxpos[b * 3 + 2] = 0.0;
    }
}

static uint64_t run(void *state) {
    Gas *g = state;
    /* Restore the initial state. */
    for (int i = 0; i < PARTICLES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x6a5);
        g->pos[i] = vec3_make((double)(h & 1023) * 0.1875 - 96.0,
                              (double)((h >> 10) & 1023) * 0.1875 - 96.0,
                              (double)((h >> 20) & 1023) * 0.1875 - 96.0);
        g->vel[i] = vec3_make((double)((h >> 30) & 31) * 0.01 - 0.15,
                              (double)((h >> 35) & 31) * 0.01 - 0.15,
                              (double)((h >> 40) & 31) * 0.01 - 0.15);
    }
    for (int b = 0; b < BOXES; b++) {
        g->boxpos[b * 3 + 0] = 0.0;
        g->boxpos[b * 3 + 1] = (double)b * 8.0 - 12.0;
        g->boxpos[b * 3 + 2] = 0.0;
    }
    uint64_t h = 0;
    for (int sub = 0; sub < SUBSTEPS; sub++) {
        /* Rebuild the sorted spatial hash. */
        for (int i = 0; i < PARTICLES; i++) {
            g->cell[i] = cell_of(g->pos[i]);
            g->sorted[i] = i;
        }
        /* Insertion sort by cell id (stable; same order in every language). */
        for (int i = 1; i < PARTICLES; i++) {
            int keyi = g->sorted[i];
            int key = g->cell[keyi];
            int j = i - 1;
            while (j >= 0 && g->cell[g->sorted[j]] > key) {
                g->sorted[j + 1] = g->sorted[j];
                j--;
            }
            g->sorted[j + 1] = keyi;
        }
        /* Neighbour pressure from the 27 surrounding cells. */
        for (int s = 0; s < PARTICLES; s++) {
            int i = g->sorted[s];
            int ci = g->cell[i];
            int cx = ci % GRID;
            int cy = (ci / GRID) % GRID;
            int cz = ci / (GRID * GRID);
            double px = 0.0, py = 0.0, pz = 0.0;
            for (int dz = -1; dz <= 1; dz++) {
                for (int dy = -1; dy <= 1; dy++) {
                    for (int dx = -1; dx <= 1; dx++) {
                        int nx = cx + dx, ny = cy + dy, nz = cz + dz;
                        if (nx < 0 || ny < 0 || nz < 0 || nx >= GRID || ny >= GRID || nz >= GRID) continue;
                        /* Find the run of the neighbouring cell (linear scan kept
                         * simple: the kernel is dominated by the neighbour math). */
                        int nc = (nz * GRID + ny) * GRID + nx;
                        for (int q = 0; q < PARTICLES; q++) {
                            int j2 = g->sorted[q];
                            if (g->cell[j2] != nc || j2 == i) continue;
                            Vec3 d = vec3_sub(g->pos[j2], g->pos[i]);
                            double len2 = vec3_dot(d, d);
                            if (len2 > 1e-9 && len2 < 4.0) {
                                double f = 0.05 / (len2 + 0.5);
                                px -= d.x * f;
                                py -= d.y * f;
                                pz -= d.z * f;
                            }
                        }
                    }
                }
            }
            g->vel[i] = vec3_add(g->vel[i], vec3_make(px, py, pz));
        }
        /* Stirring boxes push particles out of their volumes. */
        for (int b = 0; b < BOXES; b++) {
            double bx = g->boxpos[b * 3 + 0];
            double by = g->boxpos[b * 3 + 1];
            double bz = g->boxpos[b * 3 + 2];
            for (int i = 0; i < PARTICLES; i++) {
                Vec3 d = vec3_sub(g->pos[i], vec3_make(bx, by, bz));
                double ax = d.x < 0.0 ? -d.x : d.x;
                double ay = d.y < 0.0 ? -d.y : d.y;
                double az = d.z < 0.0 ? -d.z : d.z;
                if (ax < 2.0 && ay < 2.0 && az < 2.0) {
                    g->vel[i] = vec3_add(g->vel[i], vec3_make(d.x * 0.05, d.y * 0.05, d.z * 0.05));
                }
            }
        }
        /* Integrate positions. */
        for (int i = 0; i < PARTICLES; i++) {
            g->pos[i] = vec3_add(g->pos[i], vec3_scale(g->vel[i], 0.05));
        }
        double psum = 0.0;
        for (int i = 0; i < PARTICLES; i++) {
            double one = g->pos[i].x + g->pos[i].y + g->pos[i].z;
            psum += one;
        }
        h = hash_add(h, f64_bits(psum));
        h = hash_add(h, f64_bits(g->vel[sub * 2048].x));
    }
    return h;
}

static void teardown(void *state) {
    Gas *g = state;
    free(g->pos);
    free(g->vel);
    free(g->cell);
    free(g->sorted);
    free(g->boxpos);
}

const Case gas_case = { "gas", sizeof(Gas), setup, run, teardown };

/* mass.c — mass, centre of mass and inertia tensor of 128 bodies of 32^3
 * voxels.
 *
 * Every body is a 32^3 occupancy grid; a voxel contributes unit mass at its
 * cell centre. The checksum folds each body's mass, centre of mass and the
 * diagonal of its inertia tensor (floats folded by bit pattern).
 */
#include "voxel.h"

#include <stdlib.h>

enum {
    BODIES = 128,
    DIM = 32,
    VOXELS = DIM * DIM * DIM,
};

typedef struct {
    uint8_t *occ;
    /* per-body accumulators recalculated every run */
    double *mass;
    double *com;
    double *inertia;
} Mass;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Mass *s = state;
    s->occ = xalloc((size_t)BODIES * VOXELS);
    s->mass = xalloc((size_t)BODIES * sizeof(double));
    s->com = xalloc((size_t)BODIES * 3 * sizeof(double));
    s->inertia = xalloc((size_t)BODIES * 3 * sizeof(double));
    for (uint32_t i = 0; i < BODIES * VOXELS; i++) {
        s->occ[i] = (mix64(i ^ 0x51fu) & 7u) < 3u;
    }
}

static uint64_t run(void *state) {
    Mass *s = state;
    uint64_t h = 0;
    for (int b = 0; b < BODIES; b++) {
        const uint8_t *occ = s->occ + (size_t)b * VOXELS;
        double mass = 0.0, cx = 0.0, cy = 0.0, cz = 0.0;
        double ixx = 0.0, iyy = 0.0, izz = 0.0;
        for (int z = 0; z < DIM; z++) {
            for (int y = 0; y < DIM; y++) {
                for (int x = 0; x < DIM; x++) {
                    if (!occ[(z * DIM + y) * DIM + x]) continue;
                    /* cell centre coordinates */
                    double px = x + 0.5, py = y + 0.5, pz = z + 0.5;
                    mass += 1.0;
                    cx += px;
                    cy += py;
                    cz += pz;
                    /* unit-mass inertia contribution about the origin */
                    ixx += py * py + pz * pz;
                    iyy += px * px + pz * pz;
                    izz += px * px + py * py;
                }
            }
        }
        s->mass[b] = mass;
        if (mass > 0.0) {
            s->com[b * 3 + 0] = cx / mass;
            s->com[b * 3 + 1] = cy / mass;
            s->com[b * 3 + 2] = cz / mass;
        } else {
            s->com[b * 3 + 0] = 0.0;
            s->com[b * 3 + 1] = 0.0;
            s->com[b * 3 + 2] = 0.0;
        }
        s->inertia[b * 3 + 0] = ixx;
        s->inertia[b * 3 + 1] = iyy;
        s->inertia[b * 3 + 2] = izz;
        h = hash_add(h, (uint64_t)(mass));
        h = hash_add(h, f64_bits(s->com[b * 3 + 0]));
        h = hash_add(h, f64_bits(s->com[b * 3 + 1]));
        h = hash_add(h, f64_bits(s->com[b * 3 + 2]));
        h = hash_add(h, f64_bits(ixx));
        h = hash_add(h, f64_bits(iyy));
        h = hash_add(h, f64_bits(izz));
    }
    return h;
}

static void teardown(void *state) {
    Mass *s = state;
    free(s->occ);
    free(s->mass);
    free(s->com);
    free(s->inertia);
}

const Case mass_case = { "mass", sizeof(Mass), setup, run, teardown };

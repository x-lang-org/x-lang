/* sweep.c — sort-and-sweep broadphase over 16384 boxes.
 *
 * Boxes are projected onto the x axis; the sorted endpoint list is swept and
 * overlapping x intervals are checked on y and z, counting real overlaps.
 * The sort uses the same insertion/merge hybrid as the other languages so the
 * pass order (and hence the counts) is identical. The checksum folds overlap
 * counts and the sorted order samples.
 */
#include "voxel.h"

#include <stdlib.h>

enum { BOXES = 16384 };

typedef struct {
    double *lo_x, *lo_y, *lo_z;
    double *hi_x, *hi_y, *hi_z;
    int *order; /* indices sorted by lo_x */
    int *tmp;
} Sweep;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Sweep *s = state;
    s->lo_x = xalloc((size_t)BOXES * sizeof(double));
    s->lo_y = xalloc((size_t)BOXES * sizeof(double));
    s->lo_z = xalloc((size_t)BOXES * sizeof(double));
    s->hi_x = xalloc((size_t)BOXES * sizeof(double));
    s->hi_y = xalloc((size_t)BOXES * sizeof(double));
    s->hi_z = xalloc((size_t)BOXES * sizeof(double));
    s->order = xalloc((size_t)BOXES * sizeof(int));
    s->tmp = xalloc((size_t)BOXES * sizeof(int));
    for (int i = 0; i < BOXES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0x5e57);
        double cx = (double)(h & 1023) * 0.25;
        double cy = (double)((h >> 10) & 1023) * 0.25;
        double cz = (double)((h >> 20) & 1023) * 0.25;
        double ex = 0.25 + (double)((h >> 30) & 31) * 0.125;
        double ey = 0.25 + (double)((h >> 35) & 31) * 0.125;
        double ez = 0.25 + (double)((h >> 40) & 31) * 0.125;
        s->lo_x[i] = cx - ex;
        s->hi_x[i] = cx + ex;
        s->lo_y[i] = cy - ey;
        s->hi_y[i] = cy + ey;
        s->lo_z[i] = cz - ez;
        s->hi_z[i] = cz + ez;
    }
}

/* Merge sort by lo_x (stable, identical tie order in every language). */
static void merge_sort(int *idx, int *tmp, int n, const double *lo_x) {
    if (n <= 1) return;
    int mid = n / 2;
    merge_sort(idx, tmp, mid, lo_x);
    merge_sort(idx + mid, tmp + mid, n - mid, lo_x);
    int i = 0, j = mid, k = 0;
    while (i < mid && j < n) {
        if (lo_x[idx[i]] <= lo_x[idx[j]]) {
            tmp[k++] = idx[i++];
        } else {
            tmp[k++] = idx[j++];
        }
    }
    while (i < mid) tmp[k++] = idx[i++];
    while (j < n) tmp[k++] = idx[j++];
    for (int m = 0; m < n; m++) idx[m] = tmp[m];
}

static uint64_t run(void *state) {
    Sweep *s = state;
    for (int i = 0; i < BOXES; i++) s->order[i] = i;
    merge_sort(s->order, s->tmp, BOXES, s->lo_x);
    uint64_t h = 0;
    uint64_t overlaps = 0;
    for (int a = 0; a < BOXES; a++) {
        int ia = s->order[a];
        for (int b = a + 1; b < BOXES; b++) {
            int ib = s->order[b];
            if (s->lo_x[ib] > s->hi_x[ia]) break;
            if (s->lo_y[ib] <= s->hi_y[ia] && s->hi_y[ib] >= s->lo_y[ia] &&
                s->lo_z[ib] <= s->hi_z[ia] && s->hi_z[ib] >= s->lo_z[ia]) {
                overlaps++;
                if ((overlaps & 1023) == 0) {
                    h = hash_add(h, ((uint64_t)ia << 32) | ib);
                }
            }
        }
    }
    h = hash_add(h, overlaps);
    for (int i = 0; i < BOXES; i += 1024) h = hash_add(h, (uint64_t)s->order[i]);
    return h;
}

static void teardown(void *state) {
    Sweep *s = state;
    free(s->lo_x); free(s->lo_y); free(s->lo_z);
    free(s->hi_x); free(s->hi_y); free(s->hi_z);
    free(s->order);
    free(s->tmp);
}

const Case sweep_case = { "sweep", sizeof(Sweep), setup, run, teardown };

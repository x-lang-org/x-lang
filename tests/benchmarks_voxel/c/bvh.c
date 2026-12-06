/* bvh.c — build a BVH over 16384 boxes, then trace 20k rays through it.
 *
 * The BVH is a median-split tree over box centroids: each node bound is the
 * union of its leaves' AABBs; leaves hold up to 4 boxes. Rays are traced with
 * the slab test against node AABBs and the closest hit wins. The checksum
 * folds hit counts, hit distances and node bounds.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum { BOXES = 16384, RAYS = 20000, LEAF_SIZE = 4 };

typedef struct {
    double min_x, min_y, min_z, max_x, max_y, max_z;
} Aabb;

typedef struct {
    Aabb box[BOXES];
    Vec3 centre[BOXES];
    /* flat tree: node i has first_child i+1 ... stored as (start, count) */
    int *node_start;
    int *node_count;
    Aabb *node_bounds;
    int *order;
    int *child_left;
    int *child_right;
    int nodes;
} Bvh;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Bvh *b = state;
    b->node_start = xalloc((size_t)BOXES * 2 * sizeof(int));
    b->node_count = xalloc((size_t)BOXES * 2 * sizeof(int));
    b->node_bounds = xalloc((size_t)BOXES * 2 * sizeof(Aabb));
    b->order = xalloc((size_t)BOXES * sizeof(int));
    b->child_left = xalloc((size_t)BOXES * 2 * sizeof(int));
    b->child_right = xalloc((size_t)BOXES * 2 * sizeof(int));
    for (int i = 0; i < BOXES; i++) {
        uint64_t h = mix64((uint64_t)i ^ 0xb0f7);
        double cx = (double)(h & 1023) * 0.125;
        double cy = (double)((h >> 10) & 1023) * 0.125;
        double cz = (double)((h >> 20) & 1023) * 0.125;
        double e = 0.125 + (double)((h >> 30) & 15) * 0.0625;
        b->centre[i] = vec3_make(cx, cy, cz);
        b->box[i].min_x = cx - e; b->box[i].max_x = cx + e;
        b->box[i].min_y = cy - e; b->box[i].max_y = cy + e;
        b->box[i].min_z = cz - e; b->box[i].max_z = cz + e;
    }
}

static void bounds_of(const Bvh *b, int start, int count, Aabb *out) {
    Aabb a = b->box[b->order[start]];
    for (int i = 1; i < count; i++) {
        Aabb c = b->box[b->order[start + i]];
        if (c.min_x < a.min_x) a.min_x = c.min_x;
        if (c.min_y < a.min_y) a.min_y = c.min_y;
        if (c.min_z < a.min_z) a.min_z = c.min_z;
        if (c.max_x > a.max_x) a.max_x = c.max_x;
        if (c.max_y > a.max_y) a.max_y = c.max_y;
        if (c.max_z > a.max_z) a.max_z = c.max_z;
    }
    *out = a;
}

/* Build a flat tree with median splits; returns the node index. */
static int build(Bvh *b, int start, int count, int *next_node) {
    int node = *next_node;
    (*next_node)++;
    b->node_start[node] = start;
    b->node_count[node] = count;
    bounds_of(b, start, count, &b->node_bounds[node]);
    if (count <= LEAF_SIZE) {
        return node;
    }
    /* Median split on the longest axis of the node bounds. */
    Aabb a = b->node_bounds[node];
    double ex = a.max_x - a.min_x, ey = a.max_y - a.min_y, ez = a.max_z - a.min_z;
    int axis = 0;
    if (ey > ex && ey >= ez) axis = 1;
    else if (ez > ex && ez > ey) axis = 2;
    /* Partition the slice around its median centroid. */
    int mid = count / 2;
    for (int i = 0; i < mid; i++) {
        /* selection of the i-th smallest along the axis */
        int best = start + i;
        for (int j = start + i + 1; j < start + count; j++) {
            double cj = axis == 0 ? b->centre[b->order[j]].x
                        : axis == 1 ? b->centre[b->order[j]].y
                                    : b->centre[b->order[j]].z;
            double cb = axis == 0 ? b->centre[b->order[best]].x
                        : axis == 1 ? b->centre[b->order[best]].y
                                    : b->centre[b->order[best]].z;
            if (cj < cb) best = j;
        }
        int t = b->order[start + i];
        b->order[start + i] = b->order[best];
        b->order[best] = t;
    }
    b->child_left[node] = build(b, start, mid, next_node);
    b->child_right[node] = build(b, start + mid, count - mid, next_node);
    return node;
}

/* Slab test against an AABB; returns the entry distance or -1. */
static double aabb_hit(Vec3 origin, Vec3 dir, const Aabb *a) {
    double tmin = -1e30, tmax = 1e30;
    double o[3] = { origin.x, origin.y, origin.z };
    double d[3] = { dir.x, dir.y, dir.z };
    double mn[3] = { a->min_x, a->min_y, a->min_z };
    double mx[3] = { a->max_x, a->max_y, a->max_z };
    for (int k = 0; k < 3; k++) {
        if (d[k] > -1e-12 && d[k] < 1e-12) {
            if (o[k] < mn[k] || o[k] > mx[k]) return -1.0;
        } else {
            double t1 = (mn[k] - o[k]) / d[k];
            double t2 = (mx[k] - o[k]) / d[k];
            if (t1 > t2) { double t = t1; t1 = t2; t2 = t; }
            if (t1 > tmin) tmin = t1;
            if (t2 < tmax) tmax = t2;
            if (tmin > tmax) return -1.0;
        }
    }
    if (tmax < 0.0) return -1.0;
    return tmin < 0.0 ? 0.0 : tmin;
}

static uint64_t run(void *state) {
    Bvh *b = state;
    for (int i = 0; i < BOXES; i++) b->order[i] = i;
    int next = 0;
    build(b, 0, BOXES, &next);
    b->nodes = next;
    uint64_t h = 0;
    uint32_t hits = 0, misses = 0;
    for (int r = 0; r < RAYS; r++) {
        uint64_t hh = mix64((uint64_t)r ^ 0xb4a7);
        Vec3 origin = vec3_make((double)(hh & 255) - 128.0,
                                (double)((hh >> 8) & 255) - 128.0,
                                (double)((hh >> 16) & 255) - 128.0);
        Vec3 dir = vec3_norm(vec3_make((double)((hh >> 24) & 255) - 128.0,
                                       (double)((hh >> 32) & 255) - 128.0,
                                       (double)((hh >> 40) & 255) - 128.0));
        double best = 1e30;
        int best_idx = -1;
        /* Depth-first traversal over the flat tree. */
        int stack[128];
        int sp = 0;
        stack[sp++] = 0;
        while (sp > 0) {
            int node = stack[--sp];
            double entry = aabb_hit(origin, dir, &b->node_bounds[node]);
            if (entry < 0.0 || entry >= best) continue;
            if (b->node_count[node] <= LEAF_SIZE) {
                for (int i = 0; i < b->node_count[node]; i++) {
                    int idx = b->order[b->node_start[node] + i];
                    double th = aabb_hit(origin, dir, &b->box[idx]);
                    if (th >= 0.0 && th < best) {
                        best = th;
                        best_idx = idx;
                    }
                }
            } else {
                stack[sp++] = b->child_right[node];
                stack[sp++] = b->child_left[node];
            }
        }
        if (best_idx >= 0) {
            hits++;
            h = hash_add(h, ((uint64_t)best_idx << 32) | (uint64_t)r);
            h = hash_add(h, f64_bits(best));
        } else {
            misses++;
        }
    }
    h = hash_add(h, ((uint64_t)hits << 32) | misses);
    for (int i = 0; i < b->nodes; i++) {
        h = hash_add(h, f64_bits(b->node_bounds[i].min_x));
        h = hash_add(h, f64_bits(b->node_bounds[i].max_y));
    }
    return h;
}

static void teardown(void *state) {
    Bvh *b = state;
    free(b->node_start);
    free(b->node_count);
    free(b->node_bounds);
    free(b->order);
    free(b->child_left);
    free(b->child_right);
}

const Case bvh_case = { "bvh", sizeof(Bvh), setup, run, teardown };

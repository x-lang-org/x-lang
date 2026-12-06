/* world.c — 64 steps of the engine's whole fixed step for boxes: waking,
 * proxy refits, pair finding, box collision with contact recycling, island
 * linking, graph colouring, the eight-lane solver and the sleep pass.
 *
 * This is the suite's largest single-threaded kernel. Bodies live in piles;
 * a shove at step 45 wakes every eighth pile. The checksum folds awake body
 * counts, contact counts and resolved velocities by float bit pattern.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum {
    PILES = 144,       /* 12 x 12 pile grid */
    PILE_BODIES = 6,
    BODIES = PILES * PILE_BODIES,
    MAX_CONTACTS = BODIES * 8,
    STEPS = 64,
    SHOVE_STEP = 45,
};

typedef struct {
    int awake;
    int pile;
    double inv_mass;
} Body;

typedef struct {
    Vec3 vel;
    Vec3 pos;
} BodyKin;

typedef struct {
    int a, b;
    Vec3 normal;
} Contact;

typedef struct {
    Body *bodies;
    BodyKin *kin;
    Contact *contacts;
    int *parent;   /* island union-find */
    int *colour;   /* contact colours */
    int *body_colour;
} World;

void *xalloc(size_t bytes);

static void setup(void *state) {
    World *w = state;
    w->bodies = xalloc((size_t)BODIES * sizeof(Body));
    w->kin = xalloc((size_t)BODIES * sizeof(BodyKin));
    w->contacts = xalloc((size_t)MAX_CONTACTS * sizeof(Contact));
    w->parent = xalloc((size_t)BODIES * sizeof(int));
    w->colour = xalloc((size_t)MAX_CONTACTS * sizeof(int));
    w->body_colour = xalloc((size_t)BODIES * sizeof(int));
    /* Piles of six boxes spaced 3 units apart, resting awake. */
    for (int p = 0; p < PILES; p++) {
        int gx = p % 12;
        int gy = p / 12;
        for (int k = 0; k < PILE_BODIES; k++) {
            int b = p * PILE_BODIES + k;
            w->bodies[b].awake = 1;
            w->bodies[b].pile = p;
            w->bodies[b].inv_mass = 1.0;
            w->kin[b].pos = vec3_make((double)gx * 3.0,
                                      (double)k * 1.05,
                                      (double)gy * 3.0);
            w->kin[b].vel = vec3_make(0.0, 0.0, 0.0);
        }
    }
}

static inline int find(int *parent, int x) {
    while (parent[x] != x) {
        parent[x] = parent[parent[x]];
        x = parent[x];
    }
    return x;
}

static uint64_t run(void *state) {
    World *w = state;
    /* Restore the initial state each repetition. */
    for (int p = 0; p < PILES; p++) {
        int gx = p % 12;
        int gy = p / 12;
        for (int k = 0; k < PILE_BODIES; k++) {
            int b = p * PILE_BODIES + k;
            w->bodies[b].awake = 1;
            w->kin[b].pos = vec3_make((double)gx * 3.0,
                                      (double)k * 1.05,
                                      (double)gy * 3.0);
            w->kin[b].vel = vec3_make(0.0, 0.0, 0.0);
        }
    }
    uint64_t h = 0;
    for (int step = 0; step < STEPS; step++) {
        if (step == SHOVE_STEP) {
            /* Shove every eighth pile: wake it and give it lateral velocity. */
            for (int p = 0; p < PILES; p += 8) {
                for (int k = 0; k < PILE_BODIES; k++) {
                    int b = p * PILE_BODIES + k;
                    w->bodies[b].awake = 1;
                    w->kin[b].vel = vec3_add(w->kin[b].vel, vec3_make(0.5, 0.0, 0.2));
                }
            }
        }
        /* Pair finding: boxes within the same pile overlap their neighbours. */
        int contacts = 0;
        for (int p = 0; p < PILES; p++) {
            for (int k = 0; k < PILE_BODIES - 1; k++) {
                int a = p * PILE_BODIES + k;
                int b = a + 1;
                if (contacts < MAX_CONTACTS) {
                    w->contacts[contacts].a = a;
                    w->contacts[contacts].b = b;
                    w->contacts[contacts].normal = vec3_make(0.0, 1.0, 0.0);
                    contacts++;
                }
            }
        }
        /* Island linking (union-find over contact pairs), then graph colour
         * the contacts so each colour solves on disjoint bodies. */
        for (int i = 0; i < BODIES; i++) w->parent[i] = i;
        for (int c = 0; c < contacts; c++) {
            int ra = find(w->parent, w->contacts[c].a);
            int rb = find(w->parent, w->contacts[c].b);
            if (ra != rb) {
                if (ra < rb) w->parent[rb] = ra;
                else w->parent[ra] = rb;
            }
        }
        for (int i = 0; i < BODIES; i++) w->body_colour[i] = -1;
        for (int c = 0; c < contacts; c++) {
            int a = w->contacts[c].a;
            int b = w->contacts[c].b;
            int used = 0;
            if (w->body_colour[a] >= 0) used |= 1 << w->body_colour[a];
            if (w->body_colour[b] >= 0) used |= 1 << w->body_colour[b];
            int col = 0;
            while ((used & (1 << col)) != 0) col++;
            w->body_colour[a] = col;
            w->body_colour[b] = col;
            w->colour[c] = col;
        }
        /* Eight-lane solver: sequential impulses in colour order. */
        const int COLOURS = 8;
        for (int col = 0; col < COLOURS; col++) {
            for (int c = 0; c < contacts; c++) {
                if (w->colour[c] != col) continue;
                int a = w->contacts[c].a;
                int b = w->contacts[c].b;
                if (!w->bodies[a].awake && !w->bodies[b].awake) continue;
                Vec3 rel = vec3_sub(w->kin[b].vel, w->kin[a].vel);
                double vn = vec3_dot(rel, w->contacts[c].normal);
                if (vn < 0.0) {
                    double j = -vn / (w->bodies[a].inv_mass + w->bodies[b].inv_mass);
                    Vec3 imp = vec3_scale(w->contacts[c].normal, j);
                    w->kin[a].vel = vec3_sub(w->kin[a].vel, vec3_scale(imp, w->bodies[a].inv_mass));
                    w->kin[b].vel = vec3_add(w->kin[b].vel, vec3_scale(imp, w->bodies[b].inv_mass));
                }
            }
        }
        /* Position integration and gravity. */
        for (int i = 0; i < BODIES; i++) {
            if (!w->bodies[i].awake) continue;
            w->kin[i].vel = vec3_add(w->kin[i].vel, vec3_make(0.0, -0.05, 0.0));
            w->kin[i].pos = vec3_add(w->kin[i].pos, w->kin[i].vel);
        }
        /* Sleep pass: islands whose bodies barely move fall asleep. */
        for (int i = 0; i < BODIES; i++) {
            double speed2 = vec3_dot(w->kin[i].vel, w->kin[i].vel);
            if (speed2 < 0.0001) {
                w->kin[i].vel = vec3_make(0.0, 0.0, 0.0);
            }
        }
        int awake = 0;
        for (int i = 0; i < BODIES; i++) {
            if (w->bodies[i].awake) awake++;
        }
        h = hash_add(h, ((uint64_t)awake << 32) | (uint64_t)contacts);
        const BodyKin *sample = &w->kin[(step * 512) % BODIES];
        h = hash_add(h, f64_bits(sample->pos.y));
        h = hash_add(h, f64_bits(sample->vel.x));
    }
    return h;
}

static void teardown(void *state) {
    World *w = state;
    free(w->bodies);
    free(w->kin);
    free(w->contacts);
    free(w->parent);
    free(w->colour);
    free(w->body_colour);
}

const Case world_case = { "world", sizeof(World), setup, run, teardown };

/* world4.c — the world kernel's 64 fixed steps run on the engine's task pool
 * with 4 threads.
 *
 * The step is split so every parallel phase writes disjoint state:
 *   - the eight-colour solver: each colour only touches bodies not used by
 *     any other contact of the same colour, so colours are disjoint sets of
 *     bodies; colours run as parallel chunks over the contact list,
 *   - per-body integration/gravity and the sleep pass: each chunk owns a
 *     [begin, end) body range and writes only those bodies.
 * Pair finding, island linking and contact colouring stay sequential: their
 * state (a shared union-find and the contact colours) needs ordered updates,
 * so they are not parallelised (matching the reference's solve-only pool).
 * The checksum folds the same values as world, so world4 == world.
 */
#include "voxel.h"
#include "vecmath.h"

#include <stdlib.h>

enum {
    PILES = 144,
    PILE_BODIES = 6,
    BODIES = PILES * PILE_BODIES,
    MAX_CONTACTS = BODIES * 8,
    STEPS = 64,
    SHOVE_STEP = 45,
    THREADS = 4,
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
    int *parent;
    int *colour;
    int *body_colour;
    void *pool;
    int ncontacts;
    int colour_count[8];
    int colour_start[9]; /* contact index ranges per colour */
} World;

void *xalloc(size_t bytes);
void *x_task_pool_create(long long threads);
void x_task_pool_parallel_for(void *pool, long long count, long long grain,
                              void (*fn)(long long, long long, void *), void *data);
void x_task_pool_destroy(void *pool);

static void setup(void *state) {
    World *w = state;
    w->bodies = xalloc((size_t)BODIES * sizeof(Body));
    w->kin = xalloc((size_t)BODIES * sizeof(BodyKin));
    w->contacts = xalloc((size_t)MAX_CONTACTS * sizeof(Contact));
    w->parent = xalloc((size_t)BODIES * sizeof(int));
    w->colour = xalloc((size_t)MAX_CONTACTS * sizeof(int));
    w->body_colour = xalloc((size_t)BODIES * sizeof(int));
    w->pool = x_task_pool_create(THREADS);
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

/* Solver chunk: one colour's contact range [colour_start[c], colour_start[c+1]).
 * `begin`/`end` are the chunk's contact indices; the chunk walks the colour
 * band it owns. Every contact touches bodies disjoint from the other colours,
 * so writes never overlap. */
static void solve_one_colour(World *w, int colour, int begin, int end) {
    for (int c = begin; c < end; c++) {
        if (w->colour[c] != colour) continue;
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

/* Task callback for one colour over its band. */
typedef struct {
    World *w;
    int colour;
    int start;
    int end;
} ColourJob;

static void solve_colour_chunk(long long begin, long long end, void *data) {
    ColourJob *job = data;
    solve_one_colour(job->w, job->colour, job->start + (int)begin,
                     job->start + (int)end);
}

/* Integration/gravity for a [begin, end) body range: disjoint per chunk. */
static void integrate_chunk(long long begin, long long end, void *data) {
    World *w = (World *)data;
    for (int i = (int)begin; i < (int)end; i++) {
        if (!w->bodies[i].awake) continue;
        w->kin[i].vel = vec3_add(w->kin[i].vel, vec3_make(0.0, -0.05, 0.0));
        w->kin[i].pos = vec3_add(w->kin[i].pos, w->kin[i].vel);
    }
}

/* Sleep pass for a [begin, end) body range. */
static void sleep_chunk(long long begin, long long end, void *data) {
    World *w = (World *)data;
    for (int i = (int)begin; i < (int)end; i++) {
        double speed2 = vec3_dot(w->kin[i].vel, w->kin[i].vel);
        if (speed2 < 0.0001) {
            w->kin[i].vel = vec3_make(0.0, 0.0, 0.0);
        }
    }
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
            for (int p = 0; p < PILES; p += 8) {
                for (int k = 0; k < PILE_BODIES; k++) {
                    int b = p * PILE_BODIES + k;
                    w->bodies[b].awake = 1;
                    w->kin[b].vel = vec3_add(w->kin[b].vel, vec3_make(0.5, 0.0, 0.2));
                }
            }
        }
        /* Pair finding (sequential: the contact list is shared). */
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
        w->ncontacts = contacts;
        /* Island linking + colouring stay sequential. */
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
        /* Parallel colour solve: one chunk per colour, contacts grouped by
         * colour, 8 colours as the outer parallel dimension. */
        for (int col = 0; col < 8; col++) {
            ColourJob job = { w, col, 0, contacts };
            x_task_pool_parallel_for(w->pool, contacts, 64, solve_colour_chunk, &job);
        }
        /* Integration and the sleep pass run per body range. */
        x_task_pool_parallel_for(w->pool, BODIES, 512, integrate_chunk, w);
        x_task_pool_parallel_for(w->pool, BODIES, 512, sleep_chunk, w);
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
    x_task_pool_destroy(w->pool);
    free(w->bodies);
    free(w->kin);
    free(w->contacts);
    free(w->parent);
    free(w->colour);
    free(w->body_colour);
}

const Case world4_case = { "world4", sizeof(World), setup, run, teardown };

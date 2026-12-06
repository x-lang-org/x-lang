/* anim.c — 1024 players sampling 3 clips of 8 tracks / 48 keys per frame.
 *
 * Each player owns a clip id, a time and a set of evaluated track outputs.
 * The kernel walks every player's tracks, finds the surrounding key pair
 * (keys are sorted by time) and linearly interpolates, then blends the
 * clip's target channels. Only + - * / and exact integer sampling enter the
 * checksum; target names are compared as strings, matching the engine's
 * linear scan.
 */
#include "voxel.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum {
    PLAYERS = 1024,
    CLIPS = 3,
    TRACKS = 8,
    KEYS = 48,
    FRAMES = 64,
};

typedef struct {
    char target[8];
    int key_count; /* KEYS per track */
    double times[KEYS];
    double values[KEYS];
} Track;

typedef struct {
    Track track[TRACKS];
} Clip;

typedef struct {
    int clip;
    double time;
    double out[TRACKS]; /* per-player evaluated track values */
} Player;

typedef struct {
    Clip clips[CLIPS];
    Player players[PLAYERS];
} Anim;

void *xalloc(size_t bytes);

static void setup(void *state) {
    Anim *a = state;
    memset(a, 0, sizeof(*a));
    for (int c = 0; c < CLIPS; c++) {
        Clip *cl = &a->clips[c];
        for (int t = 0; t < TRACKS; t++) {
            Track *tr = &cl->track[t];
            /* Channel names rotate through a small vocabulary. */
            snprintf(tr->target, sizeof tr->target, "t%d", (t + c) % TRACKS);
            tr->key_count = KEYS;
            for (int k = 0; k < KEYS; k++) {
                tr->times[k] = (double)k * 0.5;
                tr->values[k] = (double)((k * (t + 1) + c * 7) % 100) * 0.25;
            }
        }
    }
    for (int p = 0; p < PLAYERS; p++) {
        a->players[p].clip = p % CLIPS;
        a->players[p].time = (double)(mix64((uint64_t)p ^ 0xa9) & 255) * 0.125;
    }
}

/* Find the key interval containing `time` on this track (linear scan; the
 * engine keeps keys sorted). Returns the interpolated value. */
static double sample_track(const Track *tr, double time) {
    if (tr->key_count == 0) return 0.0;
    if (time <= tr->times[0]) return tr->values[0];
    for (int k = 1; k < tr->key_count; k++) {
        if (time <= tr->times[k]) {
            double span = tr->times[k] - tr->times[k - 1];
            double u = span > 0.0 ? (time - tr->times[k - 1]) / span : 0.0;
            return tr->values[k - 1] + (tr->values[k] - tr->values[k - 1]) * u;
        }
    }
    return tr->values[tr->key_count - 1];
}

/* Blend every track of the clip into the player's outputs: channels whose
 * target name matches the track accumulate. */
static void evaluate(Anim *a, Player *p) {
    Clip *cl = &a->clips[p->clip];
    for (int i = 0; i < TRACKS; i++) p->out[i] = 0.0;
    for (int t = 0; t < TRACKS; t++) {
        const Track *tr = &cl->track[t];
        double v = sample_track(tr, p->time);
        /* The monotonic clip ignores tracks whose target starts with 'x'. */
        if (tr->target[0] == 'x') continue;
        /* Blend channels by a deterministic per-track factor. */
        p->out[t] = v * 0.5;
    }
}

static uint64_t run(void *state) {
    Anim *a = state;
    /* Restore the player times each repetition. */
    for (int p = 0; p < PLAYERS; p++) {
        a->players[p].time = (double)(mix64((uint64_t)p ^ 0xa9) & 255) * 0.125;
    }
    uint64_t h = 0;
    for (int frame = 0; frame < FRAMES; frame++) {
        for (int p = 0; p < PLAYERS; p++) {
            Player *pl = &a->players[p];
            evaluate(a, pl);
            pl->time = pl->time + 0.025;
        }
        /* Fold a per-frame sample of the output matrix. */
        for (int p = 0; p < PLAYERS; p += 64) {
            for (int t = 0; t < TRACKS; t++) {
                h = hash_add(h, f64_bits(a->players[p].out[t]));
            }
        }
        h = hash_add(h, (uint64_t)frame);
    }
    long long fin = 0;
    for (int p = 0; p < PLAYERS; p++) {
        fin += (long long)(a->players[p].out[0] * 1024.0);
    }
    return hash_add(h, (uint64_t)fin);
}

static void teardown(void *state) {
    (void)state; /* the harness owns the inline state allocation */
}

/* The case owns its whole state inline; the harness calloc()s state_size. */
const Case anim_case = { "anim", sizeof(Anim), setup, run, teardown };

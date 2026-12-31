#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#define CAP (1 << 21)
static int64_t *keys;   /* stored key+1; 0 = empty; -1 = tombstone */
static int64_t *vals;
static int64_t mlen = 0;
static int64_t map_hash(int64_t k) {
    return ((k * 2654435761LL) & 2147483647LL) & (CAP - 1);
}
static void map_insert(int64_t k, int64_t v) {
    int64_t slot = map_hash(k);
    for (;;) {
        if (keys[slot] == 0 || keys[slot] == -1) {
            keys[slot] = k + 1; vals[slot] = v; mlen++; return;
        }
        if (keys[slot] == k + 1) { vals[slot] = v; return; }
        slot = (slot + 1) & (CAP - 1);
    }
}
static int64_t map_get_or(int64_t k, int64_t fallback) {
    int64_t slot = map_hash(k);
    for (;;) {
        if (keys[slot] == 0) return fallback;
        if (keys[slot] == k + 1) return vals[slot];
        slot = (slot + 1) & (CAP - 1);
    }
}
static void map_remove(int64_t k) {
    int64_t slot = map_hash(k);
    for (;;) {
        if (keys[slot] == 0) return;
        if (keys[slot] == k + 1) { keys[slot] = -1; mlen--; return; }
        slot = (slot + 1) & (CAP - 1);
    }
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 1000000;
    keys = calloc(CAP, sizeof(int64_t));
    vals = calloc(CAP, sizeof(int64_t));
    for (int64_t i = 0; i < n; i++) {
        int64_t k = (i * 2654435761LL) & 2147483647LL;
        map_insert(k, i * 3 + 7);
    }
    int64_t acc = 0;
    for (int64_t i = 0; i < n; i++) {
        int64_t k = (i * 2654435761LL) & 2147483647LL;
        acc += map_get_or(k, 0);
    }
    for (int64_t i = 0; i < 500000; i++) {
        int64_t k = (i * 2654435761LL) & 2147483647LL;
        map_remove(k);
    }
    printf("%lld\n", (long long)(acc + mlen));
    free(keys); free(vals);
    return 0;
}

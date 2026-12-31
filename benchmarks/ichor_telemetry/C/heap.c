#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static int64_t *heap;
static int64_t hlen = 0;
static void heap_push(int64_t v) {
    int64_t i = hlen++;
    heap[i] = v;
    while (i > 0) {
        int64_t p = (i - 1) / 2;
        if (heap[p] >= heap[i]) break;
        int64_t t = heap[p]; heap[p] = heap[i]; heap[i] = t;
        i = p;
    }
}
static int64_t heap_pop(void) {
    int64_t top = heap[0];
    hlen--;
    heap[0] = heap[hlen];
    int64_t i = 0;
    for (;;) {
        int64_t l = 2 * i + 1, r = 2 * i + 2, best = i;
        if (l < hlen && heap[l] > heap[best]) best = l;
        if (r < hlen && heap[r] > heap[best]) best = r;
        if (best == i) break;
        int64_t t = heap[i]; heap[i] = heap[best]; heap[best] = t;
        i = best;
    }
    return top;
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 1000000;
    heap = malloc((size_t)n * sizeof(int64_t));
    int64_t st = 42;
    for (int64_t i = 0; i < n; i++) {
        st = (st * 1103515245LL + 12345LL) & 2147483647LL;
        heap_push(st);
    }
    int64_t prev = 9223372036854775807LL, checksum = 0;
    for (int64_t i = 0; i < n; i++) {
        int64_t x = heap_pop();
        if (x > prev) return 2;
        prev = x;
        checksum = (checksum * 31 + x) & 2147483647LL;
    }
    printf("%lld\n", (long long)checksum);
    free(heap);
    return 0;
}

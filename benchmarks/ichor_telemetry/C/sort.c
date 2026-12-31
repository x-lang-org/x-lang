#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static void radix_sort(int64_t *a, int64_t n) {
    int64_t *tmp = malloc((size_t)n * sizeof(int64_t));
    int64_t *src = a, *dst = tmp;
    for (int shift = 0; shift < 33; shift += 11) {
        int64_t count[2048];
        int64_t pos[2048];
        for (int i = 0; i < 2048; i++) count[i] = 0;
        for (int64_t i = 0; i < n; i++) count[(src[i] >> shift) & 2047]++;
        int64_t acc = 0;
        for (int i = 0; i < 2048; i++) { pos[i] = acc; acc += count[i]; }
        for (int64_t i = 0; i < n; i++) dst[pos[(src[i] >> shift) & 2047]++] = src[i];
        int64_t *t = src; src = dst; dst = t;
    }
    if (src != a) {
        for (int64_t i = 0; i < n; i++) a[i] = src[i];
    }
    free(tmp);
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 2000000;
    int64_t *a = malloc((size_t)n * sizeof(int64_t));
    int64_t st = 42;
    for (int64_t i = 0; i < n; i++) {
        st = (st * 1103515245LL + 12345LL) & 2147483647LL;
        a[i] = st;
    }
    radix_sort(a, n);
    int64_t checksum = 0;
    for (int64_t i = 0; i < n; i++) {
        if (i > 0 && a[i - 1] > a[i]) return 2;
        checksum = (checksum * 31 + a[i]) & 2147483647LL;
    }
    printf("%lld\n", (long long)checksum);
    free(a);
    return 0;
}

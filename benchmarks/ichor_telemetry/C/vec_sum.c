#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static int64_t sum_passes(const int64_t *v, int64_t n, int64_t passes) {
    int64_t acc = 0;
    for (int64_t p = 0; p < passes; p++) {
        for (int64_t i = 0; i < n; i++) acc += v[i];
    }
    return acc;
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 1000000;
    int64_t *v = malloc((size_t)n * sizeof(int64_t));
    for (int64_t i = 0; i < n; i++) v[i] = (i * 17 + 3) % 997;
    printf("%lld\n", (long long)sum_passes(v, n, 500));
    free(v);
    return 0;
}

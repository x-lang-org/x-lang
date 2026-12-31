#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 100000000;
    int64_t *a = malloc((size_t)n * sizeof(int64_t));
    for (int64_t i = 0; i < n; i++) a[i] = (i * 13 + 7) & 255;
    int64_t s = 0;
    for (int64_t i = 0; i < n; i++) s += a[i];
    printf("%lld\n", (long long)s);
    free(a);
    return 0;
}

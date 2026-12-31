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
    const int64_t n = 50000000;
    unsigned char *is_comp = calloc((size_t)n, 1);
    for (int64_t p = 2; p * p < n; p++) {
        if (is_comp[p] == 0) {
            for (int64_t j = p * p; j < n; j += p) is_comp[j] = 1;
        }
    }
    int64_t count = 0, sum = 0;
    for (int64_t i = 2; i < n; i++) {
        if (is_comp[i] == 0) { count++; sum += i; }
    }
    printf("%lld\n", (long long)(count ^ sum));
    free(is_comp);
    return 0;
}

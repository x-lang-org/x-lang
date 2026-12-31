#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdint.h>
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    int64_t acc = 42;
    for (int64_t n = 50000000; n > 0; n--) acc = (acc * 1103515245LL + 12345LL) & 2147483647LL;
    printf("%lld\n", (long long)acc);
    return 0;
}

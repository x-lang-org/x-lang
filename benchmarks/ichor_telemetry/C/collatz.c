#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdint.h>
static int64_t collatz_steps(int64_t start) {
    int64_t n = start;
    int64_t steps = 0;
    while (n != 1) {
        if (n % 2 == 0) { n = n / 2; } else { n = n * 3 + 1; }
        steps++;
    }
    return steps;
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    int64_t total = 0;
    for (int64_t i = 1; i <= 1000000; i++) { total += collatz_steps(i); }
    printf("%lld\n", (long long)total);
    return 0;
}

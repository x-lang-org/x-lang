#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static uint32_t table[256];
static void make_table(void) {
    for (uint32_t i = 0; i < 256; i++) {
        uint32_t c = i;
        for (int k = 0; k < 8; k++) c = (c & 1u) ? ((c >> 1) ^ 0x82F63B78u) : (c >> 1);
        table[i] = c;
    }
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    make_table();
    const int64_t n = 100000000;
    unsigned char *b = calloc((size_t)n, 1);
    for (int64_t i = 0; i < n; i += 4096) b[i] = (unsigned char)((i * 19 + 7) & 255);
    uint32_t crc = 0xFFFFFFFFu;
    for (int64_t i = 0; i < n; i++) crc = table[(crc ^ b[i]) & 255u] ^ (crc >> 8);
    crc ^= 0xFFFFFFFFu;
    printf("%u\n", (unsigned)crc);
    free(b);
    return 0;
}

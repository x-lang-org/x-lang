#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static int b64val(int c) {
    if (c >= 'A' && c <= 'Z') return c - 'A';
    if (c >= 'a' && c <= 'z') return c - 'a' + 26;
    if (c >= '0' && c <= '9') return c - '0' + 52;
    if (c == '+') return 62;
    if (c == '/') return 63;
    return -1;
}
static const char B64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 33554432;
    unsigned char *b = calloc((size_t)n, 1);
    for (int64_t i = 0; i < n; i += 4096) b[i] = (unsigned char)((i * 13 + 5) & 255);
    const int64_t enc_len = ((n + 2) / 3) * 4;
    char *enc = malloc((size_t)enc_len);
    int64_t o = 0;
    for (int64_t i = 0; i < n; i += 3) {
        uint32_t b0 = b[i];
        uint32_t b1 = (i + 1 < n) ? b[i + 1] : 0;
        uint32_t b2 = (i + 2 < n) ? b[i + 2] : 0;
        uint32_t v = (b0 << 16) | (b1 << 8) | b2;
        enc[o++] = B64[(v >> 18) & 63];
        enc[o++] = B64[(v >> 12) & 63];
        enc[o++] = (i + 1 < n) ? B64[(v >> 6) & 63] : '=';
        enc[o++] = (i + 2 < n) ? B64[v & 63] : '=';
    }
    unsigned char *dec = malloc((size_t)n);
    int64_t d = 0;
    for (int64_t i = 0; i < enc_len; i += 4) {
        int v0 = b64val(enc[i]), v1 = b64val(enc[i + 1]);
        int v2 = enc[i + 2] == '=' ? -1 : b64val(enc[i + 2]);
        int v3 = enc[i + 3] == '=' ? -1 : b64val(enc[i + 3]);
        if (v0 < 0 || v1 < 0) return 3;
        uint32_t v = ((uint32_t)v0 << 18) | ((uint32_t)v1 << 12) |
                     ((v2 < 0 ? 0u : (uint32_t)v2) << 6) | (v3 < 0 ? 0u : (uint32_t)v3);
        dec[d++] = (unsigned char)((v >> 16) & 255);
        if (v2 >= 0) dec[d++] = (unsigned char)((v >> 8) & 255);
        if (v3 >= 0) dec[d++] = (unsigned char)(v & 255);
    }
    if (d != n) return 4;
    int64_t sum = d;
    for (int64_t j = 0; j < d; j += 4096) sum += dec[j];
    printf("%lld\n", (long long)sum);
    free(b); free(enc); free(dec);
    return 0;
}

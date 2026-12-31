#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <stdint.h>
static inline double eval_a(int64_t i, int64_t j) {
    int64_t ij = i + j;
    return 1.0 / (double)((ij * (ij + 1)) / 2 + i + 1);
}
static void mult_av(int64_t n, const double *v, double *out) {
    for (int64_t i = 0; i < n; i++) {
        double s = 0;
        for (int64_t j = 0; j < n; j++) s += eval_a(i, j) * v[j];
        out[i] = s;
    }
}
static void mult_atv(int64_t n, const double *v, double *out) {
    for (int64_t i = 0; i < n; i++) {
        double s = 0;
        for (int64_t j = 0; j < n; j++) s += eval_a(j, i) * v[j];
        out[i] = s;
    }
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    const int64_t n = 2000;
    double *u = malloc(n * 8), *v = malloc(n * 8), *t = malloc(n * 8);
    for (int64_t i = 0; i < n; i++) { u[i] = 1.0; v[i] = 0.0; t[i] = 0.0; }
    for (int k = 0; k < 10; k++) {
        mult_av(n, u, t); mult_atv(n, t, v); mult_av(n, v, t); mult_atv(n, t, u);
    }
    double vbv = 0, vv = 0;
    for (int64_t i = 0; i < n; i++) { vbv += u[i] * v[i]; vv += v[i] * v[i]; }
    printf("%lld\n", (long long)(int64_t)(sqrt(vbv / vv) * 1000000000.0));
    free(u); free(v); free(t);
    return 0;
}

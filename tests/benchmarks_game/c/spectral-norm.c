/* Spectral-norm benchmark — C reference implementation.
 *
 * Same matrix definition, iteration count and 9-digit formatting as
 * spectral-norm.toml.
 */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

#ifndef N
#define N 100
#endif

static double eval_A(int i, int j) {
    long long ij = (long long)i + j;
    return 1.0 / (double)((ij * (ij + 1) / 2 + i + 1));
}

static void eval_A_times_u(int n, const double *u, double *au) {
    for (int i = 0; i < n; i++) {
        double sum = 0.0;
        for (int j = 0; j < n; j++)
            sum = sum + eval_A(i, j) * u[j];
        au[i] = sum;
    }
}

static void eval_At_times_u(int n, const double *u, double *atu) {
    for (int i = 0; i < n; i++) {
        double sum = 0.0;
        for (int j = 0; j < n; j++)
            sum = sum + eval_A(j, i) * u[j];
        atu[i] = sum;
    }
}

static void eval_AtA_times_u(int n, const double *u, double *atu,
                             double *temp) {
    eval_A_times_u(n, u, temp);
    eval_At_times_u(n, temp, atu);
}

static void format_float_9(char *out, double x) {
    const char *sign = "";
    double v = x;
    if (v < 0.0) {
        sign = "-";
        v = -v;
    }
    v = v + 0.0000000005;
    long long ip = (long long)floor(v);
    double fp = v - (double)ip;
    char frac[10];
    double temp = fp;
    for (int i = 0; i < 9; i++) {
        temp = temp * 10.0;
        long long digit = (long long)floor(temp);
        frac[i] = (char)('0' + digit);
        temp = temp - (double)digit;
    }
    frac[9] = '\0';
    sprintf(out, "%s%lld.%s", sign, ip, frac);
}

int main(void) {
    const int n = N;
    double *u = (double *)malloc((size_t)n * sizeof(double));
    double *v = (double *)malloc((size_t)n * sizeof(double));
    double *temp = (double *)malloc((size_t)n * sizeof(double));
    for (int i = 0; i < n; i++) {
        u[i] = 1.0;
        v[i] = 0.0;
        temp[i] = 0.0;
    }

    for (int i = 0; i < 10; i++) {
        eval_AtA_times_u(n, u, v, temp);
        eval_AtA_times_u(n, v, u, temp);
    }

    double vBv = 0.0;
    double vv = 0.0;
    for (int j = 0; j < n; j++) {
        vBv = vBv + u[j] * v[j];
        vv = vv + v[j] * v[j];
    }

    char buf[64];
    format_float_9(buf, sqrt(vBv / vv));
    printf("%s\n", buf);

    free(u);
    free(v);
    free(temp);
    return 0;
}

/* Pidigits benchmark — C reference implementation.
 *
 * Uses the same Rabinowitz–Wagon spigot as the X runtime helper so the digit
 * sequence is identical, then prints 10-digit chunks with the same padding.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifndef N_DIGITS
#define N_DIGITS 27
#endif

static char *compute_pi_digits(long long n) {
    if (n <= 0) {
        char *empty = (char *)malloc(1);
        empty[0] = '\0';
        return empty;
    }

    long long want = n + 1;
    long long len = (10 * want) / 3 + 2;
    int *a = (int *)malloc((size_t)len * sizeof(int));
    for (long long i = 0; i < len; i++)
        a[i] = 2;

    char *buf = (char *)malloc((size_t)want + 2);
    long long produced = 0;
    int nines = 0;
    int predigit = 0;

    while (produced < want) {
        long long q = 0;
        for (long long i = len - 1; i >= 0; i--) {
            long long x = 10 * (long long)a[i] + q * (i + 1);
            a[i] = (int)(x % (2 * i + 1));
            q = x / (2 * i + 1);
        }
        a[0] = (int)(q % 10);
        q = q / 10;
        if (q == 9) {
            nines++;
        } else if (q == 10) {
            buf[produced++] = (char)('0' + predigit + 1);
            for (int k = 0; k < nines && produced < want; k++)
                buf[produced++] = '0';
            predigit = 0;
            nines = 0;
        } else {
            buf[produced++] = (char)('0' + predigit);
            predigit = (int)q;
            for (int k = 0; k < nines && produced < want; k++)
                buf[produced++] = '9';
            nines = 0;
        }
    }
    free(a);

    char *out = (char *)malloc((size_t)n + 1);
    memcpy(out, buf + 1, (size_t)n);
    out[n] = '\0';
    free(buf);
    return out;
}

int main(void) {
    const long long n = N_DIGITS;
    char *digits = compute_pi_digits(n);
    long long len = (long long)strlen(digits);

    for (long long i = 0; i < len; i += 10) {
        long long chunk = (i + 10 <= len) ? 10 : len - i;
        fwrite(digits + i, 1, (size_t)chunk, stdout);
        for (long long pad = chunk; pad < 10; pad++)
            putchar(' ');
        printf("\t:%lld\n", i + chunk);
    }
    free(digits);
    return 0;
}

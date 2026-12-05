/* Fannkuch-redux benchmark — C reference implementation.
 *
 * Same permutation walk, checksum parity and output as fannkuch-redux.toml.
 */
#include <stdio.h>
#include <stdlib.h>

#ifndef N
#define N 7
#endif

int main(void) {
    const int n = N;
    int *perm = (int *)malloc((size_t)n * sizeof(int));
    int *perm1 = (int *)malloc((size_t)n * sizeof(int));
    int *count = (int *)malloc((size_t)n * sizeof(int));

    for (int i = 0; i < n; i++)
        perm1[i] = i;

    int r = n;
    int max_flips = 0;
    long long checksum = 0;
    int perm_count = 0;
    int running = 1;

    while (running) {
        while (r != 1) {
            count[r - 1] = r;
            r--;
        }

        for (int k = 0; k < n; k++)
            perm[k] = perm1[k];

        int flips = 0;
        int k0 = perm[0];
        if (k0 != 0) {
            flips = 0;
            for (;;) {
                for (int lo = 1, hi = k0 - 1; lo < hi; lo++, hi--) {
                    int t = perm[lo];
                    perm[lo] = perm[hi];
                    perm[hi] = t;
                }
                int t = perm[0];
                perm[0] = perm[k0];
                perm[k0] = t;
                flips++;
                k0 = perm[0];
                if (k0 == 0)
                    break;
            }
            if (flips > max_flips)
                max_flips = flips;
        }

        if (perm_count % 2 == 0)
            checksum += flips;
        else
            checksum -= flips;

        int next_perm = 1;
        while (next_perm) {
            if (r == n) {
                printf("%lld\n", checksum);
                running = 0;
                next_perm = 0;
            } else {
                int first = perm1[0];
                for (int j = 0; j < r; j++)
                    perm1[j] = perm1[j + 1];
                perm1[r] = first;

                count[r]--;
                if (count[r] > 0) {
                    next_perm = 0;
                } else {
                    r++;
                }
            }
        }
        perm_count++;
    }

    printf("Pfannkuchen(%d) = %d\n", n, max_flips);
    free(perm);
    free(perm1);
    free(count);
    return 0;
}

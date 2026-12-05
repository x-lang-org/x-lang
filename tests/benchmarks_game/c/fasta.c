/* Fasta DNA sequence generator — C reference implementation.
 *
 * Same generator, probabilities and 60-column wrapping as fasta.toml.
 */
#include <stdio.h>
#include <string.h>

#ifndef N_BASES
#define N_BASES 1000
#endif

static const char ALU[] =
    "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA";

static const char IUB_CHARS[] = "acgtBDHKMNRSVWY";
static const double IUB_PROBS[] = {0.27, 0.39, 0.51, 0.78, 0.80, 0.82,
                                   0.84, 0.86, 0.88, 0.90, 0.92, 0.94,
                                   0.96, 0.98, 1.00};
static const char HOMO_CHARS[] = "acgt";
static const double HOMO_PROBS[] = {0.3029549426680, 0.5009432431601,
                                    0.6984905497992, 1.0000000000000};

static double next_random(long long *state) {
    long long last = *state;
    long long next = (last * 3877 + 29573) % 139968;
    *state = next;
    return (double)next / 139968.0;
}

static char select_random(const char *chars, const double *probs, int n,
                          long long *state) {
    double r = next_random(state);
    for (int i = 0; i < n; i++) {
        if (r < probs[i])
            return chars[i];
    }
    return chars[n - 1];
}

static void make_repeated_fasta(const char *desc, const char *alu, long long n) {
    printf("%s\n", desc);
    size_t alu_len = strlen(alu);
    long long i = 0;
    int line = 0;
    while (i < n) {
        putchar(alu[i % (long long)alu_len]);
        line++;
        if (line == 60) {
            putchar('\n');
            line = 0;
        }
        i++;
    }
    if (line > 0)
        putchar('\n');
}

static void make_random_fasta(const char *desc, const char *chars,
                              const double *probs, int nchars, long long n,
                              long long *state) {
    printf("%s\n", desc);
    long long i = 0;
    int line = 0;
    while (i < n) {
        putchar(select_random(chars, probs, nchars, state));
        line++;
        if (line == 60) {
            putchar('\n');
            line = 0;
        }
        i++;
    }
    if (line > 0)
        putchar('\n');
}

int main(void) {
    long long last_state = 42;
    const long long n = N_BASES;

    make_repeated_fasta(">ONE Homo sapiens alu", ALU, n);
    make_random_fasta(">TWO IUB ambiguity codes", IUB_CHARS, IUB_PROBS,
                      (int)sizeof(IUB_CHARS) - 1, n, &last_state);
    make_random_fasta(">THREE Homo sapiens frequency", HOMO_CHARS, HOMO_PROBS,
                      (int)sizeof(HOMO_CHARS) - 1, n, &last_state);
    return 0;
}

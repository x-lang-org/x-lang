/* Reverse-complement benchmark — C reference implementation.
 *
 * Same record handling, complement table and 60-column wrapping as
 * reverse-complement.toml.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned char complement[256];

static void init_complement(void) {
    for (int i = 0; i < 256; i++)
        complement[i] = (unsigned char)i;
    complement['A'] = 'T';
    complement['a'] = 'T';
    complement['T'] = 'A';
    complement['t'] = 'A';
    complement['U'] = 'A';
    complement['u'] = 'A';
    complement['C'] = 'G';
    complement['c'] = 'G';
    complement['G'] = 'C';
    complement['g'] = 'C';
    complement['R'] = 'Y';
    complement['r'] = 'Y';
    complement['Y'] = 'R';
    complement['y'] = 'R';
    complement['S'] = 'S';
    complement['s'] = 'S';
    complement['W'] = 'W';
    complement['w'] = 'W';
    complement['K'] = 'M';
    complement['k'] = 'M';
    complement['M'] = 'K';
    complement['m'] = 'K';
    complement['B'] = 'V';
    complement['b'] = 'V';
    complement['D'] = 'H';
    complement['d'] = 'H';
    complement['H'] = 'D';
    complement['h'] = 'D';
    complement['V'] = 'B';
    complement['v'] = 'B';
    complement['N'] = 'N';
    complement['n'] = 'N';
}

static void print_reverse_complement(const unsigned char *seq, size_t len) {
    int line = 0;
    for (size_t i = len; i > 0; i--) {
        putchar(complement[seq[i - 1]]);
        line++;
        if (line == 60) {
            putchar('\n');
            line = 0;
        }
    }
    if (line > 0)
        putchar('\n');
}

int main(void) {
    init_complement();

    size_t cap = 1 << 20;
    char *line = (char *)malloc(cap);
    size_t seq_cap = 1 << 20;
    size_t seq_len = 0;
    unsigned char *seq = (unsigned char *)malloc(seq_cap);

    while (fgets(line, (int)cap, stdin)) {
        size_t len = strlen(line);
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
            line[--len] = '\0';
        if (len == 0)
            continue;

        if (line[0] == '>') {
            print_reverse_complement(seq, seq_len);
            seq_len = 0;
            printf("%s\n", line);
        } else {
            if (seq_len + len > seq_cap) {
                while (seq_len + len > seq_cap)
                    seq_cap *= 2;
                seq = (unsigned char *)realloc(seq, seq_cap);
            }
            memcpy(seq + seq_len, line, len);
            seq_len += len;
        }
    }
    print_reverse_complement(seq, seq_len);

    free(seq);
    free(line);
    return 0;
}

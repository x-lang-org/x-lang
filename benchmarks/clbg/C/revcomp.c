/* CLBG benchmark: reverse-complement (C, single-threaded, stdlib only)
 *
 * Reads FASTA records line by line from stdin, buffers each sequence in a
 * geometrically growing byte array, and writes its reverse complement in
 * 60-column lines.  Complements are uppercase, matching CLBG output.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif

static unsigned char complement_table[256];

static void init_complement_table(void) {
    for (int i = 0; i < 256; i++) complement_table[i] = (unsigned char)i;
    const char *from = "ACGTUMRWSYKVHDBNacgtumrwsykvhdbn";
    const char *to   = "TGCAAKYWSRMBDHVNTGCAAKYWSRMBDHVN";
    for (size_t i = 0; from[i] != '\0'; i++)
        complement_table[(unsigned char)from[i]] = (unsigned char)to[i];
}

typedef struct {
    unsigned char *data;
    size_t len;
    size_t cap;
} Seq;

static void seq_reserve(Seq *s, size_t extra) {
    if (s->len + extra <= s->cap) return;
    size_t cap = s->cap ? s->cap : (1u << 16);
    while (cap < s->len + extra) cap *= 2;
    unsigned char *p = (unsigned char *)realloc(s->data, cap);
    if (!p) {
        fprintf(stderr, "out of memory\n");
        exit(1);
    }
    s->data = p;
    s->cap = cap;
}

static void write_sequence(const Seq *s) {
    static unsigned char outbuf[1u << 16];
    size_t outlen = 0;
    unsigned char line[61];
    size_t i = s->len;
    while (i > 0) {
        size_t col = 0;
        while (i > 0 && col < 60) {
            unsigned char c = s->data[--i];
            line[col++] = complement_table[c];
        }
        if (outlen + col + 1 > sizeof outbuf) {
            fwrite(outbuf, 1, outlen, stdout);
            outlen = 0;
        }
        memcpy(outbuf + outlen, line, col);
        outlen += col;
        outbuf[outlen++] = '\n';
    }
    if (outlen) fwrite(outbuf, 1, outlen, stdout);
}

int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdin), _O_BINARY);
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    init_complement_table();

    static char input_buf[1u << 20];
    setvbuf(stdin, input_buf, _IOFBF, sizeof input_buf);

    char line[4096];
    Seq seq = { NULL, 0, 0 };
    int have_seq = 0;

    while (fgets(line, sizeof line, stdin)) {
        if (line[0] == '>') {
            if (have_seq) {
                write_sequence(&seq);
                seq.len = 0;
            }
            size_t n = strlen(line);
            while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r')) n--;
            fwrite(line, 1, n, stdout);
            fputc('\n', stdout);
            have_seq = 1;
        } else if (have_seq) {
            size_t n = strlen(line);
            while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r')) n--;
            if (n) {
                seq_reserve(&seq, n);
                memcpy(seq.data + seq.len, line, n);
                seq.len += n;
            }
        }
    }
    if (have_seq) write_sequence(&seq);
    free(seq.data);
    return 0;
}

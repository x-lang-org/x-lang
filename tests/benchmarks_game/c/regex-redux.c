/* Regex-redux benchmark — C reference implementation.
 *
 * Same stdin handling, pattern set, replacement pipeline and output as
 * regex-redux.toml. The matcher reproduces the X runtime's semantics:
 * a pattern is split on every top-level '|', each alternative is matched as a
 * fixed-length sequence of literals and [...] classes, and counts of the
 * alternatives are summed (non-overlapping within each alternative).
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    unsigned char is_class;
    unsigned char ch;
    unsigned char bits[32];
} Item;

/* strtok-like split on '|' (empty fields skipped), in place. */
static int split_alts(char *dup, char *toks[], int max) {
    int n = 0;
    char *p = dup;
    while (*p) {
        while (*p == '|')
            p++;
        if (!*p)
            break;
        char *start = p;
        while (*p && *p != '|')
            p++;
        if (*p == '|') {
            *p = '\0';
            p++;
        }
        if (n < max)
            toks[n++] = start;
    }
    return n;
}

static int parse_items(const char *pat, Item *items, int max) {
    int n = 0;
    const char *p = pat;
    while (*p && n < max) {
        if (*p == '[') {
            p++;
            memset(items[n].bits, 0, sizeof(items[n].bits));
            items[n].is_class = 1;
            items[n].ch = 0;
            while (*p && *p != ']') {
                unsigned char c = (unsigned char)*p;
                items[n].bits[c >> 3] |= (unsigned char)(1u << (c & 7));
                p++;
            }
            if (*p == ']')
                p++;
            n++;
        } else {
            items[n].is_class = 0;
            items[n].ch = (unsigned char)*p;
            memset(items[n].bits, 0, sizeof(items[n].bits));
            n++;
            p++;
        }
    }
    return n;
}

static int match_at(const char *text, size_t tlen, size_t pos,
                    const Item *items, int n) {
    if (pos + (size_t)n > tlen)
        return 0;
    for (int i = 0; i < n; i++) {
        unsigned char c = (unsigned char)text[pos + i];
        if (items[i].is_class) {
            if (!((items[i].bits[c >> 3] >> (c & 7)) & 1))
                return 0;
        } else if (c != items[i].ch) {
            return 0;
        }
    }
    return 1;
}

static long long count_one(const char *text, size_t tlen, const char *pattern) {
    size_t plen = strlen(pattern);
    char *dup = (char *)malloc(plen + 1);
    memcpy(dup, pattern, plen + 1);
    char *toks[64];
    int nalt = split_alts(dup, toks, 64);
    long long total = 0;

    for (int a = 0; a < nalt; a++) {
        Item items[64];
        int n = parse_items(toks[a], items, 64);
        if (n == 0)
            continue;
        size_t i = 0;
        while (i + (size_t)n <= tlen) {
            if (match_at(text, tlen, i, items, n)) {
                total++;
                i += (size_t)n;
            } else {
                i++;
            }
        }
    }
    free(dup);
    return total;
}

static void ensure(char **buf, size_t *cap, size_t need) {
    if (need <= *cap)
        return;
    while (*cap < need)
        *cap *= 2;
    *buf = (char *)realloc(*buf, *cap);
}

static char *replace_all(const char *text, const char *pattern,
                         const char *replacement) {
    size_t tlen = strlen(text);
    size_t plen = strlen(pattern);
    char *dup = (char *)malloc(plen + 1);
    memcpy(dup, pattern, plen + 1);
    char *toks[64];
    int nalt = split_alts(dup, toks, 64);

    Item items[64][64];
    int lens[64];
    for (int a = 0; a < nalt; a++)
        lens[a] = parse_items(toks[a], items[a], 64);

    size_t cap = tlen + strlen(replacement) * 8 + 64;
    char *out = (char *)malloc(cap);
    size_t olen = 0;
    size_t i = 0;
    while (i < tlen) {
        int matched = 0;
        for (int a = 0; a < nalt; a++) {
            int n = lens[a];
            if (n > 0 && match_at(text, tlen, i, items[a], n)) {
                size_t rlen = strlen(replacement);
                ensure(&out, &cap, olen + rlen + 1);
                memcpy(out + olen, replacement, rlen);
                olen += rlen;
                i += (size_t)n;
                matched = 1;
                break;
            }
        }
        if (!matched) {
            ensure(&out, &cap, olen + 2);
            out[olen++] = text[i++];
        }
    }
    ensure(&out, &cap, olen + 1);
    out[olen] = '\0';
    free(dup);
    return out;
}

static void append(char **buf, size_t *len, size_t *cap, const char *s,
                   size_t n) {
    if (*len + n + 1 > *cap) {
        while (*len + n + 1 > *cap)
            *cap *= 2;
        *buf = (char *)realloc(*buf, *cap);
    }
    memcpy(*buf + *len, s, n);
    *len += n;
    (*buf)[*len] = '\0';
}

int main(void) {
    size_t line_cap = 1 << 20;
    char *line = (char *)malloc(line_cap);

    size_t seq_cap = 1 << 16;
    size_t seq_len = 0;
    char *seq = (char *)malloc(seq_cap);
    seq[0] = '\0';

    long long initial_len = 0;
    while (fgets(line, (int)line_cap, stdin)) {
        size_t len = strlen(line);
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
            line[--len] = '\0';
        if (len > 0) {
            initial_len += (long long)len + 1;
            if (line[0] != '>')
                append(&seq, &seq_len, &seq_cap, line, len);
        } else {
            initial_len += 1;
        }
    }

    const long long clean_len = (long long)seq_len;

    static const char *patterns[9] = {
        "agggtaaa|tttaccct",
        "[cgt]gggtaaa|tttaccc[acg]",
        "a[act]ggtaaa|tttacc[agt]t",
        "ag[act]gtaaa|tttac[agt]ct",
        "agg[act]taaa|ttta[agt]cct",
        "aggg[acg]aaa|ttt[cgt]ccct",
        "agggt[cgt]aa|tt[acg]accct",
        "agggta[cgt]a|t[acg]taccct",
        "agggtaa[cgt]|[acg]ttaccct",
    };
    for (int i = 0; i < 9; i++)
        printf("%s %lld\n", patterns[i], count_one(seq, seq_len, patterns[i]));

    static const char *from[11] = {"B", "D", "H", "K", "M", "N",
                                   "R", "S", "V", "W", "Y"};
    static const char *to[11] = {
        "(c|g|t)", "(a|g|t)", "(a|c|t)", "(g|t)", "(a|c)", "(a|c|g|t)",
        "(a|g)",   "(c|g)",   "(a|c|g)", "(a|t)", "(c|t)"};
    char *replaced = seq;
    for (int i = 0; i < 11; i++) {
        char *next = replace_all(replaced, from[i], to[i]);
        if (replaced != seq)
            free(replaced);
        replaced = next;
    }

    printf("\n%lld\n%lld\n%zu\n", initial_len, clean_len, strlen(replaced));

    if (replaced != seq)
        free(replaced);
    free(seq);
    free(line);
    return 0;
}

/* K-nucleotide benchmark — C reference implementation.
 *
 * Same algorithm class as the X and Rust references: k-mers are materialised
 * as short strings and counted in a hash table (the standard Benchmarks Game
 * formulation).  Keys are FNV-1a hashed, stored in open-addressing slots and
 * compared with memcmp; key bytes are copied into a bump arena, so the table
 * never frees individual keys.  Output format and sort order match
 * k-nucleotide.toml byte for byte.
 */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---------------------------------------------------------------- arena */

static char *arena_cur = NULL;
static size_t arena_left = 0;

static void *arena_alloc(size_t n) {
    n = (n + 15u) & ~(size_t)15u;
    if (n == 0)
        n = 16;
    if (n > arena_left) {
        size_t chunk = n > (size_t)(1 << 20) ? n : (size_t)(1 << 20);
        arena_cur = (char *)malloc(chunk);
        if (!arena_cur) {
            fprintf(stderr, "out of memory\n");
            return NULL;
        }
        arena_left = chunk;
    }
    void *p = arena_cur;
    arena_cur += n;
    arena_left -= n;
    return p;
}

/* ------------------------------------------------------------ hash table */

typedef struct {
    const char *key; /* NULL = empty slot */
    long long count;
    unsigned long long hash;
} Slot;

typedef struct {
    Slot *slots;
    size_t cap; /* power of two */
    int k;
} Table;

static unsigned long long hash_bytes(const char *s, size_t n) {
    unsigned long long h = 1469598103934665603ULL;
    for (size_t i = 0; i < n; i++) {
        h ^= (unsigned long long)(unsigned char)s[i];
        h *= 1099511628211ULL;
    }
    return h;
}

static size_t next_pow2(size_t x) {
    size_t p = 1;
    while (p < x)
        p <<= 1;
    return p;
}

static void table_init(Table *t, size_t cap, int k) {
    t->cap = cap;
    t->k = k;
    t->slots = (Slot *)calloc(cap, sizeof(Slot));
    if (!t->slots) {
        fprintf(stderr, "out of memory\n");
        exit(1);
    }
}

static void table_free(Table *t) { free(t->slots); }

static void table_add(Table *t, const char *key, unsigned long long h) {
    size_t mask = t->cap - 1;
    size_t idx = (size_t)h & mask;
    for (;;) {
        Slot *s = &t->slots[idx];
        if (!s->key) {
            char *copy = (char *)arena_alloc((size_t)t->k + 1);
            memcpy(copy, key, (size_t)t->k);
            copy[t->k] = '\0';
            s->key = copy;
            s->hash = h;
            s->count = 1;
            return;
        }
        if (s->hash == h && memcmp(s->key, key, (size_t)t->k) == 0) {
            s->count++;
            return;
        }
        idx = (idx + 1) & mask;
    }
}

static long long table_get(const Table *t, const char *key) {
    size_t mask = t->cap - 1;
    unsigned long long h = hash_bytes(key, (size_t)t->k);
    size_t idx = (size_t)h & mask;
    for (;;) {
        const Slot *s = &t->slots[idx];
        if (!s->key)
            return 0;
        if (s->hash == h && memcmp(s->key, key, (size_t)t->k) == 0)
            return s->count;
        idx = (idx + 1) & mask;
    }
}

/* -------------------------------------------------------------- output */

static void format_float_3(char *out, double x) {
    double v = x;
    if (v < 0.0)
        v = -v;
    v = v + 0.0005;
    long long ip = (long long)floor(v);
    double fp = v - (double)ip;
    char frac[4];
    double temp = fp;
    for (int i = 0; i < 3; i++) {
        temp = temp * 10.0;
        long long digit = (long long)floor(temp);
        frac[i] = (char)('0' + digit);
        temp = temp - (double)digit;
    }
    frac[3] = '\0';
    sprintf(out, "%lld.%s", ip, frac);
}

typedef struct {
    char key[8];
    long long count;
} Entry;

static int cmp_entries(const void *a, const void *b) {
    const Entry *ea = (const Entry *)a;
    const Entry *eb = (const Entry *)b;
    if (ea->count != eb->count)
        return ea->count > eb->count ? -1 : 1;
    return strcmp(ea->key, eb->key);
}

static const char *BASE_CHARS = "ACGT";

static void print_sorted(const Table *t, int k, double total) {
    Entry entries[64];
    int n = 0;
    for (int a = 0; a < 4; a++) {
        for (int b = 0; b < (k == 2 ? 4 : 1); b++) {
            entries[n].key[0] = BASE_CHARS[a];
            if (k == 2) {
                entries[n].key[1] = BASE_CHARS[b];
                entries[n].key[2] = '\0';
            } else {
                entries[n].key[1] = '\0';
            }
            entries[n].count = table_get(t, entries[n].key);
            n++;
        }
    }
    qsort(entries, (size_t)n, sizeof(Entry), cmp_entries);
    for (int i = 0; i < n; i++) {
        if (entries[i].count > 0) {
            char pct[32];
            double percent = (double)entries[i].count * 100.0 / total;
            format_float_3(pct, percent);
            printf("%s %s\n", entries[i].key, pct);
        }
    }
    printf("\n");
}

static void print_count(const Table *t, const char *key_str) {
    printf("%lld %s\n", table_get(t, key_str), key_str);
}

static void count_k(const unsigned char *seq, size_t len, int k, Table *t) {
    size_t positions = len >= (size_t)k ? len - (size_t)k + 1 : 0;
    size_t want = next_pow2(positions * 2 + 1);
    if (want < 16)
        want = 16;
    table_init(t, want, k);
    char kmer[32];
    for (size_t pos = 0; pos + (size_t)k <= len; pos++) {
        memcpy(kmer, seq + pos, (size_t)k);
        kmer[k] = '\0';
        table_add(t, kmer, hash_bytes(kmer, (size_t)k));
    }
}

int main(void) {
    size_t line_cap = 1 << 20;
    char *line = (char *)malloc(line_cap);

    size_t seq_cap = 1 << 16;
    size_t seq_len = 0;
    unsigned char *seq = (unsigned char *)malloc(seq_cap);

    int reading = 0;
    while (fgets(line, (int)line_cap, stdin)) {
        size_t len = strlen(line);
        while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
            line[--len] = '\0';
        if (len == 0)
            continue;
        if (line[0] == '>') {
            reading = (strncmp(line, ">THREE", 6) == 0);
        } else if (reading) {
            if (seq_len + len > seq_cap) {
                while (seq_len + len > seq_cap)
                    seq_cap *= 2;
                seq = (unsigned char *)realloc(seq, seq_cap);
            }
            for (size_t i = 0; i < len; i++) {
                unsigned char c = (unsigned char)line[i];
                if (c == 'a')
                    c = 'A';
                else if (c == 'c')
                    c = 'C';
                else if (c == 'g')
                    c = 'G';
                else if (c == 't')
                    c = 'T';
                seq[seq_len++] = c;
            }
        }
    }

    const double total = (double)seq_len;
    if (total > 0.0) {
        Table t;

        count_k(seq, seq_len, 1, &t);
        print_sorted(&t, 1, total);
        table_free(&t);

        count_k(seq, seq_len, 2, &t);
        print_sorted(&t, 2, total - 1.0);
        table_free(&t);

        static const int qk[5] = {3, 4, 6, 12, 18};
        static const char *q[5] = {"GGT", "GGTA", "GGTATT", "GGTATTTTAATT",
                                   "GGTATTTTAATTTATAGT"};
        for (int i = 0; i < 5; i++) {
            count_k(seq, seq_len, qk[i], &t);
            print_count(&t, q[i]);
            table_free(&t);
        }
    }

    free(seq);
    free(line);
    return 0;
}

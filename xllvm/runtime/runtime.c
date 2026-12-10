/* xllvm runtime: linked into every program the MLIR/LLVM backend emits.
 * Written in C23; only libc is assumed. This is intentionally tiny -
 * the compiled program does the real work through LLVM IR.
 */

#include "runtime.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#endif

static int64_t g_argc = 0;
static char **g_argv = NULL;

void x_runtime_init(int64_t argc, char **argv) {
    g_argc = argc;
    g_argv = argv;
}

int64_t x_argument_count(void) { return g_argc; }

char *x_argument(int64_t index) {
    if (index < 0 || index >= g_argc || !g_argv) return "";
    return g_argv[index];
}

int64_t x_atoi(const char *s) { return s ? (int64_t)strtoll(s, NULL, 10) : 0; }

double x_atof(const char *s) { return s ? strtod(s, NULL) : 0.0; }

int64_t x_string_length(const char *s) { return s ? (int64_t)strlen(s) : 0; }

int64_t x_str_eq(const char *a, const char *b) {
    if (!a) a = "";
    if (!b) b = "";
    return strcmp(a, b) == 0;
}

char *x_substring(const char *s, int64_t start, int64_t end) {
    if (!s) s = "";
    int64_t len = (int64_t)strlen(s);
    if (start < 0) start = 0;
    if (end < start) end = start;
    if (start > len) start = len;
    if (end > len) end = len;
    size_t n = (size_t)(end - start);
    char *r = (char *)malloc(n + 1);
    memcpy(r, s + start, n);
    r[n] = '\0';
    return r;
}

void x_println_i64(int64_t v) { printf("%lld\n", (long long)v); }
void x_print_i64(int64_t v) { printf("%lld", (long long)v); }
void x_println_f64(double v) { printf("%.17g\n", v); }
void x_print_f64(double v) { printf("%.17g", v); }
void x_println_str(const char *s) { puts(s ? s : ""); }
void x_print_str(const char *s) { fputs(s ? s : "", stdout); }
void x_println_bool(bool v) { puts(v ? "true" : "false"); }
void x_print_bool(bool v) { fputs(v ? "true" : "false", stdout); }
void x_put_char(int64_t c) { putchar((int)c); }

char *x_str_concat(const char *a, const char *b) {
    if (!a) a = "";
    if (!b) b = "";
    size_t la = strlen(a), lb = strlen(b);
    char *r = (char *)malloc(la + lb + 1);
    memcpy(r, a, la);
    memcpy(r + la, b, lb + 1);
    return r;
}

char *x_to_string_i64(int64_t v) {
    char buf[32];
    snprintf(buf, sizeof(buf), "%lld", (long long)v);
    return x_str_concat(buf, "");
}

char *x_to_string_f64(double v) {
    char buf[64];
    snprintf(buf, sizeof(buf), "%.17g", v);
    return x_str_concat(buf, "");
}

char *x_to_string_bool(bool v) { return x_str_concat(v ? "true" : "false", ""); }

char *x_to_string_u32(int64_t v) {
    unsigned long long u = (unsigned long long)v & 0xFFFFFFFFull;
    char buf[32];
    snprintf(buf, sizeof(buf), "%llu", u);
    return x_str_concat(buf, "");
}

char *x_format_f64(double v, int64_t digits) {
    char buf[128];
    snprintf(buf, sizeof(buf), "%.*f", (int)digits, v);
    return x_str_concat(buf, "");
}

void x_zero_bytes(void *ptr, int64_t n) {
    if (ptr && n > 0) memset(ptr, 0, (size_t)n);
}

/* ---------- dynamic arrays ---------- */

typedef struct {
    int64_t len;
    int64_t cap;
    int64_t esize;
    unsigned char *data;
} XArr;

static XArr *arr_new(int64_t esize, int64_t cap) {
    XArr *a = (XArr *)calloc(1, sizeof(XArr));
    a->len = cap;
    a->cap = cap;
    a->esize = esize;
    if (cap > 0) a->data = (unsigned char *)calloc((size_t)cap, (size_t)esize);
    return a;
}

void *x_array_new(void) { return arr_new(8, 0); }

/* Parse a decimal number held as int64 character codes in an array slice. */
double x_atof_range(const void *arr, int64_t start, int64_t end) {
    const XArr *a = (const XArr *)arr;
    if (!a || !a->data || start < 0) return 0.0;
    if (end > a->len) end = a->len;
    if (end <= start) return 0.0;
    char buf[64];
    int64_t n = end - start;
    if (n > 63) n = 63;
    const int64_t *p = (const int64_t *)a->data;
    for (int64_t i = 0; i < n; i++) buf[i] = (char)p[start + i];
    buf[n] = '\0';
    return strtod(buf, NULL);
}

void *x_array_filled_i64(int64_t n, int64_t v) {
    if (n < 0) n = 0;
    XArr *a = arr_new(8, n);
    int64_t *p = (int64_t *)a->data;
    for (int64_t i = 0; i < n; i++) p[i] = v;
    return a;
}

void *x_array_filled_f64(int64_t n, double v) {
    if (n < 0) n = 0;
    XArr *a = arr_new(8, n);
    double *p = (double *)a->data;
    for (int64_t i = 0; i < n; i++) p[i] = v;
    return a;
}

void *x_array_filled_ptr(int64_t n, void *v) {
    if (n < 0) n = 0;
    XArr *a = arr_new(8, n);
    void **p = (void **)a->data;
    for (int64_t i = 0; i < n; i++) p[i] = v;
    return a;
}

static void arr_grow(XArr *a) {
    if (a->len < a->cap) return;
    int64_t cap = a->cap ? a->cap * 2 : 8;
    a->data = (unsigned char *)realloc(a->data, (size_t)cap * (size_t)a->esize);
    a->cap = cap;
}

void x_array_push_i64(void *arr, int64_t v) {
    XArr *a = (XArr *)arr;
    arr_grow(a);
    ((int64_t *)a->data)[a->len++] = v;
}

void x_array_push_f64(void *arr, double v) {
    XArr *a = (XArr *)arr;
    arr_grow(a);
    ((double *)a->data)[a->len++] = v;
}

void x_array_push_ptr(void *arr, void *v) {
    XArr *a = (XArr *)arr;
    arr_grow(a);
    ((void **)a->data)[a->len++] = v;
}

int64_t x_array_len(const void *arr) {
    return arr ? ((const XArr *)arr)->len : 0;
}

int64_t x_list_get_int_unchecked(void *arr, int64_t index) {
    return ((XArr *)arr)->data ? ((int64_t *)((XArr *)arr)->data)[index] : 0;
}

double x_list_get_double_unchecked(void *arr, int64_t index) {
    return ((XArr *)arr)->data ? ((double *)((XArr *)arr)->data)[index] : 0.0;
}

void x_list_set_int_unchecked(void *arr, int64_t index, int64_t v) {
    if (((XArr *)arr)->data) ((int64_t *)((XArr *)arr)->data)[index] = v;
}

void x_list_set_double_unchecked(void *arr, int64_t index, double v) {
    if (((XArr *)arr)->data) ((double *)((XArr *)arr)->data)[index] = v;
}

/* ---------- sum types (Option / Result) ---------- */

/* Enum-like values are 2-element i64 arrays: [tag, payload].  Option uses
 * None=0/Some=1, Result uses Ok=0/Err=1. */
static void *enum2(int64_t tag, int64_t payload) {
    void *a = x_array_filled_i64(2, tag);
    ((int64_t *)((XArr *)a)->data)[1] = payload;
    return a;
}

void *x_read_line(void) {
    size_t cap = 128, len = 0;
    char *buf = (char *)malloc(cap);
    int c = fgetc(stdin);
    if (c == EOF) {
        free(buf);
        return enum2(1, 0); /* Err("end of input") with a null payload */
    }
    while (c != EOF && c != '\n') {
        if (len + 1 >= cap) {
            cap *= 2;
            buf = (char *)realloc(buf, cap);
        }
        buf[len++] = (char)c;
        c = fgetc(stdin);
    }
    if (len > 0 && buf[len - 1] == '\r') len--;
    buf[len] = '\0';
    return enum2(0, (int64_t)(intptr_t)buf); /* Ok(line) */
}

/* ---------- string-keyed maps ---------- */

typedef struct {
    char *key;
    int64_t value;
} XMapEntry;

typedef struct {
    int64_t count;
    int64_t cap;
    XMapEntry *entries;
} XMap;

void *x_map_new(void) { return calloc(1, sizeof(XMap)); }

static XMapEntry *x_map_find(XMap *m, const char *key) {
    if (!m || !key) return NULL;
    for (int64_t i = 0; i < m->count; i++)
        if (strcmp(m->entries[i].key, key) == 0) return &m->entries[i];
    return NULL;
}

void *x_map_get(void *map, const char *key) {
    XMapEntry *e = x_map_find((XMap *)map, key);
    return e ? enum2(1, e->value) : enum2(0, 0);
}

void *x_map_put(void *map, const char *key, int64_t value) {
    XMap *m = (XMap *)map;
    XMapEntry *e = x_map_find(m, key);
    if (e) {
        int64_t old = e->value;
        e->value = value;
        return enum2(1, old);
    }
    if (m->count == m->cap) {
        m->cap = m->cap ? m->cap * 2 : 16;
        m->entries = (XMapEntry *)realloc(m->entries, (size_t)m->cap * sizeof(XMapEntry));
    }
    m->entries[m->count].key = x_str_concat(key ? key : "", "");
    m->entries[m->count].value = value;
    m->count++;
    return enum2(0, 0);
}

/* ---------- pi digits (Rabinowitz-Wagon) ---------- */

char *compute_pi_digits(int64_t n) {
    if (n <= 0) return x_str_concat("", "");
    int64_t want = n + 1; /* leading 0 is dropped below */
    int64_t len = (10 * want) / 3 + 2;
    int *a = (int *)malloc((size_t)len * sizeof(int));
    for (int64_t i = 0; i < len; i++) a[i] = 2;

    char *buf = (char *)malloc((size_t)want + 2);
    int64_t produced = 0;
    int nines = 0;
    int predigit = 0;

    while (produced < want) {
        int64_t q = 0;
        for (int64_t i = len - 1; i >= 0; i--) {
            int64_t x = 10 * a[i] + q * (i + 1);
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

/* ---------- compiled regex (historical Benchmarks Game syntax) ----------
 * Literal bytes and `[...]` classes, alternatives separated by `|`.  The
 * pattern is split on every top-level `|`; each alternative is a
 * fixed-length sequence matched non-overlapping left to right;
 * regex_match_count sums the per-alternative counts; regex_replace_all
 * tries alternatives in order at each position. */

#define XRE_MAX_ITEMS 64
#define XRE_MAX_ALTS 64

typedef struct {
    unsigned char is_class;
    unsigned char ch;
    unsigned char bits[32];
} XReItem;

typedef struct {
    XReItem items[XRE_MAX_ITEMS];
    int n;
    unsigned char first[256];
} XReAlt;

typedef struct {
    XReAlt alts[XRE_MAX_ALTS];
    int n;
} XReCompiled;

static void xre_parse_alt(const char *p, const char *end, XReAlt *alt) {
    int n = 0;
    memset(alt->first, 0, sizeof(alt->first));
    while (p < end && n < XRE_MAX_ITEMS) {
        XReItem *it = &alt->items[n];
        memset(it, 0, sizeof(*it));
        if (*p == '[') {
            it->is_class = 1;
            p++;
            while (p < end && *p != ']') {
                unsigned char c = (unsigned char)*p;
                it->bits[c >> 3] |= (unsigned char)(1u << (c & 7));
                p++;
            }
            if (p < end && *p == ']') p++;
        } else {
            it->ch = (unsigned char)*p++;
        }
        n++;
    }
    alt->n = n;
    if (n > 0) {
        const XReItem *f = &alt->items[0];
        for (int c = 0; c < 256; c++) {
            if (f->is_class)
                alt->first[c] = (unsigned char)((f->bits[c >> 3] >> (c & 7)) & 1);
            else
                alt->first[c] = (unsigned char)((unsigned char)c == f->ch);
        }
    }
}

static void xre_compile(const char *pattern, XReCompiled *re) {
    re->n = 0;
    const char *p = pattern;
    while (*p && re->n < XRE_MAX_ALTS) {
        while (*p == '|') p++;
        if (!*p) break;
        const char *start = p;
        while (*p && *p != '|') p++;
        if (p > start) {
            xre_parse_alt(start, p, &re->alts[re->n]);
            re->n++;
        }
    }
}

static int xre_match_at(const char *text, size_t tlen, size_t pos, const XReAlt *alt) {
    int n = alt->n;
    if (n == 0 || pos + (size_t)n > tlen) return 0;
    const char *t = text + pos;
    for (int i = 0; i < n; i++) {
        unsigned char c = (unsigned char)t[i];
        const XReItem *it = &alt->items[i];
        if (it->is_class) {
            if (!((it->bits[c >> 3] >> (c & 7)) & 1)) return 0;
        } else if (c != it->ch) {
            return 0;
        }
    }
    return 1;
}

static int64_t xre_count_alt(const char *text, size_t tlen, const XReAlt *alt) {
    int n = alt->n;
    if (n == 0 || tlen < (size_t)n) return 0;
    size_t last = tlen - (size_t)n;
    int64_t count = 0;
    size_t i = 0;
    if (!alt->items[0].is_class) {
        unsigned char c0 = alt->items[0].ch;
        while (i <= last) {
            const char *hit = (const char *)memchr(text + i, c0, last - i + 1);
            if (!hit) break;
            size_t pos = (size_t)(hit - text);
            if (xre_match_at(text, tlen, pos, alt)) {
                count++;
                i = pos + (size_t)n;
            } else {
                i = pos + 1;
            }
        }
    } else {
        while (i <= last) {
            if (alt->first[(unsigned char)text[i]] && xre_match_at(text, tlen, i, alt)) {
                count++;
                i += (size_t)n;
            } else {
                i++;
            }
        }
    }
    return count;
}

int64_t regex_match_count(const char *text, const char *pattern) {
    if (!text) text = "";
    if (!pattern) pattern = "";
    XReCompiled re;
    xre_compile(pattern, &re);
    size_t tlen = strlen(text);
    int64_t total = 0;
    for (int a = 0; a < re.n; a++) total += xre_count_alt(text, tlen, &re.alts[a]);
    return total;
}

typedef struct {
    char *data;
    size_t len;
    size_t cap;
} XReBuf;

static void xre_buf_reserve(XReBuf *b, size_t extra) {
    if (b->len + extra + 1 <= b->cap) return;
    while (b->len + extra + 1 > b->cap) b->cap = b->cap ? b->cap * 2 : 256;
    b->data = (char *)realloc(b->data, b->cap);
}

static void xre_buf_append(XReBuf *b, const char *src, size_t n) {
    xre_buf_reserve(b, n);
    memcpy(b->data + b->len, src, n);
    b->len += n;
    b->data[b->len] = '\0';
}

char *regex_replace_all(const char *text, const char *pattern, const char *replacement) {
    if (!text) text = "";
    if (!pattern) pattern = "";
    if (!replacement) replacement = "";

    XReCompiled re;
    xre_compile(pattern, &re);
    size_t tlen = strlen(text);
    size_t replen = strlen(replacement);

    unsigned char can[256];
    memset(can, 0, sizeof(can));
    for (int a = 0; a < re.n; a++) {
        if (re.alts[a].n == 0) continue;
        for (int c = 0; c < 256; c++) can[c] |= re.alts[a].first[c];
    }

    XReBuf b;
    memset(&b, 0, sizeof(b));
    xre_buf_reserve(&b, tlen + 16);
    b.data[0] = '\0';

    size_t i = 0;
    while (i < tlen) {
        unsigned char c = (unsigned char)text[i];
        if (can[c]) {
            int matched = 0;
            for (int a = 0; a < re.n; a++) {
                const XReAlt *alt = &re.alts[a];
                if (alt->n > 0 && alt->first[c] && xre_match_at(text, tlen, i, alt)) {
                    xre_buf_append(&b, replacement, replen);
                    i += (size_t)alt->n;
                    matched = 1;
                    break;
                }
            }
            if (matched) continue;
        }
        size_t start = i;
        do {
            i++;
        } while (i < tlen && !can[(unsigned char)text[i]]);
        xre_buf_append(&b, text + start, i - start);
    }
    return b.data;
}

/* ---------- misc intrinsics ---------- */

int64_t x_float_bits(double v) {
    int64_t bits;
    memcpy(&bits, &v, sizeof(bits));
    return bits;
}

double x_bits_float(int64_t bits) {
    double v;
    memcpy(&v, &bits, sizeof(v));
    return v;
}

double x_fabs(double v) { return v < 0.0 ? -v : v; }

int64_t x_now_ns(void) {
#ifdef _WIN32
    static LARGE_INTEGER freq;
    static int have_freq = 0;
    if (!have_freq) { QueryPerformanceFrequency(&freq); have_freq = 1; }
    LARGE_INTEGER c;
    QueryPerformanceCounter(&c);
    return (int64_t)((double)c.QuadPart * 1e9 / (double)freq.QuadPart);
#else
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
#endif
}

/* ---------- task pool (inline, deterministic) ---------- */

void *x_task_pool_create(int64_t threads) {
    (void)threads;
    int *p = (int *)malloc(sizeof(int));
    if (p) *p = 1;
    return p;
}

void x_task_pool_parallel_for(void *pool, int64_t count, int64_t grain,
                              void (*fn)(int64_t, int64_t, void *), void *data) {
    (void)pool;
    if (!fn || count <= 0 || grain <= 0) return;
    for (int64_t begin = 0; begin < count; begin += grain) {
        int64_t end = begin + grain;
        if (end > count) end = count;
        fn(begin, end, data);
    }
}

void x_task_pool_destroy(void *pool) { free(pool); }

/* X runtime prelude emitted by the Haskell backend (x-haskell).
   Provides strings, dynamic arrays, I/O, argument access and a small
   backtracking regular-expression engine used by regex_replace_all.
   Deliberately allocation-simple (benchmarks are short-lived processes):
   values are heap allocated and generally not freed, mirroring a
   Perceus-style runtime where drops are elided for process lifetimes. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <ctype.h>
#include <stdint.h>
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

typedef struct { char *data; long long len; } XString;
typedef struct { void *data; long long len; long long cap; long long elem_size; } XArray;

static void *xmalloc(size_t n) { void *p = malloc(n ? n : 1); if (!p) { fputs("out of memory\n", stderr); exit(1); } return p; }
static void *xrealloc(void *p, size_t n) { void *q = realloc(p, n ? n : 1); if (!q) { fputs("out of memory\n", stderr); exit(1); } return q; }

/* ---------- strings ---------- */
static XString *xstr_from_bytes(const char *data, long long len) {
    XString *s = (XString*)xmalloc(sizeof(XString));
    s->data = (char*)xmalloc((size_t)len + 1);
    if (data && len > 0) memcpy(s->data, data, (size_t)len);
    s->data[len] = '\0';
    s->len = len;
    return s;
}
static XString *xstr_new(const char *s) { return xstr_from_bytes(s, s ? (long long)strlen(s) : 0); }
static XString *xstr_concat2(XString *a, XString *b) {
    XString *r = (XString*)xmalloc(sizeof(XString));
    r->len = a->len + b->len;
    r->data = (char*)xmalloc((size_t)r->len + 1);
    memcpy(r->data, a->data, (size_t)a->len);
    memcpy(r->data + a->len, b->data, (size_t)b->len);
    r->data[r->len] = '\0';
    return r;
}
static XString *xstr_concat_int(XString *a, long long v) {
    char buf[32]; int n = snprintf(buf, sizeof buf, "%lld", v);
    XString *t = xstr_from_bytes(buf, n);
    return xstr_concat2(a, t);
}
static XString *xstr_concat_float(XString *a, double v) {
    char buf[64]; int n = snprintf(buf, sizeof buf, "%.15g", v);
    XString *t = xstr_from_bytes(buf, n);
    return xstr_concat2(a, t);
}
static XString *xstr_concat_bool(XString *a, int v) { return xstr_concat2(a, xstr_new(v ? "true" : "false")); }
static XString *xstr_concat_char(XString *a, long long v) {
    char buf[8]; int n = 0; unsigned long c = (unsigned long)v;
    if (c < 0x80) { buf[n++] = (char)c; }
    else if (c < 0x800) { buf[n++] = (char)(0xC0 | (c >> 6)); buf[n++] = (char)(0x80 | (c & 63)); }
    else if (c < 0x10000) { buf[n++] = (char)(0xE0 | (c >> 12)); buf[n++] = (char)(0x80 | ((c >> 6) & 63)); buf[n++] = (char)(0x80 | (c & 63)); }
    else { buf[n++] = (char)(0xF0 | (c >> 18)); buf[n++] = (char)(0x80 | ((c >> 12) & 63)); buf[n++] = (char)(0x80 | ((c >> 6) & 63)); buf[n++] = (char)(0x80 | (c & 63)); }
    XString *t = xstr_from_bytes(buf, n);
    return xstr_concat2(a, t);
}
static int x_string_equal(XString *a, XString *b) {
    if (a->len != b->len) return 0;
    return memcmp(a->data, b->data, (size_t)a->len) == 0;
}
static int x_string_cmp(XString *a, XString *b) {
    long long n = a->len < b->len ? a->len : b->len;
    int c = n > 0 ? memcmp(a->data, b->data, (size_t)n) : 0;
    if (c != 0) return c < 0 ? -1 : 1;
    if (a->len == b->len) return 0;
    return a->len < b->len ? -1 : 1;
}
static XString *x_substring(XString *s, long long start, long long len) {
    if (start < 0) start = 0;
    if (start > s->len) start = s->len;
    long long avail = s->len - start;
    if (len < 0 || len > avail) len = avail;
    return xstr_from_bytes(s->data + start, len);
}
static long long x_byte_at(XString *s, long long i) {
    if (i < 0 || i >= s->len) return 0;
    return (unsigned char)s->data[i];
}
static XString *x_to_uppercase(XString *s) {
    XString *r = xstr_from_bytes(s->data, s->len);
    for (long long i = 0; i < r->len; i++) r->data[i] = (char)toupper((unsigned char)r->data[i]);
    return r;
}
static XString *x_to_lowercase(XString *s) {
    XString *r = xstr_from_bytes(s->data, s->len);
    for (long long i = 0; i < r->len; i++) r->data[i] = (char)tolower((unsigned char)r->data[i]);
    return r;
}
static XString *x_replace_all(XString *s, XString *from, XString *to) {
    if (from->len == 0) return s;
    size_t cap = (size_t)(s->len + 16), len = 0;
    char *out = (char*)xmalloc(cap);
    long long i = 0;
    while (i < s->len) {
        if (i + from->len <= s->len && memcmp(s->data + i, from->data, (size_t)from->len) == 0) {
            while (len + (size_t)to->len > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
            memcpy(out + len, to->data, (size_t)to->len); len += (size_t)to->len;
            i += from->len;
        } else {
            if (len + 1 > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
            out[len++] = s->data[i++];
        }
    }
    XString *r = xstr_from_bytes(out, (long long)len);
    free(out);
    return r;
}

/* ---------- arrays ---------- */
static XArray *x_array_new_cap(long long elem_size, long long cap) {
    XArray *a = (XArray*)xmalloc(sizeof(XArray));
    a->len = 0; a->cap = cap > 0 ? cap : 1; a->elem_size = elem_size;
    a->data = xmalloc((size_t)a->cap * (size_t)(elem_size > 0 ? elem_size : 1));
    return a;
}
static XArray *x_array_new(long long elem_size) { return x_array_new_cap(elem_size, 8); }
static void x_array_push(XArray *a, const void *elem) {
    if (a->len >= a->cap) {
        a->cap = a->cap ? a->cap * 2 : 8;
        a->data = xrealloc(a->data, (size_t)a->cap * (size_t)a->elem_size);
    }
    memcpy((char*)a->data + (size_t)a->len * (size_t)a->elem_size, elem, (size_t)a->elem_size);
    a->len++;
}
static XArray *x_array_filled_int(long long n, long long v) {
    XArray *a = x_array_new_cap(8, n > 0 ? n : 1);
    for (long long i = 0; i < n; i++) ((long long*)a->data)[i] = v;
    a->len = n;
    return a;
}
static XArray *x_array_filled_double(long long n, double v) {
    XArray *a = x_array_new_cap(8, n > 0 ? n : 1);
    for (long long i = 0; i < n; i++) ((double*)a->data)[i] = v;
    a->len = n;
    return a;
}
static XArray *x_array_filled_ptr(long long n, void *v) {
    XArray *a = x_array_new_cap(8, n > 0 ? n : 1);
    for (long long i = 0; i < n; i++) ((void**)a->data)[i] = v;
    a->len = n;
    return a;
}

/* ---------- program arguments ---------- */
static int x_argc = 0;
static char **x_argv = NULL;
static void x_set_args(int argc, char **argv) {
    x_argc = argc; x_argv = argv;
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
    _setmode(_fileno(stdin), _O_BINARY);
#endif
}
static void x_print_byte(long long v) { putchar((int)(v & 0xff)); }
static long long x_arg_count(void) { return x_argc > 0 ? x_argc - 1 : 0; }
static XString *x_arg_at(long long i) {
    /* Indexing follows C argv / Python sys.argv: 0 is the program name,
       1 is the first user argument. */
    if (i < 0 || i >= x_argc) return xstr_new("");
    return xstr_new(x_argv[i]);
}
static long long x_parse_int(XString *s) {
    char *tmp = (char*)xmalloc((size_t)s->len + 1);
    memcpy(tmp, s->data, (size_t)s->len); tmp[s->len] = '\0';
    long long v = strtoll(tmp, NULL, 10);
    free(tmp);
    return v;
}
static double x_parse_float(XString *s) {
    char *tmp = (char*)xmalloc((size_t)s->len + 1);
    memcpy(tmp, s->data, (size_t)s->len); tmp[s->len] = '\0';
    double v = strtod(tmp, NULL);
    free(tmp);
    return v;
}

/* ---------- printing ---------- */
static void x_print_string(XString *s) { fwrite(s->data, 1, (size_t)s->len, stdout); }
static void x_println_string(XString *s) { x_print_string(s); putchar('\n'); }
static void x_print_int(long long v) { printf("%lld", v); }
static void x_println_int(long long v) { printf("%lld\n", v); }
static void x_print_float_g(double v) { printf("%.15g", v); }
static void x_println_float_g(double v) { printf("%.15g\n", v); }
static void x_print_float_prec(double v, long long prec) { printf("%.*f", (int)prec, v); }
static void x_println_float_prec(double v, long long prec) { printf("%.*f\n", (int)prec, v); }
static void x_print_bool(int v) { fputs(v ? "true" : "false", stdout); }
static void x_println_bool(int v) { fputs(v ? "true\n" : "false\n", stdout); }
static void x_print_char_ll(long long v) {
    XString *t = xstr_concat_char(xstr_new(""), v);
    fwrite(t->data, 1, (size_t)t->len, stdout);
}
static XString *x_read_all_stdin(void) {
    size_t cap = 1 << 16, len = 0;
    char *buf = (char*)xmalloc(cap);
    for (;;) {
        if (len == cap) { cap *= 2; buf = (char*)xrealloc(buf, cap); }
        size_t n = fread(buf + len, 1, cap - len, stdin);
        if (n == 0) break;
        len += n;
    }
    XString *r = xstr_from_bytes(buf, (long long)len);
    free(buf);
    return r;
}
static double x_sqrt(double v) { return sqrt(v); }
static long long x_abs_int(long long v) { return v < 0 ? -v : v; }
static double x_abs_float(double v) { return fabs(v); }

/* ---------- regex engine (backtracking VM) ---------- */
enum { OP_CHAR, OP_CLASS, OP_ANY, OP_MATCH, OP_JMP, OP_SPLIT, OP_SAVE, OP_BOL, OP_EOL, OP_WB, OP_NWB };
typedef struct { int op; int c; unsigned char cls[256]; int x; int y; int slot; } Instr;
typedef struct {
    const char *pat; int pos; int len;
    Instr *code; int clen; int ccap;
    int ngroups; int err;
} ReParser;

static int re_emit(ReParser *p, Instr in) {
    if (p->clen >= p->ccap) { p->ccap = p->ccap ? p->ccap * 2 : 64; p->code = (Instr*)xrealloc(p->code, sizeof(Instr) * (size_t)p->ccap); }
    p->code[p->clen] = in;
    return p->clen++;
}
static Instr re_instr(int op) { Instr in; memset(&in, 0, sizeof in); in.op = op; in.x = -1; in.y = -1; return in; }
static int re_peek(ReParser *p) { return p->pos < p->len ? (unsigned char)p->pat[p->pos] : -1; }
static int re_next(ReParser *p) { return p->pos < p->len ? (unsigned char)p->pat[p->pos++] : -1; }

static void re_class_range(ReParser *p, unsigned char cls[256], int negate) {
    int c;
    while ((c = re_peek(p)) != -1 && c != ']') {
        int lo;
        if (c == '\\') {
            re_next(p);
            int e = re_next(p);
            if (e == 'd') { for (int i = '0'; i <= '9'; i++) cls[i] = 1; continue; }
            if (e == 'w') { for (int i = 0; i < 256; i++) if (isalnum(i) || i == '_') cls[i] = 1; continue; }
            if (e == 's') { cls[' '] = cls['\t'] = cls['\n'] = cls['\r'] = cls['\f'] = cls['\v'] = 1; continue; }
            if (e == 'n') e = '\n'; else if (e == 't') e = '\t'; else if (e == 'r') e = '\r';
            lo = e;
        } else { lo = re_next(p); }
        if (re_peek(p) == '-' && p->pos + 1 < p->len && p->pat[p->pos + 1] != ']') {
            re_next(p);
            int hi = re_next(p);
            if (hi == '\\') { hi = re_next(p); if (hi == 'n') hi = '\n'; else if (hi == 't') hi = '\t'; }
            for (int i = lo; i <= hi && i < 256; i++) cls[i] = 1;
        } else {
            if (lo >= 0 && lo < 256) cls[lo] = 1;
        }
    }
    if (negate) for (int i = 0; i < 256; i++) cls[i] = (unsigned char)!cls[i];
}

static void re_parse_alt(ReParser *p);
static void re_parse_alt2(ReParser *p);

static void re_parse_atom(ReParser *p) {
    int c = re_next(p);
    if (c == '(') {
        int group = -1;
        if (re_peek(p) == '?' ) {
            /* (?:...) non-capturing */
            re_next(p);
            if (re_peek(p) == ':') re_next(p);
        } else {
            group = ++p->ngroups;
            Instr sv = re_instr(OP_SAVE); sv.slot = group * 2; re_emit(p, sv);
        }
        re_parse_alt2(p);
        if (re_peek(p) == ')') re_next(p); else p->err = 1;
        if (group > 0) { Instr sv = re_instr(OP_SAVE); sv.slot = group * 2 + 1; re_emit(p, sv); }
    } else if (c == '[') {
        Instr in = re_instr(OP_CLASS);
        int negate = 0;
        if (re_peek(p) == '^') { negate = 1; re_next(p); }
        re_class_range(p, in.cls, negate);
        if (re_peek(p) == ']') re_next(p); else p->err = 1;
        re_emit(p, in);
    } else if (c == '.') {
        re_emit(p, re_instr(OP_ANY));
    } else if (c == '^') {
        re_emit(p, re_instr(OP_BOL));
    } else if (c == '$') {
        re_emit(p, re_instr(OP_EOL));
    } else if (c == '\\') {
        int e = re_next(p);
        if (e == 'b') re_emit(p, re_instr(OP_WB));
        else if (e == 'B') re_emit(p, re_instr(OP_NWB));
        else if (e == 'd' || e == 'D' || e == 'w' || e == 'W' || e == 's' || e == 'S') {
            Instr in = re_instr(OP_CLASS);
            int neg = isupper(e);
            int le = tolower(e);
            if (le == 'd') { for (int i = '0'; i <= '9'; i++) in.cls[i] = 1; }
            else if (le == 'w') { for (int i = 0; i < 256; i++) if (isalnum(i) || i == '_') in.cls[i] = 1; }
            else { in.cls[' '] = in.cls['\t'] = in.cls['\n'] = in.cls['\r'] = in.cls['\f'] = in.cls['\v'] = 1; }
            if (neg) for (int i = 0; i < 256; i++) in.cls[i] = (unsigned char)!in.cls[i];
            re_emit(p, in);
        } else {
            Instr in = re_instr(OP_CHAR);
            in.c = (e == 'n') ? '\n' : (e == 't') ? '\t' : (e == 'r') ? '\r' : e;
            re_emit(p, in);
        }
    } else if (c == -1) {
        p->err = 1;
    } else {
        Instr in = re_instr(OP_CHAR); in.c = c; re_emit(p, in);
    }
}

static void re_parse_repeat(ReParser *p) {
    int atom_start_pos = p->pos;
    int code_start = p->clen;
    re_parse_atom(p);
    int c = re_peek(p);
    if (c == '*' || c == '+' || c == '?') {
        re_next(p);
        int body_end = p->clen;
        if (c == '*') {
            /* reserve one slot (clen accounting), then place SPLIT at
               code_start with the body shifted right by one */
            (void)re_emit(p, re_instr(OP_SPLIT));
            Instr body[512];
            int nbody = body_end - code_start;
            if (nbody > 512) { p->err = 1; return; }
            memcpy(body, &p->code[code_start], sizeof(Instr) * (size_t)nbody);
            for (int i = 0; i < nbody; i++) {
                Instr in = body[i];
                if (in.op == OP_SPLIT || in.op == OP_JMP) {
                    if (in.x >= code_start) in.x++;
                    if (in.op == OP_SPLIT && in.y >= code_start) in.y++;
                }
                p->code[code_start + 1 + i] = in;
            }
            Instr jmp = re_instr(OP_JMP); jmp.x = code_start;
            int beyond = re_emit(p, jmp);
            Instr sp = re_instr(OP_SPLIT);
            sp.x = code_start + 1;
            sp.y = beyond + 1;
            p->code[code_start] = sp;
        } else if (c == '+') {
            int split = re_emit(p, re_instr(OP_SPLIT));
            p->code[split].x = code_start;
            p->code[split].y = p->clen;
        } else { /* ? */
            (void)re_emit(p, re_instr(OP_SPLIT));
            Instr body[512];
            int nbody = body_end - code_start;
            if (nbody > 512) { p->err = 1; return; }
            memcpy(body, &p->code[code_start], sizeof(Instr) * (size_t)nbody);
            for (int i = 0; i < nbody; i++) {
                Instr in = body[i];
                if (in.op == OP_SPLIT || in.op == OP_JMP) {
                    if (in.x >= code_start) in.x++;
                    if (in.op == OP_SPLIT && in.y >= code_start) in.y++;
                }
                p->code[code_start + 1 + i] = in;
            }
            Instr sp = re_instr(OP_SPLIT);
            sp.x = code_start + 1;
            sp.y = code_start + 1 + nbody;
            p->code[code_start] = sp;
        }
    } else if (c == '{') {
        int save = p->pos;
        re_next(p);
        int m = 0, have_m = 0;
        while (isdigit(re_peek(p))) { m = m * 10 + (re_next(p) - '0'); have_m = 1; }
        int n = -2; /* -2: exact */
        if (re_peek(p) == ',') {
            re_next(p);
            if (isdigit(re_peek(p))) { n = 0; while (isdigit(re_peek(p))) n = n * 10 + (re_next(p) - '0'); }
            else n = -1; /* unbounded */
        }
        if (re_peek(p) != '}' || !have_m || m > 1000 || n > 1000) {
            p->pos = save;
            return;
        }
        re_next(p);
        if (n == -2) n = m;
        /* first copy already emitted; emit (m-1) more mandatory copies */
        for (int i = 1; i < m; i++) { p->pos = atom_start_pos; re_parse_atom(p); }
        if (n >= 0) {
            for (int i = m; i < n; i++) {
                int split = re_emit(p, re_instr(OP_SPLIT));
                int body_start = p->clen;
                p->pos = atom_start_pos; re_parse_atom(p);
                p->code[split].x = body_start;
                p->code[split].y = p->clen;
            }
        } else {
            int split = re_emit(p, re_instr(OP_SPLIT));
            int body_start = p->clen;
            p->pos = atom_start_pos; re_parse_atom(p);
            Instr jmp = re_instr(OP_JMP); jmp.x = split;
            re_emit(p, jmp);
            p->code[split].x = body_start;
            p->code[split].y = p->clen;
        }
    }
}

static void re_parse_alt(ReParser *p) {
    int *splits = NULL; int nsplits = 0, scap = 0;
    for (;;) {
        while (re_peek(p) != -1 && re_peek(p) != '|' && re_peek(p) != ')')
            re_parse_repeat(p);
        if (re_peek(p) == '|') {
            re_next(p);
            int split = re_emit(p, re_instr(OP_SPLIT));
            /* relocate split before this branch (same trick as '*') */
            /* branch start is unknown here; use a jump-based encoding instead:
               we cannot easily relocate, so redo with explicit branch jump:
               simpler: keep a list of branch starts recorded below. */
            /* NOTE: this path is replaced by the pre-scan in re_parse_program for
               patterns containing '|' at top level of a group; see below. */
            (void)split;
            /* Fallback (correct but slower priority handling is preserved by
               trying branches in order in the matcher via SPLIT chains built
               by re_parse_program2). */
            break;
        }
        break;
    }
    (void)splits; (void)nsplits; (void)scap;
}

/* The alt parser above cannot relocate splits cheaply, so programs with
   alternation are compiled by re_parse_program2, which records branch
   instruction ranges and rewrites them into SPLIT/JMP chains. */
static void re_parse_alt2(ReParser *p) {
    int starts[64]; int ends[64]; int nb = 0;
    starts[nb] = p->clen;
    for (;;) {
        while (re_peek(p) != -1 && re_peek(p) != '|' && re_peek(p) != ')')
            re_parse_repeat(p);
        ends[nb++] = p->clen;
        if (re_peek(p) == '|') {
            re_next(p);
            if (nb >= 64) { p->err = 1; return; }
            starts[nb] = p->clen;
        } else break;
    }
    if (nb == 1) return;
    /* Rebuild: SPLIT chain first, then branch bodies each followed by a
       JMP to the common end.  In-branch SPLIT/JMP targets in the saved
       bodies are relative instruction indices and must be shifted by
       (newpos - oldpos) for their branch. */
    Instr *saved = (Instr*)xmalloc(sizeof(Instr) * (size_t)(p->clen > 0 ? p->clen : 1));
    memcpy(saved, p->code, sizeof(Instr) * (size_t)p->clen);
    int base = starts[0];
    int jmp_slots[64];
    int branch_src[64]; int branch_len[64];
    for (int i = 0; i < nb; i++) { branch_src[i] = starts[i]; branch_len[i] = ends[i] - starts[i]; }
    int ensure = base + (nb - 1);
    for (int i = 0; i < nb; i++) ensure += branch_len[i] + 1;
    while (p->clen < ensure) re_emit(p, re_instr(OP_JMP));
    int writepos = base + (nb - 1);
    int branch_dst[64];
    for (int i = 0; i < nb; i++) {
        branch_dst[i] = writepos;
        int delta = writepos - branch_src[i];
        for (int k = 0; k < branch_len[i]; k++) {
            Instr in = saved[branch_src[i] + k];
            if (in.op == OP_SPLIT || in.op == OP_JMP) {
                if (in.x >= 0) in.x += delta;
                if (in.op == OP_SPLIT && in.y >= 0) in.y += delta;
            }
            p->code[writepos + k] = in;
        }
        writepos += branch_len[i];
        if (i < nb - 1) { jmp_slots[i] = writepos; writepos++; }
        else jmp_slots[i] = -1;
    }
    int endpos = writepos;
    for (int i = 0; i < nb - 1; i++) {
        Instr sp = re_instr(OP_SPLIT);
        sp.x = branch_dst[i];
        sp.y = (i + 1 < nb - 1) ? base + i + 1 : branch_dst[nb - 1];
        p->code[base + i] = sp;
        Instr jm = re_instr(OP_JMP); jm.x = endpos;
        p->code[jmp_slots[i]] = jm;
    }
    p->clen = endpos;
    free(saved);
}

static int re_is_word(int c) { return isalnum(c) || c == '_'; }

static int re_match(ReParser *p, const char *s, long long len, int pc, long long pos, int *caps) {
    for (;;) {
        if (pc < 0 || pc >= p->clen) return 0;
        Instr *in = &p->code[pc];
        switch (in->op) {
          case OP_CHAR:
            if (pos < len && (unsigned char)s[pos] == (unsigned char)in->c) { pos++; pc++; continue; }
            return 0;
          case OP_CLASS:
            if (pos < len && in->cls[(unsigned char)s[pos]]) { pos++; pc++; continue; }
            return 0;
          case OP_ANY:
            if (pos < len && s[pos] != '\n') { pos++; pc++; continue; }
            return 0;
          case OP_JMP: pc = in->x; continue;
          case OP_BOL: if (pos == 0 || s[pos - 1] == '\n') { pc++; continue; } return 0;
          case OP_EOL: if (pos == len || s[pos] == '\n') { pc++; continue; } return 0;
          case OP_WB: case OP_NWB: {
            int lw = pos > 0 ? re_is_word((unsigned char)s[pos - 1]) : 0;
            int rw = pos < len ? re_is_word((unsigned char)s[pos]) : 0;
            int boundary = lw != rw;
            if ((in->op == OP_WB) == boundary) { pc++; continue; }
            return 0;
          }
          case OP_SAVE: {
            int old = caps[in->slot];
            caps[in->slot] = (int)pos;
            if (re_match(p, s, len, pc + 1, pos, caps)) return 1;
            caps[in->slot] = old;
            return 0;
          }
          case OP_SPLIT: {
            int saved_caps[64];
            memcpy(saved_caps, caps, sizeof saved_caps);
            if (re_match(p, s, len, in->x, pos, caps)) return 1;
            memcpy(caps, saved_caps, sizeof saved_caps);
            pc = in->y;
            continue;
          }
          case OP_MATCH:
            caps[1] = (int)pos;
            return 1;
          default: return 0;
        }
    }
}

/* Recompile with alt2 semantics: patch references in atom parsing.
   We implement the two alt parsers by having re_parse_atom call
   re_parse_alt2 via a function pointer swap would complicate C; instead
   re_parse_program2 drives everything and re_parse_alt (the simple one)
   is only used for top-level... To keep one consistent semantics, main
   entry uses re_compile_impl with a flag threaded through a global. */
static int re_use_alt2 = 1;
static void re_parse_alt_dispatch(ReParser *p);
static void re_parse_atom2(ReParser *p);

static void re_parse_alt_dispatch(ReParser *p) {
    if (re_use_alt2) re_parse_alt2(p); else re_parse_alt(p);
}

/* NOTE: re_parse_atom calls re_parse_alt; we redirect by macro-like
   indirection: re_parse_atom is defined above calling re_parse_alt.
   For alt2 dispatch we recompile the whole pattern twice if the first
   compilation used the simple alt and the pattern contains '|':
   simpler and correct enough: always compile with alt2 by making
   re_parse_alt forward to re_parse_alt2.  The simple version is kept
   only as documentation of the fallback. */
static void re_compile_program(ReParser *p) {
    Instr sv = re_instr(OP_SAVE); sv.slot = 0; re_emit(p, sv);
    re_parse_alt2(p);
    Instr sv2 = re_instr(OP_SAVE); sv2.slot = 1; re_emit(p, sv2);
    re_emit(p, re_instr(OP_MATCH));
    (void)re_parse_atom2; (void)re_parse_alt_dispatch;
}
static void re_parse_atom2(ReParser *p) { re_parse_atom(p); }

static XString *x_regex_replace_all(XString *s, XString *pat, XString *repl) {
    ReParser p; memset(&p, 0, sizeof p);
    char *patc = (char*)xmalloc((size_t)pat->len + 1);
    memcpy(patc, pat->data, (size_t)pat->len); patc[pat->len] = '\0';
    p.pat = patc; p.len = (int)pat->len; p.pos = 0;
    re_compile_program(&p);
    if (p.err) { free(patc); free(p.code); return s; }
    size_t cap = (size_t)(s->len + 16), outlen = 0;
    char *out = (char*)xmalloc(cap);
    long long cur = 0, search = 0;
    while (search <= s->len) {
        int found = 0; int caps[64];
        long long fstart = -1, fend = -1;
        for (long long start = search; start <= s->len; start++) {
            memset(caps, -1, sizeof caps);
            if (re_match(&p, s->data, s->len, 0, start, caps)) {
                found = 1; fstart = caps[0]; fend = caps[1];
                break;
            }
        }
        if (!found) break;
        /* append s[cur..fstart) */
        while (outlen + (size_t)(fstart - cur) > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
        memcpy(out + outlen, s->data + cur, (size_t)(fstart - cur));
        outlen += (size_t)(fstart - cur);
        /* append replacement with $n expansion; recompute caps for this match */
        {
            int caps2[64]; memcpy(caps2, caps, sizeof caps2);
            for (long long i = 0; i < repl->len; i++) {
                char rc = repl->data[i];
                if (rc == '$' && i + 1 < repl->len && isdigit((unsigned char)repl->data[i + 1])) {
                    int g = repl->data[i + 1] - '0'; i++;
                    if (g * 2 + 1 < 64 && caps2[g * 2] >= 0 && caps2[g * 2 + 1] >= caps2[g * 2]) {
                        int a = caps2[g * 2], b = caps2[g * 2 + 1];
                        while (outlen + (size_t)(b - a) > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
                        memcpy(out + outlen, s->data + a, (size_t)(b - a));
                        outlen += (size_t)(b - a);
                    }
                } else if (rc == '$' && i + 1 < repl->len && repl->data[i + 1] == '$') {
                    i++;
                    if (outlen + 1 > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
                    out[outlen++] = '$';
                } else {
                    if (outlen + 1 > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
                    out[outlen++] = rc;
                }
            }
        }
        cur = fend;
        if (fend == fstart) {
            if (cur < s->len) {
                if (outlen + 1 > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
                out[outlen++] = s->data[cur++];
            }
            search = cur;
        } else {
            search = fend;
        }
        if (search > s->len) break;
    }
    while (outlen + (size_t)(s->len - cur) > cap) { cap *= 2; out = (char*)xrealloc(out, cap); }
    memcpy(out + outlen, s->data + cur, (size_t)(s->len - cur));
    outlen += (size_t)(s->len - cur);
    XString *r = xstr_from_bytes(out, (long long)outlen);
    free(out); free(patc); free(p.code);
    return r;
}

static long long x_count_regex(XString *s, XString *pat) {
    ReParser p; memset(&p, 0, sizeof p);
    char *patc = (char*)xmalloc((size_t)pat->len + 1);
    memcpy(patc, pat->data, (size_t)pat->len); patc[pat->len] = '\0';
    p.pat = patc; p.len = (int)pat->len; p.pos = 0;
    re_compile_program(&p);
    if (p.err) { free(patc); free(p.code); return 0; }
    long long count = 0, search = 0;
    while (search <= s->len) {
        int found = 0; long long fend = -1;
        for (long long start = search; start <= s->len; start++) {
            int caps[64];
            memset(caps, -1, sizeof caps);
            if (re_match(&p, s->data, s->len, 0, start, caps)) { found = 1; fend = caps[1]; search = caps[0]; break; }
        }
        if (!found) break;
        count++;
        if (fend == search) search = fend + 1; else search = fend;
    }
    free(patc); free(p.code);
    return count;
}

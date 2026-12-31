#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
typedef struct { const char *p; size_t len; size_t pos; int err; } P;
static uint64_t H_SCORE;
static uint64_t fnv_init(void) { return 1469598103934665603ULL; }
static uint64_t fnv_byte(uint64_t h, unsigned char b) { h ^= (uint64_t)b; h *= 1099511628211ULL; return h; }
static uint64_t fnv_str(const char *s) {
    uint64_t h = fnv_init();
    while (*s) { h = fnv_byte(h, (unsigned char)*s); s++; }
    return h;
}
static void skip_ws(P *s) {
    while (s->pos < s->len) {
        char c = s->p[s->pos];
        if (c == ' ' || c == '\t' || c == '\n' || c == '\r') s->pos++;
        else break;
    }
}
static void parse_string(P *s, size_t *out_len, uint64_t *out_hash) {
    if (s->err) return;
    if (s->pos >= s->len || s->p[s->pos] != '"') { s->err = 1; return; }
    s->pos++;
    size_t n = 0;
    uint64_t h = fnv_init();
    while (s->pos < s->len) {
        unsigned char c = (unsigned char)s->p[s->pos++];
        if (c == '"') { *out_len = n; *out_hash = h; return; }
        if (c < 0x20) { s->err = 1; return; }
        if (c == '\\') {
            if (s->pos >= s->len) { s->err = 1; return; }
            char e = s->p[s->pos++];
            unsigned cp = 0;
            switch (e) {
                case '"': cp = '"'; break;
                case '\\': cp = '\\'; break;
                case '/': cp = '/'; break;
                case 'b': cp = '\b'; break;
                case 'f': cp = '\f'; break;
                case 'n': cp = '\n'; break;
                case 'r': cp = '\r'; break;
                case 't': cp = '\t'; break;
                case 'u': {
                    if (s->pos + 4 > s->len) { s->err = 1; return; }
                    for (int k = 0; k < 4; k++) {
                        char hc = s->p[s->pos++];
                        unsigned v;
                        if (hc >= '0' && hc <= '9') v = (unsigned)(hc - '0');
                        else if (hc >= 'a' && hc <= 'f') v = (unsigned)(hc - 'a' + 10);
                        else if (hc >= 'A' && hc <= 'F') v = (unsigned)(hc - 'A' + 10);
                        else { s->err = 1; return; }
                        cp = cp * 16 + v;
                    }
                    if (cp >= 0xD800 && cp <= 0xDFFF) { s->err = 1; return; }
                    if (cp < 0x80) { h = fnv_byte(h, (unsigned char)cp); n++; }
                    else if (cp < 0x800) {
                        h = fnv_byte(h, (unsigned char)(0xC0 | (cp >> 6))); h = fnv_byte(h, (unsigned char)(0x80 | (cp & 63))); n += 2;
                    } else {
                        h = fnv_byte(h, (unsigned char)(0xE0 | (cp >> 12)));
                        h = fnv_byte(h, (unsigned char)(0x80 | ((cp >> 6) & 63)));
                        h = fnv_byte(h, (unsigned char)(0x80 | (cp & 63))); n += 3;
                    }
                    continue;
                }
                default: s->err = 1; return;
            }
            h = fnv_byte(h, (unsigned char)cp);
            n++;
            continue;
        }
        h = fnv_byte(h, c);
        n++;
    }
    s->err = 1;
}
static int parse_number(P *s, int *is_int, int64_t *ival) {
    if (s->err) return 0;
    size_t start = s->pos;
    if (s->pos < s->len && s->p[s->pos] == '-') s->pos++;
    if (s->pos >= s->len) { s->err = 1; return 0; }
    if (s->p[s->pos] == '0') {
        s->pos++;
        if (s->pos < s->len && s->p[s->pos] >= '0' && s->p[s->pos] <= '9') { s->err = 1; return 0; }
    } else if (s->p[s->pos] >= '1' && s->p[s->pos] <= '9') {
        while (s->pos < s->len && s->p[s->pos] >= '0' && s->p[s->pos] <= '9') s->pos++;
    } else { s->err = 1; return 0; }
    int frac = 0;
    if (s->pos < s->len && s->p[s->pos] == '.') {
        frac = 1; s->pos++;
        if (s->pos >= s->len || s->p[s->pos] < '0' || s->p[s->pos] > '9') { s->err = 1; return 0; }
        while (s->pos < s->len && s->p[s->pos] >= '0' && s->p[s->pos] <= '9') s->pos++;
    }
    if (s->pos < s->len && (s->p[s->pos] == 'e' || s->p[s->pos] == 'E')) {
        frac = 1; s->pos++;
        if (s->pos < s->len && (s->p[s->pos] == '+' || s->p[s->pos] == '-')) s->pos++;
        if (s->pos >= s->len || s->p[s->pos] < '0' || s->p[s->pos] > '9') { s->err = 1; return 0; }
        while (s->pos < s->len && s->p[s->pos] >= '0' && s->p[s->pos] <= '9') s->pos++;
    }
    *is_int = 0; *ival = 0;
    if (!frac) {
        size_t i = start; int neg = 0;
        if (s->p[i] == '-') { neg = 1; i++; }
        int64_t v = 0; int ok = 1;
        for (; i < s->pos; i++) {
            int d = s->p[i] - '0';
            if (v > (9223372036854775807LL - d) / 10) { ok = 0; break; }
            v = v * 10 + d;
        }
        if (ok) { *is_int = 1; *ival = neg ? -v : v; }
    }
    return 1;
}
static void parse_value(P *s, int depth);
static void parse_object(P *s, int top_elem, int64_t *score_sum, int depth) {
    s->pos++; /* '{' */
    skip_ws(s);
    if (s->pos < s->len && s->p[s->pos] == '}') { s->pos++; return; }
    for (;;) {
        skip_ws(s);
        size_t nlen = 0; uint64_t nhash = 0;
        parse_string(s, &nlen, &nhash);
        if (s->err) return;
        skip_ws(s);
        if (s->pos >= s->len || s->p[s->pos] != ':') { s->err = 1; return; }
        s->pos++;
        skip_ws(s);
        if (top_elem && nlen == 5 && nhash == H_SCORE) {
            if (s->pos < s->len && (s->p[s->pos] == '-' || (s->p[s->pos] >= '0' && s->p[s->pos] <= '9'))) {
                int is_int = 0; int64_t iv = 0;
                parse_number(s, &is_int, &iv);
                if (s->err) return;
                if (is_int) *score_sum += iv;
            } else {
                parse_value(s, depth + 1);
            }
        } else {
            parse_value(s, depth + 1);
        }
        if (s->err) return;
        skip_ws(s);
        if (s->pos >= s->len) { s->err = 1; return; }
        if (s->p[s->pos] == ',') { s->pos++; continue; }
        if (s->p[s->pos] == '}') { s->pos++; return; }
        s->err = 1; return;
    }
}
static void parse_array(P *s, int depth) {
    s->pos++; /* '[' */
    skip_ws(s);
    if (s->pos < s->len && s->p[s->pos] == ']') { s->pos++; return; }
    for (;;) {
        skip_ws(s);
        parse_value(s, depth + 1);
        if (s->err) return;
        skip_ws(s);
        if (s->pos >= s->len) { s->err = 1; return; }
        if (s->p[s->pos] == ',') { s->pos++; continue; }
        if (s->p[s->pos] == ']') { s->pos++; return; }
        s->err = 1; return;
    }
}
static void parse_value(P *s, int depth) {
    skip_ws(s);
    if (s->err) return;
    if (depth > 1000 || s->pos >= s->len) { s->err = 1; return; }
    char c = s->p[s->pos];
    if (c == '{') { parse_object(s, 0, NULL, depth); return; }
    if (c == '[') { parse_array(s, depth); return; }
    if (c == '"') { size_t l = 0; uint64_t h = 0; parse_string(s, &l, &h); return; }
    if (c == 't') {
        if (s->pos + 4 <= s->len && memcmp(s->p + s->pos, "true", 4) == 0) { s->pos += 4; return; }
        s->err = 1; return;
    }
    if (c == 'f') {
        if (s->pos + 5 <= s->len && memcmp(s->p + s->pos, "false", 5) == 0) { s->pos += 5; return; }
        s->err = 1; return;
    }
    if (c == 'n') {
        if (s->pos + 4 <= s->len && memcmp(s->p + s->pos, "null", 4) == 0) { s->pos += 4; return; }
        s->err = 1; return;
    }
    if (c == '-' || (c >= '0' && c <= '9')) { int is_int = 0; int64_t iv = 0; parse_number(s, &is_int, &iv); return; }
    s->err = 1;
}
static char *read_payload(size_t *out_len) {
    const char *path = getenv("ICHOR_TELEMETRY_PAYLOAD");
    if (!path || !*path) path = "/tmp/grace_std_bench/payload.json";
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
    long sz = ftell(f);
    if (sz < 0) { fclose(f); return NULL; }
    rewind(f);
    char *buf = malloc((size_t)sz + 1);
    if (!buf) { fclose(f); return NULL; }
    size_t got = fread(buf, 1, (size_t)sz, f);
    fclose(f);
    if (got != (size_t)sz) { free(buf); return NULL; }
    buf[sz] = 0;
    *out_len = (size_t)sz;
    return buf;
}
int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    H_SCORE = fnv_str("score");
    size_t len = 0;
    char *buf = read_payload(&len);
    if (!buf) return 2;
    P s; s.p = buf; s.len = len; s.pos = 0; s.err = 0;
    skip_ws(&s);
    if (s.pos >= s.len || s.p[s.pos] != '[') { free(buf); return 2; }
    s.pos++;
    int64_t count = 0;
    int64_t score_sum = 0;
    skip_ws(&s);
    if (s.pos < s.len && s.p[s.pos] == ']') {
        s.pos++;
    } else {
        for (;;) {
            skip_ws(&s);
            if (s.pos < s.len && s.p[s.pos] == '{') {
                parse_object(&s, 1, &score_sum, 0);
            } else {
                parse_value(&s, 0);
            }
            if (s.err) break;
            count++;
            skip_ws(&s);
            if (s.pos >= s.len) { s.err = 1; break; }
            if (s.p[s.pos] == ',') { s.pos++; continue; }
            if (s.p[s.pos] == ']') { s.pos++; break; }
            s.err = 1; break;
        }
    }
    skip_ws(&s);
    if (s.err || s.pos != s.len) { free(buf); return 2; }
    printf("%lld\n", (long long)score_sum);
    free(buf);
    return 0;
}

/* json.c — build a deterministic JSON document, parse it back with a
 * hand-written recursive-descent parser, then walk the DOM.
 *
 * The document is an array of 2048 objects, each with an integer id, two
 * integer coordinates and a short name. Building and parsing use only
 * integer arithmetic (numbers are printed/parsed digit by digit), so the
 * checksum agrees bit-for-bit across languages. The checksum folds node
 * counts, sampled values and the sum of all id fields.
 */
#include "voxel.h"

#include <stdlib.h>

enum {
    OBJECTS = 2048,
    DOC_BYTES = 1 << 18, /* 2048 objects of ~45 bytes, with headroom */
    MAX_NODES = 1 << 15,
};

/* DOM node kinds. */
enum { N_NULL = 0, N_INT = 1, N_STR = 2, N_ARRAY = 3, N_OBJECT = 4 };

typedef struct {
    int kind;
    long long value; /* N_INT */
    int first;       /* N_ARRAY/N_OBJECT: first child index */
    int count;       /* children */
} Node;

typedef struct {
    char *doc;
    int doc_len;
    Node *nodes;
    int node_count;
} JDoc;

void *xalloc(size_t bytes);

/* Append a non-negative integer in decimal. Returns the new length. */
static int put_int(char *buf, int len, long long v) {
    char tmp[32];
    int n = 0;
    if (v == 0) {
        tmp[n++] = '0';
    } else {
        while (v > 0) {
            tmp[n++] = (char)('0' + (int)(v % 10));
            v /= 10;
        }
    }
    while (n > 0) buf[len++] = tmp[--n];
    return len;
}

static int put_str(char *buf, int len, const char *s) {
    while (*s) buf[len++] = *s++;
    return len;
}

static void setup(void *state) {
    JDoc *j = state;
    j->doc = xalloc(DOC_BYTES);
    j->nodes = xalloc((size_t)MAX_NODES * sizeof(Node));
    j->node_count = 0;
    int len = 0;
    j->doc[len++] = '[';
    for (int i = 0; i < OBJECTS; i++) {
        if (i > 0) j->doc[len++] = ',';
        j->doc[len++] = '{';
        len = put_str(j->doc, len, "\"id\":");
        len = put_int(j->doc, len, i);
        len = put_str(j->doc, len, ",\"x\":");
        len = put_int(j->doc, len, (i * 7) % 1000);
        len = put_str(j->doc, len, ",\"y\":");
        len = put_int(j->doc, len, (i * 13) % 997);
        len = put_str(j->doc, len, ",\"name\":\"n");
        len = put_int(j->doc, len, i & 255);
        len = put_str(j->doc, len, "\"}");
    }
    j->doc[len++] = ']';
    j->doc[len] = '\0';
    j->doc_len = len;
}

/* ------------------------------------------------------------- parser */

typedef struct {
    const char *s;
    int pos;
    int len;
    Node *nodes;
    int count;
} Parser;

static void skip_ws(Parser *p) {
    while (p->pos < p->len) {
        char c = p->s[p->pos];
        if (c == ' ' || c == '\n' || c == '\r' || c == '\t') p->pos++;
        else break;
    }
}

static int new_node(Parser *p, int kind) {
    int idx = p->count++;
    Node *n = &p->nodes[idx];
    n->kind = kind;
    n->value = 0;
    n->first = 0;
    n->count = 0;
    return idx;
}

static int parse_value(Parser *p, int depth);
static int skip_string(Parser *p);

static int parse_int(Parser *p) {
    long long v = 0;
    int neg = 0;
    if (p->s[p->pos] == '-') {
        neg = 1;
        p->pos++;
    }
    while (p->pos < p->len) {
        char c = p->s[p->pos];
        if (c < '0' || c > '9') break;
        v = v * 10 + (c - '0');
        p->pos++;
    }
    return neg ? (int)-v : (int)v;
}

/* Returns the node index or -1 when the expected token is missing. The
 * caller folds parse failures into the checksum rather than aborting. */
static int parse_value(Parser *p, int depth) {
    skip_ws(p);
    if (p->pos >= p->len || depth > 64) return -1;
    char c = p->s[p->pos];
    if (c == '[') {
        int idx = new_node(p, N_ARRAY);
        p->pos++;
        skip_ws(p);
        if (p->s[p->pos] == ']') {
            p->pos++;
            return idx;
        }
        int first = p->count;
        for (;;) {
            if (parse_value(p, depth + 1) < 0) return -1;
            skip_ws(p);
            if (p->s[p->pos] == ',') {
                p->pos++;
                continue;
            }
            if (p->s[p->pos] == ']') {
                p->pos++;
                break;
            }
            return -1;
        }
        p->nodes[idx].first = first;
        p->nodes[idx].count = p->count - first;
        return idx;
    }
    if (c == '{') {
        int idx = new_node(p, N_OBJECT);
        p->pos++;
        skip_ws(p);
        if (p->s[p->pos] == '}') {
            p->pos++;
            return idx;
        }
        int first = p->count;
        for (;;) {
            skip_ws(p);
            if (skip_string(p) != 0) return -1;
            skip_ws(p);
            if (p->s[p->pos] != ':') return -1;
            p->pos++;
            if (parse_value(p, depth + 1) < 0) return -1;
            skip_ws(p);
            if (p->s[p->pos] == ',') {
                p->pos++;
                continue;
            }
            if (p->s[p->pos] == '}') {
                p->pos++;
                break;
            }
            return -1;
        }
        p->nodes[idx].first = first;
        p->nodes[idx].count = p->count - first;
        return idx;
    }
    if (c == '"') {
        int idx = new_node(p, N_STR);
        p->pos++;
        while (p->pos < p->len && p->s[p->pos] != '"') p->pos++;
        if (p->pos >= p->len) return -1;
        p->pos++;
        return idx;
    }
    int idx = new_node(p, N_INT);
    p->nodes[idx].value = parse_int(p);
    return idx;
}

/* Consume a complete string token (object keys are not DOM nodes). */
static int skip_string(Parser *p) {
    if (p->pos >= p->len || p->s[p->pos] != '"') return -1;
    p->pos++;
    while (p->pos < p->len && p->s[p->pos] != '"') p->pos++;
    if (p->pos >= p->len) return -1;
    p->pos++;
    return 0;
}

/* Walk the DOM iteratively: node counts per kind and the sum of all integer
 * payloads. The walk is pre-order over the flattened node array, which is
 * exactly the array order because parse_value allocates parents first. */
static uint64_t run(void *state) {
    JDoc *j = state;
    Parser p = { j->doc, 0, j->doc_len, j->nodes, 0 };
    int root = parse_value(&p, 0);
    j->node_count = p.count;
    if (root != 0) {
        /* A malformed document is a real failure, not a benchmark result. */
        return 0xdeadbeefull;
    }
    uint64_t h = 0;
    long long int_sum = 0;
    uint64_t kinds[5] = { 0, 0, 0, 0, 0 };
    for (int i = 0; i < j->node_count; i++) {
        Node *n = &j->nodes[i];
        kinds[n->kind]++;
        if (n->kind == N_INT) int_sum += n->value;
    }
    for (int k = 0; k < 5; k++) h = hash_add(h, kinds[k]);
    h = hash_add(h, (uint64_t)int_sum);
    /* Sample every 97th integer node's value. */
    int seen = 0;
    for (int i = 0; i < j->node_count; i++) {
        if (j->nodes[i].kind != N_INT) continue;
        if (seen % 97 == 0) h = hash_add(h, (uint64_t)j->nodes[i].value);
        seen++;
    }
    return hash_add(h, (uint64_t)j->node_count);
}

static void teardown(void *state) {
    JDoc *j = state;
    free(j->doc);
    free(j->nodes);
}

const Case json_case = { "json", sizeof(JDoc), setup, run, teardown };

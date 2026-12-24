/* CLBG benchmark: regex-redux (C, single-threaded)
 *
 * Uses a self-contained general regular-expression engine.  The engine
 * compiles patterns to a bytecode program and executes it with backtracking:
 * literals and escapes, '.', character classes (negation, ranges, \d \D \w \W
 * \s \S), anchors ^ and $, grouping, alternation, and greedy quantifiers
 * *, +, ?, {m}, {m,} and {m,n}.  Matching is leftmost with greedy backtracking
 * and global operations are non-overlapping.
 */

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

/* ------------------------------------------------------------------ */
/* Character sets and AST                                              */
/* ------------------------------------------------------------------ */

typedef struct {
    unsigned char map[256];
} CharSet;

enum NodeKind {
    NODE_EMPTY,
    NODE_SET,
    NODE_CONCAT,
    NODE_ALT,
    NODE_REPEAT,
    NODE_BOL,
    NODE_EOL,
};

typedef struct Node Node;

struct Node {
    enum NodeKind kind;
    CharSet set;
    Node **kids;
    size_t nkids;
    Node *child;
    int minimum;
    int maximum; /* -1 means unbounded */
};

static void *xmalloc(size_t size) {
    void *p = malloc(size ? size : 1);
    if (!p) {
        fprintf(stderr, "out of memory\n");
        exit(1);
    }
    return p;
}

static void *xrealloc(void *ptr, size_t size) {
    void *p = realloc(ptr, size ? size : 1);
    if (!p) {
        fprintf(stderr, "out of memory\n");
        exit(1);
    }
    return p;
}

static Node *node_new(enum NodeKind kind) {
    Node *n = (Node *)xmalloc(sizeof(Node));
    memset(n, 0, sizeof(Node));
    n->kind = kind;
    n->maximum = 0;
    return n;
}

static void node_free(Node *n) {
    if (!n) return;
    for (size_t i = 0; i < n->nkids; i++) {
        node_free(n->kids[i]);
    }
    free(n->kids);
    node_free(n->child);
    free(n);
}

static Node *node_set(const CharSet *set) {
    Node *n = node_new(NODE_SET);
    n->set = *set;
    return n;
}

static Node *node_list(enum NodeKind kind, Node **items, size_t count) {
    if (count == 0) return node_new(NODE_EMPTY);
    if (count == 1) {
        Node *only = items[0];
        free(items);
        return only;
    }
    Node *n = node_new(kind);
    n->kids = items;
    n->nkids = count;
    return n;
}

static void list_push(Node ***items, size_t *count, size_t *cap, Node *item) {
    if (*count == *cap) {
        *cap = *cap ? *cap * 2 : 8;
        *items = (Node **)xrealloc(*items, *cap * sizeof(Node *));
    }
    (*items)[(*count)++] = item;
}

static Node *node_repeat(Node *child, int minimum, int maximum) {
    if (maximum == 0) {
        node_free(child);
        return node_new(NODE_EMPTY);
    }
    if (minimum == 1 && maximum == 1) return child;
    Node *n = node_new(NODE_REPEAT);
    n->child = child;
    n->minimum = minimum;
    n->maximum = maximum;
    return n;
}

/* ------------------------------------------------------------------ */
/* Pattern parser                                                      */
/* ------------------------------------------------------------------ */

typedef struct {
    const unsigned char *pattern;
    size_t length;
    size_t pos;
} Parser;

static bool is_hex(unsigned char c, int *value) {
    if (c >= '0' && c <= '9') { *value = c - '0'; return true; }
    if (c >= 'a' && c <= 'f') { *value = c - 'a' + 10; return true; }
    if (c >= 'A' && c <= 'F') { *value = c - 'A' + 10; return true; }
    return false;
}

static void set_clear(CharSet *set) {
    memset(set->map, 0, sizeof(set->map));
}

static void set_negate(CharSet *set) {
    for (int i = 0; i < 256; i++) set->map[i] = (unsigned char)!set->map[i];
}

static void set_single(CharSet *set, unsigned char c) {
    set_clear(set);
    set->map[c] = 1;
}

static void set_dot(CharSet *set) {
    memset(set->map, 1, sizeof(set->map));
    set->map[(unsigned char)'\n'] = 0;
}

static void set_shorthand(CharSet *set, unsigned char c) {
    set_clear(set);
    bool negated = false;
    if (c == 'd' || c == 'D') {
        for (int i = '0'; i <= '9'; i++) set->map[i] = 1;
        negated = c == 'D';
    } else if (c == 'w' || c == 'W') {
        for (int i = '0'; i <= '9'; i++) set->map[i] = 1;
        for (int i = 'a'; i <= 'z'; i++) set->map[i] = 1;
        for (int i = 'A'; i <= 'Z'; i++) set->map[i] = 1;
        set->map[(unsigned char)'_'] = 1;
        negated = c == 'W';
    } else {
        set->map[(unsigned char)'\t'] = 1;
        set->map[(unsigned char)'\n'] = 1;
        set->map[(unsigned char)'\v'] = 1;
        set->map[(unsigned char)'\f'] = 1;
        set->map[(unsigned char)'\r'] = 1;
        set->map[(unsigned char)' '] = 1;
        negated = c == 'S';
    }
    if (negated) set_negate(set);
}

static bool is_shorthand(unsigned char c) {
    return c == 'd' || c == 'D' || c == 'w' || c == 'W' || c == 's' || c == 'S';
}

static unsigned char unescape_char(unsigned char c) {
    switch (c) {
        case 'n': return '\n';
        case 'r': return '\r';
        case 't': return '\t';
        default: return c;
    }
}

typedef struct {
    bool is_set;
    unsigned char code;
    CharSet set;
} ClassItem;

static ClassItem parse_class_item(Parser *p) {
    ClassItem item;
    memset(&item, 0, sizeof(item));
    if (p->pos >= p->length) {
        item.code = ']';
        return item;
    }
    unsigned char c = p->pattern[p->pos];
    if (c == '\\' && p->pos + 1 < p->length) {
        p->pos++;
        unsigned char esc = p->pattern[p->pos++];
        if (is_shorthand(esc)) {
            item.is_set = true;
            set_shorthand(&item.set, esc);
            return item;
        }
        if (esc == 'x' && p->pos + 1 < p->length) {
            int hi = 0, lo = 0;
            if (is_hex(p->pattern[p->pos], &hi) && is_hex(p->pattern[p->pos + 1], &lo)) {
                item.code = (unsigned char)(hi * 16 + lo);
                p->pos += 2;
                return item;
            }
        }
        item.code = unescape_char(esc);
        return item;
    }
    p->pos++;
    item.code = c;
    return item;
}

static void class_add_item(CharSet *set, const ClassItem *item) {
    if (item->is_set) {
        for (int i = 0; i < 256; i++) {
            if (item->set.map[i]) set->map[i] = 1;
        }
    } else {
        set->map[item->code] = 1;
    }
}

static Node *parse_class(Parser *p) {
    p->pos++; /* '[' */
    bool negated = false;
    if (p->pos < p->length && p->pattern[p->pos] == '^') {
        negated = true;
        p->pos++;
    }
    CharSet set;
    set_clear(&set);
    bool first_member = true;
    while (p->pos < p->length) {
        unsigned char c = p->pattern[p->pos];
        if (c == ']' && !first_member) {
            p->pos++;
            break;
        }
        ClassItem first = parse_class_item(p);
        if (!first.is_set && p->pos + 1 < p->length && p->pattern[p->pos] == '-' &&
            p->pattern[p->pos + 1] != ']') {
            p->pos++;
            ClassItem second = parse_class_item(p);
            if (!second.is_set) {
                int low = first.code;
                int high = second.code;
                if (low > high) {
                    int tmp = low;
                    low = high;
                    high = tmp;
                }
                for (int code = low; code <= high; code++) {
                    set.map[code] = 1;
                }
            } else {
                class_add_item(&set, &first);
                class_add_item(&set, &second);
            }
        } else {
            class_add_item(&set, &first);
        }
        first_member = false;
    }
    if (negated) set_negate(&set);
    return node_set(&set);
}

static Node *parse_attr_escape_node(Parser *p) {
    if (p->pos >= p->length) {
        CharSet set;
        set_single(&set, '\\');
        return node_set(&set);
    }
    unsigned char c = p->pattern[p->pos++];
    if (is_shorthand(c)) {
        CharSet set;
        set_shorthand(&set, c);
        return node_set(&set);
    }
    unsigned char code = unescape_char(c);
    if (c == 'x' && p->pos + 1 < p->length) {
        int hi = 0, lo = 0;
        if (is_hex(p->pattern[p->pos], &hi) && is_hex(p->pattern[p->pos + 1], &lo)) {
            code = (unsigned char)(hi * 16 + lo);
            p->pos += 2;
        }
    }
    CharSet set;
    set_single(&set, code);
    return node_set(&set);
}

static Node *parse_alternation(Parser *p);

typedef struct {
    bool valid;
    int minimum;
    int maximum;
    size_t next_pos;
} BraceResult;

static BraceResult parse_braces(Parser *p) {
    BraceResult result = { false, 0, 0, p->pos };
    size_t pos = p->pos + 1;
    if (pos >= p->length) return result;
    int minimum = 0;
    bool has_minimum = false;
    while (pos < p->length && p->pattern[pos] >= '0' && p->pattern[pos] <= '9') {
        minimum = minimum * 10 + (p->pattern[pos] - '0');
        has_minimum = true;
        pos++;
    }
    if (!has_minimum) return result;
    if (pos < p->length && p->pattern[pos] == '}') {
        result.valid = true;
        result.minimum = minimum;
        result.maximum = minimum;
        result.next_pos = pos + 1;
        return result;
    }
    if (pos >= p->length || p->pattern[pos] != ',') return result;
    pos++;
    if (pos < p->length && p->pattern[pos] == '}') {
        result.valid = true;
        result.minimum = minimum;
        result.maximum = -1;
        result.next_pos = pos + 1;
        return result;
    }
    int maximum = 0;
    bool has_maximum = false;
    while (pos < p->length && p->pattern[pos] >= '0' && p->pattern[pos] <= '9') {
        maximum = maximum * 10 + (p->pattern[pos] - '0');
        has_maximum = true;
        pos++;
    }
    if (has_maximum && pos < p->length && p->pattern[pos] == '}') {
        if (maximum < minimum) maximum = minimum;
        result.valid = true;
        result.minimum = minimum;
        result.maximum = maximum;
        result.next_pos = pos + 1;
    }
    return result;
}

static Node *parse_atom(Parser *p) {
    unsigned char c = p->pattern[p->pos];
    if (c == '(') {
        p->pos++;
        Node *inner = parse_alternation(p);
        if (p->pos < p->length && p->pattern[p->pos] == ')') p->pos++;
        return inner;
    }
    if (c == '[') return parse_class(p);
    if (c == '.') {
        p->pos++;
        CharSet set;
        set_dot(&set);
        return node_set(&set);
    }
    if (c == '^') {
        p->pos++;
        return node_new(NODE_BOL);
    }
    if (c == '$') {
        p->pos++;
        return node_new(NODE_EOL);
    }
    if (c == '\\') {
        p->pos++;
        return parse_attr_escape_node(p);
    }
    p->pos++;
    CharSet set;
    set_single(&set, c);
    return node_set(&set);
}

static Node *parse_sequence(Parser *p) {
    Node **items = NULL;
    size_t count = 0, cap = 0;
    while (p->pos < p->length) {
        unsigned char c = p->pattern[p->pos];
        if (c == '|' || c == ')') break;
        Node *atom = parse_atom(p);
        if (p->pos < p->length) {
            unsigned char q = p->pattern[p->pos];
            if (q == '*') {
                p->pos++;
                atom = node_repeat(atom, 0, -1);
            } else if (q == '+') {
                p->pos++;
                atom = node_repeat(atom, 1, -1);
            } else if (q == '?') {
                p->pos++;
                atom = node_repeat(atom, 0, 1);
            } else if (q == '{') {
                BraceResult braces = parse_braces(p);
                if (braces.valid) {
                    atom = node_repeat(atom, braces.minimum, braces.maximum);
                    p->pos = braces.next_pos;
                }
            }
        }
        list_push(&items, &count, &cap, atom);
    }
    return node_list(NODE_CONCAT, items, count);
}

static Node *parse_alternation(Parser *p) {
    Node **items = NULL;
    size_t count = 0, cap = 0;
    Node *first = parse_sequence(p);
    list_push(&items, &count, &cap, first);
    while (p->pos < p->length && p->pattern[p->pos] == '|') {
        p->pos++;
        Node *branch = parse_sequence(p);
        list_push(&items, &count, &cap, branch);
    }
    return node_list(NODE_ALT, items, count);
}

/* ------------------------------------------------------------------ */
/* First-character analysis and bytecode compiler                      */
/* ------------------------------------------------------------------ */

typedef struct {
    unsigned char map[256];
    bool nullable;
} FirstInfo;

static void first_union(FirstInfo *dst, const FirstInfo *src) {
    for (int i = 0; i < 256; i++) dst->map[i] |= src->map[i];
}

static FirstInfo node_first(const Node *n) {
    FirstInfo f;
    memset(&f, 0, sizeof(f));
    switch (n->kind) {
        case NODE_EMPTY:
        case NODE_BOL:
        case NODE_EOL:
            f.nullable = true;
            break;
        case NODE_SET:
            memcpy(f.map, n->set.map, 256);
            f.nullable = false;
            break;
        case NODE_CONCAT:
            f.nullable = true;
            for (size_t i = 0; i < n->nkids && f.nullable; i++) {
                FirstInfo child = node_first(n->kids[i]);
                first_union(&f, &child);
                if (!child.nullable) f.nullable = false;
            }
            break;
        case NODE_ALT:
            f.nullable = false;
            for (size_t i = 0; i < n->nkids; i++) {
                FirstInfo child = node_first(n->kids[i]);
                first_union(&f, &child);
                if (child.nullable) f.nullable = true;
            }
            break;
        case NODE_REPEAT: {
            FirstInfo child = node_first(n->child);
            f = child;
            if (n->minimum == 0 || n->maximum == 0) f.nullable = true;
            break;
        }
    }
    return f;
}

enum Opcode {
    OP_MATCH = 0,
    OP_CHAR = 1,
    OP_STAR = 2,
    OP_SPLIT = 3,
    OP_JUMP = 4,
    OP_BOL = 5,
    OP_EOL = 6,
    OP_MARK = 7,
    OP_CHECK = 8,
};

typedef struct {
    int op;
    CharSet set;
    int a;
    int b;
    int loop_id;
} Inst;

typedef struct {
    Inst *code;
    size_t length;
    size_t capacity;
    int next_loop;
    FirstInfo first;
} Program;

static void program_emit(Program *prog, const Inst *inst) {
    if (prog->length == prog->capacity) {
        prog->capacity = prog->capacity ? prog->capacity * 2 : 32;
        prog->code = (Inst *)xrealloc(prog->code, prog->capacity * sizeof(Inst));
    }
    prog->code[prog->length++] = *inst;
}

static int emit_simple(Program *prog, int op, const CharSet *set, int a, int b, int loop_id) {
    Inst inst;
    memset(&inst, 0, sizeof(inst));
    inst.op = op;
    if (set) inst.set = *set;
    inst.a = a;
    inst.b = b;
    inst.loop_id = loop_id;
    program_emit(prog, &inst);
    return (int)prog->length - 1;
}

static void compile_node(Program *prog, const Node *n) {
    CharSet empty_set;
    set_clear(&empty_set);
    switch (n->kind) {
        case NODE_EMPTY:
            break;
        case NODE_BOL:
            emit_simple(prog, OP_BOL, &empty_set, 0, 0, 0);
            break;
        case NODE_EOL:
            emit_simple(prog, OP_EOL, &empty_set, 0, 0, 0);
            break;
        case NODE_SET:
            emit_simple(prog, OP_CHAR, &n->set, 0, 0, 0);
            break;
        case NODE_CONCAT:
            for (size_t i = 0; i < n->nkids; i++) compile_node(prog, n->kids[i]);
            break;
        case NODE_ALT: {
            int *jumps = NULL;
            size_t njumps = 0, jcap = 0;
            for (size_t i = 0; i < n->nkids; i++) {
                if (i + 1 < n->nkids) {
                    int split_pc = emit_simple(prog, OP_SPLIT, &empty_set, 0, 0, 0);
                    prog->code[split_pc].a = (int)prog->length;
                    compile_node(prog, n->kids[i]);
                    int jump_pc = emit_simple(prog, OP_JUMP, &empty_set, 0, 0, 0);
                    if (njumps == jcap) {
                        jcap = jcap ? jcap * 2 : 8;
                        jumps = (int *)xrealloc(jumps, jcap * sizeof(int));
                    }
                    jumps[njumps++] = jump_pc;
                    prog->code[split_pc].b = (int)prog->length;
                } else {
                    compile_node(prog, n->kids[i]);
                }
            }
            int end_pc = (int)prog->length;
            for (size_t j = 0; j < njumps; j++) {
                prog->code[jumps[j]].a = end_pc;
            }
            free(jumps);
            break;
        }
        case NODE_REPEAT: {
            for (int i = 0; i < n->minimum; i++) {
                compile_node(prog, n->child);
            }
            if (n->maximum == -1) {
                if (n->child->kind == NODE_SET) {
                    emit_simple(prog, OP_STAR, &n->child->set, 0, 0, 0);
                } else {
                    int loop_id = prog->next_loop++;
                    int loop_start = (int)prog->length;
                    int split_pc = emit_simple(prog, OP_SPLIT, &empty_set, 0, 0, 0);
                    prog->code[split_pc].a = loop_start + 1;
                    emit_simple(prog, OP_MARK, &empty_set, 0, 0, loop_id);
                    compile_node(prog, n->child);
                    emit_simple(prog, OP_CHECK, &empty_set, 0, 0, loop_id);
                    emit_simple(prog, OP_JUMP, &empty_set, loop_start, 0, 0);
                    prog->code[split_pc].b = (int)prog->length;
                }
            } else {
                for (int k = n->minimum; k < n->maximum; k++) {
                    int split_pc = emit_simple(prog, OP_SPLIT, &empty_set, 0, 0, 0);
                    prog->code[split_pc].a = (int)prog->length;
                    compile_node(prog, n->child);
                    prog->code[split_pc].b = (int)prog->length;
                }
            }
            break;
        }
    }
}

static void program_compile(Program *prog, const char *pattern) {
    memset(prog, 0, sizeof(*prog));
    Parser parser;
    parser.pattern = (const unsigned char *)pattern;
    parser.length = strlen(pattern);
    parser.pos = 0;
    Node *root = parse_alternation(&parser);
    prog->first = node_first(root);
    CharSet empty_set;
    set_clear(&empty_set);
    compile_node(prog, root);
    emit_simple(prog, OP_MATCH, &empty_set, 0, 0, 0);
    node_free(root);
}

static void program_free(Program *prog) {
    free(prog->code);
    prog->code = NULL;
    prog->length = 0;
    prog->capacity = 0;
}

/* ------------------------------------------------------------------ */
/* Backtracking VM                                                     */
/* ------------------------------------------------------------------ */

typedef struct {
    int *kind;
    int *pc;
    int *pos;
    int *aux;
    int *ftrail;
    size_t len;
    size_t cap;
    int *trail_loop;
    int *trail_old;
    size_t trail_len;
    size_t trail_cap;
    int *loop_pos;
    size_t loop_count;
} Matcher;

static void matcher_init(Matcher *m, const Program *prog) {
    memset(m, 0, sizeof(*m));
    m->loop_count = (size_t)(prog->next_loop > 0 ? prog->next_loop : 0);
    if (m->loop_count > 0) {
        m->loop_pos = (int *)xmalloc(m->loop_count * sizeof(int));
        memset(m->loop_pos, 0, m->loop_count * sizeof(int));
    }
}

static void matcher_free(Matcher *m) {
    free(m->kind);
    free(m->pc);
    free(m->pos);
    free(m->aux);
    free(m->ftrail);
    free(m->trail_loop);
    free(m->trail_old);
    free(m->loop_pos);
    memset(m, 0, sizeof(*m));
}

static void matcher_reserve(Matcher *m, size_t need) {
    if (need <= m->cap) return;
    size_t cap = m->cap ? m->cap : 64;
    while (cap < need) cap *= 2;
    m->kind = (int *)xrealloc(m->kind, cap * sizeof(int));
    m->pc = (int *)xrealloc(m->pc, cap * sizeof(int));
    m->pos = (int *)xrealloc(m->pos, cap * sizeof(int));
    m->aux = (int *)xrealloc(m->aux, cap * sizeof(int));
    m->ftrail = (int *)xrealloc(m->ftrail, cap * sizeof(int));
    m->cap = cap;
}

static void matcher_trail_reserve(Matcher *m, size_t need) {
    if (need <= m->trail_cap) return;
    size_t cap = m->trail_cap ? m->trail_cap : 64;
    while (cap < need) cap *= 2;
    m->trail_loop = (int *)xrealloc(m->trail_loop, cap * sizeof(int));
    m->trail_old = (int *)xrealloc(m->trail_old, cap * sizeof(int));
    m->trail_cap = cap;
}

static void matcher_trail_push(Matcher *m, int loop_id, int old_value) {
    matcher_trail_reserve(m, m->trail_len + 1);
    m->trail_loop[m->trail_len] = loop_id;
    m->trail_old[m->trail_len] = old_value;
    m->trail_len++;
}

static void matcher_unwind(Matcher *m, size_t target) {
    while (m->trail_len > target) {
        m->trail_len--;
        m->loop_pos[m->trail_loop[m->trail_len]] = m->trail_old[m->trail_len];
    }
}

static void matcher_push(Matcher *m, int kind, int pc, int pos, int aux) {
    matcher_reserve(m, m->len + 1);
    m->kind[m->len] = kind;
    m->pc[m->len] = pc;
    m->pos[m->len] = pos;
    m->aux[m->len] = aux;
    m->ftrail[m->len] = (int)m->trail_len;
    m->len++;
}

static int match_from(const Program *prog, Matcher *m, const unsigned char *text, size_t length, size_t start) {
    matcher_unwind(m, 0);
    m->len = 0;
    int pc = 0;
    int pos = (int)start;
    for (;;) {
        bool failed = false;
        while (!failed) {
            const Inst *inst = &prog->code[pc];
            switch (inst->op) {
                case OP_MATCH:
                    return pos;
                case OP_CHAR:
                    if (pos < (int)length && inst->set.map[text[pos]]) {
                        pos++;
                        pc++;
                    } else {
                        failed = true;
                    }
                    break;
                case OP_STAR: {
                    int run_start = pos;
                    while (pos < (int)length && inst->set.map[text[pos]]) pos++;
                    if (pos > run_start) {
                        matcher_push(m, 1, pc + 1, pos - 1, run_start);
                    }
                    pc++;
                    break;
                }
                case OP_SPLIT:
                    matcher_push(m, 0, inst->b, pos, 0);
                    pc = inst->a;
                    break;
                case OP_JUMP:
                    pc = inst->a;
                    break;
                case OP_BOL:
                    if (pos == 0) pc++;
                    else failed = true;
                    break;
                case OP_EOL:
                    if (pos == (int)length) pc++;
                    else failed = true;
                    break;
                case OP_MARK:
                    matcher_trail_push(m, inst->loop_id, m->loop_pos[inst->loop_id]);
                    m->loop_pos[inst->loop_id] = pos;
                    pc++;
                    break;
                case OP_CHECK:
                    if (pos == m->loop_pos[inst->loop_id]) {
                        failed = true;
                    } else {
                        pc++;
                    }
                    break;
                default:
                    failed = true;
                    break;
            }
        }
        bool found = false;
        int next_pc = 0;
        int next_pos = 0;
        while (m->len > 0 && !found) {
            m->len--;
            int kind = m->kind[m->len];
            int fpc = m->pc[m->len];
            int fpos = m->pos[m->len];
            int faux = m->aux[m->len];
            int ftrail = m->ftrail[m->len];
            matcher_unwind(m, (size_t)ftrail);
            if (kind == 0) {
                next_pc = fpc;
                next_pos = fpos;
                found = true;
            } else if (fpos >= faux) {
                if (fpos > faux) {
                    matcher_push(m, 1, fpc, fpos - 1, faux);
                }
                next_pc = fpc;
                next_pos = fpos;
                found = true;
            }
        }
        if (!found) return -1;
        pc = next_pc;
        pos = next_pos;
    }
}

static bool should_try(const Program *prog, const unsigned char *text, size_t length, size_t pos) {
    if (prog->first.nullable) return true;
    if (pos >= length) return false;
    return prog->first.map[text[pos]] != 0;
}

static size_t regex_count(const char *pattern, const unsigned char *text, size_t length) {
    Program prog;
    program_compile(&prog, pattern);
    Matcher m;
    matcher_init(&m, &prog);
    size_t count = 0;
    size_t pos = 0;
    while (pos <= length) {
        if (should_try(&prog, text, length, pos)) {
            int end = match_from(&prog, &m, text, length, pos);
            if (end >= 0) {
                count++;
                if ((size_t)end > pos) {
                    pos = (size_t)end;
                    continue;
                }
            }
        }
        pos++;
    }
    matcher_free(&m);
    program_free(&prog);
    return count;
}

typedef struct {
    char *data;
    size_t len;
    size_t cap;
} Buffer;

static void buffer_reserve(Buffer *b, size_t extra) {
    if (b->len + extra <= b->cap) return;
    size_t cap = b->cap ? b->cap : 256;
    while (cap < b->len + extra) cap *= 2;
    b->data = (char *)xrealloc(b->data, cap);
    b->cap = cap;
}

static void buffer_append(Buffer *b, const char *data, size_t len) {
    if (len == 0) return;
    buffer_reserve(b, len);
    memcpy(b->data + b->len, data, len);
    b->len += len;
}

static char *regex_replace(
    const char *pattern,
    const unsigned char *text,
    size_t length,
    const char *replacement,
    size_t *out_length
) {
    Program prog;
    program_compile(&prog, pattern);
    Matcher m;
    matcher_init(&m, &prog);
    Buffer out;
    memset(&out, 0, sizeof(out));
    size_t repl_len = strlen(replacement);
    size_t pos = 0;
    size_t last = 0;
    while (pos <= length) {
        if (should_try(&prog, text, length, pos)) {
            int end = match_from(&prog, &m, text, length, pos);
            if (end >= 0) {
                if (pos > last) buffer_append(&out, (const char *)text + last, pos - last);
                buffer_append(&out, replacement, repl_len);
                if ((size_t)end > pos) {
                    last = (size_t)end;
                    pos = (size_t)end;
                } else {
                    last = pos;
                    pos++;
                }
                continue;
            }
        }
        pos++;
    }
    if (last < length) buffer_append(&out, (const char *)text + last, length - last);
    matcher_free(&m);
    program_free(&prog);
    buffer_reserve(&out, 1);
    out.data[out.len] = '\0';
    *out_length = out.len;
    return out.data ? out.data : (char *)xmalloc(1);
}

static unsigned char *read_stdin_all(size_t *out_length) {
    size_t cap = 1 << 16;
    size_t len = 0;
    unsigned char *buf = (unsigned char *)xmalloc(cap);
    for (;;) {
        if (len == cap) {
            cap *= 2;
            buf = (unsigned char *)xrealloc(buf, cap);
        }
        size_t got = fread(buf + len, 1, cap - len, stdin);
        len += got;
        if (got == 0) break;
    }
    *out_length = len;
    return buf;
}

int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdin), _O_BINARY);
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    static char input_buf[1 << 20];
    setvbuf(stdin, input_buf, _IOFBF, sizeof input_buf);

    size_t raw_length = 0;
    unsigned char *raw = read_stdin_all(&raw_length);

    size_t sequence_length = 0;
    char *sequence_chars = regex_replace(">[^\n]*\n|\n", raw, raw_length, "", &sequence_length);
    unsigned char *sequence = (unsigned char *)sequence_chars;

    const char *patterns[] = {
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
    size_t pattern_count = sizeof(patterns) / sizeof(patterns[0]);
    for (size_t i = 0; i < pattern_count; i++) {
        size_t count = regex_count(patterns[i], sequence, sequence_length);
        printf("%s %zu\n", patterns[i], count);
    }

    const char *replacements[][2] = {
        { "tHa[Nt]", "<4>" },
        { "aND|caN|Ha[DS]|WaS", "<3>" },
        { "a[NSt]|BY", "<2>" },
        { "<[^>]*>", "|" },
        { "\\|[^|][^|]*\\|", "-" },
    };
    unsigned char *current = sequence;
    size_t current_length = sequence_length;
    for (size_t i = 0; i < 5; i++) {
        size_t next_length = 0;
        char *next = regex_replace(
            replacements[i][0],
            current,
            current_length,
            replacements[i][1],
            &next_length
        );
        free(current);
        current = (unsigned char *)next;
        current_length = next_length;
    }

    printf("\n%zu\n%zu\n%zu\n", raw_length, sequence_length, current_length);
    free(current);
    free(raw);
    return 0;
}

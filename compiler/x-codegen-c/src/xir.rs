//! XIR → C emitter (Tier2 backend; dispatch state-machine form).
//!
//! Emits the [`x_xir::structure_region`] dispatch form — valid for every
//! CFG, including irreducible ones — for the same subset the XIR
//! reference executor and the TypeScript/Python/Rust emitters support:
//! scalar ops, direct/indirect (closure) calls, dynamic lists/maps,
//! heap aggregates (`x.rc.alloc`/`set_field`/`field` as shared heap
//! objects), module globals, and print conversions. Values are a
//! generated tagged-union `XValue` mirroring the executor's `ExecValue`
//! identity model one-to-one, so its semantics (checked arithmetic,
//! truncating division, index defaults, struct/enum printing) port
//! directly into the prelude helpers; traps print to stderr and exit 1
//! like the interpreter.
//!
//! The relooper-tree fast path is intentionally not used yet: the
//! dispatch form is always correct. Anything outside the subset is a
//! hard [`EmitError`], never a guess.

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    structure_region, AttrValue, Block, Context, Edge, Module, Operation, StructuredFlow,
    StructuredState, Transition, Type, TypeId, ValueId, DIALECT_CORE, DIALECT_TARGET,
};

/// Why emission failed.
#[derive(Clone, Debug, PartialEq)]
pub enum EmitError {
    /// Region could not be structured.
    Structure(x_xir::StructureError),
    /// Operation outside the emitter subset.
    UnsupportedOp(String),
    /// Call to a callee outside the subset.
    UnsupportedCallee(String),
    /// Wrong operand count for a known operation.
    OperandCount {
        /// Operation name.
        op: String,
        /// Expected operand count.
        expected: usize,
    },
}

impl fmt::Display for EmitError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Structure(error) => write!(f, "cannot structure region: {error}"),
            Self::UnsupportedOp(op) => write!(f, "unsupported operation `{op}`"),
            Self::UnsupportedCallee(name) => write!(f, "unsupported callee `{name}`"),
            Self::OperandCount { op, expected } => {
                write!(f, "`{op}` needs {expected} operand(s)")
            }
        }
    }
}

impl std::error::Error for EmitError {}

impl From<x_xir::StructureError> for EmitError {
    fn from(error: x_xir::StructureError) -> Self {
        Self::Structure(error)
    }
}

type Result<T> = std::result::Result<T, EmitError>;

/// Runtime prelude prepended to every emitted file: the `XValue`
/// identity model plus helpers porting the reference executor's
/// semantics (coercions, checked arithmetic, compare/index defaults,
/// dynamic collections, aggregate field access, `Display` printing).
/// Traps call `_xdie`, which exits 1 like the interpreter's runtime
/// errors.
const PRELUDE: &str = r##"#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <limits.h>
#include <math.h>

typedef struct XStruct XStruct;
typedef struct XList XList;
typedef struct XMap XMap;
typedef struct XValue XValue;

struct XList {
    XValue *items;
    long long len;
    long long cap;
};
struct XMap {
    XValue *keys;
    XValue *vals;
    long long len;
    long long cap;
};
struct XStruct {
    const char *type_name;
    const char **variants;
    int n_variants;
    const char **field_names;
    int n_fields;
    XValue *fields;
};

enum { XV_INT = 0, XV_FLOAT, XV_BOOL, XV_STR, XV_CHAR, XV_UNIT, XV_LIST, XV_MAP, XV_STRUCT };

struct XValue {
    int tag;
    union {
        long long i;
        double f;
        int b;
        const char *s;
        XList *l;
        XMap *m;
        XStruct *st;
    } u;
};

static _Noreturn void _xdie(const char *msg) {
    fprintf(stderr, "运行时错误: %s\n", msg);
    exit(1);
}
static void *_xnew(size_t n) {
    void *p = malloc(n ? n : 1);
    if (!p) _xdie("out of memory");
    return p;
}
static char *_xdup(const char *s) {
    size_t n = strlen(s) + 1;
    char *p = _xnew(n);
    memcpy(p, s, n);
    return p;
}

static XValue _xint(long long v) { XValue r; r.tag = XV_INT; r.u.i = v; return r; }
static XValue _xfloat(double v) { XValue r; r.tag = XV_FLOAT; r.u.f = v; return r; }
static XValue _xbool(int v) { XValue r; r.tag = XV_BOOL; r.u.b = v ? 1 : 0; return r; }
static XValue _xstr(const char *s) { XValue r; r.tag = XV_STR; r.u.s = _xdup(s); return r; }
static XValue _xchar(long long cp) {
    if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0;
    XValue r; r.tag = XV_CHAR; r.u.i = cp; return r;
}
static XValue _xunit(void) { XValue r; r.tag = XV_UNIT; r.u.i = 0; return r; }
static XValue _xlist_new(void) {
    XList *l = _xnew(sizeof *l);
    l->items = NULL; l->len = 0; l->cap = 0;
    XValue r; r.tag = XV_LIST; r.u.l = l; return r;
}
static XValue _xmap_new(void) {
    XMap *m = _xnew(sizeof *m);
    m->keys = NULL; m->vals = NULL; m->len = 0; m->cap = 0;
    XValue r; r.tag = XV_MAP; r.u.m = m; return r;
}
static XValue _xstruct_lit(const char *type_name, const char **variants, int n_variants,
                           const char **field_names, int n_fields,
                           XValue *fields, int n_fill) {
    XStruct *o = _xnew(sizeof *o);
    o->type_name = _xdup(type_name);
    o->n_variants = n_variants;
    o->variants = _xnew(sizeof(char *) * (size_t)(n_variants > 0 ? n_variants : 1));
    for (int i = 0; i < n_variants; i++) o->variants[i] = _xdup(variants[i]);
    o->n_fields = n_fields;
    o->field_names = _xnew(sizeof(char *) * (size_t)(n_fields > 0 ? n_fields : 1));
    for (int i = 0; i < n_fields; i++) o->field_names[i] = _xdup(field_names[i]);
    o->fields = _xnew(sizeof(XValue) * (size_t)(n_fields > 0 ? n_fields : 1));
    for (int i = 0; i < n_fields; i++) {
        o->fields[i] = i < n_fill ? fields[i] : _xunit();
    }
    XValue r; r.tag = XV_STRUCT; r.u.st = o; return r;
}

static long long _xf2i(double f) {
    if (isnan(f)) return 0;
    if (f >= 9223372036854775807.0) return LLONG_MAX;
    if (f <= -9223372036854775808.0) return LLONG_MIN;
    return (long long)f;
}
static long long _xas_int(XValue v) {
    switch (v.tag) {
    case XV_INT: return v.u.i;
    case XV_FLOAT: return _xf2i(v.u.f);
    case XV_BOOL: return v.u.b;
    case XV_CHAR: return v.u.i;
    default: return 0;
    }
}
static double _xas_float(XValue v) {
    switch (v.tag) {
    case XV_FLOAT: return v.u.f;
    case XV_INT: return (double)v.u.i;
    case XV_BOOL: return (double)v.u.b;
    case XV_CHAR: return (double)v.u.i;
    default: return 0.0;
    }
}
static int _xas_bool(XValue v) {
    switch (v.tag) {
    case XV_BOOL: return v.u.b;
    case XV_INT: return v.u.i != 0;
    case XV_FLOAT: return v.u.f != 0.0;
    default: return 0;
    }
}

typedef struct { char *buf; size_t len; size_t cap; } XStrBuf;
static void _sb_init(XStrBuf *sb) {
    sb->cap = 64; sb->len = 0;
    sb->buf = _xnew(sb->cap);
    sb->buf[0] = '\0';
}
static void _sb_putsn(XStrBuf *sb, const char *s, size_t n) {
    if (sb->len + n + 1 > sb->cap) {
        while (sb->len + n + 1 > sb->cap) sb->cap *= 2;
        char *nb = _xnew(sb->cap);
        memcpy(nb, sb->buf, sb->len);
        free(sb->buf);
        sb->buf = nb;
    }
    memcpy(sb->buf + sb->len, s, n);
    sb->len += n;
    sb->buf[sb->len] = '\0';
}
static void _sb_puts(XStrBuf *sb, const char *s) { _sb_putsn(sb, s, strlen(s)); }
static void _sb_putc(XStrBuf *sb, char c) { _sb_putsn(sb, &c, 1); }

static int _xu8_decode(const char *s, long long *cp) {
    unsigned char c = (unsigned char)s[0];
    if (c < 0x80) { *cp = c; return 1; }
    if ((c & 0xE0) == 0xC0 && s[1]) {
        *cp = ((c & 0x1F) << 6) | ((unsigned char)s[1] & 0x3F);
        return 2;
    }
    if ((c & 0xF0) == 0xE0 && s[1] && s[2]) {
        *cp = ((c & 0x0F) << 12) | (((unsigned char)s[1] & 0x3F) << 6) |
              ((unsigned char)s[2] & 0x3F);
        return 3;
    }
    if ((c & 0xF8) == 0xF0 && s[1] && s[2] && s[3]) {
        *cp = ((c & 0x07) << 18) | (((unsigned char)s[1] & 0x3F) << 12) |
              (((unsigned char)s[2] & 0x3F) << 6) | ((unsigned char)s[3] & 0x3F);
        return 4;
    }
    *cp = c;
    return 1;
}
static int _xu8_encode(long long cp, char out[4]) {
    uint32_t c = (uint32_t)cp;
    if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) c = 0xFFFD;
    if (c < 0x80) { out[0] = (char)c; return 1; }
    if (c < 0x800) {
        out[0] = (char)(0xC0 | (c >> 6));
        out[1] = (char)(0x80 | (c & 0x3F));
        return 2;
    }
    if (c < 0x10000) {
        out[0] = (char)(0xE0 | (c >> 12));
        out[1] = (char)(0x80 | ((c >> 6) & 0x3F));
        out[2] = (char)(0x80 | (c & 0x3F));
        return 3;
    }
    out[0] = (char)(0xF0 | (c >> 18));
    out[1] = (char)(0x80 | ((c >> 12) & 0x3F));
    out[2] = (char)(0x80 | ((c >> 6) & 0x3F));
    out[3] = (char)(0x80 | (c & 0x3F));
    return 4;
}
static long long _xu8_len(const char *s) {
    long long n = 0;
    long long cp;
    while (*s) { s += _xu8_decode(s, &cp); n++; }
    return n;
}

static void _xexpand_exp(char *buf, size_t n) {
    char *epos = strchr(buf, 'e');
    if (!epos) epos = strchr(buf, 'E');
    if (!epos) return;
    long exp10 = strtol(epos + 1, NULL, 10);
    char digits[64];
    int neg = 0;
    int di = 0;
    for (char *p = buf; p < epos; p++) {
        if (*p == '-') neg = 1;
        else if (*p >= '0' && *p <= '9') digits[di++] = *p;
    }
    digits[di] = '\0';
    long point = exp10 + 1;
    char tmp[600];
    size_t o = 0;
    if (neg) tmp[o++] = '-';
    if (point >= di) {
        memcpy(tmp + o, digits, (size_t)di);
        o += (size_t)di;
        for (long i = di; i < point; i++) tmp[o++] = '0';
    } else if (point <= 0) {
        tmp[o++] = '0';
        tmp[o++] = '.';
        for (long i = 0; i < -point; i++) tmp[o++] = '0';
        memcpy(tmp + o, digits, (size_t)di);
        o += (size_t)di;
    } else {
        memcpy(tmp + o, digits, (size_t)point);
        o += (size_t)point;
        tmp[o++] = '.';
        memcpy(tmp + o, digits + point, (size_t)(di - point));
        o += (size_t)(di - point);
    }
    tmp[o] = '\0';
    snprintf(buf, n, "%s", tmp);
}
static void _xfmt_f64(double v, char *buf, size_t n) {
    if (isnan(v)) { snprintf(buf, n, "NaN"); return; }
    if (isinf(v)) { snprintf(buf, n, v < 0 ? "-inf" : "inf"); return; }
    if (v == trunc(v)) { snprintf(buf, n, "%.1f", v); return; }
    for (int prec = 1; prec <= 17; prec++) {
        snprintf(buf, n, "%.*g", prec, v);
        if (strtod(buf, NULL) == v) break;
    }
    if (strchr(buf, 'e') || strchr(buf, 'E')) _xexpand_exp(buf, n);
}

static void _xdisplay(XStrBuf *sb, XValue v) {
    char num[512];
    switch (v.tag) {
    case XV_INT:
        snprintf(num, sizeof num, "%lld", v.u.i);
        _sb_puts(sb, num);
        break;
    case XV_BOOL:
        _sb_puts(sb, v.u.b ? "true" : "false");
        break;
    case XV_FLOAT:
        _xfmt_f64(v.u.f, num, sizeof num);
        _sb_puts(sb, num);
        break;
    case XV_STR:
        _sb_puts(sb, v.u.s);
        break;
    case XV_CHAR: {
        char enc[4];
        int m = _xu8_encode(v.u.i, enc);
        _sb_putsn(sb, enc, (size_t)m);
        break;
    }
    case XV_UNIT:
        _sb_puts(sb, "()");
        break;
    case XV_LIST:
        _sb_putc(sb, '[');
        for (long long i = 0; i < v.u.l->len; i++) {
            if (i) _sb_puts(sb, ", ");
            _xdisplay(sb, v.u.l->items[i]);
        }
        _sb_putc(sb, ']');
        break;
    case XV_MAP:
        _sb_putc(sb, '{');
        for (long long i = 0; i < v.u.m->len; i++) {
            if (i) _sb_puts(sb, ", ");
            _xdisplay(sb, v.u.m->keys[i]);
            _sb_puts(sb, ": ");
            _xdisplay(sb, v.u.m->vals[i]);
        }
        _sb_putc(sb, '}');
        break;
    case XV_STRUCT: {
        XStruct *o = v.u.st;
        if (o->n_variants == 0) {
            _sb_puts(sb, o->type_name);
            _sb_putc(sb, '{');
            for (int i = 0; i < o->n_fields; i++) {
                if (i) _sb_puts(sb, ", ");
                _sb_puts(sb, o->field_names[i]);
                _sb_puts(sb, ": ");
                _xdisplay(sb, o->fields[i]);
            }
            _sb_putc(sb, '}');
        } else {
            long long tag = o->n_fields > 0 ? _xas_int(o->fields[0]) : 0;
            const char *variant = "?";
            if (tag >= 0 && tag < o->n_variants) variant = o->variants[tag];
            _sb_puts(sb, o->type_name);
            _sb_putc(sb, '.');
            _sb_puts(sb, variant);
            int first = 1;
            for (int i = 1; i < o->n_fields; i++) {
                if (o->fields[i].tag == XV_UNIT) continue;
                if (first) { _sb_putc(sb, '('); first = 0; }
                else _sb_puts(sb, ", ");
                _xdisplay(sb, o->fields[i]);
            }
            if (!first) _sb_putc(sb, ')');
        }
        break;
    }
    }
}
static const char *_xas_str(XValue v) {
    XStrBuf sb;
    _sb_init(&sb);
    _xdisplay(&sb, v);
    return sb.buf;
}

static int _xveq(XValue a, XValue b) {
    if (a.tag != b.tag) return 0;
    switch (a.tag) {
    case XV_INT:
    case XV_CHAR:
        return a.u.i == b.u.i;
    case XV_FLOAT:
        return a.u.f == b.u.f;
    case XV_BOOL:
        return a.u.b == b.u.b;
    case XV_STR:
        return strcmp(a.u.s, b.u.s) == 0;
    case XV_UNIT:
        return 1;
    case XV_LIST:
        if (a.u.l->len != b.u.l->len) return 0;
        for (long long i = 0; i < a.u.l->len; i++) {
            if (!_xveq(a.u.l->items[i], b.u.l->items[i])) return 0;
        }
        return 1;
    case XV_MAP:
        if (a.u.m->len != b.u.m->len) return 0;
        for (long long i = 0; i < a.u.m->len; i++) {
            if (!_xveq(a.u.m->keys[i], b.u.m->keys[i])) return 0;
            if (!_xveq(a.u.m->vals[i], b.u.m->vals[i])) return 0;
        }
        return 1;
    case XV_STRUCT: {
        XStruct *x = a.u.st;
        XStruct *y = b.u.st;
        if (strcmp(x->type_name, y->type_name) != 0) return 0;
        if (x->n_variants != y->n_variants || x->n_fields != y->n_fields) return 0;
        for (int i = 0; i < x->n_variants; i++) {
            if (strcmp(x->variants[i], y->variants[i]) != 0) return 0;
        }
        for (int i = 0; i < x->n_fields; i++) {
            if (strcmp(x->field_names[i], y->field_names[i]) != 0) return 0;
            if (!_xveq(x->fields[i], y->fields[i])) return 0;
        }
        return 1;
    }
    }
    return 0;
}

static int _xfloat_pair(XValue a, XValue b, double *x, double *y) {
    int aok = a.tag == XV_FLOAT || a.tag == XV_INT;
    int bok = b.tag == XV_FLOAT || b.tag == XV_INT;
    if (aok && bok && (a.tag == XV_FLOAT || b.tag == XV_FLOAT)) {
        *x = _xas_float(a);
        *y = _xas_float(b);
        return 1;
    }
    return 0;
}
static void _xints(XValue a, XValue b, long long *x, long long *y) {
    if (a.tag != XV_INT || b.tag != XV_INT) _xdie("integer operands expected");
    *x = a.u.i;
    *y = b.u.i;
}
static XValue _xadd(XValue a, XValue b) {
    double x, y;
    if (_xfloat_pair(a, b, &x, &y)) return _xfloat(x + y);
    long long xi, yi, r;
    _xints(a, b, &xi, &yi);
    if (__builtin_add_overflow(xi, yi, &r)) _xdie("integer overflow");
    return _xint(r);
}
static XValue _xsub(XValue a, XValue b) {
    double x, y;
    if (_xfloat_pair(a, b, &x, &y)) return _xfloat(x - y);
    long long xi, yi, r;
    _xints(a, b, &xi, &yi);
    if (__builtin_sub_overflow(xi, yi, &r)) _xdie("integer overflow");
    return _xint(r);
}
static XValue _xmul(XValue a, XValue b) {
    double x, y;
    if (_xfloat_pair(a, b, &x, &y)) return _xfloat(x * y);
    long long xi, yi, r;
    _xints(a, b, &xi, &yi);
    if (__builtin_mul_overflow(xi, yi, &r)) _xdie("integer overflow");
    return _xint(r);
}
static XValue _xdiv(XValue a, XValue b) {
    double x, y;
    if (_xfloat_pair(a, b, &x, &y)) return _xfloat(x / y);
    long long xi, yi;
    _xints(a, b, &xi, &yi);
    if (yi == 0) _xdie("division by zero");
    if (xi == LLONG_MIN && yi == -1) _xdie("integer overflow");
    return _xint(xi / yi);
}
static XValue _xrem(XValue a, XValue b) {
    double x, y;
    if (_xfloat_pair(a, b, &x, &y)) return _xfloat(fmod(x, y));
    long long xi, yi;
    _xints(a, b, &xi, &yi);
    if (yi == 0) _xdie("division by zero");
    if (xi == LLONG_MIN && yi == -1) return _xint(0);
    return _xint(xi % yi);
}
static XValue _xbitand(XValue a, XValue b) {
    long long x, y;
    _xints(a, b, &x, &y);
    return _xint(x & y);
}
static XValue _xbitor(XValue a, XValue b) {
    long long x, y;
    _xints(a, b, &x, &y);
    return _xint(x | y);
}
static XValue _xxor(XValue a, XValue b) {
    long long x, y;
    _xints(a, b, &x, &y);
    return _xint(x ^ y);
}
static XValue _xshl(XValue a, XValue b) {
    long long x, y;
    _xints(a, b, &x, &y);
    if (y < 0 || y >= 64) _xdie("shift overflow");
    return _xint(x << y);
}
static XValue _xshr(XValue a, XValue b) {
    long long x, y;
    _xints(a, b, &x, &y);
    if (y < 0 || y >= 64) _xdie("shift overflow");
    return _xint(x >> y);
}
static XValue _xand(XValue a, XValue b) {
    if (a.tag != XV_BOOL || b.tag != XV_BOOL) _xdie("boolean operands expected");
    return _xbool(a.u.b && b.u.b);
}
static XValue _xor(XValue a, XValue b) {
    if (a.tag != XV_BOOL || b.tag != XV_BOOL) _xdie("boolean operands expected");
    return _xbool(a.u.b || b.u.b);
}
static XValue _xneg(XValue v) {
    if (v.tag == XV_INT) {
        if (v.u.i == LLONG_MIN) _xdie("integer overflow");
        return _xint(-v.u.i);
    }
    if (v.tag == XV_FLOAT) return _xfloat(-v.u.f);
    _xdie("integer operand expected");
    return _xunit();
}
static XValue _xnot(XValue v) {
    if (v.tag != XV_BOOL) _xdie("boolean operand expected");
    return _xbool(!v.u.b);
}
static XValue _xbitnot(XValue v) {
    if (v.tag != XV_INT) _xdie("integer operand expected");
    return _xint(~v.u.i);
}
static XValue _xabs(XValue v) {
    if (v.tag == XV_INT) {
        if (v.u.i == LLONG_MIN) _xdie("integer overflow");
        return _xint(v.u.i < 0 ? -v.u.i : v.u.i);
    }
    if (v.tag == XV_FLOAT) return _xfloat(fabs(v.u.f));
    _xdie("numeric operand expected");
    return _xunit();
}

static int _xapply_pred(const char *pred, int cmp) {
    if (!strcmp(pred, "eq")) return cmp == 0;
    if (!strcmp(pred, "ne")) return cmp != 0;
    if (!strcmp(pred, "lt")) return cmp < 0;
    if (!strcmp(pred, "le")) return cmp <= 0;
    if (!strcmp(pred, "gt")) return cmp > 0;
    if (!strcmp(pred, "ge")) return cmp >= 0;
    _xdie("unsupported comparison predicate");
    return 0;
}
static int _xcmp(const char *pred, XValue a, XValue b) {
    if (a.tag != b.tag) _xdie("comparison operands must match");
    switch (a.tag) {
    case XV_INT:
    case XV_CHAR: {
        int c = (a.u.i > b.u.i) - (a.u.i < b.u.i);
        return _xapply_pred(pred, c);
    }
    case XV_STR:
        return _xapply_pred(pred, strcmp(a.u.s, b.u.s));
    case XV_FLOAT: {
        double x = a.u.f;
        double y = b.u.f;
        if (!strcmp(pred, "eq")) return x == y;
        if (!strcmp(pred, "ne")) return x != y;
        if (!strcmp(pred, "lt")) return x < y;
        if (!strcmp(pred, "le")) return x <= y;
        if (!strcmp(pred, "gt")) return x > y;
        if (!strcmp(pred, "ge")) return x >= y;
        _xdie("unsupported comparison predicate");
        return 0;
    }
    case XV_BOOL:
        if (!strcmp(pred, "eq")) return a.u.b == b.u.b;
        if (!strcmp(pred, "ne")) return a.u.b != b.u.b;
        _xdie("ordering comparison on booleans");
        return 0;
    default:
        _xdie("comparison operands must match");
        return 0;
    }
}

static XValue _xfield(XValue obj, const char *name) {
    if (obj.tag != XV_STRUCT) _xdie("field of non-struct");
    XStruct *o = obj.u.st;
    for (int i = 0; i < o->n_fields; i++) {
        if (!strcmp(o->field_names[i], name)) return o->fields[i];
    }
    _xdie("unknown field");
    return _xunit();
}
static void _xset_field(XValue obj, const char *name, XValue val) {
    if (obj.tag != XV_STRUCT) _xdie("set_field of non-struct");
    XStruct *o = obj.u.st;
    for (int i = 0; i < o->n_fields; i++) {
        if (!strcmp(o->field_names[i], name)) {
            o->fields[i] = val;
            return;
        }
    }
    _xdie("unknown field");
}

static long long _xlist_len(XValue v) {
    if (v.tag == XV_LIST) return v.u.l->len;
    if (v.tag == XV_MAP) return v.u.m->len;
    return 0;
}
static long long _xmap_len(XValue v) {
    if (v.tag == XV_MAP) return v.u.m->len;
    return 0;
}
static XValue _xlist_get(XValue l, XValue i) {
    if (l.tag == XV_LIST && i.tag == XV_INT && i.u.i >= 0) {
        return i.u.i < l.u.l->len ? l.u.l->items[i.u.i] : _xint(0);
    }
    return _xint(0);
}
static void _xlist_grow(XList *l) {
    if (l->len == l->cap) {
        long long ncap = l->cap ? l->cap * 2 : 8;
        XValue *ni = _xnew(sizeof(XValue) * (size_t)ncap);
        if (l->items) {
            memcpy(ni, l->items, sizeof(XValue) * (size_t)l->len);
            free(l->items);
        }
        l->items = ni;
        l->cap = ncap;
    }
}
static void _xlist_push(XValue l, XValue item) {
    if (l.tag != XV_LIST) return;
    _xlist_grow(l.u.l);
    l.u.l->items[l.u.l->len++] = item;
}
static void _xpush_int(XValue l, XValue v) {
    if (l.tag != XV_LIST) return;
    _xlist_grow(l.u.l);
    l.u.l->items[l.u.l->len++] = _xint(_xas_int(v));
}
static void _xpush_double(XValue l, XValue v) {
    if (l.tag != XV_LIST) return;
    _xlist_grow(l.u.l);
    l.u.l->items[l.u.l->len++] = _xfloat(_xas_float(v));
}
static void _xpush_str(XValue l, XValue v) {
    if (l.tag != XV_LIST) return;
    _xlist_grow(l.u.l);
    l.u.l->items[l.u.l->len++] = v.tag == XV_STR ? _xstr(v.u.s) : _xstr("");
}
static void _xmap_put(XValue m, XValue k, XValue v) {
    if (m.tag != XV_MAP) return;
    XMap *mp = m.u.m;
    for (long long i = 0; i < mp->len; i++) {
        if (_xveq(mp->keys[i], k)) {
            mp->vals[i] = v;
            return;
        }
    }
    if (mp->len == mp->cap) {
        long long ncap = mp->cap ? mp->cap * 2 : 8;
        XValue *nk = _xnew(sizeof(XValue) * (size_t)ncap);
        XValue *nv = _xnew(sizeof(XValue) * (size_t)ncap);
        if (mp->keys) {
            memcpy(nk, mp->keys, sizeof(XValue) * (size_t)mp->len);
            memcpy(nv, mp->vals, sizeof(XValue) * (size_t)mp->len);
            free(mp->keys);
            free(mp->vals);
        }
        mp->keys = nk;
        mp->vals = nv;
        mp->cap = ncap;
    }
    mp->keys[mp->len] = k;
    mp->vals[mp->len] = v;
    mp->len++;
}
static XValue _xmap_get(XValue m, XValue k) {
    if (m.tag != XV_MAP) return _xunit();
    XMap *mp = m.u.m;
    for (long long i = 0; i < mp->len; i++) {
        if (_xveq(mp->keys[i], k)) return mp->vals[i];
    }
    return _xunit();
}
static XValue _xidx(XValue c, XValue i) {
    if (c.tag == XV_LIST && i.tag == XV_INT && i.u.i >= 0) {
        return i.u.i < c.u.l->len ? c.u.l->items[i.u.i] : _xint(0);
    }
    if (c.tag == XV_STR && i.tag == XV_INT) {
        if (i.u.i < 0) return _xstr("");
        const char *p = c.u.s;
        long long cp;
        for (long long k = 0; k < i.u.i; k++) {
            if (!*p) return _xstr("");
            p += _xu8_decode(p, &cp);
        }
        if (!*p) return _xstr("");
        _xu8_decode(p, &cp);
        return _xchar(cp);
    }
    if (c.tag == XV_MAP) return _xmap_get(c, i);
    return _xint(0);
}

static long long _xindex_of(XValue v) {
    if (v.tag == XV_INT) return v.u.i;
    if (v.tag == XV_FLOAT) return _xf2i(v.u.f);
    _xdie("integer indices expected");
    return 0;
}
static XValue _xsubstr(XValue s, XValue a, XValue b) {
    const char *text = s.tag == XV_STR ? s.u.s : "";
    long long start = _xindex_of(a);
    long long end = _xindex_of(b);
    long long n = _xu8_len(text);
    if (start < 0 || end < 0 || start > end || start > n || end > n) return _xstr("");
    const char *p = text;
    long long cp;
    for (long long k = 0; k < start; k++) p += _xu8_decode(p, &cp);
    const char *bs = p;
    for (long long k = start; k < end; k++) p += _xu8_decode(p, &cp);
    size_t m = (size_t)(p - bs);
    char *out = _xnew(m + 1);
    memcpy(out, bs, m);
    out[m] = '\0';
    XValue r; r.tag = XV_STR; r.u.s = out; return r;
}
static XValue _xchar_of(XValue v) { return _xchar(_xas_int(v)); }
static XValue _xconcat(XValue a, XValue b) {
    XStrBuf sb;
    _sb_init(&sb);
    _xdisplay(&sb, a);
    _xdisplay(&sb, b);
    XValue r; r.tag = XV_STR; r.u.s = sb.buf; return r;
}
static long long _xstrlen(XValue v) { return _xu8_len(_xas_str(v)); }

"##;

/// A parsed `x.core.struct` declaration: field names/types in layout
/// order plus enum variant names (tag order, empty for class/record).
struct StructDecl {
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// Module-level emission scope: defined function names (call checking)
/// plus aggregate declarations (`x.rc.alloc` object construction).
struct EmitScope {
    defined: HashSet<String>,
    decls: HashMap<String, StructDecl>,
}

/// Emits a whole XIR module as executable C source text.
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, the generated `main` invokes it and
/// propagates an integer result to the process exit code; without one an
/// empty `main` keeps the file compilable (nothing executes, exit 0).
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    // Names with bodies: calls to anything else (externs) must be either
    // special-cased below or rejected here — never emitted as calls to
    // functions that do not exist.
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();
    let mut out = String::from("/* generated from XIR by x-codegen-c */\n");
    out.push_str(PRELUDE);
    // Module-level mutable globals (`x.core.global` at module scope):
    // one static cell per global, initialized from the literal `init`
    // attribute (or unit when absent) by `_xinit_globals`, called from
    // `main` before `_xfn_main` runs.
    let mut global_inits: Vec<(String, String)> = Vec::new();
    for op in &module.ops {
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let name = context.resolve(op.name.op).unwrap_or("");
        if dialect != DIALECT_CORE || name != "global" {
            continue;
        }
        let Some(global) = attr_symbol(context, op, "name") else {
            continue;
        };
        let init = match attr_value(context, op, "init") {
            Some(AttrValue::Integer(number)) => format!("_xint({number})"),
            Some(AttrValue::Bool(flag)) => format!("_xbool({})", if *flag { 1 } else { 0 }),
            Some(AttrValue::Float(number)) => format!("_xfloat({})", float_literal(*number)),
            Some(AttrValue::String(text)) => {
                format!("_xstr({})", c_string_literal(text))
            }
            Some(AttrValue::Unit) | None => "_xunit()".to_string(),
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        global_inits.push((global_var(global), init));
    }
    global_inits.sort();
    global_inits.dedup();
    let has_globals = !global_inits.is_empty();
    if has_globals {
        for (var, _) in &global_inits {
            out.push_str(&format!("static XValue {var};\n"));
        }
        out.push_str("static void _xinit_globals(void) {\n");
        for (var, init) in &global_inits {
            out.push_str(&format!("    {var} = {init};\n"));
        }
        out.push_str("}\n\n");
    }
    // Aggregate declarations (`x.core.struct`) for `x.rc.alloc`.
    let mut decls: HashMap<String, StructDecl> = HashMap::new();
    for op in &module.ops {
        if op.regions.is_empty()
            && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
            && context.resolve(op.name.op) == Some("struct")
        {
            if let (Some(name), Some(decl)) =
                (attr_symbol(context, op, "name"), struct_decl(context, op))
            {
                decls.insert(name.to_string(), decl);
            }
        }
    }
    // Entry-block arity per defined function: prototypes need it, and the
    // closure dispatch helper below calls with a static arity.
    let mut arities: HashMap<String, usize> = HashMap::new();
    for op in &module.ops {
        if let (Some(name), Some(region)) = (attr_symbol(context, op, "sym"), op.regions.first()) {
            if let Some(entry) = region.blocks.first() {
                arities.insert(name.to_string(), entry.args.len());
            }
        }
    }
    // Prototypes: C requires a declaration before every call, and bodies
    // are emitted in module order (forward references are the norm).
    let mut prototyped: HashSet<String> = HashSet::new();
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        if op.regions.first().is_none() || !prototyped.insert(name.to_string()) {
            continue;
        }
        let arity = arities.get(name).copied().unwrap_or(0);
        let params: Vec<String> = (0..arity).map(|i| format!("XValue _a{i}")).collect();
        let params = if params.is_empty() {
            "void".to_string()
        } else {
            params.join(", ")
        };
        out.push_str(&format!("XValue {}({params});\n", fn_name(name)));
    }
    out.push('\n');
    // 闭包分发助手：每个 `__Closure…` 声明对应一个同名提升函数，捕获
    // 字段（`__fn_id` 头字之后的字段）依次传入。声明序不确定 → 按名排序保确定性。
    let mut closure_names: Vec<&String> = decls
        .keys()
        .filter(|name| name.starts_with("__Closure"))
        .collect();
    closure_names.sort();
    if !closure_names.is_empty() {
        let mut helper = String::from(
            "XValue _xcall(XValue c, XValue *args, long long nargs) {\n    if (c.tag != XV_STRUCT) _xdie(\"bad closure\");\n    XStruct *o = c.u.st;\n    long long ncap = o->n_fields > 0 ? o->n_fields - 1 : 0;\n    long long total = 1 + ncap + nargs;\n    XValue *full = _xnew(sizeof(XValue) * (size_t)total);\n    full[0] = c;\n    for (long long i = 1; i < o->n_fields; i++) full[i] = o->fields[i];\n    for (long long j = 0; j < nargs; j++) full[1 + ncap + j] = args[j];\n    const char *tn = o->type_name;\n",
        );
        for name in &closure_names {
            let Some(&arity) = arities.get(name.as_str()) else {
                continue;
            };
            let call_args: Vec<String> = (0..arity).map(|i| format!("full[{i}]")).collect();
            helper.push_str(&format!(
                "    if (!strcmp(tn, {})) return {}({});\n",
                c_string_literal(name),
                fn_name(name),
                call_args.join(", ")
            ));
        }
        helper.push_str("    _xdie(\"bad closure\");\n    return _xunit();\n}\n\n");
        out.push_str(&helper);
    }
    let scope = EmitScope { defined, decls };
    let has_main = scope.defined.contains("main");
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let Some(region) = op.regions.first() else {
            continue; // extern declaration; handled (or rejected) at calls
        };
        let emitted = match structure_region(context, region) {
            Ok(flow) => emit_function(context, &name, region.blocks.as_slice(), &flow, &scope),
            Err(error) => Err(EmitError::Structure(error)),
        };
        match emitted {
            Ok(text) => {
                out.push_str(&text);
                out.push('\n');
            }
            // Without an entry point nothing executes, so an unemittable
            // dead helper (e.g. the Option prelude in an empty program)
            // can be skipped; with `main` every failure stays a hard error.
            // A skipped helper still needs a stub: other emitted helpers
            // may reference it by name (C resolves names statically).
            Err(error) => {
                if has_main {
                    return Err(error);
                }
                let arity = region.blocks.first().map_or(0, |block| block.args.len());
                let params: Vec<String> = (0..arity).map(|i| format!("XValue _a{i}")).collect();
                let params = if params.is_empty() {
                    "void".to_string()
                } else {
                    params.join(", ")
                };
                out.push_str(&format!(
                    "XValue {}({params}) {{ _xdie(\"unsupported function `{name}`\"); }}\n\n",
                    fn_name(&name)
                ));
            }
        }
    }
    let init_call = if has_globals {
        "    _xinit_globals();\n"
    } else {
        ""
    };
    if has_main {
        out.push_str(&format!(
            "\nint main(void) {{\n{init_call}    XValue __exit = _xfn_main();\n    if (__exit.tag == XV_INT) return (int)__exit.u.i;\n    if (__exit.tag == XV_FLOAT) return (int)_xf2i(__exit.u.f);\n    return 0;\n}}\n"
        ));
    } else {
        out.push_str(&format!(
            "\nint main(void) {{\n{init_call}    return 0;\n}}\n"
        ));
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the C XIR emitter, so the driver
/// registry can select it like any other backend. Legalization is the
/// shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct CXirBackend;

impl x_codegen::Backend for CXirBackend {
    type Config = ();

    fn capabilities(&self) -> x_codegen::BackendCapabilities {
        x_codegen::BackendCapabilities {
            tier: x_codegen::Tier::Tier2,
            ..x_codegen::BackendCapabilities::default()
        }
    }

    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &x_abi::TargetSpec,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        x_xir::legalize_for_target(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_intrinsics(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_casts(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_cmps(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        Ok(())
    }

    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn std::io::Write,
    ) -> std::result::Result<x_codegen::EmitOutput, x_codegen::BackendError> {
        let mut context = context.clone();
        let text =
            emit_module(&mut context, module).map_err(|error| x_codegen::BackendError::Emit {
                message: error.to_string(),
            })?;
        out.write_all(text.as_bytes())
            .map_err(|error| x_codegen::BackendError::io(&error))?;
        Ok(x_codegen::EmitOutput {
            primary: Some(x_codegen::Artifact::source("main.c", &text)),
            ..x_codegen::EmitOutput::default()
        })
    }

    fn link(
        &self,
        _inputs: &[x_codegen::Artifact],
        _out: &std::path::Path,
        _options: &x_codegen::LinkOptions,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        Err(x_codegen::BackendError::Unsupported {
            feature: "linking (source backend; compile the output with zig cc)".to_string(),
        })
    }
}

fn attr_symbol<'c>(context: &'c Context, op: &Operation, key: &str) -> Option<&'c str> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Symbol(sym) = value {
                return context.resolve(*sym);
            }
        }
    }
    None
}

fn attr_value<'c>(context: &Context, op: &'c Operation, key: &str) -> Option<&'c AttrValue> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            return Some(value);
        }
    }
    None
}

/// Resolves a type-valued attribute by (uninterned) key name.
fn attr_type_id(context: &Context, op: &Operation, key: &str) -> Option<TypeId> {
    match attr_value(context, op, key) {
        Some(AttrValue::Type(type_id)) => Some(*type_id),
        _ => None,
    }
}

/// Resolves a string-array attribute by (uninterned) key name (empty
/// when absent).
fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    match attr_value(context, op, key) {
        Some(AttrValue::StringArray(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// The aggregate name behind a `*struct T` (or bare `struct T`) type id.
fn struct_type_name(context: &Context, type_id: TypeId) -> Option<String> {
    let ty = context.types.get(type_id)?;
    let ty = match ty {
        Type::Pointer(inner) => context.types.get(*inner)?,
        other => other,
    };
    match ty {
        Type::Struct { name, .. } => context.resolve(*name).map(ToString::to_string),
        _ => None,
    }
}

/// Parses one `x.core.struct` declaration op.
fn struct_decl(context: &Context, op: &Operation) -> Option<StructDecl> {
    let fields_id = attr_type_id(context, op, "fields")?;
    let Type::Tuple(field_ids) = context.types.get(fields_id)?.clone() else {
        return None;
    };
    let field_types: Vec<Type> = field_ids
        .iter()
        .filter_map(|id| context.types.get(*id).cloned())
        .collect();
    Some(StructDecl {
        field_names: attr_string_array(context, op, "field_names"),
        field_types,
        variants: attr_string_array(context, op, "variants"),
    })
}

fn slot_name(slot: ValueId) -> String {
    format!("_s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("_v{}", value.raw())
}

/// C static for a module global referenced by name.
fn global_var(name: &str) -> String {
    let mut out = String::from("_g_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// C identifier for a user function: `_xfn_` prefix keeps names clear
/// of C keywords (`int`, `while`, …) and prelude helpers.
fn fn_name(name: &str) -> String {
    let mut out = String::from("_xfn_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Zero-value literal for an aggregate field type at `x.rc.alloc`,
/// recursing into nested aggregates like the executor's `zero_value`
/// (depth-bounded so recursive pointer fields terminate in unit).
fn zero_expr(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    ty: &Type,
    depth: u32,
) -> String {
    match ty {
        Type::Int(_) => "_xint(0)".to_string(),
        Type::Float(_) => "_xfloat(0.0)".to_string(),
        Type::Bool => "_xbool(0)".to_string(),
        Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => {
            "_xstr(\"\")".to_string()
        }
        Type::Pointer(inner) if depth < 4 => context.types.get(*inner).map_or_else(
            || "_xunit()".to_string(),
            |inner_ty| zero_expr(context, decls, inner_ty, depth + 1),
        ),
        Type::Struct { name, .. } if depth < 4 => {
            let name = context.resolve(*name).unwrap_or("");
            if decls.contains_key(name) {
                struct_literal(context, decls, name, depth + 1)
            } else {
                "_xunit()".to_string()
            }
        }
        _ => "_xunit()".to_string(),
    }
}

/// `_xstruct_lit(…)` construction for a declared aggregate with
/// zero-initialized fields (see [`zero_expr`]). Empty name/field lists
/// use a `{0}` placeholder initializer (a count of zero makes the
/// element unread).
fn struct_literal(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    type_name: &str,
    depth: u32,
) -> String {
    let Some(decl) = decls.get(type_name) else {
        return "_xunit()".to_string();
    };
    let variants: Vec<String> = decl.variants.iter().map(|v| c_string_literal(v)).collect();
    let field_names: Vec<String> = decl
        .field_names
        .iter()
        .map(|f| c_string_literal(f))
        .collect();
    let fields: Vec<String> = decl
        .field_types
        .iter()
        .map(|field_ty| zero_expr(context, decls, field_ty, depth))
        .collect();
    let names_init = if variants.is_empty() {
        "0".to_string()
    } else {
        variants.join(", ")
    };
    let fields_init = if field_names.is_empty() {
        "0".to_string()
    } else {
        field_names.join(", ")
    };
    let values_init = if fields.is_empty() {
        "0".to_string()
    } else {
        fields.join(", ")
    };
    format!(
        "_xstruct_lit({}, (const char *[]){{{names_init}}}, {}, (const char *[]){{{fields_init}}}, {}, (XValue []){{{values_init}}}, {})",
        c_string_literal(type_name),
        variants.len(),
        field_names.len(),
        fields.len()
    )
}

fn emit_function(
    context: &Context,
    name: &str,
    blocks: &[Block],
    flow: &StructuredFlow,
    scope: &EmitScope,
) -> Result<String> {
    // Block arguments read through their slot; every other SSA value keeps
    // its `_v<id>` variable. C `XValue` is a plain struct passed/returned
    // by value, so reads need no clone.
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
        }
    }
    // `x.core.global` results read through to the module static, so every
    // use (load, call operand, store target) sees the live value.
    let mut global_refs: HashMap<ValueId, String> = HashMap::new();
    for block in blocks {
        for op in &block.ops {
            let dialect = context.resolve(op.name.dialect).unwrap_or("");
            let op_name = context.resolve(op.name.op).unwrap_or("");
            if dialect == DIALECT_CORE && op_name == "global" {
                if let (Some(result), Some(global)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    global_refs.insert(*result, global_var(global));
                }
            }
        }
    }
    let expr = |value: ValueId| -> String {
        if let Some(global) = global_refs.get(&value) {
            return global.clone();
        }
        arg_slots
            .get(&value)
            .cloned()
            .unwrap_or_else(|| value_name(value))
    };

    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_a{index}"))
        .collect();
    let signature: Vec<String> = params.iter().map(|p| format!("XValue {p}")).collect();
    let signature = if signature.is_empty() {
        "void".to_string()
    } else {
        signature.join(", ")
    };

    let mut out = String::new();
    out.push_str(&format!("XValue {}({signature}) {{\n", fn_name(name)));

    // Initialize every slot, SSA result, and edge temp (`_xunit()` =
    // undefined) so cross-block uses stay defined regardless of path.
    let mut declared: Vec<String> = Vec::new();
    for slot in flow.states.iter().flat_map(|state| state.args.iter()) {
        declared.push(slot_name(*slot));
    }
    for block in blocks {
        for op in &block.ops {
            for result in &op.results {
                declared.push(value_name(*result));
            }
        }
    }
    for state in &flow.states {
        for index in 0..transition_edge_assignments(&state.transition) {
            declared.push(format!("_t{}_{}", state.block.raw(), index));
        }
        if matches!(state.transition, Transition::Switch { .. }) {
            declared.push(format!("_sw{}", state.block.raw()));
        }
    }
    declared.sort();
    declared.dedup();
    for var in &declared {
        out.push_str(&format!("    XValue {var} = _xunit();\n"));
    }
    for (index, slot) in flow.params.iter().enumerate() {
        out.push_str(&format!("    {} = {};\n", slot_name(*slot), params[index]));
    }

    out.push_str("    int _state = 0;\n    for (;;) {\n        switch (_state) {\n");
    for (index, state) in flow.states.iter().enumerate() {
        out.push_str(&format!("        case {index}: {{\n"));
        for op in &blocks[index].ops {
            emit_op(context, op, &expr, scope, &global_refs, &mut out)?;
        }
        emit_transition(state, &expr, &mut out);
        out.push_str("            break;\n        }\n");
    }
    out.push_str("        default: _xdie(\"bad state\");\n        }\n    }\n}\n");
    Ok(out)
}

/// Maximum edge-assignment count over a state's outgoing edges (the
/// `_t<block>_<i>` temp names are shared across all edges of a block).
fn transition_edge_assignments(transition: &Transition) -> usize {
    match transition {
        Transition::Goto(edge) => edge.assignments.len(),
        Transition::CondBranch {
            then_edge,
            else_edge,
            ..
        } => then_edge.assignments.len().max(else_edge.assignments.len()),
        Transition::Switch { cases, default, .. } => cases
            .iter()
            .map(|(_, edge)| edge.assignments.len())
            .chain(std::iter::once(default.assignments.len()))
            .max()
            .unwrap_or(0),
        Transition::Return { .. } | Transition::Unreachable => 0,
    }
}

fn emit_transition(state: &StructuredState, expr: &dyn Fn(ValueId) -> String, out: &mut String) {
    let assignments = |edge: &Edge, out: &mut String, indent: &str| {
        // Evaluate RHS into temps first (parallel phi semantics).
        let mut temps = Vec::with_capacity(edge.assignments.len());
        for (index, assignment) in edge.assignments.iter().enumerate() {
            let temp = format!("_t{}_{}", state.block.raw(), index);
            out.push_str(&format!("{indent}{temp} = {};\n", expr(assignment.value)));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("{indent}{} = {temp};\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out, "            ");
            out.push_str(&format!("            _state = {};\n", edge.target.index()));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!(
                "            if (_xas_bool({})) {{\n",
                expr(*condition)
            ));
            assignments(then_edge, out, "                ");
            out.push_str(&format!(
                "                _state = {};\n",
                then_edge.target.index()
            ));
            out.push_str("            } else {\n");
            assignments(else_edge, out, "                ");
            out.push_str(&format!(
                "                _state = {};\n",
                else_edge.target.index()
            ));
            out.push_str("            }\n");
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            let switch_var = format!("_sw{}", state.block.raw());
            out.push_str(&format!("            {switch_var} = {};\n", expr(*value)));
            for (position, (label, edge)) in cases.iter().enumerate() {
                let branch = if position == 0 { "if" } else { "} else if" };
                out.push_str(&format!(
                    "            {branch} (_xas_int({switch_var}) == {label}) {{\n"
                ));
                assignments(edge, out, "                ");
                out.push_str(&format!(
                    "                _state = {};\n",
                    edge.target.index()
                ));
            }
            if cases.is_empty() {
                out.push_str("            if (1) {\n");
            } else {
                out.push_str("            } else {\n");
            }
            assignments(default, out, "                ");
            out.push_str(&format!(
                "                _state = {};\n",
                default.target.index()
            ));
            out.push_str("            }\n");
        }
        Transition::Return { value } => match value {
            Some(value) => out.push_str(&format!("            return {};\n", expr(*value))),
            None => out.push_str("            return _xunit();\n"),
        },
        Transition::Unreachable => {
            out.push_str("            _xdie(\"unreachable\");\n");
        }
    }
}

fn operands(
    op: &Operation,
    expected: usize,
    expr: &dyn Fn(ValueId) -> String,
) -> Result<Vec<String>> {
    if op.operands.len() != expected {
        return Err(EmitError::OperandCount {
            op: "operation".to_string(),
            expected,
        });
    }
    Ok(op.operands.iter().map(|&value| expr(value)).collect())
}

fn emit_op(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    scope: &EmitScope,
    global_refs: &HashMap<ValueId, String>,
    out: &mut String,
) -> Result<()> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(());
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: C values copy by assignment (struct copy).
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            out.push_str(&format!(
                "            {} = {};\n",
                value_name(*result),
                expr(source)
            ));
        }
        return Ok(());
    }
    if dialect == "x.rc" && name == "alloc" {
        // Heap aggregates are shared `XStruct` objects tagged with the
        // declared type name (and variant names for enums), fields
        // zero-initialized in decl order.
        let result = op
            .results
            .first()
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing result)".to_string()))?;
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let type_name = struct_type_name(context, type_id).ok_or_else(|| {
            EmitError::UnsupportedOp("x.rc.alloc (not a struct type)".to_string())
        })?;
        if !scope.decls.contains_key(&type_name) {
            return Err(EmitError::UnsupportedOp(format!(
                "x.rc.alloc (undeclared struct `{type_name}`)"
            )));
        }
        out.push_str(&format!(
            "            {} = {};\n",
            value_name(*result),
            struct_literal(context, &scope.decls, &type_name, 0)
        ));
        return Ok(());
    }
    // Global references materialize nothing: `expr` reads them through
    // to the module static directly.
    if dialect == DIALECT_CORE && name == "global" {
        return Ok(());
    }
    // Legalized `x.target.<arch>.<intrinsic>` ops reuse the intrinsic arms.
    let is_target = dialect == DIALECT_TARGET;
    let name = if is_target {
        name.rsplit('.').next().unwrap_or(name)
    } else {
        name
    };
    if !is_target && dialect != DIALECT_CORE {
        return Err(EmitError::UnsupportedOp(format!("{dialect}.{name}")));
    }
    let target = op
        .results
        .first()
        .map(|result| format!("{} = ", value_name(*result)))
        .unwrap_or_default();
    let statement: String = match name {
        "const" => {
            let literal = match attr_value(context, op, "value") {
                Some(AttrValue::Integer(number)) => format!("_xint({number})"),
                Some(AttrValue::Bool(flag)) => format!("_xbool({})", if *flag { 1 } else { 0 }),
                Some(AttrValue::Float(number)) => {
                    format!("_xfloat({})", float_literal(*number))
                }
                Some(AttrValue::String(text)) => format!("_xstr({})", c_string_literal(text)),
                Some(AttrValue::Unit) => "_xunit()".to_string(),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            };
            format!("{target}{literal}")
        }
        "assign" => {
            let args = operands(op, 1, expr)?;
            format!("{target}{}", args[0])
        }
        "store" => {
            let args = operands(op, 2, expr)?;
            let Some(global) = op.operands.first().and_then(|value| global_refs.get(value)) else {
                return Err(EmitError::UnsupportedOp(
                    "x.core.store (non-global target)".to_string(),
                ));
            };
            format!("{global} = {}", args[1])
        }
        "set_field" => {
            let args = operands(op, 2, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            format!(
                "_xset_field({}, {}, {})",
                args[0],
                c_string_literal(field),
                args[1]
            )
        }
        "field" => {
            let args = operands(op, 1, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            format!("{target}_xfield({}, {})", args[0], c_string_literal(field))
        }
        "add" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xadd({}, {})", args[0], args[1])
        }
        "sub" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xsub({}, {})", args[0], args[1])
        }
        "mul" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xmul({}, {})", args[0], args[1])
        }
        "div" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xdiv({}, {})", args[0], args[1])
        }
        "rem" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xrem({}, {})", args[0], args[1])
        }
        "bitand" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xbitand({}, {})", args[0], args[1])
        }
        "bitor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xbitor({}, {})", args[0], args[1])
        }
        "xor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xxor({}, {})", args[0], args[1])
        }
        "shl" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshl({}, {})", args[0], args[1])
        }
        "shr" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshr({}, {})", args[0], args[1])
        }
        "and" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xand({}, {})", args[0], args[1])
        }
        "or" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xor({}, {})", args[0], args[1])
        }
        "cmp" => {
            let args = operands(op, 2, expr)?;
            let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
            match predicate {
                "eq" | "ne" | "lt" | "le" | "gt" | "ge" => format!(
                    "{target}_xbool(_xcmp({predicate:?}, {}, {}))",
                    args[0], args[1]
                ),
                other => {
                    return Err(EmitError::UnsupportedOp(format!("x.core.cmp {other}")));
                }
            }
        }
        "neg" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xneg({})", args[0])
        }
        "not" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xnot({})", args[0])
        }
        "bitnot" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xbitnot({})", args[0])
        }
        "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
            let count = if name == "pow" { 2 } else { 1 };
            let args = operands(op, count, expr)?;
            let call = match name {
                "fabs" => format!("_xfloat(fabs(_xas_float({})))", args[0]),
                "sqrt" => format!("_xfloat(sqrt(_xas_float({})))", args[0]),
                "floor" => format!("_xfloat(floor(_xas_float({})))", args[0]),
                "ceil" => format!("_xfloat(ceil(_xas_float({})))", args[0]),
                "pow" => format!(
                    "_xfloat(pow(_xas_float({}), _xas_float({})))",
                    args[0], args[1]
                ),
                _ => format!("_xabs({})", args[0]),
            };
            format!("{target}{call}")
        }
        "cast" | "trunc8" | "trunc16" | "trunc32" => {
            // `trunc*` is the selected form of cast (legalize::select_target_casts);
            // it keeps the `to` attribute, so this body applies as-is.
            if name != "cast" && !is_target {
                return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
            }
            let args = operands(op, 1, expr)?;
            let unsupported = |what: &str| EmitError::UnsupportedOp(format!("x.core.cast {what}"));
            match attr_value(context, op, "to") {
                Some(AttrValue::Type(type_id)) => match context.types.get(*type_id) {
                    Some(x_xir::Type::Int(8)) => {
                        format!(
                            "{target}_xint((long long)(signed char)_xas_int({}))",
                            args[0]
                        )
                    }
                    Some(x_xir::Type::Int(16)) => {
                        format!("{target}_xint((long long)(short)_xas_int({}))", args[0])
                    }
                    Some(x_xir::Type::Int(32)) => {
                        format!("{target}_xint((long long)(int)_xas_int({}))", args[0])
                    }
                    Some(x_xir::Type::Int(_)) => {
                        format!("{target}_xint(_xas_int({}))", args[0])
                    }
                    Some(x_xir::Type::Float(_)) => {
                        format!("{target}_xfloat(_xas_float({}))", args[0])
                    }
                    Some(x_xir::Type::Bool) => {
                        format!("{target}_xbool(_xas_bool({}))", args[0])
                    }
                    Some(x_xir::Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        format!("{target}_xstr(_xas_str({}))", args[0])
                    }
                    _ => return Err(unsupported("(unsupported target type)")),
                },
                _ => return Err(unsupported("(missing target type)")),
            }
        }
        "call" => emit_call(context, op, expr, &target, scope)?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    out.push_str(&format!("            {statement};\n"));
    Ok(())
}

fn emit_call(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    target: &str,
    scope: &EmitScope,
) -> Result<String> {
    let Some(callee) = attr_symbol(context, op, "callee") else {
        // 间接调用：首操作数是闭包对象（`__Closure…`），`_xcall` 按类型
        // 名分发到同名提升函数并传入捕获字段。
        let (callee_expr, rest) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let rest: Vec<String> = rest.iter().map(|&v| expr(v)).collect();
        let init = if rest.is_empty() {
            "0".to_string()
        } else {
            rest.join(", ")
        };
        return Ok(format!(
            "{target}_xcall({}, (XValue []){{{init}}}, {})",
            expr(*callee_expr),
            rest.len()
        ));
    };
    let callee = callee.to_string();
    let args: Vec<String> = op.operands.iter().map(|&value| expr(value)).collect();
    let joined = args.join(", ");
    let arg_or = |index: usize, fallback: &str| -> String {
        args.get(index)
            .cloned()
            .unwrap_or_else(|| fallback.to_string())
    };
    let unit = "_xunit()";
    Ok(match callee.as_str() {
        "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
        | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => format!("{target}{}", arg_or(0, unit)),
        "x_print" => format!("printf(\"%s\\n\", _xas_str({}))", arg_or(0, unit)),
        "puts" => format!("printf(\"%s\\n\", _xas_str({}))", arg_or(0, unit)),
        "x_str_concat" => format!("{target}_xconcat({}, {})", arg_or(0, unit), arg_or(1, unit)),
        "strlen" => format!("{target}_xint(_xstrlen({}))", arg_or(0, unit)),
        "sqrt" => format!("{target}_xfloat(sqrt(_xas_float({})))", arg_or(0, unit)),
        "floor" => format!("{target}_xfloat(floor(_xas_float({})))", arg_or(0, unit)),
        "ceil" => format!("{target}_xfloat(ceil(_xas_float({})))", arg_or(0, unit)),
        "fabs" => format!("{target}_xfloat(fabs(_xas_float({})))", arg_or(0, unit)),
        "pow" => {
            let a = arg_or(0, unit);
            let b = arg_or(1, unit);
            format!("{target}_xfloat(pow(_xas_float({a}), _xas_float({b})))")
        }
        "abs" => format!("{target}_xabs({})", arg_or(0, unit)),
        "x_substring" => {
            format!(
                "{target}_xsubstr({}, {}, {})",
                arg_or(0, unit),
                arg_or(1, unit),
                arg_or(2, unit)
            )
        }
        // Dynamic lists are shared heap arrays (identity model); the
        // `x_list_new_kind` element kind is a C-runtime storage hint.
        "x_list_new" | "x_list_new_kind" => {
            format!("{target}_xlist_new()")
        }
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            let list = arg_or(0, unit);
            let item = arg_or(1, unit);
            match callee.as_str() {
                "x_list_push_int" => format!("_xpush_int({list}, {item})"),
                "x_list_push_double" => format!("_xpush_double({list}, {item})"),
                "x_list_push_str" => format!("_xpush_str({list}, {item})"),
                _ => format!("_xlist_push({list}, {item})"),
            }
        }
        "x_list_len" => format!("{target}_xint(_xlist_len({}))", arg_or(0, unit)),
        "x_list_get" => {
            format!(
                "{target}_xlist_get({}, {})",
                arg_or(0, unit),
                arg_or(1, unit)
            )
        }
        "__index__" => {
            format!("{target}_xidx({}, {})", arg_or(0, unit), arg_or(1, unit))
        }
        "x_map_new" => format!("{target}_xmap_new()"),
        "x_map_put" => {
            format!(
                "_xmap_put({}, {}, {})",
                arg_or(0, unit),
                arg_or(1, unit),
                arg_or(2, unit)
            )
        }
        "x_map_get" => {
            format!(
                "{target}_xmap_get({}, {})",
                arg_or(0, unit),
                arg_or(1, unit)
            )
        }
        "x_map_len" => format!("{target}_xint(_xmap_len({}))", arg_or(0, unit)),
        "x_as_int" => format!("{target}_xint(_xas_int({}))", arg_or(0, unit)),
        "x_as_float" | "x_as_double" => {
            format!("{target}_xfloat(_xas_float({}))", arg_or(0, unit))
        }
        "x_as_bool" => format!("{target}_xbool(_xas_bool({}))", arg_or(0, unit)),
        "x_as_str" | "x_to_str" => {
            format!("{target}_xstr(_xas_str({}))", arg_or(0, unit))
        }
        "x_from_char" => format!("{target}_xchar_of({})", arg_or(0, unit)),
        _ if scope.defined.contains(callee.as_str()) => {
            format!("{target}{}({joined})", fn_name(&callee))
        }
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

/// C string literal for `text` (double-quoted; control characters
/// escaped as three-digit octal, everything else — including
/// non-ASCII — passed through as UTF-8 bytes).
fn c_string_literal(text: &str) -> String {
    let mut out = String::from("\"");
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\{:03o}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "NAN".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "INFINITY".to_string()
        } else {
            "-INFINITY".to_string()
        }
    } else {
        format!("{number:?}")
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };
    use x_xir::lower_ssa_function;

    use super::*;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
        }
    }

    fn diamond_ssa() -> SsaFunction {
        SsaFunction {
            name: "pick".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 2,
                        op: MirBinOp::Eq,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Value(1),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(2),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 3,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(10)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(20)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 3,
                    predecessors: vec![1, 2],
                    phis: vec![SsaPhi {
                        dest: 5,
                        local: 0,
                        ty: MirType::Int(64),
                        incoming: vec![(1, 3), (2, 4)],
                    }],
                    instructions: Vec::new(),
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(5)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        }
    }

    fn run_with_zig_cc(source: &str, tag: &str) -> Option<std::process::Output> {
        std::process::Command::new("zig")
            .arg("version")
            .output()
            .ok()?;
        let stem = format!("x-xir-c-test-{}-{tag}", std::process::id());
        let src_path = std::env::temp_dir().join(format!("{stem}.c"));
        let exe_name = if cfg!(windows) {
            format!("{stem}.exe")
        } else {
            stem.clone()
        };
        let exe_path = std::env::temp_dir().join(exe_name);
        std::fs::write(&src_path, source).ok()?;
        let compiled = std::process::Command::new("zig")
            .arg("cc")
            .arg(&src_path)
            .arg("-o")
            .arg(&exe_path)
            .arg("-lm")
            .output()
            .ok();
        let _ = std::fs::remove_file(&src_path);
        let compiled = compiled?;
        assert!(
            compiled.status.success(),
            "zig cc failed: {}",
            String::from_utf8_lossy(&compiled.stderr)
        );
        let output = std::process::Command::new(&exe_path).output().ok();
        let _ = std::fs::remove_file(&exe_path);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_zig_cc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "int main(void) {\n    return 0;\n}",
            "int main(void) { printf(\"%lld\\n\", _xas_int(_xfn_pick(_xint(3), _xint(3)))); printf(\"%lld\\n\", _xas_int(_xfn_pick(_xint(3), _xint(4)))); return 0; }",
        );

        let Some(output) = run_with_zig_cc(&script, "diamond") else {
            eprintln!("zig unavailable; emitted script checked textually only");
            assert!(script.contains("XValue _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    fn narrow_ssa() -> SsaFunction {
        let mut dest_value = int_value(0, SsaValueKind::Instruction);
        dest_value.ty = MirType::Int(8);
        SsaFunction {
            name: "narrow".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(8),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Cast {
                    dest: 1,
                    value: SsaOperand::Value(0),
                    ty: MirType::Int(8),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Parameter(0)), dest_value],
        }
    }

    #[test]
    fn selected_trunc_cast_runs_under_zig_cc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &narrow_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_casts(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cast selection verifies");
        let mut script = emit_module(&mut context, &module).expect("emits");
        script = script.replace(
            "int main(void) {\n    return 0;\n}",
            "int main(void) { printf(\"%lld\\n\", _xas_int(_xfn_narrow(_xint(300)))); return 0; }",
        );

        let Some(output) = run_with_zig_cc(&script, "trunc") else {
            eprintln!("zig unavailable; emitted script checked textually only");
            assert!(script.contains("XValue _xfn_narrow("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "44\n"
        );
    }

    #[test]
    fn selected_cmp_runs_under_zig_cc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_cmps(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cmp selection verifies");
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "int main(void) {\n    return 0;\n}",
            "int main(void) { printf(\"%lld\\n\", _xas_int(_xfn_pick(_xint(3), _xint(3)))); printf(\"%lld\\n\", _xas_int(_xfn_pick(_xint(3), _xint(4)))); return 0; }",
        );

        let Some(output) = run_with_zig_cc(&script, "cmp") else {
            eprintln!("zig unavailable; emitted script checked textually only");
            assert!(script.contains("XValue _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::BackendRegistry;

        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);

        let mut registry = BackendRegistry::new();
        registry.register("c", CXirBackend);
        let backend = registry.get_mut("c").expect("registered backend");
        backend
            .legalize(
                &mut context,
                &mut module,
                &x_abi::TargetSpec::x86_64_linux(),
            )
            .expect("legalizes");
        let mut out: Vec<u8> = Vec::new();
        let output = backend.emit(&context, &module, &mut out).expect("emits");
        assert!(
            String::from_utf8_lossy(&out).contains("XValue _xfn_pick("),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.c");
    }
}

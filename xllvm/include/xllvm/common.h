#ifndef XLLVM_COMMON_H
#define XLLVM_COMMON_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---------- small utilities ---------- */

static inline char *xstrdup(const char *s) {
    size_t n = strlen(s) + 1;
    char *p = (char *)malloc(n);
    if (p) memcpy(p, s, n);
    return p;
}

static inline char *xstrndup(const char *s, size_t n) {
    char *p = (char *)malloc(n + 1);
    if (p) { memcpy(p, s, n); p[n] = '\0'; }
    return p;
}

/* Growable string buffer used by every printer in the pipeline. */
typedef struct {
    char *buf;
    size_t len;
    size_t cap;
} StrBuf;

static inline void sb_init(StrBuf *sb) {
    sb->cap = 256; sb->len = 0;
    sb->buf = (char *)malloc(sb->cap);
    if (sb->buf) sb->buf[0] = '\0';
}

static inline void sb_free(StrBuf *sb) { free(sb->buf); sb->buf = NULL; sb->len = sb->cap = 0; }

static inline void sb_ensure(StrBuf *sb, size_t extra) {
    if (sb->len + extra + 1 > sb->cap) {
        while (sb->len + extra + 1 > sb->cap) sb->cap *= 2;
        sb->buf = (char *)realloc(sb->buf, sb->cap);
    }
}

static inline void sb_puts(StrBuf *sb, const char *s) {
    size_t n = strlen(s);
    sb_ensure(sb, n);
    memcpy(sb->buf + sb->len, s, n + 1);
    sb->len += n;
}

static inline void sb_putc(StrBuf *sb, char c) {
    sb_ensure(sb, 1);
    sb->buf[sb->len++] = c;
    sb->buf[sb->len] = '\0';
}

/* ---------- X types ---------- */

typedef enum {
    TY_VOID,
    TY_INT,     /* i64 */
    TY_C_INT,   /* i32, C interoperability */
    TY_FLOAT,   /* f64 */
    TY_BOOL,    /* i1  */
    TY_STRING,  /* char* */
    TY_ARRAY,   /* dynamic array object (XArr*) */
    TY_FIXED,   /* fixed-size array [T; N], value type, represented as [N x T] */
    TY_CLASS,   /* heap object pointer, class name in class_name */
    TY_PTR,     /* *() raw pointer */
    TY_FN,      /* function type (params/ret), represented as a pointer */
    TY_NULL,    /* untyped null literal */
    TY_ERROR,
} TypeKind;

typedef struct Type Type;
struct Type {
    TypeKind kind;
    Type *elem;               /* TY_ARRAY / TY_FIXED / TY_PTR (optional pointee) */
    long long count;          /* TY_FIXED */
    int bits;                 /* integer / float width; 0 = the natural width
                                 of TY_INT (i64) or TY_FLOAT (f64), and
                                 TY_C_INT (i32) */
    bool is_signed;           /* TY_INT: true for signed, false for unsigned */
    char class_name[64];      /* TY_CLASS */
    Type **params;            /* TY_FN */
    size_t param_count;
    Type *ret;                /* TY_FN */
};

static inline Type *type_new(TypeKind kind) {
    Type *t = (Type *)calloc(1, sizeof(Type));
    t->kind = kind;
    t->is_signed = true;      /* signed is the default for integer types */
    return t;
}

static inline Type *type_array(Type *elem) {
    Type *t = type_new(TY_ARRAY);
    t->elem = elem;
    return t;
}

static inline Type *type_fixed(Type *elem, long long count) {
    Type *t = type_new(TY_FIXED);
    t->elem = elem;
    t->count = count;
    return t;
}

static inline Type *type_class(const char *name) {
    Type *t = type_new(TY_CLASS);
    snprintf(t->class_name, sizeof(t->class_name), "%s", name);
    return t;
}

static inline Type *type_ptr(void) { return type_new(TY_PTR); }
static inline Type *ty_void(void)   { return type_new(TY_VOID); }
static inline Type *ty_int(void)    { return type_new(TY_INT); }
static inline Type *ty_float(void)  { return type_new(TY_FLOAT); }
static inline Type *ty_bool(void)   { return type_new(TY_BOOL); }
static inline Type *ty_string(void) { return type_new(TY_STRING); }
static inline Type *ty_null(void)   { return type_new(TY_NULL); }

/* Width-carrying integer / float constructors used by the C23-covering
 * surface: `signed 16-bit integer`, `unsigned 8-bit integer`, `32-bit float`.
 * A bits value of 0 means the type's natural width. */
static inline Type *ty_int_bits(int bits, bool is_signed) {
    Type *t = type_new(TY_INT);
    t->bits = bits;
    t->is_signed = is_signed;
    return t;
}

static inline Type *ty_float_bits(int bits) {
    Type *t = type_new(TY_FLOAT);
    t->bits = bits;
    return t;
}

/* Effective LLVM width of an integer type. */
static inline int ty_int_width(Type *t) {
    if (!t) return 64;
    if (t->kind == TY_C_INT) return t->bits ? t->bits : 32;
    if (t->bits) return t->bits;
    return 64;
}

/* Effective LLVM width of a float type. */
static inline int ty_float_width(Type *t) {
    if (!t) return 64;
    return t->bits ? t->bits : 64;
}

/* A type whose representation at runtime is exactly i64 / f64. */
static inline bool ty_is_word(Type *t) {
    return t && t->kind == TY_INT && t->bits == 0;
}

static inline bool ty_is_double(Type *t) {
    return t && t->kind == TY_FLOAT && t->bits == 0;
}

static inline bool type_is_pointer(TypeKind k) {
    return k == TY_STRING || k == TY_ARRAY || k == TY_CLASS || k == TY_PTR ||
           k == TY_FN || k == TY_NULL;
}

static inline bool type_equal(Type *a, Type *b) {
    if (!a || !b) return a == b;
    if (a->kind != b->kind) return false;
    switch (a->kind) {
    case TY_INT: return ty_int_width(a) == ty_int_width(b) && a->is_signed == b->is_signed;
    case TY_C_INT: return ty_int_width(a) == ty_int_width(b);
    case TY_FLOAT: return ty_float_width(a) == ty_float_width(b);
    case TY_ARRAY: return type_equal(a->elem, b->elem);
    case TY_FIXED: return a->count == b->count && type_equal(a->elem, b->elem);
    case TY_PTR: return a->elem == NULL || b->elem == NULL || type_equal(a->elem, b->elem);
    case TY_CLASS: return strcmp(a->class_name, b->class_name) == 0;
    case TY_FN: {
        if (a->param_count != b->param_count) return false;
        for (size_t i = 0; i < a->param_count; i++)
            if (!type_equal(a->params[i], b->params[i])) return false;
        return type_equal(a->ret, b->ret);
    }
    default: return true;
    }
}

/* a is assignable to expected (null -> pointer, int -> float widening,
 * null-element arrays from array_filled_ptr, function/pointer interchange).
 * Integer widths are assignable to one another (the frontend truncates /
 * sign-extends at the store), but signedness is not silently changed between
 * two same-width types. */
static inline bool type_assignable(Type *expected, Type *actual) {
    if (!expected || !actual) return false;
    if (actual->kind == TY_NULL && type_is_pointer(expected->kind)) return true;
    if (expected->kind == TY_FLOAT && actual->kind == TY_INT) return true;
    if (expected->kind == TY_FLOAT && actual->kind == TY_FLOAT) return true;
    if (expected->kind == TY_INT && actual->kind == TY_INT)
        return true; /* integral conversions are explicit-free, as in C */
    if (expected->kind == TY_INT && actual->kind == TY_C_INT) return true;
    if (expected->kind == TY_C_INT && actual->kind == TY_INT) return true;
    if (expected->kind == TY_ARRAY && actual->kind == TY_ARRAY &&
        actual->elem && actual->elem->kind == TY_NULL)
        return true;
    if (expected->kind == TY_PTR && actual->kind == TY_FN) return true;
    if (expected->kind == TY_FN && actual->kind == TY_PTR) return true;
    if (expected->kind == TY_PTR && actual->kind == TY_PTR) return true;
    if (expected->kind == TY_FIXED && actual->kind == TY_FIXED &&
        expected->count == actual->count && expected->elem->kind == actual->elem->kind)
        return true;
    return type_equal(expected, actual);
}

#endif /* XLLVM_COMMON_H */

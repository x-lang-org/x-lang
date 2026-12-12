/* xllvm MLIR generation: typed AST + sema -> MLIR op tree. C23.
 *
 * Control flow uses cf.br / cf.cond_br between labelled blocks and every
 * local lives in a slot, so no phi nodes are needed. Scalar and aggregate
 * values are ordinary SSA values; classes, strings, dynamic arrays and
 * function values are !llvm.ptr, fixed arrays are vector<NxT> (LLVM
 * [N x T]). Dynamic arrays follow the runtime ABI:
 *
 *   XArr { i64 len; i64 cap; i64 esize; ptr data }
 */

#include "xllvm/mlir.h"
#include <stdio.h>

/* ---------- type mapping ---------- */

static const char *mlir_ty(Type *t);
static const char *llvm_ty(Type *t);

/* LLVM type of an integer width. */
static const char *int_ty_str(int bits) {
    static char buf[8][16];
    static int slot;
    char *b = buf[slot++ & 7];
    snprintf(b, 16, "i%d", bits);
    return b;
}

/* LLVM type of a float width, in LLVM's textual spellings. */
static const char *float_ty_str(int bits) {
    switch (bits) {
    case 16: return "half";
    case 32: return "float";
    case 128: return "fp128";
    default: return "double";
    }
}

static const char *mlir_float_ty_str(int bits) {
    switch (bits) {
    case 16: return "f16";
    case 32: return "f32";
    case 128: return "f128";
    default: return "f64";
    }
}

static const char *fixed_mlir_ty(Type *t) {
    static char buf[8][64];
    static int slot;
    char *b = buf[slot++ & 7];
    const char *elem = mlir_ty(t->elem);
    snprintf(b, 64, "vector<%lldx%s>", t->count, elem);
    return b;
}

static const char *fixed_llvm_ty(Type *t) {
    static char buf[8][64];
    static int slot;
    char *b = buf[slot++ & 7];
    snprintf(b, 64, "[%lld x %s]", t->count, llvm_ty(t->elem));
    return b;
}

static const char *mlir_ty(Type *t) {
    if (!t) return "i64";
    switch (t->kind) {
    case TY_INT: return int_ty_str(ty_int_width(t));
    case TY_C_INT: return int_ty_str(ty_int_width(t));
    case TY_FLOAT: return mlir_float_ty_str(ty_float_width(t));
    case TY_BOOL: return "i1";
    case TY_VOID: return "()";
    case TY_FIXED: return fixed_mlir_ty(t);
    default: return "!llvm.ptr";
    }
}

static const char *llvm_ty(Type *t) {
    if (!t) return "i64";
    switch (t->kind) {
    case TY_INT: return int_ty_str(ty_int_width(t));
    case TY_C_INT: return int_ty_str(ty_int_width(t));
    case TY_FLOAT: return float_ty_str(ty_float_width(t));
    case TY_BOOL: return "i1";
    case TY_VOID: return "void";
    case TY_FIXED: return fixed_llvm_ty(t);
    default: return "ptr";
    }
}

static long long llvm_type_size(Type *t) {
    if (!t) return 8;
    switch (t->kind) {
    case TY_BOOL: return 1;
    case TY_INT: return ty_int_width(t) / 8;
    case TY_C_INT: return ty_int_width(t) / 8;
    case TY_FLOAT: return ty_float_width(t) / 8;
    case TY_FIXED: return t->count * llvm_type_size(t->elem);
    default: return 8;
    }
}

static long long llvm_type_align(Type *t) {
    if (!t) return 8;
    switch (t->kind) {
    case TY_BOOL: return 1;
    case TY_INT: case TY_C_INT: case TY_FLOAT: {
        long long s = llvm_type_size(t);
        return s < 1 ? 1 : s;
    }
    case TY_FIXED: return llvm_type_align(t->elem);
    default: return 8;
    }
}

static long long class_size(ClassDecl *cd) {
    long long off = 0, align = 1;
    for (size_t i = 0; i < cd->field_count; i++) {
        Type *ft = cd->fields[i].type;
        long long a = llvm_type_align(ft);
        off = (off + a - 1) / a * a;
        off += llvm_type_size(ft);
        if (a > align) align = a;
    }
    off = (off + align - 1) / align * align;
    if (off == 0) off = 8;
    return off;
}

/* ---------- op helpers ---------- */

MlirOp *xllvm_mlir_push(MlirFunc *fn, MlirOpKind kind) {
    MlirBlock *blk = &fn->body;
    if (blk->op_count == blk->op_cap) {
        blk->op_cap = blk->op_cap ? blk->op_cap * 2 : 32;
        blk->ops = (MlirOp *)realloc(blk->ops, blk->op_cap * sizeof(MlirOp));
    }
    MlirOp *op = &blk->ops[blk->op_count++];
    memset(op, 0, sizeof(*op));
    op->kind = kind;
    op->result = xstrdup("");
    op->ty = xstrdup("");
    op->llvm_ty = xstrdup("");
    op->op = xstrdup("");
    op->name = xstrdup("");
    return op;
}

char *xllvm_mlir_ssa(MlirFunc *fn) {
    char buf[32];
    snprintf(buf, sizeof(buf), "%%t%d", fn->ssa_counter++);
    return xstrdup(buf);
}

void xllvm_mlir_op_add_arg(MlirOp *op, const char *arg, const char *ty, const char *llvm_ty_) {
    op->args = (char **)realloc(op->args, (op->arg_count + 1) * sizeof(char *));
    op->arg_tys = (char **)realloc(op->arg_tys, (op->arg_count + 1) * sizeof(char *));
    op->arg_llvm_tys = (char **)realloc(op->arg_llvm_tys, (op->arg_count + 1) * sizeof(char *));
    op->args[op->arg_count] = xstrdup(arg);
    op->arg_tys[op->arg_count] = xstrdup(ty ? ty : "");
    op->arg_llvm_tys[op->arg_count] = xstrdup(llvm_ty_ ? llvm_ty_ : "");
    op->arg_count++;
}

static void op_set_result(MlirOp *op, const char *result) { free(op->result); op->result = xstrdup(result); }
static void op_set_ty(MlirOp *op, const char *ty, const char *lty) {
    free(op->ty); free(op->llvm_ty);
    op->ty = xstrdup(ty); op->llvm_ty = xstrdup(lty);
}
static void op_set_op(MlirOp *op, const char *v) { free(op->op); op->op = xstrdup(v); }
static void op_set_name(MlirOp *op, const char *v) { free(op->name); op->name = xstrdup(v); }

typedef struct {
    char *break_label;
    char *continue_label;
} LoopCtx;

typedef struct {
    Program *prog;
    SemaResult *sema;
    MlirBuilder *b;
    MlirFunc *fn;
    FnLocals *locals;
    char **slot_ptrs;      /* per slot: alloca SSA name */
    LoopCtx loops[64];
    int loop_depth;
    Type *ret_type;
    bool terminated;
} Gen;

static char *emit_label(Gen *g, const char *label) {
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_LABEL);
    op_set_name(op, label);
    g->terminated = false;
    return xstrdup(label);
}

static void emit_br(Gen *g, const char *label) {
    if (g->terminated) return;
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_BR);
    op_set_name(op, label);
    g->terminated = true;
}

static void emit_cond_br(Gen *g, const char *cond, const char *then_l, const char *else_l) {
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_COND_BR);
    xllvm_mlir_op_add_arg(op, cond, "i1", "i1");
    op_set_name(op, then_l);
    op_set_op(op, else_l);
    g->terminated = true;
}

static char *emit_const_typed(Gen *g, Type *t, const char *literal) {
    char *r = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_CONST);
    op_set_result(op, r);
    op_set_ty(op, mlir_ty(t), llvm_ty(t));
    xllvm_mlir_op_add_arg(op, literal, mlir_ty(t), llvm_ty(t));
    return r;
}

static char *emit_int_const(Gen *g, long long v) {
    char buf[32]; snprintf(buf, sizeof(buf), "%lld", v);
    return emit_const_typed(g, ty_int(), buf);
}

static char *emit_float_const(Gen *g, double v) {
    char buf[64]; snprintf(buf, sizeof(buf), "%.17g", v);
    /* LLVM textual IR requires a decimal point in the mantissa, including
     * when an exponent is present (1.0e-3, not 1e-3). */
    char *dot = strchr(buf, '.');
    char *exp = strpbrk(buf, "eE");
    if (!dot) {
        if (exp) {
            char tail[64];
            snprintf(tail, sizeof(tail), "%s", exp);
            size_t pre = (size_t)(exp - buf);
            buf[pre] = '\0';
            char head[64];
            snprintf(head, sizeof(head), "%s", buf);
            snprintf(buf, sizeof(buf), "%s.0%s", head, tail);
        } else {
            strcat(buf, ".0");
        }
    }
    return emit_const_typed(g, ty_float(), buf);
}

static char *emit_null(Gen *g) { return emit_const_typed(g, ty_null(), "null"); }

static char *emit_zero_value(Gen *g, Type *t) {
    if (!t) return emit_int_const(g, 0);
    switch (t->kind) {
    case TY_FLOAT: return emit_float_const(g, 0.0);
    case TY_BOOL: return emit_const_typed(g, ty_bool(), "0");
    case TY_FIXED: return emit_const_typed(g, t, "zeroinitializer");
    case TY_STRING: case TY_ARRAY: case TY_CLASS: case TY_PTR: case TY_FN: case TY_NULL:
        return emit_null(g);
    default: return emit_int_const(g, 0);
    }
}

static char *emit_alloca(Gen *g, Type *t) {
    char *r = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_ALLOCA);
    op_set_result(op, r);
    op_set_ty(op, mlir_ty(t), llvm_ty(t));
    return r;
}

static void emit_store(Gen *g, const char *value, const char *ptr, Type *t) {
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_STORE);
    xllvm_mlir_op_add_arg(op, value, mlir_ty(t), llvm_ty(t));
    xllvm_mlir_op_add_arg(op, ptr, "!llvm.ptr", "ptr");
}

static char *emit_load(Gen *g, const char *ptr, Type *t) {
    char *r = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_LOAD);
    op_set_result(op, r);
    op_set_ty(op, mlir_ty(t), llvm_ty(t));
    xllvm_mlir_op_add_arg(op, ptr, "!llvm.ptr", "ptr");
    return r;
}

static void emit_zero_slot(Gen *g, const char *ptr, Type *t) {
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_ZERO);
    op_set_ty(op, mlir_ty(t), llvm_ty(t));
    xllvm_mlir_op_add_arg(op, ptr, "!llvm.ptr", "ptr");
}

static char *emit_binop(Gen *g, const char *bop, const char *l, const char *r, Type *t,
                        bool is_float) {
    char *res = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_BINOP);
    op_set_result(op, res);
    op_set_ty(op, mlir_ty(t), llvm_ty(t));
    op_set_op(op, bop);
    op->is_float = is_float;
    xllvm_mlir_op_add_arg(op, l, mlir_ty(t), llvm_ty(t));
    xllvm_mlir_op_add_arg(op, r, mlir_ty(t), llvm_ty(t));
    return res;
}

static char *emit_cmp(Gen *g, const char *pred, const char *l, const char *r,
                      Type *operand_ty, bool is_float, bool ptr_cmp) {
    char *res = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_CMP);
    op_set_result(op, res);
    op_set_ty(op, "i1", "i1");
    op_set_op(op, pred);
    op->is_float = is_float;
    op->is_ptr_cmp = ptr_cmp;
    xllvm_mlir_op_add_arg(op, l, ptr_cmp ? "!llvm.ptr" : mlir_ty(operand_ty),
                          ptr_cmp ? "ptr" : llvm_ty(operand_ty));
    xllvm_mlir_op_add_arg(op, r, ptr_cmp ? "!llvm.ptr" : mlir_ty(operand_ty),
                          ptr_cmp ? "ptr" : llvm_ty(operand_ty));
    return res;
}

static char *emit_cast_raw(Gen *g, const char *kind, const char *v,
                           const char *from_mt, const char *from_lt,
                           const char *to_mt, const char *to_lt) {
    if (strcmp(kind, "passthrough") == 0) return xstrdup(v);
    char *res = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_CAST);
    op_set_result(op, res);
    op_set_ty(op, to_mt, to_lt);
    op_set_op(op, kind);
    xllvm_mlir_op_add_arg(op, v, from_mt, from_lt);
    return res;
}

static char *emit_cast_op(Gen *g, const char *kind, const char *v, Type *from, Type *to) {
    if (strcmp(kind, "passthrough") == 0) return xstrdup(v);
    return emit_cast_raw(g, kind, v, mlir_ty(from), llvm_ty(from), mlir_ty(to), llvm_ty(to));
}

/* ---------- calls ---------- */

static char *emit_call_typed(Gen *g, const char *callee, Type *ret,
                             char **vals, Type **tys, size_t n, bool variadic) {
    char *r = NULL;
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_CALL);
    op_set_name(op, callee);
    op->is_variadic = variadic;
    op->fixed_arg_count = variadic ? (strcmp(callee, "snprintf") == 0 ? 3 : 1) : n;
    if (ret && ret->kind != TY_VOID) {
        r = xllvm_mlir_ssa(g->fn);
        op_set_result(op, r);
        op_set_ty(op, mlir_ty(ret), llvm_ty(ret));
    } else {
        op_set_ty(op, "()", "void");
    }
    for (size_t i = 0; i < n; i++)
        xllvm_mlir_op_add_arg(op, vals[i], mlir_ty(tys[i]), llvm_ty(tys[i]));
    return r;
}

static char *emit_call0(Gen *g, const char *callee, Type *ret) {
    return emit_call_typed(g, callee, ret, NULL, NULL, 0, false);
}

static char *emit_call1(Gen *g, const char *callee, Type *ret, const char *a, Type *at) {
    char *v[1] = { (char *)a };
    Type *t[1] = { at };
    return emit_call_typed(g, callee, ret, v, t, 1, false);
}

static char *emit_call2(Gen *g, const char *callee, Type *ret,
                        const char *a, Type *at, const char *b, Type *bt) {
    char *v[2] = { (char *)a, (char *)b };
    Type *t[2] = { at, bt };
    return emit_call_typed(g, callee, ret, v, t, 2, false);
}

static char *emit_call3(Gen *g, const char *callee, Type *ret,
                        const char *a, Type *at, const char *b, Type *bt,
                        const char *c, Type *ct) {
    char *v[3] = { (char *)a, (char *)b, (char *)c };
    Type *t[3] = { at, bt, ct };
    return emit_call_typed(g, callee, ret, v, t, 3, false);
}

/* ---------- forward ---------- */

static char *gen_expr(Gen *g, Expr *e);
static char *gen_enum_alloc(Gen *g, int tag, char *payload, Type *payload_ty);
static void gen_stmt(Gen *g, Stmt *st);
static void gen_block_stmts(Gen *g, Stmt *block);
static char *gen_lvalue_ptr(Gen *g, Expr *e);

/* ------------- numeric / pointer conversions ------------- */

static char *convert_to(Gen *g, char *value, Type *from, Type *to) {
    if (!from || !to || from->kind == to->kind) return value;
    if (to->kind == TY_FLOAT && from->kind == TY_INT) {
        char *r = emit_cast_op(g, "sitofp", value, from, to);
        free(value);
        return r;
    }
    if (to->kind == TY_INT && from->kind == TY_FLOAT) {
        char *r = emit_cast_op(g, "fptosi", value, from, to);
        free(value);
        return r;
    }
    return value;
}

/* ------------- lvalues ------------- */

static char *global_address(Gen *g, int gi) {
    char *r = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_GLOBAL_ADDR);
    op_set_result(op, r);
    op_set_ty(op, "!llvm.ptr", "ptr");
    op_set_name(op, g->b->globals[gi].name);
    return r;
}

static char *gen_lvalue_ptr(Gen *g, Expr *e) {
    switch (e->kind) {
    case EX_VAR:
        if (e->is_global) return global_address(g, e->slot);
        return xstrdup(g->slot_ptrs[e->slot]);
    case EX_INDEX: {
        Type *bt = e->a->type;
        char *idx = gen_expr(g, e->b);
        Type *it = e->b->type;
        if (it && it->kind == TY_FLOAT) {
            char *c = emit_cast_op(g, "fptosi", idx, it, ty_int());
            free(idx); idx = c;
        }
        if (bt && bt->kind == TY_FIXED) {
            char *base = gen_lvalue_ptr(g, e->a);
            char *r = xllvm_mlir_ssa(g->fn);
            MlirOp *op = xllvm_mlir_push(g->fn, MOP_FIXED_ADDR);
            op_set_result(op, r);
            op_set_ty(op, "!llvm.ptr", "ptr");
            op_set_name(op, fixed_llvm_ty(bt));
            op_set_op(op, fixed_llvm_ty(bt));
            xllvm_mlir_op_add_arg(op, base, "!llvm.ptr", "ptr");
            xllvm_mlir_op_add_arg(op, idx, "i64", "i64");
            free(base); free(idx);
            return r;
        }
        /* dynamic array: element address through the runtime data pointer */
        char *base = gen_expr(g, e->a);
        char *r = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_ARRAY_ADDR);
        op_set_result(op, r);
        op_set_ty(op, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, base, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, idx, "i64", "i64");
        free(base); free(idx);
        return r;
    }
    case EX_FIELD: {
        char *base = gen_expr(g, e->a);
        char *r = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_FIELD_ADDR);
        op_set_result(op, r);
        op_set_ty(op, "!llvm.ptr", "ptr");
        op_set_name(op, e->a->type && e->a->type->kind == TY_CLASS ? e->a->type->class_name : "");
        char buf[16]; snprintf(buf, sizeof(buf), "%d", e->field_index);
        op_set_op(op, buf);
        xllvm_mlir_op_add_arg(op, base, "!llvm.ptr", "ptr");
        free(base);
        return r;
    }
    default:
        return emit_int_const(g, 0); /* unreachable for valid programs */
    }
}

/* Fill a fixed-size array slot from a fixed array literal. */
static void fill_fixed_literal(Gen *g, Expr *lit, const char *slot, Type *ft) {
    Type *elem = ft->elem;
    emit_zero_slot(g, slot, ft);
    for (size_t i = 0; i < lit->elem_count; i++) {
        char *idx = emit_int_const(g, (long long)i);
        char *r = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_FIXED_ADDR);
        op_set_result(op, r);
        op_set_ty(op, "!llvm.ptr", "ptr");
        op_set_name(op, fixed_llvm_ty(ft));
        op_set_op(op, fixed_llvm_ty(ft));
        xllvm_mlir_op_add_arg(op, slot, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, idx, "i64", "i64");
        char *v = gen_expr(g, lit->elements[i]);
        v = convert_to(g, v, lit->elements[i]->type, elem);
        emit_store(g, v, r, elem);
        free(v); free(r); free(idx);
    }
}

/* ---------- builtins ---------- */

static const char *array_push_name(Type *elem) {
    if (!elem) return "x_array_push_i64";
    if (elem->kind == TY_FLOAT) return "x_array_push_f64";
    if (type_is_pointer(elem->kind)) return "x_array_push_ptr";
    return "x_array_push_i64";
}

static const char *array_filled_name(Type *elem, Type **elem_out) {
    if (!elem) { if (elem_out) *elem_out = ty_int(); return "x_array_filled_i64"; }
    if (elem->kind == TY_FLOAT) { if (elem_out) *elem_out = ty_float(); return "x_array_filled_f64"; }
    if (type_is_pointer(elem->kind)) { if (elem_out) *elem_out = ty_null(); return "x_array_filled_ptr"; }
    if (elem_out) *elem_out = ty_int();
    return "x_array_filled_i64";
}

static char *gen_print_call(Gen *g, Expr *e, bool newline) {
    if (e->arg_count == 0) {
        char *empty = emit_const_typed(g, ty_string(), "");
        emit_call1(g, newline ? "x_println_str" : "x_print_str", ty_void(), empty, ty_string());
        free(empty);
        return emit_int_const(g, 0);
    }
    Expr *arg = e->args[0];
    char *v = gen_expr(g, arg);
    Type *at = arg->type;
    const char *callee;
    Type *pt = at;
    if (at && at->kind == TY_FLOAT) { callee = newline ? "x_println_f64" : "x_print_f64"; }
    else if (at && at->kind == TY_BOOL) { callee = newline ? "x_println_bool" : "x_print_bool"; pt = ty_bool(); }
    else if (at && (at->kind == TY_STRING || at->kind == TY_NULL)) {
        callee = newline ? "x_println_str" : "x_print_str"; pt = ty_string();
    } else { callee = newline ? "x_println_i64" : "x_print_i64"; pt = ty_int(); }
    if (pt->kind != at->kind) v = convert_to(g, v, at, pt);
    emit_call1(g, callee, ty_void(), v, pt);
    free(v);
    return emit_int_const(g, 0);
}

static char *gen_printf_call(Gen *g, Expr *e) {
    bool to_buffer = strcmp(e->builtin, "snprintf") == 0;
    size_t n = e->arg_count;
    char **vals = (char **)calloc(n ? n : 1, sizeof(char *));
    Type **tys = (Type **)calloc(n ? n : 1, sizeof(Type *));
    for (size_t i = 0; i < n; i++) {
        vals[i] = gen_expr(g, e->args[i]);
        Expr *a = e->args[i];
        if (to_buffer && i == 0) tys[i] = type_ptr();
        else if (to_buffer && i == 1) tys[i] = ty_int();
        else if (i == (to_buffer ? 2 : 0)) tys[i] = ty_string();
        else if (a->type && a->type->kind == TY_C_INT) tys[i] = a->type;
        else if (a->type && a->type->kind == TY_FLOAT) tys[i] = ty_float();
        else if (a->type && (a->type->kind == TY_STRING || a->type->kind == TY_NULL)) tys[i] = ty_string();
        else tys[i] = ty_int();
        vals[i] = convert_to(g, vals[i], a->type, tys[i]);
    }
    Type *c_result = type_new(TY_C_INT);
    char *raw = emit_call_typed(g, e->builtin, c_result, vals, tys, n, true);
    char *r = emit_cast_op(g, "extsi", raw, c_result, ty_int());
    free(raw);
    free(c_result);
    for (size_t i = 0; i < n; i++) free(vals[i]);
    free(vals); free(tys);
    return r;
}

static char *gen_list_unchecked(Gen *g, Expr *e) {
    const char *n = e->builtin;
    if (strcmp(n, "x_list_get_int_unchecked") == 0 ||
        strcmp(n, "x_list_get_double_unchecked") == 0) {
        char *a = gen_expr(g, e->args[0]);
        char *i = gen_expr(g, e->args[1]);
        i = convert_to(g, i, e->args[1]->type, ty_int());
        bool dbl = strcmp(n, "x_list_get_double_unchecked") == 0;
        char *r = emit_call2(g, n, dbl ? ty_float() : ty_int(), a, type_array(ty_int()), i, ty_int());
        free(a); free(i);
        return r;
    }
    bool dbl = strcmp(n, "x_list_set_double_unchecked") == 0;
    char *a = gen_expr(g, e->args[0]);
    char *i = gen_expr(g, e->args[1]);
    char *v = gen_expr(g, e->args[2]);
    i = convert_to(g, i, e->args[1]->type, ty_int());
    v = convert_to(g, v, e->args[2]->type, dbl ? ty_float() : ty_int());
    emit_call3(g, n, ty_void(), a, type_array(dbl ? ty_float() : ty_int()), i, ty_int(),
               v, dbl ? ty_float() : ty_int());
    free(a); free(i); free(v);
    return emit_int_const(g, 0);
}

static char *gen_builtin(Gen *g, Expr *e) {
    const char *n = e->builtin;
    if (strcmp(n, "address_of") == 0) return gen_lvalue_ptr(g, e->args[0]);
    if (strcmp(n, "atomic_load_i32") == 0) {
        char *pointer = gen_expr(g, e->args[0]);
        char *result = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_ATOMIC_LOAD);
        op_set_result(op, result);
        op_set_ty(op, "i32", "i32");
        xllvm_mlir_op_add_arg(op, pointer, "!llvm.ptr", "ptr");
        free(pointer);
        return result;
    }
    if (strcmp(n, "atomic_fetch_add_i32") == 0) {
        char *pointer = gen_expr(g, e->args[0]);
        char *delta = gen_expr(g, e->args[1]);
        char *result = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_ATOMIC_ADD);
        op_set_result(op, result);
        op_set_ty(op, "i32", "i32");
        xllvm_mlir_op_add_arg(op, pointer, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, delta, "i32", "i32");
        free(pointer);
        free(delta);
        return result;
    }
    if (strcmp(n, "println") == 0) return gen_print_call(g, e, true);
    if (strcmp(n, "print") == 0) return gen_print_call(g, e, false);
    if (strcmp(n, "printf") == 0 || strcmp(n, "snprintf") == 0) return gen_printf_call(g, e);
    if (strcmp(n, "put_char") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_int());
        emit_call1(g, "x_put_char", ty_void(), v, ty_int());
        free(v);
        return emit_int_const(g, 0);
    }
    if (strcmp(n, "sqrt") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *r = emit_call1(g, "sqrt", ty_float(), v, ty_float());
        free(v);
        return r;
    }
    if (strcmp(n, "exp") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *r = emit_call1(g, "exp", ty_float(), v, ty_float());
        free(v);
        return r;
    }
    if (strcmp(n, "log") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *r = emit_call1(g, "log", ty_float(), v, ty_float());
        free(v);
        return r;
    }
    if (strcmp(n, "cos") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *r = emit_call1(g, "cos", ty_float(), v, ty_float());
        free(v);
        return r;
    }
    if (strcmp(n, "sin") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *r = emit_call1(g, "sin", ty_float(), v, ty_float());
        free(v);
        return r;
    }
    if (strcmp(n, "pow") == 0) {
        char *b = gen_expr(g, e->args[0]);
        b = convert_to(g, b, e->args[0]->type, ty_float());
        char *p = gen_expr(g, e->args[1]);
        p = convert_to(g, p, e->args[1]->type, ty_float());
        char *r = emit_call2(g, "pow", ty_float(), b, ty_float(), p, ty_float());
        free(b); free(p);
        return r;
    }
    if (strcmp(n, "fabs") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *r = emit_call1(g, "x_fabs", ty_float(), v, ty_float());
        free(v);
        return r;
    }
    if (strcmp(n, "array_filled_int") == 0 || strcmp(n, "array_filled_double") == 0 ||
        strcmp(n, "array_filled_ptr") == 0) {
        char *cnt = gen_expr(g, e->args[0]);
        cnt = convert_to(g, cnt, e->args[0]->type, ty_int());
        Type *elem = strcmp(n, "array_filled_double") == 0 ? ty_float() :
                     strcmp(n, "array_filled_ptr") == 0 ? ty_null() : ty_int();
        char *val = gen_expr(g, e->args[1]);
        val = convert_to(g, val, e->args[1]->type, elem);
        const char *callee = strcmp(n, "array_filled_double") == 0 ? "x_array_filled_f64" :
                             strcmp(n, "array_filled_ptr") == 0 ? "x_array_filled_ptr" :
                             "x_array_filled_i64";
        char *r = emit_call2(g, callee, type_array(elem), cnt, ty_int(), val, elem);
        free(cnt); free(val);
        return r;
    }
    if (strcmp(n, "array_length") == 0) {
        char *v = gen_expr(g, e->args[0]);
        char *r = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_ARRAY_LEN);
        op_set_result(op, r); op_set_ty(op, "i64", "i64");
        xllvm_mlir_op_add_arg(op, v, "!llvm.ptr", "ptr");
        free(v);
        return r;
    }
    if (strcmp(n, "argument_count") == 0) return emit_call0(g, "x_argument_count", ty_int());
    if (strcmp(n, "argument") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_int());
        char *r = emit_call1(g, "x_argument", ty_string(), v, ty_int());
        free(v);
        return r;
    }
    if (strcmp(n, "atoi") == 0) {
        char *v = gen_expr(g, e->args[0]);
        char *r = emit_call1(g, "x_atoi", ty_int(), v, ty_string());
        free(v);
        return r;
    }
    if (strcmp(n, "atof") == 0) {
        char *v = gen_expr(g, e->args[0]);
        char *r = emit_call1(g, "x_atof", ty_float(), v, ty_string());
        free(v);
        return r;
    }
    if (strcmp(n, "string_length") == 0) {
        char *v = gen_expr(g, e->args[0]);
        char *r = emit_call1(g, "x_string_length", ty_int(), v, ty_string());
        free(v);
        return r;
    }
    if (strcmp(n, "to_string") == 0) {
        char *v = gen_expr(g, e->args[0]);
        Type *at = e->args[0]->type;
        const char *callee = (at && at->kind == TY_FLOAT) ? "x_to_string_f64" :
                             (at && at->kind == TY_BOOL) ? "x_to_string_bool" :
                             "x_to_string_i64";
        char *r = emit_call1(g, callee, ty_string(), v, at ? at : ty_int());
        free(v);
        return r;
    }
    if (strcmp(n, "map_new") == 0) return emit_call0(g, "x_map_new", type_class("Map"));
    if (strcmp(n, "map_get") == 0) {
        char *m = gen_expr(g, e->args[0]);
        char *k = gen_expr(g, e->args[1]);
        char *r = emit_call2(g, "x_map_get", type_class("Option"), m, type_class("Map"),
                             k, ty_string());
        free(m); free(k);
        return r;
    }
    if (strcmp(n, "map_put") == 0) {
        char *m = gen_expr(g, e->args[0]);
        char *k = gen_expr(g, e->args[1]);
        char *v = gen_expr(g, e->args[2]);
        Type *vt = e->args[2]->type;
        char *iv = v;
        if (vt && type_is_pointer(vt->kind)) {
            iv = emit_cast_op(g, "ptrtoint", v, vt, ty_int());
            free(v);
        } else if (vt && vt->kind == TY_FLOAT) {
            iv = emit_cast_op(g, "bitcast", v, ty_float(), ty_int());
            free(v);
        }
        char *r = emit_call3(g, "x_map_put", type_class("Option"), m, type_class("Map"),
                             k, ty_string(), iv, ty_int());
        free(m); free(k); free(iv);
        return r;
    }
    if (strcmp(n, "read_line") == 0)
        return emit_call0(g, "x_read_line", type_class("Result"));
    if (strcmp(n, "to_string_u32") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_int());
        char *r = emit_call1(g, "x_to_string_u32", ty_string(), v, ty_int());
        free(v);
        return r;
    }
    if (strcmp(n, "format_float") == 0) {
        char *v = gen_expr(g, e->args[0]);
        v = convert_to(g, v, e->args[0]->type, ty_float());
        char *d = gen_expr(g, e->args[1]);
        d = convert_to(g, d, e->args[1]->type, ty_int());
        char *r = emit_call2(g, "x_format_f64", ty_string(), v, ty_float(), d, ty_int());
        free(v); free(d);
        return r;
    }
    if (strcmp(n, "now_ns") == 0) return emit_call0(g, "x_now_ns", ty_int());
    if (strncmp(n, "x_list_", 7) == 0) return gen_list_unchecked(g, e);
    return emit_int_const(g, 0);
}

/* ---------- calls ---------- */

static FnDecl *method_of_expr(Gen *g, Expr *e) {
    if (!e->c || !e->c->type || e->c->type->kind != TY_CLASS) return NULL;
    ClassDecl *cd = xllvm_find_class(g->prog, e->c->type->class_name);
    return cd ? xllvm_find_method(cd, e->name) : NULL;
}

static char *gen_call(Gen *g, Expr *e) {
    if (e->slot >= 0) {
        Type *fn = g->locals->slots[e->slot].type;
        char *callee = emit_load(g, g->slot_ptrs[e->slot], fn);
        size_t n = e->arg_count;
        char **args = (char **)calloc(n ? n : 1, sizeof(char *));
        for (size_t i = 0; i < n; i++)
            args[i] = convert_to(g, gen_expr(g, e->args[i]), e->args[i]->type, fn->params[i]);
        char *result = emit_call_typed(g, callee, e->type, args, fn->params, n, false);
        g->fn->body.ops[g->fn->body.op_count - 1].is_indirect = true;
        for (size_t i = 0; i < n; i++) free(args[i]);
        free(args);
        free(callee);
        return result ? result : emit_int_const(g, 0);
    }
    /* enum constructor: Enum.Variant(payload) */
    if (e->is_variant) {
        char *payload = NULL;
        Type *pt = NULL;
        if (e->arg_count == 1) {
            payload = gen_expr(g, e->args[0]);
            pt = e->args[0]->type;
        }
        return gen_enum_alloc(g, e->enum_tag, payload, pt);
    }
    /* receiver methods */
    if (e->c) {
        const char *b = e->builtin ? e->builtin : "";
        if (strncmp(b, "float_", 6) == 0) {
            char *base = gen_expr(g, e->c);
            const char *callee =
                strcmp(b, "float_floor") == 0 ? "floor" :
                strcmp(b, "float_ceil") == 0 ? "ceil" :
                strcmp(b, "float_round") == 0 ? "round" :
                strcmp(b, "float_sqrt") == 0 ? "sqrt" : "x_fabs";
            char *r = emit_call1(g, callee, ty_float(), base, ty_float());
            free(base);
            return r;
        }
        if (strcmp(b, "array_push") == 0) {
            Type *elem = e->c->type ? e->c->type->elem : ty_int();
            char *base = gen_expr(g, e->c);
            char *v = gen_expr(g, e->args[0]);
            v = convert_to(g, v, e->args[0]->type, elem);
            emit_call2(g, array_push_name(elem), ty_void(), base, type_array(elem), v, elem);
            free(base); free(v);
            return emit_int_const(g, 0);
        }
        if (strcmp(b, "array_length") == 0) {
            char *base = gen_expr(g, e->c);
            char *r = xllvm_mlir_ssa(g->fn);
            MlirOp *op = xllvm_mlir_push(g->fn, MOP_ARRAY_LEN);
            op_set_result(op, r); op_set_ty(op, "i64", "i64");
            xllvm_mlir_op_add_arg(op, base, "!llvm.ptr", "ptr");
            free(base);
            return r;
        }
        if (strcmp(b, "string_length") == 0) {
            char *base = gen_expr(g, e->c);
            char *r = emit_call1(g, "x_string_length", ty_int(), base, ty_string());
            free(base);
            return r;
        }
        if (strcmp(b, "substring") == 0) {
            char *base = gen_expr(g, e->c);
            char *a0 = gen_expr(g, e->args[0]);
            char *a1 = gen_expr(g, e->args[1]);
            a0 = convert_to(g, a0, e->args[0]->type, ty_int());
            a1 = convert_to(g, a1, e->args[1]->type, ty_int());
            char *r = emit_call3(g, "x_substring", ty_string(), base, ty_string(),
                                 a0, ty_int(), a1, ty_int());
            free(base); free(a0); free(a1);
            return r;
        }
        /* user class method: callee "Class.method", receiver is argument 0 */
        FnDecl *m = method_of_expr(g, e);
        char *recv = gen_expr(g, e->c);
        size_t n = e->arg_count + 1;
        char **vals = (char **)calloc(n, sizeof(char *));
        Type **tys = (Type **)calloc(n, sizeof(Type *));
        vals[0] = recv; tys[0] = e->c->type;
        for (size_t i = 0; i < e->arg_count; i++) {
            vals[i + 1] = gen_expr(g, e->args[i]);
            Type *pt = m && i < m->param_count ? m->params[i].type : e->args[i]->type;
            vals[i + 1] = convert_to(g, vals[i + 1], e->args[i]->type, pt);
            tys[i + 1] = pt;
        }
        Type *ret = e->type ? e->type : ty_void();
        char *r = emit_call_typed(g, b, ret, vals, tys, n, false);
        for (size_t i = 0; i < n; i++) free(vals[i]);
        free(vals); free(tys);
        if (!r) r = emit_int_const(g, 0);
        return r;
    }

    /* constructor: builtin "Class.new" */
    if (e->builtin && strstr(e->builtin, ".new")) {
        ClassDecl *cd = xllvm_find_class(g->prog, e->name);
        FnDecl *ctor = cd ? xllvm_find_method(cd, "new") : NULL;
        if (cd && !ctor) {
            /* no `new`: allocate and initialise the fields positionally */
            long long size = class_size(cd);
            char szbuf[32]; snprintf(szbuf, sizeof(szbuf), "%lld", size);
            char *sz = emit_const_typed(g, ty_int(), szbuf);
            char *one = emit_int_const(g, 1);
            char *obj = emit_call2(g, "calloc", type_ptr(), one, ty_int(), sz, ty_int());
            free(one);
            free(sz);
            for (size_t i = 0; i < e->arg_count && i < cd->field_count; i++) {
                char buf[16]; snprintf(buf, sizeof(buf), "%zu", i);
                char *addr = xllvm_mlir_ssa(g->fn);
                MlirOp *fop = xllvm_mlir_push(g->fn, MOP_FIELD_ADDR);
                op_set_result(fop, addr);
                op_set_ty(fop, "!llvm.ptr", "ptr");
                op_set_name(fop, cd->name);
                op_set_op(fop, buf);
                xllvm_mlir_op_add_arg(fop, obj, "!llvm.ptr", "ptr");
                Type *ft = cd->fields[i].type;
                char *v = gen_expr(g, e->args[i]);
                v = convert_to(g, v, e->args[i]->type, ft);
                emit_store(g, v, addr, ft);
                free(v); free(addr);
            }
            return obj;
        }
        size_t n = e->arg_count;
        char **vals = (char **)calloc(n ? n : 1, sizeof(char *));
        Type **tys = (Type **)calloc(n ? n : 1, sizeof(Type *));
        for (size_t i = 0; i < n; i++) {
            Type *pt = ctor && i < ctor->param_count ? ctor->params[i].type : e->args[i]->type;
            vals[i] = gen_expr(g, e->args[i]);
            vals[i] = convert_to(g, vals[i], e->args[i]->type, pt);
            tys[i] = pt;
        }
        char *r = emit_call_typed(g, e->builtin, e->type ? e->type : type_class(e->name),
                                  vals, tys, n, false);
        for (size_t i = 0; i < n; i++) free(vals[i]);
        free(vals); free(tys);
        if (!r) r = emit_null(g);
        return r;
    }

    if (e->builtin) return gen_builtin(g, e);

    /* extern C function */
    ExternDecl *ed = e->name ? xllvm_find_extern(g->prog, e->name) : NULL;
    if (ed) {
        size_t n = e->arg_count;
        char **vals = (char **)calloc(n ? n : 1, sizeof(char *));
        Type **tys = (Type **)calloc(n ? n : 1, sizeof(Type *));
        for (size_t i = 0; i < n; i++) {
            Type *pt = i < ed->param_count ? ed->params[i].type : (e->args[i]->type ? e->args[i]->type : ty_int());
            vals[i] = gen_expr(g, e->args[i]);
            if (pt->kind != TY_FN && pt->kind != TY_PTR)
                vals[i] = convert_to(g, vals[i], e->args[i]->type, pt);
            tys[i] = pt;
        }
        char *r = emit_call_typed(g, e->name, ed->return_type ? ed->return_type : ty_void(),
                                  vals, tys, n, false);
        for (size_t i = 0; i < n; i++) free(vals[i]);
        free(vals); free(tys);
        if (!r) r = emit_int_const(g, 0);
        return r;
    }

    /* free function */
    FnDecl *fn = e->name ? xllvm_find_function(g->prog, e->name) : NULL;
    if (!fn) return emit_int_const(g, 0);
    size_t n = e->arg_count;
    char **vals = (char **)calloc(n ? n : 1, sizeof(char *));
    Type **tys = (Type **)calloc(n ? n : 1, sizeof(Type *));
    for (size_t i = 0; i < n; i++) {
        Type *pt = i < fn->param_count ? fn->params[i].type : (e->args[i]->type ? e->args[i]->type : ty_int());
        vals[i] = gen_expr(g, e->args[i]);
        if (pt->kind != TY_FN && pt->kind != TY_PTR)
            vals[i] = convert_to(g, vals[i], e->args[i]->type, pt);
        tys[i] = pt;
    }
    Type *ret = fn->resolved_return ? fn->resolved_return : ty_void();
    char *r = emit_call_typed(g, fn->name, ret, vals, tys, n, false);
    for (size_t i = 0; i < n; i++) free(vals[i]);
    free(vals); free(tys);
    if (!r) r = emit_int_const(g, 0);
    return r;
}

/* ---------- expressions ---------- */

/* ---------- if as a value ---------- */

/* Type of the value produced by a block whose last statement is an
 * expression (or a value-producing if / nested block). */
static Type *stmt_block_value_type(Stmt *block) {
    if (!block || block->kind != ST_BLOCK || block->stmt_count == 0) return NULL;
    Stmt *last = block->stmts[block->stmt_count - 1];
    if (last->kind == ST_EXPR && last->value) return last->value->type;
    if (last->kind == ST_BLOCK) return stmt_block_value_type(last);
    if (last->kind == ST_IF) {
        Type *t = stmt_block_value_type(last->then_block);
        Type *e = last->else_block ? stmt_block_value_type(last->else_block) : NULL;
        if (t && t->kind != TY_VOID) return t;
        return e;
    }
    return NULL;
}

static Type *if_value_type(Stmt *then_block, Stmt *else_block) {
    Type *tt = stmt_block_value_type(then_block);
    Type *et = else_block ? stmt_block_value_type(else_block) : NULL;
    Type *rt = ty_int();
    if (tt && tt->kind != TY_VOID) rt = tt;
    else if (et && et->kind != TY_VOID) rt = et;
    if (tt && et) {
        if (tt->kind == TY_NULL && et->kind == TY_CLASS) rt = et;
        if (et->kind == TY_NULL && tt->kind == TY_CLASS) rt = tt;
    }
    return rt;
}

static char *gen_if_value(Gen *g, Expr *cond_expr, Stmt *then_block,
                          Stmt *else_block, Type *rt);

/* Emit a branch body, storing its trailing expression (if any) into the
 * result slot. */
static void gen_branch_value(Gen *g, Stmt *block, const char *slot, Type *rt) {
    if (!block) return;
    for (size_t i = 0; i < block->stmt_count; i++) {
        if (g->terminated) return;
        Stmt *st = block->stmts[i];
        bool last = i + 1 == block->stmt_count;
        if (last) {
            if (st->kind == ST_EXPR && st->value) {
                char *v = gen_expr(g, st->value);
                v = convert_to(g, v, st->value->type, rt);
                emit_store(g, v, slot, rt);
                free(v);
                return;
            }
            if (st->kind == ST_IF) {
                Type *bt = if_value_type(st->then_block, st->else_block);
                char *v = gen_if_value(g, st->cond, st->then_block, st->else_block, bt);
                v = convert_to(g, v, bt, rt);
                emit_store(g, v, slot, rt);
                free(v);
                return;
            }
            if (st->kind == ST_BLOCK) { gen_branch_value(g, st, slot, rt); return; }
        }
        gen_stmt(g, st);
    }
}

static char *gen_if_value(Gen *g, Expr *cond_expr, Stmt *then_block,
                          Stmt *else_block, Type *rt) {
    char *slot = emit_alloca(g, rt);
    char *zero = emit_zero_value(g, rt);
    emit_store(g, zero, slot, rt);
    free(zero);
    char *cond = gen_expr(g, cond_expr);
    char tb[32], eb[32], xb[32];
    snprintf(tb, sizeof(tb), "if_then%d", g->fn->label_counter);
    snprintf(eb, sizeof(eb), "if_alt%d", g->fn->label_counter);
    snprintf(xb, sizeof(xb), "if_end%d", g->fn->label_counter++);
    emit_cond_br(g, cond, tb, eb);
    free(cond);
    emit_label(g, tb);
    gen_branch_value(g, then_block, slot, rt);
    emit_br(g, xb);
    emit_label(g, eb);
    if (else_block) gen_branch_value(g, else_block, slot, rt);
    emit_br(g, xb);
    emit_label(g, xb);
    char *res = emit_load(g, slot, rt);
    free(slot);
    return res;
}

/* Enum and Option/Result values are 2-element i64 arrays: [tag, payload].
 * The payload is a pointer or an integer widened to i64 bits. */
static char *gen_enum_alloc(Gen *g, int tag, char *payload, Type *payload_ty) {
    char *cnt = emit_int_const(g, 2);
    char *tg = emit_int_const(g, tag);
    char *arr = emit_call2(g, "x_array_filled_i64", type_array(ty_int()),
                           cnt, ty_int(), tg, ty_int());
    free(cnt); free(tg);
    if (payload) {
        char *pv = payload;
        if (payload_ty && type_is_pointer(payload_ty->kind)) {
            pv = emit_cast_op(g, "ptrtoint", payload, payload_ty, ty_int());
            free(payload);
        } else if (payload_ty && payload_ty->kind == TY_FLOAT) {
            pv = emit_cast_op(g, "bitcast", payload, ty_float(), ty_int());
            free(payload);
        }
        char *idx = emit_int_const(g, 1);
        char *addr = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_ARRAY_ADDR);
        op_set_result(op, addr);
        op_set_ty(op, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, arr, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, idx, "i64", "i64");
        emit_store(g, pv, addr, ty_int());
        free(pv); free(addr); free(idx);
    }
    return arr;
}

static char *gen_enum_slot(Gen *g, const char *arr, long long index) {
    char *idx = emit_int_const(g, index);
    char *addr = xllvm_mlir_ssa(g->fn);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_ARRAY_ADDR);
    op_set_result(op, addr);
    op_set_ty(op, "!llvm.ptr", "ptr");
    xllvm_mlir_op_add_arg(op, arr, "!llvm.ptr", "ptr");
    xllvm_mlir_op_add_arg(op, idx, "i64", "i64");
    char *v = emit_load(g, addr, ty_int());
    free(addr); free(idx);
    return v;
}

static void gen_match_binding(Gen *g, const char *scrut, MatchArm *arm) {
    if (arm->slot < 0) return;
    Type *bt = arm->binding_type ? arm->binding_type : ty_int();
    char *payload = gen_enum_slot(g, scrut, 1);
    char *v = payload;
    if (type_is_pointer(bt->kind))
        v = emit_cast_op(g, "inttoptr", payload, ty_int(), bt);
    else if (bt->kind == TY_FLOAT)
        v = emit_cast_op(g, "bitcast", payload, ty_int(), ty_float());
    emit_store(g, v, g->slot_ptrs[arm->slot], bt);
    free(v);
}

static char *gen_match_value(Gen *g, Expr *e, Type *rt) {
    char *scrut = gen_expr(g, e->a);
    char *slot = emit_alloca(g, rt);
    char *zero = emit_zero_value(g, rt);
    emit_store(g, zero, slot, rt);
    free(zero);
    char end[32];
    snprintf(end, sizeof(end), "match_end%d", g->fn->label_counter++);
    for (size_t i = 0; i < e->arm_count; i++) {
        MatchArm *arm = &e->arms[i];
        char body[32], next[32];
        snprintf(body, sizeof(body), "match_arm%zu_%d", i, g->fn->label_counter);
        snprintf(next, sizeof(next), "match_next%zu_%d", i, g->fn->label_counter);
        g->fn->label_counter++;
        if (!arm->wildcard) {
            char *tag = gen_enum_slot(g, scrut, 0);
            char *want = emit_int_const(g, arm->tag);
            char *cmp = emit_cmp(g, "eq", tag, want, ty_int(), false, false);
            free(tag); free(want);
            emit_cond_br(g, cmp, body, next);
            free(cmp);
            emit_label(g, body);
        }
        gen_match_binding(g, scrut, arm);
        gen_branch_value(g, arm->body, slot, rt);
        emit_br(g, end);
        if (arm->wildcard) break;
        emit_label(g, next);
    }
    emit_br(g, end);
    emit_label(g, end);
    char *res = emit_load(g, slot, rt);
    free(slot); free(scrut);
    return res;
}

static char *gen_expr(Gen *g, Expr *e) {
    if (!e) return emit_int_const(g, 0);
    switch (e->kind) {
    case EX_INT: {
        /* LLVM textual IR only accepts decimal integer constants, so
         * canonicalize hex literals (0x...) here. */
        const char *lit = e->text ? e->text : "0";
        char buf[32];
        if (lit[0] == '0' && (lit[1] == 'x' || lit[1] == 'X')) {
            snprintf(buf, sizeof(buf), "%llu",
                     (unsigned long long)strtoull(lit, NULL, 0));
            lit = buf;
        }
        return emit_const_typed(g, ty_int(), lit);
    }
    case EX_FLOAT:
        return emit_float_const(g, e->text ? strtod(e->text, NULL) : 0.0);
    case EX_BOOL:
        return emit_const_typed(g, ty_bool(), e->flag ? "1" : "0");
    case EX_STRING: {
        char *r = xllvm_mlir_ssa(g->fn);
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_STR_CONST);
        op_set_result(op, r);
        op_set_ty(op, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(op, e->text ? e->text : "", "!llvm.ptr", "ptr");
        return r;
    }
    case EX_NULL: return emit_null(g);
    case EX_VAR: {
        if (e->slot == -3) { /* function reference */
            char *r = xllvm_mlir_ssa(g->fn);
            MlirOp *op = xllvm_mlir_push(g->fn, MOP_FUNC_ADDR);
            op_set_result(op, r);
            op_set_ty(op, "!llvm.ptr", "ptr");
            op_set_name(op, e->text ? e->text : "");
            return r;
        }
        if (e->is_global) {
            char *addr = global_address(g, e->slot);
            char *r = emit_load(g, addr, e->type);
            free(addr);
            return r;
        }
        return emit_load(g, g->slot_ptrs[e->slot], e->type);
    }
    case EX_UNOP: {
        char *v = gen_expr(g, e->a);
        if (e->text && strcmp(e->text, "!") == 0) {
            char *one = emit_const_typed(g, ty_bool(), "1");
            char *r = emit_binop(g, "xor", v, one, ty_bool(), false);
            free(v); free(one);
            return r;
        }
        if (e->text && strcmp(e->text, "~") == 0) {
            char *m1 = emit_int_const(g, -1);
            char *r = emit_binop(g, "xor", v, m1, ty_int(), false);
            free(v); free(m1);
            return r;
        }
        if (e->a->type && e->a->type->kind == TY_FLOAT) {
            char *r = emit_cast_op(g, "fneg", v, ty_float(), ty_float());
            free(v);
            return r;
        }
        char *r = emit_cast_op(g, "ineg", v, ty_int(), ty_int());
        free(v);
        return r;
    }
    case EX_BINOP: {
        const char *op = e->text ? e->text : "";
        if (strcmp(op, "&&") == 0 || strcmp(op, "||") == 0) {
            bool is_and = strcmp(op, "&&") == 0;
            char *slot = emit_alloca(g, ty_bool());
            char *dflt = emit_const_typed(g, ty_bool(), is_and ? "1" : "0");
            emit_store(g, dflt, slot, ty_bool());
            free(dflt);
            char *lv = gen_expr(g, e->a);
            char *then_l = xllvm_mlir_ssa(g->fn);
            char *else_l = xllvm_mlir_ssa(g->fn);
            char *end_l = xllvm_mlir_ssa(g->fn);
            /* rename to stable label ids */
            free(then_l); free(else_l); free(end_l);
            char tb[32], eb[32], xb[32];
            snprintf(tb, sizeof(tb), "and_then%d", g->fn->label_counter);
            snprintf(eb, sizeof(eb), "and_else%d", g->fn->label_counter);
            snprintf(xb, sizeof(xb), "and_end%d", g->fn->label_counter++);
            emit_cond_br(g, lv, tb, eb);
            free(lv);
            emit_label(g, tb);
            if (is_and) {
                char *rv = gen_expr(g, e->b);
                emit_store(g, rv, slot, ty_bool());
                free(rv);
                emit_br(g, xb);
                emit_label(g, eb);
                char *fv = emit_const_typed(g, ty_bool(), "0");
                emit_store(g, fv, slot, ty_bool());
                free(fv);
            } else {
                char *tv = emit_const_typed(g, ty_bool(), "1");
                emit_store(g, tv, slot, ty_bool());
                free(tv);
                emit_br(g, xb);
                emit_label(g, eb);
                char *rv = gen_expr(g, e->b);
                emit_store(g, rv, slot, ty_bool());
                free(rv);
            }
            emit_br(g, xb);
            emit_label(g, xb);
            char *res = emit_load(g, slot, ty_bool());
            free(slot);
            return res;
        }

        char *lv = gen_expr(g, e->a);
        char *rv = gen_expr(g, e->b);
        Type *lt = e->a->type, *rt = e->b->type;

        bool is_cmp = strcmp(op, "==") == 0 || strcmp(op, "!=") == 0 ||
                      strcmp(op, "<") == 0 || strcmp(op, "<=") == 0 ||
                      strcmp(op, ">") == 0 || strcmp(op, ">=") == 0;
        if (is_cmp) {
            const char *pred = strcmp(op, "==") == 0 ? "eq" : strcmp(op, "!=") == 0 ? "ne" :
                               strcmp(op, "<") == 0 ? "slt" : strcmp(op, "<=") == 0 ? "sle" :
                               strcmp(op, ">") == 0 ? "sgt" : "sge";
            bool lstr = lt && lt->kind == TY_STRING;
            bool rstr = rt && rt->kind == TY_STRING;
            if (lstr && rstr) {
                char *eq = xllvm_mlir_ssa(g->fn);
                MlirOp *op1 = xllvm_mlir_push(g->fn, MOP_STR_EQ);
                op_set_result(op1, eq);
                op_set_ty(op1, "i64", "i64");
                xllvm_mlir_op_add_arg(op1, lv, "!llvm.ptr", "ptr");
                xllvm_mlir_op_add_arg(op1, rv, "!llvm.ptr", "ptr");
                char *zero = emit_int_const(g, 0);
                char *r = emit_cmp(g, strcmp(op, "==") == 0 ? "ne" : "eq", eq, zero, ty_int(), false, false);
                free(eq); free(zero); free(lv); free(rv);
                return r;
            }
            bool ptr_cmp = type_is_pointer(lt->kind) || type_is_pointer(rt->kind);
            if (ptr_cmp) {
                char *r = emit_cmp(g, pred, lv, rv, type_ptr(), false, true);
                free(lv); free(rv);
                return r;
            }
            bool fl = (lt->kind == TY_FLOAT || rt->kind == TY_FLOAT);
            if (fl) {
                lv = convert_to(g, lv, lt, ty_float());
                rv = convert_to(g, rv, rt, ty_float());
            }
            char *r = emit_cmp(g, pred, lv, rv, fl ? ty_float() : ty_int(), fl, false);
            free(lv); free(rv);
            return r;
        }

        if (strcmp(op, "+") == 0 && ((lt && lt->kind == TY_STRING) || (rt && rt->kind == TY_STRING))) {
            if (lt && lt->kind != TY_STRING && lt->kind != TY_NULL) {
                const char *callee = lt->kind == TY_FLOAT ? "x_to_string_f64" : "x_to_string_i64";
                char *nv = emit_call1(g, callee, ty_string(), lv, lt);
                free(lv); lv = nv;
            }
            if (rt && rt->kind != TY_STRING && rt->kind != TY_NULL) {
                const char *callee = rt->kind == TY_FLOAT ? "x_to_string_f64" : "x_to_string_i64";
                char *nv = emit_call1(g, callee, ty_string(), rv, rt);
                free(rv); rv = nv;
            }
            char *r = emit_call2(g, "x_str_concat", ty_string(), lv, ty_string(), rv, ty_string());
            free(lv); free(rv);
            return r;
        }

        bool fl = (lt->kind == TY_FLOAT || rt->kind == TY_FLOAT);
        if (fl) {
            lv = convert_to(g, lv, lt, ty_float());
            rv = convert_to(g, rv, rt, ty_float());
        }
        const char *bop;
        if (fl) {
            bop = strcmp(op, "+") == 0 ? "add" : strcmp(op, "-") == 0 ? "sub" :
                  strcmp(op, "*") == 0 ? "mul" : strcmp(op, "/") == 0 ? "div" : "rem";
        } else {
            bop = strcmp(op, "+") == 0 ? "add" : strcmp(op, "-") == 0 ? "sub" :
                  strcmp(op, "*") == 0 ? "mul" : strcmp(op, "/") == 0 ? "div" :
                  strcmp(op, "%") == 0 ? "rem" : strcmp(op, "&") == 0 ? "and" :
                  strcmp(op, "|") == 0 ? "or" : strcmp(op, "^") == 0 ? "xor" :
                  strcmp(op, "<<") == 0 ? "shl" : "lshr";
        }
        char *r = emit_binop(g, bop, lv, rv, fl ? ty_float() : ty_int(), fl);
        free(lv); free(rv);
        return r;
    }
    case EX_CAST: {
        Type *to = e->cast_to;
        if (!to) return gen_expr(g, e->a);
        Type *from = e->a->type;
        if (to->kind == TY_ARRAY) {
            if (e->a->kind == EX_ARRAY_LIT && e->a->elem_count == 0)
                return emit_call0(g, "x_array_new", to);
            return gen_expr(g, e->a);
        }
        if (to->kind == TY_FIXED) return gen_expr(g, e->a);
        char *v = gen_expr(g, e->a);
        if ((to->kind == TY_C_INT && from->kind == TY_INT) ||
            (to->kind == TY_INT && from->kind == TY_C_INT)) {
            char *r = emit_cast_op(g, to->kind == TY_C_INT ? "trunc" : "extsi", v, from, to);
            free(v);
            return r;
        }
        if ((to->kind == TY_PTR && from->kind == TY_INT) ||
            (to->kind == TY_INT && from->kind == TY_PTR)) {
            char *r = emit_cast_op(g, to->kind == TY_PTR ? "inttoptr" : "ptrtoint", v, from, to);
            free(v);
            return r;
        }
        if (to->kind == TY_STRING) {
            const char *callee = NULL;
            if (from && from->kind == TY_INT) callee = "x_to_string_i64";
            else if (from && from->kind == TY_FLOAT) callee = "x_to_string_f64";
            else if (from && from->kind == TY_BOOL) callee = "x_to_string_bool";
            if (callee) { char *r = emit_call1(g, callee, ty_string(), v, from); free(v); return r; }
            return v;
        }
        if (to->kind == TY_INT) {
            if (from && from->kind == TY_FLOAT) {
                char *r = emit_cast_op(g, "fptosi", v, from, to); free(v); return r;
            }
            if (from && from->kind == TY_BOOL) {
                char *r = emit_cast_op(g, "zext", v, from, to); free(v); return r;
            }
            return v;
        }
        if (to->kind == TY_FLOAT) {
            if (from && from->kind == TY_INT) {
                char *r = emit_cast_op(g, "sitofp", v, from, to); free(v); return r;
            }
            return v;
        }
        if (to->kind == TY_BOOL) {
            if (from && from->kind != TY_BOOL) {
                char *zero = emit_int_const(g, 0);
                char *r = emit_cmp(g, "ne", v, zero, ty_int(), false, false);
                free(v); free(zero);
                return r;
            }
            return v;
        }
        return v;
    }
    case EX_IF: {
        Type *rt = e->type && e->type->kind != TY_VOID
                       ? e->type : if_value_type(e->then_block, e->else_block);
        return gen_if_value(g, e->a, e->then_block, e->else_block, rt);
    }
    case EX_INDEX: {
        if (e->a->type && e->a->type->kind == TY_STRING) {
            char *base = gen_expr(g, e->a);
            char *idx = gen_expr(g, e->b);
            idx = convert_to(g, idx, e->b->type, ty_int());
            char *r = xllvm_mlir_ssa(g->fn);
            MlirOp *op = xllvm_mlir_push(g->fn, MOP_STR_INDEX);
            op_set_result(op, r);
            op_set_ty(op, "i64", "i64");
            xllvm_mlir_op_add_arg(op, base, "!llvm.ptr", "ptr");
            xllvm_mlir_op_add_arg(op, idx, "i64", "i64");
            free(base); free(idx);
            return r;
        }
        char *ptr = gen_lvalue_ptr(g, e);
        char *r = emit_load(g, ptr, e->type);
        free(ptr);
        return r;
    }
    case EX_FIELD: {
        if (e->is_variant) return gen_enum_alloc(g, e->enum_tag, NULL, NULL);
        char *ptr = gen_lvalue_ptr(g, e);
        char *r = emit_load(g, ptr, e->type);
        free(ptr);
        return r;
    }
    case EX_MATCH: {
        Type *rt = e->type && e->type->kind != TY_VOID ? e->type : ty_int();
        return gen_match_value(g, e, rt);
    }
    case EX_ARRAY_LIT: {
        if (e->flag && e->type && e->type->kind == TY_FIXED) {
            char *slot = emit_alloca(g, e->type);
            fill_fixed_literal(g, e, slot, e->type);
            char *r = emit_load(g, slot, e->type);
            free(slot);
            return r;
        }
        Type *elem = e->type && e->type->elem ? e->type->elem : ty_int();
        char *cnt = emit_int_const(g, (long long)e->elem_count);
        Type *velem = elem;
        const char *callee = array_filled_name(elem, &velem);
        char *zero = emit_zero_value(g, velem);
        char *arr = emit_call2(g, callee, type_array(velem), cnt, ty_int(), zero, velem);
        free(cnt); free(zero);
        for (size_t i = 0; i < e->elem_count; i++) {
            char *idx = emit_int_const(g, (long long)i);
            char *addr = xllvm_mlir_ssa(g->fn);
            MlirOp *aop = xllvm_mlir_push(g->fn, MOP_ARRAY_ADDR);
            op_set_result(aop, addr);
            op_set_ty(aop, "!llvm.ptr", "ptr");
            xllvm_mlir_op_add_arg(aop, arr, "!llvm.ptr", "ptr");
            xllvm_mlir_op_add_arg(aop, idx, "i64", "i64");
            char *v = gen_expr(g, e->elements[i]);
            v = convert_to(g, v, e->elements[i]->type, velem);
            emit_store(g, v, addr, velem);
            free(v); free(addr); free(idx);
        }
        return arr;
    }
    case EX_RANGE: return emit_int_const(g, 0);
    case EX_CALL: return gen_call(g, e);
    }
    return emit_int_const(g, 0);
}

/* ---------- statements ---------- */

static void gen_store_local(Gen *g, int slot, char *value, Type *t) {
    emit_store(g, value, g->slot_ptrs[slot], t);
}

static void gen_stmt(Gen *g, Stmt *st) {
    if (!st || g->terminated) return;
    switch (st->kind) {
    case ST_BLOCK: gen_block_stmts(g, st); return;
    case ST_LET: {
        Type *t = st->type ? st->type : ty_int();
        if (st->is_global) {
            char *addr = global_address(g, st->slot);
            if (!st->value) {
                emit_zero_slot(g, addr, t);
            } else {
                char *v = gen_expr(g, st->value);
                v = convert_to(g, v, st->value->type, t);
                emit_store(g, v, addr, t);
                free(v);
            }
            free(addr);
            return;
        }
        const char *slot = g->slot_ptrs[st->slot];
        if (t->kind == TY_FIXED) {
            if (st->value && st->value->kind == EX_ARRAY_LIT && st->value->flag) {
                fill_fixed_literal(g, st->value, slot, t);
            } else if (st->value) {
                char *v = gen_expr(g, st->value);
                emit_store(g, v, slot, t);
                free(v);
            } else {
                emit_zero_slot(g, slot, t);
            }
            return;
        }
        if (!st->value) {
            char *v = emit_zero_value(g, t);
            emit_store(g, v, slot, t);
            free(v);
            return;
        }
        char *v = gen_expr(g, st->value);
        v = convert_to(g, v, st->value->type, t);
        emit_store(g, v, slot, t);
        free(v);
        return;
    }
    case ST_ASSIGN: {
        char *ptr = gen_lvalue_ptr(g, st->target);
        Type *t = st->target->type ? st->target->type : ty_int();
        char *v = gen_expr(g, st->value);
        if (strcmp(st->name ? st->name : "=", "=") != 0) {
            char *cur = emit_load(g, ptr, t);
            bool fl = t->kind == TY_FLOAT;
            if (fl) {
                cur = convert_to(g, cur, t, ty_float());
                v = convert_to(g, v, st->value->type, ty_float());
            } else {
                v = convert_to(g, v, st->value->type, t);
            }
            const char *bop = strstr(st->name, "+") ? "add" : strstr(st->name, "-") ? "sub" :
                              strstr(st->name, "*") ? "mul" : "div";
            char *r = emit_binop(g, bop, cur, v, fl ? ty_float() : t, fl);
            free(cur); free(v);
            v = r;
        } else {
            v = convert_to(g, v, st->value->type, t);
        }
        emit_store(g, v, ptr, t);
        free(v); free(ptr);
        return;
    }
    case ST_EXPR: {
        char *v = gen_expr(g, st->value);
        free(v);
        return;
    }
    case ST_IF: {
        char *cond = gen_expr(g, st->cond);
        char tb[32], eb[32], xb[32];
        snprintf(tb, sizeof(tb), "if_then%d", g->fn->label_counter);
        snprintf(eb, sizeof(eb), "if_alt%d", g->fn->label_counter);
        snprintf(xb, sizeof(xb), "if_end%d", g->fn->label_counter++);
        emit_cond_br(g, cond, tb, eb);
        free(cond);
        emit_label(g, tb);
        gen_block_stmts(g, st->then_block);
        emit_br(g, xb);
        emit_label(g, eb);
        if (st->else_block) gen_block_stmts(g, st->else_block);
        emit_br(g, xb);
        emit_label(g, xb);
        return;
    }
    case ST_WHILE:
    case ST_LOOP: {
        char cb[32], bb[32], xb[32];
        snprintf(cb, sizeof(cb), "while_cond%d", g->fn->label_counter);
        snprintf(bb, sizeof(bb), "while_body%d", g->fn->label_counter);
        snprintf(xb, sizeof(xb), "while_end%d", g->fn->label_counter++);
        emit_br(g, cb);
        emit_label(g, cb);
        if (st->kind == ST_WHILE) {
            char *cond = gen_expr(g, st->cond);
            emit_cond_br(g, cond, bb, xb);
            free(cond);
        } else {
            emit_br(g, bb);
        }
        emit_label(g, bb);
        if (g->loop_depth < 64) {
            g->loops[g->loop_depth].break_label = xb;
            g->loops[g->loop_depth].continue_label = cb;
        }
        g->loop_depth++;
        gen_block_stmts(g, st->body);
        g->loop_depth--;
        emit_br(g, cb);
        emit_label(g, xb);
        return;
    }
    case ST_FOR: {
        if (st->iterable && st->iterable->kind == EX_RANGE) {
            char *lo = gen_expr(g, st->iterable->a);
            lo = convert_to(g, lo, st->iterable->a->type, ty_int());
            gen_store_local(g, st->slot, lo, ty_int());
            free(lo);
            char *hi = gen_expr(g, st->iterable->b);
            hi = convert_to(g, hi, st->iterable->b->type, ty_int());
            char *hi_slot = emit_alloca(g, ty_int());
            emit_store(g, hi, hi_slot, ty_int());
            free(hi);
            char cb[32], bb[32], ib[32], xb[32];
            snprintf(cb, sizeof(cb), "for_cond%d", g->fn->label_counter);
            snprintf(bb, sizeof(bb), "for_body%d", g->fn->label_counter);
            snprintf(ib, sizeof(ib), "for_incr%d", g->fn->label_counter);
            snprintf(xb, sizeof(xb), "for_end%d", g->fn->label_counter++);
            emit_br(g, cb);
            emit_label(g, cb);
            char *cur = emit_load(g, g->slot_ptrs[st->slot], ty_int());
            char *bound = emit_load(g, hi_slot, ty_int());
            char *r = emit_cmp(g, st->range_inclusive ? "sle" : "slt", cur, bound, ty_int(), false, false);
            free(cur); free(bound);
            emit_cond_br(g, r, bb, xb);
            free(r);
            emit_label(g, bb);
            if (g->loop_depth < 64) {
                g->loops[g->loop_depth].break_label = xb;
                g->loops[g->loop_depth].continue_label = ib;
            }
            g->loop_depth++;
            gen_block_stmts(g, st->body);
            g->loop_depth--;
            emit_br(g, ib);
            emit_label(g, ib);
            char *cv = emit_load(g, g->slot_ptrs[st->slot], ty_int());
            char *one = emit_int_const(g, 1);
            char *nr = emit_binop(g, "add", cv, one, ty_int(), false);
            gen_store_local(g, st->slot, nr, ty_int());
            free(cv); free(one); free(nr);
            emit_br(g, cb);
            emit_label(g, xb);
            free(hi_slot);
            return;
        }
        /* array iteration */
        Type *at = st->iterable ? st->iterable->type : NULL;
        char *arr = gen_expr(g, st->iterable);
        char *arr_slot = emit_alloca(g, at ? at : type_array(ty_int()));
        emit_store(g, arr, arr_slot, at ? at : type_array(ty_int()));
        free(arr);
        char *arr_loaded = emit_load(g, arr_slot, at ? at : type_array(ty_int()));
        char *len_r = xllvm_mlir_ssa(g->fn);
        MlirOp *lop = xllvm_mlir_push(g->fn, MOP_ARRAY_LEN);
        op_set_result(lop, len_r); op_set_ty(lop, "i64", "i64");
        xllvm_mlir_op_add_arg(lop, arr_loaded, "!llvm.ptr", "ptr");
        free(arr_loaded);
        char *len_slot = emit_alloca(g, ty_int());
        emit_store(g, len_r, len_slot, ty_int());
        free(len_r);
        char *idx_slot = emit_alloca(g, ty_int());
        char *zero = emit_int_const(g, 0);
        emit_store(g, zero, idx_slot, ty_int());
        free(zero);
        char cb[32], bb[32], ib[32], xb[32];
        snprintf(cb, sizeof(cb), "arr_cond%d", g->fn->label_counter);
        snprintf(bb, sizeof(bb), "arr_body%d", g->fn->label_counter);
        snprintf(ib, sizeof(ib), "arr_incr%d", g->fn->label_counter);
        snprintf(xb, sizeof(xb), "arr_end%d", g->fn->label_counter++);
        emit_br(g, cb);
        emit_label(g, cb);
        char *cur = emit_load(g, idx_slot, ty_int());
        char *bound = emit_load(g, len_slot, ty_int());
        char *cr = emit_cmp(g, "slt", cur, bound, ty_int(), false, false);
        free(cur); free(bound);
        emit_cond_br(g, cr, bb, xb);
        free(cr);
        emit_label(g, bb);
        Type *elem_t = st->type ? st->type : ty_int();
        char *base = emit_load(g, arr_slot, at ? at : type_array(ty_int()));
        char *idx = emit_load(g, idx_slot, ty_int());
        char *addr = xllvm_mlir_ssa(g->fn);
        MlirOp *aop = xllvm_mlir_push(g->fn, MOP_ARRAY_ADDR);
        op_set_result(aop, addr);
        op_set_ty(aop, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(aop, base, "!llvm.ptr", "ptr");
        xllvm_mlir_op_add_arg(aop, idx, "i64", "i64");
        free(base); free(idx);
        char *elem_r = emit_load(g, addr, elem_t);
        free(addr);
        gen_store_local(g, st->slot, elem_r, elem_t);
        free(elem_r);
        if (g->loop_depth < 64) {
            g->loops[g->loop_depth].break_label = xb;
            g->loops[g->loop_depth].continue_label = ib;
        }
        g->loop_depth++;
        gen_block_stmts(g, st->body);
        g->loop_depth--;
        emit_br(g, ib);
        emit_label(g, ib);
        char *cv = emit_load(g, idx_slot, ty_int());
        char *one = emit_int_const(g, 1);
        char *nr = emit_binop(g, "add", cv, one, ty_int(), false);
        emit_store(g, nr, idx_slot, ty_int());
        free(cv); free(one); free(nr);
        emit_br(g, cb);
        emit_label(g, xb);
        free(arr_slot); free(len_slot); free(idx_slot);
        return;
    }
    case ST_RETURN: {
        Type *rt = g->ret_type;
        if (rt && rt->kind == TY_VOID) {
            if (st->value) {
                char *v = gen_expr(g, st->value);
                free(v);
            }
            MlirOp *op = xllvm_mlir_push(g->fn, MOP_RETURN);
            (void)op;
            g->terminated = true;
            return;
        }
        char *v = NULL;
        if (st->value) {
            v = gen_expr(g, st->value);
            v = convert_to(g, v, st->value->type, rt);
        } else {
            v = emit_zero_value(g, rt);
        }
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_RETURN);
        xllvm_mlir_op_add_arg(op, v, mlir_ty(rt), llvm_ty(rt));
        free(v);
        g->terminated = true;
        return;
    }
    case ST_BREAK:
        if (g->loop_depth > 0) emit_br(g, g->loops[g->loop_depth - 1].break_label);
        return;
    case ST_CONTINUE:
        if (g->loop_depth > 0) emit_br(g, g->loops[g->loop_depth - 1].continue_label);
        return;
    }
}

static void gen_block_stmts(Gen *g, Stmt *block) {
    if (!block) return;
    for (size_t i = 0; i < block->stmt_count; i++) {
        if (g->terminated) break;
        gen_stmt(g, block->stmts[i]);
    }
}

/* Generate statements, treating the final expression (also inside nested
 * blocks such as `unsafe { ... }`) as the block's value. Returns the tail
 * expression (for its type) and its generated value in *out. */
/* Emit a function/method body: every statement except the last, then the
 * trailing expression (or value-producing if/block) whose value is returned
 * to the caller via `out`. Returns the value's type. */
static Type *gen_block_tail(Gen *g, Stmt *block, char **out) {
    *out = NULL;
    if (!block) return NULL;
    for (size_t i = 0; i < block->stmt_count; i++) {
        if (g->terminated) return NULL;
        Stmt *st = block->stmts[i];
        bool last = i + 1 == block->stmt_count;
        if (last) {
            if (st->kind == ST_EXPR && st->value) {
                *out = gen_expr(g, st->value);
                return st->value->type;
            }
            if (st->kind == ST_BLOCK) return gen_block_tail(g, st, out);
            if (st->kind == ST_IF) {
                Type *rt = if_value_type(st->then_block, st->else_block);
                *out = gen_if_value(g, st->cond, st->then_block, st->else_block, rt);
                return rt;
            }
        }
        gen_stmt(g, st);
    }
    return NULL;
}

/* ---------- builder plumbing ---------- */

static MlirFunc *builder_add_func(MlirBuilder *b, const char *name) {
    if (b->func_count == b->func_cap) {
        b->func_cap = b->func_cap ? b->func_cap * 2 : 16;
        b->funcs = (MlirFunc *)realloc(b->funcs, b->func_cap * sizeof(MlirFunc));
    }
    MlirFunc *f = &b->funcs[b->func_count++];
    memset(f, 0, sizeof(*f));
    f->name = xstrdup(name);
    f->body.name = xstrdup(name);
    return f;
}

int xllvm_mlir_string_global(MlirBuilder *b, const char *decoded) {
    for (size_t i = 0; i < b->string_count; i++)
        if (strcmp(b->string_literals[i], decoded) == 0) return (int)i;
    if (b->string_count == b->string_cap) {
        b->string_cap = b->string_cap ? b->string_cap * 2 : 16;
        b->string_literals = (char **)realloc(b->string_literals, b->string_cap * sizeof(char *));
    }
    int id = (int)b->string_count++;
    b->string_literals[id] = xstrdup(decoded);
    return id;
}

int xllvm_mlir_add_global(MlirBuilder *b, const char *name, const char *mty, const char *lty) {
    for (size_t i = 0; i < b->global_count; i++)
        if (strcmp(b->globals[i].name, name) == 0) return (int)i;
    if (b->global_count == b->global_cap) {
        b->global_cap = b->global_cap ? b->global_cap * 2 : 8;
        b->globals = (MlirGlobal *)realloc(b->globals, b->global_cap * sizeof(MlirGlobal));
    }
    int id = (int)b->global_count++;
    b->globals[id].name = xstrdup(name);
    b->globals[id].mlir_ty = xstrdup(mty);
    b->globals[id].llvm_ty = xstrdup(lty);
    return id;
}

static void register_class_struct(MlirBuilder *b, ClassDecl *cd) {
    StrBuf sb; sb_init(&sb);
    sb_puts(&sb, "{ ");
    for (size_t i = 0; i < cd->field_count; i++) {
        if (i) sb_puts(&sb, ", ");
        sb_puts(&sb, llvm_ty(cd->fields[i].type));
    }
    if (cd->field_count) sb_puts(&sb, " ");
    sb_puts(&sb, "}");
    if (b->class_count == b->class_cap) {
        b->class_cap = b->class_cap ? b->class_cap * 2 : 8;
        b->class_names = (char **)realloc(b->class_names, b->class_cap * sizeof(char *));
        b->class_structs = (char **)realloc(b->class_structs, b->class_cap * sizeof(char *));
    }
    b->class_names[b->class_count] = xstrdup(cd->name);
    b->class_structs[b->class_count] = sb.buf;
    b->class_count++;
}

static void setup_function(Gen *g, MlirFunc *mf, FnLocals *locals, Type *ret,
                           int param_slot_offset) {
    g->fn = mf;
    g->locals = locals;
    g->ret_type = ret;
    g->loop_depth = 0;
    g->terminated = false;
    g->slot_ptrs = (char **)calloc(locals->count ? locals->count : 1, sizeof(char *));
    for (size_t i = 0; i < locals->count; i++) {
        char *r = emit_alloca(g, locals->slots[i].type);
        g->slot_ptrs[i] = r;
    }
    for (size_t i = 0; i < mf->param_count; i++) {
        size_t slot = i + (size_t)param_slot_offset;
        if (slot >= locals->count) break;
        emit_store(g, mf->param_names[i], g->slot_ptrs[slot], locals->slots[slot].type);
    }
    g->terminated = false;
}

static void teardown_function(Gen *g) {
    for (size_t i = 0; i < g->locals->count; i++) free(g->slot_ptrs[i]);
    free(g->slot_ptrs);
    g->slot_ptrs = NULL;
}

static void emit_default_return(Gen *g) {
    if (g->terminated) return;
    Type *rt = g->ret_type;
    char *v = NULL;
    if (rt && rt->kind != TY_VOID) v = emit_zero_value(g, rt);
    MlirOp *op = xllvm_mlir_push(g->fn, MOP_RETURN);
    if (v) {
        xllvm_mlir_op_add_arg(op, v, mlir_ty(rt), llvm_ty(rt));
        free(v);
    }
    g->terminated = true;
}

static void set_func_signature(MlirFunc *mf, char **names, Type **types, size_t n, Type *ret) {
    mf->param_count = n;
    mf->param_names = (char **)calloc(n ? n : 1, sizeof(char *));
    mf->param_tys = (char **)calloc(n ? n : 1, sizeof(char *));
    mf->param_llvm_tys = (char **)calloc(n ? n : 1, sizeof(char *));
    for (size_t i = 0; i < n; i++) {
        mf->param_names[i] = xstrdup(names[i]);
        mf->param_tys[i] = xstrdup(mlir_ty(types[i]));
        mf->param_llvm_tys[i] = xstrdup(llvm_ty(types[i]));
    }
    mf->ret_ty = xstrdup(mlir_ty(ret));
    mf->ret_llvm_ty = xstrdup(llvm_ty(ret));
}

/* Generate a constructor: allocate, zero, run the body, return `this`. */
static void gen_constructor(Gen *g, ClassDecl *cd, FnDecl *ctor, FnLocals *locals,
                            MlirFunc *mf) {
    (void)locals; (void)mf;
    long long size = class_size(cd);
    char szbuf[32]; snprintf(szbuf, sizeof(szbuf), "%lld", size);
    char *sz = emit_const_typed(g, ty_int(), szbuf);
    char *one = emit_int_const(g, 1);
    char *obj = emit_call2(g, "calloc", type_ptr(), one, ty_int(), sz, ty_int());
    free(one);
    free(sz);
    /* `this` is slot 0; declared parameters were stored into slots 1.. by
     * setup_function with a slot offset of one. */
    emit_store(g, obj, g->slot_ptrs[0], type_class(cd->name));
    gen_block_stmts(g, ctor->body);
    if (!g->terminated) {
        MlirOp *op = xllvm_mlir_push(g->fn, MOP_RETURN);
        xllvm_mlir_op_add_arg(op, obj, "!llvm.ptr", "ptr");
        g->terminated = true;
    }
    free(obj);
}

bool xllvm_mlir_build(Program *prog, SemaResult *sema, bool library, MlirBuilder *out) {
    memset(out, 0, sizeof(*out));
    for (size_t i = 0; i < prog->class_count; i++)
        register_class_struct(out, &prog->classes[i]);

    /* program globals for top-level lets */
    for (size_t i = 0; i < sema->global_count; i++) {
        Type *t = sema->globals[i].type ? sema->globals[i].type : ty_int();
        char sym[256];
        bool external = sema->globals[i].is_external;
        snprintf(sym, sizeof(sym), external ? "%s" : "g_%s", sema->globals[i].name);
        int index = xllvm_mlir_add_global(out, sym, mlir_ty(t), llvm_ty(t));
        out->globals[index].is_external = external;
    }

    Gen g; memset(&g, 0, sizeof(g));
    g.prog = prog; g.sema = sema; g.b = out;

    size_t unit_index = 0;

    /* free functions */
    for (size_t i = 0; i < prog->function_count; i++) {
        FnDecl *fn = &prog->functions[i];
        Type *ret = fn->resolved_return ? fn->resolved_return : ty_void();
        bool is_entry = !library && prog->has_user_main && strcmp(fn->name, "main") == 0;
        MlirFunc *mf = builder_add_func(out, is_entry ? "x_user_main" : fn->name);
        char **names = (char **)calloc(fn->param_count ? fn->param_count : 1, sizeof(char *));
        Type **types = (Type **)calloc(fn->param_count ? fn->param_count : 1, sizeof(Type *));
        for (size_t j = 0; j < fn->param_count; j++) {
            char buf[32]; snprintf(buf, sizeof(buf), "%%arg%zu", j);
            names[j] = xstrdup(buf);
            types[j] = fn->params[j].type;
        }
        set_func_signature(mf, names, types, fn->param_count, ret);
        for (size_t j = 0; j < fn->param_count; j++) free(names[j]);
        free(names); free(types);
        setup_function(&g, mf, &sema->units[unit_index++], ret, 0);
        if (fn->expr_body) {
            char *v = gen_expr(&g, fn->expr_body);
            if (!g.terminated) {
                v = convert_to(&g, v, fn->expr_body->type, ret);
                MlirOp *op = xllvm_mlir_push(mf, MOP_RETURN);
                if (ret->kind != TY_VOID) xllvm_mlir_op_add_arg(op, v, mlir_ty(ret), llvm_ty(ret));
                free(v);
                g.terminated = true;
            } else free(v);
        } else if (fn->body) {
            char *v = NULL;
            Type *tail_ty = gen_block_tail(&g, fn->body, &v);
            if (v && !g.terminated) {
                if (ret->kind != TY_VOID) {
                    v = convert_to(&g, v, tail_ty, ret);
                    MlirOp *op = xllvm_mlir_push(mf, MOP_RETURN);
                    xllvm_mlir_op_add_arg(op, v, mlir_ty(ret), llvm_ty(ret));
                    g.terminated = true;
                }
                free(v);
            }
            emit_default_return(&g);
        } else {
            emit_default_return(&g);
        }
        teardown_function(&g);
    }

    /* class methods and constructors */
    for (size_t ci = 0; ci < prog->class_count; ci++) {
        ClassDecl *cd = &prog->classes[ci];
        for (size_t mi = 0; mi < cd->method_count; mi++) {
            FnDecl *m = &cd->methods[mi];
            char name[256];
            snprintf(name, sizeof(name), "%s.%s", cd->name, m->name);
            Type *ret = m->is_constructor ? type_class(cd->name) :
                        (m->resolved_return ? m->resolved_return : ty_void());
            MlirFunc *mf = builder_add_func(out, name);

            size_t pcount = m->param_count + (m->is_constructor ? 0 : 1);
            char **names = (char **)calloc(pcount ? pcount : 1, sizeof(char *));
            Type **types = (Type **)calloc(pcount ? pcount : 1, sizeof(Type *));
            char namebufs[64][32];
            size_t k = 0;
            if (!m->is_constructor) {
                snprintf(namebufs[k], sizeof(namebufs[k]), "%%arg0");
                names[k] = namebufs[k];
                types[k] = type_class(cd->name);
                k++;
            }
            for (size_t j = 0; j < m->param_count; j++) {
                snprintf(namebufs[k], sizeof(namebufs[k]), "%%arg%zu", k);
                names[k] = namebufs[k];
                types[k] = m->params[j].type;
                k++;
            }
            set_func_signature(mf, names, types, pcount, ret);
            FnLocals *locals = &sema->units[unit_index++];
            free(names); free(types);

            if (m->is_constructor) {
                setup_function(&g, mf, locals, ret, 1);
                gen_constructor(&g, cd, m, locals, mf);
                teardown_function(&g);
            } else {
                setup_function(&g, mf, locals, ret, 0);
                if (m->body) {
                    char *v = NULL;
                    Type *tail_ty = gen_block_tail(&g, m->body, &v);
                    if (v && !g.terminated) {
                        if (ret->kind != TY_VOID) {
                            v = convert_to(&g, v, tail_ty, ret);
                            MlirOp *op = xllvm_mlir_push(mf, MOP_RETURN);
                            xllvm_mlir_op_add_arg(op, v, mlir_ty(ret), llvm_ty(ret));
                            g.terminated = true;
                        }
                        free(v);
                    }
                    emit_default_return(&g);
                } else if (m->expr_body) {
                    char *v = gen_expr(&g, m->expr_body);
                    if (!g.terminated) {
                        v = convert_to(&g, v, m->expr_body->type, ret);
                        MlirOp *op = xllvm_mlir_push(mf, MOP_RETURN);
                        if (ret->kind != TY_VOID) xllvm_mlir_op_add_arg(op, v, mlir_ty(ret), llvm_ty(ret));
                        free(v);
                        g.terminated = true;
                    } else free(v);
                } else emit_default_return(&g);
                teardown_function(&g);
            }
        }
    }

    /* top-level initialiser */
    if (!library) {
        MlirFunc *mf = builder_add_func(out, "x_top_level_init");
        set_func_signature(mf, NULL, NULL, 0, ty_void());
        setup_function(&g, mf, &sema->units[sema->top_unit], ty_void(), 0);
        gen_block_stmts(&g, prog->top_level);
        emit_default_return(&g);
        teardown_function(&g);
    }

    /* C entry point: runtime init, top-level init, user main */
    if (!library) {
        static char *names[2] = { "%argc", "%argv" };
        static Type *types[2];
        types[0] = ty_int(); types[1] = type_ptr();
        MlirFunc *mf = builder_add_func(out, "main");
        set_func_signature(mf, names, types, 2, ty_int());
        /* override the printed parameter types: argc is i32 */
        free(mf->param_tys[0]); free(mf->param_llvm_tys[0]);
        mf->param_tys[0] = xstrdup("i32");
        mf->param_llvm_tys[0] = xstrdup("i32");
        free(mf->ret_ty); free(mf->ret_llvm_ty);
        mf->ret_ty = xstrdup("i32");
        mf->ret_llvm_ty = xstrdup("i32");
        g.fn = mf; g.locals = NULL; g.ret_type = ty_int(); g.terminated = false;
        mf->ssa_counter = 0; mf->label_counter = 0;
        g.slot_ptrs = NULL;
        char *argc64 = emit_cast_raw(&g, "extsi", "%argc", "i32", "i32", "i64", "i64");
        emit_call2(&g, "x_runtime_init", ty_void(), argc64, ty_int(), "%argv", type_ptr());
        free(argc64);
        emit_call0(&g, "x_top_level_init", ty_void());
        char *status = NULL;
        bool main_returns_int = false;
        if (prog->has_user_main) {
            for (size_t i = 0; i < prog->function_count; i++) {
                if (strcmp(prog->functions[i].name, "main") == 0) {
                    Type *mt = prog->functions[i].resolved_return;
                    main_returns_int = mt && mt->kind == TY_INT;
                    break;
                }
            }
        }
        if (prog->has_user_main) {
            if (main_returns_int)
                status = emit_call0(&g, "x_user_main", ty_int());
            else
                emit_call0(&g, "x_user_main", ty_void());
        }
        char *ret_value = NULL;
        if (status) {
            ret_value = emit_cast_raw(&g, "trunc", status, "i64", "i64", "i32", "i32");
            free(status);
        } else {
            ret_value = xllvm_mlir_ssa(mf);
            MlirOp *cop = xllvm_mlir_push(mf, MOP_CONST);
            op_set_result(cop, ret_value);
            op_set_ty(cop, "i32", "i32");
            xllvm_mlir_op_add_arg(cop, "0", "i32", "i32");
        }
        MlirOp *op = xllvm_mlir_push(mf, MOP_RETURN);
        xllvm_mlir_op_add_arg(op, ret_value, "i32", "i32");
        free(ret_value);
        g.terminated = true;
    }

    /* register string literals for the printers */
    for (size_t fi = 0; fi < out->func_count; fi++) {
        MlirFunc *f = &out->funcs[fi];
        for (size_t oi = 0; oi < f->body.op_count; oi++) {
            MlirOp *op = &f->body.ops[oi];
            if (op->kind == MOP_STR_CONST && op->arg_count > 0)
                (void)xllvm_mlir_string_global(out, op->args[0]);
        }
    }
    return true;
}

void xllvm_mlir_builder_free(MlirBuilder *b) {
    for (size_t i = 0; i < b->func_count; i++) {
        MlirFunc *f = &b->funcs[i];
        free(f->name);
        for (size_t j = 0; j < f->param_count; j++) {
            free(f->param_names[j]); free(f->param_tys[j]); free(f->param_llvm_tys[j]);
        }
        free(f->param_names); free(f->param_tys); free(f->param_llvm_tys);
        free(f->ret_ty); free(f->ret_llvm_ty);
        free(f->body.name);
        for (size_t oi = 0; oi < f->body.op_count; oi++) {
            MlirOp *op = &f->body.ops[oi];
            free(op->result); free(op->ty); free(op->llvm_ty); free(op->op); free(op->name);
            for (size_t ai = 0; ai < op->arg_count; ai++) {
                free(op->args[ai]); free(op->arg_tys[ai]); free(op->arg_llvm_tys[ai]);
            }
            free(op->args); free(op->arg_tys); free(op->arg_llvm_tys);
        }
        free(f->body.ops);
    }
    free(b->funcs);
    for (size_t i = 0; i < b->global_count; i++) {
        free(b->globals[i].name); free(b->globals[i].mlir_ty); free(b->globals[i].llvm_ty);
    }
    free(b->globals);
    for (size_t i = 0; i < b->string_count; i++) free(b->string_literals[i]);
    free(b->string_literals);
    for (size_t i = 0; i < b->class_count; i++) { free(b->class_names[i]); free(b->class_structs[i]); }
    free(b->class_names); free(b->class_structs);
    memset(b, 0, sizeof(*b));
}

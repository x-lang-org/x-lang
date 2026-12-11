/* xllvm MLIR -> LLVM lowering: MLIR op tree -> LLVM IR text (.ll). C23.
 * This is the project's only machine-code backend. It mirrors the
 * semantics of MLIR's ConvertToLLVM passes for the supported op set:
 * memref.alloca -> alloca, arith -> LLVM arithmetic, vector values ->
 * LLVM aggregate loads/stores, cf.br -> br, llvm.getelementptr/load/store
 * for class fields, fixed arrays and the runtime XArr object:
 *
 *   XArr { i64 len; i64 cap; i64 esize; ptr data }
 */

#include "xllvm/mlir.h"
#include <stdarg.h>
#include <stdio.h>

static void sb_putf(StrBuf *sb, const char *fmt, ...) {
    char buf[2048];
    va_list ap; va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    sb_puts(sb, buf);
}

/* LLVM c"..." string escaping (hex \XX for non-printable bytes). */
static void sb_put_llvm_string(StrBuf *sb, const char *s) {
    sb_puts(sb, "c\"");
    for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
        if (*p == '"') sb_puts(sb, "\\22");
        else if (*p == '\\') sb_puts(sb, "\\5C");
        else if (*p >= 0x20 && *p < 0x7f) sb_putc(sb, (char)*p);
        else { char hex[5]; snprintf(hex, sizeof(hex), "\\%02X", *p); sb_puts(sb, hex); }
    }
    sb_puts(sb, "\\00\"");
}

static int string_id(MlirBuilder *b, const char *decoded) {
    for (size_t i = 0; i < b->string_count; i++)
        if (strcmp(b->string_literals[i], decoded) == 0) return (int)i;
    return xllvm_mlir_string_global(b, decoded);
}

/* SSA alias table: constants, null, global and function addresses are
 * used inline as operands. */
typedef struct { char *name; char *value; } Alias;
typedef struct { Alias *items; size_t count, cap; int aux; } LowerCtx;

static void alias_set(LowerCtx *ctx, const char *name, const char *value) {
    for (size_t i = 0; i < ctx->count; i++) {
        if (strcmp(ctx->items[i].name, name) == 0) {
            free(ctx->items[i].value); ctx->items[i].value = xstrdup(value); return;
        }
    }
    if (ctx->count == ctx->cap) {
        ctx->cap = ctx->cap ? ctx->cap * 2 : 64;
        ctx->items = (Alias *)realloc(ctx->items, ctx->cap * sizeof(Alias));
    }
    ctx->items[ctx->count].name = xstrdup(name);
    ctx->items[ctx->count].value = xstrdup(value);
    ctx->count++;
}

static const char *alias_get(LowerCtx *ctx, const char *name) {
    for (size_t i = 0; i < ctx->count; i++)
        if (strcmp(ctx->items[i].name, name) == 0) return ctx->items[i].value;
    return name;
}

static const char *llvm_binop(MlirOp *op) {
    const char *o = op->op;
    if (strcmp(o, "xor") == 0) return "xor";
    if (strcmp(o, "and") == 0) return "and";
    if (strcmp(o, "or") == 0) return "or";
    if (strcmp(o, "shl") == 0) return "shl";
    if (strcmp(o, "lshr") == 0) return "lshr";
    if (op->is_float) {
        if (strcmp(o, "add") == 0) return "fadd";
        if (strcmp(o, "sub") == 0) return "fsub";
        if (strcmp(o, "mul") == 0) return "fmul";
        if (strcmp(o, "div") == 0) return "fdiv";
        return "frem";
    }
    if (strcmp(o, "add") == 0) return "add";
    if (strcmp(o, "sub") == 0) return "sub";
    if (strcmp(o, "mul") == 0) return "mul";
    if (strcmp(o, "div") == 0) return "sdiv";
    return "srem";
}

static const char *llvm_fpred(const char *p) {
    if (strcmp(p, "eq") == 0) return "oeq";
    if (strcmp(p, "ne") == 0) return "one";
    if (strcmp(p, "slt") == 0) return "olt";
    if (strcmp(p, "sle") == 0) return "ole";
    if (strcmp(p, "sgt") == 0) return "ogt";
    return "oge";
}

static void lower_op(StrBuf *sb, MlirBuilder *b, MlirOp *op, LowerCtx *ctx) {
    switch (op->kind) {
    case MOP_LABEL:
        sb_putf(sb, "%s:\n", op->name);
        return;
    case MOP_ALLOCA:
        sb_putf(sb, "  %s = alloca %s\n", op->result, op->llvm_ty);
        return;
    case MOP_LOAD:
        sb_putf(sb, "  %s = load %s, ptr %s\n", op->result, op->llvm_ty,
                alias_get(ctx, op->args[0]));
        return;
    case MOP_ATOMIC_LOAD:
        sb_putf(sb, "  %s = load atomic i32, ptr %s seq_cst, align 4\n",
                op->result, alias_get(ctx, op->args[0]));
        return;
    case MOP_ATOMIC_ADD:
        sb_putf(sb, "  %s = atomicrmw add ptr %s, i32 %s seq_cst, align 4\n",
                op->result, alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        return;
    case MOP_STORE:
        sb_putf(sb, "  store %s %s, ptr %s\n", op->arg_llvm_tys[0],
                alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        return;
    case MOP_ZERO:
        sb_putf(sb, "  store %s zeroinitializer, ptr %s\n", op->llvm_ty,
                alias_get(ctx, op->args[0]));
        return;
    case MOP_CONST:
        alias_set(ctx, op->result, op->args[0]);
        return;
    case MOP_BINOP:
        sb_putf(sb, "  %s = %s %s %s, %s\n", op->result, llvm_binop(op), op->llvm_ty,
                alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        return;
    case MOP_CMP:
        if (op->is_ptr_cmp)
            sb_putf(sb, "  %s = icmp %s ptr %s, %s\n", op->result, op->op,
                    alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        else if (op->is_float)
            sb_putf(sb, "  %s = fcmp %s double %s, %s\n", op->result, llvm_fpred(op->op),
                    alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        else
            sb_putf(sb, "  %s = icmp %s %s %s, %s\n", op->result, op->op,
                    op->arg_llvm_tys[0], alias_get(ctx, op->args[0]),
                    alias_get(ctx, op->args[1]));
        return;
    case MOP_CAST: {
        const char *from = op->arg_llvm_tys[0];
        const char *to = op->llvm_ty;
        if (strcmp(op->op, "sitofp") == 0)
            sb_putf(sb, "  %s = sitofp %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "fptosi") == 0)
            sb_putf(sb, "  %s = fptosi %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "trunc") == 0)
            sb_putf(sb, "  %s = trunc %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "extsi") == 0)
            sb_putf(sb, "  %s = sext %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "zext") == 0)
            sb_putf(sb, "  %s = zext %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "bitcast") == 0)
            sb_putf(sb, "  %s = bitcast %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "ptrtoint") == 0)
            sb_putf(sb, "  %s = ptrtoint %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "inttoptr") == 0)
            sb_putf(sb, "  %s = inttoptr %s %s to %s\n", op->result, from,
                    alias_get(ctx, op->args[0]), to);
        else if (strcmp(op->op, "fneg") == 0)
            sb_putf(sb, "  %s = fneg %s %s\n", op->result, to, alias_get(ctx, op->args[0]));
        else if (strcmp(op->op, "ineg") == 0)
            sb_putf(sb, "  %s = sub i64 0, %s\n", op->result, alias_get(ctx, op->args[0]));
        else
            alias_set(ctx, op->result, alias_get(ctx, op->args[0]));
        return;
    }
    case MOP_CALL: {
        StrBuf args; sb_init(&args);
        for (size_t i = 0; i < op->arg_count; i++) {
            if (i) sb_puts(&args, ", ");
            sb_putf(&args, "%s %s", op->arg_llvm_tys[i], alias_get(ctx, op->args[i]));
        }
        bool has_result = op->result && op->result[0];
        if (op->is_variadic) {
            sb_puts(sb, "  ");
            if (has_result) sb_putf(sb, "%s = ", op->result);
            sb_putf(sb, "call %s (", op->llvm_ty);
            for (size_t i = 0; i < op->fixed_arg_count; i++)
                sb_putf(sb, "%s, ", op->arg_llvm_tys[i]);
            sb_putf(sb, "...) @%s(%s)\n", op->name, args.buf);
        } else if (op->is_indirect) {
            sb_puts(sb, "  ");
            if (has_result) sb_putf(sb, "%s = ", op->result);
            sb_putf(sb, "call %s %s(%s)\n", op->llvm_ty, alias_get(ctx, op->name), args.buf);
        } else if (has_result)
            sb_putf(sb, "  %s = call %s @%s(%s)\n", op->result, op->llvm_ty, op->name, args.buf);
        else
            sb_putf(sb, "  call %s @%s(%s)\n", op->llvm_ty, op->name, args.buf);
        sb_free(&args);
        return;
    }
    case MOP_RETURN:
        if (op->arg_count > 0)
            sb_putf(sb, "  ret %s %s\n", op->arg_llvm_tys[0], alias_get(ctx, op->args[0]));
        else
            sb_puts(sb, "  ret void\n");
        return;
    case MOP_BR:
        sb_putf(sb, "  br label %%%s\n", op->name);
        return;
    case MOP_COND_BR:
        sb_putf(sb, "  br i1 %s, label %%%s, label %%%s\n",
                alias_get(ctx, op->args[0]), op->name, op->op);
        return;
    case MOP_GLOBAL_ADDR: {
        char buf[300];
        snprintf(buf, sizeof(buf), "@%s", op->name);
        alias_set(ctx, op->result, buf);
        return;
    }
    case MOP_FUNC_ADDR: {
        char buf[300];
        snprintf(buf, sizeof(buf), "@%s", op->name);
        alias_set(ctx, op->result, buf);
        return;
    }
    case MOP_FIELD_ADDR:
        sb_putf(sb, "  %s = getelementptr inbounds %%struct.%s, ptr %s, i32 0, i32 %s\n",
                op->result, op->name, alias_get(ctx, op->args[0]), op->op);
        return;
    case MOP_ARRAY_ADDR: {
        char hp[32], data[32], off[32];
        snprintf(hp, sizeof(hp), "%%hp%d", ctx->aux);
        snprintf(data, sizeof(data), "%%data%d", ctx->aux);
        snprintf(off, sizeof(off), "%%off%d", ctx->aux);
        ctx->aux++;
        sb_putf(sb, "  %s = getelementptr inbounds i8, ptr %s, i64 24\n", hp,
                alias_get(ctx, op->args[0]));
        sb_putf(sb, "  %s = load ptr, ptr %s\n", data, hp);
        sb_putf(sb, "  %s = mul i64 %s, 8\n", off, alias_get(ctx, op->args[1]));
        sb_putf(sb, "  %s = getelementptr inbounds i8, ptr %s, i64 %s\n", op->result,
                data, off);
        return;
    }
    case MOP_FIXED_ADDR:
        sb_putf(sb, "  %s = getelementptr inbounds %s, ptr %s, i64 0, i64 %s\n",
                op->result, op->name, alias_get(ctx, op->args[0]),
                alias_get(ctx, op->args[1]));
        return;
    case MOP_STR_CONST: {
        int id = string_id(b, op->args[0]);
        char buf[32]; snprintf(buf, sizeof(buf), "@.str%d", id);
        alias_set(ctx, op->result, buf);
        return;
    }
    case MOP_STR_INDEX: {
        char p[32], c[32];
        snprintf(p, sizeof(p), "%%sp%d", ctx->aux);
        snprintf(c, sizeof(c), "%%sc%d", ctx->aux);
        ctx->aux++;
        sb_putf(sb, "  %s = getelementptr inbounds i8, ptr %s, i64 %s\n", p,
                alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        sb_putf(sb, "  %s = load i8, ptr %s\n", c, p);
        sb_putf(sb, "  %s = sext i8 %s to i64\n", op->result, c);
        return;
    }
    case MOP_ARRAY_LEN:
        sb_putf(sb, "  %s = call i64 @x_array_len(ptr %s)\n", op->result,
                alias_get(ctx, op->args[0]));
        return;
    case MOP_STR_EQ:
        sb_putf(sb, "  %s = call i64 @x_str_eq(ptr %s, ptr %s)\n", op->result,
                alias_get(ctx, op->args[0]), alias_get(ctx, op->args[1]));
        return;
    }
}

/* Signature map for external declarations gathered from call sites. */
typedef struct {
    char *name;
    char *ret;
    char **args;
    size_t arg_count;
    bool variadic;
} ExternSig;

typedef struct { ExternSig *items; size_t count, cap; } ExternMap;

static MlirFunc *find_func(MlirBuilder *b, const char *name) {
    for (size_t i = 0; i < b->func_count; i++)
        if (strcmp(b->funcs[i].name, name) == 0) return &b->funcs[i];
    return NULL;
}

static void add_sig(ExternMap *m, MlirOp *op) {
    for (size_t i = 0; i < m->count; i++)
        if (strcmp(m->items[i].name, op->name) == 0) return;
    if (m->count == m->cap) {
        m->cap = m->cap ? m->cap * 2 : 16;
        m->items = (ExternSig *)realloc(m->items, m->cap * sizeof(ExternSig));
    }
    ExternSig *s = &m->items[m->count++];
    memset(s, 0, sizeof(*s));
    s->name = xstrdup(op->name);
    s->ret = xstrdup(op->llvm_ty && op->llvm_ty[0] ? op->llvm_ty : "void");
    s->arg_count = op->fixed_arg_count;
    s->variadic = op->is_variadic;
    s->args = (char **)calloc(op->arg_count ? op->arg_count : 1, sizeof(char *));
    for (size_t i = 0; i < op->arg_count; i++) s->args[i] = xstrdup(op->arg_llvm_tys[i]);
}

char *xllvm_mlir_lower_llvm(MlirBuilder *b) {
    StrBuf sb; sb_init(&sb);
    sb_puts(&sb, "; Generated by xllvm: MLIR -> LLVM IR (only backend).\n");
    sb_puts(&sb, "; ModuleID = 'xllvm'\nsource_filename = \"xllvm\"\n\n");

    for (size_t i = 0; i < b->class_count; i++)
        sb_putf(&sb, "%%struct.%s = type %s\n", b->class_names[i], b->class_structs[i]);
    if (b->class_count) sb_putc(&sb, '\n');

    for (size_t i = 0; i < b->string_count; i++) {
        sb_putf(&sb, "@.str%zu = private unnamed_addr constant ", i);
        sb_putf(&sb, "[%zu x i8] ", strlen(b->string_literals[i]) + 1);
        sb_put_llvm_string(&sb, b->string_literals[i]);
        sb_puts(&sb, "\n");
    }
    if (b->string_count) sb_putc(&sb, '\n');

    for (size_t i = 0; i < b->global_count; i++)
        sb_putf(&sb, b->globals[i].is_external ? "@%s = external global %s\n" :
                                                "@%s = internal global %s zeroinitializer\n",
                b->globals[i].name, b->globals[i].llvm_ty);
    if (b->global_count) sb_putc(&sb, '\n');

    /* external declarations: any callee we do not define here */
    ExternMap ex; memset(&ex, 0, sizeof(ex));
    bool need_array_len = false, need_str_eq = false;
    for (size_t fi = 0; fi < b->func_count; fi++) {
        MlirFunc *f = &b->funcs[fi];
        for (size_t oi = 0; oi < f->body.op_count; oi++) {
            MlirOp *op = &f->body.ops[oi];
            if (op->kind == MOP_CALL && !op->is_indirect && !find_func(b, op->name)) add_sig(&ex, op);
            if (op->kind == MOP_ARRAY_LEN) need_array_len = true;
            if (op->kind == MOP_STR_EQ) need_str_eq = true;
        }
    }
    for (size_t i = 0; i < ex.count; i++) {
        ExternSig *s = &ex.items[i];
        sb_putf(&sb, "declare %s @%s(", s->ret, s->name);
        for (size_t j = 0; j < s->arg_count; j++) {
            if (j) sb_puts(&sb, ", ");
            sb_puts(&sb, s->args[j]);
        }
        if (s->variadic) sb_puts(&sb, ", ...");
        sb_puts(&sb, ")\n");
    }
    bool have_array_len = find_func(b, "x_array_len") != NULL;
    bool have_str_eq = find_func(b, "x_str_eq") != NULL;
    for (size_t i = 0; i < ex.count; i++) {
        if (strcmp(ex.items[i].name, "x_array_len") == 0) have_array_len = true;
        if (strcmp(ex.items[i].name, "x_str_eq") == 0) have_str_eq = true;
    }
    if (need_array_len && !have_array_len)
        sb_puts(&sb, "declare i64 @x_array_len(ptr)\n");
    if (need_str_eq && !have_str_eq)
        sb_puts(&sb, "declare i64 @x_str_eq(ptr, ptr)\n");
    if (ex.count || need_array_len || need_str_eq) sb_putc(&sb, '\n');

    for (size_t fi = 0; fi < b->func_count; fi++) {
        MlirFunc *fn = &b->funcs[fi];
        sb_putf(&sb, "define %s%s @%s(", fn->internal_linkage ? "internal " : "", fn->ret_llvm_ty, fn->name);
        for (size_t pi = 0; pi < fn->param_count; pi++) {
            if (pi) sb_puts(&sb, ", ");
            sb_putf(&sb, "%s %s", fn->param_llvm_tys[pi], fn->param_names[pi]);
        }
        sb_puts(&sb, ") {\nentry:\n");
        LowerCtx ctx; memset(&ctx, 0, sizeof(ctx));
        for (size_t oi = 0; oi < fn->body.op_count; oi++)
            lower_op(&sb, b, &fn->body.ops[oi], &ctx);
        sb_puts(&sb, "}\n\n");
        for (size_t ai = 0; ai < ctx.count; ai++) { free(ctx.items[ai].name); free(ctx.items[ai].value); }
        free(ctx.items);
    }

    for (size_t i = 0; i < ex.count; i++) {
        free(ex.items[i].name); free(ex.items[i].ret);
        for (size_t j = 0; j < ex.items[i].arg_count; j++) free(ex.items[i].args[j]);
        free(ex.items[i].args);
    }
    free(ex.items);
    return sb.buf;
}

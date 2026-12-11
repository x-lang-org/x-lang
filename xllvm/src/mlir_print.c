/* xllvm MLIR printer: MLIR op tree -> MLIR dialect text (.mlir). C23.
 * The text is meant to be inspected (and lowered by mlir-opt when LLVM
 * tooling is installed); the built-in textual lowering (mlir_lower.c) is
 * the default backend and produces the LLVM IR consumed by the driver.
 */

#include "xllvm/mlir.h"
#include <stdio.h>

static void sb_putf(StrBuf *sb, const char *fmt, ...) {
    char buf[2048];
    va_list ap; va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    sb_puts(sb, buf);
}

/* MLIR string escaping: hex escapes for anything non-printable. */
static void sb_put_mlir_string(StrBuf *sb, const char *s) {
    sb_putc(sb, '"');
    for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
        if (*p == '"' || *p == '\\') { sb_putc(sb, '\\'); sb_putc(sb, (char)*p); }
        else if (*p >= 0x20 && *p < 0x7f) sb_putc(sb, (char)*p);
        else { char hex[5]; snprintf(hex, sizeof(hex), "\\%02X", *p); sb_puts(sb, hex); }
    }
    sb_putc(sb, '"');
}

static int string_id(MlirBuilder *b, const char *decoded) {
    for (size_t i = 0; i < b->string_count; i++)
        if (strcmp(b->string_literals[i], decoded) == 0) return (int)i;
    return xllvm_mlir_string_global(b, decoded);
}

static const char *binop_mlir(MlirOp *op) {
    const char *o = op->op;
    if (strcmp(o, "xor") == 0) return "xori";
    if (strcmp(o, "and") == 0) return "andi";
    if (strcmp(o, "or") == 0) return "ori";
    if (strcmp(o, "shl") == 0) return "shli";
    if (strcmp(o, "lshr") == 0) return "shrui";
    if (op->is_float) {
        if (strcmp(o, "add") == 0) return "addf";
        if (strcmp(o, "sub") == 0) return "subf";
        if (strcmp(o, "mul") == 0) return "mulf";
        if (strcmp(o, "div") == 0) return "divf";
        return "remf";
    }
    if (strcmp(o, "add") == 0) return "addi";
    if (strcmp(o, "sub") == 0) return "subi";
    if (strcmp(o, "mul") == 0) return "muli";
    if (strcmp(o, "div") == 0) return "divsi";
    return "remsi";
}

static const char *fpred_mlir(const char *p) {
    if (strcmp(p, "eq") == 0) return "oeq";
    if (strcmp(p, "ne") == 0) return "one";
    if (strcmp(p, "slt") == 0) return "olt";
    if (strcmp(p, "sle") == 0) return "ole";
    if (strcmp(p, "sgt") == 0) return "ogt";
    return "oge";
}

static void print_op(StrBuf *sb, MlirBuilder *b, MlirOp *op, int *aux) {
    switch (op->kind) {
    case MOP_LABEL:
        sb_putf(sb, "^%s:\n", op->name);
        return;
    case MOP_ALLOCA:
        sb_putf(sb, "  %s = memref.alloca() : memref<%s>\n", op->result, op->ty);
        return;
    case MOP_LOAD:
        sb_putf(sb, "  %s = memref.load %s[] : memref<%s>\n", op->result, op->args[0], op->ty);
        return;
    case MOP_ATOMIC_LOAD:
        sb_putf(sb, "  %s = llvm.load %s atomic seq_cst {alignment = 4 : i64} : !llvm.ptr -> i32\n",
                op->result, op->args[0]);
        return;
    case MOP_ATOMIC_ADD:
        sb_putf(sb, "  %s = llvm.atomicrmw add %s, %s seq_cst : !llvm.ptr, i32\n",
                op->result, op->args[0], op->args[1]);
        return;
    case MOP_STORE:
        sb_putf(sb, "  memref.store %s, %s[] : memref<%s>\n", op->args[0], op->args[1], op->arg_tys[0]);
        return;
    case MOP_ZERO:
        sb_putf(sb, "  memref.store zeroinitializer, %s[] : memref<%s>\n", op->args[0], op->ty);
        return;
    case MOP_CONST:
        if (strcmp(op->args[0], "null") == 0) {
            sb_putf(sb, "  %s = llvm.mlir.null : !llvm.ptr\n", op->result);
        } else if (strcmp(op->args[0], "zeroinitializer") == 0) {
            sb_putf(sb, "  %s = llvm.mlir.zero : %s\n", op->result, op->ty);
        } else if (strcmp(op->ty, "f64") == 0) {
            char lit[64]; snprintf(lit, sizeof(lit), "%s", op->args[0]);
            if (!strchr(lit, '.') && !strchr(lit, 'e') && !strchr(lit, 'E')) strcat(lit, ".0");
            sb_putf(sb, "  %s = arith.constant %s : f64\n", op->result, lit);
        } else {
            sb_putf(sb, "  %s = arith.constant %s : %s\n", op->result, op->args[0], op->ty);
        }
        return;
    case MOP_BINOP:
        sb_putf(sb, "  %s = arith.%s %s, %s : %s\n", op->result, binop_mlir(op),
                op->args[0], op->args[1], op->ty);
        return;
    case MOP_CMP:
        if (op->is_ptr_cmp)
            sb_putf(sb, "  %s = llvm.icmp \"%s\" %s, %s : !llvm.ptr\n", op->result, op->op, op->args[0], op->args[1]);
        else if (op->is_float)
            sb_putf(sb, "  %s = arith.cmpf %s %s, %s : f64\n", op->result, fpred_mlir(op->op), op->args[0], op->args[1]);
        else
            sb_putf(sb, "  %s = arith.cmpi %s %s, %s : %s\n", op->result, op->op,
                    op->args[0], op->args[1], op->arg_tys[0]);
        return;
    case MOP_CAST: {
        const char *from = op->arg_tys[0];
        const char *to = op->ty;
        if (strcmp(op->op, "sitofp") == 0) sb_putf(sb, "  %s = arith.sitofp %s : %s to %s\n", op->result, op->args[0], from, to);
        else if (strcmp(op->op, "fptosi") == 0) sb_putf(sb, "  %s = arith.fptosi %s : %s to %s\n", op->result, op->args[0], from, to);
        else if (strcmp(op->op, "bitcast") == 0)
            sb_putf(sb, "  %s = arith.bitcast %s : %s to %s\n", op->result, op->args[0], from, to);
        else if (strcmp(op->op, "ptrtoint") == 0 || strcmp(op->op, "inttoptr") == 0)
            sb_putf(sb, "  %s = llvm.%s %s : %s to %s\n", op->result, op->op, op->args[0], from, to);
        else if (strcmp(op->op, "trunc") == 0) sb_putf(sb, "  %s = arith.trunci %s : %s to %s\n", op->result, op->args[0], from, to);
        else if (strcmp(op->op, "extsi") == 0) sb_putf(sb, "  %s = arith.extsi %s : %s to %s\n", op->result, op->args[0], from, to);
        else if (strcmp(op->op, "zext") == 0) sb_putf(sb, "  %s = arith.extui %s : %s to %s\n", op->result, op->args[0], from, to);
        else if (strcmp(op->op, "fneg") == 0) sb_putf(sb, "  %s = arith.negf %s : %s\n", op->result, op->args[0], to);
        else if (strcmp(op->op, "ineg") == 0) sb_putf(sb, "  %s = arith.subi %s, %s : i64\n", op->result, op->args[0], op->args[0]);
        else sb_putf(sb, "  // cast %s %s : %s to %s\n", op->op, op->args[0], from, to);
        return;
    }
    case MOP_CALL: {
        StrBuf args; sb_init(&args);
        for (size_t i = 0; i < op->arg_count; i++) {
            if (i) sb_puts(&args, ", ");
            sb_puts(&args, op->args[i]);
        }
        StrBuf tys; sb_init(&tys);
        for (size_t i = 0; i < op->arg_count; i++) {
            if (i) sb_puts(&tys, ", ");
            sb_puts(&tys, op->arg_tys[i]);
        }
        bool has_result = op->result && op->result[0];
        const char *ret = has_result ? op->ty : "()";
        const char *dialect = op->is_variadic ? "llvm.call" : "func.call";
        if (op->is_indirect) {
            sb_puts(sb, "  ");
            if (has_result) sb_putf(sb, "%s = ", op->result);
            sb_putf(sb, "llvm.call %s(%s) : !llvm.ptr, (%s) -> %s\n",
                    op->name, args.buf, tys.buf, ret);
        } else if (has_result)
            sb_putf(sb, "  %s = %s @%s(%s) : (%s) -> %s\n", op->result, dialect, op->name,
                    args.buf, tys.buf, ret);
        else
            sb_putf(sb, "  %s @%s(%s) : (%s) -> %s\n", dialect, op->name, args.buf, tys.buf, ret);
        sb_free(&args); sb_free(&tys);
        return;
    }
    case MOP_RETURN:
        if (op->arg_count > 0) sb_putf(sb, "  func.return %s : %s\n", op->args[0], op->arg_tys[0]);
        else sb_puts(sb, "  func.return\n");
        return;
    case MOP_BR:
        sb_putf(sb, "  cf.br ^%s\n", op->name);
        return;
    case MOP_COND_BR:
        sb_putf(sb, "  cf.cond_br %s, ^%s, ^%s\n", op->args[0], op->name, op->op);
        return;
    case MOP_GLOBAL_ADDR:
        sb_putf(sb, "  %s = llvm.mlir.addressof @%s : !llvm.ptr\n", op->result, op->name);
        return;
    case MOP_FUNC_ADDR:
        sb_putf(sb, "  %s = llvm.mlir.addressof @%s : !llvm.ptr\n", op->result, op->name);
        return;
    case MOP_FIELD_ADDR: {
        char gep[32], c0[32], ci[32];
        snprintf(gep, sizeof(gep), "%%gep%d", (*aux)++);
        snprintf(c0, sizeof(c0), "%%c0_%d", *aux);
        snprintf(ci, sizeof(ci), "%%cf_%d", *aux);
        sb_putf(sb, "  %s = arith.constant 0 : i32\n", c0);
        sb_putf(sb, "  %s = arith.constant %s : i32\n", ci, op->op);
        sb_putf(sb, "  %s = llvm.getelementptr %s[%s, %s] : (!llvm.ptr, i32, i32) -> !llvm.ptr\n",
                op->result, op->args[0], c0, ci);
        return;
    }
    case MOP_ARRAY_ADDR: {
        char hp[32], data[32];
        snprintf(hp, sizeof(hp), "%%hp%d", (*aux)++);
        snprintf(data, sizeof(data), "%%data%d", *aux);
        sb_putf(sb, "  %s = llvm.getelementptr %s[24] : (!llvm.ptr, i64) -> !llvm.ptr\n", hp, op->args[0]);
        sb_putf(sb, "  %s = llvm.load %s : !llvm.ptr\n", data, hp);
        sb_putf(sb, "  %s = llvm.getelementptr %s[%s] : (!llvm.ptr, i64) -> !llvm.ptr\n",
                op->result, data, op->args[1]);
        return;
    }
    case MOP_FIXED_ADDR: {
        char c0[32];
        snprintf(c0, sizeof(c0), "%%c0_%d", (*aux)++);
        sb_putf(sb, "  %s = arith.constant 0 : i64\n", c0);
        sb_putf(sb, "  %s = llvm.getelementptr %s[%s, %s] : (!llvm.ptr, i64, i64) -> !llvm.ptr\n",
                op->result, op->args[0], c0, op->args[1]);
        return;
    }
    case MOP_STR_CONST: {
        int id = string_id(b, op->args[0]);
        sb_putf(sb, "  %s = llvm.mlir.addressof @.str%d : !llvm.ptr\n", op->result, id);
        return;
    }
    case MOP_STR_INDEX: {
        char p[32], c[32];
        snprintf(p, sizeof(p), "%%sp%d", (*aux)++);
        snprintf(c, sizeof(c), "%%sc%d", *aux);
        sb_putf(sb, "  %s = llvm.getelementptr %s[%s] : (!llvm.ptr, i64) -> !llvm.ptr\n",
                p, op->args[0], op->args[1]);
        sb_putf(sb, "  %s = llvm.load %s : i8\n", c, p);
        sb_putf(sb, "  %s = arith.extsi %s : i8 to i64\n", op->result, c);
        return;
    }
    case MOP_ARRAY_LEN:
        sb_putf(sb, "  %s = func.call @x_array_len(%s) : (!llvm.ptr) -> i64\n", op->result, op->args[0]);
        return;
    case MOP_STR_EQ:
        sb_putf(sb, "  %s = func.call @x_str_eq(%s, %s) : (!llvm.ptr, !llvm.ptr) -> i64\n",
                op->result, op->args[0], op->args[1]);
        return;
    }
}

typedef struct { char *name; char *ret; char **args; size_t count; bool variadic; } PSig;
typedef struct { PSig *items; size_t count, cap; } PSigMap;

static MlirFunc *find_func(MlirBuilder *b, const char *name) {
    for (size_t i = 0; i < b->func_count; i++)
        if (strcmp(b->funcs[i].name, name) == 0) return &b->funcs[i];
    return NULL;
}

static void add_psig(PSigMap *m, MlirOp *op) {
    for (size_t i = 0; i < m->count; i++)
        if (strcmp(m->items[i].name, op->name) == 0) return;
    if (m->count == m->cap) {
        m->cap = m->cap ? m->cap * 2 : 16;
        m->items = (PSig *)realloc(m->items, m->cap * sizeof(PSig));
    }
    PSig *s = &m->items[m->count++];
    memset(s, 0, sizeof(*s));
    s->name = xstrdup(op->name);
    s->ret = xstrdup(op->result && op->result[0] ? op->ty : "()");
    s->count = op->fixed_arg_count;
    s->args = (char **)calloc(op->arg_count ? op->arg_count : 1, sizeof(char *));
    for (size_t i = 0; i < op->arg_count; i++) s->args[i] = xstrdup(op->arg_tys[i]);
    s->variadic = op->is_variadic;
}

char *xllvm_mlir_print(MlirBuilder *b) {
    StrBuf sb; sb_init(&sb);
    sb_puts(&sb, "// Generated by xllvm (C23 frontend -> MLIR -> LLVM).\n");
    sb_puts(&sb, "// Dialects: func, arith, memref, vector, cf, llvm.\n\n");

    for (size_t i = 0; i < b->class_count; i++)
        sb_putf(&sb, "// %%struct.%s = %s\n", b->class_names[i], b->class_structs[i]);
    if (b->class_count) sb_putc(&sb, '\n');

    for (size_t i = 0; i < b->string_count; i++) {
        sb_putf(&sb, "llvm.mlir.global internal constant @.str%zu() {\n  ^bb0:\n    llvm.mlir.constant(", i);
        sb_put_mlir_string(&sb, b->string_literals[i]);
        sb_puts(&sb, ")\n}\n");
    }
    if (b->string_count) sb_putc(&sb, '\n');

    for (size_t i = 0; i < b->global_count; i++)
        sb_putf(&sb, b->globals[i].is_external ? "llvm.mlir.global external @%s() : %s\n" :
                                                "llvm.mlir.global internal @%s : %s\n",
                b->globals[i].name, b->globals[i].mlir_ty);
    if (b->global_count) sb_putc(&sb, '\n');

    PSigMap ex; memset(&ex, 0, sizeof(ex));
    for (size_t fi = 0; fi < b->func_count; fi++) {
        MlirFunc *f = &b->funcs[fi];
        for (size_t oi = 0; oi < f->body.op_count; oi++) {
            MlirOp *op = &f->body.ops[oi];
            if (op->kind == MOP_CALL && !op->is_indirect && !find_func(b, op->name)) add_psig(&ex, op);
        }
    }
    for (size_t i = 0; i < ex.count; i++) {
        PSig *s = &ex.items[i];
        sb_putf(&sb, "func.func private @%s(", s->name);
        for (size_t j = 0; j < s->count; j++) {
            if (j) sb_puts(&sb, ", ");
            sb_puts(&sb, s->args[j]);
        }
        if (s->variadic) sb_puts(&sb, ", ...");
        sb_putf(&sb, ") -> %s\n", s->ret);
    }
    if (ex.count) sb_putc(&sb, '\n');

    for (size_t fi = 0; fi < b->func_count; fi++) {
        MlirFunc *fn = &b->funcs[fi];
        sb_putf(&sb, "func.func %s@%s(", fn->internal_linkage ? "private " : "", fn->name);
        for (size_t pi = 0; pi < fn->param_count; pi++) {
            if (pi) sb_puts(&sb, ", ");
            sb_putf(&sb, "%s: %s", fn->param_names[pi], fn->param_tys[pi]);
        }
        sb_putf(&sb, ") -> %s {\n", fn->ret_ty);
        int aux = 0;
        for (size_t oi = 0; oi < fn->body.op_count; oi++)
            print_op(&sb, b, &fn->body.ops[oi], &aux);
        sb_puts(&sb, "}\n\n");
    }
    for (size_t i = 0; i < ex.count; i++) {
        free(ex.items[i].name); free(ex.items[i].ret);
        for (size_t j = 0; j < ex.items[i].count; j++) free(ex.items[i].args[j]);
        free(ex.items[i].args);
    }
    free(ex.items);
    return sb.buf;
}

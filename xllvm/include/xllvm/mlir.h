#ifndef XLLVM_MLIR_H
#define XLLVM_MLIR_H

#include <stdarg.h>
#include "xllvm/common.h"
#include "xllvm/ast.h"
#include "xllvm/sema.h"

/*
 * MLIR-layer IR for the xllvm parallel compiler.
 *
 * The C23 frontend lowers the typed X AST to this small MLIR-oriented
 * operation tree. It mirrors the MLIR dialects used by the LLVM backend:
 *   func.func / func.call / func.return   (func dialect)
 *   arith.constant / arith.addi / ...     (arith dialect)
 *   memref.alloca / load / store / dim    (memref dialect)
 *   vector<...> for fixed arrays          (vector dialect)
 *   cf.br / cf.cond_br                    (control-flow dialect)
 *   llvm.getelementptr / llvm.load/store  (llvm dialect)
 *   llvm.mlir.global / llvm.mlir.addressof
 *
 * Two consumers read the same tree:
 *   - mlir_print.c  prints MLIR dialect text (.mlir), which mlir-opt can
 *     verify/lower when LLVM tooling is installed;
 *   - mlir_lower.c  lowers the tree to LLVM IR text (.ll), the project's
 *     only machine-code backend, mirroring MLIR's ConvertToLLVM pass
 *     semantics for the supported op set.
 */

typedef enum {
    MOP_LABEL,        /* name = block label (without '^') */
    MOP_ALLOCA,       /* result = slot ptr; llvm_ty = allocated element type */
    MOP_LOAD,         /* result = load(arg0) : llvm_ty */
    MOP_ATOMIC_LOAD,  /* i32 load from an atomic address */
    MOP_ATOMIC_ADD,   /* old i32 = atomic add(ptr, delta) */
    MOP_STORE,        /* store(arg0 value -> arg1 ptr) : arg_llvm_tys[0] */
    MOP_ZERO,         /* store zeroinitializer -> arg0 ptr : llvm_ty */
    MOP_CONST,        /* result = constant arg0; llvm_ty = type */
    MOP_BINOP,        /* result = binop extra(arg0,arg1); is_float picks f-ops */
    MOP_CMP,          /* result = cmp extra(arg0,arg1); is_float/is_ptr_cmp */
    MOP_CAST,         /* result = cast extra(arg0); sitofp|fptosi|trunc|extsi|zext */
    MOP_CALL,         /* result = call name(args); is_variadic marks printf */
    MOP_RETURN,       /* return arg0 (may be absent) */
    MOP_BR,           /* cf.br ^name */
    MOP_COND_BR,      /* cf.cond_br arg0, ^name, ^op */
    MOP_GLOBAL_ADDR,  /* result aliases address of global name */
    MOP_FUNC_ADDR,    /* result aliases address of function name */
    MOP_FIELD_ADDR,   /* result = gep %struct.name[0, op] (obj = arg0) */
    MOP_ARRAY_ADDR,   /* result = data(arg0) + arg1*8 (runtime XArr object) */
    MOP_FIXED_ADDR,   /* result = gep name[0, arg1] (arg0 = ptr to array) */
    MOP_STR_CONST,    /* result aliases address of string global arg0 */
    MOP_STR_INDEX,    /* result = sext(load i8)(arg0 + arg1) : i64 */
    MOP_ARRAY_LEN,    /* result = runtime array length (arg0 XArr*) */
    MOP_STR_EQ,       /* result = runtime string equality : i64 */
} MlirOpKind;

typedef struct {
    MlirOpKind kind;
    char *result;      /* SSA name with '%' prefix, or "" for void ops */
    char *ty;          /* MLIR type of result / value */
    char *llvm_ty;     /* LLVM type of result / value */
    char *op;          /* binop/cmp/cast/predicate/field index/label detail */
    char *name;        /* callee, class, global or target label */
    bool is_float;
    bool is_ptr_cmp;
    bool is_variadic;
    size_t fixed_arg_count;
    bool is_indirect;
    char **args;       /* operand SSA names / literals */
    char **arg_tys;    /* MLIR types parallel to args */
    char **arg_llvm_tys;
    size_t arg_count;
} MlirOp;

typedef struct {
    char *name;
    MlirOp *ops;
    size_t op_count;
    size_t op_cap;
} MlirBlock;

typedef struct {
    char *name;           /* e.g. "add" (without '@') */
    char **param_names;   /* "%arg0", ... */
    char **param_tys;     /* MLIR types */
    char **param_llvm_tys;
    size_t param_count;
    char *ret_ty;         /* MLIR return type */
    char *ret_llvm_ty;    /* LLVM return type, "void" for void */
    int ssa_counter;
    int label_counter;
    bool internal_linkage;
    MlirBlock body;       /* single entry block; labels/branches inside */
} MlirFunc;

/* One program-level global (top-level `let`). */
typedef struct {
    char *name;      /* symbol, without '@' */
    char *mlir_ty;
    char *llvm_ty;
    bool is_external;
} MlirGlobal;

/* A module under construction. */
typedef struct {
    MlirFunc *funcs;
    size_t func_count;
    size_t func_cap;
    MlirGlobal *globals;
    size_t global_count;
    size_t global_cap;
    char **string_literals;   /* decoded contents, index = global id */
    size_t string_count;
    size_t string_cap;
    char **class_names;       /* struct types to declare, in order */
    char **class_structs;     /* LLVM struct body per class, parallel */
    size_t class_count;
    size_t class_cap;
} MlirBuilder;

/* Lower the whole program (typed AST + sema) to the MLIR op tree. */
bool xllvm_mlir_build(Program *prog, SemaResult *sema, bool library, MlirBuilder *out);
void xllvm_mlir_builder_free(MlirBuilder *b);

/* Print the op tree as MLIR dialect text. */
char *xllvm_mlir_print(MlirBuilder *b);
/* Lower the op tree to LLVM IR text (the only backend). */
char *xllvm_mlir_lower_llvm(MlirBuilder *b);

MlirOp *xllvm_mlir_push(MlirFunc *fn, MlirOpKind kind);
char *xllvm_mlir_ssa(MlirFunc *fn);        /* fresh "%tN" name */
void xllvm_mlir_op_add_arg(MlirOp *op, const char *arg, const char *ty, const char *llvm_ty);
int xllvm_mlir_string_global(MlirBuilder *b, const char *decoded);
int xllvm_mlir_add_global(MlirBuilder *b, const char *name, const char *mlir_ty,
                          const char *llvm_ty);

#endif /* XLLVM_MLIR_H */

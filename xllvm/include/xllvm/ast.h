#ifndef XLLVM_AST_H
#define XLLVM_AST_H

#include "xllvm/common.h"
#include "xllvm/lexer.h"

/* ---------- expressions ---------- */

typedef enum {
    EX_INT, EX_FLOAT, EX_BOOL, EX_STRING, EX_NULL,
    EX_VAR,            /* name; sema fills slot / global / const substitution */
    EX_CALL,           /* name is callee; c is the method receiver (or NULL) */
    EX_BINOP,          /* op: "+" "-" "*" "/" "%" "==" "!=" "<" "<=" ">" ">="
                              "&&" "||" "&" "|" "^" "<<" ">>" */
    EX_UNOP,           /* op: "-", "!", "~" */
    EX_CAST,           /* value as type (cast_to) */
    EX_IF,
    EX_INDEX,          /* base[index] */
    EX_FIELD,          /* base.field_name */
    EX_ARRAY_LIT,      /* elements[]; fixed = fixed-size literal */
    EX_RANGE,
    EX_MATCH,          /* match scrutinee / `when scrutinee is` arms */
} ExprKind;

/* One arm of a match / when-is expression. */
typedef struct {
    bool wildcard;      /* pattern is `_` */
    char *enum_name;    /* optional qualifier: `TreeOption` in TreeOption.Some(x) */
    char *variant;      /* variant name: Some, None, Ok, Err, ... */
    char *binding;      /* payload binding name, NULL or "_" for none */
    struct Stmt *body;  /* block (expression arms are wrapped in ST_EXPR) */
    /* sema */
    int tag;            /* variant tag to test, -1 for a wildcard */
    int slot;           /* binding local slot, -1 when unused */
    Type *binding_type; /* type stored into the binding slot */
} MatchArm;

typedef struct Expr Expr;
typedef struct Stmt Stmt;

struct Expr {
    ExprKind kind;
    int line;
    char *text;
    char *name;          /* EX_CALL callee */
    bool flag;           /* EX_BOOL value; EX_RANGE inclusive */
    Expr *a;
    Expr *b;
    Expr *c;             /* EX_CALL method receiver */
    Type *cast_to;       /* EX_CAST */
    Stmt *then_block;
    Stmt *else_block;
    Expr **elements;
    size_t elem_count;
    Expr **args;
    size_t arg_count;
    MatchArm *arms;      /* EX_MATCH */
    size_t arm_count;
    char *qualifier;     /* EX_CALL: `TreeOption` in TreeOption.Some(x) */
    /* sema */
    Type *type;
    int slot;            /* EX_VAR local/param slot, -1 otherwise */
    bool is_global;      /* EX_VAR: top-level global slot index in slot */
    int field_index;
    char *builtin;       /* resolved builtin/mangled callee or NULL */
    bool is_variant;     /* enum constructor or bare variant value */
    int enum_tag;
    char *enum_name;
};

typedef enum {
    ST_BLOCK,
    ST_LET,              /* name, declared_type (may be NULL), init (may be NULL) */
    ST_ASSIGN,           /* target, op, value */
    ST_EXPR,
    ST_IF,
    ST_WHILE,
    ST_LOOP,
    ST_FOR,
    ST_RETURN,
    ST_BREAK,
    ST_CONTINUE,
} StmtKind;

struct Stmt {
    StmtKind kind;
    int line;
    char *name;
    Type *declared_type;
    bool mutable_flag;
    Expr *target;
    Expr *value;
    Expr *cond;
    Expr *iterable;
    Stmt *body;
    Stmt *then_block;
    Stmt *else_block;
    Stmt **stmts;
    size_t stmt_count;
    /* sema */
    Type *type;
    int slot;
    bool is_global;
    int range_inclusive;
};

/* ---------- declarations ---------- */

typedef struct {
    char *name;
    Type *type;
} Param;

typedef struct {
    char *name;
    Type *return_type;
    Param *params;
    size_t param_count;
    Stmt *body;
    Expr *expr_body;
    bool is_constructor;
    char *class_name;     /* owning class for methods, NULL for free functions */
    Type *resolved_return;
} FnDecl;

typedef struct {
    char *name;
    Type *type;
} FieldDecl;

typedef struct {
    char *name;
    FieldDecl *fields;
    size_t field_count;
    FnDecl *methods;
    size_t method_count;
    bool is_struct;       /* `struct` (value aggregate) vs `class` (heap object) */
} ClassDecl;

typedef struct {
    char *name;
    Param *params;
    size_t param_count;
    Type *return_type;
    bool is_variable;
} ExternDecl;

typedef struct {
    char *name;
    Expr *value;
    Type *type;
} ConstDecl;

/* `enum Name { Variant Variant(T) }`; tag = declaration order. */
typedef struct {
    char *name;
    char **variants;
    Type **variant_types;  /* optional payload type per variant (may be NULL) */
    size_t variant_count;
} EnumDecl;

typedef struct {
    ClassDecl *classes;
    size_t class_count;
    EnumDecl *enums;
    size_t enum_count;
    FnDecl *functions;
    size_t function_count;
    ExternDecl *externs;
    size_t extern_count;
    ConstDecl *consts;
    size_t const_count;
    char **imports;
    size_t import_count;
    Stmt *top_level;
    bool has_user_main;
} Program;

Program *xllvm_parse(TokenStream *ts);
void xllvm_program_free(Program *p);
Expr *xllvm_expr_new(ExprKind kind, int line);
Stmt *xllvm_stmt_new(StmtKind kind, int line);
Expr *xllvm_expr_clone(Expr *e);
Type *xllvm_type_clone(Type *t);
void xllvm_const_substitute(Program *prog, Expr **e);

#endif /* XLLVM_AST_H */

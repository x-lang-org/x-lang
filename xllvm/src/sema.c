/* xllvm sema: name resolution, type annotation and slot allocation.
 *
 * Covers the subset used by the Benchmarks Game programs and the voxel
 * kernels: classes with constructors and methods, module constants,
 * extern C functions, dynamic/fixed arrays, casts and keyword operators.
 *
 * Code units (the order MLIR generation must follow):
 *   1. free functions, in declaration order
 *   2. class methods, class by class
 *   3. the top-level initialiser (globals are assigned there)
 */

#include "xllvm/sema.h"

/* ---------- standard-library package registry ---------- */

#define XLLVM_STDLIB_MAX 64

static char *stdlib_packages[XLLVM_STDLIB_MAX];
static size_t stdlib_package_count;

void xllvm_stdlib_add_package(const char *name) {
    if (!name || !*name) return;
    if (xllvm_stdlib_is_package(name)) return;
    if (stdlib_package_count >= XLLVM_STDLIB_MAX) return;
    stdlib_packages[stdlib_package_count++] = xstrdup(name);
}

bool xllvm_stdlib_is_package(const char *name) {
    if (!name) return false;
    for (size_t i = 0; i < stdlib_package_count; i++)
        if (strcmp(stdlib_packages[i], name) == 0) return true;
    return false;
}

/* ---------- declaration lookup ---------- */

ClassDecl *xllvm_find_class(Program *prog, const char *name) {
    for (size_t i = 0; i < prog->class_count; i++)
        if (strcmp(prog->classes[i].name, name) == 0) return &prog->classes[i];
    return NULL;
}

FnDecl *xllvm_find_function(Program *prog, const char *name) {
    for (size_t i = 0; i < prog->function_count; i++)
        if (strcmp(prog->functions[i].name, name) == 0) return &prog->functions[i];
    return NULL;
}

ExternDecl *xllvm_find_extern(Program *prog, const char *name) {
    for (size_t i = 0; i < prog->extern_count; i++)
        if (!prog->externs[i].is_variable && strcmp(prog->externs[i].name, name) == 0) return &prog->externs[i];
    return NULL;
}

FnDecl *xllvm_find_method(ClassDecl *cd, const char *name) {
    for (size_t i = 0; i < cd->method_count; i++)
        if (strcmp(cd->methods[i].name, name) == 0) return &cd->methods[i];
    return NULL;
}

EnumDecl *xllvm_find_enum(Program *prog, const char *name) {
    for (size_t i = 0; i < prog->enum_count; i++)
        if (strcmp(prog->enums[i].name, name) == 0) return &prog->enums[i];
    return NULL;
}

int xllvm_enum_variant(EnumDecl *ed, const char *name) {
    if (!ed) return -1;
    for (size_t i = 0; i < ed->variant_count; i++)
        if (strcmp(ed->variants[i], name) == 0) return (int)i;
    return -1;
}

/* Payload type shared by the variants of an enum (first declared one). */
static Type *enum_payload_type(EnumDecl *ed) {
    if (!ed) return NULL;
    for (size_t i = 0; i < ed->variant_count; i++)
        if (ed->variant_types[i]) return ed->variant_types[i];
    return NULL;
}

/* Builtin sum types used by std.io / std.map and the benchmarks. */
static bool is_builtin_sum(const char *name) {
    return strcmp(name, "Option") == 0 || strcmp(name, "Result") == 0;
}

int xllvm_global_index(SemaResult *r, const char *name) {
    for (size_t i = 0; i < r->global_count; i++)
        if (strcmp(r->globals[i].name, name) == 0) return (int)i;
    return -1;
}

/* ---------- scope ---------- */

typedef struct Binding {
    char *name;
    Type *type;
    int slot;
    bool mutable_flag;
    struct Binding *next;
} Binding;

typedef struct {
    Program *prog;
    const char *filename;
    SemaResult *results;
    bool failed;
    Binding *scopes;
    FnLocals *locals;
    Type *current_return;
    bool check_return;
    int loop_depth;
    int const_depth;
} Sema;

static void sema_error(Sema *s, int line, const char *msg, const char *detail) {
    fprintf(stderr, "%s:%d: error: %s", s->filename, line, msg);
    if (detail) fprintf(stderr, " '%s'", detail);
    fprintf(stderr, "\n");
    s->failed = true;
}

static int add_local(Sema *s, const char *name, Type *type, bool mut, bool is_param) {
    FnLocals *l = s->locals;
    if (l->count == l->cap) {
        l->cap = l->cap ? l->cap * 2 : 16;
        l->slots = (LocalSlot *)realloc(l->slots, l->cap * sizeof(LocalSlot));
    }
    int slot = (int)l->count++;
    l->slots[slot].name = xstrdup(name);
    l->slots[slot].type = type;
    l->slots[slot].mutable_flag = mut;
    l->slots[slot].is_param = is_param;
    l->slots[slot].is_global = false;
    l->slots[slot].global_index = -1;
    return slot;
}

static void push_binding(Sema *s, const char *name, Type *type, int slot, bool mut) {
    Binding *b = (Binding *)calloc(1, sizeof(Binding));
    b->name = xstrdup(name);
    b->type = type;
    b->slot = slot;
    b->mutable_flag = mut;
    b->next = s->scopes;
    s->scopes = b;
}

static void pop_to(Sema *s, int keep_slots) {
    while (s->scopes && s->scopes->slot >= keep_slots) {
        Binding *dead = s->scopes;
        s->scopes = dead->next;
        free(dead->name);
        free(dead);
    }
}

static void pop_all(Sema *s) { pop_to(s, 0); }

static Binding *lookup(Sema *s, const char *name) {
    for (Binding *b = s->scopes; b; b = b->next)
        if (strcmp(b->name, name) == 0) return b;
    return NULL;
}

static ConstDecl *find_const(Program *prog, const char *name) {
    for (size_t i = 0; i < prog->const_count; i++)
        if (strcmp(prog->consts[i].name, name) == 0) return &prog->consts[i];
    return NULL;
}

/* ---------- builtin table ---------- */

static bool is_builtin_name(const char *n) {
    static const char *names[] = {
        "address_of", "atomic_load_i32", "atomic_fetch_add_i32", "println", "print", "printf", "snprintf", "put_char", "sqrt", "fabs", "exp",
        "log", "pow", "cos", "sin",
        "array_filled_int", "array_filled_double", "array_filled_ptr",
        "array_length", "argument_count", "argument", "atoi", "atof",
        "string_length", "to_string", "to_string_u32", "format_float", "now_ns",
        "x_list_get_int_unchecked", "x_list_get_double_unchecked",
        "x_list_set_int_unchecked", "x_list_set_double_unchecked",
        NULL,
    };
    for (int i = 0; names[i]; i++)
        if (strcmp(n, names[i]) == 0) return true;
    return false;
}

/* ---------- expression typing ---------- */

static Type *type_expr(Sema *s, Expr *e);
static Type *type_cast(Sema *s, Expr *e);
static void type_stmt(Sema *s, Stmt *st);

static Type *block_value_type(Stmt *block) {
    if (!block || block->kind != ST_BLOCK || block->stmt_count == 0) return NULL;
    Stmt *last = block->stmts[block->stmt_count - 1];
    if (last->kind == ST_EXPR && last->value) return last->value->type;
    if (last->kind == ST_BLOCK) return block_value_type(last);
    return NULL;
}

/* Crude literal/constructor inference used for the global pre-scan. */
static Type *guess_type(Program *prog, Expr *e) {
    if (!e) return NULL;
    switch (e->kind) {
    case EX_INT: return ty_int();
    case EX_FLOAT: return ty_float();
    case EX_BOOL: return ty_bool();
    case EX_STRING: return ty_string();
    case EX_NULL: return ty_null();
    case EX_CALL:
        if (e->c) return NULL;
        if (e->name && xllvm_find_class(prog, e->name)) return type_class(e->name);
        if (e->name) {
            /* Globals initialised by builtin calls are typed during the
             * pre-scan, before the top-level initialiser is type checked. */
            if (strcmp(e->name, "array_filled_int") == 0) return type_array(ty_int());
            if (strcmp(e->name, "array_filled_double") == 0) return type_array(ty_float());
            if (strcmp(e->name, "array_filled_ptr") == 0) return type_array(ty_int());
            if (strcmp(e->name, "to_string") == 0 ||
                strcmp(e->name, "to_string_u32") == 0 ||
                strcmp(e->name, "format_float") == 0) return ty_string();
            if (strcmp(e->name, "string_length") == 0 ||
                strcmp(e->name, "array_length") == 0 ||
                strcmp(e->name, "now_ns") == 0 ||
                strcmp(e->name, "atoi") == 0) return ty_int();
            if (strcmp(e->name, "atof") == 0 ||
                strcmp(e->name, "exp") == 0 ||
                strcmp(e->name, "log") == 0 ||
                strcmp(e->name, "cos") == 0 ||
                strcmp(e->name, "sin") == 0 ||
                strcmp(e->name, "pow") == 0 ||
                strcmp(e->name, "sqrt") == 0) return ty_float();
            FnDecl *fn = xllvm_find_function(prog, e->name);
            if (fn && fn->return_type) return xllvm_type_clone(fn->return_type);
        }
        return NULL;
    case EX_BINOP: {
        Type *lt = guess_type(prog, e->a);
        Type *rt = guess_type(prog, e->b);
        if ((lt && lt->kind == TY_FLOAT) || (rt && rt->kind == TY_FLOAT)) return ty_float();
        if ((lt && lt->kind == TY_STRING) || (rt && rt->kind == TY_STRING)) return ty_string();
        return lt ? lt : rt;
    }
    case EX_UNOP:
        return guess_type(prog, e->a);
    case EX_CAST:
        return e->cast_to;
    case EX_ARRAY_LIT: return type_array(ty_int());
    default: return NULL;
    }
}

static Type *fn_signature_type(FnDecl *fn) {
    Type *t = type_new(TY_FN);
    t->param_count = fn->param_count;
    t->params = (Type **)calloc(fn->param_count ? fn->param_count : 1, sizeof(Type *));
    for (size_t i = 0; i < fn->param_count; i++) t->params[i] = fn->params[i].type;
    t->ret = fn->resolved_return ? fn->resolved_return : ty_void();
    return t;
}

static Type *type_call(Sema *s, Expr *e) {
    /* `pkg.fn(args)` where pkg is a loaded stdlib package and not an enum or
     * class: the package tree is flattened, so call the mangled free function. */
    if (e->c && e->qualifier && xllvm_stdlib_is_package(e->qualifier) &&
        !xllvm_find_enum(s->prog, e->qualifier) &&
        !xllvm_find_class(s->prog, e->qualifier)) {
        char mangled[256];
        snprintf(mangled, sizeof(mangled), "%s_%s", e->qualifier, e->name ? e->name : "");
        free(e->c);
        e->c = NULL;
        free(e->qualifier);
        e->qualifier = NULL;
        free(e->name);
        e->name = xstrdup(mangled);
    }
    Binding *binding = !e->c && e->name ? lookup(s, e->name) : NULL;
    if (binding && binding->type->kind == TY_FN) {
        Type *fn = binding->type;
        e->slot = binding->slot;
        if (e->arg_count != fn->param_count)
            sema_error(s, e->line, "wrong number of arguments for", e->name);
        for (size_t i = 0; i < e->arg_count; i++) {
            Type *arg = type_expr(s, e->args[i]);
            if (i < fn->param_count && !type_assignable(fn->params[i], arg))
                sema_error(s, e->line, "argument type mismatch for", e->name);
        }
        e->type = fn->ret;
        return e->type;
    }
    /* method call: receiver in e->c, method name in e->name */
    if (e->c) {
        /* `Enum.Variant(args)` is an enum constructor, not a method call. */
        if (e->qualifier) {
            EnumDecl *ed = xllvm_find_enum(s->prog, e->qualifier);
            if (ed) {
                int tag = xllvm_enum_variant(ed, e->name);
                if (tag < 0) sema_error(s, e->line, "unknown enum variant", e->name);
                if (e->arg_count > 1)
                    sema_error(s, e->line, "enum variant expects at most one payload", e->name);
                Type *pt = tag >= 0 ? ed->variant_types[tag] : NULL;
                if (e->arg_count == 1) {
                    Type *at = type_expr(s, e->args[0]);
                    if (pt && !type_assignable(pt, at) && pt->kind != TY_FN &&
                        pt->kind != TY_ERROR && at->kind != TY_ERROR)
                        sema_error(s, e->line, "enum payload type mismatch for", e->name);
                } else if (pt) {
                    sema_error(s, e->line, "enum variant requires a payload", e->name);
                }
                e->is_variant = true;
                e->enum_tag = tag;
                e->enum_name = xstrdup(ed->name);
                e->type = type_class(ed->name);
                return e->type;
            }
        }
        Type *bt = type_expr(s, e->c);
        if (bt->kind == TY_FLOAT) {
            if (e->name && (strcmp(e->name, "floor") == 0 || strcmp(e->name, "ceil") == 0 ||
                            strcmp(e->name, "round") == 0 || strcmp(e->name, "sqrt") == 0 ||
                            strcmp(e->name, "abs") == 0)) {
                if (e->arg_count != 0)
                    sema_error(s, e->line, "float method takes no arguments", e->name);
                char buf[32];
                snprintf(buf, sizeof(buf), "float_%s", e->name);
                e->builtin = xstrdup(buf);
                e->type = ty_float();
                return e->type;
            }
            sema_error(s, e->line, "unknown float method", e->name);
            e->type = type_new(TY_ERROR);
            return e->type;
        }
        if (bt->kind == TY_ARRAY) {
            if (e->name && strcmp(e->name, "push") == 0) {
                if (e->arg_count != 1) sema_error(s, e->line, "push expects one argument", NULL);
                for (size_t i = 0; i < e->arg_count; i++) (void)type_expr(s, e->args[i]);
                e->builtin = xstrdup("array_push");
                e->type = ty_void();
                return e->type;
            }
            if (e->name && (strcmp(e->name, "length") == 0 ||
                            strcmp(e->name, "size") == 0 ||
                            strcmp(e->name, "len") == 0)) {
                e->builtin = xstrdup("array_length");
                e->type = ty_int();
                return e->type;
            }
            sema_error(s, e->line, "unknown array method", e->name);
            e->type = type_new(TY_ERROR);
            return e->type;
        }
        if (bt->kind == TY_STRING) {
            if (e->name && strcmp(e->name, "length") == 0) {
                e->builtin = xstrdup("string_length");
                e->type = ty_int();
                return e->type;
            }
            if (e->name && strcmp(e->name, "substring") == 0) {
                if (e->arg_count != 2)
                    sema_error(s, e->line, "substring expects two arguments", NULL);
                for (size_t i = 0; i < e->arg_count; i++) (void)type_expr(s, e->args[i]);
                e->builtin = xstrdup("substring");
                e->type = ty_string();
                return e->type;
            }
            sema_error(s, e->line, "unknown string method", e->name);
            e->type = type_new(TY_ERROR);
            return e->type;
        }
        if (bt->kind == TY_CLASS) {
            ClassDecl *cd = xllvm_find_class(s->prog, bt->class_name);
            FnDecl *m = cd ? xllvm_find_method(cd, e->name) : NULL;
            if (!m) {
                sema_error(s, e->line, "unknown method", e->name);
                e->type = type_new(TY_ERROR);
                return e->type;
            }
            if (e->arg_count != m->param_count)
                sema_error(s, e->line, "wrong number of arguments in method call", e->name);
            for (size_t i = 0; i < e->arg_count && i < m->param_count; i++) {
                Type *at = type_expr(s, e->args[i]);
                if (!type_assignable(m->params[i].type, at))
                    sema_error(s, e->line, "argument type mismatch in method call", e->name);
            }
            char buf[160];
            snprintf(buf, sizeof(buf), "%s.%s", bt->class_name, e->name);
            e->builtin = xstrdup(buf);
            e->type = m->resolved_return ? m->resolved_return : ty_void();
            return e->type;
        }
        sema_error(s, e->line, "method call on a non-object value", e->name);
        e->type = type_new(TY_ERROR);
        return e->type;
    }

    if (!e->name) { e->type = type_new(TY_ERROR); return e->type; }

    /* constructor: ClassName(args...) */
    ClassDecl *cd = xllvm_find_class(s->prog, e->name);
    if (cd) {
        FnDecl *ctor = xllvm_find_method(cd, "new");
        if (ctor) {
            if (e->arg_count != ctor->param_count)
                sema_error(s, e->line, "constructor argument count mismatch", e->name);
            for (size_t i = 0; i < e->arg_count && i < ctor->param_count; i++) {
                Type *at = type_expr(s, e->args[i]);
                if (!type_assignable(ctor->params[i].type, at))
                    sema_error(s, e->line, "constructor argument type mismatch for", e->name);
            }
        } else {
            /* no `new`: initialise the fields positionally */
            if (e->arg_count != 0 && e->arg_count != cd->field_count)
                sema_error(s, e->line, "class has no constructor but is called with arguments", e->name);
            for (size_t i = 0; i < e->arg_count; i++) {
                Type *at = type_expr(s, e->args[i]);
                if (i < cd->field_count && !type_assignable(cd->fields[i].type, at) &&
                    cd->fields[i].type->kind != TY_FN)
                    sema_error(s, e->line, "field initialiser type mismatch for", e->name);
            }
        }
        char buf[160];
        snprintf(buf, sizeof(buf), "%s.new", e->name);
        e->builtin = xstrdup(buf);
        e->type = type_class(e->name);
        return e->type;
    }

    /* free function */
    FnDecl *fn = xllvm_find_function(s->prog, e->name);
    if (fn) {
        if (e->arg_count != fn->param_count)
            sema_error(s, e->line, "wrong number of arguments in call to", e->name);
        for (size_t i = 0; i < e->arg_count && i < fn->param_count; i++) {
            Type *at = type_expr(s, e->args[i]);
            if (!type_assignable(fn->params[i].type, at) &&
                fn->params[i].type->kind != TY_FN)
                sema_error(s, e->line, "argument type mismatch in call to", e->name);
        }
        e->type = fn->resolved_return ? fn->resolved_return : ty_void();
        return e->type;
    }

    /* extern C function */
    ExternDecl *ed = xllvm_find_extern(s->prog, e->name);
    if (ed) {
        if (e->arg_count != ed->param_count)
            sema_error(s, e->line, "wrong number of arguments in extern call", e->name);
        for (size_t i = 0; i < e->arg_count && i < ed->param_count; i++) {
            Type *at = type_expr(s, e->args[i]);
            if (!type_assignable(ed->params[i].type, at) &&
                ed->params[i].type->kind != TY_FN)
                sema_error(s, e->line, "argument type mismatch in extern call", e->name);
        }
        e->type = ed->return_type ? ed->return_type : ty_void();
        return e->type;
    }

    /* std.map / std.io style builtins used by the Benchmarks Game suite. */
    if (strcmp(e->name, "Map") == 0) {
        if (e->arg_count != 0)
            sema_error(s, e->line, "Map() takes no arguments", e->name);
        e->builtin = xstrdup("map_new");
        e->type = type_class("Map");
        return e->type;
    }
    if (strcmp(e->name, "get") == 0 || strcmp(e->name, "put") == 0) {
        bool is_put = strcmp(e->name, "put") == 0;
        size_t want = is_put ? 3 : 2;
        if (e->arg_count != want)
            sema_error(s, e->line, is_put ? "put expects three arguments"
                                          : "get expects two arguments", e->name);
        for (size_t i = 0; i < e->arg_count; i++) (void)type_expr(s, e->args[i]);
        e->builtin = xstrdup(is_put ? "map_put" : "map_get");
        e->type = type_class("Option");
        e->type->elem = ty_int();
        return e->type;
    }
    if (strcmp(e->name, "read_line") == 0) {
        if (e->arg_count != 0)
            sema_error(s, e->line, "read_line takes no arguments", e->name);
        e->builtin = xstrdup("read_line");
        e->type = type_class("Result");
        e->type->elem = ty_string();
        return e->type;
    }

    if (is_builtin_name(e->name)) {
        e->builtin = xstrdup(e->name);
        const char *n = e->name;
        size_t want = (size_t)-1;
        if (strcmp(n, "address_of") == 0 || strcmp(n, "atomic_load_i32") == 0) want = 1;
        else if (strcmp(n, "atomic_fetch_add_i32") == 0) want = 2;
        else if (strcmp(n, "println") == 0 || strcmp(n, "print") == 0) want = 1;
        else if (strcmp(n, "put_char") == 0) want = 1;
        else if (strcmp(n, "sqrt") == 0 || strcmp(n, "fabs") == 0 ||
                 strcmp(n, "exp") == 0 || strcmp(n, "log") == 0 ||
                 strcmp(n, "cos") == 0 || strcmp(n, "sin") == 0) want = 1;
        else if (strcmp(n, "pow") == 0) want = 2;
        else if (strcmp(n, "array_filled_int") == 0 ||
                 strcmp(n, "array_filled_double") == 0 ||
                 strcmp(n, "array_filled_ptr") == 0) want = 2;
        else if (strcmp(n, "array_length") == 0) want = 1;
        else if (strcmp(n, "argument_count") == 0) want = 0;
        else if (strcmp(n, "argument") == 0) want = 1;
        else if (strcmp(n, "atoi") == 0) want = 1;
        else if (strcmp(n, "atof") == 0) want = 1;
        else if (strcmp(n, "string_length") == 0) want = 1;
        else if (strcmp(n, "to_string") == 0) want = 1;
        else if (strcmp(n, "to_string_u32") == 0) want = 1;
        else if (strcmp(n, "format_float") == 0) want = 2;
        else if (strcmp(n, "now_ns") == 0) want = 0;
        else if (strcmp(n, "x_list_get_int_unchecked") == 0 ||
                 strcmp(n, "x_list_get_double_unchecked") == 0) want = 2;
        else if (strcmp(n, "x_list_set_int_unchecked") == 0 ||
                 strcmp(n, "x_list_set_double_unchecked") == 0) want = 3;
        if (strcmp(n, "snprintf") == 0 && e->arg_count < 3)
            sema_error(s, e->line, "snprintf expects at least three arguments", NULL);
        if (want != (size_t)-1 && e->arg_count != want)
            sema_error(s, e->line, "wrong number of arguments for builtin", n);
        for (size_t i = 0; i < e->arg_count; i++) (void)type_expr(s, e->args[i]);

        if (strcmp(n, "address_of") == 0) {
            if (e->arg_count == 1 &&
                (e->args[0]->kind != EX_VAR || e->args[0]->slot < 0))
                sema_error(s, e->line, "address_of expects a variable with storage", NULL);
            e->type = type_ptr();
        } else if (strcmp(n, "atomic_load_i32") == 0) {
            if (e->arg_count == 1 && e->args[0]->type->kind != TY_PTR)
                sema_error(s, e->line, "atomic_load_i32 expects a raw pointer", NULL);
            e->type = type_new(TY_C_INT);
        } else if (strcmp(n, "atomic_fetch_add_i32") == 0) {
            if (e->arg_count == 2 &&
                (e->args[0]->type->kind != TY_PTR || e->args[1]->type->kind != TY_C_INT))
                sema_error(s, e->line, "atomic_fetch_add_i32 expects a raw pointer and c_int", NULL);
            e->type = type_new(TY_C_INT);
        } else if (strcmp(n, "println") == 0 || strcmp(n, "print") == 0 ||
            strcmp(n, "put_char") == 0 ||
            strcmp(n, "x_list_set_int_unchecked") == 0 ||
            strcmp(n, "x_list_set_double_unchecked") == 0) {
            e->type = ty_void();
        } else if (strcmp(n, "printf") == 0 || strcmp(n, "snprintf") == 0) {
            e->type = ty_int();
        } else if (strcmp(n, "sqrt") == 0 || strcmp(n, "fabs") == 0 ||
                   strcmp(n, "atof") == 0 || strcmp(n, "exp") == 0 ||
                   strcmp(n, "log") == 0 || strcmp(n, "pow") == 0 ||
                   strcmp(n, "cos") == 0 || strcmp(n, "sin") == 0) {
            e->type = ty_float();
        } else if (strcmp(n, "array_filled_int") == 0) {
            e->type = type_array(ty_int());
        } else if (strcmp(n, "array_filled_double") == 0) {
            e->type = type_array(ty_float());
        } else if (strcmp(n, "array_filled_ptr") == 0) {
            e->type = type_array(ty_null());
        } else if (strcmp(n, "array_length") == 0) {
            e->type = ty_int();
        } else if (strcmp(n, "argument") == 0 || strcmp(n, "to_string") == 0 ||
                   strcmp(n, "to_string_u32") == 0 || strcmp(n, "format_float") == 0) {
            e->type = ty_string();
        } else if (strcmp(n, "x_list_get_double_unchecked") == 0) {
            e->type = ty_float();
        } else {
            e->type = ty_int();
        }
        return e->type;
    }

    sema_error(s, e->line, "unknown function", e->name);
    e->type = type_new(TY_ERROR);
    return e->type;
}

static Type *type_cast(Sema *s, Expr *e) {
    Type *from = type_expr(s, e->a);
    Type *to = e->cast_to;
    if (!to) { e->type = from; return from; }
    TypeKind f = from->kind, t = to->kind;
    bool ok = false;
    if (f == t) ok = true;
    else if ((f == TY_C_INT && t == TY_INT) || (f == TY_INT && t == TY_C_INT)) ok = true;
    else if ((f == TY_INT && t == TY_FLOAT) || (f == TY_FLOAT && t == TY_INT)) ok = true;
    else if (f == TY_INT && t == TY_STRING) ok = true;
    else if (f == TY_FLOAT && t == TY_STRING) ok = true;
    else if (f == TY_BOOL && t == TY_STRING) ok = true;
    else if (t == TY_ARRAY && (f == TY_ARRAY || f == TY_PTR ||
             (e->a->kind == EX_ARRAY_LIT && e->a->elem_count == 0))) ok = true;
    else if (t == TY_FIXED && f == TY_ARRAY) ok = true;
    else if (t == TY_INT && f == TY_BOOL) ok = true;
    else if (f == TY_INT && t == TY_BOOL) ok = true;
    else if (t == TY_PTR && (type_is_pointer(f) || f == TY_INT)) ok = true;
    else if (t == TY_INT && f == TY_PTR) ok = true;
    else if (t == TY_STRING && f == TY_PTR) ok = true;
    else if (t == TY_CLASS && type_is_pointer(f)) ok = true;
    else if (type_is_pointer(t) && f == TY_NULL) ok = true;
    if (!ok) sema_error(s, e->line, "unsupported cast", NULL);
    if (e->a->kind == EX_ARRAY_LIT && to->kind == TY_ARRAY && e->a->elem_count == 0)
        e->a->flag = false;
    e->type = to;
    return to;
}

static Type *type_expr(Sema *s, Expr *e) {
    if (!e) return ty_void();
    switch (e->kind) {
    case EX_INT: e->type = ty_int(); return e->type;
    case EX_FLOAT: e->type = ty_float(); return e->type;
    case EX_BOOL: e->type = ty_bool(); return e->type;
    case EX_STRING: e->type = ty_string(); return e->type;
    case EX_NULL: e->type = ty_null(); return e->type;
    case EX_VAR: {
        Binding *b = lookup(s, e->text);
        if (b) { e->slot = b->slot; e->type = b->type; return e->type; }

        int gi = xllvm_global_index(s->results, e->text);
        if (gi >= 0) {
            e->is_global = true;
            e->slot = gi;
            e->type = s->results->globals[gi].type ? s->results->globals[gi].type : ty_int();
            return e->type;
        }

        ConstDecl *cd = find_const(s->prog, e->text);
        if (cd) {
            if (s->const_depth > 32) {
                sema_error(s, e->line, "const substitution too deep", e->text);
                e->type = type_new(TY_ERROR);
                return e->type;
            }
            Expr *v = xllvm_expr_clone(cd->value);
            free(e->text); e->text = NULL;
            free(e->name); e->name = NULL;
            free(e->builtin); e->builtin = NULL;
            e->kind = EX_CAST;
            e->a = v;
            e->cast_to = cd->type ? xllvm_type_clone(cd->type) : NULL;
            e->flag = false;
            e->slot = -1;
            e->is_global = false;
            s->const_depth++;
            Type *t = type_cast(s, e);
            s->const_depth--;
            return t;
        }

        FnDecl *fn = xllvm_find_function(s->prog, e->text);
        if (fn) {
            e->type = fn_signature_type(fn);
            e->slot = -3; /* function reference */
            return e->type;
        }
        sema_error(s, e->line, "undefined variable", e->text);
        e->type = ty_int();
        return e->type;
    }
    case EX_UNOP: {
        Type *t = type_expr(s, e->a);
        if (e->text && strcmp(e->text, "!") == 0) e->type = ty_bool();
        else if (e->text && strcmp(e->text, "~") == 0) e->type = ty_int();
        else e->type = (t->kind == TY_FLOAT) ? ty_float() : ty_int();
        return e->type;
    }
    case EX_BINOP: {
        Type *lt = type_expr(s, e->a);
        Type *rt = type_expr(s, e->b);
        const char *op = e->text ? e->text : "";
        if (strcmp(op, "==") == 0 || strcmp(op, "!=") == 0 || strcmp(op, "<") == 0 ||
            strcmp(op, "<=") == 0 || strcmp(op, ">") == 0 || strcmp(op, ">=") == 0 ||
            strcmp(op, "&&") == 0 || strcmp(op, "||") == 0) {
            e->type = ty_bool();
            return e->type;
        }
        if (strcmp(op, "+") == 0 && (lt->kind == TY_STRING || rt->kind == TY_STRING)) {
            e->type = ty_string();
            return e->type;
        }
        if (strcmp(op, "&") == 0 || strcmp(op, "|") == 0 || strcmp(op, "^") == 0 ||
            strcmp(op, "<<") == 0 || strcmp(op, ">>") == 0) {
            e->type = ty_int();
            return e->type;
        }
        if (lt->kind == TY_FLOAT || rt->kind == TY_FLOAT) e->type = ty_float();
        else e->type = ty_int();
        return e->type;
    }
    case EX_CAST: return type_cast(s, e);
    case EX_IF: {
        (void)type_expr(s, e->a);
        type_stmt(s, e->then_block);
        if (e->else_block) type_stmt(s, e->else_block);
        Type *tt = block_value_type(e->then_block);
        Type *et = e->else_block ? block_value_type(e->else_block) : NULL;
        e->type = ty_void();
        if (tt && tt->kind != TY_VOID) e->type = tt;
        else if (et && et->kind != TY_VOID) e->type = et;
        if (tt && et) {
            if (tt->kind == TY_NULL && et->kind == TY_CLASS) e->type = et;
            if (et->kind == TY_NULL && tt->kind == TY_CLASS) e->type = tt;
        }
        return e->type;
    }
    case EX_MATCH: {
        Type *st = type_expr(s, e->a);
        EnumDecl *ed = NULL;
        Type *default_payload = ty_int();
        if (st && st->kind == TY_CLASS) {
            ed = xllvm_find_enum(s->prog, st->class_name);
            if (ed) {
                Type *p = enum_payload_type(ed);
                if (p) default_payload = p;
            } else if (is_builtin_sum(st->class_name)) {
                default_payload = st->elem ? st->elem : ty_int();
            }
        } else {
            sema_error(s, e->line, "match on a non-sum value", NULL);
        }
        Type *result = NULL;
        for (size_t i = 0; i < e->arm_count; i++) {
            MatchArm *arm = &e->arms[i];
            int base = (int)s->locals->count;
            Type *bp = default_payload;
            if (!arm->wildcard) {
                if (arm->enum_name) {
                    EnumDecl *aed = xllvm_find_enum(s->prog, arm->enum_name);
                    int tag = xllvm_enum_variant(aed, arm->variant);
                    if (!aed) sema_error(s, e->line, "unknown enum in pattern", arm->enum_name);
                    else if (tag < 0) sema_error(s, e->line, "unknown variant in pattern", arm->variant);
                    else if (aed->variant_types[tag]) bp = aed->variant_types[tag];
                    arm->tag = tag;
                } else if (ed) {
                    int tag = xllvm_enum_variant(ed, arm->variant);
                    if (tag < 0) sema_error(s, e->line, "unknown variant in pattern", arm->variant);
                    else if (ed->variant_types[tag]) bp = ed->variant_types[tag];
                    arm->tag = tag;
                } else if (strcmp(arm->variant, "Some") == 0) {
                    arm->tag = 1;
                } else if (strcmp(arm->variant, "None") == 0) {
                    arm->tag = 0;
                } else if (strcmp(arm->variant, "Ok") == 0) {
                    arm->tag = 0;
                } else if (strcmp(arm->variant, "Err") == 0) {
                    arm->tag = 1;
                } else {
                    sema_error(s, e->line, "unknown variant in pattern", arm->variant);
                }
            }
            arm->binding_type = bp;
            if (arm->binding && strcmp(arm->binding, "_") != 0) {
                int slot = add_local(s, arm->binding, bp, false, false);
                arm->slot = slot;
                push_binding(s, arm->binding, bp, slot, false);
            }
            type_stmt(s, arm->body);
            pop_to(s, base);
            Type *bt = block_value_type(arm->body);
            if (bt && bt->kind != TY_VOID && bt->kind != TY_ERROR) {
                if (!result) result = bt;
                else if (result->kind != bt->kind) result = ty_int();
            }
        }
        e->type = result ? result : ty_void();
        return e->type;
    }
    case EX_INDEX: {
        Type *bt = type_expr(s, e->a);
        Type *it = type_expr(s, e->b);
        if (it->kind != TY_INT && it->kind != TY_FLOAT)
            sema_error(s, e->line, "index is not an integer", NULL);
        if (bt->kind == TY_ARRAY) e->type = bt->elem;
        else if (bt->kind == TY_FIXED) e->type = bt->elem;
        else if (bt->kind == TY_STRING) e->type = ty_int();
        else { sema_error(s, e->line, "indexing a non-array value", NULL); e->type = ty_int(); }
        return e->type;
    }
    case EX_FIELD: {
        /* `pkg.Name` where pkg is a loaded stdlib package: the package tree is
         * flattened into one unit, so the reference is the bare symbol. */
        if (e->a && e->a->kind == EX_VAR && e->a->text &&
            xllvm_stdlib_is_package(e->a->text) &&
            !xllvm_find_enum(s->prog, e->a->text)) {
            /* Package-level symbols are flattened with a `pkg_` prefix so
             * packages that share a Go name (strings.Split / filepath.Split)
             * stay distinct after merging. */
            StrBuf mangled; sb_init(&mangled);
            sb_puts(&mangled, e->a->text);
            sb_putc(&mangled, '_');
            sb_puts(&mangled, e->text);
            Binding *pb = lookup(s, mangled.buf);
            int pgi = xllvm_global_index(s->results, mangled.buf);
            ConstDecl *pcd = find_const(s->prog, mangled.buf);
            FnDecl *pfn = xllvm_find_function(s->prog, mangled.buf);
            if (!pb && pgi < 0 && !pcd && !pfn) {
                sema_error(s, e->line, "unknown symbol in standard-library package", e->text);
                sb_free(&mangled);
                e->type = ty_int();
                return e->type;
            }
            free(e->a); e->a = NULL;
            free(e->text);
            e->text = xstrdup(mangled.buf);
            e->kind = EX_VAR;
            e->slot = -1;
            e->is_global = false;
            e->builtin = NULL;
            sb_free(&mangled);
            return type_expr(s, e);
        }
        /* `TreeOption.None` names an enum variant, not a class field. */
        if (e->a && e->a->kind == EX_VAR && e->a->text) {
            EnumDecl *ed = xllvm_find_enum(s->prog, e->a->text);
            if (ed) {
                int tag = xllvm_enum_variant(ed, e->text);
                if (tag < 0)
                    sema_error(s, e->line, "unknown enum variant", e->text);
                e->is_variant = true;
                e->enum_tag = tag;
                e->enum_name = xstrdup(ed->name);
                e->type = type_class(ed->name);
                return e->type;
            }
        }
        Type *bt = type_expr(s, e->a);
        if (!bt || bt->kind != TY_CLASS) {
            sema_error(s, e->line, "field access on a non-class value", e->text);
            e->type = ty_int();
            return e->type;
        }
        ClassDecl *cd = xllvm_find_class(s->prog, bt->class_name);
        if (!cd) {
            sema_error(s, e->line, "unknown class", bt->class_name);
            e->type = ty_int();
            return e->type;
        }
        for (size_t i = 0; i < cd->field_count; i++) {
            if (strcmp(cd->fields[i].name, e->text) == 0) {
                e->field_index = (int)i;
                e->type = cd->fields[i].type;
                return e->type;
            }
        }
        sema_error(s, e->line, "no such field", e->text);
        e->type = ty_int();
        return e->type;
    }
    case EX_ARRAY_LIT: {
        Type *elem = NULL;
        for (size_t i = 0; i < e->elem_count; i++) {
            Type *t = type_expr(s, e->elements[i]);
            if (!elem) elem = t;
        }
        e->type = type_array(elem ? elem : ty_int());
        return e->type;
    }
    case EX_RANGE: {
        (void)type_expr(s, e->a);
        (void)type_expr(s, e->b);
        e->type = ty_int();
        return e->type;
    }
    case EX_CALL: return type_call(s, e);
    }
    e->type = ty_void();
    return e->type;
}

/* ---------- statements ---------- */

static void type_stmt(Sema *s, Stmt *st) {
    if (!st) return;
    switch (st->kind) {
    case ST_BLOCK: {
        int base = (int)s->locals->count;
        for (size_t i = 0; i < st->stmt_count; i++) type_stmt(s, st->stmts[i]);
        pop_to(s, base);
        return;
    }
    case ST_LET: {
        Type *init_t = st->value ? type_expr(s, st->value) : NULL;
        Type *vt = st->declared_type ? st->declared_type : init_t;
        if (!vt) vt = ty_int();
        if (st->declared_type && init_t && st->value) {
            if (st->declared_type->kind == TY_FIXED && st->value->kind == EX_ARRAY_LIT &&
                (long long)st->value->elem_count == st->declared_type->count) {
                st->value->flag = true; /* fixed-size literal */
                st->value->type = st->declared_type;
                init_t = st->declared_type;
            } else if (st->declared_type->kind == TY_ARRAY && init_t->kind == TY_ARRAY &&
                       st->value->kind == EX_ARRAY_LIT && st->value->elem_count == 0) {
                st->value->type = st->declared_type;
                init_t = st->declared_type;
            } else if (!type_assignable(vt, init_t) &&
                       !(vt->kind == TY_FLOAT && init_t->kind == TY_INT)) {
                if (vt->kind != TY_ERROR && init_t->kind != TY_ERROR)
                    sema_error(s, st->line, "initializer type mismatch for", st->name);
            }
        }
        if (init_t && init_t->kind == TY_NULL && st->declared_type) vt = st->declared_type;
        st->type = vt;

        if (st->is_global) {
            int gi = st->slot;
            if (gi >= 0 && (size_t)gi < s->results->global_count)
                s->results->globals[gi].type = vt;
            return;
        }
        int slot = add_local(s, st->name, vt, st->mutable_flag, false);
        st->slot = slot;
        push_binding(s, st->name, vt, slot, st->mutable_flag);
        return;
    }
    case ST_ASSIGN: {
        /* X's `let` is a binding, not a hard immutability guarantee in the
         * reference compiler: kernels legitimately re-assign a `let`-bound
         * local (e.g. particles.x updates vy), so no mutability check here. */
        Type *tt = type_expr(s, st->target);
        Type *vt = type_expr(s, st->value);
        if (st->target->kind == EX_INDEX) {
            Type *bt = st->target->a->type;
            if (!(bt && bt->kind == TY_ARRAY && vt->kind == TY_NULL)) {
                if (!type_assignable(tt, vt) && !(tt->kind == TY_FLOAT && vt->kind == TY_INT) &&
                    tt->kind != TY_ERROR && vt->kind != TY_ERROR)
                    sema_error(s, st->line, "assignment type mismatch", NULL);
            }
        } else if (!type_assignable(tt, vt) && !(tt->kind == TY_FLOAT && vt->kind == TY_INT) &&
                   !(tt->kind == TY_CLASS && vt->kind == TY_NULL) &&
                   tt->kind != TY_ERROR && vt->kind != TY_ERROR) {
            sema_error(s, st->line, "assignment type mismatch", NULL);
        }
        return;
    }
    case ST_EXPR: (void)type_expr(s, st->value); return;
    case ST_IF: {
        (void)type_expr(s, st->cond);
        type_stmt(s, st->then_block);
        if (st->else_block) type_stmt(s, st->else_block);
        return;
    }
    case ST_WHILE: {
        (void)type_expr(s, st->cond);
        s->loop_depth++;
        type_stmt(s, st->body);
        s->loop_depth--;
        return;
    }
    case ST_LOOP: {
        s->loop_depth++;
        type_stmt(s, st->body);
        s->loop_depth--;
        return;
    }
    case ST_FOR: {
        Type *elem_t = ty_int();
        if (st->iterable && st->iterable->kind == EX_RANGE) {
            (void)type_expr(s, st->iterable);
            elem_t = ty_int();
        } else if (st->iterable) {
            Type *it = type_expr(s, st->iterable);
            if (it && it->kind == TY_ARRAY) elem_t = it->elem;
            else if (it && it->kind == TY_FIXED) elem_t = it->elem;
            else if (it && it->kind == TY_STRING) elem_t = ty_int();
        }
        int slot = add_local(s, st->name, elem_t, true, false);
        st->slot = slot;
        push_binding(s, st->name, elem_t, slot, true);
        s->loop_depth++;
        type_stmt(s, st->body);
        s->loop_depth--;
        pop_to(s, slot);
        return;
    }
    case ST_RETURN: {
        if (st->value) {
            Type *vt = type_expr(s, st->value);
            if (s->check_return && s->current_return &&
                s->current_return->kind != TY_VOID &&
                !type_assignable(s->current_return, vt) &&
                !(s->current_return->kind == TY_FLOAT && vt->kind == TY_INT) &&
                s->current_return->kind != TY_ERROR && vt->kind != TY_ERROR)
                sema_error(s, st->line, "return type mismatch", NULL);
        }
        return;
    }
    case ST_BREAK:
    case ST_CONTINUE:
        if (s->loop_depth == 0) sema_error(s, st->line, "break/continue outside a loop", NULL);
        return;
    }
}

/* ---------- code units ---------- */

static void type_function(Sema *s, FnDecl *fn, bool is_method, const char *class_name,
                          size_t unit_index) {
    s->locals = &s->results->units[unit_index];
    s->scopes = NULL;
    s->current_return = fn->resolved_return;
    s->check_return = fn->return_type != NULL;
    s->loop_depth = 0;
    s->const_depth = 0;

    if (is_method) {
        Type *ct = type_class(class_name);
        int slot = add_local(s, "this", ct, false, true);
        push_binding(s, "this", ct, slot, false);
    }
    for (size_t j = 0; j < fn->param_count; j++) {
        int slot = add_local(s, fn->params[j].name, fn->params[j].type, true, true);
        push_binding(s, fn->params[j].name, fn->params[j].type, slot, true);
    }
    if (fn->expr_body) {
        Type *t = type_expr(s, fn->expr_body);
        if (!fn->return_type) {
            fn->resolved_return = t;
        } else if (s->check_return && !type_assignable(fn->resolved_return, t) &&
                   !(fn->resolved_return->kind == TY_FLOAT && t->kind == TY_INT) &&
                   t->kind != TY_ERROR && fn->resolved_return->kind != TY_ERROR) {
            sema_error(s, fn->expr_body->line, "return type mismatch", NULL);
        }
    } else if (fn->body) {
        type_stmt(s, fn->body);
        if (!fn->return_type) {
            Type *t = block_value_type(fn->body);
            if (!t) {
                for (size_t i = 0; i < fn->body->stmt_count; i++) {
                    Stmt *st = fn->body->stmts[i];
                    if (st->kind == ST_RETURN && st->value && st->value->type &&
                        st->value->type->kind != TY_VOID) {
                        t = st->value->type;
                        break;
                    }
                }
            }
            fn->resolved_return = t ? t : ty_void();
            s->current_return = fn->resolved_return;
        }
    }
    pop_all(s);
}

bool xllvm_sema(Program *prog, const char *filename, SemaResult *out) {
    memset(out, 0, sizeof(*out));

    size_t unit_count = prog->function_count + 1;
    for (size_t i = 0; i < prog->class_count; i++)
        unit_count += prog->classes[i].method_count;
    out->units = (FnLocals *)calloc(unit_count, sizeof(FnLocals));
    out->count = unit_count;

    /* direct top-level lets become globals */
    for (size_t i = 0; i < prog->top_level->stmt_count; i++) {
        Stmt *st = prog->top_level->stmts[i];
        if (st->kind != ST_LET) continue;
        out->globals = (GlobalSlot *)realloc(out->globals,
                                             (out->global_count + 1) * sizeof(GlobalSlot));
        out->globals[out->global_count].name = xstrdup(st->name);
        out->globals[out->global_count].type =
            st->declared_type ? st->declared_type : guess_type(prog, st->value);
        out->globals[out->global_count].mutable_flag = st->mutable_flag;
        out->globals[out->global_count].is_external = false;
        st->is_global = true;
        st->slot = (int)out->global_count;
        out->global_count++;
    }

    for (size_t i = 0; i < prog->extern_count; i++) {
        ExternDecl *decl = &prog->externs[i];
        if (!decl->is_variable || xllvm_global_index(out, decl->name) >= 0) continue;
        out->globals = (GlobalSlot *)realloc(out->globals,
                                             (out->global_count + 1) * sizeof(GlobalSlot));
        GlobalSlot *global = &out->globals[out->global_count++];
        global->name = xstrdup(decl->name);
        global->type = decl->return_type;
        global->mutable_flag = false;
        global->is_external = true;
    }

    Sema s;
    memset(&s, 0, sizeof(s));
    s.prog = prog;
    s.filename = filename ? filename : "<source>";
    s.results = out;

    for (size_t i = 0; i < prog->class_count; i++) {
        for (size_t j = 0; j < prog->classes[i].field_count; j++) {
            Type *t = prog->classes[i].fields[j].type;
            if (t && t->kind == TY_CLASS && !xllvm_find_class(prog, t->class_name) &&
                !xllvm_find_enum(prog, t->class_name) &&
                !is_builtin_sum(t->class_name) && strcmp(t->class_name, "Map") != 0)
                sema_error(&s, 1, "unknown field class", t->class_name);
        }
    }

    for (size_t i = 0; i < prog->function_count; i++) {
        FnDecl *fn = &prog->functions[i];
        fn->resolved_return = fn->return_type ? xllvm_type_clone(fn->return_type) : ty_void();
    }
    for (size_t i = 0; i < prog->class_count; i++) {
        for (size_t j = 0; j < prog->classes[i].method_count; j++) {
            FnDecl *m = &prog->classes[i].methods[j];
            if (m->return_type) m->resolved_return = xllvm_type_clone(m->return_type);
            else if (m->is_constructor) m->resolved_return = type_class(prog->classes[i].name);
            else m->resolved_return = ty_void();
        }
    }

    size_t unit_index = 0;
    for (size_t i = 0; i < prog->function_count; i++)
        type_function(&s, &prog->functions[i], false, NULL, unit_index++);
    for (size_t ci = 0; ci < prog->class_count; ci++)
        for (size_t mi = 0; mi < prog->classes[ci].method_count; mi++)
            type_function(&s, &prog->classes[ci].methods[mi], true,
                          prog->classes[ci].name, unit_index++);

    out->top_unit = unit_index;
    s.locals = &out->units[unit_index];
    s.scopes = NULL;
    s.current_return = ty_int();
    s.check_return = false;
    s.loop_depth = 0;
    s.const_depth = 0;
    type_stmt(&s, prog->top_level);
    pop_all(&s);

    return !s.failed;
}

void xllvm_sema_free(SemaResult *r) {
    for (size_t i = 0; i < r->count; i++) {
        for (size_t j = 0; j < r->units[i].count; j++)
            free(r->units[i].slots[j].name);
        free(r->units[i].slots);
    }
    free(r->units);
    for (size_t i = 0; i < r->global_count; i++) free(r->globals[i].name);
    free(r->globals);
    memset(r, 0, sizeof(*r));
}

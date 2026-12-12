/* xllvm parser: token stream -> AST. C23.
 *
 * Supported X subset (superset used by the voxel kernels and the
 * Benchmarks Game programs):
 *   imports/modules: import path / module path / export prefix (recorded
 *     or ignored; the driver resolves xlib.* imports)
 *   const NAME = expr
 *   external "c" function name(params) -> type
 *   function name(params) [-> type] (= expr | block)
 *   class Name { [visibility] let [mutable|mut] field: type
 *                [visibility] new(params) block
 *                [visibility] function name(...) [-> type] block }
 *   let [mut|mutable] name [: type] [= expr]
 *   if/else-if/else (statement and expression), while, loop, for-in
 *   break/continue/return, assignment and compound assignment
 *   expr as type, bitwise & | ^ ~ << >>, keyword and/or/not
 *   unsafe { ... } blocks, indexing, fields, method calls
 *   types: integer float boolean string unit, [T], [T; N], *(), (T,...)->T,
 *          class names
 */

#include "xllvm/ast.h"

typedef struct {
    TokenStream *ts;
    size_t pos;
    int last_line;
    bool failed;
} Parser;

static Token *peek(Parser *p) { return &p->ts->tokens[p->pos]; }
/* Look ahead n tokens; clamps to the trailing EOF token. */
static Token *peek_n(Parser *p, size_t n) {
    size_t i = p->pos + n;
    if (i >= p->ts->count) i = p->ts->count ? p->ts->count - 1 : 0;
    return &p->ts->tokens[i];
}
static Token *advance(Parser *p) {
    Token *t = peek(p);
    p->last_line = t->line;
    if (p->pos + 1 < p->ts->count) p->pos++;
    return t;
}
static bool check(Parser *p, TokenKind k) { return peek(p)->kind == k; }
static bool match(Parser *p, TokenKind k) {
    if (check(p, k)) { advance(p); return true; }
    return false;
}
static void error_at(Parser *p, Token *t, const char *msg) {
    fprintf(stderr, "%s:%d:%d: error: %s (found %s",
            p->ts->filename, t->line, t->col, msg, xllvm_token_name(t->kind));
    if (t->text && t->text[0]) fprintf(stderr, " '%s'", t->text);
    fprintf(stderr, ")\n");
    p->failed = true;
}

Expr *xllvm_expr_new(ExprKind kind, int line) {
    Expr *e = (Expr *)calloc(1, sizeof(Expr));
    e->kind = kind; e->line = line; e->slot = -1; e->field_index = -1;
    e->enum_tag = -1;
    return e;
}

Stmt *xllvm_stmt_new(StmtKind kind, int line) {
    Stmt *s = (Stmt *)calloc(1, sizeof(Stmt));
    s->kind = kind; s->line = line; s->slot = -1;
    return s;
}

Type *xllvm_type_clone(Type *t) {
    if (!t) return NULL;
    Type *n = type_new(t->kind);
    n->elem = xllvm_type_clone(t->elem);
    n->count = t->count;
    n->bits = t->bits;
    n->is_signed = t->is_signed;
    snprintf(n->class_name, sizeof(n->class_name), "%s", t->class_name);
    n->param_count = t->param_count;
    n->params = (Type **)calloc(t->param_count ? t->param_count : 1, sizeof(Type *));
    for (size_t i = 0; i < t->param_count; i++) n->params[i] = xllvm_type_clone(t->params[i]);
    n->ret = xllvm_type_clone(t->ret);
    return n;
}

Expr *xllvm_expr_clone(Expr *e) {
    if (!e) return NULL;
    Expr *n = xllvm_expr_new(e->kind, e->line);
    n->text = e->text ? xstrdup(e->text) : NULL;
    n->name = e->name ? xstrdup(e->name) : NULL;
    n->flag = e->flag;
    n->a = xllvm_expr_clone(e->a);
    n->b = xllvm_expr_clone(e->b);
    n->c = xllvm_expr_clone(e->c);
    n->cast_to = xllvm_type_clone(e->cast_to);
    n->then_block = NULL; /* const values are pure literals; blocks unused */
    n->else_block = NULL;
    n->elem_count = e->elem_count;
    n->elements = (Expr **)calloc(n->elem_count ? n->elem_count : 1, sizeof(Expr *));
    for (size_t i = 0; i < n->elem_count; i++) n->elements[i] = xllvm_expr_clone(e->elements[i]);
    n->arg_count = e->arg_count;
    n->args = (Expr **)calloc(n->arg_count ? n->arg_count : 1, sizeof(Expr *));
    for (size_t i = 0; i < n->arg_count; i++) n->args[i] = xllvm_expr_clone(e->args[i]);
    n->qualifier = e->qualifier ? xstrdup(e->qualifier) : NULL;
    n->is_variant = e->is_variant;
    n->enum_tag = e->enum_tag;
    n->enum_name = e->enum_name ? xstrdup(e->enum_name) : NULL;
    return n;
}

static Type *parse_type(Parser *p);
static Stmt *parse_block(Parser *p);
static Stmt *parse_statement(Parser *p);
static Expr *parse_expr(Parser *p);
static void block_push(Stmt *block, Stmt *s);

Type *parse_type_impl(Parser *p) {
    Token *t = peek(p);

    /* prefix pointer: *T  (the historical *() spelling is still accepted) */
    if (check(p, TOK_STAR)) {
        advance(p);
        if (check(p, TOK_LPAREN) && peek_n(p, 1)->kind == TOK_RPAREN) {
            advance(p); advance(p);          /* *() : untyped pointer */
            return type_ptr();
        }
        Type *pointee = parse_type(p);
        Type *pt = type_ptr();
        pt->elem = pointee;
        return pt;
    }

    /* prefix arrays and slices: []T (slice) and [N]T (fixed array).
     * The historical postfix [T] / [T; N] spellings are still accepted. */
    if (check(p, TOK_LBRACKET)) {
        advance(p);
        if (match(p, TOK_RBRACKET)) {        /* []T  -> slice */
            Type *elem = parse_type(p);
            return type_array(elem);
        }
        long long count = -1;
        Token *n = peek(p);
        if (n->kind == TOK_INT) {            /* [N]T -> fixed array */
            count = strtoll(n->text, NULL, 0);
            advance(p);
            if (!match(p, TOK_RBRACKET))
                error_at(p, peek(p), "expected ']' after fixed array length");
            Type *elem = parse_type(p);
            return type_fixed(elem, count);
        }
        /* [T] / [T; N] : postfix spelling kept as an alias */
        Type *elem = parse_type(p);
        if (match(p, TOK_SEMI)) {
            Token *m = peek(p);
            count = 0;
            if (m->kind == TOK_INT) {
                count = strtoll(m->text, NULL, 0);
                advance(p);
            } else {
                error_at(p, m, "expected a fixed array length");
            }
            if (!match(p, TOK_RBRACKET)) error_at(p, peek(p), "expected ']' after fixed array type");
            return type_fixed(elem, count);
        }
        if (!match(p, TOK_RBRACKET)) error_at(p, peek(p), "expected ']' after array element type");
        return type_array(elem);
    }

    if (match(p, TOK_LPAREN)) {
        /* function type: (T, T) -> T */
        Type *fn = type_new(TY_FN);
        size_t cap = 0;
        if (!check(p, TOK_RPAREN)) {
            do {
                if (fn->param_count == cap) {
                    cap = cap ? cap * 2 : 4;
                    fn->params = (Type **)realloc(fn->params, cap * sizeof(Type *));
                }
                fn->params[fn->param_count++] = parse_type(p);
            } while (match(p, TOK_COMMA));
        }
        if (!match(p, TOK_RPAREN)) error_at(p, peek(p), "expected ')' in function type");
        if (!match(p, TOK_ARROW)) error_at(p, peek(p), "expected '->' in function type");
        fn->ret = parse_type(p);
        return fn;
    }
    if (t->kind != TOK_IDENT) {
        error_at(p, t, "expected a type name");
        advance(p);
        return type_new(TY_ERROR);
    }
    advance(p);
    /* Width-qualified primitives: `signed 16-bit integer`, `unsigned 8-bit
     * integer`, `32-bit float`, `64-bit decimal`.  The width, `-`, `bit` and
     * the base noun are separate tokens, so match the whole phrase here. */
    int width = 0;
    bool width_signed = false;
    bool width_is_float = false;
    {
        const char *kw = t->text;
        bool saw_width = false;
        if (strcmp(kw, "signed") == 0 || strcmp(kw, "unsigned") == 0) {
            width_signed = strcmp(kw, "signed") == 0;
            Token *n = peek(p);
            if (n->kind == TOK_INT && peek_n(p, 1)->kind == TOK_MINUS &&
                peek_n(p, 2)->kind == TOK_IDENT &&
                strcmp(peek_n(p, 2)->text, "bit") == 0) {
                width = (int)strtoll(n->text, NULL, 0);
                advance(p); advance(p); advance(p);   /* N - bit */
                saw_width = true;
            } else if (n->kind == TOK_MINUS) {
                /* `signed-bit` is malformed; fall through to the bare word. */
            }
            if (saw_width) {
                Token *base = peek(p);
                if (base->kind == TOK_IDENT && strcmp(base->text, "integer") == 0) {
                    advance(p);
                    return ty_int_bits(width, width_signed);
                }
                if (base->kind == TOK_IDENT && strcmp(base->text, "float") == 0) {
                    advance(p);
                    return ty_float_bits(width);
                }
                error_at(p, base, "expected 'integer' or 'float' after a bit width");
                return type_new(TY_ERROR);
            }
            if (strcmp(kw, "signed") == 0) return ty_int_bits(0, true);
            return ty_int_bits(0, false);
        }
        if (strcmp(kw, "complex") == 0 || strcmp(kw, "imaginary") == 0) {
            /* Complex numbers are not representable yet; accept the phrase so
             * that signatures parse, and report the gap at the use site. */
            if (peek(p)->kind == TOK_INT) advance(p);
            if (peek(p)->kind == TOK_MINUS) advance(p);
            if (peek(p)->kind == TOK_IDENT && strcmp(peek(p)->text, "bit") == 0) advance(p);
            if (peek(p)->kind == TOK_IDENT &&
                (strcmp(peek(p)->text, "float") == 0 || strcmp(peek(p)->text, "decimal") == 0))
                advance(p);
            error_at(p, t, "complex and imaginary types are not supported by this backend");
            return type_new(TY_ERROR);
        }
    }
    if (strcmp(t->text, "c_int") == 0) return type_new(TY_C_INT);
    if (strcmp(t->text, "integer") == 0 || strcmp(t->text, "Integer") == 0 ||
        strcmp(t->text, "Int") == 0) return ty_int();
    if (strcmp(t->text, "float") == 0 || strcmp(t->text, "Float") == 0) return ty_float();
    if (strcmp(t->text, "long") == 0 && peek(p)->kind == TOK_IDENT &&
        (strcmp(peek(p)->text, "float") == 0 || strcmp(peek(p)->text, "double") == 0)) {
        advance(p);
        return ty_float();   /* `long float` / `long double` = f64 here */
    }
    if (strcmp(t->text, "decimal") == 0) return ty_float();
    if (strcmp(t->text, "character") == 0) return ty_int_bits(8, false);
    if (strcmp(t->text, "utf-8") == 0 || strcmp(t->text, "utf-16") == 0 ||
        strcmp(t->text, "utf-32") == 0) {
        if (peek(p)->kind == TOK_IDENT &&
            (strcmp(peek(p)->text, "character") == 0 || strcmp(peek(p)->text, "string") == 0)) {
            bool is_char = strcmp(peek(p)->text, "character") == 0;
            advance(p);
            if (is_char) return ty_int_bits(8, false);
            return ty_string();
        }
        error_at(p, peek(p), "expected 'character' or 'string' after a utf width");
        return type_new(TY_ERROR);
    }
    if (strcmp(t->text, "boolean") == 0 || strcmp(t->text, "Boolean") == 0 ||
        strcmp(t->text, "Bool") == 0) return ty_bool();
    if (strcmp(t->text, "string") == 0 || strcmp(t->text, "String") == 0) return ty_string();
    if (strcmp(t->text, "void") == 0 || strcmp(t->text, "unit") == 0 ||
        strcmp(t->text, "Unit") == 0) return ty_void();
    return type_class(t->text);
}

static Type *parse_type(Parser *p) { return parse_type_impl(p); }

/* ---------- expressions ---------- */

static Expr *parse_if_expr_rest(Parser *p, Token *t) {
    Expr *e = xllvm_expr_new(EX_IF, t->line);
    e->a = parse_expr(p);
    e->then_block = parse_block(p);
    if (match(p, TOK_ELSE)) {
        if (check(p, TOK_IF)) {
            Token *it = advance(p);
            Stmt *wrap = xllvm_stmt_new(ST_BLOCK, it->line);
            Stmt *inner = xllvm_stmt_new(ST_EXPR, it->line);
            inner->value = parse_if_expr_rest(p, it);
            wrap->stmts = (Stmt **)calloc(1, sizeof(Stmt *));
            wrap->stmts[0] = inner; wrap->stmt_count = 1;
            e->else_block = wrap;
        } else {
            e->else_block = parse_block(p);
        }
    }
    return e;
}

/* Body of one match arm: a block, or a single expression wrapped in a
 * one-statement block so both forms share the same value semantics. */
static Stmt *parse_match_arm_body(Parser *p) {
    if (check(p, TOK_LBRACE)) return parse_block(p);
    Stmt *wrap = xllvm_stmt_new(ST_BLOCK, peek(p)->line);
    Stmt *ex = xllvm_stmt_new(ST_EXPR, peek(p)->line);
    ex->value = parse_expr(p);
    block_push(wrap, ex);
    return wrap;
}

/* Arms: Pattern => body [,] ...   with Pattern = `_` | [Enum.]Variant
 * optionally followed by a `(binding)` payload pattern. */
static void parse_match_arms(Parser *p, Expr *e) {
    if (!match(p, TOK_LBRACE)) {
        error_at(p, peek(p), "expected '{' to start match arms");
        return;
    }
    while (!check(p, TOK_RBRACE) && !check(p, TOK_EOF) && !p->failed) {
        if (match(p, TOK_COMMA)) continue;
        MatchArm arm;
        memset(&arm, 0, sizeof(arm));
        arm.tag = -1;
        arm.slot = -1;
        Token *t = peek(p);
        if (t->kind == TOK_IDENT && strcmp(t->text, "_") == 0) {
            advance(p);
            arm.wildcard = true;
        } else if (t->kind == TOK_IDENT) {
            advance(p);
            char *first = xstrdup(t->text);
            if (match(p, TOK_DOT)) {
                Token *n = peek(p);
                if (n->kind != TOK_IDENT) {
                    error_at(p, n, "expected a variant name after '.'");
                } else {
                    advance(p);
                }
                arm.enum_name = first;
                arm.variant = n->kind == TOK_IDENT ? xstrdup(n->text) : xstrdup("");
            } else {
                arm.variant = first;
            }
            if (match(p, TOK_LPAREN)) {
                Token *b = peek(p);
                if (b->kind != TOK_IDENT) {
                    error_at(p, b, "expected a binding name in match pattern");
                } else {
                    advance(p);
                    arm.binding = xstrdup(b->text);
                }
                if (!match(p, TOK_RPAREN))
                    error_at(p, peek(p), "expected ')' after pattern binding");
            }
        } else {
            error_at(p, t, "expected a match pattern");
            advance(p);
        }
        if (!match(p, TOK_FATARROW))
            error_at(p, peek(p), "expected '=>' in match arm");
        arm.body = parse_match_arm_body(p);
        e->arms = (MatchArm *)realloc(e->arms, (e->arm_count + 1) * sizeof(MatchArm));
        e->arms[e->arm_count++] = arm;
        match(p, TOK_COMMA);
    }
    if (!match(p, TOK_RBRACE))
        error_at(p, peek(p), "expected '}' after match arms");
}

/* `when cond { ... } else { ... }` is an if-expression; `when value is
 * { Pattern => ... }` is pattern matching. */
static Expr *parse_when_expr(Parser *p, Token *t) {
    Expr *cond = parse_expr(p);
    if (match(p, TOK_IS)) {
        Expr *e = xllvm_expr_new(EX_MATCH, t->line);
        e->a = cond;
        parse_match_arms(p, e);
        return e;
    }
    Expr *e = xllvm_expr_new(EX_IF, t->line);
    e->a = cond;
    e->then_block = parse_block(p);
    if (match(p, TOK_ELSE)) e->else_block = parse_block(p);
    return e;
}

static Expr *parse_primary(Parser *p) {
    Token *t = advance(p);
    Expr *e = NULL;
    switch (t->kind) {
    case TOK_INT: e = xllvm_expr_new(EX_INT, t->line); e->text = xstrdup(t->text); break;
    case TOK_FLOAT: e = xllvm_expr_new(EX_FLOAT, t->line); e->text = xstrdup(t->text); break;
    case TOK_STRING: e = xllvm_expr_new(EX_STRING, t->line); e->text = xstrdup(t->text); break;
    case TOK_TRUE: e = xllvm_expr_new(EX_BOOL, t->line); e->flag = true; break;
    case TOK_FALSE: e = xllvm_expr_new(EX_BOOL, t->line); break;
    case TOK_IDENT:
        if (strcmp(t->text, "null") == 0) { e = xllvm_expr_new(EX_NULL, t->line); break; }
        e = xllvm_expr_new(EX_VAR, t->line); e->text = xstrdup(t->text);
        break;
    case TOK_LPAREN: {
        Expr *inner = parse_expr(p);
        if (!match(p, TOK_RPAREN)) error_at(p, peek(p), "expected ')'");
        return inner;
    }
    case TOK_LBRACKET: {
        e = xllvm_expr_new(EX_ARRAY_LIT, t->line);
        if (!check(p, TOK_RBRACKET)) {
            do {
                if (e->elem_count % 8 == 0)
                    e->elements = (Expr **)realloc(e->elements, (e->elem_count + 8) * sizeof(Expr *));
                e->elements[e->elem_count++] = parse_expr(p);
            } while (match(p, TOK_COMMA));
        }
        if (!match(p, TOK_RBRACKET)) error_at(p, peek(p), "expected ']' after array literal");
        break;
    }
    case TOK_IF: {
        e = parse_if_expr_rest(p, t);
        break;
    }
    case TOK_WHEN: {
        e = parse_when_expr(p, t);
        break;
    }
    case TOK_MATCH: {
        e = xllvm_expr_new(EX_MATCH, t->line);
        e->a = parse_expr(p);
        parse_match_arms(p, e);
        break;
    }
    default:
        error_at(p, t, "expected an expression");
        e = xllvm_expr_new(EX_INT, t->line); e->text = xstrdup("0");
        break;
    }
    return e;
}

static Expr *parse_postfix(Parser *p) {
    Expr *base = parse_primary(p);
    for (;;) {
        Token *t = peek(p);
        /* Postfix operators must stay on the same line as the expression
         * they extend: X uses newlines to separate statements, so a
         * leading '(' on the next line starts a new expression rather
         * than continuing the previous one. */
        bool same_line = t->line == p->last_line;
        if (t->kind == TOK_LPAREN && same_line) {
            advance(p);
            Expr *call = xllvm_expr_new(EX_CALL, t->line);
            if (base->kind == EX_VAR) {
                call->name = xstrdup(base->text);
            } else if (base->kind == EX_FIELD) {
                /* method call: expr.name(args). When the receiver is a bare
                 * identifier it may also name an enum (`TreeOption.Some(x)`),
                 * so keep it as the call qualifier as well. */
                if (base->a && base->a->kind == EX_VAR && base->a->text)
                    call->qualifier = xstrdup(base->a->text);
                call->c = base->a;
                call->name = base->text ? xstrdup(base->text) : NULL;
                free(base->text);
                base->text = NULL;
                base->a = NULL;
                base->kind = EX_VAR; /* neutralized: not used by codegen */
            } else {
                call->c = base;
            }
            if (!check(p, TOK_RPAREN)) {
                do {
                    call->args = (Expr **)realloc(call->args, (call->arg_count + 1) * sizeof(Expr *));
                    call->args[call->arg_count++] = parse_expr(p);
                } while (match(p, TOK_COMMA));
            }
            if (!match(p, TOK_RPAREN)) error_at(p, peek(p), "expected ')' after arguments");
            base = call;
        } else if (t->kind == TOK_LBRACKET && same_line) {
            advance(p);
            Expr *idx = xllvm_expr_new(EX_INDEX, t->line);
            idx->a = base;
            idx->b = parse_expr(p);
            if (!match(p, TOK_RBRACKET)) error_at(p, peek(p), "expected ']' after index");
            base = idx;
        } else if (t->kind == TOK_DOT && same_line) {
            advance(p);
            Token *f = peek(p);
            if (f->kind != TOK_IDENT) { error_at(p, f, "expected a field name after '.'"); break; }
            advance(p);
            Expr *field = xllvm_expr_new(EX_FIELD, t->line);
            field->a = base;
            field->text = xstrdup(f->text);
            base = field;
        } else {
            break;
        }
    }
    return base;
}

static Expr *parse_unary(Parser *p) {
    Token *t = peek(p);
    if (t->kind == TOK_MINUS || t->kind == TOK_BANG || t->kind == TOK_TILDE ||
        t->kind == TOK_NOT) {
        advance(p);
        Expr *e = xllvm_expr_new(EX_UNOP, t->line);
        const char *op = t->kind == TOK_MINUS ? "-" :
                         (t->kind == TOK_BANG || t->kind == TOK_NOT) ? "!" : "~";
        e->text = xstrdup(op);
        e->a = parse_unary(p);
        return e;
    }
    return parse_postfix(p);
}

static Expr *parse_cast(Parser *p) {
    Expr *e = parse_unary(p);
    while (match(p, TOK_AS)) {
        Expr *c = xllvm_expr_new(EX_CAST, e->line);
        c->a = e;
        c->cast_to = parse_type(p);
        e = c;
    }
    return e;
}

static int binop_precedence(TokenKind k) {
    switch (k) {
    case TOK_OROR: case TOK_OR: return 1;
    case TOK_ANDAND: case TOK_AND: return 2;
    case TOK_PIPE: return 3;
    case TOK_CARET: return 4;
    case TOK_AMP: return 5;
    case TOK_EQEQ: case TOK_NOTEQ: return 6;
    case TOK_LT: case TOK_LE: case TOK_GT: case TOK_GE: return 7;
    case TOK_SHL: case TOK_SHR: return 8;
    case TOK_PLUS: case TOK_MINUS: return 9;
    case TOK_STAR: case TOK_SLASH: case TOK_PERCENT: return 10;
    default: return 0;
    }
}

static const char *binop_text(TokenKind k) {
    switch (k) {
    case TOK_PLUS: return "+"; case TOK_MINUS: return "-";
    case TOK_STAR: return "*"; case TOK_SLASH: return "/";
    case TOK_PERCENT: return "%"; case TOK_EQEQ: return "==";
    case TOK_NOTEQ: return "!="; case TOK_LT: return "<";
    case TOK_LE: return "<="; case TOK_GT: return ">";
    case TOK_GE: return ">="; case TOK_ANDAND: case TOK_AND: return "&&";
    case TOK_OROR: case TOK_OR: return "||";
    case TOK_PIPE: return "|"; case TOK_CARET: return "^";
    case TOK_AMP: return "&"; case TOK_SHL: return "<<";
    case TOK_SHR: return ">>";
    default: return "?";
    }
}

static Expr *parse_expr_prec(Parser *p, int min_prec) {
    Expr *lhs = parse_cast(p);
    for (;;) {
        TokenKind k = peek(p)->kind;
        int prec = binop_precedence(k);
        if (prec == 0 || prec < min_prec) break;
        Token *op = advance(p);
        Expr *rhs = parse_expr_prec(p, prec + 1);
        Expr *e = xllvm_expr_new(EX_BINOP, op->line);
        e->text = xstrdup(binop_text(k));
        e->a = lhs; e->b = rhs;
        lhs = e;
    }
    return lhs;
}

static Expr *parse_expr(Parser *p) { return parse_expr_prec(p, 1); }

/* ---------- statements ---------- */

static void block_push(Stmt *block, Stmt *s) {
    if (block->stmt_count % 8 == 0)
        block->stmts = (Stmt **)realloc(block->stmts, (block->stmt_count + 8) * sizeof(Stmt *));
    block->stmts[block->stmt_count++] = s;
}

static Stmt *parse_block(Parser *p) {
    Token *t = peek(p);
    Stmt *block = xllvm_stmt_new(ST_BLOCK, t->line);
    if (!match(p, TOK_LBRACE)) { error_at(p, t, "expected '{'"); return block; }
    while (!check(p, TOK_RBRACE) && !check(p, TOK_EOF)) {
        if (match(p, TOK_SEMI)) continue;
        block_push(block, parse_statement(p));
        if (p->failed) break;
    }
    if (!match(p, TOK_RBRACE)) error_at(p, peek(p), "expected '}'");
    return block;
}

static Stmt *parse_if_stmt(Parser *p) {
    Token *t = advance(p);
    Stmt *s = xllvm_stmt_new(ST_IF, t->line);
    s->cond = parse_expr(p);
    s->then_block = parse_block(p);
    if (match(p, TOK_ELSE)) {
        if (check(p, TOK_IF)) {
            s->else_block = xllvm_stmt_new(ST_BLOCK, t->line);
            block_push(s->else_block, parse_if_stmt(p));
        } else {
            s->else_block = parse_block(p);
        }
    }
    return s;
}

static const char *assign_op_text(TokenKind k) {
    switch (k) {
    case TOK_PLUSEQ: return "+=";
    case TOK_MINUSEQ: return "-=";
    case TOK_STAREQ: return "*=";
    case TOK_SLASHEQ: return "/=";
    default: return "=";
    }
}

static Stmt *parse_statement(Parser *p) {
    Token *t = peek(p);
    switch (t->kind) {
    case TOK_LET: {
        advance(p);
        Stmt *s = xllvm_stmt_new(ST_LET, t->line);
        s->mutable_flag = match(p, TOK_MUTABLE) || match(p, TOK_MUT);
        Token *n = peek(p);
        if (n->kind != TOK_IDENT) error_at(p, n, "expected a variable name after 'let'");
        else advance(p);
        s->name = xstrdup(n->text);
        if (match(p, TOK_COLON)) s->declared_type = parse_type(p);
        if (match(p, TOK_ASSIGN)) s->value = parse_expr(p);
        else if (!s->declared_type) error_at(p, peek(p), "expected '=' or a type annotation");
        match(p, TOK_SEMI);
        return s;
    }
    case TOK_RETURN: {
        advance(p);
        Stmt *s = xllvm_stmt_new(ST_RETURN, t->line);
        TokenKind k = peek(p)->kind;
        if (k != TOK_RBRACE && k != TOK_EOF && k != TOK_SEMI) s->value = parse_expr(p);
        match(p, TOK_SEMI);
        return s;
    }
    case TOK_BREAK: advance(p); match(p, TOK_SEMI); return xllvm_stmt_new(ST_BREAK, t->line);
    case TOK_CONTINUE: advance(p); match(p, TOK_SEMI); return xllvm_stmt_new(ST_CONTINUE, t->line);
    case TOK_UNSAFE: {
        advance(p);
        Stmt *block = parse_block(p);
        block->line = t->line;
        return block;
    }
    case TOK_IF: return parse_if_stmt(p);
    case TOK_WHILE: {
        advance(p);
        Stmt *s = xllvm_stmt_new(ST_WHILE, t->line);
        s->cond = parse_expr(p);
        s->body = parse_block(p);
        return s;
    }
    case TOK_LOOP: {
        advance(p);
        Stmt *s = xllvm_stmt_new(ST_LOOP, t->line);
        s->body = parse_block(p);
        return s;
    }
    case TOK_FOR: {
        advance(p);
        Stmt *s = xllvm_stmt_new(ST_FOR, t->line);
        match(p, TOK_LET);
        Token *n = peek(p);
        if (n->kind != TOK_IDENT) error_at(p, n, "expected a loop variable after 'for'");
        else advance(p);
        s->name = xstrdup(n->text);
        if (!match(p, TOK_IN)) error_at(p, peek(p), "expected 'in' in for statement");
        Expr *first = parse_expr(p);
        if (check(p, TOK_DOTDOT) || check(p, TOK_DOTDOTEQ)) {
            Token *r = advance(p);
            Expr *range = xllvm_expr_new(EX_RANGE, r->line);
            range->a = first;
            range->b = parse_expr(p);
            range->flag = (r->kind == TOK_DOTDOTEQ);
            range->text = xstrdup(range->flag ? "..=" : "..");
            s->iterable = range;
            s->range_inclusive = range->flag;
        } else {
            s->iterable = first;
        }
        s->body = parse_block(p);
        return s;
    }
    default: {
        Expr *target = parse_expr(p);
        TokenKind k = peek(p)->kind;
        if ((k == TOK_ASSIGN || k == TOK_PLUSEQ || k == TOK_MINUSEQ ||
             k == TOK_STAREQ || k == TOK_SLASHEQ) &&
            (target->kind == EX_VAR || target->kind == EX_INDEX || target->kind == EX_FIELD)) {
            Token *op = advance(p);
            Stmt *s = xllvm_stmt_new(ST_ASSIGN, op->line);
            s->target = target;
            s->name = xstrdup(assign_op_text(k));
            s->value = parse_expr(p);
            match(p, TOK_SEMI);
            return s;
        }
        Stmt *s = xllvm_stmt_new(ST_EXPR, t->line);
        s->value = target;
        match(p, TOK_SEMI);
        return s;
    }
    }
}

/* ---------- declarations & program ---------- */

static void parse_class(Parser *p, ClassDecl *out) {
    bool is_struct = check(p, TOK_STRUCT);
    advance(p); /* 'class' or 'struct' */
    memset(out, 0, sizeof(*out));
    out->is_struct = is_struct;
    Token *n = peek(p);
    if (n->kind != TOK_IDENT) error_at(p, n, "expected a class name");
    else advance(p);
    out->name = xstrdup(n->text);
    if (!match(p, TOK_LBRACE)) { error_at(p, peek(p), "expected '{' in class declaration"); return; }
    while (!check(p, TOK_RBRACE) && !check(p, TOK_EOF)) {
        if (match(p, TOK_SEMI) || match(p, TOK_COMMA)) continue;
        match(p, TOK_PRIVATE) || match(p, TOK_PUBLIC) || match(p, TOK_PROTECTED);
        if (match(p, TOK_LET)) {
            match(p, TOK_MUTABLE) || match(p, TOK_MUT);
            Token *f = peek(p);
            if (f->kind != TOK_IDENT) { error_at(p, f, "expected a field name"); advance(p); continue; }
            advance(p);
            if (!match(p, TOK_COLON)) error_at(p, peek(p), "expected ':' after field name");
            Type *ft = parse_type(p);
            out->fields = (FieldDecl *)realloc(out->fields, (out->field_count + 1) * sizeof(FieldDecl));
            out->fields[out->field_count].name = xstrdup(f->text);
            out->fields[out->field_count].type = ft;
            out->field_count++;
            match(p, TOK_SEMI);
        } else if (is_struct && check(p, TOK_IDENT) && peek_n(p, 1)->kind == TOK_COLON) {
            /* struct plain field: `x: integer` (no `let`) */
            Token *f = peek(p);
            advance(p);   /* name */
            advance(p);   /* ':' */
            Type *ft = parse_type(p);
            out->fields = (FieldDecl *)realloc(out->fields, (out->field_count + 1) * sizeof(FieldDecl));
            out->fields[out->field_count].name = xstrdup(f->text);
            out->fields[out->field_count].type = ft;
            out->field_count++;
            match(p, TOK_SEMI);
        } else if (match(p, TOK_NEW)) {
            FnDecl m; memset(&m, 0, sizeof(m));
            m.is_constructor = true;
            m.class_name = xstrdup(out->name);
            m.name = xstrdup("new");
            if (!match(p, TOK_LPAREN)) error_at(p, peek(p), "expected '(' after 'new'");
            if (!check(p, TOK_RPAREN)) {
                do {
                    Token *pn = peek(p);
                    if (pn->kind != TOK_IDENT) { error_at(p, pn, "expected a parameter name"); advance(p); }
                    else advance(p);
                    if (!match(p, TOK_COLON)) error_at(p, peek(p), "expected ':' after parameter name");
                    Type *pt = parse_type(p);
                    m.params = (Param *)realloc(m.params, (m.param_count + 1) * sizeof(Param));
                    m.params[m.param_count].name = xstrdup(pn->text);
                    m.params[m.param_count].type = pt;
                    m.param_count++;
                } while (match(p, TOK_COMMA));
            }
            if (!match(p, TOK_RPAREN)) error_at(p, peek(p), "expected ')' after parameters");
            m.body = parse_block(p);
            out->methods = (FnDecl *)realloc(out->methods, (out->method_count + 1) * sizeof(FnDecl));
            out->methods[out->method_count++] = m;
        } else if (match(p, TOK_FUNCTION)) {
            FnDecl m; memset(&m, 0, sizeof(m));
            m.class_name = xstrdup(out->name);
            Token *fn = peek(p);
            if (fn->kind != TOK_IDENT) error_at(p, fn, "expected a method name");
            else advance(p);
            m.name = xstrdup(fn->text);
            if (!match(p, TOK_LPAREN)) error_at(p, peek(p), "expected '(' after method name");
            if (!check(p, TOK_RPAREN)) {
                do {
                    Token *pn = peek(p);
                    if (pn->kind != TOK_IDENT) { error_at(p, pn, "expected a parameter name"); advance(p); }
                    else advance(p);
                    if (!match(p, TOK_COLON)) error_at(p, peek(p), "expected ':' after parameter name");
                    Type *pt = parse_type(p);
                    m.params = (Param *)realloc(m.params, (m.param_count + 1) * sizeof(Param));
                    m.params[m.param_count].name = xstrdup(pn->text);
                    m.params[m.param_count].type = pt;
                    m.param_count++;
                } while (match(p, TOK_COMMA));
            }
            if (!match(p, TOK_RPAREN)) error_at(p, peek(p), "expected ')' after parameters");
            if (match(p, TOK_ARROW)) m.return_type = parse_type(p);
            if (match(p, TOK_ASSIGN)) m.expr_body = parse_expr(p);
            else m.body = parse_block(p);
            out->methods = (FnDecl *)realloc(out->methods, (out->method_count + 1) * sizeof(FnDecl));
            out->methods[out->method_count++] = m;
        } else {
            error_at(p, peek(p), "expected a field, 'new' or 'function' in class body");
            advance(p);
        }
    }
    match(p, TOK_RBRACE);
}

static void parse_enum(Parser *p, EnumDecl *out) {
    advance(p); /* 'enum' */
    memset(out, 0, sizeof(*out));
    Token *n = peek(p);
    if (n->kind != TOK_IDENT) error_at(p, n, "expected an enum name");
    else advance(p);
    out->name = xstrdup(n->text);
    if (!match(p, TOK_LBRACE)) {
        error_at(p, peek(p), "expected '{' in enum declaration");
        return;
    }
    while (!check(p, TOK_RBRACE) && !check(p, TOK_EOF)) {
        if (match(p, TOK_COMMA) || match(p, TOK_SEMI)) continue;
        Token *v = peek(p);
        if (v->kind != TOK_IDENT) {
            error_at(p, v, "expected an enum variant name");
            advance(p);
            continue;
        }
        advance(p);
        out->variants = (char **)realloc(out->variants,
                                         (out->variant_count + 1) * sizeof(char *));
        out->variant_types = (Type **)realloc(out->variant_types,
                                              (out->variant_count + 1) * sizeof(Type *));
        out->variants[out->variant_count] = xstrdup(v->text);
        out->variant_types[out->variant_count] = NULL;
        out->variant_count++;
        if (match(p, TOK_LPAREN)) {
            Type *pt = parse_type(p);
            out->variant_types[out->variant_count - 1] = pt;
            /* Ignore additional payload types; the subset uses one. */
            while (match(p, TOK_COMMA)) (void)parse_type(p);
            if (!match(p, TOK_RPAREN))
                error_at(p, peek(p), "expected ')' after variant payload type");
        }
        match(p, TOK_COMMA);
    }
    if (!match(p, TOK_RBRACE)) error_at(p, peek(p), "expected '}' after enum body");
}

static void parse_params(Parser *p, FnDecl *out) {
    if (!check(p, TOK_RPAREN)) {
        do {
            Token *pn = peek(p);
            if (pn->kind != TOK_IDENT) { error_at(p, pn, "expected a parameter name"); advance(p); }
            else advance(p);
            if (!match(p, TOK_COLON)) error_at(p, peek(p), "expected ':' after parameter name");
            Type *pt = parse_type(p);
            out->params = (Param *)realloc(out->params, (out->param_count + 1) * sizeof(Param));
            out->params[out->param_count].name = xstrdup(pn->text);
            out->params[out->param_count].type = pt;
            out->param_count++;
        } while (match(p, TOK_COMMA));
    }
}

static void parse_function(Parser *p, FnDecl *out) {
    advance(p); /* 'function' */
    memset(out, 0, sizeof(*out));
    Token *n = peek(p);
    if (n->kind != TOK_IDENT) error_at(p, n, "expected a function name");
    else advance(p);
    out->name = xstrdup(n->text);
    if (!match(p, TOK_LPAREN)) error_at(p, peek(p), "expected '(' after function name");
    parse_params(p, out);
    if (!match(p, TOK_RPAREN)) error_at(p, peek(p), "expected ')' after parameters");
    if (match(p, TOK_ARROW)) out->return_type = parse_type(p);
    if (match(p, TOK_ASSIGN)) out->expr_body = parse_expr(p);
    else out->body = parse_block(p);
}

static void skip_path(Parser *p, StrBuf *out) {
    Token *t = peek(p);
    if (t->kind == TOK_IDENT) {
        if (out) sb_puts(out, t->text);
        advance(p);
    }
    while (match(p, TOK_DOT)) {
        Token *n = peek(p);
        if (n->kind == TOK_IDENT) {
            if (out) { sb_putc(out, '.'); sb_puts(out, n->text); }
            advance(p);
        } else break;
    }
}

Program *xllvm_parse(TokenStream *ts) {
    Parser p = { .ts = ts, .pos = 0, .last_line = 1, .failed = false };
    Program *prog = (Program *)calloc(1, sizeof(Program));
    prog->top_level = xllvm_stmt_new(ST_BLOCK, 1);
    while (!check(&p, TOK_EOF) && !p.failed) {
        if (match(&p, TOK_SEMI)) continue;
        if (check(&p, TOK_MODULE)) { advance(&p); skip_path(&p, NULL); match(&p, TOK_SEMI); continue; }
        if (check(&p, TOK_IMPORT)) {
            advance(&p);
            StrBuf path; sb_init(&path);
            skip_path(&p, &path);
            match(&p, TOK_SEMI);
            prog->imports = (char **)realloc(prog->imports, (prog->import_count + 1) * sizeof(char *));
            prog->imports[prog->import_count++] = path.buf;
            continue;
        }
        if (match(&p, TOK_EXPORT)) continue;
        if (check(&p, TOK_ENUM)) {
            prog->enums = (EnumDecl *)realloc(prog->enums, (prog->enum_count + 1) * sizeof(EnumDecl));
            parse_enum(&p, &prog->enums[prog->enum_count]);
            prog->enum_count++;
        } else if (check(&p, TOK_CLASS) || check(&p, TOK_STRUCT)) {
            prog->classes = (ClassDecl *)realloc(prog->classes, (prog->class_count + 1) * sizeof(ClassDecl));
            parse_class(&p, &prog->classes[prog->class_count]);
            prog->class_count++;
        } else if (check(&p, TOK_FUNCTION)) {
            prog->functions = (FnDecl *)realloc(prog->functions, (prog->function_count + 1) * sizeof(FnDecl));
            parse_function(&p, &prog->functions[prog->function_count]);
            if (strcmp(prog->functions[prog->function_count].name, "main") == 0)
                prog->has_user_main = true;
            prog->function_count++;
        } else if (check(&p, TOK_CONST)) {
            advance(&p);
            ConstDecl cd; memset(&cd, 0, sizeof(cd));
            Token *n = peek(&p);
            if (n->kind != TOK_IDENT) error_at(&p, n, "expected a constant name");
            else advance(&p);
            cd.name = xstrdup(n->text);
            if (match(&p, TOK_COLON)) cd.type = parse_type(&p);
            if (!match(&p, TOK_ASSIGN)) error_at(&p, peek(&p), "expected '=' in const declaration");
            cd.value = parse_expr(&p);
            match(&p, TOK_SEMI);
            prog->consts = (ConstDecl *)realloc(prog->consts, (prog->const_count + 1) * sizeof(ConstDecl));
            prog->consts[prog->const_count++] = cd;
        } else if (check(&p, TOK_EXTERNAL)) {
            advance(&p);
            if (check(&p, TOK_STRING)) advance(&p); /* "c" */
            ExternDecl ed; memset(&ed, 0, sizeof(ed));
            if (check(&p, TOK_IDENT) && strcmp(peek(&p)->text, "variable") == 0) {
                advance(&p);
                ed.is_variable = true;
            } else if (!match(&p, TOK_FUNCTION)) {
                error_at(&p, peek(&p), "expected 'function' or 'variable' after 'external'");
            }
            Token *n = peek(&p);
            if (n->kind != TOK_IDENT) error_at(&p, n, "expected an external name");
            else advance(&p);
            ed.name = xstrdup(n->text);
            if (ed.is_variable) {
                if (!match(&p, TOK_COLON)) error_at(&p, peek(&p), "expected ':' after external variable");
                ed.return_type = parse_type(&p);
            } else {
                FnDecl tmp; memset(&tmp, 0, sizeof(tmp));
                if (!match(&p, TOK_LPAREN)) error_at(&p, peek(&p), "expected '(' in external declaration");
                parse_params(&p, &tmp);
                if (!match(&p, TOK_RPAREN)) error_at(&p, peek(&p), "expected ')' in external declaration");
                ed.return_type = match(&p, TOK_ARROW) ? parse_type(&p) : ty_void();
                ed.params = tmp.params;
                ed.param_count = tmp.param_count;
            }
            match(&p, TOK_SEMI);
            prog->externs = (ExternDecl *)realloc(prog->externs, (prog->extern_count + 1) * sizeof(ExternDecl));
            prog->externs[prog->extern_count++] = ed;
        } else {
            block_push(prog->top_level, parse_statement(&p));
        }
    }
    if (p.failed) { xllvm_program_free(prog); return NULL; }
    return prog;
}

/* ---------- ownership ---------- */

static void free_type(Type *t) {
    /* Types are aliased across the AST; leaked for the process lifetime. */
    (void)t;
}

static void free_stmt(Stmt *s);

static void free_expr(Expr *e) {
    if (!e) return;
    free(e->text); free(e->name); free(e->builtin);
    free(e->qualifier); free(e->enum_name);
    free_expr(e->a); free_expr(e->b); free_expr(e->c);
    for (size_t i = 0; i < e->elem_count; i++) free_expr(e->elements[i]);
    free(e->elements);
    for (size_t i = 0; i < e->arg_count; i++) free_expr(e->args[i]);
    free(e->args);
    for (size_t i = 0; i < e->arm_count; i++) {
        free(e->arms[i].enum_name);
        free(e->arms[i].variant);
        free(e->arms[i].binding);
        free_stmt(e->arms[i].body);
    }
    free(e->arms);
    free_type(e->cast_to); free_type(e->type);
    free(e);
}

static void free_stmt(Stmt *s) {
    if (!s) return;
    free(s->name);
    free_type(s->declared_type); free_type(s->type);
    free_expr(s->target); free_expr(s->value); free_expr(s->cond); free_expr(s->iterable);
    free_stmt(s->body); free_stmt(s->then_block); free_stmt(s->else_block);
    for (size_t i = 0; i < s->stmt_count; i++) free_stmt(s->stmts[i]);
    free(s->stmts);
    free(s);
}

static void free_fn(FnDecl *f) {
    free(f->name); free(f->class_name);
    free_type(f->return_type); free_type(f->resolved_return);
    for (size_t j = 0; j < f->param_count; j++) { free(f->params[j].name); free_type(f->params[j].type); }
    free(f->params);
    free_stmt(f->body);
    free_expr(f->expr_body);
}

void xllvm_program_free(Program *p) {
    if (!p) return;
    for (size_t i = 0; i < p->class_count; i++) {
        free(p->classes[i].name);
        for (size_t j = 0; j < p->classes[i].field_count; j++) {
            free(p->classes[i].fields[j].name);
            free_type(p->classes[i].fields[j].type);
        }
        free(p->classes[i].fields);
        for (size_t j = 0; j < p->classes[i].method_count; j++) free_fn(&p->classes[i].methods[j]);
        free(p->classes[i].methods);
    }
    free(p->classes);
    for (size_t i = 0; i < p->enum_count; i++) {
        free(p->enums[i].name);
        for (size_t j = 0; j < p->enums[i].variant_count; j++) {
            free(p->enums[i].variants[j]);
            free_type(p->enums[i].variant_types[j]);
        }
        free(p->enums[i].variants);
        free(p->enums[i].variant_types);
    }
    free(p->enums);
    for (size_t i = 0; i < p->function_count; i++) free_fn(&p->functions[i]);
    free(p->functions);
    for (size_t i = 0; i < p->extern_count; i++) {
        free(p->externs[i].name);
        for (size_t j = 0; j < p->externs[i].param_count; j++) {
            free(p->externs[i].params[j].name);
            free_type(p->externs[i].params[j].type);
        }
        free(p->externs[i].params);
        free_type(p->externs[i].return_type);
    }
    free(p->externs);
    for (size_t i = 0; i < p->const_count; i++) {
        free(p->consts[i].name);
        free_expr(p->consts[i].value);
        free_type(p->consts[i].type);
    }
    free(p->consts);
    for (size_t i = 0; i < p->import_count; i++) free(p->imports[i]);
    free(p->imports);
    free_stmt(p->top_level);
    free(p);
}

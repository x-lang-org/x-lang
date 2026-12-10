/* xllvm lexer: X source -> token stream. C23. */

#include "xllvm/lexer.h"
#include <ctype.h>

static void push(TokenStream *ts, TokenKind kind, const char *start, size_t len,
                 int line, int col) {
    if (ts->count == ts->cap) {
        ts->cap = ts->cap ? ts->cap * 2 : 256;
        ts->tokens = (Token *)realloc(ts->tokens, ts->cap * sizeof(Token));
    }
    Token *t = &ts->tokens[ts->count++];
    t->kind = kind;
    t->text = xstrndup(start, len);
    t->line = line;
    t->col = col;
}

static bool is_ident_start(char c) { return isalpha((unsigned char)c) || c == '_'; }
static bool is_ident_char(char c) { return isalnum((unsigned char)c) || c == '_'; }

static TokenKind keyword_kind(const char *s, size_t n) {
    struct { const char *word; TokenKind kind; } table[] = {
        {"function", TOK_FUNCTION}, {"let", TOK_LET}, {"mutable", TOK_MUTABLE},
        {"mut", TOK_MUT}, {"const", TOK_CONST},
        {"if", TOK_IF}, {"else", TOK_ELSE}, {"while", TOK_WHILE},
        {"for", TOK_FOR}, {"in", TOK_IN}, {"loop", TOK_LOOP},
        {"return", TOK_RETURN}, {"break", TOK_BREAK}, {"continue", TOK_CONTINUE},
        {"class", TOK_CLASS}, {"struct", TOK_STRUCT}, {"new", TOK_NEW},
        {"enum", TOK_ENUM}, {"when", TOK_WHEN}, {"match", TOK_MATCH},
        {"is", TOK_IS},
        {"private", TOK_PRIVATE}, {"public", TOK_PUBLIC},
        {"protected", TOK_PROTECTED}, {"true", TOK_TRUE}, {"false", TOK_FALSE},
        {"as", TOK_AS}, {"unsafe", TOK_UNSAFE}, {"external", TOK_EXTERNAL},
        {"import", TOK_IMPORT}, {"module", TOK_MODULE}, {"export", TOK_EXPORT},
        {"and", TOK_AND}, {"or", TOK_OR}, {"not", TOK_NOT},
    };
    for (size_t i = 0; i < sizeof(table) / sizeof(table[0]); i++) {
        if (strlen(table[i].word) == n && memcmp(s, table[i].word, n) == 0)
            return table[i].kind;
    }
    return TOK_IDENT;
}

const char *xllvm_token_name(TokenKind kind) {
    switch (kind) {
    case TOK_EOF: return "end of file";
    case TOK_INT: return "integer literal";
    case TOK_FLOAT: return "float literal";
    case TOK_STRING: return "string literal";
    case TOK_IDENT: return "identifier";
    case TOK_FUNCTION: return "'function'";
    case TOK_LET: return "'let'";
    case TOK_CONST: return "'const'";
    case TOK_IF: return "'if'";
    case TOK_ELSE: return "'else'";
    case TOK_WHILE: return "'while'";
    case TOK_FOR: return "'for'";
    case TOK_IN: return "'in'";
    case TOK_LOOP: return "'loop'";
    case TOK_RETURN: return "'return'";
    case TOK_BREAK: return "'break'";
    case TOK_CONTINUE: return "'continue'";
    case TOK_CLASS: return "'class'";
    case TOK_STRUCT: return "'struct'";
    case TOK_NEW: return "'new'";
    case TOK_ENUM: return "'enum'";
    case TOK_WHEN: return "'when'";
    case TOK_MATCH: return "'match'";
    case TOK_IS: return "'is'";
    case TOK_AS: return "'as'";
    case TOK_UNSAFE: return "'unsafe'";
    case TOK_EXTERNAL: return "'external'";
    case TOK_IMPORT: return "'import'";
    case TOK_MODULE: return "'module'";
    case TOK_EXPORT: return "'export'";
    case TOK_AND: return "'and'";
    case TOK_OR: return "'or'";
    case TOK_NOT: return "'not'";
    case TOK_PLUS: return "'+'";
    case TOK_MINUS: return "'-'";
    case TOK_STAR: return "'*'";
    case TOK_SLASH: return "'/'";
    case TOK_PERCENT: return "'%'";
    case TOK_AMP: return "'&'";
    case TOK_PIPE: return "'|'";
    case TOK_CARET: return "'^'";
    case TOK_TILDE: return "'~'";
    case TOK_SHL: return "'<<'";
    case TOK_SHR: return "'>>'";
    case TOK_EQEQ: return "'=='";
    case TOK_NOTEQ: return "'!='";
    case TOK_LT: return "'<'";
    case TOK_LE: return "'<='";
    case TOK_GT: return "'>'";
    case TOK_GE: return "'>='";
    case TOK_ANDAND: return "'&&'";
    case TOK_OROR: return "'||'";
    case TOK_BANG: return "'!'";
    case TOK_ASSIGN: return "'='";
    case TOK_PLUSEQ: return "'+='";
    case TOK_MINUSEQ: return "'-='";
    case TOK_STAREQ: return "'*='";
    case TOK_SLASHEQ: return "'/='";
    case TOK_ARROW: return "'->'";
    case TOK_DOTDOT: return "'..'";
    case TOK_DOTDOTEQ: return "'..='";
    case TOK_FATARROW: return "'=>'";
    case TOK_LPAREN: return "'('";
    case TOK_RPAREN: return "')'";
    case TOK_LBRACE: return "'{'";
    case TOK_RBRACE: return "'}'";
    case TOK_LBRACKET: return "'['";
    case TOK_RBRACKET: return "']'";
    case TOK_COMMA: return "','";
    case TOK_COLON: return "':'";
    case TOK_SEMI: return "';'";
    case TOK_DOT: return "'.'";
    default: return "token";
    }
}

bool xllvm_lex(const char *source, const char *filename, TokenStream *out) {
    memset(out, 0, sizeof(*out));
    out->filename = filename;
    const char *p = source;
    int line = 1, col = 1;
    bool ok = true;

#define ADVANCE(n) do { for (int _i = 0; _i < (n); _i++) { if (*p == '\n') { line++; col = 1; } else col++; p++; } } while (0)

    while (*p && ok) {
        char c = *p;
        int start_line = line, start_col = col;
        const char *start = p;

        if (c == ' ' || c == '\t' || c == '\r' || c == '\n') { ADVANCE(1); continue; }
        if (c == '/' && p[1] == '/') { while (*p && *p != '\n') ADVANCE(1); continue; }
        if (c == '/' && p[1] == '*') {
            ADVANCE(2);
            while (*p && !(p[0] == '*' && p[1] == '/')) ADVANCE(1);
            if (*p) ADVANCE(2);
            continue;
        }
        if (is_ident_start(c)) {
            while (is_ident_char(*p)) ADVANCE(1);
            push(out, keyword_kind(start, (size_t)(p - start)), start,
                 (size_t)(p - start), start_line, start_col);
            continue;
        }
        if (isdigit((unsigned char)c)) {
            bool is_float = false;
            if (c == '0' && (p[1] == 'x' || p[1] == 'X')) {
                ADVANCE(2);
                while (isxdigit((unsigned char)*p)) ADVANCE(1);
                push(out, TOK_INT, start, (size_t)(p - start), start_line, start_col);
                continue;
            }
            while (isdigit((unsigned char)*p)) ADVANCE(1);
            if (*p == '.' && isdigit((unsigned char)p[1])) {
                is_float = true;
                ADVANCE(1);
                while (isdigit((unsigned char)*p)) ADVANCE(1);
            }
            if (*p == 'e' || *p == 'E') {
                const char *q = p + 1;
                if (*q == '+' || *q == '-') q++;
                if (isdigit((unsigned char)*q)) {
                    is_float = true;
                    while (p < q) ADVANCE(1);
                    while (isdigit((unsigned char)*p)) ADVANCE(1);
                }
            }
            push(out, is_float ? TOK_FLOAT : TOK_INT, start,
                 (size_t)(p - start), start_line, start_col);
            continue;
        }
        if (c == '\'') {
            /* character literal: one (optionally escaped) character. */
            ADVANCE(1);
            int code = 0;
            if (!*p) {
                fprintf(stderr, "%s:%d:%d: error: unterminated character literal\n",
                        filename, start_line, start_col);
                ok = false;
            } else if (*p == '\\' && p[1]) {
                switch (p[1]) {
                case 'n': code = '\n'; break;
                case 't': code = '\t'; break;
                case 'r': code = '\r'; break;
                case '0': code = '\0'; break;
                case '\\': code = '\\'; break;
                case '\'': code = '\''; break;
                case '"': code = '"'; break;
                default: code = (unsigned char)p[1]; break;
                }
                ADVANCE(2);
            } else {
                code = (unsigned char)*p;
                ADVANCE(1);
            }
            if (*p == '\'') ADVANCE(1);
            else {
                fprintf(stderr, "%s:%d:%d: error: unterminated character literal\n",
                        filename, start_line, start_col);
                ok = false;
            }
            char buf[16];
            int n = snprintf(buf, sizeof(buf), "%d", code);
            push(out, TOK_INT, buf, (size_t)n, start_line, start_col);
            continue;
        }
        if (c == '"') {
            ADVANCE(1);
            StrBuf sb; sb_init(&sb);
            bool closed = false;
            while (*p) {
                if (*p == '"') { ADVANCE(1); closed = true; break; }
                if (*p == '\\' && p[1]) {
                    char e = p[1];
                    char decoded;
                    switch (e) {
                    case 'n': decoded = '\n'; break;
                    case 't': decoded = '\t'; break;
                    case 'r': decoded = '\r'; break;
                    case '\\': decoded = '\\'; break;
                    case '"': decoded = '"'; break;
                    case '0': decoded = '\0'; break;
                    default: decoded = e; break;
                    }
                    sb_putc(&sb, decoded);
                    ADVANCE(2);
                    continue;
                }
                sb_putc(&sb, *p);
                ADVANCE(1);
            }
            if (!closed) {
                fprintf(stderr, "%s:%d:%d: error: unterminated string literal\n",
                        filename, start_line, start_col);
                ok = false;
            }
            if (out->count == out->cap) {
                out->cap = out->cap ? out->cap * 2 : 256;
                out->tokens = (Token *)realloc(out->tokens, out->cap * sizeof(Token));
            }
            Token *t = &out->tokens[out->count++];
            t->kind = TOK_STRING;
            t->text = sb.buf; /* ownership transfer */
            t->line = start_line; t->col = start_col;
            continue;
        }

        /* operators & punctuation, longest match first */
        TokenKind kind = TOK_EOF;
        int len = 1;
        char c2 = p[1];
        switch (c) {
        case '+': kind = c2 == '=' ? TOK_PLUSEQ : TOK_PLUS; len = c2 == '=' ? 2 : 1; break;
        case '-':
            if (c2 == '>') { kind = TOK_ARROW; len = 2; }
            else if (c2 == '=') { kind = TOK_MINUSEQ; len = 2; }
            else kind = TOK_MINUS;
            break;
        case '*': kind = c2 == '=' ? TOK_STAREQ : TOK_STAR; len = c2 == '=' ? 2 : 1; break;
        case '/': kind = c2 == '=' ? TOK_SLASHEQ : TOK_SLASH; len = c2 == '=' ? 2 : 1; break;
        case '%': kind = TOK_PERCENT; break;
        case '=': kind = c2 == '=' ? TOK_EQEQ : (c2 == '>' ? TOK_FATARROW : TOK_ASSIGN); len = (c2 == '=' || c2 == '>') ? 2 : 1; break;
        case '!': kind = c2 == '=' ? TOK_NOTEQ : TOK_BANG; len = c2 == '=' ? 2 : 1; break;
        case '<':
            if (c2 == '=') { kind = TOK_LE; len = 2; }
            else if (c2 == '<') { kind = TOK_SHL; len = 2; }
            else { kind = TOK_LT; }
            break;
        case '>':
            if (c2 == '=') { kind = TOK_GE; len = 2; }
            else if (c2 == '>') { kind = TOK_SHR; len = 2; }
            else { kind = TOK_GT; }
            break;
        case '&': kind = c2 == '&' ? TOK_ANDAND : TOK_AMP; len = c2 == '&' ? 2 : 1; break;
        case '|': kind = c2 == '|' ? TOK_OROR : TOK_PIPE; len = c2 == '|' ? 2 : 1; break;
        case '^': kind = TOK_CARET; break;
        case '~': kind = TOK_TILDE; break;
        case '.':
            if (c2 == '.' && p[2] == '=') { kind = TOK_DOTDOTEQ; len = 3; }
            else if (c2 == '.') { kind = TOK_DOTDOT; len = 2; }
            else kind = TOK_DOT;
            break;
        case '(': kind = TOK_LPAREN; break;
        case ')': kind = TOK_RPAREN; break;
        case '{': kind = TOK_LBRACE; break;
        case '}': kind = TOK_RBRACE; break;
        case '[': kind = TOK_LBRACKET; break;
        case ']': kind = TOK_RBRACKET; break;
        case ',': kind = TOK_COMMA; break;
        case ':': kind = TOK_COLON; break;
        case ';': kind = TOK_SEMI; break;
        default: kind = TOK_EOF; break;
        }
        if (kind == TOK_EOF) {
            fprintf(stderr, "%s:%d:%d: error: unexpected character '%c'\n",
                    filename, line, col, c);
            ok = false;
            ADVANCE(1);
            continue;
        }
        push(out, kind, start, (size_t)len, start_line, start_col);
        ADVANCE(len);
    }
    push(out, TOK_EOF, p, 0, line, col);
#undef ADVANCE
    return ok;
}

void xllvm_tokens_free(TokenStream *ts) {
    for (size_t i = 0; i < ts->count; i++) free(ts->tokens[i].text);
    free(ts->tokens);
    memset(ts, 0, sizeof(*ts));
}

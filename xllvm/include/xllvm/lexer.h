#ifndef XLLVM_LEXER_H
#define XLLVM_LEXER_H

#include "xllvm/common.h"

typedef enum {
    TOK_EOF,
    TOK_INT,      /* decimal or 0x hex digits */
    TOK_FLOAT,
    TOK_STRING,   /* decoded contents (no quotes) */
    TOK_IDENT,
    /* keywords */
    TOK_FUNCTION, TOK_LET, TOK_MUTABLE, TOK_MUT, TOK_CONST,
    TOK_IF, TOK_ELSE, TOK_WHILE, TOK_FOR, TOK_IN, TOK_LOOP,
    TOK_RETURN, TOK_BREAK, TOK_CONTINUE,
    TOK_CLASS, TOK_STRUCT, TOK_NEW,
    TOK_ENUM,
    TOK_WHEN, TOK_MATCH, TOK_IS,
    TOK_PRIVATE, TOK_PUBLIC, TOK_PROTECTED,
    TOK_TRUE, TOK_FALSE,
    TOK_AS, TOK_UNSAFE, TOK_EXTERNAL, TOK_IMPORT, TOK_MODULE, TOK_EXPORT,
    TOK_AND, TOK_OR, TOK_NOT,
    /* punctuation / operators */
    TOK_PLUS, TOK_MINUS, TOK_STAR, TOK_SLASH, TOK_PERCENT,
    TOK_AMP, TOK_PIPE, TOK_CARET, TOK_TILDE, TOK_SHL, TOK_SHR,
    TOK_EQEQ, TOK_NOTEQ, TOK_LT, TOK_LE, TOK_GT, TOK_GE,
    TOK_ANDAND, TOK_OROR, TOK_BANG,
    TOK_ASSIGN, TOK_PLUSEQ, TOK_MINUSEQ, TOK_STAREQ, TOK_SLASHEQ,
    TOK_ARROW, TOK_DOTDOT, TOK_DOTDOTEQ, TOK_FATARROW,
    TOK_LPAREN, TOK_RPAREN, TOK_LBRACE, TOK_RBRACE,
    TOK_LBRACKET, TOK_RBRACKET, TOK_COMMA, TOK_COLON, TOK_SEMI, TOK_DOT,
} TokenKind;

typedef struct {
    TokenKind kind;
    char *text;
    int line;
    int col;
} Token;

typedef struct {
    Token *tokens;
    size_t count;
    size_t cap;
    const char *filename;
} TokenStream;

bool xllvm_lex(const char *source, const char *filename, TokenStream *out);
void xllvm_tokens_free(TokenStream *ts);
const char *xllvm_token_name(TokenKind kind);

#endif /* XLLVM_LEXER_H */

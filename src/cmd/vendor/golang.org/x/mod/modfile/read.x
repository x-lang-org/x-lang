// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/modfile/read.go
module modfile

import bytes
import errors
import fmt
import os
import slices
import strconv
import strings
import unicode
import unicode.utf8

// A Position describes an arbitrary source position in a file, including the
// file, line, column, and byte offset.
export struct Position {
    export line: integer,
    export line_rune: integer,
    export byte: integer,
}

// Position.add returns the position at the end of s, assuming it starts at p.
function (mutable p: Position).add(mutable s: string) -> Position {
    p.byte += s.length()
    {
        let n = strings::count(s, "\n")
        if n > 0 {
            p.line += n
            s = s[strings::last_index(s, "\n") + 1..]
            p.line_rune = 1
        }
    }
    p.line_rune += utf8::rune_count_in_string(s)
    return p
}

// An Expr represents an input element.
export interface Expr {
    function span() -> (Position, Position)
    function comment() -> &Comments
}

// A Comment represents a single // comment.
export struct Comment {
    export start: Position,
    export token: string,
    export suffix: boolean,
}

// Comments collects the comments associated with an expression.
export struct Comments {
    export before: [Comment],
    export suffix: [Comment],
    export after: [Comment],
}

// Comments.comment returns the receiver. This isn't useful by itself, but
// a `Comments` struct is embedded into all the expression
// implementation types, and this gives each of those a Comment
// method to satisfy the Expr interface.
export function (c: &Comments).comment() -> &Comments {
    return c
}

// A FileSyntax represents an entire go.mod file.
export struct FileSyntax {
    export name: string,
    export comments: Comments,
    export stmt: [Expr],
}

export function (self_recv: &FileSyntax).comment() -> &Comments {
    return self_recv.comments.comment()
}

export function (x: &FileSyntax).span() -> (Position, Position) {
    let mutable start = Position {}
    let mutable end = Position {}
    if x.stmt.length() == 0 {
        return (start, end)
    }
    (start, _) = x.stmt[0].span()
    (_, end) = x.stmt[x.stmt.length() - 1].span()
    return (start, end)
}

// FileSyntax.add_line adds a line containing the given tokens to the file.
// If the first token of the hint matches the first token of the
// line, the new line is added at the end of the block containing hint,
// extracting hint into a new block if it is not yet in one.
// If the hint is non-nil but its first token does not match,
// the new line is added after the block containing hint
// (or hint itself, if not in a block).
// If no hint is provided, addLine appends the line to the end of
// the last block with a matching first token,
// or to the end of the file if no such block exists.
function (mutable x: &FileSyntax).add_line(mutable hint: Expr, tokens: [string]...) -> &Line {
    if hint == nil {
        label 'loop:
        for (_, stmt) in slices::backward(x.stmt) {
            when stmt is {
                &Line as stmt => {
                    if stmt.token != nil and stmt.token[0] == tokens[0] {
                        hint = stmt
                        break 'loop
                    }
                }
                &LineBlock as stmt => {
                    if stmt.token[0] == tokens[0] {
                        hint = stmt
                        break 'loop
                    }
                }
            }
        }
    }
    let new_line_after = function(i: integer) -> &Line {
        let new = &Line { token: tokens }
        if i == x.stmt.length() {
            x.stmt = x.stmt.appending(new)
        } else {
            x.stmt = x.stmt.appending(nil)
            x.stmt[i + 2..].copy_from(x.stmt[i + 1..])
            x.stmt[i + 1] = new
        }
        return new
    }
    if hint != nil {
        for (i, stmt) in x.stmt {
            when stmt is {
                &Line as stmt => {
                    if stmt == hint {
                        if stmt.token == nil or stmt.token[0] != tokens[0] {
                            return new_line_after(i)
                        }
                        stmt.in_block = true
                        let mutable block = &LineBlock { token: stmt.token[..<1], line: [stmt] }
                        stmt.token = stmt.token[1..]
                        x.stmt[i] = block
                        let new = &Line { token: tokens[1..], in_block: true }
                        block.line = block.line.appending(new)
                        return new
                    }
                }
                &LineBlock as stmt => {
                    if stmt == hint {
                        if stmt.token[0] != tokens[0] {
                            return new_line_after(i)
                        }
                        let new = &Line { token: tokens[1..], in_block: true }
                        stmt.line = stmt.line.appending(new)
                        return new
                    }
                    for (j, line) in stmt.line {
                        if line == hint {
                            if stmt.token[0] != tokens[0] {
                                return new_line_after(i)
                            }
                            stmt.line = stmt.line.appending(nil)
                            stmt.line[j + 2..].copy_from(stmt.line[j + 1..])
                            let new = &Line { token: tokens[1..], in_block: true }
                            stmt.line[j + 1] = new
                            return new
                        }
                    }
                }
            }
        }
    }
    let new = &Line { token: tokens }
    x.stmt = x.stmt.appending(new)
    return new
}

function (x: &FileSyntax).update_line(mutable line: &Line, mutable tokens: [string]...) {
    if line.in_block {
        tokens = tokens[1..]
    }
    line.token = tokens
}

// Line.mark_removed modifies line so that it (and its end-of-line comment, if any)
// will be dropped by (*FileSyntax).Cleanup.
function (mutable line: &Line).mark_removed() {
    line.token = nil
    line.comments.suffix = nil
}

// FileSyntax.cleanup cleans up the file syntax x after any edit operations.
// To avoid quadratic behavior, (*Line).markRemoved marks the line as dead
// by setting line.Token = nil but does not remove it from the slice
// in which it appears. After edits have all been indicated,
// calling Cleanup cleans out the dead lines.
export function (mutable x: &FileSyntax).cleanup() {
    let mutable w = 0
    for stmt in x.stmt {
        when stmt is {
            &Line as stmt => {
                if stmt.token == nil {
                    continue
                }
            }
            &LineBlock as stmt => {
                let mutable ww = 0
                for line in stmt.line {
                    if line.token != nil {
                        stmt.line[ww] = line
                        ww += 1
                    }
                }
                if ww == 0 {
                    continue
                }
                if ww == 1 and stmt.r_paren.comments.before.length() == 0 {
                    *stmt.line[0] = Line { comments: Comments { before: comments_add(stmt.comments.before, stmt.line[0].comments.before), suffix: comments_add(stmt.line[0].comments.suffix, stmt.comments.suffix), after: comments_add(stmt.line[0].comments.after, stmt.comments.after) }, token: strings_add(stmt.token, stmt.line[0].token) }
                    x.stmt[w] = stmt.line[0]
                    w += 1
                    continue
                }
                stmt.line = stmt.line[..<ww]
            }
        }
        x.stmt[w] = stmt
        w += 1
    }
    x.stmt = x.stmt[..<w]
}

function comments_add(x: [Comment], y: [Comment]) -> [Comment] {
    return x[..<x.length()].clip().extend(y)
}

function strings_add(x: [string], y: [string]) -> [string] {
    return x[..<x.length()].clip().extend(y)
}

// A CommentBlock represents a top-level block of comments separate
// from any rule.
export struct CommentBlock {
    export comments: Comments,
    export start: Position,
}

export function (self_recv: &CommentBlock).comment() -> &Comments {
    return self_recv.comments.comment()
}

export function (x: &CommentBlock).span() -> (Position, Position) {
    return (x.start, x.start)
}

// A Line is a single line of tokens.
export struct Line {
    export comments: Comments,
    export start: Position,
    export token: [string],
    export in_block: boolean,
    export end: Position,
}

export function (self_recv: &Line).comment() -> &Comments {
    return self_recv.comments.comment()
}

export function (x: &Line).span() -> (Position, Position) {
    return (x.start, x.end)
}

// A LineBlock is a factored block of lines, like
// require (
// "x"
// "y"
// )
export struct LineBlock {
    export comments: Comments,
    export start: Position,
    export l_paren: LParen,
    export token: [string],
    export line: [&Line],
    export r_paren: RParen,
}

export function (self_recv: &LineBlock).comment() -> &Comments {
    return self_recv.comments.comment()
}

export function (x: &LineBlock).span() -> (Position, Position) {
    return (x.start, x.r_paren.pos.add(")"))
}

// An LParen represents the beginning of a parenthesized line block.
// It is a place to store suffix comments.
export struct LParen {
    export comments: Comments,
    export pos: Position,
}

export function (self_recv: &LParen).comment() -> &Comments {
    return self_recv.comments.comment()
}

export function (x: &LParen).span() -> (Position, Position) {
    return (x.pos, x.pos.add(")"))
}

// An RParen represents the end of a parenthesized line block.
// It is a place to store whole-line (before) comments.
export struct RParen {
    export comments: Comments,
    export pos: Position,
}

export function (self_recv: &RParen).comment() -> &Comments {
    return self_recv.comments.comment()
}

export function (x: &RParen).span() -> (Position, Position) {
    return (x.pos, x.pos.add(")"))
}

// An input represents a single input file being parsed.
struct Input {
    filename: string,
    complete: [byte],
    remaining: [byte],
    token_start: [byte],
    token: Token,
    pos: Position,
    comments: [Comment],
    file: &FileSyntax,
    parse_errors: ErrorList,
    pre: [Expr],
    post: [Expr],
}

function new_input(filename: string, data: [byte]) -> &Input {
    return &Input { filename: filename, complete: data, remaining: data, pos: Position { line: 1, line_rune: 1, byte: 0 } }
}

// parse_inner parses the input file.
function parse_inner(file: string, data: [byte]) -> (&FileSyntax, Error) {
    let mutable err: Error = nil
    let mutable in = new_input(file, data)
    defer function() {
        {
            let e = recover()
            if e != nil and e != &in.parse_errors {
                in.parse_errors = in.parse_errors.appending(ErrorValue { filename: in.filename, pos: in.pos, err: fmt::errorf("internal error: %v", e) })
            }
        }
        if err == nil and in.parse_errors.length() > 0 {
            err = in.parse_errors
        }
    }()
    in.read_token()
    in.parse_file()
    if in.parse_errors.length() > 0 {
        return (nil, in.parse_errors)
    }
    in.file.name = in.filename
    in.assign_comments()
    return (in.file, nil)
}

// Input.error is called to report an error.
// Error does not return: it panics.
export function (mutable in: &Input).error(s: string) {
    in.parse_errors = in.parse_errors.appending(ErrorValue { filename: in.filename, pos: in.pos, err: errors::new(s) })
    panic(&in.parse_errors)
}

// Input.eof reports whether the input has reached end of file.
function (in: &Input).eof() -> boolean {
    return in.remaining.length() == 0
}

// Input.peek_rune returns the next character in the input without consuming it.
function (in: &Input).peek_rune() -> integer {
    if in.remaining.length() == 0 {
        return 0
    }
    let (r, _) = utf8::decode_rune(in.remaining)
    return r as integer
}

// Input.peek_prefix reports whether the remaining input begins with the given prefix.
function (in: &Input).peek_prefix(prefix: string) -> boolean {
    {
        let mutable i = 0
        while i < prefix.length() {
            if i >= in.remaining.length() or in.remaining[i] != prefix[i] {
                return false
            }
            i += 1
        }
    }
    return true
}

// Input.read_rune consumes and returns the next character in the input.
function (mutable in: &Input).read_rune() -> integer {
    if in.remaining.length() == 0 {
        in.error("internal lexer error: readRune at EOF")
    }
    let (r, size) = utf8::decode_rune(in.remaining)
    in.remaining = in.remaining[size..]
    if r == '\n' {
        in.pos.line += 1
        in.pos.line_rune = 1
    } else {
        in.pos.line_rune += 1
    }
    in.pos.byte += size
    return r as integer
}

struct Token {
    kind: TokenKind,
    pos: Position,
    end_pos: Position,
    text: string,
}

type TokenKind = integer

const EOF: TokenKind = -1

const EOLCOMMENT: TokenKind = -2

const IDENT: TokenKind = -3

const STRING: TokenKind = -4

const COMMENT: TokenKind = -5

function (k: TokenKind).is_comment() -> boolean {
    return k == COMMENT or k == EOLCOMMENT
}

// TokenKind.is_eol returns whether a token terminates a line.
function (k: TokenKind).is_eol() -> boolean {
    return k == EOF or k == EOLCOMMENT or k == '\n'
}

// Input.start_token marks the beginning of the next input token.
// It must be followed by a call to endToken, once the token's text has
// been consumed using readRune.
function (mutable in: &Input).start_token() {
    in.token_start = in.remaining
    in.token.text = ""
    in.token.pos = in.pos
}

// Input.end_token marks the end of an input token.
// It records the actual token string in tok.text.
// A single trailing newline (LF or CRLF) will be removed from comment tokens.
function (mutable in: &Input).end_token(kind: TokenKind) {
    in.token.kind = kind
    let mutable text = in.token_start[..<in.token_start.length() - in.remaining.length()] as string
    if kind.is_comment() {
        if strings::has_suffix(text, "\r\n") {
            text = text[..<text.length() - 2]
        } else {
            text = strings::trim_suffix(text, "\n")
        }
    }
    in.token.text = text
    in.token.end_pos = in.pos
}

// Input.peek returns the kind of the next token returned by lex.
function (in: &Input).peek() -> TokenKind {
    return in.token.kind
}

// Input.lex is called from the parser to obtain the next input token.
function (mutable in: &Input).lex() -> Token {
    let tok = in.token
    in.read_token()
    return tok
}

// Input.read_token lexes the next token from the text and stores it in in.token.
function (mutable in: &Input).read_token() {
    while not in.eof() {
        let c = in.peek_rune()
        if c == ' ' or c == '\t' or c == '\r' {
            in.read_rune()
            continue
        }
        if in.peek_prefix("//") {
            in.start_token()
            let i = bytes::last_index(in.complete[..<in.pos.byte], "\n" as [byte])
            let suffix = bytes::trim_space(in.complete[i + 1..<in.pos.byte]).length() > 0
            in.read_rune()
            in.read_rune()
            while in.remaining.length() > 0 and in.read_rune() != '\n' {
            }
            if not suffix {
                in.end_token(COMMENT)
                return
            }
            in.end_token(EOLCOMMENT)
            in.comments = in.comments.appending(Comment { start: in.token.pos, token: in.token.text, suffix: suffix })
            return
        }
        if in.peek_prefix("/*") {
            in.error("mod files must use // comments (not /* */ comments)")
        }
        break
    }
    in.start_token()
    if in.eof() {
        in.end_token(EOF)
        return
    }
    {
        let c = in.peek_rune()
        when c is {
            '\n' | '(' | ')' | '[' | ']' | '{' | '}' | ',' => {
                in.read_rune()
                in.end_token(c as TokenKind)
                return
            }
            '"' | '`' => {
                let quote = c
                in.read_rune()
                loop {
                    if in.eof() {
                        in.pos = in.token.pos
                        in.error("unexpected EOF in string")
                    }
                    if in.peek_rune() == '\n' {
                        in.error("unexpected newline in string")
                    }
                    let c = in.read_rune()
                    if c == quote {
                        break
                    }
                    if c == '\\' and quote != '`' {
                        if in.eof() {
                            in.pos = in.token.pos
                            in.error("unexpected EOF in string")
                        }
                        in.read_rune()
                    }
                }
                in.end_token(STRING)
                return
            }
        }
    }
    {
        let c = in.peek_rune()
        if not is_ident(c) {
            in.error(fmt::sprintf("unexpected input character %#q", c as character))
        }
    }
    while is_ident(in.peek_rune()) {
        if in.peek_prefix("//") {
            break
        }
        if in.peek_prefix("/*") {
            in.error("mod files must use // comments (not /* */ comments)")
        }
        in.read_rune()
    }
    in.end_token(IDENT)
}

// is_ident reports whether c is an identifier character.
// We treat most printable characters as identifier characters, except for a handful of
// ASCII punctuation characters.
function is_ident(c: integer) -> boolean {
    {
        let r = c as character
        when r is {
            ' ' | '(' | ')' | '[' | ']' | '{' | '}' | ',' => {
                return false
            }
            _ => {
                return not unicode::is_space(r) and unicode::is_print(r)
            }
        }
    }
}

// Input.order walks the expression adding it and its subexpressions to the
// preorder and postorder lists.
function (mutable in: &Input).order(x: Expr) {
    if x != nil {
        in.pre = in.pre.appending(x)
    }
    {
        let x = x
        when x is {
            _ => {
                panic(fmt::errorf("order: unexpected type %T", x))
            }
            nil => {
            }
            &LParen | &RParen => {
            }
            &CommentBlock => {
            }
            &Line => {
            }
            &FileSyntax as x => {
                for stmt in x.stmt {
                    in.order(stmt)
                }
            }
            &LineBlock as x => {
                in.order(&x.l_paren)
                for l in x.line {
                    in.order(l)
                }
                in.order(&x.r_paren)
            }
        }
    }
    if x != nil {
        in.post = in.post.appending(x)
    }
}

// Input.assign_comments attaches comments to nearby syntax.
function (mutable in: &Input).assign_comments() {
    const DEBUG = false
    in.order(in.file)
    let mutable line: [Comment] = nil
    let mutable suffix: [Comment] = nil
    for com in in.comments {
        if com.suffix {
            suffix = suffix.appending(com)
        } else {
            line = line.appending(com)
        }
    }
    if DEBUG {
        for c in line {
            fmt::fprintf(os::stderr, "LINE %q :%d:%d #%d\n", c.token, c.start.line, c.start.line_rune, c.start.byte)
        }
    }
    for x in in.pre {
        let (start, _) = x.span()
        if DEBUG {
            fmt::fprintf(os::stderr, "pre %T :%d:%d #%d\n", x, start.line, start.line_rune, start.byte)
        }
        let mutable xcom = x.comment()
        while line.length() > 0 and start.byte >= line[0].start.byte {
            if DEBUG {
                fmt::fprintf(os::stderr, "ASSIGN LINE %q #%d\n", line[0].token, line[0].start.byte)
            }
            xcom.before = xcom.before.appending(line[0])
            line = line[1..]
        }
    }
    in.file.comments.after = in.file.comments.after.extend(line)
    if DEBUG {
        for c in suffix {
            fmt::fprintf(os::stderr, "SUFFIX %q :%d:%d #%d\n", c.token, c.start.line, c.start.line_rune, c.start.byte)
        }
    }
    for (_, x) in slices::backward(in.post) {
        let (start, end) = x.span()
        if DEBUG {
            fmt::fprintf(os::stderr, "post %T :%d:%d #%d :%d:%d #%d\n", x, start.line, start.line_rune, start.byte, end.line, end.line_rune, end.byte)
        }
        when x is {
            &FileSyntax => {
                continue
            }
        }
        if start.line != end.line {
            continue
        }
        let mutable xcom = x.comment()
        while suffix.length() > 0 and end.byte <= suffix[suffix.length() - 1].start.byte {
            if DEBUG {
                fmt::fprintf(os::stderr, "ASSIGN SUFFIX %q #%d\n", suffix[suffix.length() - 1].token, suffix[suffix.length() - 1].start.byte)
            }
            xcom.suffix = xcom.suffix.appending(suffix[suffix.length() - 1])
            suffix = suffix[..<suffix.length() - 1]
        }
    }
    for x in in.post {
        reverse_comments(x.comment().suffix)
    }
    in.file.comments.before = in.file.comments.before.extend(suffix)
}

// reverse_comments reverses the []Comment list.
function reverse_comments(mutable list: [Comment]) {
    {
        let mutable i = 0
        let mutable j = list.length() - 1
        while i < j {
            (list[i], list[j]) = (list[j], list[i])
            (i, j) = (i + 1, j - 1)
        }
    }
}

function (mutable in: &Input).parse_file() {
    in.file = &FileSyntax {}
    let mutable cb: &CommentBlock = nil
    loop {
        when in.peek() is {
            '\n' => {
                in.lex()
                if cb != nil {
                    in.file.stmt = in.file.stmt.appending(cb)
                    cb = nil
                }
            }
            COMMENT => {
                let tok = in.lex()
                if cb == nil {
                    cb = &CommentBlock { start: tok.pos }
                }
                let mutable com = cb.comments.comment()
                com.before = com.before.appending(Comment { start: tok.pos, token: tok.text })
            }
            EOF => {
                if cb != nil {
                    in.file.stmt = in.file.stmt.appending(cb)
                }
                return
            }
            _ => {
                in.parse_stmt()
                if cb != nil {
                    in.file.stmt[in.file.stmt.length() - 1].comment().before = cb.comments.before
                    cb = nil
                }
            }
        }
    }
}

function (mutable in: &Input).parse_stmt() {
    let tok = in.lex()
    let start = tok.pos
    let mutable end = tok.end_pos
    let mutable tokens = [tok.text]
    loop {
        let tok = in.lex()
        when {
            tok.kind.is_eol() => {
                in.file.stmt = in.file.stmt.appending(&Line { start: start, token: tokens, end: end })
                return
            }
            tok.kind == '(' => {
                {
                    let next = in.peek()
                    if next.is_eol() {
                        in.file.stmt = in.file.stmt.appending(in.parse_line_block(start, tokens, tok))
                        return
                    } else if next == ')' {
                        let rparen = in.lex()
                        if in.peek().is_eol() {
                            in.lex()
                            in.file.stmt = in.file.stmt.appending(&LineBlock { start: start, token: tokens, l_paren: LParen { pos: tok.pos }, r_paren: RParen { pos: rparen.pos } })
                            return
                        }
                        tokens = tokens.appending_all([tok.text, rparen.text])
                    } else {
                        tokens = tokens.appending(tok.text)
                    }
                }
            }
            _ => {
                tokens = tokens.appending(tok.text)
                end = tok.end_pos
            }
        }
    }
}

function (mutable in: &Input).parse_line_block(start: Position, token: [string], lparen: Token) -> &LineBlock {
    let mutable x = &LineBlock { start: start, token: token, l_paren: LParen { pos: lparen.pos } }
    let mutable comments: [Comment] = nil
    loop {
        when in.peek() is {
            EOLCOMMENT => {
                in.lex()
            }
            '\n' => {
                in.lex()
                if (comments.length() == 0 and x.line.length() > 0) or (comments.length() > 0 and comments[comments.length() - 1].token != "") {
                    comments = comments.appending(Comment {})
                }
            }
            COMMENT => {
                let tok = in.lex()
                comments = comments.appending(Comment { start: tok.pos, token: tok.text })
            }
            EOF => {
                in.error(fmt::sprintf("syntax error (unterminated block started at %s:%d:%d)", in.filename, x.start.line, x.start.line_rune))
            }
            ')' => {
                let rparen = in.lex()
                if comments.length() == 1 and comments[0] == Comment {} {
                    comments = nil
                }
                x.r_paren.comments.before = comments
                x.r_paren.pos = rparen.pos
                if not in.peek().is_eol() {
                    in.error("syntax error (expected newline after closing paren)")
                }
                in.lex()
                return x
            }
            _ => {
                let mutable l = in.parse_line()
                x.line = x.line.appending(l)
                l.comments.comment().before = comments
                comments = nil
            }
        }
    }
}

function (mutable in: &Input).parse_line() -> &Line {
    let tok = in.lex()
    if tok.kind.is_eol() {
        in.error("internal parse error: parseLine at end of line")
    }
    let start = tok.pos
    let mutable end = tok.end_pos
    let mutable tokens = [tok.text]
    loop {
        let tok = in.lex()
        if tok.kind.is_eol() {
            return &Line { start: start, token: tokens, end: end, in_block: true }
        }
        tokens = tokens.appending(tok.text)
        end = tok.end_pos
    }
}

let slash_slash = "//" as [byte]

let module_str = "module" as [byte]

// module_path returns the module path from the gomod file text.
// If it cannot find a module path, it returns an empty string.
// It is tolerant of unrelated problems in the go.mod file.
export function module_path(mutable mod: [byte]) -> string {
    while mod.length() > 0 {
        let mutable line = mod
        mod = nil
        {
            let i = bytes::index_byte(line, '\n')
            if i >= 0 {
                (line, mod) = (line[..<i], line[i + 1..])
            }
        }
        {
            let i = bytes::index(line, slash_slash)
            if i >= 0 {
                line = line[..<i]
            }
        }
        line = bytes::trim_space(line)
        if not bytes::has_prefix(line, module_str) {
            continue
        }
        line = line[module_str.length()..]
        let n = line.length()
        line = bytes::trim_space(line)
        if line.length() == n or line.length() == 0 {
            continue
        }
        if line[0] == '"' or line[0] == '`' {
            let (p, err) = strconv::unquote(line as string)
            if err != nil {
                return ""
            }
            return p
        }
        return line as string
    }
    return ""
}

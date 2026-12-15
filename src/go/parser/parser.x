// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package parser implements a parser for Go source files.
//
// The [ParseFile] function reads file input from a string, []byte, or
// io.Reader, and produces an [ast.File] representing the complete
// abstract syntax tree of the file.
//
// The [ParseExprFrom] function reads a single source-level expression and
// produces an [ast.Expr], the syntax tree of the expression.
//
// The parser accepts a larger language than is syntactically permitted by
// the Go spec, for simplicity, and for improved robustness in the presence
// of syntax errors. For instance, in method declarations, the receiver is
// treated like an ordinary parameter list and thus may contain multiple
// entries where the spec permits exactly one. Consequently, the corresponding
// field in the AST (ast.FuncDecl.Recv) field is not restricted to one entry.
//
// Applications that need to parse one or more complete packages of Go
// source code may find it more convenient not to interact directly
// with the parser but instead to use the Load function in package
// [golang.org/x/tools/go/packages].

// X 0.0.1 — src/go/parser/parser.x
module parser

import fmt
import go.ast
import go.build.constraint
import go.scanner
import go.token
import strings

// The parser structure holds the parser's internal state.
struct Parser {
    file: &token::File,
    errors: scanner::ErrorList,
    scanner: scanner::Scanner,
    mode: Mode,
    trace: boolean,
    indent: integer,
    comments: [&ast::CommentGroup],
    lead_comment: &ast::CommentGroup,
    line_comment: &ast::CommentGroup,
    top: boolean,
    go_version: string,
    pos: token::Pos,
    tok: token::Token,
    lit: string,
    sync_pos: token::Pos,
    sync_cnt: integer,
    expr_lev: integer,
    in_rhs: boolean,
    imports: [&ast::ImportSpec],
    nest_lev: integer,
}

function (mutable p: &Parser).init(file: &token::File, src: [byte], mode: Mode) {
    p.file = file
    let eh = function(pos: token::Position, msg: string) {
        p.errors.add(pos, msg)
    }
    p.scanner.init(p.file, src, eh, scanner::SCAN_COMMENTS)
    p.top = true
    p.mode = mode
    p.trace = mode & TRACE != 0
    p.next()
}

// Parser.end returns the end position of the current token
function (mutable p: &Parser).end() -> token::Pos {
    return p.scanner.end()
}

function (mutable p: &Parser).print_trace(a: [any]...) {
    const DOTS = ". . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . "
    const N = DOTS.length()
    let pos = p.file.position(p.pos)
    fmt::printf("%5d:%3d: ", pos.line, pos.column)
    let mutable i = 2 * p.indent
    while i > N {
        fmt::print(DOTS)
        i -= N
    }
    fmt::print(DOTS[0..<i])
    fmt::println(a...)
}

function trace(mutable p: &Parser, msg: string) -> &Parser {
    p.print_trace(msg, "(")
    p.indent += 1
    return p
}

// Usage pattern: defer un(trace(p, "..."))
function un(mutable p: &Parser) {
    p.indent -= 1
    p.print_trace(")")
}

// MAX_NEST_LEV is the deepest we're willing to recurse during parsing
const MAX_NEST_LEV: integer = 1e5

function inc_nest_lev(mutable p: &Parser) -> &Parser {
    p.nest_lev += 1
    if p.nest_lev > MAX_NEST_LEV {
        p.error(p.pos, "exceeded max nesting depth")
        panic(Bailout {})
    }
    return p
}

// dec_nest_lev is used to track nesting depth during parsing to prevent stack exhaustion.
// It is used along with incNestLev in a similar fashion to how un and trace are used.
function dec_nest_lev(mutable p: &Parser) {
    p.nest_lev -= 1
}

// Advance to the next token.
function (mutable p: &Parser).next0() {
    if p.trace and p.pos.is_valid() {
        let s = p.tok.string()
        when {
            p.tok.is_literal() => {
                p.print_trace(s, p.lit)
            }
            p.tok.is_operator() | p.tok.is_keyword() => {
                p.print_trace("\"" + s + "\"")
            }
            _ => {
                p.print_trace(s)
            }
        }
    }
    loop {
        (p.pos, p.tok, p.lit) = p.scanner.scan()
        if p.tok == token::COMMENT {
            if p.top and strings::has_prefix(p.lit, "//go:build") {
                {
                    let (x, err) = constraint::parse(p.lit)
                    if err == nil {
                        p.go_version = constraint::go_version(x)
                    }
                }
            }
            if p.mode & PARSE_COMMENTS == 0 {
                continue
            }
        } else {
            p.top = false
        }
        break
    }
}

// Parser.line_for returns the line of pos, ignoring line directive adjustments.
function (mutable p: &Parser).line_for(pos: token::Pos) -> integer {
    return p.file.position_for(pos, false).line
}

// Consume a comment and return it and the line on which it ends.
function (mutable p: &Parser).consume_comment() -> (&ast::Comment, integer) {
    let mutable comment: &ast::Comment = nil
    let mutable endline: integer = 0
    endline = p.line_for(p.pos)
    if p.lit[1] == '*' {
        {
            let mutable i = 0
            while i < p.lit.length() {
                if p.lit[i] == '\n' {
                    endline += 1
                }
                i += 1
            }
        }
    }
    comment = &ast::Comment { slash: p.pos, text: p.lit }
    p.next0()
    return (comment, endline)
}

// Consume a group of adjacent comments, add it to the parser's
// comments list, and return it together with the line at which
// the last comment in the group ends. A non-comment token or n
// empty lines terminate a comment group.
function (mutable p: &Parser).consume_comment_group(n: integer) -> (&ast::CommentGroup, integer) {
    let mutable comments: &ast::CommentGroup = nil
    let mutable endline: integer = 0
    let mutable list: [&ast::Comment] = nil
    endline = p.line_for(p.pos)
    while p.tok == token::COMMENT and p.line_for(p.pos) <= endline + n {
        let mutable comment: &ast::Comment = nil
        (comment, endline) = p.consume_comment()
        list = list.appending(comment)
    }
    comments = &ast::CommentGroup { list: list }
    p.comments = p.comments.appending(comments)
    return (comments, endline)
}

// Advance to the next non-comment token. In the process, collect
// any comment groups encountered, and remember the last lead and
//line comments.
// A lead comment is a comment group that starts and ends in a
//line without any other tokens and that is followed by a non-comment
// token on the line immediately after the comment group.
// A line comment is a comment group that follows a non-comment
// token on the same line, and that has no tokens after it on the line
// where it ends.
// Lead and line comments may be considered documentation that is
// stored in the AST.
function (mutable p: &Parser).next() {
    p.lead_comment = nil
    p.line_comment = nil
    let prev = p.pos
    p.next0()
    if p.tok == token::COMMENT {
        let mutable comment: &ast::CommentGroup = nil
        let mutable endline: integer = 0
        if p.line_for(p.pos) == p.line_for(prev) {
            (comment, endline) = p.consume_comment_group(0)
            if p.line_for(p.pos) != endline or p.tok == token::SEMICOLON or p.tok == token::EOF {
                p.line_comment = comment
            }
        }
        endline = -1
        while p.tok == token::COMMENT {
            (comment, endline) = p.consume_comment_group(1)
        }
        if endline + 1 == p.line_for(p.pos) {
            p.lead_comment = comment
        }
    }
}

// A bailout panic is raised to indicate early termination. pos and msg are
// only populated when bailing out of object resolution.
struct Bailout {
    pos: token::Pos,
    msg: string,
}

function (mutable p: &Parser).error(pos: token::Pos, msg: string) {
    if p.trace {
        defer un(trace(p, "error: " + msg))
    }
    let epos = p.file.position(pos)
    if p.mode & ALL_ERRORS == 0 {
        let n = p.errors.length()
        if n > 0 and p.errors[n - 1].pos.line == epos.line {
            return
        }
        if n > 10 {
            panic(Bailout {})
        }
    }
    p.errors.add(epos, msg)
}

function (mutable p: &Parser).error_expected(pos: token::Pos, mutable msg: string) {
    msg = "expected " + msg
    if pos == p.pos {
        when {
            p.tok == token::SEMICOLON and p.lit == "\n" => {
                msg += ", found newline"
            }
            p.tok.is_literal() => {
                msg += ", found " + p.lit
            }
            _ => {
                msg += ", found '" + p.tok.string() + "'"
            }
        }
    }
    p.error(pos, msg)
}

function (mutable p: &Parser).expect(tok: token::Token) -> token::Pos {
    let pos = p.pos
    if p.tok != tok {
        p.error_expected(pos, "'" + tok.string() + "'")
    }
    p.next()
    return pos
}

// Parser.expect2 is like expect, but it returns an invalid position
// if the expected token is not found.
function (mutable p: &Parser).expect2(tok: token::Token) -> token::Pos {
    let mutable pos: token::Pos = 0
    if p.tok == tok {
        pos = p.pos
    } else {
        p.error_expected(p.pos, "'" + tok.string() + "'")
    }
    p.next()
    return pos
}

// Parser.expect_closing is like expect but provides a better error message
// for the common case of a missing comma before a newline.
function (mutable p: &Parser).expect_closing(tok: token::Token, context: string) -> token::Pos {
    if p.tok != tok and p.tok == token::SEMICOLON and p.lit == "\n" {
        p.error(p.pos, "missing ',' before newline in " + context)
        p.next()
    }
    return p.expect(tok)
}

// Parser.expect_semi consumes a semicolon and returns the applicable line comment.
function (mutable p: &Parser).expect_semi() -> &ast::CommentGroup {
    let mutable comment: &ast::CommentGroup = nil
    when p.tok is {
        token::RPAREN | token::RBRACE => {
            return nil
        }
        token::COMMA => {
            p.error_expected(p.pos, "';'")
            {
                if p.lit == ";" {
                    p.next()
                    comment = p.line_comment
                } else {
                    comment = p.line_comment
                    p.next()
                }
                return comment
            }
        }
        token::SEMICOLON => {
            if p.lit == ";" {
                p.next()
                comment = p.line_comment
            } else {
                comment = p.line_comment
                p.next()
            }
            return comment
        }
        _ => {
            p.error_expected(p.pos, "';'")
            p.advance(stmt_start)
            return nil
        }
    }
}

function (mutable p: &Parser).at_comma(context: string, follow: token::Token) -> boolean {
    if p.tok == token::COMMA {
        return true
    }
    if p.tok != follow {
        let mutable msg = "missing ','"
        if p.tok == token::SEMICOLON and p.lit == "\n" {
            msg += " before newline"
        }
        p.error(p.pos, msg + " in " + context)
        return true
    }
    return false
}

function assert(cond: boolean, msg: string) {
    if not cond {
        panic("go/parser internal error: " + msg)
    }
}

// Parser.advance consumes tokens until the current token p.tok
// is in the 'to' set, or token.EOF. For error recovery.
function (mutable p: &Parser).advance(to: {token::Token: boolean}) {
    while p.tok != token::EOF {
        if to[p.tok] {
            if p.pos == p.sync_pos and p.sync_cnt < 10 {
                p.sync_cnt += 1
                return
            }
            if p.pos > p.sync_pos {
                p.sync_pos = p.pos
                p.sync_cnt = 0
                return
            }
        }
        p.next()
    }
}

let stmt_start: {token::Token: boolean} = {
    token::BREAK: true,
    token::CONST: true,
    token::CONTINUE: true,
    token::DEFER: true,
    token::FALLTHROUGH: true,
    token::FOR: true,
    token::GO: true,
    token::GOTO: true,
    token::IF: true,
    token::RETURN: true,
    token::SELECT: true,
    token::SWITCH: true,
    token::TYPE: true,
    token::VAR: true,
}

let decl_start: {token::Token: boolean} = { token::IMPORT: true, token::CONST: true, token::TYPE: true, token::VAR: true }

let expr_end: {token::Token: boolean} = {
    token::COMMA: true,
    token::COLON: true,
    token::SEMICOLON: true,
    token::RPAREN: true,
    token::RBRACK: true,
    token::RBRACE: true,
}

function (mutable p: &Parser).parse_ident() -> &ast::Ident {
    let pos = p.pos
    let mutable name = "_"
    if p.tok == token::IDENT {
        name = p.lit
        p.next()
    } else {
        p.expect(token::IDENT)
    }
    return &ast::Ident { name_pos: pos, name: name }
}

function (mutable p: &Parser).parse_ident_list() -> [&ast::Ident] {
    let mutable list: [&ast::Ident] = nil
    if p.trace {
        defer un(trace(p, "IdentList"))
    }
    list = list.appending(p.parse_ident())
    while p.tok == token::COMMA {
        p.next()
        list = list.appending(p.parse_ident())
    }
    return list
}

// If lhs is set, result list elements which are identifiers are not resolved.
function (mutable p: &Parser).parse_expr_list() -> [ast::Expr] {
    let mutable list: [ast::Expr] = nil
    if p.trace {
        defer un(trace(p, "ExpressionList"))
    }
    list = list.appending(p.parse_expr())
    while p.tok == token::COMMA {
        p.next()
        list = list.appending(p.parse_expr())
    }
    return list
}

function (mutable p: &Parser).parse_list(in_rhs: boolean) -> [ast::Expr] {
    let old = p.in_rhs
    p.in_rhs = in_rhs
    let list = p.parse_expr_list()
    p.in_rhs = old
    return list
}

function (mutable p: &Parser).parse_type() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "Type"))
    }
    let typ = p.try_ident_or_type()
    if typ == nil {
        let pos = p.pos
        p.error_expected(pos, "type")
        p.advance(expr_end)
        return &ast::BadExpr { from: pos, to: p.pos }
    }
    return typ
}

function (mutable p: &Parser).parse_qualified_ident(ident: &ast::Ident) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "QualifiedIdent"))
    }
    let mutable typ = p.parse_type_name(ident)
    if p.tok == token::LBRACK {
        typ = p.parse_type_instance(typ)
    }
    return typ
}

// If the result is an identifier, it is not resolved.
function (mutable p: &Parser).parse_type_name(mutable ident: &ast::Ident) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "TypeName"))
    }
    if ident == nil {
        ident = p.parse_ident()
    }
    if p.tok == token::PERIOD {
        p.next()
        let sel = p.parse_ident()
        return &ast::SelectorExpr { x: ident, sel: sel }
    }
    return ident
}

// "[" has already been consumed, and lbrack is its position.
// If len != nil it is the already consumed array length.
function (mutable p: &Parser).parse_array_type(lbrack: token::Pos, mutable len: ast::Expr) -> &ast::ArrayType {
    if p.trace {
        defer un(trace(p, "ArrayType"))
    }
    if len == nil {
        p.expr_lev += 1
        if p.tok == token::ELLIPSIS {
            len = &ast::Ellipsis { ellipsis: p.pos }
            p.next()
        } else if p.tok != token::RBRACK {
            len = p.parse_rhs()
        }
        p.expr_lev -= 1
    }
    if p.tok == token::COMMA {
        p.error(p.pos, "unexpected comma; expecting ]")
        p.next()
    }
    p.expect(token::RBRACK)
    let elt = p.parse_type()
    return &ast::ArrayType { lbrack: lbrack, len: len, elt: elt }
}

function (mutable p: &Parser).parse_array_field_or_type_instance(x: &ast::Ident) -> (&ast::Ident, ast::Expr) {
    if p.trace {
        defer un(trace(p, "ArrayFieldOrTypeInstance"))
    }
    let lbrack = p.expect(token::LBRACK)
    let mutable trailing_comma = token::NO_POS
    let mutable args: [ast::Expr] = nil
    if p.tok != token::RBRACK {
        p.expr_lev += 1
        args = args.appending(p.parse_rhs())
        while p.tok == token::COMMA {
            let comma = p.pos
            p.next()
            if p.tok == token::RBRACK {
                trailing_comma = comma
                break
            }
            args = args.appending(p.parse_rhs())
        }
        p.expr_lev -= 1
    }
    let rbrack = p.expect(token::RBRACK)
    if args.length() == 0 {
        let elt = p.parse_type()
        return (x, &ast::ArrayType { lbrack: lbrack, elt: elt })
    }
    if args.length() == 1 {
        let elt = p.try_ident_or_type()
        if elt != nil {
            if trailing_comma.is_valid() {
                p.error(trailing_comma, "unexpected comma; expecting ]")
            }
            return (x, &ast::ArrayType { lbrack: lbrack, len: args[0], elt: elt })
        }
    }
    return (nil, pack_index_expr(x, lbrack, args, rbrack))
}

function (mutable p: &Parser).parse_field_decl() -> &ast::Field {
    if p.trace {
        defer un(trace(p, "FieldDecl"))
    }
    let doc = p.lead_comment
    let mutable names: [&ast::Ident] = nil
    let mutable typ: ast::Expr = nil
    when p.tok is {
        token::IDENT => {
            let mutable name = p.parse_ident()
            if p.tok == token::PERIOD or p.tok == token::STRING or p.tok == token::SEMICOLON or p.tok == token::RBRACE {
                typ = name
                if p.tok == token::PERIOD {
                    typ = p.parse_qualified_ident(name)
                }
            } else {
                names = [name]
                while p.tok == token::COMMA {
                    p.next()
                    names = names.appending(p.parse_ident())
                }
                if names.length() == 1 and p.tok == token::LBRACK {
                    (name, typ) = p.parse_array_field_or_type_instance(name)
                    if name == nil {
                        names = nil
                    }
                } else {
                    typ = p.parse_type()
                }
            }
        }
        token::MUL => {
            let star = p.pos
            p.next()
            if p.tok == token::LPAREN {
                p.error(p.pos, "cannot parenthesize embedded type")
                p.next()
                typ = p.parse_qualified_ident(nil)
                if p.tok == token::RPAREN {
                    p.next()
                }
            } else {
                typ = p.parse_qualified_ident(nil)
            }
            typ = &ast::StarExpr { star: star, x: typ }
        }
        token::LPAREN => {
            p.error(p.pos, "cannot parenthesize embedded type")
            p.next()
            if p.tok == token::MUL {
                let star = p.pos
                p.next()
                typ = &ast::StarExpr { star: star, x: p.parse_qualified_ident(nil) }
            } else {
                typ = p.parse_qualified_ident(nil)
            }
            if p.tok == token::RPAREN {
                p.next()
            }
        }
        _ => {
            let pos = p.pos
            p.error_expected(pos, "field name or embedded type")
            p.advance(expr_end)
            typ = &ast::BadExpr { from: pos, to: p.pos }
        }
    }
    let mutable tag: &ast::BasicLit = nil
    if p.tok == token::STRING {
        tag = &ast::BasicLit { value_pos: p.pos, value_end: p.end(), kind: p.tok, value: p.lit }
        p.next()
    }
    let comment = p.expect_semi()
    let field = &ast::Field { doc: doc, names: names, type: typ, tag: tag, comment: comment }
    return field
}

function (mutable p: &Parser).parse_struct_type() -> &ast::StructType {
    if p.trace {
        defer un(trace(p, "StructType"))
    }
    let pos = p.expect(token::STRUCT)
    let lbrace = p.expect(token::LBRACE)
    let mutable list: [&ast::Field] = nil
    while p.tok == token::IDENT or p.tok == token::MUL or p.tok == token::LPAREN {
        list = list.appending(p.parse_field_decl())
    }
    let rbrace = p.expect(token::RBRACE)
    return &ast::StructType { struct: pos, fields: &ast::FieldList { opening: lbrace, list: list, closing: rbrace } }
}

function (mutable p: &Parser).parse_pointer_type() -> &ast::StarExpr {
    if p.trace {
        defer un(trace(p, "PointerType"))
    }
    let star = p.expect(token::MUL)
    let base = p.parse_type()
    return &ast::StarExpr { star: star, x: base }
}

function (mutable p: &Parser).parse_dots_type() -> &ast::Ellipsis {
    if p.trace {
        defer un(trace(p, "DotsType"))
    }
    let pos = p.expect(token::ELLIPSIS)
    let elt = p.parse_type()
    return &ast::Ellipsis { ellipsis: pos, elt: elt }
}

struct Field {
    name: &ast::Ident,
    typ: ast::Expr,
}

function (mutable p: &Parser).parse_param_decl(name: &ast::Ident, type_sets_ok: boolean) -> Field {
    let mutable f = Field {}
    if p.trace {
        defer un(trace(p, "ParamDecl"))
    }
    let ptok = p.tok
    if name != nil {
        p.tok = token::IDENT
    } else if type_sets_ok and p.tok == token::TILDE {
        return Field { name: nil, typ: p.embedded_elem(nil) }
    }
    when p.tok is {
        token::IDENT => {
            if name != nil {
                f.name = name
                p.tok = ptok
            } else {
                f.name = p.parse_ident()
            }
            when p.tok is {
                token::IDENT | token::MUL | token::ARROW | token::FUNC | token::CHAN | token::MAP | token::STRUCT | token::INTERFACE | token::LPAREN => {
                    f.typ = p.parse_type()
                }
                token::LBRACK => {
                    (f.name, f.typ) = p.parse_array_field_or_type_instance(f.name)
                }
                token::ELLIPSIS => {
                    f.typ = p.parse_dots_type()
                    return f
                }
                token::PERIOD => {
                    f.typ = p.parse_qualified_ident(f.name)
                    f.name = nil
                }
                token::TILDE => {
                    if type_sets_ok {
                        f.typ = p.embedded_elem(nil)
                        return f
                    }
                }
                token::OR => {
                    if type_sets_ok {
                        f.typ = p.embedded_elem(f.name)
                        f.name = nil
                        return f
                    }
                }
            }
        }
        token::MUL | token::ARROW | token::FUNC | token::LBRACK | token::CHAN | token::MAP | token::STRUCT | token::INTERFACE | token::LPAREN => {
            f.typ = p.parse_type()
        }
        token::ELLIPSIS => {
            f.typ = p.parse_dots_type()
            return f
        }
        _ => {
            p.error_expected(p.pos, "')'")
            p.advance(expr_end)
        }
    }
    if type_sets_ok and p.tok == token::OR and f.typ != nil {
        f.typ = p.embedded_elem(f.typ)
    }
    return f
}

function (mutable p: &Parser).parse_parameter_list(mutable name0: &ast::Ident, mutable typ0: ast::Expr, closing: token::Token, dddok: boolean) -> [&ast::Field] {
    let mutable params: [&ast::Field] = nil
    if p.trace {
        defer un(trace(p, "ParameterList"))
    }
    let tparams = closing == token::RBRACK
    let mutable pos0 = p.pos
    if name0 != nil {
        pos0 = name0.pos()
    } else if typ0 != nil {
        pos0 = typ0.pos()
    }
    let mutable list: [Field] = nil
    let mutable named: integer = 0
    let mutable typed: integer = 0
    while name0 != nil or (p.tok != closing and p.tok != token::EOF) {
        let mutable par = Field {}
        if typ0 != nil {
            if tparams {
                typ0 = p.embedded_elem(typ0)
            }
            par = Field { name: name0, typ: typ0 }
        } else {
            par = p.parse_param_decl(name0, tparams)
        }
        name0 = nil
        typ0 = nil
        if par.name != nil or par.typ != nil {
            list = list.appending(par)
            if par.name != nil and par.typ != nil {
                named += 1
            }
            if par.typ != nil {
                typed += 1
            }
        }
        if not p.at_comma("parameter list", closing) {
            break
        }
        p.next()
    }
    if list.length() == 0 {
        return params
    }
    if named == 0 {
        for i in 0..<list.length() {
            let mutable par = &list[i]
            {
                let typ = par.name
                if typ != nil {
                    par.typ = typ
                    par.name = nil
                }
            }
        }
        if tparams {
            let mutable err_pos: token::Pos = 0
            let mutable msg: string = ""
            if named == typed {
                err_pos = p.pos
                msg = "missing type constraint"
            } else {
                err_pos = pos0
                msg = "missing type parameter name"
                if list.length() == 1 {
                    msg += " or invalid array length"
                }
            }
            p.error(err_pos, msg)
        }
    } else if named != list.length() {
        let mutable err_pos: token::Pos = 0
        let mutable typ: ast::Expr = nil
        for i in 0..<list.length() {
            {
                let mutable par = &list[list.length() - i - 1]
                if par.typ != nil {
                    typ = par.typ
                    if par.name == nil {
                        err_pos = typ.pos()
                        let mutable n = ast::new_ident("_")
                        n.name_pos = err_pos
                        par.name = n
                    }
                } else if typ != nil {
                    par.typ = typ
                } else {
                    err_pos = par.name.pos()
                    par.typ = &ast::BadExpr { from: err_pos, to: p.pos }
                }
            }
        }
        if err_pos.is_valid() {
            let mutable msg: string = ""
            if named == typed {
                err_pos = p.pos
                if tparams {
                    msg = "missing type constraint"
                } else {
                    msg = "missing parameter type"
                }
            } else {
                if tparams {
                    msg = "missing type parameter name"
                    if list.length() == 1 {
                        msg += " or invalid array length"
                    }
                } else {
                    msg = "missing parameter name"
                }
            }
            p.error(err_pos, msg)
        }
    }
    let mutable first = true
    for i in 0..<list.length() {
        let mutable f = &list[i]
        {
            let (mutable t, _) = try_as<&ast::Ellipsis>(f.typ)
            if t != nil and (not dddok or i + 1 < list.length()) {
                if first {
                    first = false
                    if dddok {
                        p.error(t.ellipsis, "can only use ... with final parameter")
                    } else {
                        p.error(t.ellipsis, "invalid use of ...")
                    }
                }
                f.typ = &ast::BadExpr { from: t.pos(), to: t.end() }
            }
        }
    }
    if named == 0 {
        for par in list {
            assert(par.typ != nil, "nil type in unnamed parameter list")
            params = params.appending(&ast::Field { type: par.typ })
        }
        return params
    }
    let mutable names: [&ast::Ident] = nil
    let mutable typ: ast::Expr = nil
    let add_params = function() {
        assert(typ != nil, "nil type in named parameter list")
        let field = &ast::Field { names: names, type: typ }
        params = params.appending(field)
        names = nil
    }
    for par in list {
        if par.typ != typ {
            if names.length() > 0 {
                add_params()
            }
            typ = par.typ
        }
        names = names.appending(par.name)
    }
    if names.length() > 0 {
        add_params()
    }
    return params
}

function (mutable p: &Parser).parse_type_parameters() -> &ast::FieldList {
    if p.trace {
        defer un(trace(p, "TypeParameters"))
    }
    let lbrack = p.expect(token::LBRACK)
    let mutable list: [&ast::Field] = nil
    if p.tok != token::RBRACK {
        list = p.parse_parameter_list(nil, nil, token::RBRACK, false)
    }
    let rbrack = p.expect(token::RBRACK)
    if list.length() == 0 {
        p.error(rbrack, "empty type parameter list")
        return nil
    }
    return &ast::FieldList { opening: lbrack, list: list, closing: rbrack }
}

function (mutable p: &Parser).parse_parameters(result: boolean) -> &ast::FieldList {
    if p.trace {
        defer un(trace(p, "Parameters"))
    }
    if not result or p.tok == token::LPAREN {
        let lparen = p.expect(token::LPAREN)
        let mutable list: [&ast::Field] = nil
        if p.tok != token::RPAREN {
            list = p.parse_parameter_list(nil, nil, token::RPAREN, not result)
        }
        let rparen = p.expect(token::RPAREN)
        return &ast::FieldList { opening: lparen, list: list, closing: rparen }
    }
    {
        let typ = p.try_ident_or_type()
        if typ != nil {
            let mutable list = ([&ast::Field])::with_length(1)
            list[0] = &ast::Field { type: typ }
            return &ast::FieldList { list: list }
        }
    }
    return nil
}

function (mutable p: &Parser).parse_func_type() -> &ast::FuncType {
    if p.trace {
        defer un(trace(p, "FuncType"))
    }
    let pos = p.expect(token::FUNC)
    if p.tok == token::LBRACK {
        let tparams = p.parse_type_parameters()
        if tparams != nil {
            p.error(tparams.opening, "function type must have no type parameters")
        }
    }
    let params = p.parse_parameters(false)
    let results = p.parse_parameters(true)
    return &ast::FuncType { func: pos, params: params, results: results }
}

function (mutable p: &Parser).parse_method_spec() -> &ast::Field {
    if p.trace {
        defer un(trace(p, "MethodSpec"))
    }
    let doc = p.lead_comment
    let mutable idents: [&ast::Ident] = nil
    let mutable typ: ast::Expr = nil
    let x = p.parse_type_name(nil)
    {
        let (ident, _) = try_as<&ast::Ident>(x)
        if ident != nil {
            when {
                p.tok == token::LBRACK => {
                    let lbrack = p.pos
                    p.next()
                    p.expr_lev += 1
                    let x = p.parse_expr()
                    p.expr_lev -= 1
                    {
                        let (name0, _) = try_as<&ast::Ident>(x)
                        if name0 != nil and p.tok != token::COMMA and p.tok != token::RBRACK {
                            _ = p.parse_parameter_list(name0, nil, token::RBRACK, false)
                            _ = p.expect(token::RBRACK)
                            p.error(lbrack, "interface method must have no type parameters")
                            let params = p.parse_parameters(false)
                            let results = p.parse_parameters(true)
                            idents = [ident]
                            typ = &ast::FuncType { func: token::NO_POS, params: params, results: results }
                        } else {
                            let mutable list: [ast::Expr] = [x]
                            if p.at_comma("type argument list", token::RBRACK) {
                                p.expr_lev += 1
                                p.next()
                                while p.tok != token::RBRACK and p.tok != token::EOF {
                                    list = list.appending(p.parse_type())
                                    if not p.at_comma("type argument list", token::RBRACK) {
                                        break
                                    }
                                    p.next()
                                }
                                p.expr_lev -= 1
                            }
                            let rbrack = p.expect_closing(token::RBRACK, "type argument list")
                            typ = pack_index_expr(ident, lbrack, list, rbrack)
                        }
                    }
                }
                p.tok == token::LPAREN => {
                    let params = p.parse_parameters(false)
                    let results = p.parse_parameters(true)
                    idents = [ident]
                    typ = &ast::FuncType { func: token::NO_POS, params: params, results: results }
                }
                _ => {
                    typ = x
                }
            }
        } else {
            typ = x
            if p.tok == token::LBRACK {
                typ = p.parse_type_instance(typ)
            }
        }
    }
    return &ast::Field { doc: doc, names: idents, type: typ }
}

function (mutable p: &Parser).embedded_elem(mutable x: ast::Expr) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "EmbeddedElem"))
    }
    if x == nil {
        x = p.embedded_term()
    }
    while p.tok == token::OR {
        let mutable t = &ast::BinaryExpr {}
        t.op_pos = p.pos
        t.op = token::OR
        p.next()
        t.x = x
        t.y = p.embedded_term()
        x = t
    }
    return x
}

function (mutable p: &Parser).embedded_term() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "EmbeddedTerm"))
    }
    if p.tok == token::TILDE {
        let mutable t = &ast::UnaryExpr {}
        t.op_pos = p.pos
        t.op = token::TILDE
        p.next()
        t.x = p.parse_type()
        return t
    }
    let t = p.try_ident_or_type()
    if t == nil {
        let pos = p.pos
        p.error_expected(pos, "~ term or type")
        p.advance(expr_end)
        return &ast::BadExpr { from: pos, to: p.pos }
    }
    return t
}

function (mutable p: &Parser).parse_interface_type() -> &ast::InterfaceType {
    if p.trace {
        defer un(trace(p, "InterfaceType"))
    }
    let pos = p.expect(token::INTERFACE)
    let lbrace = p.expect(token::LBRACE)
    let mutable list: [&ast::Field] = nil
    label 'parse_elements:
    loop {
        when {
            p.tok == token::IDENT => {
                let mutable f = p.parse_method_spec()
                if f.names == nil {
                    f.type = p.embedded_elem(f.type)
                }
                f.comment = p.expect_semi()
                list = list.appending(f)
            }
            p.tok == token::TILDE => {
                let typ = p.embedded_elem(nil)
                let comment = p.expect_semi()
                list = list.appending(&ast::Field { type: typ, comment: comment })
            }
            _ => {
                {
                    let t = p.try_ident_or_type()
                    if t != nil {
                        let typ = p.embedded_elem(t)
                        let comment = p.expect_semi()
                        list = list.appending(&ast::Field { type: typ, comment: comment })
                    } else {
                        break 'parse_elements
                    }
                }
            }
        }
    }
    let rbrace = p.expect(token::RBRACE)
    return &ast::InterfaceType { interface: pos, methods: &ast::FieldList { opening: lbrace, list: list, closing: rbrace } }
}

function (mutable p: &Parser).parse_map_type() -> &ast::MapType {
    if p.trace {
        defer un(trace(p, "MapType"))
    }
    let pos = p.expect(token::MAP)
    p.expect(token::LBRACK)
    let key = p.parse_type()
    p.expect(token::RBRACK)
    let value = p.parse_type()
    return &ast::MapType { map: pos, key: key, value: value }
}

function (mutable p: &Parser).parse_chan_type() -> &ast::ChanType {
    if p.trace {
        defer un(trace(p, "ChanType"))
    }
    let pos = p.pos
    let mutable dir = ast::SEND | ast::RECV
    let mutable arrow: token::Pos = 0
    if p.tok == token::CHAN {
        p.next()
        if p.tok == token::ARROW {
            arrow = p.pos
            p.next()
            dir = ast::SEND
        }
    } else {
        arrow = p.expect(token::ARROW)
        p.expect(token::CHAN)
        dir = ast::RECV
    }
    let value = p.parse_type()
    return &ast::ChanType { begin: pos, arrow: arrow, dir: dir, value: value }
}

function (mutable p: &Parser).parse_type_instance(typ: ast::Expr) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "TypeInstance"))
    }
    let opening = p.expect(token::LBRACK)
    p.expr_lev += 1
    let mutable list: [ast::Expr] = nil
    while p.tok != token::RBRACK and p.tok != token::EOF {
        list = list.appending(p.parse_type())
        if not p.at_comma("type argument list", token::RBRACK) {
            break
        }
        p.next()
    }
    p.expr_lev -= 1
    let closing = p.expect_closing(token::RBRACK, "type argument list")
    if list.length() == 0 {
        p.error_expected(closing, "type argument list")
        return &ast::IndexExpr { x: typ, lbrack: opening, index: &ast::BadExpr { from: opening + 1, to: closing }, rbrack: closing }
    }
    return pack_index_expr(typ, opening, list, closing)
}

function (mutable p: &Parser).try_ident_or_type() -> ast::Expr {
    defer dec_nest_lev(inc_nest_lev(p))
    when p.tok is {
        token::IDENT => {
            let mutable typ = p.parse_type_name(nil)
            if p.tok == token::LBRACK {
                typ = p.parse_type_instance(typ)
            }
            return typ
        }
        token::LBRACK => {
            let lbrack = p.expect(token::LBRACK)
            return p.parse_array_type(lbrack, nil)
        }
        token::STRUCT => {
            return p.parse_struct_type()
        }
        token::MUL => {
            return p.parse_pointer_type()
        }
        token::FUNC => {
            return p.parse_func_type()
        }
        token::INTERFACE => {
            return p.parse_interface_type()
        }
        token::MAP => {
            return p.parse_map_type()
        }
        token::CHAN | token::ARROW => {
            return p.parse_chan_type()
        }
        token::LPAREN => {
            let lparen = p.pos
            p.next()
            let typ = p.parse_type()
            let rparen = p.expect(token::RPAREN)
            return &ast::ParenExpr { lparen: lparen, x: typ, rparen: rparen }
        }
    }
    return nil
}

function (mutable p: &Parser).parse_stmt_list() -> [ast::Stmt] {
    let mutable list: [ast::Stmt] = nil
    if p.trace {
        defer un(trace(p, "StatementList"))
    }
    while p.tok != token::CASE and p.tok != token::DEFAULT and p.tok != token::RBRACE and p.tok != token::EOF {
        list = list.appending(p.parse_stmt())
    }
    return list
}

function (mutable p: &Parser).parse_body() -> &ast::BlockStmt {
    if p.trace {
        defer un(trace(p, "Body"))
    }
    let lbrace = p.expect(token::LBRACE)
    let list = p.parse_stmt_list()
    let rbrace = p.expect2(token::RBRACE)
    return &ast::BlockStmt { lbrace: lbrace, list: list, rbrace: rbrace }
}

function (mutable p: &Parser).parse_block_stmt() -> &ast::BlockStmt {
    if p.trace {
        defer un(trace(p, "BlockStmt"))
    }
    let lbrace = p.expect(token::LBRACE)
    let list = p.parse_stmt_list()
    let rbrace = p.expect2(token::RBRACE)
    return &ast::BlockStmt { lbrace: lbrace, list: list, rbrace: rbrace }
}

function (mutable p: &Parser).parse_func_type_or_lit() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "FuncTypeOrLit"))
    }
    let typ = p.parse_func_type()
    if p.tok != token::LBRACE {
        return typ
    }
    p.expr_lev += 1
    let body = p.parse_body()
    p.expr_lev -= 1
    return &ast::FuncLit { type: typ, body: body }
}

// Parser.parse_operand may return an expression or a raw type (incl. array
// types of the form [...]T). Callers must verify the result.
function (mutable p: &Parser).parse_operand() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "Operand"))
    }
    when p.tok is {
        token::IDENT => {
            let x = p.parse_ident()
            return x
        }
        token::INT | token::FLOAT | token::IMAG | token::CHAR | token::STRING => {
            let x = &ast::BasicLit { value_pos: p.pos, value_end: p.end(), kind: p.tok, value: p.lit }
            p.next()
            return x
        }
        token::LPAREN => {
            let lparen = p.pos
            p.next()
            p.expr_lev += 1
            let x = p.parse_rhs()
            p.expr_lev -= 1
            let rparen = p.expect(token::RPAREN)
            return &ast::ParenExpr { lparen: lparen, x: x, rparen: rparen }
        }
        token::FUNC => {
            return p.parse_func_type_or_lit()
        }
    }
    {
        let typ = p.try_ident_or_type()
        if typ != nil {
            let (_, is_ident) = try_as<&ast::Ident>(typ)
            assert(not is_ident, "type cannot be identifier")
            return typ
        }
    }
    let pos = p.pos
    p.error_expected(pos, "operand")
    p.advance(stmt_start)
    return &ast::BadExpr { from: pos, to: p.pos }
}

function (mutable p: &Parser).parse_selector(x: ast::Expr) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "Selector"))
    }
    let sel = p.parse_ident()
    return &ast::SelectorExpr { x: x, sel: sel }
}

function (mutable p: &Parser).parse_type_assertion(x: ast::Expr) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "TypeAssertion"))
    }
    let lparen = p.expect(token::LPAREN)
    let mutable typ: ast::Expr = nil
    if p.tok == token::TYPE {
        p.next()
    } else {
        typ = p.parse_type()
    }
    let rparen = p.expect(token::RPAREN)
    return &ast::TypeAssertExpr { x: x, type: typ, lparen: lparen, rparen: rparen }
}

function (mutable p: &Parser).parse_index_or_slice_or_instance(x: ast::Expr) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "parseIndexOrSliceOrInstance"))
    }
    let lbrack = p.expect(token::LBRACK)
    if p.tok == token::RBRACK {
        p.error_expected(p.pos, "operand")
        let rbrack = p.pos
        p.next()
        return &ast::IndexExpr { x: x, lbrack: lbrack, index: &ast::BadExpr { from: rbrack, to: rbrack }, rbrack: rbrack }
    }
    p.expr_lev += 1
    const N = 3
    let mutable args: [ast::Expr] = nil
    let mutable index: [ast::Expr; N] = ([ast::Expr; 3])::zero()
    let mutable colons: [token::Pos; N - 1] = ([token::Pos; 2])::zero()
    if p.tok != token::COLON {
        index[0] = p.parse_rhs()
    }
    let mutable ncolons = 0
    when p.tok is {
        token::COLON => {
            while p.tok == token::COLON and ncolons < colons.length() {
                colons[ncolons] = p.pos
                ncolons += 1
                p.next()
                if p.tok != token::COLON and p.tok != token::RBRACK and p.tok != token::EOF {
                    index[ncolons] = p.parse_rhs()
                }
            }
        }
        token::COMMA => {
            args = args.appending(index[0])
            while p.tok == token::COMMA {
                p.next()
                if p.tok != token::RBRACK and p.tok != token::EOF {
                    args = args.appending(p.parse_type())
                }
            }
        }
    }
    p.expr_lev -= 1
    let rbrack = p.expect(token::RBRACK)
    if ncolons > 0 {
        let mutable slice3 = false
        if ncolons == 2 {
            slice3 = true
            if index[1] == nil {
                p.error(colons[0], "middle index required in 3-index slice")
                index[1] = &ast::BadExpr { from: colons[0] + 1, to: colons[1] }
            }
            if index[2] == nil {
                p.error(colons[1], "final index required in 3-index slice")
                index[2] = &ast::BadExpr { from: colons[1] + 1, to: rbrack }
            }
        }
        return &ast::SliceExpr { x: x, lbrack: lbrack, low: index[0], high: index[1], max: index[2], slice3: slice3, rbrack: rbrack }
    }
    if args.length() == 0 {
        return &ast::IndexExpr { x: x, lbrack: lbrack, index: index[0], rbrack: rbrack }
    }
    return pack_index_expr(x, lbrack, args, rbrack)
}

function (mutable p: &Parser).parse_call_or_conversion(fun: ast::Expr) -> &ast::CallExpr {
    if p.trace {
        defer un(trace(p, "CallOrConversion"))
    }
    let lparen = p.expect(token::LPAREN)
    p.expr_lev += 1
    let mutable list: [ast::Expr] = nil
    let mutable ellipsis: token::Pos = 0
    while p.tok != token::RPAREN and p.tok != token::EOF and not ellipsis.is_valid() {
        list = list.appending(p.parse_rhs())
        if p.tok == token::ELLIPSIS {
            ellipsis = p.pos
            p.next()
        }
        if not p.at_comma("argument list", token::RPAREN) {
            break
        }
        p.next()
    }
    p.expr_lev -= 1
    let rparen = p.expect_closing(token::RPAREN, "argument list")
    return &ast::CallExpr { fun: fun, lparen: lparen, args: list, ellipsis: ellipsis, rparen: rparen }
}

function (mutable p: &Parser).parse_value() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "Element"))
    }
    if p.tok == token::LBRACE {
        return p.parse_literal_value(nil)
    }
    let x = p.parse_expr()
    return x
}

function (mutable p: &Parser).parse_element() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "Element"))
    }
    let mutable x = p.parse_value()
    if p.tok == token::COLON {
        let colon = p.pos
        p.next()
        x = &ast::KeyValueExpr { key: x, colon: colon, value: p.parse_value() }
    }
    return x
}

function (mutable p: &Parser).parse_element_list() -> [ast::Expr] {
    let mutable list: [ast::Expr] = nil
    if p.trace {
        defer un(trace(p, "ElementList"))
    }
    while p.tok != token::RBRACE and p.tok != token::EOF {
        list = list.appending(p.parse_element())
        if not p.at_comma("composite literal", token::RBRACE) {
            break
        }
        p.next()
    }
    return list
}

function (mutable p: &Parser).parse_literal_value(typ: ast::Expr) -> ast::Expr {
    defer dec_nest_lev(inc_nest_lev(p))
    if p.trace {
        defer un(trace(p, "LiteralValue"))
    }
    let lbrace = p.expect(token::LBRACE)
    let mutable elts: [ast::Expr] = nil
    p.expr_lev += 1
    if p.tok != token::RBRACE {
        elts = p.parse_element_list()
    }
    p.expr_lev -= 1
    let rbrace = p.expect_closing(token::RBRACE, "composite literal")
    return &ast::CompositeLit { type: typ, lbrace: lbrace, elts: elts, rbrace: rbrace }
}

function (mutable p: &Parser).parse_primary_expr(mutable x: ast::Expr) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "PrimaryExpr"))
    }
    if x == nil {
        x = p.parse_operand()
    }
    let mutable n: integer = 0
    defer function() {
        p.nest_lev -= n
    }()
    {
        n = 1
        loop {
            inc_nest_lev(p)
            when p.tok is {
                token::PERIOD => {
                    p.next()
                    when p.tok is {
                        token::IDENT => {
                            x = p.parse_selector(x)
                        }
                        token::LPAREN => {
                            x = p.parse_type_assertion(x)
                        }
                        _ => {
                            let pos = p.pos
                            p.error_expected(pos, "selector or type assertion")
                            if p.tok != token::RBRACE {
                                p.next()
                            }
                            let sel = &ast::Ident { name_pos: pos, name: "_" }
                            x = &ast::SelectorExpr { x: x, sel: sel }
                        }
                    }
                }
                token::LBRACK => {
                    x = p.parse_index_or_slice_or_instance(x)
                }
                token::LPAREN => {
                    x = p.parse_call_or_conversion(x)
                }
                token::LBRACE => {
                    let t = ast::unparen(x)
                    when t is {
                        &ast::BadExpr | &ast::Ident | &ast::SelectorExpr => {
                            if p.expr_lev < 0 {
                                return x
                            }
                        }
                        &ast::IndexExpr | &ast::IndexListExpr => {
                            if p.expr_lev < 0 {
                                return x
                            }
                        }
                        &ast::ArrayType | &ast::StructType | &ast::MapType => {
                        }
                        _ => {
                            return x
                        }
                    }
                    if t != x {
                        p.error(t.pos(), "cannot parenthesize type in composite literal")
                    }
                    x = p.parse_literal_value(x)
                }
                _ => {
                    return x
                }
            }
            n += 1
        }
    }
}

function (mutable p: &Parser).parse_unary_expr() -> ast::Expr {
    defer dec_nest_lev(inc_nest_lev(p))
    if p.trace {
        defer un(trace(p, "UnaryExpr"))
    }
    when p.tok is {
        token::ADD | token::SUB | token::NOT | token::XOR | token::AND | token::TILDE => {
            let pos = p.pos
            let op = p.tok
            p.next()
            let x = p.parse_unary_expr()
            return &ast::UnaryExpr { op_pos: pos, op: op, x: x }
        }
        token::ARROW => {
            let mutable arrow = p.pos
            p.next()
            let x = p.parse_unary_expr()
            {
                let (mutable typ, mutable ok) = try_as<&ast::ChanType>(x)
                if ok {
                    let mutable dir = ast::SEND
                    while ok and dir == ast::SEND {
                        if typ.dir == ast::RECV {
                            p.error_expected(typ.arrow, "'chan'")
                        }
                        (arrow, typ.begin, typ.arrow) = (typ.arrow, arrow, arrow)
                        (dir, typ.dir) = (typ.dir, ast::RECV)
                        (typ, ok) = try_as<&ast::ChanType>(typ.value)
                    }
                    if dir == ast::SEND {
                        p.error_expected(arrow, "channel type")
                    }
                    return x
                }
            }
            return &ast::UnaryExpr { op_pos: arrow, op: token::ARROW, x: x }
        }
        token::MUL => {
            let pos = p.pos
            p.next()
            let x = p.parse_unary_expr()
            return &ast::StarExpr { star: pos, x: x }
        }
    }
    return p.parse_primary_expr(nil)
}

function (p: &Parser).tok_prec() -> (token::Token, integer) {
    let mutable tok = p.tok
    if p.in_rhs and tok == token::ASSIGN {
        tok = token::EQL
    }
    return (tok, tok.precedence())
}

// Parser.parse_binary_expr parses a (possibly) binary expression.
// If x is non-nil, it is used as the left operand.
// TODO(rfindley): parseBinaryExpr has become overloaded. Consider refactoring.
function (mutable p: &Parser).parse_binary_expr(mutable x: ast::Expr, prec1: integer) -> ast::Expr {
    if p.trace {
        defer un(trace(p, "BinaryExpr"))
    }
    if x == nil {
        x = p.parse_unary_expr()
    }
    let mutable n: integer = 0
    defer function() {
        p.nest_lev -= n
    }()
    {
        n = 1
        loop {
            inc_nest_lev(p)
            let (op, oprec) = p.tok_prec()
            if oprec < prec1 {
                return x
            }
            let pos = p.expect(op)
            let y = p.parse_binary_expr(nil, oprec + 1)
            x = &ast::BinaryExpr { x: x, op_pos: pos, op: op, y: y }
            n += 1
        }
    }
}

// The result may be a type or even a raw type ([...]int).
function (mutable p: &Parser).parse_expr() -> ast::Expr {
    if p.trace {
        defer un(trace(p, "Expression"))
    }
    return p.parse_binary_expr(nil, token::LOWEST_PREC + 1)
}

function (mutable p: &Parser).parse_rhs() -> ast::Expr {
    let old = p.in_rhs
    p.in_rhs = true
    let x = p.parse_expr()
    p.in_rhs = old
    return x
}

const BASIC = 0

const LABEL_OK = 1

const RANGE_OK = 2

// Parser.parse_simple_stmt returns true as 2nd result if it parsed the assignment
// of a range clause (with mode == rangeOk). The returned statement is an
// assignment with a right-hand side that is a single unary expression of
// the form "range x". No guarantees are given for the left-hand side.
function (mutable p: &Parser).parse_simple_stmt(mode: integer) -> (ast::Stmt, boolean) {
    if p.trace {
        defer un(trace(p, "SimpleStmt"))
    }
    let x = p.parse_list(false)
    when p.tok is {
        token::DEFINE | token::ASSIGN | token::ADD_ASSIGN | token::SUB_ASSIGN | token::MUL_ASSIGN | token::QUO_ASSIGN | token::REM_ASSIGN | token::AND_ASSIGN | token::OR_ASSIGN | token::XOR_ASSIGN | token::SHL_ASSIGN | token::SHR_ASSIGN | token::AND_NOT_ASSIGN => {
            let pos = p.pos
            let tok = p.tok
            p.next()
            let mutable y: [ast::Expr] = nil
            let mutable is_range = false
            if mode == RANGE_OK and p.tok == token::RANGE and (tok == token::DEFINE or tok == token::ASSIGN) {
                let pos = p.pos
                p.next()
                y = [&ast::UnaryExpr { op_pos: pos, op: token::RANGE, x: p.parse_rhs() }]
                is_range = true
            } else {
                y = p.parse_list(true)
            }
            return (&ast::AssignStmt { lhs: x, tok_pos: pos, tok: tok, rhs: y }, is_range)
        }
    }
    if x.length() > 1 {
        p.error_expected(x[0].pos(), "1 expression")
    }
    when p.tok is {
        token::COLON => {
            let colon = p.pos
            p.next()
            {
                let (label, is_ident) = try_as<&ast::Ident>(x[0])
                if mode == LABEL_OK and is_ident {
                    let stmt = &ast::LabeledStmt { label: label, colon: colon, stmt: p.parse_stmt() }
                    return (stmt, false)
                }
            }
            p.error(colon, "illegal label declaration")
            return (&ast::BadStmt { from: x[0].pos(), to: colon + 1 }, false)
        }
        token::ARROW => {
            let arrow = p.pos
            p.next()
            let y = p.parse_rhs()
            return (&ast::SendStmt { chan: x[0], arrow: arrow, value: y }, false)
        }
        token::INC | token::DEC => {
            let s = &ast::IncDecStmt { x: x[0], tok_pos: p.pos, tok: p.tok }
            p.next()
            return (s, false)
        }
    }
    return (&ast::ExprStmt { x: x[0] }, false)
}

function (mutable p: &Parser).parse_call_expr(call_type: string) -> &ast::CallExpr {
    let mutable x = p.parse_rhs()
    {
        let t = ast::unparen(x)
        if t != x {
            p.error(x.pos(), fmt::sprintf("expression in %s must not be parenthesized", call_type))
            x = t
        }
    }
    {
        let (call, is_call) = try_as<&ast::CallExpr>(x)
        if is_call {
            return call
        }
    }
    {
        let (_, is_bad) = try_as<&ast::BadExpr>(x)
        if not is_bad {
            p.error(x.end(), fmt::sprintf("expression in %s must be function call", call_type))
        }
    }
    return nil
}

function (mutable p: &Parser).parse_go_stmt() -> ast::Stmt {
    if p.trace {
        defer un(trace(p, "GoStmt"))
    }
    let pos = p.expect(token::GO)
    let call = p.parse_call_expr("go")
    p.expect_semi()
    if call == nil {
        return &ast::BadStmt { from: pos, to: pos + 2 }
    }
    return &ast::GoStmt { go: pos, call: call }
}

function (mutable p: &Parser).parse_defer_stmt() -> ast::Stmt {
    if p.trace {
        defer un(trace(p, "DeferStmt"))
    }
    let pos = p.expect(token::DEFER)
    let call = p.parse_call_expr("defer")
    p.expect_semi()
    if call == nil {
        return &ast::BadStmt { from: pos, to: pos + 5 }
    }
    return &ast::DeferStmt { defer: pos, call: call }
}

function (mutable p: &Parser).parse_return_stmt() -> &ast::ReturnStmt {
    if p.trace {
        defer un(trace(p, "ReturnStmt"))
    }
    let pos = p.pos
    p.expect(token::RETURN)
    let mutable x: [ast::Expr] = nil
    if p.tok != token::SEMICOLON and p.tok != token::RBRACE {
        x = p.parse_list(true)
    }
    p.expect_semi()
    return &ast::ReturnStmt { return: pos, results: x }
}

function (mutable p: &Parser).parse_branch_stmt(tok: token::Token) -> &ast::BranchStmt {
    if p.trace {
        defer un(trace(p, "BranchStmt"))
    }
    let pos = p.expect(tok)
    let mutable label: &ast::Ident = nil
    if tok == token::GOTO or ((tok == token::CONTINUE or tok == token::BREAK) and p.tok == token::IDENT) {
        label = p.parse_ident()
    }
    p.expect_semi()
    return &ast::BranchStmt { tok_pos: pos, tok: tok, label: label }
}

function (mutable p: &Parser).make_expr(s: ast::Stmt, want: string) -> ast::Expr {
    if s == nil {
        return nil
    }
    {
        let (es, is_expr) = try_as<&ast::ExprStmt>(s)
        if is_expr {
            return es.x
        }
    }
    let mutable found = "simple statement"
    {
        let (_, is_ass) = try_as<&ast::AssignStmt>(s)
        if is_ass {
            found = "assignment"
        }
    }
    p.error(s.pos(), fmt::sprintf("expected %s, found %s (missing parentheses around composite literal?)", want, found))
    return &ast::BadExpr { from: s.pos(), to: s.end() }
}

// Parser.parse_if_header is an adjusted version of parser.header
// in cmd/compile/internal/syntax/parser.go, which has
// been tuned for better error handling.
function (mutable p: &Parser).parse_if_header() -> (ast::Stmt, ast::Expr) {
    let mutable init: ast::Stmt = nil
    let mutable cond: ast::Expr = nil
    if p.tok == token::LBRACE {
        p.error(p.pos, "missing condition in if statement")
        cond = &ast::BadExpr { from: p.pos, to: p.pos }
        return (init, cond)
    }
    let prev_lev = p.expr_lev
    p.expr_lev = -1
    if p.tok != token::SEMICOLON {
        if p.tok == token::VAR {
            p.next()
            p.error(p.pos, "var declaration not allowed in if initializer")
        }
        (init, _) = p.parse_simple_stmt(BASIC)
    }
    let mutable cond_stmt: ast::Stmt = nil
    let mutable semi = struct { pos: token::Pos, lit: string } {}
    if p.tok != token::LBRACE {
        if p.tok == token::SEMICOLON {
            semi.pos = p.pos
            semi.lit = p.lit
            p.next()
        } else {
            p.expect(token::SEMICOLON)
        }
        if p.tok != token::LBRACE {
            (cond_stmt, _) = p.parse_simple_stmt(BASIC)
        }
    } else {
        cond_stmt = init
        init = nil
    }
    if cond_stmt != nil {
        cond = p.make_expr(cond_stmt, "boolean expression")
    } else if semi.pos.is_valid() {
        if semi.lit == "\n" {
            p.error(semi.pos, "unexpected newline, expecting { after if clause")
        } else {
            p.error(semi.pos, "missing condition in if statement")
        }
    }
    if cond == nil {
        cond = &ast::BadExpr { from: p.pos, to: p.pos }
    }
    p.expr_lev = prev_lev
    return (init, cond)
}

function (mutable p: &Parser).parse_if_stmt() -> &ast::IfStmt {
    defer dec_nest_lev(inc_nest_lev(p))
    if p.trace {
        defer un(trace(p, "IfStmt"))
    }
    let pos = p.expect(token::IF)
    let (init, cond) = p.parse_if_header()
    let body = p.parse_block_stmt()
    let mutable else_: ast::Stmt = nil
    if p.tok == token::ELSE {
        p.next()
        when p.tok is {
            token::IF => {
                else_ = p.parse_if_stmt()
            }
            token::LBRACE => {
                else_ = p.parse_block_stmt()
                p.expect_semi()
            }
            _ => {
                p.error_expected(p.pos, "if statement or block")
                else_ = &ast::BadStmt { from: p.pos, to: p.pos }
            }
        }
    } else {
        p.expect_semi()
    }
    return &ast::IfStmt { if: pos, init: init, cond: cond, body: body, else: else_ }
}

function (mutable p: &Parser).parse_case_clause() -> &ast::CaseClause {
    if p.trace {
        defer un(trace(p, "CaseClause"))
    }
    let pos = p.pos
    let mutable list: [ast::Expr] = nil
    if p.tok == token::CASE {
        p.next()
        list = p.parse_list(true)
    } else {
        p.expect(token::DEFAULT)
    }
    let colon = p.expect(token::COLON)
    let body = p.parse_stmt_list()
    return &ast::CaseClause { case: pos, list: list, colon: colon, body: body }
}

function is_type_switch_assert(x: ast::Expr) -> boolean {
    let (a, ok) = try_as<&ast::TypeAssertExpr>(x)
    return ok and a.type == nil
}

function (mutable p: &Parser).is_type_switch_guard(s: ast::Stmt) -> boolean {
    when s is {
        &ast::ExprStmt as t => {
            return is_type_switch_assert(t.x)
        }
        &ast::AssignStmt as t => {
            if t.lhs.length() == 1 and t.rhs.length() == 1 and is_type_switch_assert(t.rhs[0]) {
                when t.tok is {
                    token::ASSIGN => {
                        p.error(t.tok_pos, "expected ':=', found '='")
                        {
                            return true
                        }
                    }
                    token::DEFINE => {
                        return true
                    }
                }
            }
        }
    }
    return false
}

function (mutable p: &Parser).parse_switch_stmt() -> ast::Stmt {
    if p.trace {
        defer un(trace(p, "SwitchStmt"))
    }
    let pos = p.expect(token::SWITCH)
    let mutable s1: ast::Stmt = nil
    let mutable s2: ast::Stmt = nil
    if p.tok != token::LBRACE {
        let prev_lev = p.expr_lev
        p.expr_lev = -1
        if p.tok != token::SEMICOLON {
            (s2, _) = p.parse_simple_stmt(BASIC)
        }
        if p.tok == token::SEMICOLON {
            p.next()
            s1 = s2
            s2 = nil
            if p.tok != token::LBRACE {
                (s2, _) = p.parse_simple_stmt(BASIC)
            }
        }
        p.expr_lev = prev_lev
    }
    let type_switch = p.is_type_switch_guard(s2)
    let lbrace = p.expect(token::LBRACE)
    let mutable list: [ast::Stmt] = nil
    while p.tok == token::CASE or p.tok == token::DEFAULT {
        list = list.appending(p.parse_case_clause())
    }
    let rbrace = p.expect(token::RBRACE)
    p.expect_semi()
    let body = &ast::BlockStmt { lbrace: lbrace, list: list, rbrace: rbrace }
    if type_switch {
        return &ast::TypeSwitchStmt { switch: pos, init: s1, assign: s2, body: body }
    }
    return &ast::SwitchStmt { switch: pos, init: s1, tag: p.make_expr(s2, "switch expression"), body: body }
}

function (mutable p: &Parser).parse_comm_clause() -> &ast::CommClause {
    if p.trace {
        defer un(trace(p, "CommClause"))
    }
    let pos = p.pos
    let mutable comm: ast::Stmt = nil
    if p.tok == token::CASE {
        p.next()
        let mutable lhs = p.parse_list(false)
        if p.tok == token::ARROW {
            if lhs.length() > 1 {
                p.error_expected(lhs[0].pos(), "1 expression")
            }
            let arrow = p.pos
            p.next()
            let rhs = p.parse_rhs()
            comm = &ast::SendStmt { chan: lhs[0], arrow: arrow, value: rhs }
        } else {
            {
                let tok = p.tok
                if tok == token::ASSIGN or tok == token::DEFINE {
                    if lhs.length() > 2 {
                        p.error_expected(lhs[0].pos(), "1 or 2 expressions")
                        lhs = lhs[0..<2]
                    }
                    let pos = p.pos
                    p.next()
                    let rhs = p.parse_rhs()
                    comm = &ast::AssignStmt { lhs: lhs, tok_pos: pos, tok: tok, rhs: [rhs] }
                } else {
                    if lhs.length() > 1 {
                        p.error_expected(lhs[0].pos(), "1 expression")
                    }
                    comm = &ast::ExprStmt { x: lhs[0] }
                }
            }
        }
    } else {
        p.expect(token::DEFAULT)
    }
    let colon = p.expect(token::COLON)
    let body = p.parse_stmt_list()
    return &ast::CommClause { case: pos, comm: comm, colon: colon, body: body }
}

function (mutable p: &Parser).parse_select_stmt() -> &ast::SelectStmt {
    if p.trace {
        defer un(trace(p, "SelectStmt"))
    }
    let pos = p.expect(token::SELECT)
    let lbrace = p.expect(token::LBRACE)
    let mutable list: [ast::Stmt] = nil
    while p.tok == token::CASE or p.tok == token::DEFAULT {
        list = list.appending(p.parse_comm_clause())
    }
    let rbrace = p.expect(token::RBRACE)
    p.expect_semi()
    let body = &ast::BlockStmt { lbrace: lbrace, list: list, rbrace: rbrace }
    return &ast::SelectStmt { select: pos, body: body }
}

function (mutable p: &Parser).parse_for_stmt() -> ast::Stmt {
    if p.trace {
        defer un(trace(p, "ForStmt"))
    }
    let pos = p.expect(token::FOR)
    let mutable s1: ast::Stmt = nil
    let mutable s2: ast::Stmt = nil
    let mutable s3: ast::Stmt = nil
    let mutable is_range: boolean = false
    if p.tok != token::LBRACE {
        let prev_lev = p.expr_lev
        p.expr_lev = -1
        if p.tok != token::SEMICOLON {
            if p.tok == token::RANGE {
                let pos = p.pos
                p.next()
                let y: [ast::Expr] = [&ast::UnaryExpr { op_pos: pos, op: token::RANGE, x: p.parse_rhs() }]
                s2 = &ast::AssignStmt { rhs: y }
                is_range = true
            } else {
                (s2, is_range) = p.parse_simple_stmt(RANGE_OK)
            }
        }
        if not is_range and p.tok == token::SEMICOLON {
            p.next()
            s1 = s2
            s2 = nil
            if p.tok != token::SEMICOLON {
                (s2, _) = p.parse_simple_stmt(BASIC)
            }
            p.expect_semi()
            if p.tok != token::LBRACE {
                (s3, _) = p.parse_simple_stmt(BASIC)
            }
        }
        p.expr_lev = prev_lev
    }
    let mutable body = p.parse_block_stmt()
    p.expect_semi()
    if is_range {
        let as = assert_as<&ast::AssignStmt>(s2)
        let mutable key: ast::Expr = nil
        let mutable value: ast::Expr = nil
        when as.lhs.length() is {
            0 => {
            }
            1 => {
                key = as.lhs[0]
            }
            2 => {
                (key, value) = (as.lhs[0], as.lhs[1])
            }
            _ => {
                p.error_expected(as.lhs[as.lhs.length() - 1].pos(), "at most 2 expressions")
                return &ast::BadStmt { from: pos, to: body.end() }
            }
        }
        let x = (assert_as<&ast::UnaryExpr>(as.rhs[0])).x
        return &ast::RangeStmt {
            for: pos,
            key: key,
            value: value,
            tok_pos: as.tok_pos,
            tok: as.tok,
            range: as.rhs[0].pos(),
            x: x,
            body: body,
        }
    }
    return &ast::ForStmt { for: pos, init: s1, cond: p.make_expr(s2, "boolean or range expression"), post: s3, body: body }
}

function (mutable p: &Parser).parse_stmt() -> ast::Stmt {
    let mutable s: ast::Stmt = nil
    defer dec_nest_lev(inc_nest_lev(p))
    if p.trace {
        defer un(trace(p, "Statement"))
    }
    when p.tok is {
        token::CONST | token::TYPE | token::VAR => {
            s = &ast::DeclStmt { decl: p.parse_decl(stmt_start) }
        }
        token::IDENT | token::INT | token::FLOAT | token::IMAG | token::CHAR | token::STRING | token::FUNC | token::LPAREN | token::LBRACK | token::STRUCT | token::MAP | token::CHAN | token::INTERFACE | token::ADD | token::SUB | token::MUL | token::AND | token::XOR | token::ARROW | token::NOT => {
            (s, _) = p.parse_simple_stmt(LABEL_OK)
            {
                let (_, is_labeled_stmt) = try_as<&ast::LabeledStmt>(s)
                if not is_labeled_stmt {
                    p.expect_semi()
                }
            }
        }
        token::GO => {
            s = p.parse_go_stmt()
        }
        token::DEFER => {
            s = p.parse_defer_stmt()
        }
        token::RETURN => {
            s = p.parse_return_stmt()
        }
        token::BREAK | token::CONTINUE | token::GOTO | token::FALLTHROUGH => {
            s = p.parse_branch_stmt(p.tok)
        }
        token::LBRACE => {
            s = p.parse_block_stmt()
            p.expect_semi()
        }
        token::IF => {
            s = p.parse_if_stmt()
        }
        token::SWITCH => {
            s = p.parse_switch_stmt()
        }
        token::SELECT => {
            s = p.parse_select_stmt()
        }
        token::FOR => {
            s = p.parse_for_stmt()
        }
        token::SEMICOLON => {
            s = &ast::EmptyStmt { semicolon: p.pos, implicit: p.lit == "\n" }
            p.next()
        }
        token::RBRACE => {
            s = &ast::EmptyStmt { semicolon: p.pos, implicit: true }
        }
        _ => {
            let pos = p.pos
            p.error_expected(pos, "statement")
            p.advance(stmt_start)
            s = &ast::BadStmt { from: pos, to: p.pos }
        }
    }
    return s
}

type ParseSpecFunction = (&ast::CommentGroup, token::Token, integer) -> ast::Spec

function (mutable p: &Parser).parse_import_spec(doc: &ast::CommentGroup, _: token::Token, _: integer) -> ast::Spec {
    if p.trace {
        defer un(trace(p, "ImportSpec"))
    }
    let mutable ident: &ast::Ident = nil
    when p.tok is {
        token::IDENT => {
            ident = p.parse_ident()
        }
        token::PERIOD => {
            ident = &ast::Ident { name_pos: p.pos, name: "." }
            p.next()
        }
    }
    let pos = p.pos
    let mutable end = p.pos
    let mutable path: string = ""
    if p.tok == token::STRING {
        path = p.lit
        end = p.end()
        p.next()
    } else if p.tok.is_literal() {
        p.error(pos, "import path must be a string")
        p.next()
    } else {
        p.error(pos, "missing import path")
        p.advance(expr_end)
    }
    let comment = p.expect_semi()
    let spec = &ast::ImportSpec {
        doc: doc,
        name: ident,
        path: &ast::BasicLit { value_pos: pos, value_end: end, kind: token::STRING, value: path },
        comment: comment,
    }
    p.imports = p.imports.appending(spec)
    return spec
}

function (mutable p: &Parser).parse_value_spec(doc: &ast::CommentGroup, keyword: token::Token, iota: integer) -> ast::Spec {
    if p.trace {
        defer un(trace(p, keyword.string() + "Spec"))
    }
    let idents = p.parse_ident_list()
    let mutable typ: ast::Expr = nil
    let mutable values: [ast::Expr] = nil
    when keyword is {
        token::CONST => {
            if p.tok != token::EOF and p.tok != token::SEMICOLON and p.tok != token::RPAREN {
                typ = p.try_ident_or_type()
                if p.tok == token::ASSIGN {
                    p.next()
                    values = p.parse_list(true)
                }
            }
        }
        token::VAR => {
            if p.tok != token::ASSIGN {
                typ = p.parse_type()
            }
            if p.tok == token::ASSIGN {
                p.next()
                values = p.parse_list(true)
            }
        }
        _ => {
            panic("unreachable")
        }
    }
    let comment = p.expect_semi()
    let spec = &ast::ValueSpec { doc: doc, names: idents, type: typ, values: values, comment: comment }
    return spec
}

function (mutable p: &Parser).parse_generic_type(mutable spec: &ast::TypeSpec, open_pos: token::Pos, name0: &ast::Ident, typ0: ast::Expr) {
    if p.trace {
        defer un(trace(p, "parseGenericType"))
    }
    let list = p.parse_parameter_list(name0, typ0, token::RBRACK, false)
    let close_pos = p.expect(token::RBRACK)
    spec.type_params = &ast::FieldList { opening: open_pos, list: list, closing: close_pos }
    if p.tok == token::ASSIGN {
        spec.assign = p.pos
        p.next()
    }
    spec.type = p.parse_type()
}

function (mutable p: &Parser).parse_type_spec(doc: &ast::CommentGroup, _: token::Token, _: integer) -> ast::Spec {
    if p.trace {
        defer un(trace(p, "TypeSpec"))
    }
    let name = p.parse_ident()
    let mutable spec = &ast::TypeSpec { doc: doc, name: name }
    if p.tok == token::LBRACK {
        let lbrack = p.pos
        p.next()
        if p.tok == token::IDENT {
            let mutable x: ast::Expr = p.parse_ident()
            if p.tok != token::LBRACK {
                p.expr_lev += 1
                let lhs = p.parse_primary_expr(x)
                x = p.parse_binary_expr(lhs, token::LOWEST_PREC + 1)
                p.expr_lev -= 1
            }
            {
                let (pname, ptype) = extract_name(x, p.tok == token::COMMA)
                if pname != nil and (ptype != nil or p.tok != token::RBRACK) {
                    p.parse_generic_type(spec, lbrack, pname, ptype)
                } else {
                    spec.type = p.parse_array_type(lbrack, x)
                }
            }
        } else {
            spec.type = p.parse_array_type(lbrack, nil)
        }
    } else {
        if p.tok == token::ASSIGN {
            spec.assign = p.pos
            p.next()
        }
        spec.type = p.parse_type()
    }
    spec.comment = p.expect_semi()
    return spec
}

// extract_name splits the expression x into (name, expr) if syntactically
// x can be written as name expr. The split only happens if expr is a type
// element (per the isTypeElem predicate) or if force is set.
// If x is just a name, the result is (name, nil). If the split succeeds,
// the result is (name, expr). Otherwise the result is (nil, x).
// Examples:
// x           force    name    expr
// ------------------------------------
// P*[]int     T/F      P       *[]int
// P*E         T        P       *E
// P*E         F        nil     P*E
// P([]int)    T/F      P       ([]int)
// P(E)        T        P       (E)
// P(E)        F        nil     P(E)
// P*E|F|~G    T/F      P       *E|F|~G
// P*E|F|G     T        P       *E|F|G
// P*E|F|G     F        nil     P*E|F|G
function extract_name(x: ast::Expr, force: boolean) -> (&ast::Ident, ast::Expr) {
    when x is {
        &ast::Ident as x => {
            return (x, nil)
        }
        &ast::BinaryExpr as x => {
            when x.op is {
                token::MUL => {
                    {
                        let (name, _) = try_as<&ast::Ident>(x.x)
                        if name != nil and (force or is_type_elem(x.y)) {
                            return (name, &ast::StarExpr { star: x.op_pos, x: x.y })
                        }
                    }
                }
                token::OR => {
                    {
                        let (name, lhs) = extract_name(x.x, force or is_type_elem(x.y))
                        if name != nil and lhs != nil {
                            let mutable op = *x
                            op.x = lhs
                            return (name, &op)
                        }
                    }
                }
            }
        }
        &ast::CallExpr as x => {
            {
                let (name, _) = try_as<&ast::Ident>(x.fun)
                if name != nil {
                    if x.args.length() == 1 and x.ellipsis == token::NO_POS and (force or is_type_elem(x.args[0])) {
                        return (name, &ast::ParenExpr { lparen: x.lparen, x: x.args[0], rparen: x.rparen })
                    }
                }
            }
        }
    }
    return (nil, x)
}

// is_type_elem reports whether x is a (possibly parenthesized) type element expression.
// The result is false if x could be a type element OR an ordinary (value) expression.
function is_type_elem(x: ast::Expr) -> boolean {
    when x is {
        &ast::ArrayType | &ast::StructType | &ast::FuncType | &ast::InterfaceType | &ast::MapType | &ast::ChanType => {
            return true
        }
        &ast::BinaryExpr as x => {
            return is_type_elem(x.x) or is_type_elem(x.y)
        }
        &ast::UnaryExpr as x => {
            return x.op == token::TILDE
        }
        &ast::ParenExpr as x => {
            return is_type_elem(x.x)
        }
    }
    return false
}

function (mutable p: &Parser).parse_gen_decl(keyword: token::Token, f: ParseSpecFunction) -> &ast::GenDecl {
    if p.trace {
        defer un(trace(p, "GenDecl(" + keyword.string() + ")"))
    }
    let doc = p.lead_comment
    let pos = p.expect(keyword)
    let mutable lparen: token::Pos = 0
    let mutable rparen: token::Pos = 0
    let mutable list: [ast::Spec] = nil
    if p.tok == token::LPAREN {
        lparen = p.pos
        p.next()
        {
            let mutable iota = 0
            while p.tok != token::RPAREN and p.tok != token::EOF {
                list = list.appending(f(p.lead_comment, keyword, iota))
                iota += 1
            }
        }
        rparen = p.expect(token::RPAREN)
        p.expect_semi()
    } else {
        list = list.appending(f(nil, keyword, 0))
    }
    return &ast::GenDecl { doc: doc, tok_pos: pos, tok: keyword, lparen: lparen, specs: list, rparen: rparen }
}

function (mutable p: &Parser).parse_func_decl() -> &ast::FuncDecl {
    if p.trace {
        defer un(trace(p, "FunctionDecl"))
    }
    let doc = p.lead_comment
    let pos = p.expect(token::FUNC)
    let mutable recv: &ast::FieldList = nil
    if p.tok == token::LPAREN {
        recv = p.parse_parameters(false)
    }
    let ident = p.parse_ident()
    let mutable tparams: &ast::FieldList = nil
    if p.tok == token::LBRACK {
        tparams = p.parse_type_parameters()
    }
    let params = p.parse_parameters(false)
    let results = p.parse_parameters(true)
    let mutable body: &ast::BlockStmt = nil
    when p.tok is {
        token::LBRACE => {
            body = p.parse_body()
            p.expect_semi()
        }
        token::SEMICOLON => {
            p.next()
            if p.tok == token::LBRACE {
                p.error(p.pos, "unexpected semicolon or newline before {")
                body = p.parse_body()
                p.expect_semi()
            }
        }
        _ => {
            p.expect_semi()
        }
    }
    let decl = &ast::FuncDecl {
        doc: doc,
        recv: recv,
        name: ident,
        type: &ast::FuncType { func: pos, type_params: tparams, params: params, results: results },
        body: body,
    }
    return decl
}

function (mutable p: &Parser).parse_decl(sync: {token::Token: boolean}) -> ast::Decl {
    if p.trace {
        defer un(trace(p, "Declaration"))
    }
    let mutable f: ParseSpecFunction = nil
    when p.tok is {
        token::IMPORT => {
            f = p.parse_import_spec
        }
        token::CONST | token::VAR => {
            f = p.parse_value_spec
        }
        token::TYPE => {
            f = p.parse_type_spec
        }
        token::FUNC => {
            return p.parse_func_decl()
        }
        _ => {
            let pos = p.pos
            p.error_expected(pos, "declaration")
            p.advance(sync)
            return &ast::BadDecl { from: pos, to: p.pos }
        }
    }
    return p.parse_gen_decl(p.tok, f)
}

function (mutable p: &Parser).parse_file() -> &ast::File {
    if p.trace {
        defer un(trace(p, "File"))
    }
    if p.errors.len() != 0 {
        return nil
    }
    let doc = p.lead_comment
    let pos = p.expect(token::PACKAGE)
    let ident = p.parse_ident()
    if ident.name == "_" and p.mode & DECLARATION_ERRORS != 0 {
        p.error(p.pos, "invalid package name _")
    }
    p.expect_semi()
    if p.errors.len() != 0 {
        return nil
    }
    let mutable decls: [ast::Decl] = nil
    if p.mode & PACKAGE_CLAUSE_ONLY == 0 {
        while p.tok == token::IMPORT {
            decls = decls.appending(p.parse_gen_decl(token::IMPORT, p.parse_import_spec))
        }
        if p.mode & IMPORTS_ONLY == 0 {
            let mutable prev = token::IMPORT
            while p.tok != token::EOF {
                if p.tok == token::IMPORT and prev != token::IMPORT {
                    p.error(p.pos, "imports must appear before other declarations")
                }
                prev = p.tok
                decls = decls.appending(p.parse_decl(decl_start))
            }
        }
    }
    let f = &ast::File {
        doc: doc,
        package: pos,
        name: ident,
        decls: decls,
        imports: p.imports,
        comments: p.comments,
        go_version: p.go_version,
    }
    let mutable decl_err: (token::Pos, string) -> unit = nil
    if p.mode & DECLARATION_ERRORS != 0 {
        decl_err = p.error
    }
    if p.mode & SKIP_OBJECT_RESOLUTION == 0 {
        resolve_file(f, p.file, decl_err)
    }
    return f
}

// pack_index_expr returns an IndexExpr x[expr0] or IndexListExpr x[expr0, ...].
function pack_index_expr(x: ast::Expr, lbrack: token::Pos, exprs: [ast::Expr], rbrack: token::Pos) -> ast::Expr {
    when exprs.length() is {
        0 => {
            panic("internal error: packIndexExpr with empty expr slice")
        }
        1 => {
            return &ast::IndexExpr { x: x, lbrack: lbrack, index: exprs[0], rbrack: rbrack }
        }
        _ => {
            return &ast::IndexListExpr { x: x, lbrack: lbrack, indices: exprs, rbrack: rbrack }
        }
    }
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/parser.go
module syntax

import fmt
import go.build.constraint
import io
import path.filepath
import strconv
import strings

const DEBUG = false

const TRACE = false

struct Parser {
    file: &PosBase,
    errh: ErrorHandler,
    mode: Mode,
    pragh: PragmaHandler,
    scanner: Scanner,
    base: &PosBase,
    first: Error,
    errcnt: integer,
    pragma: Pragma,
    go_version: string,
    top: boolean,
    fnest: integer,
    xnest: integer,
    indent: [byte],
}

function (self_recv: &Parser).at_ident_char(first: boolean) -> boolean {
    return self_recv.scanner.at_ident_char(first)
}

function (self_recv: &Parser).comment(text: string) {
    self_recv.scanner.comment(text)
}

function (self_recv: &Parser).digits(base: integer, invalid: &integer) -> integer {
    return self_recv.scanner.digits(base, invalid)
}

function (self_recv: &Parser).error_atf(offset: integer, format: string, args: any...) {
    self_recv.scanner.error_atf(offset, format, args...)
}

function (self_recv: &Parser).errorf(format: string, args: any...) {
    self_recv.scanner.errorf(format, args...)
}

function (self_recv: &Parser).escape(quote: int32) -> boolean {
    return self_recv.scanner.escape(quote)
}

function (self_recv: &Parser).fill() {
    self_recv.scanner.source.fill()
}

function (self_recv: &Parser).full_comment() {
    self_recv.scanner.full_comment()
}

function (self_recv: &Parser).ident() {
    self_recv.scanner.ident()
}

function (self_recv: &Parser).line_comment() {
    self_recv.scanner.line_comment()
}

function (self_recv: &Parser).next() {
    self_recv.scanner.next()
}

function (self_recv: &Parser).nextch() {
    self_recv.scanner.source.nextch()
}

function (self_recv: &Parser).number(seen_point: boolean) {
    self_recv.scanner.number(seen_point)
}

function (self_recv: &Parser).raw_string() {
    self_recv.scanner.raw_string()
}

function (self_recv: &Parser).rewind() {
    self_recv.scanner.source.rewind()
}

function (self_recv: &Parser).rune() {
    self_recv.scanner.rune()
}

function (self_recv: &Parser).segment() -> [byte] {
    return self_recv.scanner.source.segment()
}

function (self_recv: &Parser).set_lit(kind: LitKind, ok: boolean) {
    self_recv.scanner.set_lit(kind, ok)
}

function (self_recv: &Parser).skip_comment() -> boolean {
    return self_recv.scanner.skip_comment()
}

function (self_recv: &Parser).skip_line() {
    self_recv.scanner.skip_line()
}

function (self_recv: &Parser).start() {
    self_recv.scanner.source.start()
}

function (self_recv: &Parser).std_string() {
    self_recv.scanner.std_string()
}

function (self_recv: &Parser).stop() {
    self_recv.scanner.source.stop()
}

function (mutable p: &Parser).init(file: &PosBase, r: io::Reader, errh: ErrorHandler, pragh: PragmaHandler, mode: Mode) {
    p.top = true
    p.file = file
    p.errh = errh
    p.mode = mode
    p.pragh = pragh
    p.scanner.init(r, function(line: uint, col: uint, msg: string) {
        if msg[0] != '/' {
            p.error_at(p.pos_at(line, col), msg)
            return
        }
        let text = comment_text(msg)
        if (col == COLBASE or msg[1] == '*') and strings::has_prefix(text, "line ") {
            let mutable pos = Pos {}
            if msg[1] == '/' {
                pos = make_pos(p.file, line + 1, COLBASE)
            } else {
                pos = make_pos(p.file, line, col + (msg.length() as uint))
            }
            p.update_base(pos, line, col + 2 + 5, text[5..])
            return
        }
        if strings::has_prefix(text, "go:") {
            if p.top and strings::has_prefix(msg, "//go:build") {
                {
                    let (x, err) = constraint::parse(msg)
                    if err == nil {
                        p.go_version = constraint::go_version(x)
                    }
                }
            }
            if pragh != nil {
                p.pragma = pragh(p.pos_at(line, col + 2), p.scanner.blank, text, p.pragma)
            }
        }
    }, DIRECTIVES)
    p.base = file
    p.first = nil
    p.errcnt = 0
    p.pragma = nil
    p.fnest = 0
    p.xnest = 0
    p.indent = nil
}

// Parser.take_pragma returns the current parsed pragmas
// and clears them from the parser state.
function (mutable p: &Parser).take_pragma() -> Pragma {
    let prag = p.pragma
    p.pragma = nil
    return prag
}

// Parser.clear_pragma is called at the end of a statement or
// other Go form that does NOT accept a pragma.
// It sends the pragma back to the pragma handler
// to be reported as unused.
function (mutable p: &Parser).clear_pragma() {
    if p.pragma != nil {
        p.pragh(p.pos(), p.scanner.blank, "", p.pragma)
        p.pragma = nil
    }
}

// Parser.update_base sets the current position base to a new line base at pos.
// The base's filename, line, and column values are extracted from text
// which is positioned at (tline, tcol) (only needed for error messages).
function (mutable p: &Parser).update_base(pos: Pos, tline: uint, tcol: uint, mutable text: string) {
    let (mutable i, n, ok) = trailing_digits(text)
    if i == 0 {
        return
    }
    if not ok {
        p.error_at(p.pos_at(tline, tcol + i), "invalid line number: " + text[i..])
        return
    }
    let mutable line: uint = 0
    let mutable col: uint = 0
    let (mutable i2, n2, ok2) = trailing_digits(text[..<i - 1])
    if ok2 {
        (i, i2) = (i2, i)
        (line, col) = (n2, n)
        if col == 0 or col > POS_MAX {
            p.error_at(p.pos_at(tline, tcol + i2), "invalid column number: " + text[i2..])
            return
        }
        text = text[..<i2 - 1]
    } else {
        line = n
    }
    if line == 0 or line > POS_MAX {
        p.error_at(p.pos_at(tline, tcol + i), "invalid line number: " + text[i..])
        return
    }
    let mutable filename = text[..<i - 1]
    let mutable trimmed = false
    if filename == "" and ok2 {
        filename = p.base.filename()
        trimmed = p.base.trimmed()
    } else if filename != "" {
        filename = filepath::clean(filename)
        if not filepath::is_abs(filename) {
            {
                let dir = filepath::dir(p.file.filename())
                if dir != "." {
                    filename = filepath::join(dir, filename)
                }
            }
        }
    }
    p.base = new_line_base(pos, filename, trimmed, line, col)
}

function comment_text(s: string) -> string {
    if s[..<2] == "/*" {
        return s[2..<s.length() - 2]
    }
    let mutable i = s.length()
    if s[i - 1] == '\r' {
        i -= 1
    }
    return s[2..<i]
}

function trailing_digits(text: string) -> (uint, uint, boolean) {
    let i = strings::last_index_byte(text, ':')
    if i < 0 {
        return (0, 0, false)
    }
    let (n, err) = strconv::parse_uint(text[i + 1..], 10, 0)
    return ((i + 1) as uint, n as uint, err == nil)
}

function (mutable p: &Parser).got(tok: Token_inner) -> boolean {
    if p.scanner.tok == tok {
        p.scanner.next()
        return true
    }
    return false
}

function (mutable p: &Parser).want(tok: Token_inner) {
    if not p.got(tok) {
        p.syntax_error("expected " + tokstring(tok))
        p.advance()
    }
}

// Parser.got_assign is like got(_Assign) but it also accepts ":="
// (and reports an error) for better parser error recovery.
function (mutable p: &Parser).got_assign() -> boolean {
    when p.scanner.tok is {
        DEFINE => {
            p.syntax_error("expected =")
            {
                p.scanner.next()
                return true
            }
        }
        ASSIGN => {
            p.scanner.next()
            return true
        }
    }
    return false
}

// Parser.pos_at returns the Pos value for (line, col) and the current position base.
function (p: &Parser).pos_at(line: uint, col: uint) -> Pos {
    return make_pos(p.base, line, col)
}

// Parser.error_at reports an error at the given position.
function (mutable p: &Parser).error_at(pos: Pos, msg: string) {
    let err = ErrorValue { pos: pos, msg: msg }
    if p.first == nil {
        p.first = err
    }
    p.errcnt += 1
    if p.errh == nil {
        panic(p.first)
    }
    p.errh(err)
}

// Parser.syntax_error_at reports a syntax error at the given position.
function (mutable p: &Parser).syntax_error_at(pos: Pos, mutable msg: string) {
    if TRACE {
        p.print("syntax error: " + msg)
    }
    if p.scanner.tok == EOF and p.first != nil {
        return
    }
    when {
        msg == "" => {
        }
        strings::has_prefix(msg, "in ") | strings::has_prefix(msg, "at ") | strings::has_prefix(msg, "after ") => {
            msg = " " + msg
        }
        strings::has_prefix(msg, "expected ") => {
            msg = ", " + msg
        }
        _ => {
            p.error_at(pos, "syntax error: " + msg)
            return
        }
    }
    let mutable tok: string = ""
    when p.scanner.tok is {
        NAME => {
            tok = "name " + p.scanner.lit
        }
        SEMI => {
            tok = p.scanner.lit
        }
        LITERAL => {
            tok = "literal " + p.scanner.lit
        }
        OPERATOR => {
            tok = p.scanner.op.string()
        }
        ASSIGN_OP => {
            tok = p.scanner.op.string() + "="
        }
        INC_OP => {
            tok = p.scanner.op.string()
            tok += tok
        }
        _ => {
            tok = tokstring(p.scanner.tok)
        }
    }
    p.error_at(pos, "syntax error: unexpected " + tok + msg)
}

// tokstring returns the English word for selected punctuation tokens
// for more readable error messages. Use tokstring (not tok.String())
// for user-facing (error) messages; use tok.String() for debugging
// output.
function tokstring(tok: Token_inner) -> string {
    when tok is {
        COMMA => {
            return "comma"
        }
        SEMI => {
            return "semicolon or newline"
        }
    }
    let s = tok.string()
    if BREAK_inner <= tok and tok <= VAR {
        return "keyword " + s
    }
    return s
}

// Convenience methods using the current token position.
function (mutable p: &Parser).pos() -> Pos {
    return p.pos_at(p.scanner.line, p.scanner.col)
}

function (mutable p: &Parser).error(msg: string) {
    p.error_at(p.pos(), msg)
}

function (mutable p: &Parser).syntax_error(msg: string) {
    p.syntax_error_at(p.pos(), msg)
}

// The stopset contains keywords that start a statement.
// They are good synchronization points in case of syntax
// errors and (usually) shouldn't be skipped over.
const STOPSET: uint64 = (1 << BREAK_inner) | (1 << CONST) | (1 << CONTINUE_inner) | (1 << DEFER_inner) | (1 << FALLTHROUGH_inner) | (1 << FOR) | (1 << GO_inner) | (1 << GOTO_inner) | (1 << IF) | (1 << RETURN) | (1 << SELECT) | (1 << SWITCH) | (1 << TYPE) | (1 << VAR)

// Parser.advance consumes tokens until it finds a token of the stopset or followlist.
// The stopset is only considered if we are inside a function (p.fnest > 0).
// The followlist is the list of valid tokens that can follow a production;
// if it is empty, exactly one (non-EOF) token is consumed to ensure progress.
function (mutable p: &Parser).advance(followlist: [Token_inner]...) {
    if TRACE {
        p.print(fmt::sprintf("advance %s", followlist))
    }
    let mutable followset: uint64 = 1 << EOF
    if followlist.length() > 0 {
        if p.fnest > 0 {
            followset |= STOPSET
        }
        for tok in followlist {
            followset |= 1 << tok
        }
    }
    while not contains(followset, p.scanner.tok) {
        if TRACE {
            p.print("skip " + p.scanner.tok.string())
        }
        p.scanner.next()
        if followlist.length() == 0 {
            break
        }
    }
    if TRACE {
        p.print("next " + p.scanner.tok.string())
    }
}

// usage: defer p.trace(msg)()
function (mutable p: &Parser).trace(msg: string) -> () -> unit {
    p.print(msg + " (")
    const TAB = ". "
    p.indent = p.indent.extend(TAB)
    return function() {
        p.indent = p.indent[..<p.indent.length() - TAB.length()]
        {
            let x = recover()
            if x != nil {
                panic(x)
            }
        }
        p.print(")")
    }
}

function (p: &Parser).print(msg: string) {
    fmt::printf("%5d: %s%s\n", p.scanner.line, p.indent, msg)
}

// SourceFile = PackageClause ";" { ImportDecl ";" } { TopLevelDecl ";" } .
function (mutable p: &Parser).file_or_nil() -> &File {
    if TRACE {
        defer p.trace("file")()
    }
    let mutable f = &File {}
    f.node.pos_field = p.pos()
    f.go_version = p.go_version
    p.top = false
    if not p.got(PACKAGE) {
        p.syntax_error("package statement must be first")
        return nil
    }
    f.pragma = p.take_pragma()
    f.pkg_name = p.name()
    p.want(SEMI)
    if p.first != nil {
        return nil
    }
    let mutable prev = IMPORT
    while p.scanner.tok != EOF {
        if p.scanner.tok == IMPORT and prev != IMPORT {
            p.syntax_error("imports must appear before other declarations")
        }
        prev = p.scanner.tok
        when p.scanner.tok is {
            IMPORT => {
                p.scanner.next()
                f.decl_list = p.append_group(f.decl_list, p.import_decl)
            }
            CONST => {
                p.scanner.next()
                f.decl_list = p.append_group(f.decl_list, p.const_decl)
            }
            TYPE => {
                p.scanner.next()
                f.decl_list = p.append_group(f.decl_list, p.type_decl)
            }
            VAR => {
                p.scanner.next()
                f.decl_list = p.append_group(f.decl_list, p.var_decl)
            }
            FUNC => {
                p.scanner.next()
                {
                    let d = p.func_decl_or_nil()
                    if d != nil {
                        f.decl_list = f.decl_list.appending(d)
                    }
                }
            }
            _ => {
                if p.scanner.tok == LBRACE and f.decl_list.length() > 0 and is_empty_func_decl(f.decl_list[f.decl_list.length() - 1]) {
                    p.syntax_error("unexpected semicolon or newline before {")
                } else {
                    p.syntax_error("non-declaration statement outside function body")
                }
                p.advance(IMPORT, CONST, TYPE, VAR, FUNC)
                continue
            }
        }
        p.clear_pragma()
        if p.scanner.tok != EOF and not p.got(SEMI) {
            p.syntax_error("after top level declaration")
            p.advance(IMPORT, CONST, TYPE, VAR, FUNC)
        }
    }
    p.clear_pragma()
    f.eof = p.pos()
    return f
}

function is_empty_func_decl(dcl: Decl) -> boolean {
    let (f, ok) = try_as<&FuncDecl>(dcl)
    return ok and f.body == nil
}

// Parser.list parses a possibly empty, sep-separated list of elements, optionally
// followed by sep, and closed by close (or EOF). sep must be one of _Comma
// or _Semi, and close must be one of _Rparen, _Rbrace, or _Rbrack.
// For each list element, f is called. Specifically, unless we're at close
// (or EOF), f is called at least once. After f returns true, no more list
// elements are accepted. list returns the position of the closing token.
// list = [ f { sep f } [sep] ] close .
function (mutable p: &Parser).list(context: string, sep: Token_inner, close: Token_inner, f: () -> boolean) -> Pos {
    if DEBUG and ((sep != COMMA and sep != SEMI) or (close != RPAREN and close != RBRACE and close != RBRACK)) {
        panic("invalid sep or close argument for list")
    }
    let mutable done = false
    while p.scanner.tok != EOF and p.scanner.tok != close and not done {
        done = f()
        if not p.got(sep) and p.scanner.tok != close {
            p.syntax_error(fmt::sprintf("in %s; possibly missing %s or %s", context, tokstring(sep), tokstring(close)))
            p.advance(RPAREN, RBRACK, RBRACE)
            if p.scanner.tok != close {
                return p.pos()
            }
        }
    }
    let pos = p.pos()
    p.want(close)
    return pos
}

// appendGroup(f) = f | "(" { f ";" } ")" . // ";" is optional before ")"
function (mutable p: &Parser).append_group(mutable list: [Decl], f: (&Group) -> Decl) -> [Decl] {
    if p.scanner.tok == LPAREN {
        let g = &Group {}
        p.clear_pragma()
        p.scanner.next()
        p.list("grouped declaration", SEMI, RPAREN, function() -> boolean {
            {
                let x = f(g)
                if x != nil {
                    list = list.appending(x)
                }
            }
            return false
        })
    } else {
        {
            let x = f(nil)
            if x != nil {
                list = list.appending(x)
            }
        }
    }
    return list
}

// ImportSpec = [ "." | PackageName ] ImportPath .
// ImportPath = string_lit .
function (mutable p: &Parser).import_decl(group: &Group) -> Decl {
    if TRACE {
        defer p.trace("importDecl")()
    }
    let mutable d = &ImportDecl {}
    d.decl.node.pos_field = p.pos()
    d.group = group
    d.pragma = p.take_pragma()
    when p.scanner.tok is {
        NAME => {
            d.local_pkg_name = p.name()
        }
        DOT => {
            d.local_pkg_name = new_name(p.pos(), ".")
            p.scanner.next()
        }
    }
    d.path = p.oliteral()
    if d.path == nil {
        p.syntax_error("missing import path")
        p.advance(SEMI, RPAREN)
        return d
    }
    if not d.path.bad and d.path.kind != STRING_LIT {
        p.syntax_error_at(d.path.expr.node.pos(), "import path must be a string")
        d.path.bad = true
    }
    return d
}

// ConstSpec = IdentifierList [ [ Type ] "=" ExpressionList ] .
function (mutable p: &Parser).const_decl(group: &Group) -> Decl {
    if TRACE {
        defer p.trace("constDecl")()
    }
    let mutable d = &ConstDecl {}
    d.decl.node.pos_field = p.pos()
    d.group = group
    d.pragma = p.take_pragma()
    d.name_list = p.name_list(p.name())
    if p.scanner.tok != EOF and p.scanner.tok != SEMI and p.scanner.tok != RPAREN {
        d.type = p.type_or_nil()
        if p.got_assign() {
            d.values = p.expr_list()
        }
    }
    return d
}

// TypeSpec = identifier [ TypeParams ] [ "=" ] Type .
function (mutable p: &Parser).type_decl(group: &Group) -> Decl {
    if TRACE {
        defer p.trace("typeDecl")()
    }
    let mutable d = &TypeDecl {}
    d.decl.node.pos_field = p.pos()
    d.group = group
    d.pragma = p.take_pragma()
    d.name = p.name()
    if p.scanner.tok == LBRACK {
        let pos = p.pos()
        p.scanner.next()
        when p.scanner.tok is {
            NAME => {
                let mutable x: Expr = p.name()
                if p.scanner.tok != LBRACK {
                    p.xnest += 1
                    x = p.binary_expr(p.pexpr(x, false), 0)
                    p.xnest -= 1
                }
                {
                    let (pname, ptype) = extract_name(x, p.scanner.tok == COMMA)
                    if pname != nil and (ptype != nil or p.scanner.tok != RBRACK) {
                        d.t_param_list = p.param_list(pname, ptype, RBRACK, true, false)
                        d.alias = p.got_assign()
                        d.type = p.type_or_nil()
                    } else {
                        d.type = p.array_type(pos, x)
                    }
                }
            }
            RBRACK => {
                p.scanner.next()
                d.type = p.slice_type(pos)
            }
            _ => {
                d.type = p.array_type(pos, nil)
            }
        }
    } else {
        d.alias = p.got_assign()
        d.type = p.type_or_nil()
    }
    if d.type == nil {
        d.type = p.bad_expr()
        p.syntax_error("in type declaration")
        p.advance(SEMI, RPAREN)
    }
    return d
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
// P([]int)    T/F      P       []int
// P(E)        T        P       E
// P(E)        F        nil     P(E)
// P*E|F|~G    T/F      P       *E|F|~G
// P*E|F|G     T        P       *E|F|G
// P*E|F|G     F        nil     P*E|F|G
function extract_name(x: Expr, force: boolean) -> (&Name, Expr) {
    when x is {
        &Name as x => {
            return (x, nil)
        }
        &Operation as x => {
            if x.y == nil {
                break
            }
            when x.op is {
                MUL => {
                    {
                        let (name, _) = try_as<&Name>(x.x)
                        if name != nil and (force or is_type_elem(x.y)) {
                            let mutable op = *x
                            (op.x, op.y) = (op.y, nil)
                            return (name, &op)
                        }
                    }
                }
                OR => {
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
        &CallExpr as x => {
            {
                let (name, _) = try_as<&Name>(x.fun)
                if name != nil {
                    if x.arg_list.length() == 1 and not x.has_dots and (force or is_type_elem(x.arg_list[0])) {
                        // The parser doesn't keep unnecessary parentheses.
                        // Set the flag below to keep them, for testing
                        // (see go.dev/issues/69206).
                        const KEEP_PARENS = false
                        if KEEP_PARENS {
                            let mutable px = &ParenExpr {}
                            px.expr.node.pos_field = x.expr.node.pos_field
                            px.x = x.arg_list[0]
                            return (name, px)
                        } else {
                            return (name, unparen(x.arg_list[0]))
                        }
                    }
                }
            }
        }
    }
    return (nil, x)
}

// is_type_elem reports whether x is a (possibly parenthesized) type element expression.
// The result is false if x could be a type element OR an ordinary (value) expression.
function is_type_elem(x: Expr) -> boolean {
    when x is {
        &ArrayType | &StructType | &FuncType | &InterfaceType | &SliceType | &MapType | &ChanType => {
            return true
        }
        &Operation as x => {
            return is_type_elem(x.x) or (x.y != nil and is_type_elem(x.y)) or x.op == TILDE
        }
        &ParenExpr as x => {
            return is_type_elem(x.x)
        }
    }
    return false
}

// VarSpec = IdentifierList ( Type [ "=" ExpressionList ] | "=" ExpressionList ) .
function (mutable p: &Parser).var_decl(group: &Group) -> Decl {
    if TRACE {
        defer p.trace("varDecl")()
    }
    let mutable d = &VarDecl {}
    d.decl.node.pos_field = p.pos()
    d.group = group
    d.pragma = p.take_pragma()
    d.name_list = p.name_list(p.name())
    if p.got_assign() {
        d.values = p.expr_list()
    } else {
        d.type = p.type_()
        if p.got_assign() {
            d.values = p.expr_list()
        }
    }
    return d
}

// FunctionDecl = "func" FunctionName [ TypeParams ] ( Function | Signature ) .
// FunctionName = identifier .
// Function     = Signature FunctionBody .
// MethodDecl   = "func" Receiver MethodName ( Function | Signature ) .
// Receiver     = Parameters .
function (mutable p: &Parser).func_decl_or_nil() -> &FuncDecl {
    if TRACE {
        defer p.trace("funcDecl")()
    }
    let mutable f = &FuncDecl {}
    f.decl.node.pos_field = p.pos()
    f.pragma = p.take_pragma()
    let mutable has_recv = false
    if p.got(LPAREN) {
        has_recv = true
        let rcvr = p.param_list(nil, nil, RPAREN, false, false)
        when rcvr.length() is {
            0 => {
                p.error("method has no receiver")
            }
            1 => {
                f.recv = rcvr[0]
            }
            _ => {
                p.error("method has multiple receivers")
                {
                    f.recv = rcvr[0]
                }
            }
        }
    }
    if p.scanner.tok == NAME {
        f.name = p.name()
        (f.t_param_list, f.type) = p.func_type("")
    } else {
        f.name = new_name(p.pos(), "_")
        f.type = &FuncType {}
        f.type.expr.node.pos_field = p.pos()
        let mutable msg = "expected name or ("
        if has_recv {
            msg = "expected name"
        }
        p.syntax_error(msg)
        p.advance(LBRACE, SEMI)
    }
    if p.scanner.tok == LBRACE {
        f.body = p.func_body()
    }
    return f
}

function (mutable p: &Parser).func_body() -> &BlockStmt {
    p.fnest += 1
    let errcnt = p.errcnt
    let body = p.block_stmt("")
    p.fnest -= 1
    if p.mode & CHECK_BRANCHES != 0 and errcnt == p.errcnt {
        check_branches(body, p.errh)
    }
    return body
}

function (mutable p: &Parser).expr() -> Expr {
    if TRACE {
        defer p.trace("expr")()
    }
    return p.binary_expr(nil, 0)
}

// Expression = UnaryExpr | Expression binary_op Expression .
function (mutable p: &Parser).binary_expr(mutable x: Expr, prec: integer) -> Expr {
    if x == nil {
        x = p.unary_expr()
    }
    while (p.scanner.tok == OPERATOR or p.scanner.tok == STAR) and p.scanner.prec > prec {
        let mutable t = &Operation {}
        t.expr.node.pos_field = p.pos()
        t.op = p.scanner.op
        let tprec = p.scanner.prec
        p.scanner.next()
        t.x = x
        t.y = p.binary_expr(nil, tprec)
        x = t
    }
    return x
}

// UnaryExpr = PrimaryExpr | unary_op UnaryExpr .
function (mutable p: &Parser).unary_expr() -> Expr {
    if TRACE {
        defer p.trace("unaryExpr")()
    }
    when p.scanner.tok is {
        OPERATOR | STAR => {
            when p.scanner.op is {
                MUL | ADD | SUB | NOT | XOR | TILDE => {
                    let mutable x = &Operation {}
                    x.expr.node.pos_field = p.pos()
                    x.op = p.scanner.op
                    p.scanner.next()
                    x.x = p.unary_expr()
                    return x
                }
                AND => {
                    let mutable x = &Operation {}
                    x.expr.node.pos_field = p.pos()
                    x.op = AND
                    p.scanner.next()
                    x.x = unparen(p.unary_expr())
                    return x
                }
            }
        }
        ARROW => {
            let pos = p.pos()
            p.scanner.next()
            let x = p.unary_expr()
            {
                let (_, ok) = try_as<&ChanType>(x)
                if ok {
                    let mutable dir = SEND_ONLY
                    let mutable t = x
                    while dir == SEND_ONLY {
                        let (mutable c, ok) = try_as<&ChanType>(t)
                        if not ok {
                            break
                        }
                        dir = c.dir
                        if dir == RECV_ONLY {
                            p.syntax_error("unexpected <-, expected chan")
                        }
                        c.dir = RECV_ONLY
                        t = c.elem
                    }
                    if dir == SEND_ONLY {
                        p.syntax_error(fmt::sprintf("unexpected %s, expected chan", string_val(t)))
                    }
                    return x
                }
            }
            let mutable o = &Operation {}
            o.expr.node.pos_field = pos
            o.op = RECV
            o.x = x
            return o
        }
    }
    return p.pexpr(nil, true)
}

// Parser.call_stmt parses call-like statements that can be preceded by 'defer' and 'go'.
function (mutable p: &Parser).call_stmt() -> &CallStmt {
    if TRACE {
        defer p.trace("callStmt")()
    }
    let mutable s = &CallStmt {}
    s.stmt.node.pos_field = p.pos()
    s.tok = p.scanner.tok
    p.scanner.next()
    let mutable x = p.pexpr(nil, p.scanner.tok == LPAREN)
    {
        let t = unparen(x)
        if t != x {
            p.error_at(x.pos(), fmt::sprintf("expression in %s must not be parenthesized", s.tok))
            x = t
        }
    }
    s.call = x
    return s
}

// Operand     = Literal | OperandName | MethodExpr | "(" Expression ")" .
// Literal     = BasicLit | CompositeLit | FunctionLit .
// BasicLit    = int_lit | float_lit | imaginary_lit | rune_lit | string_lit .
// OperandName = identifier | QualifiedIdent.
function (mutable p: &Parser).operand(mutable keep_parens: boolean) -> Expr {
    if TRACE {
        defer p.trace("operand " + p.scanner.tok.string())()
    }
    when p.scanner.tok is {
        NAME => {
            return p.name()
        }
        LITERAL => {
            return p.oliteral()
        }
        LPAREN => {
            let pos = p.pos()
            p.scanner.next()
            p.xnest += 1
            let mutable x = p.expr()
            p.xnest -= 1
            p.want(RPAREN)
            if p.scanner.tok == LBRACE {
                keep_parens = true
            }
            if keep_parens {
                let mutable px = &ParenExpr {}
                px.expr.node.pos_field = pos
                px.x = x
                x = px
            }
            return x
        }
        FUNC => {
            let pos = p.pos()
            p.scanner.next()
            let (_, ftyp) = p.func_type("function type")
            if p.scanner.tok == LBRACE {
                p.xnest += 1
                let mutable f = &FuncLit {}
                f.expr.node.pos_field = pos
                f.type = ftyp
                f.body = p.func_body()
                p.xnest -= 1
                return f
            }
            return ftyp
        }
        LBRACK | CHAN | MAP | STRUCT | INTERFACE => {
            return p.type_()
        }
        _ => {
            let x = p.bad_expr()
            p.syntax_error("expected expression")
            p.advance(RPAREN, RBRACK, RBRACE)
            return x
        }
    }
}

// Parser.pexpr parses a PrimaryExpr.
// PrimaryExpr =
// Operand |
// Conversion |
// PrimaryExpr Selector |
// PrimaryExpr Index |
// PrimaryExpr Slice |
// PrimaryExpr TypeAssertion |
// PrimaryExpr Arguments .
// Selector       = "." identifier .
// Index          = "[" Expression "]" .
// Slice          = "[" ( [ Expression ] ":" [ Expression ] ) |
// ( [ Expression ] ":" Expression ":" Expression )
// "]" .
// TypeAssertion  = "." "(" Type ")" .
// Arguments      = "(" [ ( ExpressionList | Type [ "," ExpressionList ] ) [ "..." ] [ "," ] ] ")" .
function (mutable p: &Parser).pexpr(mutable x: Expr, keep_parens: boolean) -> Expr {
    if TRACE {
        defer p.trace("pexpr")()
    }
    if x == nil {
        x = p.operand(keep_parens)
    }
    label 'loop:
    loop {
        let pos = p.pos()
        when p.scanner.tok is {
            DOT => {
                p.scanner.next()
                when p.scanner.tok is {
                    NAME => {
                        let mutable t = &SelectorExpr {}
                        t.expr.node.pos_field = pos
                        t.x = x
                        t.sel = p.name()
                        x = t
                    }
                    LPAREN => {
                        p.scanner.next()
                        if p.got(TYPE) {
                            let mutable t = &TypeSwitchGuard {}
                            t.expr.node.pos_field = pos
                            t.x = x
                            x = t
                        } else {
                            let mutable t = &AssertExpr {}
                            t.expr.node.pos_field = pos
                            t.x = x
                            t.type = p.type_()
                            x = t
                        }
                        p.want(RPAREN)
                    }
                    _ => {
                        p.syntax_error("expected name or (")
                        p.advance(SEMI, RPAREN)
                    }
                }
            }
            LBRACK => {
                p.scanner.next()
                let mutable i: Expr = nil
                if p.scanner.tok != COLON {
                    let mutable comma: boolean = false
                    if p.scanner.tok == RBRACK {
                        p.syntax_error("expected operand")
                        i = p.bad_expr()
                    } else {
                        (i, comma) = p.type_list(false)
                    }
                    if comma or p.scanner.tok == RBRACK {
                        p.want(RBRACK)
                        let mutable t = &IndexExpr {}
                        t.expr.node.pos_field = pos
                        t.x = x
                        t.index = i
                        x = t
                        break
                    }
                }
                if not p.got(COLON) {
                    p.syntax_error("expected comma, : or ]")
                    p.advance(COMMA, COLON, RBRACK)
                }
                p.xnest += 1
                let mutable t = &SliceExpr {}
                t.expr.node.pos_field = pos
                t.x = x
                t.index[0] = i
                if p.scanner.tok != COLON and p.scanner.tok != RBRACK {
                    t.index[1] = p.expr()
                }
                if p.scanner.tok == COLON {
                    t.full = true
                    if t.index[1] == nil {
                        p.error("middle index required in 3-index slice")
                        t.index[1] = p.bad_expr()
                    }
                    p.scanner.next()
                    if p.scanner.tok != RBRACK {
                        t.index[2] = p.expr()
                    } else {
                        p.error("final index required in 3-index slice")
                        t.index[2] = p.bad_expr()
                    }
                }
                p.xnest -= 1
                p.want(RBRACK)
                x = t
            }
            LPAREN => {
                let mutable t = &CallExpr {}
                t.expr.node.pos_field = pos
                p.scanner.next()
                t.fun = x
                (t.arg_list, t.has_dots) = p.arg_list()
                x = t
            }
            LBRACE => {
                let t = unparen(x)
                let mutable complit_ok = false
                when t is {
                    &Name | &SelectorExpr => {
                        if p.xnest >= 0 {
                            complit_ok = true
                        }
                    }
                    &IndexExpr => {
                        if p.xnest >= 0 and not is_value(t) {
                            complit_ok = true
                        }
                    }
                    &ArrayType | &SliceType | &StructType | &MapType => {
                        complit_ok = true
                    }
                }
                if not complit_ok {
                    break 'loop
                }
                if t != x {
                    p.syntax_error("cannot parenthesize type in composite literal")
                }
                let mutable n = p.complitexpr()
                n.type = x
                x = n
            }
            _ => {
                break 'loop
            }
        }
    }
    return x
}

// is_value reports whether x syntactically must be a value (and not a type) expression.
function is_value(x: Expr) -> boolean {
    when x is {
        &BasicLit | &CompositeLit | &FuncLit | &SliceExpr | &AssertExpr | &TypeSwitchGuard | &CallExpr => {
            return true
        }
        &Operation as x => {
            return x.op != MUL or x.y != nil
        }
        &ParenExpr as x => {
            return is_value(x.x)
        }
        &IndexExpr as x => {
            return is_value(x.x) or is_value(x.index)
        }
    }
    return false
}

// Element = Expression | LiteralValue .
function (mutable p: &Parser).bare_complitexpr() -> Expr {
    if TRACE {
        defer p.trace("bare_complitexpr")()
    }
    if p.scanner.tok == LBRACE {
        return p.complitexpr()
    }
    return p.expr()
}

// LiteralValue = "{" [ ElementList [ "," ] ] "}" .
function (mutable p: &Parser).complitexpr() -> &CompositeLit {
    if TRACE {
        defer p.trace("complitexpr")()
    }
    let mutable x = &CompositeLit {}
    x.expr.node.pos_field = p.pos()
    p.xnest += 1
    p.want(LBRACE)
    x.rbrace = p.list("composite literal", COMMA, RBRACE, function() -> boolean {
        let mutable e = p.bare_complitexpr()
        if p.scanner.tok == COLON {
            let mutable l = &KeyValueExpr {}
            l.expr.node.pos_field = p.pos()
            p.scanner.next()
            l.key = e
            l.value = p.bare_complitexpr()
            e = l
            x.n_keys += 1
        }
        x.elem_list = x.elem_list.appending(e)
        return false
    })
    p.xnest -= 1
    return x
}

function (mutable p: &Parser).type_() -> Expr {
    if TRACE {
        defer p.trace("type_")()
    }
    let mutable typ = p.type_or_nil()
    if typ == nil {
        typ = p.bad_expr()
        p.syntax_error("expected type")
        p.advance(COMMA, COLON, SEMI, RPAREN, RBRACK, RBRACE)
    }
    return typ
}

function new_indirect(pos: Pos, typ: Expr) -> Expr {
    let mutable o = &Operation {}
    o.expr.node.pos_field = pos
    o.op = MUL
    o.x = typ
    return o
}

// Parser.type_or_nil is like type_ but it returns nil if there was no type
// instead of reporting an error.
// Type     = TypeName | TypeLit | "(" Type ")" .
// TypeName = identifier | QualifiedIdent .
// TypeLit  = ArrayType | StructType | PointerType | FunctionType | InterfaceType |
// SliceType | MapType | Channel_Type .
function (mutable p: &Parser).type_or_nil() -> Expr {
    if TRACE {
        defer p.trace("typeOrNil")()
    }
    let pos = p.pos()
    when p.scanner.tok is {
        STAR => {
            p.scanner.next()
            return new_indirect(pos, p.type_())
        }
        ARROW => {
            p.scanner.next()
            p.want(CHAN)
            let mutable t = &ChanType {}
            t.expr.node.pos_field = pos
            t.dir = RECV_ONLY
            t.elem = p.chan_elem()
            return t
        }
        FUNC => {
            p.scanner.next()
            let (_, t) = p.func_type("function type")
            return t
        }
        LBRACK => {
            p.scanner.next()
            if p.got(RBRACK) {
                return p.slice_type(pos)
            }
            return p.array_type(pos, nil)
        }
        CHAN => {
            p.scanner.next()
            let mutable t = &ChanType {}
            t.expr.node.pos_field = pos
            if p.got(ARROW) {
                t.dir = SEND_ONLY
            }
            t.elem = p.chan_elem()
            return t
        }
        MAP => {
            p.scanner.next()
            p.want(LBRACK)
            let mutable t = &MapType {}
            t.expr.node.pos_field = pos
            t.key = p.type_()
            p.want(RBRACK)
            t.value = p.type_()
            return t
        }
        STRUCT => {
            return p.struct_type()
        }
        INTERFACE => {
            return p.interface_type()
        }
        NAME => {
            return p.qualified_name(nil)
        }
        LPAREN => {
            p.scanner.next()
            let mutable t = p.type_()
            p.want(RPAREN)
            // The parser doesn't keep unnecessary parentheses.
            // Set the flag below to keep them, for testing
            // (see e.g. tests for go.dev/issue/68639).
            const KEEP_PARENS = false
            if KEEP_PARENS {
                let mutable px = &ParenExpr {}
                px.expr.node.pos_field = pos
                px.x = t
                t = px
            }
            return t
        }
    }
    return nil
}

function (mutable p: &Parser).type_instance(typ: Expr) -> Expr {
    if TRACE {
        defer p.trace("typeInstance")()
    }
    let pos = p.pos()
    p.want(LBRACK)
    let mutable x = &IndexExpr {}
    x.expr.node.pos_field = pos
    x.x = typ
    if p.scanner.tok == RBRACK {
        p.syntax_error("expected type argument list")
        x.index = p.bad_expr()
    } else {
        (x.index, _) = p.type_list(true)
    }
    p.want(RBRACK)
    return x
}

// If context != "", type parameters are not permitted.
function (mutable p: &Parser).func_type(context: string) -> ([&Field], &FuncType) {
    if TRACE {
        defer p.trace("funcType")()
    }
    let mutable typ = &FuncType {}
    typ.expr.node.pos_field = p.pos()
    let mutable tparam_list: [&Field] = nil
    if p.got(LBRACK) {
        if context != "" {
            p.syntax_error_at(typ.expr.node.pos_field, context + " must have no type parameters")
        }
        if p.scanner.tok == RBRACK {
            p.syntax_error("empty type parameter list")
            p.scanner.next()
        } else {
            tparam_list = p.param_list(nil, nil, RBRACK, true, false)
        }
    }
    p.want(LPAREN)
    typ.param_list = p.param_list(nil, nil, RPAREN, false, true)
    typ.result_list = p.func_result()
    return (tparam_list, typ)
}

// "[" has already been consumed, and pos is its position.
// If len != nil it is the already consumed array length.
function (mutable p: &Parser).array_type(pos: Pos, mutable len: Expr) -> Expr {
    if TRACE {
        defer p.trace("arrayType")()
    }
    if len == nil and not p.got(DOT_DOT_DOT) {
        p.xnest += 1
        len = p.expr()
        p.xnest -= 1
    }
    if p.scanner.tok == COMMA {
        p.syntax_error("unexpected comma; expected ]")
        p.scanner.next()
    }
    p.want(RBRACK)
    let mutable t = &ArrayType {}
    t.expr.node.pos_field = pos
    t.len = len
    t.elem = p.type_()
    return t
}

// "[" and "]" have already been consumed, and pos is the position of "[".
function (mutable p: &Parser).slice_type(pos: Pos) -> Expr {
    let mutable t = &SliceType {}
    t.expr.node.pos_field = pos
    t.elem = p.type_()
    return t
}

function (mutable p: &Parser).chan_elem() -> Expr {
    if TRACE {
        defer p.trace("chanElem")()
    }
    let mutable typ = p.type_or_nil()
    if typ == nil {
        typ = p.bad_expr()
        p.syntax_error("missing channel element type")
    }
    return typ
}

// StructType = "struct" "{" { FieldDecl ";" } "}" .
function (mutable p: &Parser).struct_type() -> &StructType {
    if TRACE {
        defer p.trace("structType")()
    }
    let mutable typ = &StructType {}
    typ.expr.node.pos_field = p.pos()
    p.want(STRUCT)
    p.want(LBRACE)
    p.list("struct type", SEMI, RBRACE, function() -> boolean {
        p.field_decl(typ)
        return false
    })
    return typ
}

// InterfaceType = "interface" "{" { ( MethodDecl | EmbeddedElem ) ";" } "}" .
function (mutable p: &Parser).interface_type() -> &InterfaceType {
    if TRACE {
        defer p.trace("interfaceType")()
    }
    let mutable typ = &InterfaceType {}
    typ.expr.node.pos_field = p.pos()
    p.want(INTERFACE)
    p.want(LBRACE)
    p.list("interface type", SEMI, RBRACE, function() -> boolean {
        let mutable f: &Field = nil
        if p.scanner.tok == NAME {
            f = p.method_decl()
        }
        if f == nil or f.name == nil {
            f = p.embedded_elem(f)
        }
        typ.method_list = typ.method_list.appending(f)
        return false
    })
    return typ
}

// Result = Parameters | Type .
function (mutable p: &Parser).func_result() -> [&Field] {
    if TRACE {
        defer p.trace("funcResult")()
    }
    if p.got(LPAREN) {
        return p.param_list(nil, nil, RPAREN, false, false)
    }
    let pos = p.pos()
    {
        let typ = p.type_or_nil()
        if typ != nil {
            let mutable f = &Field {}
            f.node.pos_field = pos
            f.type = typ
            return [f]
        }
    }
    return nil
}

function (p: &Parser).add_field(mutable styp: &StructType, pos: Pos, name: &Name, typ: Expr, tag: &BasicLit) {
    if tag != nil {
        {
            let mutable i = styp.field_list.length() - styp.tag_list.length()
            while i > 0 {
                styp.tag_list = styp.tag_list.appending(nil)
                i -= 1
            }
        }
        styp.tag_list = styp.tag_list.appending(tag)
    }
    let mutable f = &Field {}
    f.node.pos_field = pos
    f.name = name
    f.type = typ
    styp.field_list = styp.field_list.appending(f)
    if DEBUG and tag != nil and styp.field_list.length() != styp.tag_list.length() {
        panic("inconsistent struct field list")
    }
}

// FieldDecl      = (IdentifierList Type | AnonymousField) [ Tag ] .
// AnonymousField = [ "*" ] TypeName .
// Tag            = string_lit .
function (mutable p: &Parser).field_decl(styp: &StructType) {
    if TRACE {
        defer p.trace("fieldDecl")()
    }
    let pos = p.pos()
    when p.scanner.tok is {
        NAME => {
            let name = p.name()
            if p.scanner.tok == DOT or p.scanner.tok == LITERAL or p.scanner.tok == SEMI or p.scanner.tok == RBRACE {
                let typ = p.qualified_name(name)
                let tag = p.oliteral()
                p.add_field(styp, pos, nil, typ, tag)
                break
            }
            let names = p.name_list(name)
            let mutable typ: Expr = nil
            if names.length() == 1 and p.scanner.tok == LBRACK {
                typ = p.array_or_t_args()
                {
                    let (mutable typ, ok) = try_as<&IndexExpr>(typ)
                    if ok {
                        typ.x = name
                        let tag = p.oliteral()
                        p.add_field(styp, pos, nil, typ, tag)
                        break
                    }
                }
            } else {
                typ = p.type_()
            }
            let tag = p.oliteral()
            for name in names {
                p.add_field(styp, name.expr.node.pos(), name, typ, tag)
            }
        }
        STAR => {
            p.scanner.next()
            let mutable typ: Expr = nil
            if p.scanner.tok == LPAREN {
                p.syntax_error("cannot parenthesize embedded type")
                p.scanner.next()
                typ = p.qualified_name(nil)
                p.got(RPAREN)
            } else {
                typ = p.qualified_name(nil)
            }
            let tag = p.oliteral()
            p.add_field(styp, pos, nil, new_indirect(pos, typ), tag)
        }
        LPAREN => {
            p.syntax_error("cannot parenthesize embedded type")
            p.scanner.next()
            let mutable typ: Expr = nil
            if p.scanner.tok == STAR {
                let pos = p.pos()
                p.scanner.next()
                typ = new_indirect(pos, p.qualified_name(nil))
            } else {
                typ = p.qualified_name(nil)
            }
            p.got(RPAREN)
            let tag = p.oliteral()
            p.add_field(styp, pos, nil, typ, tag)
        }
        _ => {
            p.syntax_error("expected field name or embedded type")
            p.advance(SEMI, RBRACE)
        }
    }
}

function (mutable p: &Parser).array_or_t_args() -> Expr {
    if TRACE {
        defer p.trace("arrayOrTArgs")()
    }
    let pos = p.pos()
    p.want(LBRACK)
    if p.got(RBRACK) {
        return p.slice_type(pos)
    }
    let (n, comma) = p.type_list(false)
    p.want(RBRACK)
    if not comma {
        {
            let elem = p.type_or_nil()
            if elem != nil {
                let mutable t = &ArrayType {}
                t.expr.node.pos_field = pos
                t.len = n
                t.elem = elem
                return t
            }
        }
    }
    let mutable t = &IndexExpr {}
    t.expr.node.pos_field = pos
    t.index = n
    return t
}

function (mutable p: &Parser).oliteral() -> &BasicLit {
    if p.scanner.tok == LITERAL {
        let mutable b = &BasicLit {}
        b.expr.node.pos_field = p.pos()
        b.value = p.scanner.lit
        b.kind = p.scanner.kind
        b.bad = p.scanner.bad
        p.scanner.next()
        return b
    }
    return nil
}

// MethodSpec        = MethodName Signature | InterfaceTypeName .
// MethodName        = identifier .
// InterfaceTypeName = TypeName .
function (mutable p: &Parser).method_decl() -> &Field {
    if TRACE {
        defer p.trace("methodDecl")()
    }
    let mutable f = &Field {}
    f.node.pos_field = p.pos()
    let name = p.name()
    const CONTEXT = "interface method"
    when p.scanner.tok is {
        LPAREN => {
            f.name = name
            (_, f.type) = p.func_type(CONTEXT)
        }
        LBRACK => {
            let pos = p.pos()
            p.scanner.next()
            if p.scanner.tok == RBRACK {
                let pos = p.pos()
                p.scanner.next()
                if p.scanner.tok == LPAREN {
                    p.error_at(pos, "empty type parameter list")
                    f.name = name
                    (_, f.type) = p.func_type(CONTEXT)
                } else {
                    p.error_at(pos, "empty type argument list")
                    f.type = name
                }
                break
            }
            let mutable list = p.param_list(nil, nil, RBRACK, false, false)
            if list.length() == 0 {
                if p.scanner.tok == LPAREN {
                    f.name = name
                    (_, f.type) = p.func_type(CONTEXT)
                } else {
                    f.type = name
                }
                break
            }
            if list[0].name != nil {
                f.name = name
                (_, f.type) = p.func_type(CONTEXT)
                p.error_at(pos, "interface method must have no type parameters")
                break
            }
            let mutable t = &IndexExpr {}
            t.expr.node.pos_field = pos
            t.x = name
            if list.length() == 1 {
                t.index = list[0].type
            } else {
                let mutable l = &ListExpr {}
                l.expr.node.pos_field = list[0].node.pos()
                l.elem_list = ([Expr])::with_length(list.length())
                for i in 0..<list.length() {
                    l.elem_list[i] = list[i].type
                }
                t.index = l
            }
            f.type = t
        }
        _ => {
            f.type = p.qualified_name(name)
        }
    }
    return f
}

// EmbeddedElem = MethodSpec | EmbeddedTerm { "|" EmbeddedTerm } .
function (mutable p: &Parser).embedded_elem(mutable f: &Field) -> &Field {
    if TRACE {
        defer p.trace("embeddedElem")()
    }
    if f == nil {
        f = &Field {}
        f.node.pos_field = p.pos()
        f.type = p.embedded_term()
    }
    while p.scanner.tok == OPERATOR and p.scanner.op == OR {
        let mutable t = &Operation {}
        t.expr.node.pos_field = p.pos()
        t.op = OR
        p.scanner.next()
        t.x = f.type
        t.y = p.embedded_term()
        f.type = t
    }
    return f
}

// EmbeddedTerm = [ "~" ] Type .
function (mutable p: &Parser).embedded_term() -> Expr {
    if TRACE {
        defer p.trace("embeddedTerm")()
    }
    if p.scanner.tok == OPERATOR and p.scanner.op == TILDE {
        let mutable t = &Operation {}
        t.expr.node.pos_field = p.pos()
        t.op = TILDE
        p.scanner.next()
        t.x = p.type_()
        return t
    }
    let mutable t = p.type_or_nil()
    if t == nil {
        t = p.bad_expr()
        p.syntax_error("expected ~ term or type")
        p.advance(OPERATOR, SEMI, RPAREN, RBRACK, RBRACE)
    }
    return t
}

// ParameterDecl = [ IdentifierList ] [ "..." ] Type .
function (mutable p: &Parser).param_decl_or_nil(mutable name: &Name, follow: Token_inner) -> &Field {
    if TRACE {
        defer p.trace("paramDeclOrNil")()
    }
    let type_sets_ok = follow == RBRACK
    let mutable pos = p.pos()
    if name != nil {
        pos = name.expr.node.pos_field
    } else if type_sets_ok and p.scanner.tok == OPERATOR and p.scanner.op == TILDE {
        return p.embedded_elem(nil)
    }
    let mutable f = &Field {}
    f.node.pos_field = pos
    if p.scanner.tok == NAME or name != nil {
        if name == nil {
            name = p.name()
        }
        if p.scanner.tok == LBRACK {
            f.type = p.array_or_t_args()
            {
                let (mutable typ, ok) = try_as<&IndexExpr>(f.type)
                if ok {
                    typ.x = name
                } else {
                    f.name = name
                }
            }
            if type_sets_ok and p.scanner.tok == OPERATOR and p.scanner.op == OR {
                f = p.embedded_elem(f)
            }
            return f
        }
        if p.scanner.tok == DOT {
            f.type = p.qualified_name(name)
            if type_sets_ok and p.scanner.tok == OPERATOR and p.scanner.op == OR {
                f = p.embedded_elem(f)
            }
            return f
        }
        if type_sets_ok and p.scanner.tok == OPERATOR and p.scanner.op == OR {
            f.type = name
            return p.embedded_elem(f)
        }
        f.name = name
    }
    if p.scanner.tok == DOT_DOT_DOT {
        let mutable t = &DotsType {}
        t.expr.node.pos_field = p.pos()
        p.scanner.next()
        t.elem = p.type_or_nil()
        if t.elem == nil {
            f.type = p.bad_expr()
            p.syntax_error("... is missing type")
        } else {
            f.type = t
        }
        return f
    }
    if type_sets_ok and p.scanner.tok == OPERATOR and p.scanner.op == TILDE {
        f.type = p.embedded_elem(nil).type
        return f
    }
    f.type = p.type_or_nil()
    if type_sets_ok and p.scanner.tok == OPERATOR and p.scanner.op == OR and f.type != nil {
        f = p.embedded_elem(f)
    }
    if f.name != nil or f.type != nil {
        return f
    }
    p.syntax_error("expected " + tokstring(follow))
    p.advance(COMMA, follow)
    return nil
}

// Parameters    = "(" [ ParameterList [ "," ] ] ")" .
// ParameterList = ParameterDecl { "," ParameterDecl } .
// "(" or "[" has already been consumed.
// If name != nil, it is the first name after "(" or "[".
// If typ != nil, name must be != nil, and (name, typ) is the first field in the list.
// In the result list, either all fields have a name, or no field has a name.
function (mutable p: &Parser).param_list(mutable name: &Name, mutable typ: Expr, close: Token_inner, require_names: boolean, dddok: boolean) -> [&Field] {
    let mutable list: [&Field] = nil
    if TRACE {
        defer p.trace("paramList")()
    }
    if name != nil and typ != nil and p.scanner.tok == close {
        p.scanner.next()
        let mutable par = &Field {}
        par.node.pos_field = name.expr.node.pos_field
        par.name = name
        par.type = typ
        return [par]
    }
    let mutable named: integer = 0
    let mutable typed: integer = 0
    let end = p.list("parameter list", COMMA, close, function() -> boolean {
        let mutable par: &Field = nil
        if typ != nil {
            if DEBUG and name == nil {
                panic("initial type provided without name")
            }
            par = &Field {}
            par.node.pos_field = name.expr.node.pos_field
            par.name = name
            par.type = typ
        } else {
            par = p.param_decl_or_nil(name, close)
        }
        name = nil
        typ = nil
        if par != nil {
            if DEBUG and par.name == nil and par.type == nil {
                panic("parameter without name or type")
            }
            if par.name != nil and par.type != nil {
                named += 1
            }
            if par.type != nil {
                typed += 1
            }
            list = list.appending(par)
        }
        return false
    })
    if list.length() == 0 {
        return list
    }
    if named == 0 and not require_names {
        for par in list {
            {
                let typ = par.name
                if typ != nil {
                    par.type = typ
                    par.name = nil
                }
            }
        }
    } else if named != list.length() {
        let mutable err_pos = Pos {}
        let mutable typ: Expr = nil
        {
            let mutable i = list.length() - 1
            while i >= 0 {
                let mutable par = list[i]
                if par.type != nil {
                    typ = par.type
                    if par.name == nil {
                        err_pos = start_pos(typ)
                        par.name = new_name(err_pos, "_")
                    }
                } else if typ != nil {
                    par.type = typ
                } else {
                    err_pos = par.name.expr.node.pos()
                    let mutable t = p.bad_expr()
                    t.expr.node.pos_field = err_pos
                    par.type = t
                }
                i -= 1
            }
        }
        if err_pos.is_known() {
            let mutable msg: string = ""
            if named == typed {
                err_pos = end
                if require_names {
                    msg = "missing type constraint"
                } else {
                    msg = "missing parameter type"
                }
            } else {
                if require_names {
                    msg = "missing type parameter name"
                    if list.length() == 1 {
                        msg += " or invalid array length"
                    }
                } else {
                    msg = "missing parameter name"
                }
            }
            p.syntax_error_at(err_pos, msg)
        }
    }
    let mutable first = true
    for (i, f) in list {
        {
            let (t, _) = try_as<&DotsType>(f.type)
            if t != nil and (not dddok or i + 1 < list.length()) {
                if first {
                    first = false
                    if dddok {
                        p.error_at(t.expr.node.pos_field, "can only use ... with final parameter")
                    } else {
                        p.error_at(t.expr.node.pos_field, "invalid use of ...")
                    }
                }
                f.type = t.elem
            }
        }
    }
    return list
}

function (mutable p: &Parser).bad_expr() -> &BadExpr {
    let mutable b = &BadExpr {}
    b.expr.node.pos_field = p.pos()
    return b
}

// SimpleStmt = EmptyStmt | ExpressionStmt | SendStmt | IncDecStmt | Assignment | ShortVarDecl .
function (mutable p: &Parser).simple_stmt(mutable lhs: Expr, keyword: Token_inner) -> SimpleStmt {
    if TRACE {
        defer p.trace("simpleStmt")()
    }
    if keyword == FOR and p.scanner.tok == RANGE {
        if DEBUG and lhs != nil {
            panic("invalid call of simpleStmt")
        }
        return p.new_range_clause(nil, false)
    }
    if lhs == nil {
        lhs = p.expr_list()
    }
    {
        let (_, ok) = try_as<&ListExpr>(lhs)
        if not ok and p.scanner.tok != ASSIGN and p.scanner.tok != DEFINE {
            let pos = p.pos()
            when p.scanner.tok is {
                ASSIGN_OP => {
                    let op = p.scanner.op
                    p.scanner.next()
                    return p.new_assign_stmt(pos, op, lhs, p.expr())
                }
                INC_OP => {
                    let op = p.scanner.op
                    p.scanner.next()
                    return p.new_assign_stmt(pos, op, lhs, nil)
                }
                ARROW => {
                    let mutable s = &SendStmt {}
                    s.simple_stmt.stmt.node.pos_field = pos
                    p.scanner.next()
                    s.chan = lhs
                    s.value = p.expr()
                    return s
                }
                _ => {
                    let mutable s = &ExprStmt {}
                    s.simple_stmt.stmt.node.pos_field = lhs.pos()
                    s.x = lhs
                    return s
                }
            }
        }
    }
    when p.scanner.tok is {
        ASSIGN | DEFINE => {
            let pos = p.pos()
            let mutable op: Operator = 0
            if p.scanner.tok == DEFINE {
                op = DEF
            }
            p.scanner.next()
            if keyword == FOR and p.scanner.tok == RANGE {
                return p.new_range_clause(lhs, op == DEF)
            }
            let rhs = p.expr_list()
            {
                let (mutable x, ok) = try_as<&TypeSwitchGuard>(rhs)
                if ok and keyword == SWITCH and op == DEF {
                    {
                        let (lhs, ok) = try_as<&Name>(lhs)
                        if ok {
                            x.lhs = lhs
                            let mutable s = &ExprStmt {}
                            s.simple_stmt.stmt.node.pos_field = x.expr.node.pos()
                            s.x = x
                            return s
                        }
                    }
                }
            }
            return p.new_assign_stmt(pos, op, lhs, rhs)
        }
        _ => {
            p.syntax_error("expected := or = or comma")
            p.advance(SEMI, RBRACE)
            {
                let (x, ok) = try_as<&ListExpr>(lhs)
                if ok {
                    lhs = x.elem_list[0]
                }
            }
            let mutable s = &ExprStmt {}
            s.simple_stmt.stmt.node.pos_field = lhs.pos()
            s.x = lhs
            return s
        }
    }
}

function (mutable p: &Parser).new_range_clause(lhs: Expr, def: boolean) -> &RangeClause {
    let mutable r = &RangeClause {}
    r.simple_stmt.stmt.node.pos_field = p.pos()
    p.scanner.next()
    r.lhs = lhs
    r.def = def
    r.x = p.expr()
    return r
}

function (p: &Parser).new_assign_stmt(pos: Pos, op: Operator, lhs: Expr, rhs: Expr) -> &AssignStmt {
    let mutable a = &AssignStmt {}
    a.simple_stmt.stmt.node.pos_field = pos
    a.op = op
    a.lhs = lhs
    a.rhs = rhs
    return a
}

function (mutable p: &Parser).labeled_stmt_or_nil(label: &Name) -> Stmt {
    if TRACE {
        defer p.trace("labeledStmt")()
    }
    let mutable s = &LabeledStmt {}
    s.stmt.node.pos_field = p.pos()
    s.label = label
    p.want(COLON)
    if p.scanner.tok == RBRACE {
        let mutable e = &EmptyStmt {}
        e.simple_stmt.stmt.node.pos_field = p.pos()
        s.stmt = e
        return s
    }
    s.stmt = p.stmt_or_nil()
    if s.stmt != nil {
        return s
    }
    p.syntax_error_at(s.stmt.node.pos_field, "missing statement after label")
    return nil
}

// context must be a non-empty string unless we know that p.tok == _Lbrace.
function (mutable p: &Parser).block_stmt(context: string) -> &BlockStmt {
    if TRACE {
        defer p.trace("blockStmt")()
    }
    let mutable s = &BlockStmt {}
    s.stmt.node.pos_field = p.pos()
    if not p.got(LBRACE) {
        p.syntax_error("expected { after " + context)
        p.advance(NAME, RBRACE)
        s.rbrace = p.pos()
        if p.got(RBRACE) {
            return s
        }
    }
    s.list = p.stmt_list()
    s.rbrace = p.pos()
    p.want(RBRACE)
    return s
}

function (mutable p: &Parser).decl_stmt(f: (&Group) -> Decl) -> &DeclStmt {
    if TRACE {
        defer p.trace("declStmt")()
    }
    let mutable s = &DeclStmt {}
    s.stmt.node.pos_field = p.pos()
    p.scanner.next()
    s.decl_list = p.append_group(nil, f)
    return s
}

function (mutable p: &Parser).for_stmt() -> Stmt {
    if TRACE {
        defer p.trace("forStmt")()
    }
    let mutable s = &ForStmt {}
    s.stmt.node.pos_field = p.pos()
    (s.init, s.cond, s.post) = p.header(FOR)
    s.body = p.block_stmt("for clause")
    return s
}

function (mutable p: &Parser).header(keyword: Token_inner) -> (SimpleStmt, Expr, SimpleStmt) {
    let mutable init: SimpleStmt = nil
    let mutable cond: Expr = nil
    let mutable post: SimpleStmt = nil
    p.want(keyword)
    if p.scanner.tok == LBRACE {
        if keyword == IF {
            p.syntax_error("missing condition in if statement")
            cond = p.bad_expr()
        }
        return (init, cond, post)
    }
    let outer = p.xnest
    p.xnest = -1
    if p.scanner.tok != SEMI {
        if p.got(VAR) {
            p.syntax_error(fmt::sprintf("var declaration not allowed in %s initializer", keyword.string()))
        }
        init = p.simple_stmt(nil, keyword)
        {
            let (_, ok) = try_as<&RangeClause>(init)
            if ok {
                p.xnest = outer
                return (init, cond, post)
            }
        }
    }
    let mutable cond_stmt: SimpleStmt = nil
    let mutable semi = struct { pos: Pos, lit: string } {}
    if p.scanner.tok != LBRACE {
        if p.scanner.tok == SEMI {
            semi.pos = p.pos()
            semi.lit = p.scanner.lit
            p.scanner.next()
        } else {
            p.want(LBRACE)
            if p.scanner.tok != LBRACE {
                p.advance(LBRACE, RBRACE)
            }
        }
        if keyword == FOR {
            if p.scanner.tok != SEMI {
                if p.scanner.tok == LBRACE {
                    p.syntax_error("expected for loop condition")
                    jump 'done
                }
                cond_stmt = p.simple_stmt(nil, 0)
            }
            p.want(SEMI)
            if p.scanner.tok != LBRACE {
                post = p.simple_stmt(nil, 0)
                {
                    let (mutable a, _) = try_as<&AssignStmt>(post)
                    if a != nil and a.op == DEF {
                        p.syntax_error_at(a.simple_stmt.stmt.node.pos(), "cannot declare in post statement of for loop")
                    }
                }
            }
        } else if p.scanner.tok != LBRACE {
            cond_stmt = p.simple_stmt(nil, keyword)
        }
    } else {
        cond_stmt = init
        init = nil
    }
    label 'done:
    {
        let s = cond_stmt
        when s is {
            nil => {
                if keyword == IF and semi.pos.is_known() {
                    if semi.lit != "semicolon" {
                        p.syntax_error_at(semi.pos, fmt::sprintf("unexpected %s, expected { after if clause", semi.lit))
                    } else {
                        p.syntax_error_at(semi.pos, "missing condition in if statement")
                    }
                    let mutable b = &BadExpr {}
                    b.expr.node.pos_field = semi.pos
                    cond = b
                }
            }
            &ExprStmt as s => {
                cond = s.x
            }
            _ => {
                let mutable str: string = ""
                {
                    let (as, ok) = try_as<&AssignStmt>(s)
                    if ok and as.op == 0 {
                        str = "assignment " + emphasize(as.lhs) + " = " + emphasize(as.rhs)
                    } else {
                        str = string_val(s)
                    }
                }
                p.syntax_error_at(s.pos(), fmt::sprintf("cannot use %s as value", str))
            }
        }
    }
    p.xnest = outer
    return (init, cond, post)
}

// emphasize returns a string representation of x, with (top-level)
// binary expressions emphasized by enclosing them in parentheses.
function emphasize(x: Expr) -> string {
    let s = string_val(x)
    {
        let (op, _) = try_as<&Operation>(x)
        if op != nil and op.y != nil {
            return "(" + s + ")"
        }
    }
    return s
}

function (mutable p: &Parser).if_stmt() -> &IfStmt {
    if TRACE {
        defer p.trace("ifStmt")()
    }
    let mutable s = &IfStmt {}
    s.stmt.node.pos_field = p.pos()
    (s.init, s.cond, _) = p.header(IF)
    s.then = p.block_stmt("if clause")
    if p.got(ELSE) {
        when p.scanner.tok is {
            IF => {
                s.else = p.if_stmt()
            }
            LBRACE => {
                s.else = p.block_stmt("")
            }
            _ => {
                p.syntax_error("else must be followed by if or statement block")
                p.advance(NAME, RBRACE)
            }
        }
    }
    return s
}

function (mutable p: &Parser).switch_stmt() -> &SwitchStmt {
    if TRACE {
        defer p.trace("switchStmt")()
    }
    let mutable s = &SwitchStmt {}
    s.stmt.node.pos_field = p.pos()
    (s.init, s.tag, _) = p.header(SWITCH)
    if not p.got(LBRACE) {
        p.syntax_error("missing { after switch clause")
        p.advance(CASE, DEFAULT, RBRACE)
    }
    while p.scanner.tok != EOF and p.scanner.tok != RBRACE {
        s.body = s.body.appending(p.case_clause())
    }
    s.rbrace = p.pos()
    p.want(RBRACE)
    return s
}

function (mutable p: &Parser).select_stmt() -> &SelectStmt {
    if TRACE {
        defer p.trace("selectStmt")()
    }
    let mutable s = &SelectStmt {}
    s.stmt.node.pos_field = p.pos()
    p.want(SELECT)
    if not p.got(LBRACE) {
        p.syntax_error("missing { after select clause")
        p.advance(CASE, DEFAULT, RBRACE)
    }
    while p.scanner.tok != EOF and p.scanner.tok != RBRACE {
        s.body = s.body.appending(p.comm_clause())
    }
    s.rbrace = p.pos()
    p.want(RBRACE)
    return s
}

function (mutable p: &Parser).case_clause() -> &CaseClause {
    if TRACE {
        defer p.trace("caseClause")()
    }
    let mutable c = &CaseClause {}
    c.node.pos_field = p.pos()
    when p.scanner.tok is {
        CASE => {
            p.scanner.next()
            c.cases = p.expr_list()
        }
        DEFAULT => {
            p.scanner.next()
        }
        _ => {
            p.syntax_error("expected case or default or }")
            p.advance(COLON, CASE, DEFAULT, RBRACE)
        }
    }
    c.colon = p.pos()
    p.want(COLON)
    c.body = p.stmt_list()
    return c
}

function (mutable p: &Parser).comm_clause() -> &CommClause {
    if TRACE {
        defer p.trace("commClause")()
    }
    let mutable c = &CommClause {}
    c.node.pos_field = p.pos()
    when p.scanner.tok is {
        CASE => {
            p.scanner.next()
            c.comm = p.simple_stmt(nil, 0)
        }
        DEFAULT => {
            p.scanner.next()
        }
        _ => {
            p.syntax_error("expected case or default or }")
            p.advance(COLON, CASE, DEFAULT, RBRACE)
        }
    }
    c.colon = p.pos()
    p.want(COLON)
    c.body = p.stmt_list()
    return c
}

// Parser.stmt_or_nil parses a statement if one is present, or else returns nil.
// Statement =
// Declaration | LabeledStmt | SimpleStmt |
// GoStmt | ReturnStmt | BreakStmt | ContinueStmt | GotoStmt |
// FallthroughStmt | Block | IfStmt | SwitchStmt | SelectStmt | ForStmt |
// DeferStmt .
function (mutable p: &Parser).stmt_or_nil() -> Stmt {
    if TRACE {
        defer p.trace("stmt " + p.scanner.tok.string())()
    }
    if p.scanner.tok == NAME {
        p.clear_pragma()
        let lhs = p.expr_list()
        {
            let (label, ok) = try_as<&Name>(lhs)
            if ok and p.scanner.tok == COLON {
                return p.labeled_stmt_or_nil(label)
            }
        }
        return p.simple_stmt(lhs, 0)
    }
    when p.scanner.tok is {
        VAR => {
            return p.decl_stmt(p.var_decl)
        }
        CONST => {
            return p.decl_stmt(p.const_decl)
        }
        TYPE => {
            return p.decl_stmt(p.type_decl)
        }
    }
    p.clear_pragma()
    when p.scanner.tok is {
        LBRACE => {
            return p.block_stmt("")
        }
        OPERATOR | STAR => {
            when p.scanner.op is {
                ADD | SUB | MUL | AND | XOR | NOT => {
                    return p.simple_stmt(nil, 0)
                }
            }
        }
        LITERAL | FUNC | LPAREN | LBRACK | STRUCT | MAP | CHAN | INTERFACE | ARROW => {
            return p.simple_stmt(nil, 0)
        }
        FOR => {
            return p.for_stmt()
        }
        SWITCH => {
            return p.switch_stmt()
        }
        SELECT => {
            return p.select_stmt()
        }
        IF => {
            return p.if_stmt()
        }
        FALLTHROUGH_inner => {
            let mutable s = &BranchStmt {}
            s.stmt.node.pos_field = p.pos()
            p.scanner.next()
            s.tok = FALLTHROUGH_inner
            return s
        }
        BREAK_inner | CONTINUE_inner => {
            let mutable s = &BranchStmt {}
            s.stmt.node.pos_field = p.pos()
            s.tok = p.scanner.tok
            p.scanner.next()
            if p.scanner.tok == NAME {
                s.label = p.name()
            }
            return s
        }
        GO_inner | DEFER_inner => {
            return p.call_stmt()
        }
        GOTO_inner => {
            let mutable s = &BranchStmt {}
            s.stmt.node.pos_field = p.pos()
            s.tok = GOTO_inner
            p.scanner.next()
            s.label = p.name()
            return s
        }
        RETURN => {
            let mutable s = &ReturnStmt {}
            s.stmt.node.pos_field = p.pos()
            p.scanner.next()
            if p.scanner.tok != SEMI and p.scanner.tok != RBRACE {
                s.results = p.expr_list()
            }
            return s
        }
        SEMI => {
            let mutable s = &EmptyStmt {}
            s.simple_stmt.stmt.node.pos_field = p.pos()
            return s
        }
    }
    return nil
}

// StatementList = { Statement ";" } .
function (mutable p: &Parser).stmt_list() -> [Stmt] {
    let mutable l: [Stmt] = nil
    if TRACE {
        defer p.trace("stmtList")()
    }
    while p.scanner.tok != EOF and p.scanner.tok != RBRACE and p.scanner.tok != CASE and p.scanner.tok != DEFAULT {
        let s = p.stmt_or_nil()
        p.clear_pragma()
        if s == nil {
            break
        }
        l = l.appending(s)
        if not p.got(SEMI) and p.scanner.tok != RBRACE {
            p.syntax_error("at end of statement")
            p.advance(SEMI, RBRACE, CASE, DEFAULT)
            p.got(SEMI)
        }
    }
    return l
}

// Parser.arg_list parses a possibly empty, comma-separated list of arguments,
// optionally followed by a comma (if not empty), and closed by ")".
// The last argument may be followed by "...".
// argList = [ arg { "," arg } [ "..." ] [ "," ] ] ")" .
function (mutable p: &Parser).arg_list() -> ([Expr], boolean) {
    let mutable list: [Expr] = nil
    let mutable has_dots: boolean = false
    if TRACE {
        defer p.trace("argList")()
    }
    p.xnest += 1
    p.list("argument list", COMMA, RPAREN, function() -> boolean {
        list = list.appending(p.expr())
        has_dots = p.got(DOT_DOT_DOT)
        return has_dots
    })
    p.xnest -= 1
    return (list, has_dots)
}

function (mutable p: &Parser).name() -> &Name {
    if p.scanner.tok == NAME {
        let n = new_name(p.pos(), p.scanner.lit)
        p.scanner.next()
        return n
    }
    let n = new_name(p.pos(), "_")
    p.syntax_error("expected name")
    p.advance()
    return n
}

// IdentifierList = identifier { "," identifier } .
// The first name must be provided.
function (mutable p: &Parser).name_list(first: &Name) -> [&Name] {
    if TRACE {
        defer p.trace("nameList")()
    }
    if DEBUG and first == nil {
        panic("first name not provided")
    }
    let mutable l: [&Name] = [first]
    while p.got(COMMA) {
        l = l.appending(p.name())
    }
    return l
}

// The first name may be provided, or nil.
function (mutable p: &Parser).qualified_name(name: &Name) -> Expr {
    if TRACE {
        defer p.trace("qualifiedName")()
    }
    let mutable x: Expr = nil
    when {
        name != nil => {
            x = name
        }
        p.scanner.tok == NAME => {
            x = p.name()
        }
        _ => {
            x = new_name(p.pos(), "_")
            p.syntax_error("expected name")
            p.advance(DOT, SEMI, RBRACE)
        }
    }
    if p.scanner.tok == DOT {
        let mutable s = &SelectorExpr {}
        s.expr.node.pos_field = p.pos()
        p.scanner.next()
        s.x = x
        s.sel = p.name()
        x = s
    }
    if p.scanner.tok == LBRACK {
        x = p.type_instance(x)
    }
    return x
}

// ExpressionList = Expression { "," Expression } .
function (mutable p: &Parser).expr_list() -> Expr {
    if TRACE {
        defer p.trace("exprList")()
    }
    let mutable x = p.expr()
    if p.got(COMMA) {
        let mutable list: [Expr] = [x, p.expr()]
        while p.got(COMMA) {
            list = list.appending(p.expr())
        }
        let mutable t = &ListExpr {}
        t.expr.node.pos_field = x.pos()
        t.elem_list = list
        x = t
    }
    return x
}

// Parser.type_list parses a non-empty, comma-separated list of types,
// optionally followed by a comma. If strict is set to false,
// the first element may also be a (non-type) expression.
// If there is more than one argument, the result is a *ListExpr.
// The comma result indicates whether there was a (separating or
// trailing) comma.
// typeList = arg { "," arg } [ "," ] .
function (mutable p: &Parser).type_list(strict: boolean) -> (Expr, boolean) {
    let mutable x: Expr = nil
    let mutable comma: boolean = false
    if TRACE {
        defer p.trace("typeList")()
    }
    p.xnest += 1
    if strict {
        x = p.type_()
    } else {
        x = p.expr()
    }
    if p.got(COMMA) {
        comma = true
        {
            let mutable t = p.type_or_nil()
            if t != nil {
                let mutable list: [Expr] = [x, t]
                while p.got(COMMA) {
                    {
                        t = p.type_or_nil()
                        if t == nil {
                            break
                        }
                    }
                    list = list.appending(t)
                }
                let mutable l = &ListExpr {}
                l.expr.node.pos_field = x.pos()
                l.elem_list = list
                x = l
            }
        }
    }
    p.xnest -= 1
    return (x, comma)
}

// unparen returns e with any enclosing parentheses stripped.
export function unparen(mutable x: Expr) -> Expr {
    loop {
        let (p, ok) = try_as<&ParenExpr>(x)
        if not ok {
            break
        }
        x = p.x
    }
    return x
}

// unpack_list_expr unpacks a *ListExpr into a []Expr.
export function unpack_list_expr(x: Expr) -> [Expr] {
    {
        let x = x
        when x is {
            nil => {
                return nil
            }
            &ListExpr as x => {
                return x.elem_list
            }
            _ => {
                return [x]
            }
        }
    }
}

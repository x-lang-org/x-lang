// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements printing of syntax trees in source format.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/printer.go
module syntax

import fmt
import io
import strings

// Form controls print formatting.
export type Form = uint

export const LINE_FORM: Form = 1

export const SHORT_FORM: Form = 2

// fprint prints node x to w in the specified form.
// It returns the number of bytes written, and whether there was an error.
export function fprint(w: io::Writer, x: Node, form: Form) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable p = Printer { output: w, form: form, linebreaks: form == 0 }
    defer function() {
        n = p.written
        {
            let e = recover()
            if e != nil {
                err = (assert_as<WriteError>(e)).err
            }
        }
    }()
    p.print(x)
    p.flush(EOF)
    return (n, err)
}

// string_val is a convenience function that prints n in ShortForm
// and returns the printed string.
export function string_val(n: Node) -> string {
    let mutable buf = strings::Builder {}
    let (_, err) = fprint(&buf, n, SHORT_FORM)
    if err != nil {
        fmt::fprintf(&buf, "<<< ERROR: %s", err)
    }
    return buf.string()
}

type CtrlSymbol = integer

const NONE: CtrlSymbol = 0

const SEMI_inner: CtrlSymbol = 1

const BLANK: CtrlSymbol = 2

const NEWLINE: CtrlSymbol = 3

const INDENT: CtrlSymbol = 4

const OUTDENT: CtrlSymbol = 5

struct Whitespace {
    last: Token_inner,
    kind: CtrlSymbol,
}

struct Printer {
    output: io::Writer,
    written: integer,
    form: Form,
    linebreaks: boolean,
    indent: integer,
    nlcount: integer,
    pending: [Whitespace],
    last_tok: Token_inner,
}

// Printer.write is a thin wrapper around p.output.Write
// that takes care of accounting and error handling.
function (mutable p: &Printer).write(data: [byte]) {
    let (n, err) = p.output.write(data)
    p.written += n
    if err != nil {
        panic(WriteError { err: err })
    }
}

let tab_bytes = "\t\t\t\t\t\t\t\t" as [byte]

let newline_byte = "\n" as [byte]

let blank_byte = " " as [byte]

function (mutable p: &Printer).write_bytes(data: [byte]) {
    if data.length() == 0 {
        panic("expected non-empty []byte")
    }
    if p.nlcount > 0 and p.indent > 0 {
        let mutable n = p.indent
        while n > tab_bytes.length() {
            p.write(tab_bytes)
            n -= tab_bytes.length()
        }
        p.write(tab_bytes[..<n])
    }
    p.write(data)
    p.nlcount = 0
}

function (mutable p: &Printer).write_string(s: string) {
    p.write_bytes(s as [byte])
}

// If impliesSemi returns true for a non-blank line's final token tok,
// a semicolon is automatically inserted. Vice versa, a semicolon may
// be omitted in those cases.
function implies_semi(tok: Token_inner) -> boolean {
    when tok is {
        NAME | BREAK_inner | CONTINUE_inner | FALLTHROUGH_inner | RETURN | RPAREN | RBRACK | RBRACE => {
            return true
        }
    }
    return false
}

function (mutable p: &Printer).add_whitespace(kind: CtrlSymbol, text: string) {
    p.pending = p.pending.appending(Whitespace { last: p.last_tok, kind: kind })
    when kind is {
        SEMI_inner => {
            p.last_tok = SEMI
        }
        NEWLINE => {
            p.last_tok = 0
        }
    }
}

function (mutable p: &Printer).flush(next: Token_inner) {
    let mutable saw_newline = next == EOF
    let mutable saw_paren = next == RPAREN or next == RBRACE
    {
        let mutable i = p.pending.length() - 1
        while i >= 0 {
            when p.pending[i].kind is {
                SEMI_inner => {
                    let mutable k = SEMI_inner
                    if saw_paren {
                        saw_paren = false
                        k = NONE
                    } else if saw_newline and implies_semi(p.pending[i].last) {
                        saw_newline = false
                        k = NONE
                    }
                    p.pending[i].kind = k
                }
                NEWLINE => {
                    saw_newline = true
                }
                BLANK | INDENT | OUTDENT => {
                }
                _ => {
                    panic("unreachable")
                }
            }
            i -= 1
        }
    }
    let mutable prev = NONE
    for i in 0..<p.pending.length() {
        when p.pending[i].kind is {
            NONE => {
            }
            SEMI_inner => {
                p.write_string(";")
                p.nlcount = 0
                prev = SEMI_inner
            }
            BLANK => {
                if prev != BLANK {
                    p.write_bytes(blank_byte)
                    p.nlcount = 0
                    prev = BLANK
                }
            }
            NEWLINE => {
                const MAX_EMPTY_LINES = 1
                if p.nlcount <= MAX_EMPTY_LINES {
                    p.write(newline_byte)
                    p.nlcount += 1
                    prev = NEWLINE
                }
            }
            INDENT => {
                p.indent += 1
            }
            OUTDENT => {
                p.indent -= 1
                if p.indent < 0 {
                    panic("negative indentation")
                }
            }
            _ => {
                panic("unreachable")
            }
        }
    }
    p.pending = p.pending[..<0]
}

function may_combine(prev: Token_inner, next: byte) -> boolean {
    let b: boolean = false
    return b
}

function (mutable p: &Printer).print(args: [any]...) {
    {
        let mutable i = 0
        while i < args.length() {
            {
                let x = args[i]
                when x is {
                    nil => {
                    }
                    Node as x => {
                        p.print_node(x)
                    }
                    Token_inner as x => {
                        let mutable s: string = ""
                        if x == NAME {
                            i += 1
                            if i >= args.length() {
                                panic("missing string argument after _Name")
                            }
                            s = assert_as<string>(args[i])
                        } else {
                            s = x.string()
                        }
                        if may_combine(p.last_tok, s[0]) {
                            panic("adjacent tokens combine without whitespace")
                        }
                        if x == SEMI {
                            p.add_whitespace(SEMI_inner, "")
                        } else {
                            p.flush(x)
                            p.write_string(s)
                            p.nlcount = 0
                            p.last_tok = x
                        }
                    }
                    Operator as x => {
                        if x != 0 {
                            p.flush(OPERATOR)
                            p.write_string(x.string())
                        }
                    }
                    CtrlSymbol as x => {
                        when x is {
                            NONE | SEMI_inner => {
                                panic("unreachable")
                            }
                            NEWLINE => {
                                if not p.linebreaks {
                                    x = BLANK
                                }
                            }
                        }
                        p.add_whitespace(x, "")
                    }
                    _ => {
                        panic(fmt::sprintf("unexpected argument %v (%T)", x, x))
                    }
                }
            }
            i += 1
        }
    }
}

function (mutable p: &Printer).print_node(n: Node) {
    p.print_raw_node(n)
}

function (mutable p: &Printer).print_raw_node(n: Node) {
    {
        let n = n
        when n is {
            nil => {
            }
            &BadExpr => {
                p.print(NAME, "<bad expr>")
            }
            &Name as n => {
                p.print(NAME, n.value)
            }
            &BasicLit as n => {
                p.print(NAME, n.value)
            }
            &FuncLit as n => {
                p.print(n.type, BLANK)
                if n.body != nil {
                    if p.form == SHORT_FORM {
                        p.print(LBRACE)
                        if n.body.list.length() > 0 {
                            p.print(NAME, "…")
                        }
                        p.print(RBRACE)
                    } else {
                        p.print(n.body)
                    }
                }
            }
            &CompositeLit as n => {
                if n.type != nil {
                    p.print(n.type)
                }
                p.print(LBRACE)
                if p.form == SHORT_FORM {
                    if n.elem_list.length() > 0 {
                        p.print(NAME, "…")
                    }
                } else {
                    if n.n_keys > 0 and n.n_keys == n.elem_list.length() {
                        p.print_expr_lines(n.elem_list)
                    } else {
                        p.print_expr_list(n.elem_list)
                    }
                }
                p.print(RBRACE)
            }
            &ParenExpr as n => {
                p.print(LPAREN, n.x, RPAREN)
            }
            &SelectorExpr as n => {
                p.print(n.x, DOT, n.sel)
            }
            &IndexExpr as n => {
                p.print(n.x, LBRACK, n.index, RBRACK)
            }
            &SliceExpr as n => {
                p.print(n.x, LBRACK)
                {
                    let i = n.index[0]
                    if i != nil {
                        p.print_node(i)
                    }
                }
                p.print(COLON)
                {
                    let j = n.index[1]
                    if j != nil {
                        p.print_node(j)
                    }
                }
                {
                    let k = n.index[2]
                    if k != nil {
                        p.print(COLON, k)
                    }
                }
                p.print(RBRACK)
            }
            &AssertExpr as n => {
                p.print(n.x, DOT, LPAREN, n.type, RPAREN)
            }
            &TypeSwitchGuard as n => {
                if n.lhs != nil {
                    p.print(n.lhs, BLANK, DEFINE, BLANK)
                }
                p.print(n.x, DOT, LPAREN, TYPE, RPAREN)
            }
            &CallExpr as n => {
                p.print(n.fun, LPAREN)
                p.print_expr_list(n.arg_list)
                if n.has_dots {
                    p.print(DOT_DOT_DOT)
                }
                p.print(RPAREN)
            }
            &Operation as n => {
                if n.y == nil {
                    p.print(n.op)
                    p.print(n.x)
                } else {
                    p.print(n.x, BLANK, n.op, BLANK, n.y)
                }
            }
            &KeyValueExpr as n => {
                p.print(n.key, COLON, BLANK, n.value)
            }
            &ListExpr as n => {
                p.print_expr_list(n.elem_list)
            }
            &ArrayType as n => {
                let mutable len: any = DOT_DOT_DOT
                if n.len != nil {
                    len = n.len
                }
                p.print(LBRACK, len, RBRACK, n.elem)
            }
            &SliceType as n => {
                p.print(LBRACK, RBRACK, n.elem)
            }
            &DotsType as n => {
                p.print(DOT_DOT_DOT, n.elem)
            }
            &StructType as n => {
                p.print(STRUCT)
                if n.field_list.length() > 0 and p.linebreaks {
                    p.print(BLANK)
                }
                p.print(LBRACE)
                if n.field_list.length() > 0 {
                    if p.linebreaks {
                        p.print(NEWLINE, INDENT)
                        p.print_field_list(n.field_list, n.tag_list, SEMI)
                        p.print(OUTDENT, NEWLINE)
                    } else {
                        p.print_field_list(n.field_list, n.tag_list, SEMI)
                    }
                }
                p.print(RBRACE)
            }
            &FuncType as n => {
                p.print(FUNC)
                p.print_signature(n)
            }
            &InterfaceType as n => {
                p.print(INTERFACE)
                if p.linebreaks and n.method_list.length() > 1 {
                    p.print(BLANK)
                    p.print(LBRACE)
                    p.print(NEWLINE, INDENT)
                    p.print_method_list(n.method_list)
                    p.print(OUTDENT, NEWLINE)
                } else {
                    p.print(LBRACE)
                    p.print_method_list(n.method_list)
                }
                p.print(RBRACE)
            }
            &MapType as n => {
                p.print(MAP, LBRACK, n.key, RBRACK, n.value)
            }
            &ChanType as n => {
                if n.dir == RECV_ONLY {
                    p.print(ARROW)
                }
                p.print(CHAN)
                if n.dir == SEND_ONLY {
                    p.print(ARROW)
                }
                p.print(BLANK)
                {
                    let (e, _) = try_as<&ChanType>(n.elem)
                    if n.dir == 0 and e != nil and e.dir == RECV_ONLY {
                        p.print(LPAREN)
                        p.print(n.elem)
                        p.print(RPAREN)
                    } else {
                        p.print(n.elem)
                    }
                }
            }
            &DeclStmt as n => {
                p.print_decl(n.decl_list)
            }
            &EmptyStmt => {
            }
            &LabeledStmt as n => {
                p.print(OUTDENT, n.label, COLON, INDENT, NEWLINE, n.stmt)
            }
            &ExprStmt as n => {
                p.print(n.x)
            }
            &SendStmt as n => {
                p.print(n.chan, BLANK, ARROW, BLANK, n.value)
            }
            &AssignStmt as n => {
                p.print(n.lhs)
                if n.rhs == nil {
                    p.print(n.op, n.op)
                } else {
                    p.print(BLANK, n.op, ASSIGN, BLANK)
                    p.print(n.rhs)
                }
            }
            &CallStmt as n => {
                p.print(n.tok, BLANK, n.call)
            }
            &ReturnStmt as n => {
                p.print(RETURN)
                if n.results != nil {
                    p.print(BLANK, n.results)
                }
            }
            &BranchStmt as n => {
                p.print(n.tok)
                if n.label != nil {
                    p.print(BLANK, n.label)
                }
            }
            &BlockStmt as n => {
                p.print(LBRACE)
                if n.list.length() > 0 {
                    p.print(NEWLINE, INDENT)
                    p.print_stmt_list(n.list, true)
                    p.print(OUTDENT, NEWLINE)
                }
                p.print(RBRACE)
            }
            &IfStmt as n => {
                p.print(IF, BLANK)
                if n.init != nil {
                    p.print(n.init, SEMI, BLANK)
                }
                p.print(n.cond, BLANK, n.then)
                if n.else != nil {
                    p.print(BLANK, ELSE, BLANK, n.else)
                }
            }
            &SwitchStmt as n => {
                p.print(SWITCH, BLANK)
                if n.init != nil {
                    p.print(n.init, SEMI, BLANK)
                }
                if n.tag != nil {
                    p.print(n.tag, BLANK)
                }
                p.print_switch_body(n.body)
            }
            &SelectStmt as n => {
                p.print(SELECT, BLANK)
                p.print_select_body(n.body)
            }
            &RangeClause as n => {
                if n.lhs != nil {
                    let mutable tok = ASSIGN
                    if n.def {
                        tok = DEFINE
                    }
                    p.print(n.lhs, BLANK, tok, BLANK)
                }
                p.print(RANGE, BLANK, n.x)
            }
            &ForStmt as n => {
                p.print(FOR, BLANK)
                if n.init == nil and n.post == nil {
                    if n.cond != nil {
                        p.print(n.cond, BLANK)
                    }
                } else {
                    if n.init != nil {
                        p.print(n.init)
                        {
                            let (_, ok) = try_as<&RangeClause>(n.init)
                            if ok {
                                p.print(BLANK, n.body)
                                break
                            }
                        }
                    }
                    p.print(SEMI, BLANK)
                    if n.cond != nil {
                        p.print(n.cond)
                    }
                    p.print(SEMI, BLANK)
                    if n.post != nil {
                        p.print(n.post, BLANK)
                    }
                }
                p.print(n.body)
            }
            &ImportDecl as n => {
                if n.group == nil {
                    p.print(IMPORT, BLANK)
                }
                if n.local_pkg_name != nil {
                    p.print(n.local_pkg_name, BLANK)
                }
                p.print(n.path)
            }
            &ConstDecl as n => {
                if n.group == nil {
                    p.print(CONST, BLANK)
                }
                p.print_name_list(n.name_list)
                if n.type != nil {
                    p.print(BLANK, n.type)
                }
                if n.values != nil {
                    p.print(BLANK, ASSIGN, BLANK, n.values)
                }
            }
            &TypeDecl as n => {
                if n.group == nil {
                    p.print(TYPE, BLANK)
                }
                p.print(n.name)
                if n.t_param_list != nil {
                    p.print_parameter_list(n.t_param_list, TYPE)
                }
                p.print(BLANK)
                if n.alias {
                    p.print(ASSIGN, BLANK)
                }
                p.print(n.type)
            }
            &VarDecl as n => {
                if n.group == nil {
                    p.print(VAR, BLANK)
                }
                p.print_name_list(n.name_list)
                if n.type != nil {
                    p.print(BLANK, n.type)
                }
                if n.values != nil {
                    p.print(BLANK, ASSIGN, BLANK, n.values)
                }
            }
            &FuncDecl as n => {
                p.print(FUNC, BLANK)
                {
                    let r = n.recv
                    if r != nil {
                        p.print(LPAREN)
                        if r.name != nil {
                            p.print(r.name, BLANK)
                        }
                        p.print_node(r.type)
                        p.print(RPAREN, BLANK)
                    }
                }
                p.print(n.name)
                if n.t_param_list != nil {
                    p.print_parameter_list(n.t_param_list, FUNC)
                }
                p.print_signature(n.type)
                if n.body != nil {
                    p.print(BLANK, n.body)
                }
            }
            &PrintGroup as n => {
                p.print(n.tok, BLANK, LPAREN)
                if n.decls.length() > 0 {
                    p.print(NEWLINE, INDENT)
                    for d in n.decls {
                        p.print_node(d)
                        p.print(SEMI, NEWLINE)
                    }
                    p.print(OUTDENT)
                }
                p.print(RPAREN)
            }
            &File as n => {
                p.print(PACKAGE, BLANK, n.pkg_name)
                if n.decl_list.length() > 0 {
                    p.print(SEMI, NEWLINE, NEWLINE)
                    p.print_decl_list(n.decl_list)
                }
            }
            _ => {
                panic(fmt::sprintf("syntax.Iterate: unexpected node type %T", n))
            }
        }
    }
}

function (mutable p: &Printer).print_fields(fields: [&Field], tags: [&BasicLit], i: integer, j: integer) {
    if i + 1 == j and fields[i].name == nil {
        p.print_node(fields[i].type)
    } else {
        for (k, f) in fields[i..<j] {
            if k > 0 {
                p.print(COMMA, BLANK)
            }
            p.print_node(f.name)
        }
        p.print(BLANK)
        p.print_node(fields[i].type)
    }
    if i < tags.length() and tags[i] != nil {
        p.print(BLANK)
        p.print_node(tags[i])
    }
}

function (mutable p: &Printer).print_field_list(fields: [&Field], tags: [&BasicLit], sep: Token_inner) {
    let mutable i0 = 0
    let mutable typ: Expr = nil
    for (i, f) in fields {
        if f.name == nil or f.type != typ {
            if i0 < i {
                p.print_fields(fields, tags, i0, i)
                p.print(sep, NEWLINE)
                i0 = i
            }
            typ = f.type
        }
    }
    p.print_fields(fields, tags, i0, fields.length())
}

function (mutable p: &Printer).print_method_list(methods: [&Field]) {
    for (i, m) in methods {
        if i > 0 {
            p.print(SEMI, NEWLINE)
        }
        if m.name != nil {
            p.print_node(m.name)
            p.print_signature(assert_as<&FuncType>(m.type))
        } else {
            p.print_node(m.type)
        }
    }
}

function (mutable p: &Printer).print_name_list(list: [&Name]) {
    for (i, x) in list {
        if i > 0 {
            p.print(COMMA, BLANK)
        }
        p.print_node(x)
    }
}

function (mutable p: &Printer).print_expr_list(list: [Expr]) {
    for (i, x) in list {
        if i > 0 {
            p.print(COMMA, BLANK)
        }
        p.print_node(x)
    }
}

function (mutable p: &Printer).print_expr_lines(list: [Expr]) {
    if list.length() > 0 {
        p.print(NEWLINE, INDENT)
        for x in list {
            p.print(x, COMMA, NEWLINE)
        }
        p.print(OUTDENT)
    }
}

function group_for(d: Decl) -> (Token_inner, &Group) {
    when d is {
        &ImportDecl as d => {
            return (IMPORT, d.group)
        }
        &ConstDecl as d => {
            return (CONST, d.group)
        }
        &TypeDecl as d => {
            return (TYPE, d.group)
        }
        &VarDecl as d => {
            return (VAR, d.group)
        }
        &FuncDecl => {
            return (FUNC, nil)
        }
        _ => {
            panic("unreachable")
        }
    }
}

struct PrintGroup {
    node: Node_inner,
    export tok: Token_inner,
    export decls: [Decl],
}

export function (self_recv: &PrintGroup).pos() -> Pos {
    return self_recv.node.pos()
}

export function (self_recv: &PrintGroup).set_pos(pos: Pos) {
    self_recv.node.set_pos(pos)
}

function (self_recv: &PrintGroup).a_node() {
    self_recv.node.a_node()
}

function (mutable p: &Printer).print_decl(list: [Decl]) {
    let (tok, group) = group_for(list[0])
    if group == nil {
        if list.length() != 1 {
            panic("unreachable")
        }
        p.print_node(list[0])
        return
    }
    let mutable pg = PrintGroup {}
    pg.tok = tok
    pg.decls = list
    p.print_node(&pg)
}

function (mutable p: &Printer).print_decl_list(list: [Decl]) {
    let mutable i0 = 0
    let mutable tok: Token_inner = 0
    let mutable group: &Group = nil
    for (i, x) in list {
        {
            let (s, g) = group_for(x)
            if g == nil or g != group {
                if i0 < i {
                    p.print_decl(list[i0..<i])
                    p.print(SEMI, NEWLINE)
                    if g != group or s != tok or s == FUNC {
                        p.print(NEWLINE)
                    }
                    i0 = i
                }
                (tok, group) = (s, g)
            }
        }
    }
    p.print_decl(list[i0..])
}

function (mutable p: &Printer).print_signature(sig: &FuncType) {
    p.print_parameter_list(sig.param_list, 0)
    {
        let list = sig.result_list
        if list != nil {
            p.print(BLANK)
            if list.length() == 1 and list[0].name == nil {
                p.print_node(list[0].type)
            } else {
                p.print_parameter_list(list, 0)
            }
        }
    }
}

// If tok != 0 print a type parameter list: tok == _Type means
// a type parameter list for a type, tok == _Func means a type
// parameter list for a func.
function (mutable p: &Printer).print_parameter_list(list: [&Field], tok: Token_inner) {
    let mutable open = LPAREN
    let mutable close = RPAREN
    if tok != 0 {
        (open, close) = (LBRACK, RBRACK)
    }
    p.print(open)
    for (i, f) in list {
        if i > 0 {
            p.print(COMMA, BLANK)
        }
        if f.name != nil {
            p.print_node(f.name)
            if i + 1 < list.length() {
                let f1 = list[i + 1]
                if f1.name != nil and f1.type == f.type {
                    continue
                }
            }
            p.print(BLANK)
        }
        p.print_node(f.type)
    }
    if tok == TYPE and list.length() == 1 and combines_with_name(list[0].type) {
        p.print(COMMA)
    }
    p.print(close)
}

// combines_with_name reports whether a name followed by the expression x
// syntactically combines to another valid (value) expression. For instance
// using *T for x, "name *T" syntactically appears as the expression x*T.
// On the other hand, using  P|Q or *P|~Q for x, "name P|Q" or "name *P|~Q"
// cannot be combined into a valid (value) expression.
function combines_with_name(x: Expr) -> boolean {
    when x is {
        &Operation as x => {
            if x.y == nil {
                return x.op == MUL and not is_type_elem(x.x)
            }
            return combines_with_name(x.x) and not is_type_elem(x.y)
        }
        &ParenExpr as x => {
            return not is_type_elem(x.x)
        }
    }
    return false
}

function (mutable p: &Printer).print_stmt_list(list: [Stmt], braces: boolean) {
    for (i, x) in list {
        p.print(x, SEMI)
        if i + 1 < list.length() {
            p.print(NEWLINE)
        } else if braces {
            {
                let (_, ok) = try_as<&EmptyStmt>(x)
                if ok {
                    p.print(x, SEMI)
                }
            }
        }
    }
}

function (mutable p: &Printer).print_switch_body(list: [&CaseClause]) {
    p.print(LBRACE)
    if list.length() > 0 {
        p.print(NEWLINE)
        for (i, c) in list {
            p.print_case_clause(c, i + 1 == list.length())
            p.print(NEWLINE)
        }
    }
    p.print(RBRACE)
}

function (mutable p: &Printer).print_select_body(list: [&CommClause]) {
    p.print(LBRACE)
    if list.length() > 0 {
        p.print(NEWLINE)
        for (i, c) in list {
            p.print_comm_clause(c, i + 1 == list.length())
            p.print(NEWLINE)
        }
    }
    p.print(RBRACE)
}

function (mutable p: &Printer).print_case_clause(c: &CaseClause, braces: boolean) {
    if c.cases != nil {
        p.print(CASE, BLANK, c.cases)
    } else {
        p.print(DEFAULT)
    }
    p.print(COLON)
    if c.body.length() > 0 {
        p.print(NEWLINE, INDENT)
        p.print_stmt_list(c.body, braces)
        p.print(OUTDENT)
    }
}

function (mutable p: &Printer).print_comm_clause(c: &CommClause, braces: boolean) {
    if c.comm != nil {
        p.print(CASE, BLANK)
        p.print(c.comm)
    } else {
        p.print(DEFAULT)
    }
    p.print(COLON)
    if c.body.length() > 0 {
        p.print(NEWLINE, INDENT)
        p.print_stmt_list(c.body, braces)
        p.print(OUTDENT)
    }
}

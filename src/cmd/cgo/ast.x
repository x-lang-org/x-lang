// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parse input AST and prepare Prog structure.

// Translated from go1.27.5 src/cmd/cgo/ast.go
module main

import fmt
import go.ast
import go.format
import go.parser
import go.scanner
import go.token
import os
import strings

function parse(name: string, src: [byte], flags: parser::Mode) -> &ast::File {
    let (ast1, err) = parser::parse_file(fset, name, src, flags)
    if err != nil {
        {
            let (list, ok) = try_as<scanner::ErrorList>(err)
            if ok {
                for e in list {
                    fmt::fprintln(os::stderr, e)
                }
                os::exit(2)
            }
        }
        fatalf("parsing %s: %s", name, err)
    }
    return ast1
}

function source_line(n: ast::Node) -> integer {
    return fset.position(n.pos()).line
}

// File.parse_go populates f with information learned from the Go source code
// which was read from the named file. It gathers the C preamble
// attached to the import "C" comment, a list of references to C.xxx,
// a list of exported functions, and the actual AST, to be rewritten and
// printed.
export function (mutable f: &File).parse_go(abspath: string, src: [byte]) {
    let ast1 = parse(abspath, src, parser::SKIP_OBJECT_RESOLUTION | parser::PARSE_COMMENTS)
    let mutable ast2 = parse(abspath, src, parser::SKIP_OBJECT_RESOLUTION)
    f.package = ast1.name.name
    f.name = ({string: &Name})::new()
    f.name_pos = ({&Name: token::Pos})::new()
    let mutable saw_c = false
    for decl in ast1.decls {
        when decl is {
            &ast::GenDecl as decl => {
                for spec in decl.specs {
                    let (mutable s, ok) = try_as<&ast::ImportSpec>(spec)
                    if not ok or s.path.value != "\"C\"" {
                        continue
                    }
                    saw_c = true
                    if s.name != nil {
                        error_(s.path.pos(), "cannot rename import \"C\"")
                    }
                    let mutable cg = s.doc
                    if cg == nil and decl.specs.length() == 1 {
                        cg = decl.doc
                    }
                    if cg != nil {
                        if strings::contains_any(abspath, "\r\n") {
                            fatalf("internal error: ParseGo: abspath contains unexpected newline character: %q", abspath)
                        }
                        f.preamble += fmt::sprintf("#line %d %q\n", source_line(cg), abspath)
                        f.preamble += comment_text(cg) + "\n"
                        f.preamble += "#line 1 \"cgo-generated-wrapper\"\n"
                    }
                }
            }
            &ast::FuncDecl as decl => {
                if decl.recv != nil and decl.recv.list.length() > 0 {
                    let recv_type = decl.recv.list[0].type
                    if recv_type != nil {
                        let mutable t = recv_type
                        {
                            let (star, ok) = try_as<&ast::StarExpr>(unparen(t))
                            if ok {
                                t = star.x
                            }
                        }
                        {
                            let (mutable sel, ok) = try_as<&ast::SelectorExpr>(unparen(t))
                            if ok {
                                let mutable buf = strings::Builder {}
                                format::node(&buf, fset, recv_type)
                                error_(sel.pos(), "cannot define new methods on non-local type %s", &buf)
                            }
                        }
                    }
                }
            }
        }
    }
    if not saw_c {
        error_(ast1.package, "cannot find import \"C\"")
    }
    if *godefs {
        let mutable w = 0
        for decl in ast2.decls {
            let (mutable d, ok) = try_as<&ast::GenDecl>(decl)
            if not ok {
                ast2.decls[w] = decl
                w += 1
                continue
            }
            let mutable ws = 0
            for spec in d.specs {
                let (s, ok) = try_as<&ast::ImportSpec>(spec)
                if not ok or s.path.value != "\"C\"" {
                    d.specs[ws] = spec
                    ws += 1
                }
            }
            if ws == 0 {
                continue
            }
            d.specs = d.specs[0..<ws]
            ast2.decls[w] = d
            w += 1
        }
        ast2.decls = ast2.decls[0..<w]
    } else {
        for decl in ast2.decls {
            let (d, ok) = try_as<&ast::GenDecl>(decl)
            if not ok {
                continue
            }
            for spec in d.specs {
                {
                    let (mutable s, ok) = try_as<&ast::ImportSpec>(spec)
                    if ok and s.path.value == "\"C\"" {
                        f.edit.replace(f.offset(s.path.pos()), f.offset(s.path.end()), "_ \"unsafe\"")
                    }
                }
            }
        }
    }
    if f.ref == nil {
        f.ref = ([&Ref])::with_capacity(8)
    }
    f.walk(ast2, CTX_PROG, (&File)::validate_idents)
    f.walk(ast2, CTX_PROG, (&File)::save_exprs)
    f.walk(ast1, CTX_PROG, (&File)::save_export)
    f.walk(ast2, CTX_PROG, (&File)::save_export2)
    f.comments = ast1.comments
    f.ast = ast2
}

// Like ast.CommentGroup's Text method but preserves
// leading blank lines, so that line numbers line up.
function comment_text(g: &ast::CommentGroup) -> string {
    let mutable pieces = ([string])::with_capacity(g.list.length())
    for com in g.list {
        let mutable c = com.text
        when c[1] is {
            '/' => {
                c = c[2..] + "\n"
            }
            '*' => {
                c = c[2..<c.length() - 2]
            }
        }
        pieces = pieces.appending(c)
    }
    return strings::join(pieces, "")
}

function (mutable f: &File).validate_idents(x: any, context: AstContext) {
    {
        let (mutable x, ok) = try_as<&ast::Ident>(x)
        if ok {
            if f.is_mangled_name(x.name) {
                error_(x.pos(), "identifier %q may conflict with identifiers generated by cgo", x.name)
            }
        }
    }
}

// Save various references we are going to need later.
function (mutable f: &File).save_exprs(x: any, context: AstContext) {
    when x is {
        &ast::Expr as x => {
            when *x is {
                &ast::SelectorExpr => {
                    f.save_ref(x, context)
                }
            }
        }
        &ast::CallExpr as x => {
            f.save_call(x, context)
        }
    }
}

// Save references to C.xxx for later processing.
function (mutable f: &File).save_ref(n: &ast::Expr, mutable context: AstContext) {
    let mutable sel = assert_as<&ast::SelectorExpr>(*n)
    {
        let (l, ok) = try_as<&ast::Ident>(sel.x)
        if not ok or l.name != "C" {
            return
        }
    }
    if context == CTX_ASSIGN2 {
        context = CTX_EXPR
    }
    if context == CTX_EMBED_TYPE {
        error_(sel.pos(), "cannot embed C type")
    }
    let mutable goname = sel.sel.name
    if goname == "errno" {
        error_(sel.pos(), "cannot refer to errno directly; see documentation")
        return
    }
    if goname == "_CMalloc" {
        error_(sel.pos(), "cannot refer to C._CMalloc; use C.malloc")
        return
    }
    if goname == "malloc" {
        goname = "_CMalloc"
    }
    let mutable name = f.name[goname]
    if name == nil {
        name = &Name { go: goname }
        f.name[goname] = name
        f.name_pos[name] = sel.pos()
    }
    f.ref = f.ref.appending(&Ref { name: name, expr: n, context: context })
}

// Save calls to C.xxx for later processing.
function (mutable f: &File).save_call(call: &ast::CallExpr, context: AstContext) {
    let (sel, ok) = try_as<&ast::SelectorExpr>(call.fun)
    if not ok {
        return
    }
    {
        let (l, ok) = try_as<&ast::Ident>(sel.x)
        if not ok or l.name != "C" {
            return
        }
    }
    let c = &Call { call: call, deferred: context == CTX_DEFER }
    f.calls = f.calls.appending(c)
}

// If a function should be exported add it to ExpFunc.
function (mutable f: &File).save_export(x: any, context: AstContext) {
    let (n, ok) = try_as<&ast::FuncDecl>(x)
    if not ok {
        return
    }
    if n.doc == nil {
        return
    }
    for c in n.doc.list {
        if not strings::has_prefix(c.text, "//export ") {
            continue
        }
        let name = strings::trim_space(c.text[9..])
        if name == "" {
            error_(c.pos(), "export missing name")
        }
        if name != n.name.name {
            error_(c.pos(), "export comment has wrong name %q, want %q", name, n.name.name)
        }
        f.exp_func = f.exp_func.appending(&ExpFunc { func: n, exp_name: name })
        break
    }
}

// Make f.ExpFunc[i] point at the Func from this AST instead of the other one.
function (f: &File).save_export2(x: any, context: AstContext) {
    let (n, ok) = try_as<&ast::FuncDecl>(x)
    if not ok {
        return
    }
    for exp in f.exp_func {
        if exp.func.name.name == n.name.name {
            exp.func = n
            break
        }
    }
}

type AstContext = integer

const CTX_PROG: AstContext = 0

const CTX_EMBED_TYPE: AstContext = 1

const CTX_TYPE: AstContext = 2

const CTX_STMT: AstContext = 3

const CTX_EXPR: AstContext = 4

const CTX_FIELD: AstContext = 5

const CTX_PARAM: AstContext = 6

const CTX_ASSIGN2: AstContext = 7

const CTX_SWITCH: AstContext = 8

const CTX_TYPE_SWITCH: AstContext = 9

const CTX_FILE: AstContext = 10

const CTX_DECL: AstContext = 11

const CTX_SPEC: AstContext = 12

const CTX_DEFER: AstContext = 13

const CTX_CALL: AstContext = 14

const CTX_CALL2: AstContext = 15

const CTX_SELECTOR: AstContext = 16

// File.walk walks the AST x, calling visit(f, x, context) for each node.
function (mutable f: &File).walk(x: any, mutable context: AstContext, visit: (&File, any, AstContext) -> unit) {
    visit(f, x, context)
    when x is {
        &ast::Expr as n => {
            f.walk(*n, context, visit)
        }
        _ => {
            error_(token::NO_POS, "unexpected type %T in walk", x)
            panic("unexpected type")
        }
        nil => {
        }
        &ast::Field as n => {
            if n.names.length() == 0 and context == CTX_FIELD {
                f.walk(&n.type, CTX_EMBED_TYPE, visit)
            } else {
                f.walk(&n.type, CTX_TYPE, visit)
            }
        }
        &ast::FieldList as n => {
            for field in n.list {
                f.walk(field, context, visit)
            }
        }
        &ast::BadExpr => {
        }
        &ast::Ident => {
        }
        &ast::Ellipsis as n => {
            f.walk(&n.elt, CTX_TYPE, visit)
        }
        &ast::BasicLit => {
        }
        &ast::FuncLit as n => {
            f.walk(n.type, CTX_TYPE, visit)
            f.walk(n.body, CTX_STMT, visit)
        }
        &ast::CompositeLit as n => {
            f.walk(&n.type, CTX_TYPE, visit)
            f.walk(n.elts, CTX_EXPR, visit)
        }
        &ast::ParenExpr as n => {
            f.walk(&n.x, context, visit)
        }
        &ast::SelectorExpr as n => {
            f.walk(&n.x, CTX_SELECTOR, visit)
        }
        &ast::IndexExpr as n => {
            f.walk(&n.x, CTX_EXPR, visit)
            f.walk(&n.index, CTX_EXPR, visit)
        }
        &ast::IndexListExpr as n => {
            f.walk(&n.x, CTX_EXPR, visit)
            f.walk(n.indices, CTX_EXPR, visit)
        }
        &ast::SliceExpr as n => {
            f.walk(&n.x, CTX_EXPR, visit)
            if n.low != nil {
                f.walk(&n.low, CTX_EXPR, visit)
            }
            if n.high != nil {
                f.walk(&n.high, CTX_EXPR, visit)
            }
            if n.max != nil {
                f.walk(&n.max, CTX_EXPR, visit)
            }
        }
        &ast::TypeAssertExpr as n => {
            f.walk(&n.x, CTX_EXPR, visit)
            f.walk(&n.type, CTX_TYPE, visit)
        }
        &ast::CallExpr as n => {
            if context == CTX_ASSIGN2 {
                f.walk(&n.fun, CTX_CALL2, visit)
            } else {
                f.walk(&n.fun, CTX_CALL, visit)
            }
            f.walk(n.args, CTX_EXPR, visit)
        }
        &ast::StarExpr as n => {
            f.walk(&n.x, context, visit)
        }
        &ast::UnaryExpr as n => {
            f.walk(&n.x, CTX_EXPR, visit)
        }
        &ast::BinaryExpr as n => {
            f.walk(&n.x, CTX_EXPR, visit)
            f.walk(&n.y, CTX_EXPR, visit)
        }
        &ast::KeyValueExpr as n => {
            f.walk(&n.key, CTX_EXPR, visit)
            f.walk(&n.value, CTX_EXPR, visit)
        }
        &ast::ArrayType as n => {
            f.walk(&n.len, CTX_EXPR, visit)
            f.walk(&n.elt, CTX_TYPE, visit)
        }
        &ast::StructType as n => {
            f.walk(n.fields, CTX_FIELD, visit)
        }
        &ast::FuncType as n => {
            if n.type_params != nil {
                f.walk(n.type_params, CTX_PARAM, visit)
            }
            f.walk(n.params, CTX_PARAM, visit)
            if n.results != nil {
                f.walk(n.results, CTX_PARAM, visit)
            }
        }
        &ast::InterfaceType as n => {
            f.walk(n.methods, CTX_FIELD, visit)
        }
        &ast::MapType as n => {
            f.walk(&n.key, CTX_TYPE, visit)
            f.walk(&n.value, CTX_TYPE, visit)
        }
        &ast::ChanType as n => {
            f.walk(&n.value, CTX_TYPE, visit)
        }
        &ast::BadStmt => {
        }
        &ast::DeclStmt as n => {
            f.walk(n.decl, CTX_DECL, visit)
        }
        &ast::EmptyStmt => {
        }
        &ast::LabeledStmt as n => {
            f.walk(n.stmt, CTX_STMT, visit)
        }
        &ast::ExprStmt as n => {
            f.walk(&n.x, CTX_EXPR, visit)
        }
        &ast::SendStmt as n => {
            f.walk(&n.chan, CTX_EXPR, visit)
            f.walk(&n.value, CTX_EXPR, visit)
        }
        &ast::IncDecStmt as n => {
            f.walk(&n.x, CTX_EXPR, visit)
        }
        &ast::AssignStmt as n => {
            f.walk(n.lhs, CTX_EXPR, visit)
            if n.lhs.length() == 2 and n.rhs.length() == 1 {
                f.walk(n.rhs, CTX_ASSIGN2, visit)
            } else {
                f.walk(n.rhs, CTX_EXPR, visit)
            }
        }
        &ast::GoStmt as n => {
            f.walk(n.call, CTX_EXPR, visit)
        }
        &ast::DeferStmt as n => {
            f.walk(n.call, CTX_DEFER, visit)
        }
        &ast::ReturnStmt as n => {
            f.walk(n.results, CTX_EXPR, visit)
        }
        &ast::BranchStmt => {
        }
        &ast::BlockStmt as n => {
            f.walk(n.list, context, visit)
        }
        &ast::IfStmt as n => {
            f.walk(n.init, CTX_STMT, visit)
            f.walk(&n.cond, CTX_EXPR, visit)
            f.walk(n.body, CTX_STMT, visit)
            f.walk(n.else, CTX_STMT, visit)
        }
        &ast::CaseClause as n => {
            if context == CTX_TYPE_SWITCH {
                context = CTX_TYPE
            } else {
                context = CTX_EXPR
            }
            f.walk(n.list, context, visit)
            f.walk(n.body, CTX_STMT, visit)
        }
        &ast::SwitchStmt as n => {
            f.walk(n.init, CTX_STMT, visit)
            f.walk(&n.tag, CTX_EXPR, visit)
            f.walk(n.body, CTX_SWITCH, visit)
        }
        &ast::TypeSwitchStmt as n => {
            f.walk(n.init, CTX_STMT, visit)
            f.walk(n.assign, CTX_STMT, visit)
            f.walk(n.body, CTX_TYPE_SWITCH, visit)
        }
        &ast::CommClause as n => {
            f.walk(n.comm, CTX_STMT, visit)
            f.walk(n.body, CTX_STMT, visit)
        }
        &ast::SelectStmt as n => {
            f.walk(n.body, CTX_STMT, visit)
        }
        &ast::ForStmt as n => {
            f.walk(n.init, CTX_STMT, visit)
            f.walk(&n.cond, CTX_EXPR, visit)
            f.walk(n.post, CTX_STMT, visit)
            f.walk(n.body, CTX_STMT, visit)
        }
        &ast::RangeStmt as n => {
            f.walk(&n.key, CTX_EXPR, visit)
            f.walk(&n.value, CTX_EXPR, visit)
            f.walk(&n.x, CTX_EXPR, visit)
            f.walk(n.body, CTX_STMT, visit)
        }
        &ast::ImportSpec => {
        }
        &ast::ValueSpec as n => {
            f.walk(&n.type, CTX_TYPE, visit)
            if n.names.length() == 2 and n.values.length() == 1 {
                f.walk(&n.values[0], CTX_ASSIGN2, visit)
            } else {
                f.walk(n.values, CTX_EXPR, visit)
            }
        }
        &ast::TypeSpec as n => {
            if n.type_params != nil {
                f.walk(n.type_params, CTX_PARAM, visit)
            }
            f.walk(&n.type, CTX_TYPE, visit)
        }
        &ast::BadDecl => {
        }
        &ast::GenDecl as n => {
            f.walk(n.specs, CTX_SPEC, visit)
        }
        &ast::FuncDecl as n => {
            if n.recv != nil {
                f.walk(n.recv, CTX_PARAM, visit)
            }
            f.walk(n.type, CTX_TYPE, visit)
            if n.body != nil {
                f.walk(n.body, CTX_STMT, visit)
            }
        }
        &ast::File as n => {
            f.walk(n.decls, CTX_DECL, visit)
        }
        &ast::Package as n => {
            for file in n.files.values() {
                f.walk(file, CTX_FILE, visit)
            }
        }
        [ast::Decl] as n => {
            for d in n {
                f.walk(d, context, visit)
            }
        }
        [ast::Expr] as n => {
            for i in 0..<n.length() {
                f.walk(&n[i], context, visit)
            }
        }
        [ast::Stmt] as n => {
            for s in n {
                f.walk(s, context, visit)
            }
        }
        [ast::Spec] as n => {
            for s in n {
                f.walk(s, context, visit)
            }
        }
    }
}

// If x is of the form (T), unparen returns unparen(T), otherwise it returns x.
function unparen(mutable x: ast::Expr) -> ast::Expr {
    {
        let (p, is_paren) = try_as<&ast::ParenExpr>(x)
        if is_paren {
            x = unparen(p.x)
        }
    }
    return x
}

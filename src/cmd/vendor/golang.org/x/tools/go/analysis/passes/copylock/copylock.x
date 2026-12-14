// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package copylock defines an Analyzer that checks for locks
// erroneously passed by value.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/copylock/copylock.go
module copylock

import bytes
import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

export const DOC = "check for locks erroneously passed by value\n\nInadvertently copying a value containing a lock, such as sync.Mutex or\nsync.WaitGroup, may cause both copies to malfunction. Generally such\nvalues should be referred to through a pointer."

export let analyzer = &analysis::Analyzer {
    name: "copylocks",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/copylock",
    requires: [inspect::analyzer],
    run_despite_errors: true,
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable goversion: string = ""
    let node_filter: [ast::Node] = [
        nil as &ast::AssignStmt, nil as &ast::CallExpr, nil as &ast::CompositeLit,
        nil as &ast::File, nil as &ast::FuncDecl, nil as &ast::FuncLit, nil as &ast::GenDecl,
        nil as &ast::RangeStmt, nil as &ast::ReturnStmt
    ]
    inspect.with_stack(node_filter, function(node: ast::Node, push: boolean, stack: [ast::Node]) -> boolean {
        if not push {
            return false
        }
        when node is {
            &ast::File as node => {
                goversion = versions::file_version(pass.types_info, node)
            }
            &ast::RangeStmt as node => {
                check_copy_locks_range(pass, node)
            }
            &ast::FuncDecl as node => {
                check_copy_locks_func(pass, node.name.name, node.recv, node.type)
            }
            &ast::FuncLit as node => {
                check_copy_locks_func(pass, "func", nil, node.type)
            }
            &ast::CallExpr as node => {
                check_copy_locks_call_expr(pass, node)
            }
            &ast::AssignStmt as node => {
                check_copy_locks_assign(pass, node, goversion, parent(stack))
            }
            &ast::GenDecl as node => {
                check_copy_locks_gen_decl(pass, node)
            }
            &ast::CompositeLit as node => {
                check_copy_locks_composite_lit(pass, node)
            }
            &ast::ReturnStmt as node => {
                check_copy_locks_return_stmt(pass, node)
            }
        }
        return true
    })
    return (nil, nil)
}

// check_copy_locks_assign checks whether an assignment
// copies a lock.
function check_copy_locks_assign(mutable pass: &analysis::Pass, assign: &ast::AssignStmt, goversion: string, parent: ast::Node) {
    let mutable lhs = assign.lhs
    for (i, x) in assign.rhs {
        {
            let path = lock_path_rhs(pass, x)
            if path != nil {
                pass.report_rangef(x, "assignment copies lock value to %v: %v", astutil::format(pass.fset, assign.lhs[i]), path)
                lhs = nil
            }
        }
    }
    if assign.tok == token::DEFINE and versions::at_least(goversion, versions::GO1_22) {
        {
            let (parent, _) = try_as<&ast::ForStmt>(parent)
            if parent != nil and parent.init == assign {
                for l in lhs {
                    {
                        let (id, ok) = try_as<&ast::Ident>(l)
                        if ok and id.name != "_" {
                            {
                                let obj = pass.types_info.defs[id]
                                if obj != nil and obj.type() != nil {
                                    {
                                        let path = lock_path(pass.pkg, obj.type(), nil)
                                        if path != nil {
                                            pass.report_rangef(l, "for loop iteration copies lock value to %v: %v", astutil::format(pass.fset, l), path)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// check_copy_locks_gen_decl checks whether lock is copied
// in variable declaration.
function check_copy_locks_gen_decl(mutable pass: &analysis::Pass, gd: &ast::GenDecl) {
    if gd.tok != token::VAR {
        return
    }
    for spec in gd.specs {
        let value_spec = assert_as<&ast::ValueSpec>(spec)
        for (i, x) in value_spec.values {
            {
                let path = lock_path_rhs(pass, x)
                if path != nil {
                    pass.report_rangef(x, "variable declaration copies lock value to %v: %v", value_spec.names[i].name, path)
                }
            }
        }
    }
}

// check_copy_locks_composite_lit detects lock copy inside a composite literal
function check_copy_locks_composite_lit(mutable pass: &analysis::Pass, cl: &ast::CompositeLit) {
    for x in cl.elts {
        {
            let (node, ok) = try_as<&ast::KeyValueExpr>(x)
            if ok {
                x = node.value
            }
        }
        {
            let path = lock_path_rhs(pass, x)
            if path != nil {
                pass.report_rangef(x, "literal copies lock value from %v: %v", astutil::format(pass.fset, x), path)
            }
        }
    }
}

// check_copy_locks_return_stmt detects lock copy in return statement
function check_copy_locks_return_stmt(mutable pass: &analysis::Pass, rs: &ast::ReturnStmt) {
    for x in rs.results {
        {
            let path = lock_path_rhs(pass, x)
            if path != nil {
                pass.report_rangef(x, "return copies lock value: %v", path)
            }
        }
    }
}

// check_copy_locks_call_expr detects lock copy in the arguments to a function call
function check_copy_locks_call_expr(mutable pass: &analysis::Pass, ce: &ast::CallExpr) {
    let mutable id: &ast::Ident = nil
    when ce.fun is {
        &ast::Ident as fun => {
            id = fun
        }
        &ast::SelectorExpr as fun => {
            id = fun.sel
        }
    }
    {
        let (mutable fun, ok) = try_as<&types::Builtin>(pass.types_info.uses[id])
        if ok {
            when fun.object.name() is {
                "len" | "cap" | "Sizeof" | "Offsetof" | "Alignof" => {
                    return
                }
            }
        }
    }
    for x in ce.args {
        {
            let path = lock_path_rhs(pass, x)
            if path != nil {
                pass.report_rangef(x, "call of %s copies lock value: %v", astutil::format(pass.fset, ce.fun), path)
            }
        }
    }
}

// check_copy_locks_func checks whether a function might
// inadvertently copy a lock, by checking whether
// its receiver, parameters, or return values
// are locks.
function check_copy_locks_func(mutable pass: &analysis::Pass, name: string, recv: &ast::FieldList, typ: &ast::FuncType) {
    if recv != nil and recv.list.length() > 0 {
        let expr = recv.list[0].type
        {
            let path = lock_path(pass.pkg, pass.types_info.types[expr].type, nil)
            if path != nil {
                pass.report_rangef(expr, "%s passes lock by value: %v", name, path)
            }
        }
    }
    if typ.params != nil {
        for field in typ.params.list {
            let expr = field.type
            {
                let path = lock_path(pass.pkg, pass.types_info.types[expr].type, nil)
                if path != nil {
                    pass.report_rangef(expr, "%s passes lock by value: %v", name, path)
                }
            }
        }
    }
}

// check_copy_locks_range checks whether a range statement
// might inadvertently copy a lock by checking whether
// any of the range variables are locks.
function check_copy_locks_range(pass: &analysis::Pass, r: &ast::RangeStmt) {
    check_copy_locks_range_var(pass, r.tok, r.key)
    check_copy_locks_range_var(pass, r.tok, r.value)
}

function check_copy_locks_range_var(mutable pass: &analysis::Pass, rtok: token::Token, e: ast::Expr) {
    if e == nil {
        return
    }
    let (id, is_id) = try_as<&ast::Ident>(e)
    if is_id and id.name == "_" {
        return
    }
    let mutable typ: types::Type = nil
    if rtok == token::DEFINE {
        if not is_id {
            return
        }
        let obj = pass.types_info.defs[id]
        if obj == nil {
            return
        }
        typ = obj.type()
    } else {
        typ = pass.types_info.types[e].type
    }
    if typ == nil {
        return
    }
    {
        let path = lock_path(pass.pkg, typ, nil)
        if path != nil {
            pass.reportf(e.pos(), "range var %s copies lock: %v", astutil::format(pass.fset, e), path)
        }
    }
}

type TypePath = [string]

// TypePath.string pretty-prints a typePath.
export function (path: TypePath).string() -> string {
    let n = path.length()
    let mutable buf = bytes::Buffer {}
    for i in 0..<path.length() {
        if i > 0 {
            fmt::fprint(&buf, " contains ")
        }
        fmt::fprint(&buf, path[n - i - 1])
    }
    return buf.string()
}

function lock_path_rhs(pass: &analysis::Pass, mutable x: ast::Expr) -> TypePath {
    x = ast::unparen(x)
    {
        let (_, ok) = try_as<&ast::CompositeLit>(x)
        if ok {
            return nil
        }
    }
    {
        let (_, ok) = try_as<&ast::CallExpr>(x)
        if ok {
            return nil
        }
    }
    {
        let (star, ok) = try_as<&ast::StarExpr>(x)
        if ok {
            {
                let (_, ok) = try_as<&ast::CallExpr>(ast::unparen(star.x))
                if ok {
                    return nil
                }
            }
        }
    }
    {
        let (tv, ok) = pass.types_info.types[x]
        if ok and tv.is_value() {
            return lock_path(pass.pkg, tv.type, nil)
        }
    }
    return nil
}

// lock_path returns a typePath describing the location of a lock value
// contained in typ. If there is no contained lock, it returns nil.
// The seen map is used to short-circuit infinite recursion due to type cycles.
function lock_path(tpkg: &types::Package, mutable typ: types::Type, mutable seen: {types::Type: boolean}) -> TypePath {
    if typ == nil or seen[typ] {
        return nil
    }
    if seen == nil {
        seen = ({types::Type: boolean})::new()
    }
    seen[typ] = true
    {
        let (tpar, ok) = try_as<&types::TypeParam>(types::unalias(typ))
        if ok {
            let (terms, err) = typeparams::structural_terms(tpar)
            if err != nil {
                return nil
            }
            for term in terms {
                let mutable subpath = lock_path(tpkg, term.type(), seen)
                if subpath.length() > 0 {
                    if term.tilde() {
                        subpath[subpath.length() - 1] = "~" + subpath[subpath.length() - 1]
                    }
                    return subpath.appending(typ.string())
                }
            }
            return nil
        }
    }
    loop {
        let (mutable atyp, ok) = try_as<&types::Array>(typ.underlying())
        if not ok {
            break
        }
        typ = atyp.elem()
    }
    let (mutable ttyp, mutable ok) = try_as<&types::Tuple>(typ.underlying())
    if ok {
        for v in ttyp.variables() {
            let subpath = lock_path(tpkg, v.object.type(), seen)
            if subpath != nil {
                return subpath.appending(typ.string())
            }
        }
        return nil
    }
    let mutable styp: &types::Struct = nil
    (styp, ok) = try_as<&types::Struct>(typ.underlying())
    if not ok {
        return nil
    }
    if types::implements(types::new_pointer(typ), locker_type) and not types::implements(typ, locker_type) {
        return [typ.string()]
    }
    if typesinternal::is_type_named(typ, "sync", "noCopy") {
        return [typ.string()]
    }
    let nfields = styp.num_fields()
    for i in 0..<nfields {
        let ftyp = styp.field(i).object.type()
        let subpath = lock_path(tpkg, ftyp, seen)
        if subpath != nil {
            return subpath.appending(typ.string())
        }
    }
    return nil
}

// parent returns the second from the last node on stack if it exists.
function parent(stack: [ast::Node]) -> ast::Node {
    if stack.length() >= 2 {
        return stack[stack.length() - 2]
    }
    return nil
}

let mutable locker_type: &types::Interface = nil

// Construct a sync.Locker interface type.
function init() {
    let nullary = types::new_signature_type(nil, nil, nil, nil, nil, false)
    let methods: [&types::Func] = [types::new_func(token::NO_POS, nil, "Lock", nullary), types::new_func(token::NO_POS, nil, "Unlock", nullary)]
    locker_type = types::new_interface(methods, nil).complete()
}

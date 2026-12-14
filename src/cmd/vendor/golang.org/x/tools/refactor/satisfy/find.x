// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package satisfy inspects the type-checked ASTs of Go packages and
// reports the set of discovered type constraints of the form (lhs, rhs
// Type) where lhs is a non-trivial interface, rhs satisfies this
// interface, and this fact is necessary for the package to be
// well-typed.
//
// It requires well-typed inputs.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/refactor/satisfy/find.go
module satisfy

import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/typeparams"

// A Constraint records the fact that the RHS type does and must
// satisfy the LHS type, which is an interface.
// The names are suggestive of an assignment statement LHS = RHS.
// The constraint is implicitly universally quantified over any type
// parameters appearing within the two types.
export struct Constraint {
    export lhs: types::Type,
    export rhs: types::Type,
}

// A Finder inspects the type-checked ASTs of Go packages and
// accumulates the set of type constraints (x, y) such that x is
// assignable to y, y is an interface, and both x and y have methods.
// In other words, it returns the subset of the "implements" relation
// that is checked during compilation of a package.  Refactoring tools
// will need to preserve at least this part of the relation to ensure
// continued compilation.
export struct Finder {
    export result: {Constraint: boolean},
    msetcache: typeutil::MethodSetCache,
    info: &types::Info,
    sig: &types::Signature,
}

// Finder.find inspects a single package, populating Result with its pairs of
// constrained types.
// The result is non-canonical and thus may contain duplicates (but this
// tends to preserves names of interface types better).
// The package must be free of type errors, and
// info.{Defs,Uses,Selections,Types} must have been populated by the
// type-checker.
export function (mutable f: &Finder).find(info: &types::Info, files: [&ast::File]) {
    if info.defs == nil or info.uses == nil or info.selections == nil or info.types == nil {
        panic("Finder.Find: one of info.{Defs,Uses,Selections.Types} is not populated")
    }
    if f.result == nil {
        f.result = ({Constraint: boolean})::new()
    }
    f.info = info
    for file in files {
        for d in file.decls {
            when d is {
                &ast::GenDecl as d => {
                    if d.tok == token::VAR {
                        for spec in d.specs {
                            f.value_spec(assert_as<&ast::ValueSpec>(spec))
                        }
                    }
                }
                &ast::FuncDecl as d => {
                    if d.body != nil {
                        f.sig = assert_as<&types::Signature>(f.info.defs[d.name].type())
                        f.stmt(d.body)
                        f.sig = nil
                    }
                }
            }
        }
    }
    f.info = nil
}

let t_invalid = types::typ[types::INVALID]

let t_untyped_bool = types::typ[types::UNTYPED_BOOL]

let t_untyped_nil = types::typ[types::UNTYPED_NIL]

// Finder.expr_n visits an expression in a multi-value context.
function (mutable f: &Finder).expr_n(e: ast::Expr) -> types::Type {
    let mutable typ = assert_as<&types::Tuple>(f.info.types[e].type)
    {
        let e = e
        when e is {
            &ast::ParenExpr as e => {
                return f.expr_n(e.x)
            }
            &ast::CallExpr as e => {
                let sig = assert_as<&types::Signature>(typeparams::core_type(f.expr(e.fun)))
                f.call(sig, e.args)
            }
            &ast::IndexExpr as e => {
                let x = f.expr(e.x)
                f.assign(f.expr(e.index), (assert_as<&types::Map>(typeparams::core_type(x))).key())
            }
            &ast::TypeAssertExpr as e => {
                f.type_assert(f.expr(e.x), typ.at(0).type())
            }
            &ast::UnaryExpr as e => {
                f.expr(e.x)
            }
            _ => {
                panic(e)
            }
        }
    }
    return typ
}

function (mutable f: &Finder).call(mutable sig: &types::Signature, args: [ast::Expr]) {
    if args.length() == 0 {
        return
    }
    {
        let (_, ok) = try_as<&ast::Ellipsis>(args[args.length() - 1])
        if ok {
            for (i, arg) in args {
                f.assign(sig.params().at(i).type(), f.expr(arg))
            }
            return
        }
    }
    let mutable argtypes: [types::Type] = nil
    {
        let (mutable tuple, ok) = try_as<&types::Tuple>(f.info.types[args[0]].type)
        if ok {
            f.expr(args[0])
            for v in tuple.variables() {
                argtypes = argtypes.appending(v.type())
            }
        } else {
            for arg in args {
                argtypes = argtypes.appending(f.expr(arg))
            }
        }
    }
    if not sig.variadic() {
        for (i, argtype) in argtypes {
            f.assign(sig.params().at(i).type(), argtype)
        }
    } else {
        let nnormals = sig.params().len() - 1
        for (i, argtype) in argtypes[..<nnormals] {
            f.assign(sig.params().at(i).type(), argtype)
        }
        let t_elem = (assert_as<&types::Slice>(sig.params().at(nnormals).type())).elem()
        {
            let mutable i = nnormals
            while i < argtypes.length() {
                f.assign(t_elem, argtypes[i])
                i += 1
            }
        }
    }
}

// Finder.builtin visits the arguments of a builtin type with signature sig.
function (mutable f: &Finder).builtin(mutable obj: &types::Builtin, sig: &types::Signature, args: [ast::Expr]) {
    when obj.name() is {
        "make" | "new" => {
            for (i, arg) in args {
                if i == 0 and f.info.types[arg].is_type() {
                    continue
                }
                f.expr(arg)
            }
        }
        "append" => {
            let s = f.expr(args[0])
            {
                let (_, ok) = try_as<&ast::Ellipsis>(args[args.length() - 1])
                if ok and args.length() == 2 {
                    f.expr(args[1])
                } else {
                    let t_elem = (assert_as<&types::Slice>(typeparams::core_type(s))).elem()
                    for arg in args[1..] {
                        f.assign(t_elem, f.expr(arg))
                    }
                }
            }
        }
        "delete" => {
            let m = f.expr(args[0])
            let k = f.expr(args[1])
            f.assign((assert_as<&types::Map>(typeparams::core_type(m))).key(), k)
        }
        _ => {
            f.call(sig, args)
        }
    }
}

function (f: &Finder).extract(tuple: types::Type, i: integer) -> types::Type {
    {
        let (mutable tuple, ok) = try_as<&types::Tuple>(tuple)
        if ok and i < tuple.len() {
            return tuple.at(i).type()
        }
    }
    return t_invalid
}

function (mutable f: &Finder).value_spec(spec: &ast::ValueSpec) {
    let mutable t: types::Type = nil
    if spec.type != nil {
        t = f.info.types[spec.type].type
    }
    when spec.values.length() is {
        spec.names.length() => {
            for value in spec.values {
                let v = f.expr(value)
                if t != nil {
                    f.assign(t, v)
                }
            }
        }
        1 => {
            let tuple = f.expr_n(spec.values[0])
            for i in 0..<spec.names.length() {
                if t != nil {
                    f.assign(t, f.extract(tuple, i))
                }
            }
        }
    }
}

// Finder.assign records pairs of distinct types that are related by
// assignability, where the left-hand side is an interface and both
// sides have methods.
// It should be called for all assignability checks, type assertions,
// explicit conversions and comparisons between two types, unless the
// types are uninteresting (e.g. lhs is a concrete type, or the empty
// interface; rhs has no methods).
function (mutable f: &Finder).assign(lhs: types::Type, rhs: types::Type) {
    if types::identical(lhs, rhs) {
        return
    }
    if not types::is_interface(lhs) {
        return
    }
    if f.msetcache.method_set(lhs).len() == 0 {
        return
    }
    if f.msetcache.method_set(rhs).len() == 0 {
        return
    }
    f.result[Constraint { lhs: lhs, rhs: rhs }] = true
}

// Finder.type_assert must be called for each type assertion x.(T) where x has
// interface type I.
function (mutable f: &Finder).type_assert(i: types::Type, t: types::Type) {
    if types::assignable_to(t, i) {
        f.assign(i, t)
    }
}

// Finder.compare must be called for each comparison x==y.
function (mutable f: &Finder).compare(x: types::Type, y: types::Type) {
    if types::assignable_to(x, y) {
        f.assign(y, x)
    } else if types::assignable_to(y, x) {
        f.assign(x, y)
    }
}

// Finder.expr visits a true expression (not a type or defining ident)
// and returns its type.
function (mutable f: &Finder).expr(e: ast::Expr) -> types::Type {
    let tv = f.info.types[e]
    if tv.value != nil {
        return tv.type
    }
    when e is {
        &ast::BadExpr | &ast::BasicLit => {
        }
        &ast::Ident as e => {
            {
                let (obj, ok) = f.info.uses[e]
                if ok {
                    return obj.type()
                }
            }
            if e.name == "_" {
                return t_invalid
            }
            panic("undefined ident: " + e.name)
        }
        &ast::Ellipsis as e => {
            if e.elt != nil {
                f.expr(e.elt)
            }
        }
        &ast::FuncLit as e => {
            let saved = f.sig
            f.sig = assert_as<&types::Signature>(tv.type)
            f.stmt(e.body)
            f.sig = saved
        }
        &ast::CompositeLit as e => {
            when typeparams::core_type(typeparams::deref(tv.type)) is {
                &types::Struct as t => {
                    for (i, elem) in e.elts {
                        {
                            let (kv, ok) = try_as<&ast::KeyValueExpr>(elem)
                            if ok {
                                f.assign(f.info.uses[assert_as<&ast::Ident>(kv.key)].type(), f.expr(kv.value))
                            } else {
                                f.assign(t.field(i).type(), f.expr(elem))
                            }
                        }
                    }
                }
                &types::Map as t => {
                    for elem in e.elts {
                        let elem = assert_as<&ast::KeyValueExpr>(elem)
                        f.assign(t.key(), f.expr(elem.key))
                        f.assign(t.elem(), f.expr(elem.value))
                    }
                }
                &types::Array | &types::Slice as t => {
                    let t_elem = (assert_as<interface { function elem() -> types::Type }>(t)).elem()
                    for elem in e.elts {
                        {
                            let (kv, ok) = try_as<&ast::KeyValueExpr>(elem)
                            if ok {
                                f.assign(t_elem, f.expr(kv.value))
                            } else {
                                f.assign(t_elem, f.expr(elem))
                            }
                        }
                    }
                }
                _ => {
                    panic(fmt::sprintf("unexpected composite literal type %T: %v", tv.type, tv.type.string()))
                }
            }
        }
        &ast::ParenExpr as e => {
            f.expr(e.x)
        }
        &ast::SelectorExpr as e => {
            {
                let (mutable seln, ok) = f.info.selections[e]
                if ok {
                    if seln.kind() != types::METHOD_EXPR {
                        f.expr(e.x)
                    }
                } else {
                    return f.info.uses[e.sel].type()
                }
            }
        }
        &ast::IndexExpr as e => {
            if instance(f.info, e.x) {
            } else {
                let x = f.expr(e.x)
                let i = f.expr(e.index)
                {
                    let (mutable ux, ok) = try_as<&types::Map>(typeparams::core_type(x))
                    if ok {
                        f.assign(ux.key(), i)
                    }
                }
            }
        }
        &ast::IndexListExpr => {
        }
        &ast::SliceExpr as e => {
            f.expr(e.x)
            if e.low != nil {
                f.expr(e.low)
            }
            if e.high != nil {
                f.expr(e.high)
            }
            if e.max != nil {
                f.expr(e.max)
            }
        }
        &ast::TypeAssertExpr as e => {
            let x = f.expr(e.x)
            f.type_assert(x, f.info.types[e.type].type)
        }
        &ast::CallExpr as e => {
            {
                let tv_fun = f.info.types[e.fun]
                if tv_fun.is_type() {
                    let arg0 = f.expr(e.args[0])
                    f.assign(tv_fun.type, arg0)
                } else {
                    {
                        let (s, ok) = try_as<&ast::SelectorExpr>(ast::unparen(e.fun))
                        if ok {
                            {
                                let (mutable obj, ok) = try_as<&types::Builtin>(f.info.uses[s.sel])
                                if ok and obj.pkg().path() == "unsafe" {
                                    let sig = assert_as<&types::Signature>(f.info.types[e.fun].type)
                                    f.call(sig, e.args)
                                    return tv.type
                                }
                            }
                        }
                    }
                    {
                        let (id, ok) = try_as<&ast::Ident>(ast::unparen(e.fun))
                        if ok {
                            {
                                let (obj, ok) = try_as<&types::Builtin>(f.info.uses[id])
                                if ok {
                                    let sig = assert_as<&types::Signature>(f.info.types[id].type)
                                    f.builtin(obj, sig, e.args)
                                    return tv.type
                                }
                            }
                        }
                    }
                    f.call(assert_as<&types::Signature>(typeparams::core_type(f.expr(e.fun))), e.args)
                }
            }
        }
        &ast::StarExpr as e => {
            f.expr(e.x)
        }
        &ast::UnaryExpr as e => {
            f.expr(e.x)
        }
        &ast::BinaryExpr as e => {
            let x = f.expr(e.x)
            let y = f.expr(e.y)
            if e.op == token::EQL or e.op == token::NEQ {
                f.compare(x, y)
            }
        }
        &ast::KeyValueExpr as e => {
            f.expr(e.key)
            f.expr(e.value)
        }
        &ast::ArrayType | &ast::StructType | &ast::FuncType | &ast::InterfaceType | &ast::MapType | &ast::ChanType as e => {
            panic(e)
        }
    }
    if tv.type == nil {
        panic(fmt::sprintf("no type for %T", e))
    }
    return tv.type
}

function (mutable f: &Finder).stmt(s: ast::Stmt) {
    {
        let s = s
        when s is {
            &ast::BadStmt | &ast::EmptyStmt | &ast::BranchStmt => {
            }
            &ast::DeclStmt as s => {
                let d = assert_as<&ast::GenDecl>(s.decl)
                if d.tok == token::VAR {
                    for spec in d.specs {
                        f.value_spec(assert_as<&ast::ValueSpec>(spec))
                    }
                }
            }
            &ast::LabeledStmt as s => {
                f.stmt(s.stmt)
            }
            &ast::ExprStmt as s => {
                f.expr(s.x)
            }
            &ast::SendStmt as s => {
                let ch = f.expr(s.chan)
                let val = f.expr(s.value)
                f.assign((assert_as<&types::Chan>(typeparams::core_type(ch))).elem(), val)
            }
            &ast::IncDecStmt as s => {
                f.expr(s.x)
            }
            &ast::AssignStmt as s => {
                when s.tok is {
                    token::ASSIGN | token::DEFINE => {
                        let mutable rhs_tuple: types::Type = nil
                        if s.lhs.length() != s.rhs.length() {
                            rhs_tuple = f.expr_n(s.rhs[0])
                        }
                        for i in 0..<s.lhs.length() {
                            let mutable lhs: types::Type = nil
                            let mutable rhs: types::Type = nil
                            if rhs_tuple == nil {
                                rhs = f.expr(s.rhs[i])
                            } else {
                                rhs = f.extract(rhs_tuple, i)
                            }
                            {
                                let (id, ok) = try_as<&ast::Ident>(s.lhs[i])
                                if ok {
                                    if id.name != "_" {
                                        {
                                            let (obj, ok) = f.info.defs[id]
                                            if ok {
                                                lhs = obj.type()
                                            }
                                        }
                                    }
                                }
                            }
                            if lhs == nil {
                                lhs = f.expr(s.lhs[i])
                            }
                            f.assign(lhs, rhs)
                        }
                    }
                    _ => {
                        f.expr(s.lhs[0])
                        f.expr(s.rhs[0])
                    }
                }
            }
            &ast::GoStmt as s => {
                f.expr(s.call)
            }
            &ast::DeferStmt as s => {
                f.expr(s.call)
            }
            &ast::ReturnStmt as s => {
                let mutable formals = f.sig.results()
                when s.results.length() is {
                    formals.len() => {
                        for (i, result) in s.results {
                            f.assign(formals.at(i).type(), f.expr(result))
                        }
                    }
                    1 => {
                        let tuple = f.expr_n(s.results[0])
                        {
                            let mutable i = 0
                            while i < formals.len() {
                                f.assign(formals.at(i).type(), f.extract(tuple, i))
                                i += 1
                            }
                        }
                    }
                }
            }
            &ast::SelectStmt as s => {
                f.stmt(s.body)
            }
            &ast::BlockStmt as s => {
                for s in s.list {
                    f.stmt(s)
                }
            }
            &ast::IfStmt as s => {
                if s.init != nil {
                    f.stmt(s.init)
                }
                f.expr(s.cond)
                f.stmt(s.body)
                if s.else != nil {
                    f.stmt(s.else)
                }
            }
            &ast::SwitchStmt as s => {
                if s.init != nil {
                    f.stmt(s.init)
                }
                let mutable tag: types::Type = t_untyped_bool
                if s.tag != nil {
                    tag = f.expr(s.tag)
                }
                for cc in s.body.list {
                    let cc = assert_as<&ast::CaseClause>(cc)
                    for cond in cc.list {
                        f.compare(tag, f.info.types[cond].type)
                    }
                    for s in cc.body {
                        f.stmt(s)
                    }
                }
            }
            &ast::TypeSwitchStmt as s => {
                if s.init != nil {
                    f.stmt(s.init)
                }
                let mutable i_1: types::Type = nil
                when s.assign is {
                    &ast::ExprStmt as ass => {
                        i_1 = f.expr((assert_as<&ast::TypeAssertExpr>(ast::unparen(ass.x))).x)
                    }
                    &ast::AssignStmt as ass => {
                        i_1 = f.expr((assert_as<&ast::TypeAssertExpr>(ast::unparen(ass.rhs[0]))).x)
                    }
                }
                for cc in s.body.list {
                    let cc = assert_as<&ast::CaseClause>(cc)
                    for cond in cc.list {
                        let t_case = f.info.types[cond].type
                        if t_case != t_untyped_nil {
                            f.type_assert(i_1, t_case)
                        }
                    }
                    for s in cc.body {
                        f.stmt(s)
                    }
                }
            }
            &ast::CommClause as s => {
                if s.comm != nil {
                    f.stmt(s.comm)
                }
                for s in s.body {
                    f.stmt(s)
                }
            }
            &ast::ForStmt as s => {
                if s.init != nil {
                    f.stmt(s.init)
                }
                if s.cond != nil {
                    f.expr(s.cond)
                }
                if s.post != nil {
                    f.stmt(s.post)
                }
                f.stmt(s.body)
            }
            &ast::RangeStmt as s => {
                let x = f.expr(s.x)
                if s.tok == token::ASSIGN {
                    if s.key != nil {
                        let k = f.expr(s.key)
                        let mutable xelem: types::Type = nil
                        when typeparams::core_type(x) is {
                            &types::Chan as ux => {
                                xelem = ux.elem()
                            }
                            &types::Map as ux => {
                                xelem = ux.key()
                            }
                        }
                        if xelem != nil {
                            f.assign(k, xelem)
                        }
                    }
                    if s.value != nil {
                        let val = f.expr(s.value)
                        let mutable xelem: types::Type = nil
                        when typeparams::core_type(x) is {
                            &types::Array as ux => {
                                xelem = ux.elem()
                            }
                            &types::Map as ux => {
                                xelem = ux.elem()
                            }
                            &types::Pointer as ux => {
                                xelem = (assert_as<&types::Array>(typeparams::core_type(typeparams::deref(ux)))).elem()
                            }
                            &types::Slice as ux => {
                                xelem = ux.elem()
                            }
                        }
                        if xelem != nil {
                            f.assign(val, xelem)
                        }
                    }
                }
                f.stmt(s.body)
            }
            _ => {
                panic(s)
            }
        }
    }
}

function instance(info: &types::Info, expr: ast::Expr) -> boolean {
    let mutable id: &ast::Ident = nil
    when expr is {
        &ast::Ident as x => {
            id = x
        }
        &ast::SelectorExpr as x => {
            id = x.sel
        }
        _ => {
            return false
        }
    }
    let (_, ok) = info.instances[id]
    return ok
}

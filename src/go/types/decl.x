// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/decl.go
module types

import fmt
import go.ast
import go.constant
import go.token
import internal.types.errors as .
import slices

function (mutable check: &Checker).declare(mutable scope: &Scope, id: &ast::Ident, obj: Object, pos: token::Pos) {
    if obj.name() != "_" {
        {
            let alt = scope.insert(obj)
            if alt != nil {
                let mutable err = check.new_error(DUPLICATE_DECL)
                err.addf(obj, "%s redeclared in this block", obj.name())
                err.add_alt_decl(alt)
                err.report()
                return
            }
        }
        obj.set_scope_pos(pos)
    }
    if id != nil {
        check.record_def(id, obj)
    }
}

// path_string returns a string of the form a->b-> ... ->g for a path [a, b, ... g].
function path_string(path: [Object]) -> string {
    let mutable s: string = ""
    for (i, p) in path {
        if i > 0 {
            s += "->"
        }
        s += p.name()
    }
    return s
}

// Checker.obj_decl type-checks the declaration of obj in its respective (file) environment.
function (mutable check: &Checker).obj_decl(obj: Object) {
    if TRACE_POS {
        check.push_pos(obj.pos() as AtPos)
        defer function() {
            {
                let p = recover()
                if p != nil {
                    panic(p)
                }
            }
            check.pop_pos()
        }()
    }
    if check.conf.trace and obj.type() == nil {
        if check.indent == 0 {
            fmt::println()
        }
        check.trace(obj.pos(), "-- checking %s (objPath = %s)", obj, path_string(check.obj_path))
        check.indent += 1
        defer function() {
            check.indent -= 1
            check.trace(obj.pos(), "=> %s", obj)
        }()
    }
    {
        let (_, ok) = check.obj_path_idx[obj]
        if ok {
            when obj is {
                &Const | &Var as obj => {
                    if not check.valid_cycle(obj) or obj.type() == nil {
                        obj.set_type(typ[INVALID])
                    }
                }
                &TypeName as obj => {
                    if not check.valid_cycle(obj) {
                        obj.object.set_type(typ[INVALID])
                    }
                }
                &Func as obj => {
                    if not check.valid_cycle(obj) {
                    }
                }
                _ => {
                    panic("unreachable")
                }
            }
            assert(obj.type() != nil)
            return
        }
    }
    if obj.type() != nil {
        return
    }
    check.push(obj)
    defer check.pop()
    let (d, ok) = check.obj_map[obj]
    assert(ok)
    defer function(env: Environment) {
        check.environment = env
    }(check.environment)
    check.environment = Environment { scope: d.file, version: d.version }
    when obj is {
        &Const as obj => {
            check.environment.decl = d
            check.const_decl(obj, d.vtyp, d.init, d.inherited)
        }
        &Var as obj => {
            check.environment.decl = d
            check.var_decl(obj, d.lhs, d.vtyp, d.init)
        }
        &TypeName as obj => {
            check.type_decl(obj, d.tdecl)
            check.collect_methods(obj)
        }
        &Func as obj => {
            check.func_decl(obj, d)
        }
        _ => {
            panic("unreachable")
        }
    }
}

// Checker.valid_cycle checks if the cycle starting with obj is valid and
// reports an error if it is not.
function (mutable check: &Checker).valid_cycle(obj: Object) -> boolean {
    let valid: boolean = false
    if DEBUG {
        let info = check.obj_map[obj]
        let in_obj_map = info != nil and (info.fdecl == nil or info.fdecl.recv == nil)
        let is_pkg_obj = obj.parent() == check.pkg.scope_field
        if is_pkg_obj != in_obj_map {
            check.dump("%v: inconsistent object map for %s (isPkgObj = %v, inObjMap = %v)", obj.pos(), obj, is_pkg_obj, in_obj_map)
            panic("unreachable")
        }
    }
    let (start, found) = check.obj_path_idx[obj]
    assert(found)
    let cycle = check.obj_path[start..]
    let mutable tpar_cycle = false
    let mutable nval = 0
    let mutable ndef = 0
    label 'loop:
    for obj in cycle {
        when obj is {
            &Const | &Var => {
                nval += 1
            }
            &TypeName as obj => {
                if check.environment.in_t_param_list and is_generic(obj.object.typ) {
                    tpar_cycle = true
                    break 'loop
                }
                if not obj.is_alias() {
                    ndef += 1
                }
            }
            &Func => {
            }
            _ => {
                panic("unreachable")
            }
        }
    }
    if check.conf.trace {
        check.trace(obj.pos(), "## cycle detected: objPath = %s->%s (len = %d)", path_string(cycle), obj.name(), cycle.length())
        if tpar_cycle {
            check.trace(obj.pos(), "## cycle contains: generic type in a type parameter list")
        } else {
            check.trace(obj.pos(), "## cycle contains: %d values, %d type definitions", nval, ndef)
        }
        defer function() {
            if valid {
                check.trace(obj.pos(), "=> cycle is valid")
            } else {
                check.trace(obj.pos(), "=> error: cycle is invalid")
            }
        }()
    }
    if tpar_cycle {
        return true
    }
    if nval == cycle.length() {
        return true
    }
    if nval == 0 and ndef > 0 {
        return true
    }
    check.cycle_error(cycle, first_in_src(cycle))
    return false
}

// Checker.cycle_error reports a declaration cycle starting with the object at cycle[start].
function (mutable check: &Checker).cycle_error(cycle: [Object], start: integer) {
    let name = function(obj: Object) -> string {
        {
            let n = as_named(obj.type())
            if n != nil and n.inst != nil {
                return type_string(n, check.qualifier)
            }
        }
        return package_prefix(obj.pkg(), check.qualifier) + obj.name()
    }
    let mutable obj = cycle[start]
    let (mutable tname, _) = try_as<&TypeName>(obj)
    if tname != nil {
        {
            let (mutable a, ok) = try_as<&Alias>(tname.object.type())
            if ok {
                a.from_rhs = typ[INVALID]
            }
        }
    }
    if cycle.length() == 1 {
        if tname != nil {
            check.errorf(obj, INVALID_DECL_CYCLE, "invalid recursive type: %s refers to itself", name(obj))
        } else {
            check.errorf(obj, INVALID_DECL_CYCLE, "invalid cycle in declaration: %s refers to itself", name(obj))
        }
        return
    }
    let mutable err = check.new_error(INVALID_DECL_CYCLE)
    if tname != nil {
        err.addf(obj, "invalid recursive type %s", name(obj))
    } else {
        err.addf(obj, "invalid cycle in declaration of %s", name(obj))
    }
    for i in 0..<cycle.length() {
        let next = cycle[(start + i + 1) % cycle.length()]
        err.addf(obj, "%s refers to %s", name(obj), name(next))
        obj = next
    }
    err.report()
}

// first_in_src reports the index of the object with the "smallest"
// source position in path. path must not be empty.
function first_in_src(path: [Object]) -> integer {
    let mutable fst = 0
    let mutable pos = path[0].pos()
    for (i, t) in path[1..] {
        if cmp_pos(t.pos(), pos) < 0 {
            (fst, pos) = (i + 1, t.pos())
        }
    }
    return fst
}

interface Decl {
    private function node() -> ast::Node
}

struct ImportDecl {
    spec: &ast::ImportSpec,
}

struct ConstDecl {
    spec: &ast::ValueSpec,
    iota: integer,
    typ: ast::Expr,
    init: [ast::Expr],
    inherited: boolean,
}

struct VarDecl {
    spec: &ast::ValueSpec,
}

struct TypeDecl {
    spec: &ast::TypeSpec,
}

struct FuncDecl {
    decl: &ast::FuncDecl,
}

function (d: ImportDecl).node() -> ast::Node {
    return d.spec
}

function (d: ConstDecl).node() -> ast::Node {
    return d.spec
}

function (d: VarDecl).node() -> ast::Node {
    return d.spec
}

function (d: TypeDecl).node() -> ast::Node {
    return d.spec
}

function (d: FuncDecl).node() -> ast::Node {
    return d.decl
}

function (mutable check: &Checker).walk_decls(decls: [ast::Decl], f: (Decl) -> unit) {
    for d in decls {
        check.walk_decl(d, f)
    }
}

function (mutable check: &Checker).walk_decl(d: ast::Decl, f: (Decl) -> unit) {
    {
        let d = d
        when d is {
            &ast::BadDecl => {
            }
            &ast::GenDecl as d => {
                let mutable last: &ast::ValueSpec = nil
                for (iota, s) in d.specs {
                    {
                        let s = s
                        when s is {
                            &ast::ImportSpec as s => {
                                f(ImportDecl { spec: s })
                            }
                            &ast::ValueSpec as s => {
                                when d.tok is {
                                    token::CONST => {
                                        let mutable inherited = true
                                        when {
                                            s.type != nil or s.values.length() > 0 => {
                                                last = s
                                                inherited = false
                                            }
                                            last == nil => {
                                                last = &ast::ValueSpec {}
                                                inherited = false
                                            }
                                        }
                                        check.arity_match(s, last)
                                        f(ConstDecl { spec: s, iota: iota, typ: last.type, init: last.values, inherited: inherited })
                                    }
                                    token::VAR => {
                                        check.arity_match(s, nil)
                                        f(VarDecl { spec: s })
                                    }
                                    _ => {
                                        check.errorf(s, INVALID_SYNTAX_TREE, "invalid token %s", d.tok)
                                    }
                                }
                            }
                            &ast::TypeSpec as s => {
                                f(TypeDecl { spec: s })
                            }
                            _ => {
                                check.errorf(s, INVALID_SYNTAX_TREE, "unknown ast.Spec node %T", s)
                            }
                        }
                    }
                }
            }
            &ast::FuncDecl as d => {
                f(FuncDecl { decl: d })
            }
            _ => {
                check.errorf(d, INVALID_SYNTAX_TREE, "unknown ast.Decl node %T", d)
            }
        }
    }
}

function (mutable check: &Checker).const_decl(mutable obj: &Const, typ_1: ast::Expr, init: ast::Expr, inherited: boolean) {
    assert(obj.object.typ == nil)
    defer function(iota: constant::Value, errpos: Positioner) {
        check.environment.iota = iota
        check.environment.errpos = errpos
    }(check.environment.iota, check.environment.errpos)
    check.environment.iota = obj.val_field
    check.environment.errpos = nil
    obj.val_field = constant::make_unknown()
    if typ_1 != nil {
        let t = check.typ(typ_1)
        if not is_const_type(t) {
            if is_valid(t.underlying()) {
                check.errorf(typ_1, INVALID_CONST_TYPE, "invalid constant type %s", t)
            }
            obj.object.typ = typ[INVALID]
            return
        }
        obj.object.typ = t
    }
    let mutable x = Operand {}
    if init != nil {
        if inherited {
            check.environment.errpos = obj.object.pos_field as AtPos
        }
        check.expr(nil, &x, init)
    }
    check.init_const(obj, &x)
}

function (mutable check: &Checker).var_decl(mutable obj: &Var, lhs: [&Var], typ_1: ast::Expr, init: ast::Expr) {
    assert(obj.object.typ == nil)
    if typ_1 != nil {
        obj.object.typ = check.var_type(typ_1)
    }
    if init == nil {
        if typ_1 == nil {
            obj.object.typ = typ[INVALID]
        }
        return
    }
    if lhs == nil or lhs.length() == 1 {
        assert(lhs == nil or lhs[0] == obj)
        let mutable x = Operand {}
        check.expr(new_target(obj.object.typ, obj.object.name_field), &x, init)
        check.init_var(obj, &x, "variable declaration")
        return
    }
    if DEBUG {
        if not slices::contains(lhs, obj) {
            panic("inconsistent lhs")
        }
    }
    if typ_1 != nil {
        for lhs in lhs {
            lhs.object.typ = obj.object.typ
        }
    }
    check.init_vars(lhs, [init], nil)
}

// Checker.is_imported_constraint reports whether typ is an imported type constraint.
function (check: &Checker).is_imported_constraint(typ: Type) -> boolean {
    let mutable named = as_named(typ)
    if named == nil or named.obj_field.object.pkg_field == check.pkg or named.obj_field.object.pkg_field == nil {
        return false
    }
    let (mutable u, _) = try_as<&Interface>(named.underlying())
    return u != nil and not u.is_method_set()
}

function (mutable check: &Checker).type_decl(mutable obj: &TypeName, mutable tdecl: &ast::TypeSpec) {
    assert(obj.object.typ == nil)
    let mutable version_err = false
    let mutable rhs: Type = nil
    check.later(function() {
        {
            let t = as_named(obj.object.typ)
            if t != nil {
                check.valid_type(t)
            }
        }
        _ = not version_err and check.is_imported_constraint(rhs) and check.verify_versionf(tdecl.type, go1_18, "using type constraint %s", rhs)
    }).describef(obj, "validType(%s)", obj.object.name())
    let mutable tparam0: &ast::Field = nil
    if tdecl.type_params.num_fields() > 0 {
        tparam0 = tdecl.type_params.list[0]
    }
    if tdecl.assign.is_valid() {
        if not version_err and tparam0 != nil and not check.verify_versionf(tparam0, go1_23, "generic type alias") {
            version_err = true
        }
        if not version_err and not check.verify_versionf(tdecl.assign as AtPos, go1_9, "type alias") {
            version_err = true
        }
        let mutable alias = check.new_alias(obj, nil)
        defer function() {
            if alias.from_rhs == nil {
                alias.from_rhs = typ[INVALID]
                unalias_inner(alias)
            }
        }()
        if tparam0 != nil {
            check.open_scope(tdecl, "type parameters")
            defer check.close_scope()
            check.collect_type_params(&alias.tparams, tdecl.type_params)
        }
        rhs = check.declared_type(tdecl.type, obj)
        assert(rhs != nil)
        alias.from_rhs = rhs
        {
            let (tpar, ok) = try_as<&TypeParam>(rhs)
            if ok and alias.tparams != nil and slices::index(alias.tparams.list(), tpar) >= 0 {
                check.error(tdecl.type, MISPLACED_TYPE_PARAM, "cannot use type parameter declared in alias declaration as RHS")
                alias.from_rhs = typ[INVALID]
            }
        }
        return
    }
    if not version_err and tparam0 != nil and not check.verify_versionf(tparam0, go1_18, "type parameter") {
        version_err = true
    }
    let mutable named = check.new_named(obj, nil, nil)
    if tdecl.type_params != nil {
        check.open_scope(tdecl, "type parameters")
        defer check.close_scope()
        check.collect_type_params(&named.tparams, tdecl.type_params)
    }
    rhs = check.declared_type(tdecl.type, obj)
    assert(rhs != nil)
    named.from_rhs = rhs
    if is_type_param(rhs) {
        check.error(tdecl.type, MISPLACED_TYPE_PARAM, "cannot use a type parameter as RHS in type declaration")
        named.from_rhs = typ[INVALID]
    }
}

function (mutable check: &Checker).collect_type_params(mutable dst: &&TypeParamList, mutable list: &ast::FieldList) {
    let mutable tparams: [&TypeParam] = nil
    let scope_pos = list.pos()
    for f in list.list {
        for name in f.names {
            tparams = tparams.appending(check.declare_type_param(name, scope_pos))
        }
    }
    *dst = bind_t_params(tparams)
    assert(not check.environment.in_t_param_list)
    check.environment.in_t_param_list = true
    defer function() {
        check.environment.in_t_param_list = false
    }()
    let mutable index = 0
    for f in list.list {
        let mutable bound: Type = nil
        if f.type != nil {
            bound = check.bound(f.type)
            if is_type_param(bound) {
                check.error(f.type, MISPLACED_TYPE_PARAM, "cannot use a type parameter as constraint")
                bound = typ[INVALID]
            }
        } else {
            bound = typ[INVALID]
        }
        for i in 0..<f.names.length() {
            tparams[index + i].bound = bound
        }
        index += f.names.length()
    }
}

function (mutable check: &Checker).bound(mutable x: ast::Expr) -> Type {
    let mutable wrap = false
    when x is {
        &ast::UnaryExpr as op => {
            wrap = op.op == token::TILDE
        }
        &ast::BinaryExpr as op => {
            wrap = op.op == token::OR
        }
    }
    if wrap {
        x = &ast::InterfaceType { methods: &ast::FieldList { list: [&ast::Field { type: x }] } }
        let t = check.typ(x)
        {
            let (mutable t, _) = try_as<&Interface>(t)
            if t != nil {
                t.implicit = true
            }
        }
        return t
    }
    return check.typ(x)
}

function (mutable check: &Checker).declare_type_param(mutable name: &ast::Ident, scope_pos: token::Pos) -> &TypeParam {
    let tname = new_type_name(name.pos(), check.pkg, name.name, nil)
    let tpar = check.new_type_param(tname, typ[INVALID])
    check.declare(check.environment.scope, name, tname, scope_pos)
    return tpar
}

function (mutable check: &Checker).collect_methods(mutable obj: &TypeName) {
    let methods = check.methods[obj]
    if methods == nil {
        return
    }
    check.methods.remove(obj)
    assert(not check.obj_map[obj].tdecl.assign.is_valid())
    let mutable mset: Objset = nil
    let mutable base = as_named(obj.object.typ)
    if base != nil {
        assert(base.type_args().len() == 0)
        check.later(function() {
            check.check_field_uniqueness(base)
        }).describef(obj, "verifying field uniqueness for %v", base)
        {
            let mutable i = 0
            while i < base.num_methods() {
                let m = base.method(i)
                assert(m.object.name_field != "_")
                assert(mset.insert(m) == nil)
                i += 1
            }
        }
    }
    for m in methods {
        assert(m.object.name_field != "_")
        {
            let alt = mset.insert(m)
            if alt != nil {
                if alt.pos().is_valid() {
                    check.errorf(m, DUPLICATE_METHOD, "method %s.%s already declared at %v", obj.object.name(), m.object.name_field, alt.pos())
                } else {
                    check.errorf(m, DUPLICATE_METHOD, "method %s.%s already declared", obj.object.name(), m.object.name_field)
                }
                continue
            }
        }
        if base != nil {
            base.add_method(m)
        }
    }
}

function (mutable check: &Checker).check_field_uniqueness(mutable base: &Named) {
    {
        let (t, _) = try_as<&Struct>(base.underlying())
        if t != nil {
            let mutable mset: Objset = nil
            {
                let mutable i = 0
                while i < base.num_methods() {
                    let m = base.method(i)
                    assert(m.object.name_field != "_")
                    assert(mset.insert(m) == nil)
                    i += 1
                }
            }
            for fld in t.fields_field {
                if fld.object.name_field != "_" {
                    {
                        let alt = mset.insert(fld)
                        if alt != nil {
                            _ = assert_as<&Func>(alt)
                            let mutable err = check.new_error(DUPLICATE_FIELD_AND_METHOD)
                            err.addf(alt, "field and method with the same name %s", fld.object.name_field)
                            err.add_alt_decl(fld)
                            err.report()
                        }
                    }
                }
            }
        }
    }
}

function (mutable check: &Checker).func_decl(mutable obj: &Func, decl: &DeclInfo) {
    assert(obj.object.typ == nil)
    assert(check.environment.iota == nil)
    let mutable sig = &Signature {}
    obj.object.typ = sig
    let mutable fdecl = decl.fdecl
    check.func_type(sig, fdecl.recv, fdecl.type)
    sig.scope.pos_field = fdecl.pos()
    sig.scope.end_field = fdecl.end()
    if fdecl.type.type_params.num_fields() > 0 and fdecl.body == nil {
        check.soft_errorf(fdecl.name, BAD_DECL, "generic function is missing function body")
    }
    if not check.conf.ignore_func_bodies and fdecl.body != nil {
        check.later(function() {
            check.func_body(decl, obj.object.name_field, sig, fdecl.body, nil)
        }).describef(obj, "func %s", obj.object.name_field)
    }
}

function (mutable check: &Checker).decl_stmt(d: ast::Decl) {
    let pkg = check.pkg
    check.walk_decl(d, function(d: Decl) {
        {
            let d = d
            when d is {
                ConstDecl as d => {
                    let top = check.delayed.length()
                    let mutable lhs = ([&Const])::with_length(d.spec.names.length())
                    for (i, name) in d.spec.names {
                        let obj = new_const(name.pos(), pkg, name.name, nil, constant::make_int64(d.iota as int64))
                        lhs[i] = obj
                        let mutable init: ast::Expr = nil
                        if i < d.init.length() {
                            init = d.init[i]
                        }
                        check.const_decl(obj, d.typ, init, d.inherited)
                    }
                    check.process_delayed(top)
                    let scope_pos = d.spec.end()
                    for (i, name) in d.spec.names {
                        check.declare(check.environment.scope, name, lhs[i], scope_pos)
                    }
                }
                VarDecl as d => {
                    let top = check.delayed.length()
                    let mutable lhs0 = ([&Var])::with_length(d.spec.names.length())
                    for (i, name) in d.spec.names {
                        lhs0[i] = new_var_inner(LOCAL_VAR, name.pos(), pkg, name.name, nil)
                    }
                    for (i, obj) in lhs0 {
                        let mutable lhs: [&Var] = nil
                        let mutable init: ast::Expr = nil
                        when d.spec.values.length() is {
                            d.spec.names.length() => {
                                init = d.spec.values[i]
                            }
                            1 => {
                                lhs = lhs0
                                init = d.spec.values[0]
                            }
                            _ => {
                                if i < d.spec.values.length() {
                                    init = d.spec.values[i]
                                }
                            }
                        }
                        check.var_decl(obj, lhs, d.spec.type, init)
                        if d.spec.values.length() == 1 {
                            if DEBUG {
                                for obj in lhs0 {
                                    assert(obj.object.typ != nil)
                                }
                            }
                            break
                        }
                    }
                    check.process_delayed(top)
                    let scope_pos = d.spec.end()
                    for (i, name) in d.spec.names {
                        check.declare(check.environment.scope, name, lhs0[i], scope_pos)
                    }
                }
                TypeDecl as d => {
                    let obj = new_type_name(d.spec.name.pos(), pkg, d.spec.name.name, nil)
                    let scope_pos = d.spec.name.pos()
                    check.declare(check.environment.scope, d.spec.name, obj, scope_pos)
                    check.push(obj)
                    check.type_decl(obj, d.spec)
                    check.pop()
                }
                _ => {
                    check.errorf(d.node(), INVALID_SYNTAX_TREE, "unknown ast.Decl node %T", d.node())
                }
            }
        }
    })
}

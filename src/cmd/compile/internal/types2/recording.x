// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements recording of type information
// in the types2.Info maps.

// Translated from go1.27.5 src/cmd/compile/internal/types2/recording.go
module types2

import cmd.compile.internal.syntax
import go.constant

function (mutable check: &Checker).record(mutable x: &Operand) {
    let mutable typ_1: Type = nil
    let mutable val: constant::Value = nil
    when x.mode() is {
        INVALID_inner => {
            typ_1 = typ[INVALID]
        }
        NOVALUE => {
            typ_1 = nil as &Tuple
        }
        CONSTANT_ => {
            typ_1 = x.typ()
            val = x.val
        }
        _ => {
            typ_1 = x.typ()
        }
    }
    assert(x.expr != nil and typ_1 != nil)
    if is_untyped(typ_1) {
        check.remember_untyped(x.expr, false, x.mode(), assert_as<&Basic>(typ_1), val)
    } else {
        check.record_type_and_value(x.expr, x.mode(), typ_1, val)
    }
}

function (mutable check: &Checker).record_untyped() {
    if not DEBUG and not check.info.record_types() {
        return
    }
    for (x, info) in check.untyped {
        if DEBUG and is_typed(info.typ) {
            check.dump("%v: %s (type %s) is typed", at_pos(x), x, info.typ)
            panic("unreachable")
        }
        check.record_type_and_value(x, info.mode, info.typ, info.val)
    }
}

function (mutable check: &Checker).record_type_and_value(x: syntax::Expr, mode: OperandMode, typ: Type, val: constant::Value) {
    assert(x != nil)
    assert(typ != nil)
    if mode == INVALID_inner {
        return
    }
    if mode == CONSTANT_ {
        assert(val != nil)
        assert(not is_valid(typ) or all_basic(typ, IS_CONST_TYPE))
    }
    {
        let mutable m = check.info.types
        if m != nil {
            m[x] = TypeAndValue { mode: mode, type: typ, value: val }
        }
    }
    check.record_type_and_value_in_syntax(x, mode, typ, val)
}

function (mutable check: &Checker).record_builtin_type(mutable f: syntax::Expr, sig: &Signature) {
    loop {
        check.record_type_and_value(f, BUILTIN, sig, nil)
        when f is {
            &syntax::Name | &syntax::SelectorExpr => {
                return
            }
            &syntax::ParenExpr as p => {
                f = p.x
            }
            _ => {
                panic("unreachable")
            }
        }
    }
}

// Checker.record_comma_ok_types updates recorded types to reflect that x is used in a commaOk context
// (and therefore has tuple type).
function (mutable check: &Checker).record_comma_ok_types(mutable x: syntax::Expr, mutable a: [&Operand]) {
    assert(x != nil)
    assert(a.length() == 2)
    if a[0].mode() == INVALID_inner {
        return
    }
    let t0 = a[0].typ()
    let t1 = a[1].typ()
    assert(is_typed(t0) and is_typed(t1) and (all_boolean(t1) or t1 == universe_error))
    {
        let mutable m = check.info.types
        if m != nil {
            loop {
                let mutable tv = m[x]
                assert(tv.type != nil)
                let pos = x.pos()
                tv.type = new_tuple(new_var_inner(LOCAL_VAR, pos, check.pkg, "", t0), new_var_inner(LOCAL_VAR, pos, check.pkg, "", t1))
                m[x] = tv
                let (p, _) = try_as<&syntax::ParenExpr>(x)
                if p == nil {
                    break
                }
                x = p.x
            }
        }
    }
    check.record_comma_ok_types_in_syntax(x, t0, t1)
}

// Checker.record_instance records instantiation information into check.Info, if the
// Instances map is non-nil. The given expr must be an ident, selector, or
// index (list) expr with ident or selector operand.
// TODO(rfindley): the expr parameter is fragile. See if we can access the
// instantiated identifier in some other way.
function (check: &Checker).record_instance(expr: syntax::Expr, targs: [Type], typ: Type) {
    let ident = instantiated_ident(expr)
    assert(ident != nil)
    assert(typ != nil)
    {
        let mutable m = check.info.instances
        if m != nil {
            {
                let (sig, _) = try_as<&Signature>(typ)
                if sig != nil and sig.recvold != nil {
                    let mutable copy = *sig
                    copy.recvold = nil
                    if sig.recvold == method_expr_sentinel {
                        let mutable pars = *copy.params_field
                        copy.recv_field = pars.vars[0]
                        pars.vars = pars.vars[1..]
                        copy.params_field = &pars
                        m[ident] = Instance { type_args: new_type_list(targs), type: &copy }
                        return
                    }
                    copy.recv_field = sig.recvold
                    m[ident] = Instance { type_args: new_type_list(targs), type: &copy }
                    return
                }
            }
            m[ident] = Instance { type_args: new_type_list(targs), type: typ }
        }
    }
}

function (check: &Checker).record_def(id: &syntax::Name, obj: Object) {
    assert(id != nil)
    {
        let mutable m = check.info.defs
        if m != nil {
            m[id] = obj
        }
    }
}

function (check: &Checker).record_use(id: &syntax::Name, obj: Object) {
    assert(id != nil)
    assert(obj != nil)
    {
        let mutable m = check.info.uses
        if m != nil {
            m[id] = obj
        }
    }
}

function (check: &Checker).record_implicit(node: syntax::Node, obj: Object) {
    assert(node != nil)
    assert(obj != nil)
    {
        let mutable m = check.info.implicits
        if m != nil {
            m[node] = obj
        }
    }
}

function (mutable check: &Checker).record_selection(x: &syntax::SelectorExpr, kind: SelectionKind, recv: Type, obj: Object, index: [integer], indirect: boolean) {
    assert(obj != nil and (recv == nil or index.length() > 0))
    check.record_use(x.sel, obj)
    {
        let mutable m = check.info.selections
        if m != nil {
            m[x] = &Selection { kind_field: kind, recv_field: recv, obj_field: obj, index_field: index, indirect_field: indirect }
        }
    }
}

function (check: &Checker).record_scope(node: syntax::Node, scope: &Scope) {
    assert(node != nil)
    assert(scope != nil)
    {
        let mutable m = check.info.scopes
        if m != nil {
            m[node] = scope
        }
    }
}

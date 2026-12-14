// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package devirtualize implements two "devirtualization" optimization passes:
//
//   - "Static" devirtualization which replaces interface method calls with
//     direct concrete-type method calls where possible.
//   - "Profile-guided" devirtualization which replaces indirect calls with a
//     conditional direct call to the hottest concrete callee from a profile, as
//     well as a fallback using the original indirect call.

// Translated from go1.27.5 src/cmd/compile/internal/devirtualize/devirtualize.go
module devirtualize

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types

const GO126_IMPROVED_CONCRETE_TYPE_ANALYSIS = true

// static_call devirtualizes the given call if possible when the concrete callee
// is available statically.
export function static_call(s: &State, mutable call: &ir::CallExpr) {
    if call.go_defer {
        return
    }
    if call.mini_expr.mini_node.op() != ir::OCALLINTER {
        return
    }
    let mutable sel = assert_as<&ir::SelectorExpr>(call.fun)
    let mutable typ: &types::Type = nil
    if GO126_IMPROVED_CONCRETE_TYPE_ANALYSIS {
        typ = concrete_type(s, sel.x)
        if typ == nil {
            return
        }
        if not typecheck::implements(typ, sel.x.type()) {
            return
        }
    } else {
        let r = ir::static_value(sel.x)
        if r.op() != ir::OCONVIFACE {
            return
        }
        let recv = assert_as<&ir::ConvExpr>(r)
        typ = recv.x.type()
        if typ.is_interface() {
            return
        }
    }
    if typ.is_shape() {
        return
    }
    if typ.has_shape() {
        if base::flag.lower_m != 0 {
            base::warnf_at(call.mini_expr.mini_node.pos(), "cannot devirtualize %v: shaped receiver %v", call, typ)
        }
        return
    }
    if sel.x.type().has_shape() {
        if base::flag.lower_m != 0 {
            base::warnf_at(call.mini_expr.mini_node.pos(), "cannot devirtualize %v: shaped interface %v", call, sel.x.type())
        }
        return
    }
    let mutable dt = ir::new_type_assert_expr(sel.mini_expr.mini_node.pos(), sel.x, typ)
    if GO126_IMPROVED_CONCRETE_TYPE_ANALYSIS {
        dt.use_nil_panic = true
        dt.mini_expr.mini_node.set_pos(call.mini_expr.mini_node.pos())
    }
    let mutable x = typecheck::x_dot_method(sel.mini_expr.mini_node.pos(), dt, sel.sel, true)
    when x.mini_expr.mini_node.op() is {
        ir::ODOTMETH => {
            if base::flag.lower_m != 0 {
                base::warnf_at(call.mini_expr.mini_node.pos(), "devirtualizing %v to %v", sel, typ)
            }
            call.set_op(ir::OCALLMETH)
            call.fun = x
        }
        ir::ODOTINTER => {
            if base::flag.lower_m != 0 {
                base::warnf_at(call.mini_expr.mini_node.pos(), "partially devirtualizing %v to %v", sel, typ)
            }
            call.set_op(ir::OCALLINTER)
            call.fun = x
        }
        _ => {
            base::fatalf_at(call.mini_expr.mini_node.pos(), "failed to devirtualize %v (%v)", x, x.mini_expr.mini_node.op())
        }
    }
    types::check_size(x.mini_expr.type())
    {
        let mutable ft = x.mini_expr.type()
        when ft.num_results() is {
            0 => {
            }
            1 => {
                call.mini_expr.set_type(ft.result(0).type)
            }
            _ => {
                call.mini_expr.set_type(ft.results_tuple())
            }
        }
    }
    typecheck::fix_method_call(call)
}

const CONCRETE_TYPE_DEBUG = false

// concrete_type determines the concrete type of n, following OCONVIFACEs and type asserts.
// Returns nil when the concrete type could not be determined, or when there are multiple
// (different) types assigned to an interface.
function concrete_type(s: &State, n: ir::Node) -> &types::Type {
    let mutable typ: &types::Type = nil
    if CONCRETE_TYPE_DEBUG {
        base::warn("concreteType(%v) - analyzing", n)
        defer function() {
            let mutable t = typ.string()
            if typ == nil {
                t = "<nil> (unknown static type)"
            }
            base::warn("concreteType(%v) -> %v", n, t)
        }()
    }
    typ = concrete_type1(s, n, ({&ir::Name: struct {}})::new())
    if typ == &no_type {
        return nil
    }
    if typ != nil and typ.is_interface() {
        base::fatalf_at(n.pos(), "typ.IsInterface() = true; want = false; typ = %v", typ)
    }
    return typ
}

// no_type is a sentinel value returned by `concrete_type1`.
let mutable no_type = types::Type {}

// concrete_type1 analyzes the node n and returns its concrete type if it is statically known.
// Otherwise, it returns a nil Type, indicating that a concrete type was not determined.
// When n is known to be statically nil or a self-assignment is detected, it returns a sentinel `no_type` type instead.
function concrete_type1(mutable s: &State, mutable n: ir::Node, mutable seen: {&ir::Name: struct {}}) -> &types::Type {
    let mutable out_t: &types::Type = nil
    let nn = n
    if CONCRETE_TYPE_DEBUG {
        defer function() {
            let mutable t = "&noType"
            if out_t != &no_type {
                t = out_t.string()
            }
            if out_t == nil {
                t = "<nil> (unknown static type)"
            }
            base::warn("concreteType1(%v) -> %v", nn, t)
        }()
    }
    loop {
        if CONCRETE_TYPE_DEBUG {
            base::warn("concreteType1(%v): analyzing %v", nn, n)
        }
        if not n.type().is_interface() {
            return n.type()
        }
        when n is {
            &ir::ConvExpr as n1 => {
                if n1.mini_expr.mini_node.op() == ir::OCONVNOP {
                    if not n1.mini_expr.type().is_interface() or not types::identical(n1.mini_expr.type().underlying(), n1.x.type().underlying()) {
                        base::fatalf_at(n1.mini_expr.mini_node.pos(), "not identical/interface types found n1.Type = %v; n1.X.Type = %v", n1.mini_expr.type(), n1.x.type())
                    }
                    n = n1.x
                    continue
                }
                if n1.mini_expr.mini_node.op() == ir::OCONVIFACE {
                    n = n1.x
                    continue
                }
            }
            &ir::InlinedCallExpr as n1 => {
                if n1.mini_expr.mini_node.op() == ir::OINLCALL {
                    n = n1.single_result()
                    continue
                }
            }
            &ir::ParenExpr as n1 => {
                n = n1.x
                continue
            }
            &ir::TypeAssertExpr as n1 => {
                n = n1.x
                continue
            }
        }
        break
    }
    if n.op() != ir::ONAME {
        return nil
    }
    let mutable name = (assert_as<&ir::Name>(n)).canonical()
    if name.class != ir::PAUTO {
        return nil
    }
    if name.mini_expr.mini_node.op() != ir::ONAME {
        base::fatalf_at(name.mini_expr.mini_node.pos(), "name.Op = %v; want = ONAME", n.op())
    }
    if name.curfn == nil {
        base::fatalf_at(name.mini_expr.mini_node.pos(), "name.Curfn = nil; want not nil")
    }
    if name.addrtaken() {
        return nil
    }
    {
        let (_, ok) = seen[name]
        if ok {
            return &no_type
        }
    }
    seen[name] = struct {}
    if CONCRETE_TYPE_DEBUG {
        base::warn("concreteType1(%v): analyzing assignments to %v", nn, name)
    }
    let mutable typ: &types::Type = nil
    for v in s.assignments(name) {
        let mutable t: &types::Type = nil
        when v is {
            &types::Type as v => {
                t = v
            }
            ir::Node as v => {
                t = concrete_type1(s, v, seen)
                if t == &no_type {
                    continue
                }
            }
        }
        if t == nil {
            return nil
        }
        if typ != nil and typ != t {
            return nil
        }
        typ = t
    }
    if typ == nil {
        return &no_type
    }
    return typ
}

// Assignment can be one of:
// - nil - assignment from an interface type.
// - *types.Type - assignment from a concrete type (non-interface).
// - ir.Node - assignment from an ir.Node.
// In most cases assignment should be an `ir::Node`, but in cases where we
// do not follow the data-flow, we return either a concrete type (*types.Type) or a nil.
// For example in range over a slice, if the slice elem is of an interface type, then we return
// a nil, otherwise the elem's concrete type (We do so because we do not analyze assignment to the
// slice being ranged-over).
type Assignment = any

// State holds precomputed state for use in `static_call`.
export struct State {
    iface_assignments: {&ir::Name: [Assignment]},
    iface_call_expr_assigns: {&ir::CallExpr: [IfaceAssignRef]},
    analyzed_funcs: {&ir::Func: struct {}},
}

struct IfaceAssignRef {
    name: &ir::Name,
    assignment_index: integer,
    return_index: integer,
}

// State.inlined_call updates the `State` to take into account a newly inlined call.
export function (mutable s: &State).inlined_call(fun: &ir::Func, orig_call: &ir::CallExpr, mutable inlined_call: &ir::InlinedCallExpr) {
    {
        let (_, ok) = s.analyzed_funcs[fun]
        if not ok {
            return
        }
    }
    s.analyze(inlined_call.mini_expr.init())
    s.analyze(inlined_call.body)
    let (refs, ok) = s.iface_call_expr_assigns[orig_call]
    if not ok {
        return
    }
    s.iface_call_expr_assigns.remove(orig_call)
    for ref in refs {
        let mutable vt = &s.iface_assignments[ref.name][ref.assignment_index]
        if *vt != nil {
            base::fatalf("unexpected non-nil assignment")
        }
        if CONCRETE_TYPE_DEBUG {
            base::warn("InlinedCall(%v, %v): replacing interface node in (%v,%v) to %v (typ %v)", orig_call, inlined_call, ref.name, ref.assignment_index, inlined_call.return_vars[ref.return_index], inlined_call.return_vars[ref.return_index].type())
        }
        *vt = inlined_call.return_vars[ref.return_index]
    }
}

// State.assignments returns all assignments to n.
function (mutable s: &State).assignments(mutable n: &ir::Name) -> [Assignment] {
    let mutable fun = n.curfn
    if fun == nil {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "n.Curfn = <nil>")
    }
    if n.class != ir::PAUTO {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "n.Class = %v; want = PAUTO", n.class)
    }
    if not n.mini_expr.type().is_interface() {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "name passed to assignments is not of an interface type: %v", n.mini_expr.type())
    }
    {
        let (_, ok) = s.analyzed_funcs[fun]
        if not ok {
            if CONCRETE_TYPE_DEBUG {
                base::warn("assignments(): analyzing assignments in %v func", fun)
            }
            if s.analyzed_funcs == nil {
                s.iface_assignments = ({&ir::Name: [Assignment]})::new()
                s.iface_call_expr_assigns = ({&ir::CallExpr: [IfaceAssignRef]})::new()
                s.analyzed_funcs = ({&ir::Func: struct {}})::new()
            }
            s.analyzed_funcs[fun] = struct {}
            s.analyze(fun.mini_node.init())
            s.analyze(fun.body)
        }
    }
    return s.iface_assignments[n]
}

// State.analyze analyzes every assignment to interface variables in nodes, updating `State`.
function (mutable s: &State).analyze(nodes: ir::Nodes) {
    let assign = function(name: ir::Node, mutable assignment: Assignment) -> (&ir::Name, integer) {
        if name == nil or name.op() != ir::ONAME or ir::is_blank(name) {
            return (nil, -1)
        }
        let (mutable n, ok) = try_as<&ir::Name>(ir::outer_value(name))
        if not ok or n.curfn == nil {
            return (nil, -1)
        }
        if not n.mini_expr.type().is_interface() {
            return (nil, -1)
        }
        n = n.canonical()
        if n.mini_expr.mini_node.op() != ir::ONAME {
            base::fatalf_at(n.mini_expr.mini_node.pos(), "n.Op = %v; want = ONAME", n.mini_expr.mini_node.op())
        }
        if n.class != ir::PAUTO {
            return (nil, -1)
        }
        when assignment is {
            nil => {
            }
            &types::Type as a => {
                if a != nil and a.is_interface() {
                    assignment = nil
                }
            }
            ir::Node as a => {
                if ir::is_nil(a) {
                    return (nil, -1)
                }
            }
            _ => {
                base::fatalf("unexpected type: %v", assignment)
            }
        }
        if CONCRETE_TYPE_DEBUG {
            base::warn("analyze(): assignment found %v = %v", name, assignment)
        }
        s.iface_assignments[n] = s.iface_assignments[n].appending(assignment)
        return (n, s.iface_assignments[n].length() - 1)
    }
    let mutable do: (ir::Node) -> unit = nil
    do = function(n: ir::Node) {
        when n.op() is {
            ir::OAS => {
                let n = assert_as<&ir::AssignStmt>(n)
                {
                    let mutable rhs = n.y
                    if rhs != nil {
                        loop {
                            {
                                let (r, ok) = try_as<&ir::ParenExpr>(rhs)
                                if ok {
                                    rhs = r.x
                                    continue
                                }
                            }
                            break
                        }
                        {
                            let (call, ok) = try_as<&ir::CallExpr>(rhs)
                            if ok and call.fun != nil {
                                let mutable ret_typ = call.fun.type().results()[0].type
                                let (n, idx) = assign(n.x, ret_typ)
                                if n != nil and ret_typ.is_interface() {
                                    s.iface_call_expr_assigns[call] = s.iface_call_expr_assigns[call].appending(IfaceAssignRef { name: n, assignment_index: idx, return_index: 0 })
                                }
                            } else {
                                assign(n.x, rhs)
                            }
                        }
                    }
                }
            }
            ir::OAS2 => {
                let n = assert_as<&ir::AssignListStmt>(n)
                for (i, p) in n.lhs {
                    if n.rhs[i] != nil {
                        assign(p, n.rhs[i])
                    }
                }
            }
            ir::OAS2_DOTTYPE => {
                let mutable n = assert_as<&ir::AssignListStmt>(n)
                if n.rhs[0] == nil {
                    base::fatalf_at(n.mini_stmt.mini_node.pos(), "n.Rhs[0] == nil; n = %v", n)
                }
                assign(n.lhs[0], n.rhs[0])
                assign(n.lhs[1], nil)
            }
            ir::OAS2_MAPR | ir::OAS2_RECV | ir::OSELRECV2 => {
                let mutable n = assert_as<&ir::AssignListStmt>(n)
                if n.rhs[0] == nil {
                    base::fatalf_at(n.mini_stmt.mini_node.pos(), "n.Rhs[0] == nil; n = %v", n)
                }
                assign(n.lhs[0], n.rhs[0].type())
                assign(n.lhs[1], nil)
            }
            ir::OAS2_FUNC => {
                let mutable n = assert_as<&ir::AssignListStmt>(n)
                let mutable rhs = n.rhs[0]
                loop {
                    {
                        let (r, ok) = try_as<&ir::ParenExpr>(rhs)
                        if ok {
                            rhs = r.x
                            continue
                        }
                    }
                    break
                }
                {
                    let (call, ok) = try_as<&ir::CallExpr>(rhs)
                    if ok {
                        for (i, p) in n.lhs {
                            let mutable ret_typ = call.fun.type().results()[i].type
                            let (n, idx) = assign(p, ret_typ)
                            if n != nil and ret_typ.is_interface() {
                                s.iface_call_expr_assigns[call] = s.iface_call_expr_assigns[call].appending(IfaceAssignRef { name: n, assignment_index: idx, return_index: i })
                            }
                        }
                    } else {
                        {
                            let (call, ok) = try_as<&ir::InlinedCallExpr>(rhs)
                            if ok {
                                for (i, p) in n.lhs {
                                    assign(p, call.return_vars[i])
                                }
                            } else {
                                base::fatalf_at(n.mini_stmt.mini_node.pos(), "unexpected type %T in OAS2FUNC Rhs[0]", call)
                            }
                        }
                    }
                }
            }
            ir::ORANGE => {
                let mutable n = assert_as<&ir::RangeStmt>(n)
                let mutable x_typ = n.x.type()
                if x_typ.is_ptr() and x_typ.elem().is_array() {
                    x_typ = x_typ.elem()
                }
                if x_typ.is_array() or x_typ.is_slice() {
                    assign(n.key, nil)
                    assign(n.value, x_typ.elem())
                } else if x_typ.is_chan() {
                    assign(n.key, x_typ.elem())
                    base::assertf_at(n.value == nil, n.mini_stmt.mini_node.pos(), "n.Value != nil in range over chan")
                } else if x_typ.is_map() {
                    assign(n.key, x_typ.key())
                    assign(n.value, x_typ.elem())
                } else if x_typ.is_integer() or x_typ.is_string() {
                    assign(n.key, nil)
                    assign(n.value, nil)
                } else {
                    base::fatalf_at(n.mini_stmt.mini_node.pos(), "range over unexpected type %v", n.x.type())
                }
            }
            ir::OSWITCH => {
                let n = assert_as<&ir::SwitchStmt>(n)
                {
                    let (guard, ok) = try_as<&ir::TypeSwitchGuard>(n.tag)
                    if ok {
                        for v in n.cases {
                            if v.var == nil {
                                base::assert(guard.tag == nil)
                                continue
                            }
                            assign(v.var, guard.x)
                        }
                    }
                }
            }
            ir::OCLOSURE => {
                let n = assert_as<&ir::ClosureExpr>(n)
                {
                    let (_, ok) = s.analyzed_funcs[n.func]
                    if not ok {
                        s.analyzed_funcs[n.func] = struct {}
                        ir::visit(n.func, do)
                    }
                }
            }
        }
    }
    ir::visit_list(nodes, do)
}

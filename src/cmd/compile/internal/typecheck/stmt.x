// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/stmt.go
module typecheck

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src
import internal.types.errors

export function range_expr_type(mutable t: &types::Type) -> &types::Type {
    if t.is_ptr() and t.elem().is_array() {
        return t.elem()
    }
    return t
}

// type check assignment.
// if this assignment is the definition of a var on the left side,
// fill in the var's type.
function tc_assign(mutable n: &ir::AssignStmt) {
    if base::ENABLE_TRACE and base::flag.lower_t {
        defer trace_print("tcAssign", n)(nil)
    }
    if n.y == nil {
        n.x = assign_expr(n.x)
        return
    }
    let lhs: [ir::Node] = [n.x]
    let rhs: [ir::Node] = [n.y]
    assign(n, lhs, rhs)
    (n.x, n.y) = (lhs[0], rhs[0])
    if not ir::is_blank(n.x) {
        types::check_size(n.x.type())
    }
}

function tc_assign_list(n: &ir::AssignListStmt) {
    if base::ENABLE_TRACE and base::flag.lower_t {
        defer trace_print("tcAssignList", n)(nil)
    }
    assign(n, n.lhs, n.rhs)
}

function assign(stmt: ir::Node, mutable lhs: [ir::Node], mutable rhs: [ir::Node]) {
    let check_lhs = function(i: integer, mutable typ: &types::Type) {
        {
            let n = lhs[i]
            if typ != nil and ir::declared_by(n, stmt) and n.type() == nil {
                base::assertf(typ.kind() == types::TNIL, "unexpected untyped nil")
                n.set_type(default_type(typ))
            }
        }
        if lhs[i].typecheck() == 0 {
            lhs[i] = assign_expr(lhs[i])
        }
        checkassign(lhs[i])
    }
    let assign_type = function(i: integer, typ: &types::Type) {
        check_lhs(i, typ)
        if typ != nil {
            checkassignto(typ, lhs[i])
        }
    }
    let mutable cr = rhs.length()
    if rhs.length() == 1 {
        rhs[0] = typecheck(rhs[0], CTX_EXPR | CTX_MULTI_OK)
        {
            let mutable rtyp = rhs[0].type()
            if rtyp != nil and rtyp.is_func_arg_struct() {
                cr = rtyp.num_fields()
            }
        }
    } else {
        exprs(rhs)
    }
    label 'assign_ok:
    while lhs.length() == 2 and cr == 1 {
        let mutable stmt = assert_as<&ir::AssignListStmt>(stmt)
        let r = rhs[0]
        when r.op() is {
            ir::OINDEXMAP => {
                stmt.set_op(ir::OAS2_MAPR)
            }
            ir::ORECV => {
                stmt.set_op(ir::OAS2_RECV)
            }
            ir::ODOTTYPE => {
                let mutable r = assert_as<&ir::TypeAssertExpr>(r)
                stmt.set_op(ir::OAS2_DOTTYPE)
                r.set_op(ir::ODOTTYPE2)
            }
            ir::ODYNAMICDOTTYPE => {
                let mutable r = assert_as<&ir::DynamicTypeAssertExpr>(r)
                stmt.set_op(ir::OAS2_DOTTYPE)
                r.set_op(ir::ODYNAMICDOTTYPE2)
            }
            _ => {
                break 'assign_ok
            }
        }
        assign_type(0, r.type())
        assign_type(1, types::untyped_bool)
        return
    }
    if lhs.length() != cr {
        {
            let (mutable r, ok) = try_as<&ir::CallExpr>(rhs[0])
            if ok and rhs.length() == 1 {
                if r.mini_expr.type() != nil {
                    base::errorf_at(stmt.pos(), errors::WRONG_ASSIGN_COUNT, "assignment mismatch: %d variable%s but %v returns %d value%s", lhs.length(), plural(lhs.length()), r.fun, cr, plural(cr))
                }
            } else {
                base::errorf_at(stmt.pos(), errors::WRONG_ASSIGN_COUNT, "assignment mismatch: %d variable%s but %v value%s", lhs.length(), plural(lhs.length()), rhs.length(), plural(rhs.length()))
            }
        }
        for i in 0..<lhs.length() {
            check_lhs(i, nil)
        }
        return
    }
    if cr > rhs.length() {
        let mutable stmt = assert_as<&ir::AssignListStmt>(stmt)
        stmt.set_op(ir::OAS2_FUNC)
        let mutable r = assert_as<&ir::CallExpr>(rhs[0])
        let mutable rtyp = r.mini_expr.type()
        let mutable mismatched = false
        let mutable failed = false
        for i in 0..<lhs.length() {
            let result = rtyp.field(i).type
            assign_type(i, result)
            if lhs[i].type() == nil or result == nil {
                failed = true
            } else if lhs[i] != ir::blank_node and not types::identical(lhs[i].type(), result) {
                mismatched = true
            }
        }
        if mismatched and not failed {
            rewrite_multi_value_call(stmt, r)
        }
        return
    }
    for (i, r) in rhs {
        check_lhs(i, r.type())
        if lhs[i].type() != nil {
            rhs[i] = assign_conv(r, lhs[i].type(), "assignment")
        }
    }
}

function plural(n: integer) -> string {
    if n == 1 {
        return ""
    }
    return "s"
}

// tc_check_nil typechecks an OCHECKNIL node.
function tc_check_nil(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    if not n.x.type().is_ptr_shaped() {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "%L is not pointer shaped", n.x)
    }
    return n
}

// tc_for typechecks an OFOR node.
function tc_for(mutable n: &ir::ForStmt) -> ir::Node {
    stmts(n.mini_stmt.init())
    n.cond = expr(n.cond)
    n.cond = default_lit(n.cond, nil)
    if n.cond != nil {
        let mutable t = n.cond.type()
        if t != nil and not t.is_boolean() {
            base::errorf("non-bool %L used as for condition", n.cond)
        }
    }
    n.post = stmt(n.post)
    stmts(n.body)
    return n
}

// tc_go_defer typechecks (normalizes) an OGO/ODEFER statement.
function tc_go_defer(mutable n: &ir::GoDeferStmt) {
    let mutable call = normalize_go_defer_call(n.mini_stmt.mini_node.pos(), n.mini_stmt.mini_node.op(), n.call, n.mini_stmt.ptr_init())
    call.go_defer = true
    n.call = call
}

// normalize_go_defer_call normalizes call into a normal function call
// with no arguments and no results, suitable for use in an OGO/ODEFER
// statement.
// For example, it normalizes:
// f(x, y)
// into:
// x1, y1 := x, y          // added to init
// func() { f(x1, y1) }()  // result
function normalize_go_defer_call(pos: src::XPos, op: ir::Op, call: ir::Node, mutable init: &ir::Nodes) -> &ir::CallExpr {
    init.append(ir::take_init(call)...)
    {
        let (mutable call, ok) = try_as<&ir::CallExpr>(call)
        if ok and call.mini_expr.mini_node.op() == ir::OCALLFUNC {
            {
                let mutable sig = call.fun.type()
                if sig.num_params() + sig.num_results() == 0 {
                    return call
                }
            }
        }
    }
    let mutable wrapper_fn = ir::new_closure_func(pos, pos, op, types::new_signature(nil, nil, nil), ir::cur_func, target, 0)
    wrapper_fn.declare_params(true)
    wrapper_fn.set_wrapper(true)
    let mutable argps: [&ir::Node] = nil
    let mutable visit: (&ir::Node) -> unit = nil
    visit = function(argp: &ir::Node) {
        let arg = *argp
        if arg == nil {
            return
        }
        when arg.op() is {
            ir::OLITERAL | ir::ONIL | ir::OMETHEXPR | ir::ONEW => {
                return
            }
            ir::ONAME => {
                let arg = assert_as<&ir::Name>(arg)
                if arg.class == ir::PFUNC {
                    return
                }
            }
            ir::OADDR => {
                let arg = assert_as<&ir::AddrExpr>(arg)
                if arg.x.op() == ir::OLINKSYMOFFSET {
                    return
                }
            }
            ir::OCONVNOP => {
                let mutable arg = assert_as<&ir::ConvExpr>(arg)
                if arg.mini_expr.type().is_uintptr() and arg.x.type().is_unsafe_ptr() {
                    visit(&arg.x)
                    return
                }
            }
            ir::OARRAYLIT | ir::OSLICELIT | ir::OSTRUCTLIT => {
                let mutable list = (assert_as<&ir::CompLitExpr>(arg)).list
                for (i, el) in list {
                    when el is {
                        &ir::KeyExpr as el => {
                            visit(&el.value)
                        }
                        &ir::StructKeyExpr as el => {
                            visit(&el.value)
                        }
                        _ => {
                            visit(&list[i])
                        }
                    }
                }
                return
            }
        }
        argps = argps.appending(argp)
    }
    let visit_list = function(mutable list: [ir::Node]) {
        for i in 0..<list.length() {
            visit(&list[i])
        }
    }
    when call.op() is {
        ir::OCALLFUNC => {
            let mutable call = assert_as<&ir::CallExpr>(call)
            {
                let wrapped = ir::static_callee_name(call.fun)
                if wrapped != nil {
                    wrapper_fn.wrapped_func = wrapped.func
                }
            }
            visit(&call.fun)
            visit_list(call.args)
        }
        ir::OCALLINTER => {
            let call = assert_as<&ir::CallExpr>(call)
            argps = argps.appending(&(assert_as<&ir::SelectorExpr>(call.fun)).x)
            visit_list(call.args)
        }
        ir::OAPPEND | ir::ODELETE | ir::OPRINT | ir::OPRINTLN | ir::ORECOVER => {
            let mutable call = assert_as<&ir::CallExpr>(call)
            visit_list(call.args)
            visit(&call.r_type)
        }
        ir::OCOPY => {
            let mutable call = assert_as<&ir::BinaryExpr>(call)
            visit(&call.x)
            visit(&call.y)
            visit(&call.r_type)
        }
        ir::OCLEAR | ir::OCLOSE | ir::OPANIC => {
            let mutable call = assert_as<&ir::UnaryExpr>(call)
            visit(&call.x)
        }
        _ => {
            base::fatalf("unexpected call op: %v", call.op())
        }
    }
    if argps.length() != 0 {
        let stmt_pos = base::pos
        let call_pos = base::pos
        let mutable as = ir::new_assign_list_stmt(call_pos, ir::OAS2, ([ir::Node])::with_length(argps.length()), ([ir::Node])::with_length(argps.length()))
        for (i, argp) in argps {
            let arg = *argp
            let mutable pos = call_pos
            if ir::has_unique_pos(arg) {
                pos = arg.pos()
            }
            let mutable tmp = temp_at(pos, ir::cur_func, arg.type())
            init.append(stmt(ir::new_decl(pos, ir::ODCL, tmp)))
            tmp.defn = as
            as.lhs[i] = tmp
            as.rhs[i] = arg
            *argp = ir::new_closure_var(pos, wrapper_fn, tmp)
        }
        init.append(stmt(as))
        if call.op() == ir::OCALLINTER {
            let iface = as.lhs[0]
            init.append(stmt(ir::new_unary_expr(stmt_pos, ir::OCHECKNIL, ir::new_unary_expr(iface.pos(), ir::OITAB, iface))))
        }
    }
    wrapper_fn.body = [call]
    return assert_as<&ir::CallExpr>(call(call.pos(), wrapper_fn.o_closure, nil, false))
}

// tc_if typechecks an OIF node.
function tc_if(mutable n: &ir::IfStmt) -> ir::Node {
    stmts(n.mini_stmt.init())
    n.cond = expr(n.cond)
    n.cond = default_lit(n.cond, nil)
    if n.cond != nil {
        let mutable t = n.cond.type()
        if t != nil and not t.is_boolean() {
            base::errorf("non-bool %L used as if condition", n.cond)
        }
    }
    stmts(n.body)
    stmts(n.else)
    return n
}

// range
function tc_range(mutable n: &ir::RangeStmt) {
    n.x = expr(n.x)
    if n.key != nil {
        if not ir::declared_by(n.key, n) {
            n.key = assign_expr(n.key)
        }
        checkassign(n.key)
    }
    if n.value != nil {
        if not ir::declared_by(n.value, n) {
            n.value = assign_expr(n.value)
        }
        checkassign(n.value)
    }
    n.mini_stmt.mini_node.set_typecheck(1)
    if n.key != nil and n.key.typecheck() == 0 {
        n.key = assign_expr(n.key)
    }
    if n.value != nil and n.value.typecheck() == 0 {
        n.value = assign_expr(n.value)
    }
    stmts(n.body)
}

// tc_return typechecks an ORETURN node.
function tc_return(mutable n: &ir::ReturnStmt) -> ir::Node {
    if ir::cur_func == nil {
        base::fatalf_at(n.mini_stmt.mini_node.pos(), "return outside function")
    }
    typecheckargs(n)
    if n.results.length() != 0 {
        typecheckaste(ir::ORETURN, nil, false, ir::cur_func.type().results(), n.results, function() -> string {
            return "return argument"
        })
    }
    return n
}

// select
function tc_select(mutable sel: &ir::SelectStmt) {
    let mutable def: &ir::CommClause = nil
    let lno = ir::set_pos(sel)
    stmts(sel.mini_stmt.init())
    for ncase in sel.cases {
        if ncase.comm == nil {
            if def != nil {
                base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::DUPLICATE_DEFAULT, "multiple defaults in select (first at %v)", ir::line(def))
            } else {
                def = ncase
            }
        } else {
            let n = stmt(ncase.comm)
            ncase.comm = n
            let oselrecv2 = function(dst: ir::Node, recv: ir::Node, def: boolean) {
                let mutable selrecv = ir::new_assign_list_stmt(n.pos(), ir::OSELRECV2, [dst, ir::blank_node], [recv])
                selrecv.def = def
                selrecv.mini_stmt.mini_node.set_typecheck(1)
                selrecv.mini_stmt.set_init(n.init())
                ncase.comm = selrecv
            }
            when n.op() is {
                ir::OAS => {
                    let mutable n = assert_as<&ir::AssignStmt>(n)
                    {
                        let r = n.y
                        if r.op() == ir::OCONVNOP or r.op() == ir::OCONVIFACE {
                            let mutable r = assert_as<&ir::ConvExpr>(r)
                            if r.implicit() {
                                n.y = r.x
                            }
                        }
                    }
                    if n.y.op() != ir::ORECV {
                        base::errorf_at(n.mini_stmt.mini_node.pos(), errors::INVALID_SELECT_CASE, "select assignment must have receive on right hand side")
                        break
                    }
                    oselrecv2(n.x, n.y, n.def)
                }
                ir::OAS2_RECV => {
                    let mutable n = assert_as<&ir::AssignListStmt>(n)
                    if n.rhs[0].op() != ir::ORECV {
                        base::errorf_at(n.mini_stmt.mini_node.pos(), errors::INVALID_SELECT_CASE, "select assignment must have receive on right hand side")
                        break
                    }
                    n.set_op(ir::OSELRECV2)
                }
                ir::ORECV => {
                    let n = assert_as<&ir::UnaryExpr>(n)
                    oselrecv2(ir::blank_node, n, false)
                }
                ir::OSEND => {
                    break
                }
                _ => {
                    let mutable pos = n.pos()
                    if n.op() == ir::ONAME {
                        pos = ncase.mini_stmt.mini_node.pos()
                    }
                    base::errorf_at(pos, errors::INVALID_SELECT_CASE, "select case must be receive, send or assign recv")
                }
            }
        }
        stmts(ncase.body)
    }
    base::pos = lno
}

// tc_send typechecks an OSEND node.
function tc_send(mutable n: &ir::SendStmt) -> ir::Node {
    n.chan = expr(n.chan)
    n.value = expr(n.value)
    n.chan = default_lit(n.chan, nil)
    let mutable t = n.chan.type()
    if t == nil {
        return n
    }
    if not t.is_chan() {
        base::errorf("invalid operation: %v (send to non-chan type %v)", n, t)
        return n
    }
    if not t.chan_dir().can_send() {
        base::errorf("invalid operation: %v (send to receive-only type %v)", n, t)
        return n
    }
    n.value = assign_conv(n.value, t.elem(), "send")
    if n.value.type() == nil {
        return n
    }
    return n
}

// tc_switch typechecks a switch statement.
function tc_switch(mutable n: &ir::SwitchStmt) {
    stmts(n.mini_stmt.init())
    if n.tag != nil and n.tag.op() == ir::OTYPESW {
        tc_switch_type(n)
    } else {
        tc_switch_expr(n)
    }
}

function tc_switch_expr(mutable n: &ir::SwitchStmt) {
    let mutable t = types::types[types::TBOOL]
    if n.tag != nil {
        n.tag = expr(n.tag)
        n.tag = default_lit(n.tag, nil)
        t = n.tag.type()
    }
    let mutable nilonly: string = ""
    if t != nil {
        when {
            t.is_map() => {
                nilonly = "map"
            }
            t.kind() == types::TFUNC => {
                nilonly = "func"
            }
            t.is_slice() => {
                nilonly = "slice"
            }
            not types::is_comparable(t) => {
                if t.is_struct() {
                    base::errorf_at(n.mini_stmt.mini_node.pos(), errors::INVALID_EXPR_SWITCH, "cannot switch on %L (struct containing %v cannot be compared)", n.tag, types::incomparable_field(t).type)
                } else {
                    base::errorf_at(n.mini_stmt.mini_node.pos(), errors::INVALID_EXPR_SWITCH, "cannot switch on %L", n.tag)
                }
                t = nil
            }
        }
    }
    let mutable def_case: ir::Node = nil
    for ncase in n.cases {
        let mutable ls = ncase.list
        if ls.length() == 0 {
            if def_case != nil {
                base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::DUPLICATE_DEFAULT, "multiple defaults in switch (first at %v)", ir::line(def_case))
            } else {
                def_case = ncase
            }
        }
        for i in 0..<ls.length() {
            ir::set_pos(ncase)
            ls[i] = expr(ls[i])
            ls[i] = default_lit(ls[i], t)
            let n1 = ls[i]
            if t == nil or n1.type() == nil {
                continue
            }
            if nilonly != "" and not ir::is_nil(n1) {
                base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::MISMATCHED_TYPES, "invalid case %v in switch (can only compare %s %v to nil)", n1, nilonly, n.tag)
            } else if t.is_interface() and not n1.type().is_interface() and not types::is_comparable(n1.type()) {
                base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::UNDEFINED_OP, "invalid case %L in switch (incomparable type)", n1)
            } else {
                let (op1, _) = assign_op(n1.type(), t)
                let (op2, _) = assign_op(t, n1.type())
                if op1 == ir::OXXX and op2 == ir::OXXX {
                    if n.tag != nil {
                        base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::MISMATCHED_TYPES, "invalid case %v in switch on %v (mismatched types %v and %v)", n1, n.tag, n1.type(), t)
                    } else {
                        base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::MISMATCHED_TYPES, "invalid case %v in switch (mismatched types %v and bool)", n1, n1.type())
                    }
                }
            }
        }
        stmts(ncase.body)
    }
}

function tc_switch_type(mutable n: &ir::SwitchStmt) {
    let mutable guard = assert_as<&ir::TypeSwitchGuard>(n.tag)
    guard.x = expr(guard.x)
    let mutable t = guard.x.type()
    if t != nil and not t.is_interface() {
        base::errorf_at(n.mini_stmt.mini_node.pos(), errors::INVALID_TYPE_SWITCH, "cannot type switch on non-interface value %L", guard.x)
        t = nil
    }
    {
        let mutable v = guard.tag
        if v != nil and not ir::is_blank(v) and n.cases.length() == 0 {
            base::errorf_at(v.mini_expr.mini_node.pos(), errors::UNUSED_VAR, "%v declared but not used", v.sym())
        }
    }
    let mutable def_case: ir::Node = nil
    let mutable nil_case: ir::Node = nil
    let mutable ts = TypeSet {}
    for ncase in n.cases {
        let mutable ls = ncase.list
        if ls.length() == 0 {
            if def_case != nil {
                base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::DUPLICATE_DEFAULT, "multiple defaults in switch (first at %v)", ir::line(def_case))
            } else {
                def_case = ncase
            }
        }
        for i in 0..<ls.length() {
            ls[i] = typecheck(ls[i], CTX_EXPR | CTX_TYPE)
            let n1 = ls[i]
            if t == nil or n1.type() == nil {
                continue
            }
            if ir::is_nil(n1) {
                if nil_case != nil {
                    base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::DUPLICATE_CASE, "multiple nil cases in type switch (first at %v)", ir::line(nil_case))
                } else {
                    nil_case = ncase
                }
                continue
            }
            if n1.op() == ir::ODYNAMICTYPE {
                continue
            }
            if n1.op() != ir::OTYPE {
                base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::NOT_A_TYPE, "%L is not a type", n1)
                continue
            }
            if not n1.type().is_interface() {
                let why = implements_explain(n1.type(), t)
                if why != "" {
                    base::errorf_at(ncase.mini_stmt.mini_node.pos(), errors::IMPOSSIBLE_ASSERT, "impossible type switch case: %L cannot have dynamic type %v (%s)", guard.x, n1.type(), why)
                }
                continue
            }
            ts.add(ncase.mini_stmt.mini_node.pos(), n1.type())
        }
        if ncase.var != nil {
            let mutable vt = t
            if ls.length() == 1 {
                if ls[0].op() == ir::OTYPE or ls[0].op() == ir::ODYNAMICTYPE {
                    vt = ls[0].type()
                } else if not ir::is_nil(ls[0]) {
                    vt = nil
                }
            }
            let mutable nvar = ncase.var
            nvar.mini_expr.set_type(vt)
            if vt != nil {
                nvar = assert_as<&ir::Name>(assign_expr(nvar))
            } else {
                nvar.mini_expr.mini_node.set_typecheck(1)
            }
            ncase.var = nvar
        }
        stmts(ncase.body)
    }
}

struct TypeSet {
    m: {string: src::XPos},
}

function (mutable s: &TypeSet).add(pos: src::XPos, mutable typ: &types::Type) {
    if s.m == nil {
        s.m = ({string: src::XPos})::new()
    }
    let ls = typ.link_string()
    {
        let (prev, ok) = s.m[ls]
        if ok {
            base::errorf_at(pos, errors::DUPLICATE_CASE, "duplicate case %v in type switch\n\tprevious case at %s", typ, base::fmt_pos(prev))
            return
        }
    }
    s.m[ls] = pos
}

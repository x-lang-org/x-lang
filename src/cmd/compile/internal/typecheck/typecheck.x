// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/typecheck.go
module typecheck

import fmt
import go.constant
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src

export function assign_expr(n: ir::Node) -> ir::Node {
    return typecheck(n, CTX_EXPR | CTX_ASSIGN)
}

export function expr(n: ir::Node) -> ir::Node {
    return typecheck(n, CTX_EXPR)
}

export function stmt(n: ir::Node) -> ir::Node {
    return typecheck(n, CTX_STMT)
}

export function exprs(exprs: [ir::Node]) {
    typecheckslice(exprs, CTX_EXPR)
}

export function stmts(stmts: [ir::Node]) {
    typecheckslice(stmts, CTX_STMT)
}

export function call(pos: src::XPos, callee: ir::Node, args: [ir::Node], dots: boolean) -> ir::Node {
    let mutable call = ir::new_call_expr(pos, ir::OCALL, callee, args)
    call.is_ddd = dots
    return typecheck(call, CTX_STMT | CTX_EXPR)
}

export function callee(n: ir::Node) -> ir::Node {
    return typecheck(n, CTX_EXPR | CTX_CALLEE)
}

let mutable trace_indent: [byte] = nil

function trace_print(title: string, mutable n: ir::Node) -> (&ir::Node) -> unit {
    let indent = trace_indent
    let mutable pos: string = ""
    let mutable op: string = ""
    let mutable tc: uint8 = 0
    if n != nil {
        pos = base::fmt_pos(n.pos())
        op = n.op().string()
        tc = n.typecheck()
    }
    types::skip_size_for_tracing = true
    defer function() {
        types::skip_size_for_tracing = false
    }()
    fmt::printf("%s: %s%s %p %s %v tc=%d\n", pos, indent, title, n, op, n, tc)
    trace_indent = trace_indent.extend(". ")
    return function(np: &ir::Node) {
        trace_indent = trace_indent[..<trace_indent.length() - 2]
        if np != nil {
            n = *np
        }
        let mutable tc: uint8 = 0
        let mutable typ: &types::Type = nil
        if n != nil {
            pos = base::fmt_pos(n.pos())
            op = n.op().string()
            tc = n.typecheck()
            typ = n.type()
        }
        types::skip_size_for_tracing = true
        defer function() {
            types::skip_size_for_tracing = false
        }()
        fmt::printf("%s: %s=> %p %s %v tc=%d type=%L\n", pos, indent, n, op, n, tc, typ)
    }
}

const CTX_STMT = 1

const CTX_EXPR = 2

const CTX_TYPE = 4

const CTX_CALLEE = 8

const CTX_MULTI_OK = 16

const CTX_ASSIGN = 32

function typecheckslice(mutable l: [ir::Node], top: integer) {
    for i in 0..<l.length() {
        l[i] = typecheck(l[i], top)
    }
}

let typekind = [
    "", "int8", "uint8", "int16", "uint16", "int32", "uint32", "int64", "uint64", "int",
    "uint", "uintptr", "complex64", "complex128", "float32", "float64", "bool", "pointer",
    "func", "slice", "array", "struct", "chan", "map", "interface", "", "", "string",
    "unsafe.Pointer", "untyped number", "nil"
]

function typekind_inner(mutable t: &types::Type) -> string {
    if t.is_untyped() {
        return fmt::sprintf("%v", t)
    }
    let et = t.kind()
    if et as integer < typekind.length() {
        let s = typekind[et]
        if s != "" {
            return s
        }
    }
    return fmt::sprintf("etype=%d", et)
}

// typecheck type checks node n.
// The result of typecheck MUST be assigned back to n, e.g.
// n.Left = typecheck(n.Left, top)
function typecheck(mutable n: ir::Node, top: integer) -> ir::Node {
    let mutable res: ir::Node = nil
    if n == nil {
        return nil
    }
    if base::ENABLE_TRACE and base::flag.lower_t {
        defer trace_print("typecheck", n)(&res)
    }
    let lno = ir::set_pos(n)
    defer function() {
        base::pos = lno
    }()
    if n.typecheck() == 1 or n.typecheck() == 3 {
        when n.op() is {
            ir::ONAME => {
                break
            }
            _ => {
                return n
            }
        }
    }
    if n.typecheck() == 2 {
        base::fatalf_at(n.pos(), "typechecking loop")
    }
    n.set_typecheck(2)
    n = typecheck1(n, top)
    n.set_typecheck(1)
    let mutable t = n.type()
    if t != nil and not t.is_func_arg_struct() and n.op() != ir::OTYPE {
        when t.kind() is {
            types::TFUNC | types::TANY | types::TFORW | types::TIDEAL | types::TNIL | types::TBLANK => {
                break
            }
            _ => {
                types::check_size(t)
            }
        }
    }
    return n
}

// indexlit implements typechecking of untyped values as
// array/slice indexes. It is almost equivalent to DefaultLit
// but also accepts untyped numeric values representable as
// value of type int (see also checkmake for comparison).
// The result of indexlit MUST be assigned back to n, e.g.
// n.Left = indexlit(n.Left)
function indexlit(n: ir::Node) -> ir::Node {
    if n != nil and n.type() != nil and n.type().kind() == types::TIDEAL {
        return default_lit(n, types::types[types::TINT])
    }
    return n
}

// typecheck1 should ONLY be called from typecheck.
function typecheck1(mutable n: ir::Node, top: integer) -> ir::Node {
    while n.op() == ir::OPAREN {
        n = (assert_as<&ir::ParenExpr>(n)).x
    }
    when n.op() is {
        ir::ONAME => {
            let mutable n = assert_as<&ir::Name>(n)
            if n.builtin_op != 0 {
                if top & CTX_CALLEE == 0 {
                    base::errorf("use of builtin %v not in function call", n.sym())
                    n.mini_expr.set_type(nil)
                    return n
                }
                return n
            }
            if top & CTX_ASSIGN == 0 {
                if ir::is_blank(n) {
                    base::errorf("cannot use _ as value")
                    n.mini_expr.set_type(nil)
                    return n
                }
                n.set_used(true)
            }
            return n
        }
        ir::ODEREF => {
            let n = assert_as<&ir::StarExpr>(n)
            return tc_star(n, top)
        }
        ir::OASOP => {
            let mutable n = assert_as<&ir::AssignOpStmt>(n)
            (n.x, n.y) = (expr(n.x), expr(n.y))
            checkassign(n.x)
            if n.inc_dec and not okforarith[n.x.type().kind()] {
                base::errorf("invalid operation: %v (non-numeric type %v)", n, n.x.type())
                return n
            }
            when n.as_op is {
                ir::OLSH | ir::ORSH => {
                    (n.x, n.y, _) = tc_shift(n, n.x, n.y)
                }
                ir::OADD | ir::OAND | ir::OANDNOT | ir::ODIV | ir::OMOD | ir::OMUL | ir::OOR | ir::OSUB | ir::OXOR => {
                    (n.x, n.y, _) = tc_arith(n, n.as_op, n.x, n.y)
                }
                _ => {
                    base::fatalf("invalid assign op: %v", n.as_op)
                }
            }
            return n
        }
        ir::OANDAND | ir::OOROR => {
            let mutable n = assert_as<&ir::LogicalExpr>(n)
            (n.x, n.y) = (expr(n.x), expr(n.y))
            if n.x.type() == nil or n.y.type() == nil {
                n.mini_expr.set_type(nil)
                return n
            }
            if not n.x.type().is_boolean() {
                base::errorf("invalid operation: %v (operator %v not defined on %s)", n, n.mini_expr.mini_node.op(), typekind_inner(n.x.type()))
                n.mini_expr.set_type(nil)
                return n
            }
            if not n.y.type().is_boolean() {
                base::errorf("invalid operation: %v (operator %v not defined on %s)", n, n.mini_expr.mini_node.op(), typekind_inner(n.y.type()))
                n.mini_expr.set_type(nil)
                return n
            }
            let (l, r, t) = tc_arith(n, n.mini_expr.mini_node.op(), n.x, n.y)
            (n.x, n.y) = (l, r)
            n.mini_expr.set_type(t)
            return n
        }
        ir::OLSH | ir::ORSH => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            (n.x, n.y) = (expr(n.x), expr(n.y))
            let (l, r, t) = tc_shift(n, n.x, n.y)
            (n.x, n.y) = (l, r)
            n.mini_expr.set_type(t)
            return n
        }
        ir::OEQ | ir::OGE | ir::OGT | ir::OLE | ir::OLT | ir::ONE => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            (n.x, n.y) = (expr(n.x), expr(n.y))
            let (l, r, t) = tc_arith(n, n.mini_expr.mini_node.op(), n.x, n.y)
            if t != nil {
                (n.x, n.y) = (l, r)
                n.mini_expr.set_type(types::untyped_bool)
                (n.x, n.y) = defaultlit2(l, r, true)
            }
            return n
        }
        ir::OADD | ir::OAND | ir::OANDNOT | ir::ODIV | ir::OMOD | ir::OMUL | ir::OOR | ir::OSUB | ir::OXOR => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            (n.x, n.y) = (expr(n.x), expr(n.y))
            let (l, r, mutable t) = tc_arith(n, n.mini_expr.mini_node.op(), n.x, n.y)
            if t != nil and t.kind() == types::TSTRING and n.mini_expr.mini_node.op() == ir::OADD {
                let mutable add: &ir::AddStringExpr = nil
                if l.op() == ir::OADDSTR {
                    add = assert_as<&ir::AddStringExpr>(l)
                    add.mini_expr.mini_node.set_pos(n.mini_expr.mini_node.pos())
                } else {
                    add = ir::new_add_string_expr(n.mini_expr.mini_node.pos(), [l])
                }
                if r.op() == ir::OADDSTR {
                    let mutable r = assert_as<&ir::AddStringExpr>(r)
                    add.list.append(r.list.take()...)
                } else {
                    add.list.append(r)
                }
                add.mini_expr.set_type(t)
                return add
            }
            (n.x, n.y) = (l, r)
            n.mini_expr.set_type(t)
            return n
        }
        ir::OBITNOT | ir::ONEG | ir::ONOT | ir::OPLUS => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_unary_arith(n)
        }
        ir::OCOMPLIT => {
            return tc_comp_lit(assert_as<&ir::CompLitExpr>(n))
        }
        ir::OXDOT | ir::ODOT => {
            let n = assert_as<&ir::SelectorExpr>(n)
            return tc_dot(n, top)
        }
        ir::ODOTTYPE => {
            let n = assert_as<&ir::TypeAssertExpr>(n)
            return tc_dot_type(n)
        }
        ir::OINDEX => {
            let n = assert_as<&ir::IndexExpr>(n)
            return tc_index(n)
        }
        ir::ORECV => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_recv(n)
        }
        ir::OSEND => {
            let n = assert_as<&ir::SendStmt>(n)
            return tc_send(n)
        }
        ir::OSLICEHEADER => {
            let n = assert_as<&ir::SliceHeaderExpr>(n)
            return tc_slice_header(n)
        }
        ir::OSTRINGHEADER => {
            let n = assert_as<&ir::StringHeaderExpr>(n)
            return tc_string_header(n)
        }
        ir::OMAKESLICECOPY => {
            let n = assert_as<&ir::MakeExpr>(n)
            return tc_make_slice_copy(n)
        }
        ir::OSLICE | ir::OSLICE3 => {
            let n = assert_as<&ir::SliceExpr>(n)
            return tc_slice(n)
        }
        ir::OCALL => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_call(n, top)
        }
        ir::OCAP | ir::OLEN => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_len_cap(n)
        }
        ir::OMIN | ir::OMAX => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_min_max(n)
        }
        ir::OREAL | ir::OIMAG => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_real_imag(n)
        }
        ir::OCOMPLEX => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return tc_complex(n)
        }
        ir::OCLEAR => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_clear(n)
        }
        ir::OCLOSE => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_close(n)
        }
        ir::ODELETE => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_delete(n)
        }
        ir::OAPPEND => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_append(n)
        }
        ir::OCOPY => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return tc_copy(n)
        }
        ir::OCONV => {
            let n = assert_as<&ir::ConvExpr>(n)
            return tc_conv(n)
        }
        ir::OMAKE => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_make(n)
        }
        ir::ONEW => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_new(n)
        }
        ir::OPRINT | ir::OPRINTLN => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_print(n)
        }
        ir::OPANIC => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_panic(n)
        }
        ir::ORECOVER => {
            let n = assert_as<&ir::CallExpr>(n)
            return tc_recover(n)
        }
        ir::OUNSAFEADD => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return tc_unsafe_add(n)
        }
        ir::OUNSAFESLICE => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return tc_unsafe_slice(n)
        }
        ir::OUNSAFESLICEDATA => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_unsafe_data(n)
        }
        ir::OUNSAFESTRING => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return tc_unsafe_string(n)
        }
        ir::OUNSAFESTRINGDATA => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_unsafe_data(n)
        }
        ir::OITAB => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_i_tab(n)
        }
        ir::OIDATA => {
            let n = assert_as<&ir::UnaryExpr>(n)
            base::fatalf("cannot typecheck interface data %v", n)
            panic("unreachable")
        }
        ir::OSPTR => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_s_ptr(n)
        }
        ir::OCFUNC => {
            let mutable n = assert_as<&ir::UnaryExpr>(n)
            n.x = expr(n.x)
            n.mini_expr.set_type(types::types[types::TUINTPTR])
            return n
        }
        ir::OGETCALLERSP => {
            let mutable n = assert_as<&ir::CallExpr>(n)
            if n.args.length() != 0 {
                base::fatalf_at(n.mini_expr.mini_node.pos(), "unexpected arguments: %v", n)
            }
            n.mini_expr.set_type(types::types[types::TUINTPTR])
            return n
        }
        ir::OCONVNOP => {
            let mutable n = assert_as<&ir::ConvExpr>(n)
            n.x = expr(n.x)
            return n
        }
        ir::OAS => {
            let n = assert_as<&ir::AssignStmt>(n)
            tc_assign(n)
            if n.x.op() == ir::ONAME and ir::is_auto_tmp(n.x) {
                n.x.name().defn = n
            }
            return n
        }
        ir::OAS2 => {
            tc_assign_list(assert_as<&ir::AssignListStmt>(n))
            return n
        }
        ir::OBREAK | ir::OCONTINUE | ir::ODCL | ir::OGOTO | ir::OFALL => {
            return n
        }
        ir::OBLOCK => {
            let n = assert_as<&ir::BlockStmt>(n)
            stmts(n.list)
            return n
        }
        ir::OLABEL => {
            if n.sym().is_blank() {
                n = ir::new_block_stmt(n.pos(), nil)
            }
            return n
        }
        ir::ODEFER | ir::OGO => {
            let mutable n = assert_as<&ir::GoDeferStmt>(n)
            n.call = typecheck(n.call, CTX_STMT | CTX_EXPR)
            tc_go_defer(n)
            return n
        }
        ir::OFOR => {
            let n = assert_as<&ir::ForStmt>(n)
            return tc_for(n)
        }
        ir::OIF => {
            let n = assert_as<&ir::IfStmt>(n)
            return tc_if(n)
        }
        ir::ORETURN => {
            let n = assert_as<&ir::ReturnStmt>(n)
            return tc_return(n)
        }
        ir::OTAILCALL => {
            let mutable n = assert_as<&ir::TailCallStmt>(n)
            n.call = assert_as<&ir::CallExpr>(typecheck(n.call, CTX_STMT | CTX_EXPR))
            return n
        }
        ir::OCHECKNIL => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return tc_check_nil(n)
        }
        ir::OSELECT => {
            tc_select(assert_as<&ir::SelectStmt>(n))
            return n
        }
        ir::OSWITCH => {
            tc_switch(assert_as<&ir::SwitchStmt>(n))
            return n
        }
        ir::ORANGE => {
            tc_range(assert_as<&ir::RangeStmt>(n))
            return n
        }
        ir::OTYPESW => {
            let n = assert_as<&ir::TypeSwitchGuard>(n)
            base::fatalf("use of .(type) outside type switch")
            return n
        }
        ir::ODCLFUNC => {
            tc_func(assert_as<&ir::Func>(n))
            return n
        }
        _ => {
            ir::dump("typecheck", n)
            base::fatalf("typecheck %v", n.op())
            panic("unreachable")
        }
    }
}

function typecheckargs(n: ir::InitNode) {
    let mutable list: [ir::Node] = nil
    when n is {
        _ => {
            base::fatalf("typecheckargs %+v", n.op())
        }
        &ir::CallExpr as n => {
            list = n.args
            if n.is_ddd {
                exprs(list)
                return
            }
        }
        &ir::ReturnStmt as n => {
            list = n.results
        }
    }
    if list.length() != 1 {
        exprs(list)
        return
    }
    typecheckslice(list, CTX_EXPR | CTX_MULTI_OK)
    let mutable t = list[0].type()
    if t == nil or not t.is_func_arg_struct() {
        return
    }
    rewrite_multi_value_call(n, list[0])
}

// rewrite_non_name_call replaces non-Name call expressions with temps,
// rewriting f()(...) to t0 := f(); t0(...).
export function rewrite_non_name_call(mutable n: &ir::CallExpr) {
    let mutable np = &n.fun
    {
        let (mutable dot, ok) = try_as<&ir::SelectorExpr>(*np)
        if ok and (dot.mini_expr.mini_node.op() == ir::ODOTMETH or dot.mini_expr.mini_node.op() == ir::ODOTINTER or dot.mini_expr.mini_node.op() == ir::OMETHVALUE) {
            np = &dot.x
        }
    }
    if not ir::any_val(*np, function(n: ir::Node) -> boolean {
        return n.op() != ir::ONEW and call_or_chan(n)
    }) {
        return
    }
    let tmp = temp_at(base::pos, ir::cur_func, (*np).type())
    let mutable as = ir::new_assign_stmt(base::pos, tmp, *np)
    as.mini_stmt.ptr_init().append(stmt(ir::new_decl(n.mini_expr.mini_node.pos(), ir::ODCL, tmp)))
    *np = tmp
    n.mini_expr.ptr_init().append(stmt(as))
}

// rewrite_multi_value_call rewrites multi-valued f() to use temporaries,
// so the backend wouldn't need to worry about tuple-valued expressions.
export function rewrite_multi_value_call(n: ir::InitNode, call: ir::Node) {
    let mutable as = ir::new_assign_list_stmt(base::pos, ir::OAS2, nil, [call])
    let results = call.type().fields()
    let mutable list = ([ir::Node])::with_length(results.length())
    for (i, result) in results {
        let tmp = temp_at(base::pos, ir::cur_func, result.type)
        as.mini_stmt.ptr_init().append(ir::new_decl(base::pos, ir::ODCL, tmp))
        as.lhs.append(tmp)
        list[i] = tmp
    }
    n.ptr_init().append(stmt(as))
    when n is {
        _ => {
            base::fatalf("RewriteMultiValueCall %+v", n.op())
        }
        &ir::CallExpr as n => {
            n.args = list
        }
        &ir::ReturnStmt as n => {
            n.results = list
        }
        &ir::AssignListStmt as n => {
            if n.mini_stmt.mini_node.op() != ir::OAS2_FUNC {
                base::fatalf("RewriteMultiValueCall: invalid op %v", n.mini_stmt.mini_node.op())
            }
            as.set_op(ir::OAS2_FUNC)
            n.set_op(ir::OAS2)
            n.rhs = ([ir::Node])::with_length(list.length())
            for (i, tmp) in list {
                n.rhs[i] = assign_conv(tmp, n.lhs[i].type(), "assignment")
            }
        }
    }
}

function checksliceindex(r: ir::Node) -> boolean {
    let mutable t = r.type()
    if t == nil {
        return false
    }
    if not t.is_integer() {
        base::errorf("invalid slice index %v (type %v)", r, t)
        return false
    }
    return true
}

// The result of implicitstar MUST be assigned back to n, e.g.
// n.Left = implicitstar(n.Left)
function implicitstar(n: ir::Node) -> ir::Node {
    let mutable t = n.type()
    if t == nil or not t.is_ptr() {
        return n
    }
    t = t.elem()
    if t == nil {
        return n
    }
    if not t.is_array() {
        return n
    }
    let mutable star = ir::new_star_expr(base::pos, n)
    star.set_implicit(true)
    return expr(star)
}

function need_one_arg(n: &ir::CallExpr, f: string, args: [any]...) -> (ir::Node, boolean) {
    if n.args.length() == 0 {
        let p = fmt::sprintf(f, args...)
        base::errorf("missing argument to %s: %v", p, n)
        return (nil, false)
    }
    if n.args.length() > 1 {
        let p = fmt::sprintf(f, args...)
        base::errorf("too many arguments to %s: %v", p, n)
        return (n.args[0], false)
    }
    return (n.args[0], true)
}

function need_two_args(n: &ir::CallExpr) -> (ir::Node, ir::Node, boolean) {
    if n.args.length() != 2 {
        if n.args.length() < 2 {
            base::errorf("not enough arguments in call to %v", n)
        } else {
            base::errorf("too many arguments in call to %v", n)
        }
        return (nil, nil, false)
    }
    return (n.args[0], n.args[1], true)
}

// lookdot1 looks up the specified method s in the list fs of methods, returning
// the matching field or nil. If dostrcmp is 0, it matches the symbols. If
// dostrcmp is 1, it matches by name exactly. If dostrcmp is 2, it matches names
// with case folding.
export function lookdot1(errnode: ir::Node, s: &types::Sym, mutable t: &types::Type, fs: [&types::Field], dostrcmp: integer) -> &types::Field {
    let mutable r: &types::Field = nil
    for f in fs {
        if dostrcmp != 0 and f.sym.name == s.name {
            return f
        }
        if dostrcmp == 2 and strings::equal_fold(f.sym.name, s.name) {
            return f
        }
        if f.sym != s {
            continue
        }
        if r != nil {
            if errnode != nil {
                base::errorf("ambiguous selector %v", errnode)
            } else if t.is_ptr() {
                base::errorf("ambiguous selector (%v).%v", t, s)
            } else {
                base::errorf("ambiguous selector %v.%v", t, s)
            }
            break
        }
        r = f
    }
    return r
}

// new_method_expr returns an OMETHEXPR node representing method
// expression "recv.sym".
export function new_method_expr(pos: src::XPos, mutable recv: &types::Type, sym: &types::Sym) -> &ir::SelectorExpr {
    let mutable ms: [&types::Field] = nil
    if recv.is_interface() {
        ms = recv.all_methods()
    } else {
        let mutable mt = types::receiver_base_type(recv)
        if mt == nil {
            base::fatalf_at(pos, "type %v has no receiver base type", recv)
        }
        calc_methods(mt)
        ms = mt.all_methods()
    }
    let m = lookdot1(nil, sym, recv, ms, 0)
    if m == nil {
        base::fatalf_at(pos, "type %v has no method %v", recv, sym)
    }
    if not types::is_method_applicable(recv, m) {
        base::fatalf_at(pos, "invalid method expression %v.%v (needs pointer receiver)", recv, sym)
    }
    let mutable n = ir::new_selector_expr(pos, ir::OMETHEXPR, ir::type_node(recv), sym)
    n.selection = m
    n.mini_expr.set_type(new_method_type(m.type, recv))
    n.mini_expr.mini_node.set_typecheck(1)
    return n
}

function derefall(mutable t: &types::Type) -> &types::Type {
    while t != nil and t.is_ptr() {
        t = t.elem()
    }
    return t
}

// lookdot looks up field or method n.Sel in the type t and returns the matching
// field. It transforms the op of node n to ODOTINTER or ODOTMETH, if appropriate.
// It also may add a StarExpr node to n.X as needed for access to non-pointer
// methods. If dostrcmp is 0, it matches the field/method with the exact symbol
// as n.Sel (appropriate for exported fields). If dostrcmp is 1, it matches by name
// exactly. If dostrcmp is 2, it matches names with case folding.
export function lookdot(mutable n: &ir::SelectorExpr, mutable t: &types::Type, dostrcmp: integer) -> &types::Field {
    let s = n.sel
    types::calc_size(t)
    let mutable f1: &types::Field = nil
    if t.is_struct() {
        f1 = lookdot1(n, s, t, t.fields(), dostrcmp)
    } else if t.is_interface() {
        f1 = lookdot1(n, s, t, t.all_methods(), dostrcmp)
    }
    let mutable f2: &types::Field = nil
    if n.x.type() == t or n.x.type().sym() == nil {
        let mutable mt = types::receiver_base_type(t)
        if mt != nil {
            f2 = lookdot1(n, s, mt, mt.methods(), dostrcmp)
        }
    }
    if f1 != nil {
        if dostrcmp > 1 {
            return f1
        }
        if f2 != nil {
            base::errorf("%v is both field and method", n.sel)
        }
        if f1.offset == types::BADWIDTH {
            base::fatalf("Lookdot badwidth t=%v, f1=%v@%p", t, f1, f1)
        }
        n.selection = f1
        n.mini_expr.set_type(f1.type)
        if t.is_interface() {
            if n.x.type().is_ptr() {
                let mutable star = ir::new_star_expr(base::pos, n.x)
                star.set_implicit(true)
                n.x = expr(star)
            }
            n.set_op(ir::ODOTINTER)
        }
        return f1
    }
    if f2 != nil {
        if dostrcmp > 1 {
            return f2
        }
        let orig = n.x
        let mutable tt = n.x.type()
        types::calc_size(tt)
        let mutable rcvr = f2.type.recv().type
        if not types::identical(rcvr, tt) {
            if rcvr.is_ptr() and types::identical(rcvr.elem(), tt) {
                checklvalue(n.x, "call pointer method on")
                let mutable addr = nod_addr(n.x)
                addr.set_implicit(true)
                n.x = typecheck(addr, CTX_TYPE | CTX_EXPR)
            } else if tt.is_ptr() and (not rcvr.is_ptr() or (rcvr.is_ptr() and rcvr.elem().not_in_heap())) and types::identical(tt.elem(), rcvr) {
                let mutable star = ir::new_star_expr(base::pos, n.x)
                star.set_implicit(true)
                n.x = typecheck(star, CTX_TYPE | CTX_EXPR)
            } else if tt.is_ptr() and tt.elem().is_ptr() and types::identical(derefall(tt), derefall(rcvr)) {
                base::errorf("calling method %v with receiver %L requires explicit dereference", n.sel, n.x)
                while tt.is_ptr() {
                    if rcvr.is_ptr() and not tt.elem().is_ptr() {
                        break
                    }
                    let mutable star = ir::new_star_expr(base::pos, n.x)
                    star.set_implicit(true)
                    n.x = typecheck(star, CTX_TYPE | CTX_EXPR)
                    tt = tt.elem()
                }
            } else {
                base::fatalf("method mismatch: %v for %v", rcvr, tt)
            }
        }
        {
            let mutable x = n.x
            loop {
                let mutable inner: ir::Node = nil
                let mutable implicit = false
                when x is {
                    &ir::AddrExpr as x => {
                        (inner, implicit) = (x.x, x.implicit())
                    }
                    &ir::SelectorExpr as x => {
                        (inner, implicit) = (x.x, x.implicit())
                    }
                    &ir::StarExpr as x => {
                        (inner, implicit) = (x.x, x.implicit())
                    }
                }
                if not implicit {
                    break
                }
                if inner.type().sym() != nil and (x.op() == ir::ODEREF or x.op() == ir::ODOTPTR) {
                    n.x = orig
                    return nil
                }
                x = inner
            }
        }
        n.selection = f2
        n.mini_expr.set_type(f2.type)
        n.set_op(ir::ODOTMETH)
        return f2
    }
    return nil
}

function nokeys(l: ir::Nodes) -> boolean {
    for n in l {
        if n.op() == ir::OKEY or n.op() == ir::OSTRUCTKEY {
            return false
        }
    }
    return true
}

function hasddd(params: [&types::Field]) -> boolean {
    for tl in params {
        if tl.is_ddd() {
            return true
        }
    }
    return false
}

// typecheck assignment: type list = expression list
function typecheckaste(op: ir::Op, call: ir::Node, isddd: boolean, params: [&types::Field], mutable nl: ir::Nodes, desc: () -> string) {
    let mutable t: &types::Type = nil
    let mutable i: integer = 0
    let lno = base::pos
    defer function() {
        base::pos = lno
    }()
    let mutable n: ir::Node = nil
    if nl.length() == 1 {
        n = nl[0]
    }
    let n1 = params.length()
    let n2 = nl.length()
    if not hasddd(params) {
        if isddd {
            jump 'invalidddd
        }
        if n2 > n1 {
            jump 'toomany
        }
        if n2 < n1 {
            jump 'notenough
        }
    } else {
        if not isddd {
            if n2 < n1 - 1 {
                jump 'notenough
            }
        } else {
            if n2 > n1 {
                jump 'toomany
            }
            if n2 < n1 {
                jump 'notenough
            }
        }
    }
    i = 0
    for tl in params {
        t = tl.type
        if tl.is_ddd() {
            if isddd {
                if i >= nl.length() {
                    jump 'notenough
                }
                if nl.length() - i > 1 {
                    jump 'toomany
                }
                n = nl[i]
                ir::set_pos(n)
                if n.type() != nil {
                    nl[i] = assignconvfn(n, t, desc)
                }
                return
            }
            while i < nl.length() {
                n = nl[i]
                ir::set_pos(n)
                if n.type() != nil {
                    nl[i] = assignconvfn(n, t.elem(), desc)
                }
                i += 1
            }
            return
        }
        if i >= nl.length() {
            jump 'notenough
        }
        n = nl[i]
        ir::set_pos(n)
        if n.type() != nil {
            nl[i] = assignconvfn(n, t, desc)
        }
        i += 1
    }
    if i < nl.length() {
        jump 'toomany
    }
    label 'invalidddd:
    if isddd {
        if call != nil {
            base::errorf("invalid use of ... in call to %v", call)
        } else {
            base::errorf("invalid use of ... in %v", op)
        }
    }
    return
    label 'notenough:
    if n == nil or n.type() != nil {
        base::fatalf("not enough arguments to %v", op)
    }
    return
    label 'toomany:
    base::fatalf("too many arguments to %v", op)
}

// type check composite.
function fielddup(name: string, mutable hash: {string: boolean}) {
    if hash[name] {
        base::errorf("duplicate field name in struct literal: %s", name)
        return
    }
    hash[name] = true
}

// typecheckarraylit type-checks a sequence of slice/array literal elements.
function typecheckarraylit(elem_type: &types::Type, mutable bound: int64, mutable elts: [ir::Node], ctx: string) -> int64 {
    let mutable indices: {int64: boolean} = nil
    for elt in elts {
        if elt.op() == ir::OKEY {
            indices = ({int64: boolean})::new()
            break
        }
    }
    let mutable key: int64 = 0
    let mutable length: int64 = 0
    for (i, elt) in elts {
        ir::set_pos(elt)
        let mutable r = elts[i]
        let mutable kv: &ir::KeyExpr = nil
        if elt.op() == ir::OKEY {
            let mutable elt = assert_as<&ir::KeyExpr>(elt)
            elt.key = expr(elt.key)
            key = index_const(elt.key)
            kv = elt
            r = elt.value
        }
        r = expr(r)
        r = assign_conv(r, elem_type, ctx)
        if kv != nil {
            kv.value = r
        } else {
            elts[i] = r
        }
        if key >= 0 {
            if indices != nil {
                if indices[key] {
                    base::errorf("duplicate index in %s: %d", ctx, key)
                } else {
                    indices[key] = true
                }
            }
            if bound >= 0 and key >= bound {
                base::errorf("array index %d out of bounds [0:%d]", key, bound)
                bound = -1
            }
        }
        key += 1
        if key > length {
            length = key
        }
    }
    return length
}

// visible reports whether sym is exported or locally defined.
function visible(mutable sym: &types::Sym) -> boolean {
    return sym != nil and (sym.is_exported() or sym.pkg == types::local_pkg)
}

// nonexported reports whether sym is an unexported field.
function nonexported(mutable sym: &types::Sym) -> boolean {
    return sym != nil and not sym.is_exported()
}

function checklvalue(n: ir::Node, verb: string) {
    if not ir::is_addressable(n) {
        base::errorf("cannot %s %v", verb, n)
    }
}

function checkassign(n: ir::Node) {
    if n.type() == nil {
        if base::errors() == 0 {
            base::fatalf("expected an error about %v", n)
        }
        return
    }
    if ir::is_addressable(n) {
        return
    }
    if n.op() == ir::OINDEXMAP {
        let mutable n = assert_as<&ir::IndexExpr>(n)
        n.assigned = true
        return
    }
    defer n.set_type(nil)
    when {
        n.op() == ir::ODOT and (assert_as<&ir::SelectorExpr>(n)).x.op() == ir::OINDEXMAP => {
            base::errorf("cannot assign to struct field %v in map", n)
        }
        (n.op() == ir::OINDEX and (assert_as<&ir::IndexExpr>(n)).x.type().is_string()) or n.op() == ir::OSLICESTR => {
            base::errorf("cannot assign to %v (strings are immutable)", n)
        }
        n.op() == ir::OLITERAL and n.sym() != nil and ir::is_const_node(n) => {
            base::errorf("cannot assign to %v (declared const)", n)
        }
        _ => {
            base::errorf("cannot assign to %v", n)
        }
    }
}

function checkassignto(src: &types::Type, dst: ir::Node) {
    if src == types::untyped_bool and dst.type().is_boolean() {
        return
    }
    {
        let (op, why) = assign_op(src, dst.type())
        if op == ir::OXXX {
            base::errorf("cannot assign %v to %L in multiple assignment%s", src, dst, why)
            return
        }
    }
}

// The result of stringtoruneslit MUST be assigned back to n, e.g.
// n.Left = stringtoruneslit(n.Left)
function stringtoruneslit(mutable n: &ir::ConvExpr) -> ir::Node {
    if n.x.op() != ir::OLITERAL or n.x.val().kind() != constant::STRING {
        base::fatalf("stringtoarraylit %v", n)
    }
    let mutable l: [ir::Node] = nil
    let mutable i = 0
    for r in ir::string_val(n.x) {
        l = l.appending(ir::new_key_expr(base::pos, ir::new_int(base::pos, i as int64), ir::new_int(base::pos, r as int64)))
        i += 1
    }
    return expr(ir::new_comp_lit_expr(base::pos, ir::OCOMPLIT, n.mini_expr.type(), l))
}

function checkmake(t: &types::Type, arg: string, mutable np: &ir::Node) -> boolean {
    let mutable n = *np
    if not n.type().is_integer() and n.type().kind() != types::TIDEAL {
        base::errorf("non-integer %s argument in make(%v) - %v", arg, t, n.type())
        return false
    }
    n = default_lit(n, types::types[types::TINT])
    *np = n
    return true
}

// checkunsafesliceorstring is like checkmake but for unsafe.{Slice,String}.
function checkunsafesliceorstring(op: ir::Op, mutable np: &ir::Node) -> boolean {
    let mutable n = *np
    if not n.type().is_integer() and n.type().kind() != types::TIDEAL {
        base::errorf("non-integer len argument in %v - %v", op, n.type())
        return false
    }
    n = default_lit(n, types::types[types::TINT])
    *np = n
    return true
}

export function conv(mutable n: ir::Node, t: &types::Type) -> ir::Node {
    if types::identical_strict(n.type(), t) {
        return n
    }
    n = ir::new_conv_expr(base::pos, ir::OCONV, nil, n)
    n.set_type(t)
    n = expr(n)
    return n
}

// conv_nop converts node n to type t using the OCONVNOP op
// and typechecks the result with ctxExpr.
export function conv_nop(mutable n: ir::Node, t: &types::Type) -> ir::Node {
    if types::identical_strict(n.type(), t) {
        return n
    }
    n = ir::new_conv_expr(base::pos, ir::OCONVNOP, nil, n)
    n.set_type(t)
    n = expr(n)
    return n
}

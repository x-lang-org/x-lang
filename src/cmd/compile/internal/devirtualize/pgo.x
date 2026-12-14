// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/devirtualize/pgo.go
module devirtualize

import cmd.compile.internal.base
import cmd.compile.internal.inline
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.pgoir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import encoding.json
import fmt
import os
import strings

// CallStat summarizes a single call site.
// This is used only for debug logging.
export struct CallStat {
    export pkg: string,
    export pos: string,
    export caller: string,
    export direct: boolean,
    export interface: boolean,
    export weight: int64,
    export hottest: string,
    export hottest_weight: int64,
    export devirtualized: string,
    export devirtualized_weight: int64,
}

// profile_guided performs call devirtualization of indirect calls based on
// profile information.
// Specifically, it performs conditional devirtualization of interface calls or
// function value calls for the hottest callee.
// That is, for interface calls it performs a transformation like:
// type Iface interface {
// Foo()
// }
// type Concrete struct{}
// func (Concrete) Foo() {}
// func foo(i Iface) {
// i.Foo()
// }
// to:
// func foo(i Iface) {
// if c, ok := i.(Concrete); ok {
// c.Foo()
// } else {
// i.Foo()
// }
// }
// For function value calls it performs a transformation like:
// func Concrete() {}
// func foo(fn func()) {
// fn()
// }
// to:
// func foo(fn func()) {
// if internal/abi.FuncPCABIInternal(fn) == internal/abi.FuncPCABIInternal(Concrete) {
// Concrete()
// } else {
// fn()
// }
// }
// The primary benefit of this transformation is enabling inlining of the
// direct call.
export function profile_guided(fn: &ir::Func, p: &pgoir::Profile) {
    ir::cur_func = fn
    let name = ir::link_func_name(fn)
    let mutable json_w: &json::Encoder = nil
    if base::debug.pgo_debug >= 3 {
        json_w = json::new_encoder(os::stdout)
    }
    let mutable edit: (ir::Node) -> ir::Node = nil
    edit = function(n: ir::Node) -> ir::Node {
        if n == nil {
            return n
        }
        ir::edit_children(n, edit)
        let (mutable call, ok) = try_as<&ir::CallExpr>(n)
        if not ok {
            return n
        }
        let mutable stat: &CallStat = nil
        if base::debug.pgo_debug >= 3 {
            stat = construct_call_stat(p, fn, name, call)
            if stat != nil {
                defer function() {
                    json_w.encode(&stat)
                }()
            }
        }
        let op = call.mini_expr.mini_node.op()
        if op != ir::OCALLFUNC and op != ir::OCALLINTER {
            return n
        }
        if base::debug.pgo_debug >= 2 {
            fmt::printf("%v: PGO devirtualize considering call %v\n", ir::line(call), call)
        }
        if call.go_defer {
            if base::debug.pgo_debug >= 2 {
                fmt::printf("%v: can't PGO devirtualize go/defer call %v\n", ir::line(call), call)
            }
            return n
        }
        let mutable new_node: ir::Node = nil
        let mutable callee: &ir::Func = nil
        let mutable weight: int64 = 0
        when op is {
            ir::OCALLFUNC => {
                (new_node, callee, weight) = maybe_devirtualize_function_call(p, fn, call)
            }
            ir::OCALLINTER => {
                (new_node, callee, weight) = maybe_devirtualize_interface_call(p, fn, call)
            }
            _ => {
                panic("unreachable")
            }
        }
        if new_node == nil {
            return n
        }
        if stat != nil {
            stat.devirtualized = ir::link_func_name(callee)
            stat.devirtualized_weight = weight
        }
        return new_node
    }
    ir::edit_children(fn, edit)
}

// Devirtualize interface call if possible and eligible. Returns the new
// ir.Node if call was devirtualized, and if so also the callee and weight of
// the devirtualized edge.
function maybe_devirtualize_interface_call(p: &pgoir::Profile, fn: &ir::Func, mutable call: &ir::CallExpr) -> (ir::Node, &ir::Func, int64) {
    if base::debug.pgo_devirtualize < 1 {
        return (nil, nil, 0)
    }
    let (callee, weight) = find_hot_concrete_interface_callee(p, fn, call)
    if callee == nil {
        return (nil, nil, 0)
    }
    let ctyp = method_recv_type(callee)
    if ctyp == nil {
        return (nil, nil, 0)
    }
    if not should_pgo_devirt(callee) {
        return (nil, nil, 0)
    }
    if not base::pgo_hash.match_pos_with_info(call.mini_expr.mini_node.pos(), "devirt", nil) {
        return (nil, nil, 0)
    }
    return (rewrite_interface_call(call, fn, callee, ctyp), callee, weight)
}

// Devirtualize an indirect function call if possible and eligible. Returns the new
// ir.Node if call was devirtualized, and if so also the callee and weight of
// the devirtualized edge.
function maybe_devirtualize_function_call(p: &pgoir::Profile, fn: &ir::Func, mutable call: &ir::CallExpr) -> (ir::Node, &ir::Func, int64) {
    if base::debug.pgo_devirtualize < 2 {
        return (nil, nil, 0)
    }
    let mutable callee = pgoir::direct_callee(call.fun)
    if callee != nil {
        return (nil, nil, 0)
    }
    let mutable weight: int64 = 0
    (callee, weight) = find_hot_concrete_function_callee(p, fn, call)
    if callee == nil {
        return (nil, nil, 0)
    }
    if callee.o_closure != nil {
        if base::debug.pgo_debug >= 3 {
            fmt::printf("callee %s is a closure, skipping\n", ir::func_name(callee))
        }
        return (nil, nil, 0)
    }
    if callee.sym().pkg.path == "runtime" and callee.sym().name == "memhash_varlen" {
        if base::debug.pgo_debug >= 3 {
            fmt::printf("callee %s is a closure (runtime.memhash_varlen), skipping\n", ir::func_name(callee))
        }
        return (nil, nil, 0)
    }
    if callee.type().recv() != nil {
        if base::debug.pgo_debug >= 3 {
            fmt::printf("callee %s is a method, skipping\n", ir::func_name(callee))
        }
        return (nil, nil, 0)
    }
    if not should_pgo_devirt(callee) {
        return (nil, nil, 0)
    }
    if not base::pgo_hash.match_pos_with_info(call.mini_expr.mini_node.pos(), "devirt", nil) {
        return (nil, nil, 0)
    }
    return (rewrite_function_call(call, fn, callee), callee, weight)
}

// should_pgo_devirt checks if we should perform PGO devirtualization to the
// target function.
// PGO devirtualization is most valuable when the callee is inlined, so if it
// won't inline we can skip devirtualizing.
function should_pgo_devirt(mutable fn: &ir::Func) -> boolean {
    let mutable reason: string = ""
    if base::flag.lower_m > 1 or logopt::enabled() {
        defer function() {
            if reason != "" {
                if base::flag.lower_m > 1 {
                    fmt::printf("%v: should not PGO devirtualize %v: %s\n", ir::line(fn), ir::func_name(fn), reason)
                }
                if logopt::enabled() {
                    logopt::log_opt(fn.mini_node.pos(), ": should not PGO devirtualize function", "pgoir-devirtualize", ir::func_name(fn), reason)
                }
            }
        }()
    }
    reason = inline::inline_impossible(fn)
    if reason != "" {
        return false
    }
    return true
}

// construct_call_stat builds an initial CallStat describing this call, for
// logging. If the call is devirtualized, the devirtualization fields should be
// updated.
function construct_call_stat(p: &pgoir::Profile, fn: &ir::Func, name: string, mutable call: &ir::CallExpr) -> &CallStat {
    when call.mini_expr.mini_node.op() is {
        ir::OCALLFUNC | ir::OCALLINTER | ir::OCALLMETH => {
        }
        _ => {
            return nil
        }
    }
    let mutable stat = CallStat { pkg: base::ctxt.pkgpath, pos: ir::line(call), caller: name }
    let offset = pgoir::node_line_offset(call, fn)
    let hotter = function(mutable e: &pgoir::IREdge) -> boolean {
        if stat.hottest == "" {
            return true
        }
        if e.weight != stat.hottest_weight {
            return e.weight > stat.hottest_weight
        }
        return e.dst.name() < stat.hottest
    }
    let caller_node = p.weighted_cg.ir_nodes[name]
    if caller_node == nil {
        return nil
    }
    for edge in caller_node.out_edges.values() {
        if edge.call_site_offset != offset {
            continue
        }
        stat.weight += edge.weight
        if hotter(edge) {
            stat.hottest_weight = edge.weight
            stat.hottest = edge.dst.name()
        }
    }
    when call.mini_expr.mini_node.op() is {
        ir::OCALLFUNC => {
            stat.interface = false
            let callee = pgoir::direct_callee(call.fun)
            if callee != nil {
                stat.direct = true
                if stat.hottest == "" {
                    stat.hottest = ir::link_func_name(callee)
                }
            } else {
                stat.direct = false
            }
        }
        ir::OCALLINTER => {
            stat.direct = false
            stat.interface = true
        }
        ir::OCALLMETH => {
            base::fatalf_at(call.mini_expr.mini_node.pos(), "OCALLMETH missed by typecheck")
        }
    }
    return &stat
}

// copy_inputs copies the inputs to a call: the receiver (for interface calls)
// or function value (for function value calls) and the arguments. These
// expressions are evaluated once and assigned to temporaries.
// The assignment statement is added to init and the copied receiver/fn
// expression and copied arguments expressions are returned.
function copy_inputs(curfn: &ir::Func, pos: src::XPos, recv_or_fn: ir::Node, args: [ir::Node], mutable init: &ir::Nodes) -> (ir::Node, [ir::Node]) {
    let mutable lhs: [ir::Node] = nil
    let mutable rhs: [ir::Node] = nil
    let new_recv_or_fn = typecheck::temp_at(pos, curfn, recv_or_fn.type())
    lhs = lhs.appending(new_recv_or_fn)
    rhs = rhs.appending(recv_or_fn)
    for arg in args {
        let argvar = typecheck::temp_at(pos, curfn, arg.type())
        lhs = lhs.appending(argvar)
        rhs = rhs.appending(arg)
    }
    let as_list = ir::new_assign_list_stmt(pos, ir::OAS2, lhs, rhs)
    init.append(typecheck::stmt(as_list))
    return (new_recv_or_fn, lhs[1..])
}

// ret_temps returns a slice of temporaries to be used for storing result values from call.
function ret_temps(curfn: &ir::Func, pos: src::XPos, call: &ir::CallExpr) -> [ir::Node] {
    let mutable sig = call.fun.type()
    let mutable retvars: [ir::Node] = nil
    for ret in sig.results() {
        retvars = retvars.appending(typecheck::temp_at(pos, curfn, ret.type))
    }
    return retvars
}

// cond_call returns an ir.InlinedCallExpr that performs a call to thenCall if
// cond is true and elseCall if cond is false. The return variables of the
// InlinedCallExpr evaluate to the return values from the call.
function cond_call(curfn: &ir::Func, pos: src::XPos, cond: ir::Node, mutable then_call: &ir::CallExpr, else_call: &ir::CallExpr, init: ir::Nodes) -> &ir::InlinedCallExpr {
    let retvars = ret_temps(curfn, pos, then_call)
    let mutable then_block: ir::Nodes = nil
    let mutable else_block: ir::Nodes = nil
    if retvars.length() == 0 {
        then_block.append(then_call)
        else_block.append(else_call)
    } else {
        let then_ret = (nil as [ir::Node]).extend(retvars)
        let then_as_list = ir::new_assign_list_stmt(pos, ir::OAS2, then_ret, [then_call])
        then_block.append(typecheck::stmt(then_as_list))
        let else_ret = (nil as [ir::Node]).extend(retvars)
        let else_as_list = ir::new_assign_list_stmt(pos, ir::OAS2, else_ret, [else_call])
        else_block.append(typecheck::stmt(else_as_list))
    }
    let mutable nif = ir::new_if_stmt(pos, cond, then_block, else_block)
    nif.mini_stmt.set_init(init)
    nif.likely = true
    let body: [ir::Node] = [typecheck::stmt(nif)]
    let mutable res = ir::new_inlined_call_expr(pos, body, retvars)
    res.mini_expr.set_type(then_call.mini_expr.type())
    res.mini_expr.mini_node.set_typecheck(1)
    res.reshape = then_call.reshape
    return res
}

// rewrite_interface_call devirtualizes the given interface call using a direct
// method call to concretetyp.
function rewrite_interface_call(mutable call: &ir::CallExpr, curfn: &ir::Func, callee: &ir::Func, concretetyp: &types::Type) -> ir::Node {
    if base::flag.lower_m != 0 {
        fmt::printf("%v: PGO devirtualizing interface call %v to %v\n", ir::line(call), call.fun, callee)
    }
    let sel = assert_as<&ir::SelectorExpr>(call.fun)
    let method = sel.sel
    let pos = call.mini_expr.mini_node.pos()
    let mutable init = ir::take_init(call)
    let (recv, args) = copy_inputs(curfn, pos, sel.x, call.args.take(), &init)
    let mutable argvars = (nil as [ir::Node]).extend(args)
    call.args = argvars
    let tmpnode = typecheck::temp_at(base::pos, curfn, concretetyp)
    let tmpok = typecheck::temp_at(base::pos, curfn, types::types[types::TBOOL])
    let assert = ir::new_type_assert_expr(pos, recv, concretetyp)
    let assert_as_list = ir::new_assign_list_stmt(pos, ir::OAS2, [tmpnode, tmpok], [typecheck::expr(assert)])
    init.append(typecheck::stmt(assert_as_list))
    let concrete_callee = typecheck::x_dot_method(pos, tmpnode, method, true)
    argvars = (nil as [ir::Node]).extend(argvars)
    let concrete_call = assert_as<&ir::CallExpr>(typecheck::call(pos, concrete_callee, argvars, call.is_ddd))
    let res = cond_call(curfn, pos, tmpok, concrete_call, call, init)
    if base::debug.pgo_debug >= 3 {
        fmt::printf("PGO devirtualizing interface call to %+v. After: %+v\n", concretetyp, res)
    }
    return res
}

// rewrite_function_call devirtualizes the given OCALLFUNC using a direct
// function call to callee.
function rewrite_function_call(mutable call: &ir::CallExpr, curfn: &ir::Func, callee: &ir::Func) -> ir::Node {
    if base::flag.lower_m != 0 {
        fmt::printf("%v: PGO devirtualizing function call %v to %v\n", ir::line(call), call.fun, callee)
    }
    let pos = call.mini_expr.mini_node.pos()
    let mutable init = ir::take_init(call)
    let (fn, args) = copy_inputs(curfn, pos, call.fun, call.args.take(), &init)
    let mutable argvars = (nil as [ir::Node]).extend(args)
    call.args = argvars
    let fn_iface = typecheck::expr(ir::new_conv_expr(pos, ir::OCONV, types::types[types::TINTER], fn))
    let callee_iface = typecheck::expr(ir::new_conv_expr(pos, ir::OCONV, types::types[types::TINTER], callee.nname))
    let fn_pc = ir::func_pc(pos, fn_iface, obj::ABI_INTERNAL)
    let concrete_pc = ir::func_pc(pos, callee_iface, obj::ABI_INTERNAL)
    let pc_eq = typecheck::expr(ir::new_binary_expr(base::pos, ir::OEQ, fn_pc, concrete_pc))
    if callee.o_closure != nil {
        base::fatalf("Callee is a closure: %+v", callee)
    }
    argvars = (nil as [ir::Node]).extend(argvars)
    let concrete_call = assert_as<&ir::CallExpr>(typecheck::call(pos, callee.nname, argvars, call.is_ddd))
    let res = cond_call(curfn, pos, pc_eq, concrete_call, call, init)
    if base::debug.pgo_debug >= 3 {
        fmt::printf("PGO devirtualizing function call to %+v. After: %+v\n", ir::func_name(callee), res)
    }
    return res
}

// method_recv_type returns the type containing method fn. Returns nil if fn
// is not a method.
function method_recv_type(mutable fn: &ir::Func) -> &types::Type {
    let recv = fn.nname.mini_expr.type().recv()
    if recv == nil {
        return nil
    }
    return recv.type
}

// interface_call_recv_type_and_method returns the type and the method of the interface
// used in an interface call.
function interface_call_recv_type_and_method(mutable call: &ir::CallExpr) -> (&types::Type, &types::Sym) {
    if call.mini_expr.mini_node.op() != ir::OCALLINTER {
        base::fatalf("Call isn't OCALLINTER: %+v", call)
    }
    let (sel, ok) = try_as<&ir::SelectorExpr>(call.fun)
    if not ok {
        base::fatalf("OCALLINTER doesn't contain SelectorExpr: %+v", call)
    }
    return (sel.x.type(), sel.sel)
}

// find_hot_concrete_callee returns the *ir.Func of the hottest callee of a call,
// if available, and its edge weight. extraFn can perform additional
// applicability checks on each candidate edge. If extraFn returns false,
// candidate will not be considered a valid callee candidate.
function find_hot_concrete_callee(p: &pgoir::Profile, caller: &ir::Func, call: &ir::CallExpr, extra_fn: (string, integer, &pgoir::IREdge) -> boolean) -> (&ir::Func, int64) {
    let caller_name = ir::link_func_name(caller)
    let caller_node = p.weighted_cg.ir_nodes[caller_name]
    let call_offset = pgoir::node_line_offset(call, caller)
    if caller_node == nil {
        return (nil, 0)
    }
    let mutable hottest: &pgoir::IREdge = nil
    let hotter = function(mutable e: &pgoir::IREdge) -> boolean {
        if hottest == nil {
            return true
        }
        if e.weight != hottest.weight {
            return e.weight > hottest.weight
        }
        if (hottest.dst.ast == nil) != (e.dst.ast == nil) {
            if e.dst.ast != nil {
                return true
            }
            return false
        }
        return e.dst.name() < hottest.dst.name()
    }
    for e in caller_node.out_edges.values() {
        if e.call_site_offset != call_offset {
            continue
        }
        if not hotter(e) {
            if base::debug.pgo_debug >= 2 {
                fmt::printf("%v: edge %s:%d -> %s (weight %d): too cold (hottest %d)\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight, hottest.weight)
            }
            continue
        }
        if e.dst.ast == nil {
            if base::debug.pgo_debug >= 2 {
                fmt::printf("%v: edge %s:%d -> %s (weight %d) (missing IR): hottest so far\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight)
            }
            hottest = e
            continue
        }
        if extra_fn != nil and not extra_fn(caller_name, call_offset, e) {
            continue
        }
        if base::debug.pgo_debug >= 2 {
            fmt::printf("%v: edge %s:%d -> %s (weight %d): hottest so far\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight)
        }
        hottest = e
    }
    if hottest == nil or hottest.weight == 0 {
        if base::debug.pgo_debug >= 2 {
            fmt::printf("%v: call %s:%d: no hot callee\n", ir::line(call), caller_name, call_offset)
        }
        return (nil, 0)
    }
    if base::debug.pgo_debug >= 2 {
        fmt::printf("%v: call %s:%d: hottest callee %s (weight %d)\n", ir::line(call), caller_name, call_offset, hottest.dst.name(), hottest.weight)
    }
    return (hottest.dst.ast, hottest.weight)
}

// find_hot_concrete_interface_callee returns the *ir.Func of the hottest callee of an
// interface call, if available, and its edge weight.
function find_hot_concrete_interface_callee(p: &pgoir::Profile, caller: &ir::Func, call: &ir::CallExpr) -> (&ir::Func, int64) {
    let (inter, method) = interface_call_recv_type_and_method(call)
    return find_hot_concrete_callee(p, caller, call, function(caller_name: string, call_offset: integer, mutable e: &pgoir::IREdge) -> boolean {
        let ctyp = method_recv_type(e.dst.ast)
        if ctyp == nil {
            if base::debug.pgo_debug >= 2 {
                fmt::printf("%v: edge %s:%d -> %s (weight %d): callee not a method\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight)
            }
            return false
        }
        if not typecheck::implements(ctyp, inter) {
            if base::debug.pgo_debug >= 2 {
                let why = typecheck::implements_explain(ctyp, inter)
                fmt::printf("%v: edge %s:%d -> %s (weight %d): %v doesn't implement %v (%s)\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight, ctyp, inter, why)
            }
            return false
        }
        if not strings::has_suffix(e.dst.name(), "." + method.name) {
            if base::debug.pgo_debug >= 2 {
                fmt::printf("%v: edge %s:%d -> %s (weight %d): callee is a different method\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight)
            }
            return false
        }
        return true
    })
}

// find_hot_concrete_function_callee returns the *ir.Func of the hottest callee of an
// indirect function call, if available, and its edge weight.
function find_hot_concrete_function_callee(p: &pgoir::Profile, caller: &ir::Func, call: &ir::CallExpr) -> (&ir::Func, int64) {
    let typ = call.fun.type().underlying()
    return find_hot_concrete_callee(p, caller, call, function(caller_name: string, call_offset: integer, mutable e: &pgoir::IREdge) -> boolean {
        let ctyp = e.dst.ast.type().underlying()
        if not types::identical(typ, ctyp) {
            if base::debug.pgo_debug >= 2 {
                fmt::printf("%v: edge %s:%d -> %s (weight %d): %v doesn't match %v\n", ir::line(call), caller_name, call_offset, e.dst.name(), e.weight, ctyp, typ)
            }
            return false
        }
        return true
    })
}

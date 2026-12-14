// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/analyze_func_callsites.go
module inlheur

import cmd.compile.internal.ir
import cmd.compile.internal.pgoir
import cmd.compile.internal.typecheck
import fmt
import os
import strings
import go.constant

struct CallSiteAnalyzer {
    fn: &ir::Func,
    name_finder: &NameFinder,
}

function (self_recv: CallSiteAnalyzer).const_value(n: ir::Node) -> constant::Value {
    return self_recv.name_finder.const_value(n)
}

function (self_recv: CallSiteAnalyzer).func_name(n: ir::Node) -> &ir::Name {
    return self_recv.name_finder.func_name(n)
}

function (self_recv: CallSiteAnalyzer).is_allocated_mem(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_allocated_mem(n)
}

function (self_recv: CallSiteAnalyzer).is_concrete_conv_iface(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_concrete_conv_iface(n)
}

function (self_recv: CallSiteAnalyzer).is_nil(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_nil(n)
}

function (self_recv: CallSiteAnalyzer).reassigned(n: &ir::Name) -> boolean {
    return self_recv.name_finder.reassigned(n)
}

function (self_recv: CallSiteAnalyzer).static_value(n: ir::Node) -> ir::Node {
    return self_recv.name_finder.static_value(n)
}

struct CallSiteTableBuilder {
    fn: &ir::Func,
    name_finder: &NameFinder,
    cstab: CallSiteTab,
    ptab: {ir::Node: Pstate},
    nstack: [ir::Node],
    loop_nest: integer,
    is_init: boolean,
}

function (self_recv: CallSiteTableBuilder).const_value(n: ir::Node) -> constant::Value {
    return self_recv.name_finder.const_value(n)
}

function (self_recv: CallSiteTableBuilder).func_name(n: ir::Node) -> &ir::Name {
    return self_recv.name_finder.func_name(n)
}

function (self_recv: CallSiteTableBuilder).is_allocated_mem(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_allocated_mem(n)
}

function (self_recv: CallSiteTableBuilder).is_concrete_conv_iface(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_concrete_conv_iface(n)
}

function (self_recv: CallSiteTableBuilder).is_nil(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_nil(n)
}

function (self_recv: CallSiteTableBuilder).reassigned(n: &ir::Name) -> boolean {
    return self_recv.name_finder.reassigned(n)
}

function (self_recv: CallSiteTableBuilder).static_value(n: ir::Node) -> ir::Node {
    return self_recv.name_finder.static_value(n)
}

function make_call_site_analyzer(fn: &ir::Func) -> &CallSiteAnalyzer {
    return &CallSiteAnalyzer { fn: fn, name_finder: new_name_finder(fn) }
}

function make_call_site_table_builder(mutable fn: &ir::Func, cstab: CallSiteTab, ptab: {ir::Node: Pstate}, loop_nesting_level: integer, nf: &NameFinder) -> &CallSiteTableBuilder {
    let is_init = fn.is_package_init() or strings::has_prefix(fn.sym().name, "init.")
    return &CallSiteTableBuilder {
        fn: fn,
        cstab: cstab,
        ptab: ptab,
        is_init: is_init,
        loop_nest: loop_nesting_level,
        nstack: [fn],
        name_finder: nf,
    }
}

// compute_call_site_table builds and returns a table of call sites for
// the specified region in function fn. A region here corresponds to a
// specific subtree within the AST for a function. The main intended
// use cases are for 'region' to be either A) an entire function body,
// or B) an inlined call expression.
function compute_call_site_table(fn: &ir::Func, region: ir::Nodes, cstab: CallSiteTab, ptab: {ir::Node: Pstate}, loop_nesting_level: integer, nf: &NameFinder) -> CallSiteTab {
    let mutable cstb = make_call_site_table_builder(fn, cstab, ptab, loop_nesting_level, nf)
    let mutable do_node: (ir::Node) -> boolean = nil
    do_node = function(n: ir::Node) -> boolean {
        cstb.node_visit_pre(n)
        ir::do_children(n, do_node)
        cstb.node_visit_post(n)
        return false
    }
    for n in region {
        do_node(n)
    }
    return cstb.cstab
}

function (mutable cstb: &CallSiteTableBuilder).flags_for_node(mutable call: &ir::CallExpr) -> CSPropBits {
    let mutable r: CSPropBits = 0
    if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
        fmt::fprintf(os::stderr, "=-= analyzing call at %s\n", fmt_full_pos(call.mini_expr.mini_node.pos()))
    }
    if cstb.loop_nest > 0 {
        r |= CALL_SITE_IN_LOOP
    }
    if cstb.is_init {
        r |= CALL_SITE_IN_INIT_FUNC
    }
    if not is_main_main(cstb.fn) {
        r = cstb.determine_panic_path_bits(call, r)
    }
    return r
}

// CallSiteTableBuilder.determine_panic_path_bits updates the CallSiteOnPanicPath bit within
// "r" if we think this call is on an unconditional path to
// panic/exit. Do this by walking back up the node stack to see if we
// can find either A) an enclosing panic, or B) a statement node that
// we've determined leads to a panic/exit.
function (mutable cstb: &CallSiteTableBuilder).determine_panic_path_bits(call: ir::Node, mutable r: CSPropBits) -> CSPropBits {
    cstb.nstack = cstb.nstack.appending(call)
    defer function() {
        cstb.nstack = cstb.nstack[..<cstb.nstack.length() - 1]
    }()
    for ri in 0..<cstb.nstack[..<cstb.nstack.length() - 1].length() {
        let i = cstb.nstack.length() - ri - 1
        let n = cstb.nstack[i]
        let (_, is_call_expr) = try_as<&ir::CallExpr>(n)
        let (_, mutable is_stmt) = try_as<ir::Stmt>(n)
        if is_call_expr {
            is_stmt = false
        }
        if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
            let (ps, inps) = cstb.ptab[n]
            fmt::fprintf(os::stderr, "=-= callpar %d op=%s ps=%s inptab=%v stmt=%v\n", i, n.op().string(), ps.string(), inps, is_stmt)
        }
        if n.op() == ir::OPANIC {
            r |= CALL_SITE_ON_PANIC_PATH
            break
        }
        {
            let (v, ok) = cstb.ptab[n]
            if ok {
                if v == PS_CALLS_PANIC {
                    r |= CALL_SITE_ON_PANIC_PATH
                    break
                }
                if is_stmt {
                    break
                }
            }
        }
    }
    return r
}

// CallSiteTableBuilder.props_for_arg returns property bits for a given call argument expression arg.
function (mutable cstb: &CallSiteTableBuilder).props_for_arg(arg: ir::Node) -> ActualExprPropBits {
    {
        let cval = cstb.name_finder.const_value(arg)
        if cval != nil {
            return ACTUAL_EXPR_CONSTANT
        }
    }
    if cstb.name_finder.is_concrete_conv_iface(arg) {
        return ACTUAL_EXPR_IS_CONCRETE_CONV_IFACE
    }
    let fname = cstb.name_finder.func_name(arg)
    if fname != nil {
        {
            let fn = fname.func
            if fn != nil and typecheck::have_inline_body(fn) {
                return ACTUAL_EXPR_IS_INLINABLE_FUNC
            }
        }
        return ACTUAL_EXPR_IS_FUNC
    }
    return 0
}

// CallSiteTableBuilder.arg_props_for_call returns a slice of argument properties for the
// expressions being passed to the callee in the specific call
// expression; these will be stored in the CallSite object for a given
// call and then consulted when scoring. If no arg has any interesting
// properties we try to save some space and return a nil slice.
function (mutable cstb: &CallSiteTableBuilder).arg_props_for_call(ce: &ir::CallExpr) -> [ActualExprPropBits] {
    let mutable rv = ([ActualExprPropBits])::with_length(ce.args.length())
    let mutable something_interesting = false
    for idx in 0..<ce.args.length() {
        let arg_prop = cstb.props_for_arg(ce.args[idx])
        something_interesting = something_interesting or arg_prop != 0
        rv[idx] = arg_prop
    }
    if not something_interesting {
        return nil
    }
    return rv
}

function (mutable cstb: &CallSiteTableBuilder).add_call_site(callee: &ir::Func, mutable call: &ir::CallExpr) {
    let flags = cstb.flags_for_node(call)
    let arg_props = cstb.arg_props_for_call(call)
    if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
        fmt::fprintf(os::stderr, "=-= props %+v for call %v\n", arg_props, call)
    }
    let mutable cs = &CallSite {
        call: call,
        callee: callee,
        assign: cstb.containing_assignment(call),
        arg_props: arg_props,
        flags: flags,
        id: cstb.cstab.length() as uint,
    }
    {
        let (_, ok) = cstb.cstab[call]
        if ok {
            fmt::fprintf(os::stderr, "*** cstab duplicate entry at: %s\n", fmt_full_pos(call.mini_expr.mini_node.pos()))
            fmt::fprintf(os::stderr, "*** call: %+v\n", call)
            panic("bad")
        }
    }
    cs.score = callee.inl.cost as integer
    if cstb.cstab == nil {
        cstb.cstab = CallSiteTab::new()
    }
    cstb.cstab[call] = cs
    if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
        fmt::fprintf(os::stderr, "=-= added callsite: caller=%v callee=%v n=%s\n", cstb.fn, callee, fmt_full_pos(call.mini_expr.mini_node.pos()))
    }
}

function (mutable cstb: &CallSiteTableBuilder).node_visit_pre(n: ir::Node) {
    when n.op() is {
        ir::ORANGE | ir::OFOR => {
            if not has_top_level_loop_body_return_or_break(loop_body(n)) {
                cstb.loop_nest += 1
            }
        }
        ir::OCALLFUNC => {
            let ce = assert_as<&ir::CallExpr>(n)
            let callee = pgoir::direct_callee(ce.fun)
            if callee != nil and callee.inl != nil {
                cstb.add_call_site(callee, ce)
            }
        }
    }
    cstb.nstack = cstb.nstack.appending(n)
}

function (mutable cstb: &CallSiteTableBuilder).node_visit_post(n: ir::Node) {
    cstb.nstack = cstb.nstack[..<cstb.nstack.length() - 1]
    when n.op() is {
        ir::ORANGE | ir::OFOR => {
            if not has_top_level_loop_body_return_or_break(loop_body(n)) {
                cstb.loop_nest -= 1
            }
        }
    }
}

function loop_body(n: ir::Node) -> ir::Nodes {
    {
        let (forst, ok) = try_as<&ir::ForStmt>(n)
        if ok {
            return forst.body
        }
    }
    {
        let (rst, ok) = try_as<&ir::RangeStmt>(n)
        if ok {
            return rst.body
        }
    }
    return nil
}

// has_top_level_loop_body_return_or_break examines the body of a "for" or
// "range" loop to try to verify that it is a real loop, as opposed to
// a construct that is syntactically loopy but doesn't actually iterate
// multiple times, like:
// for {
// blah()
// return 1
// }
// [Remark: the pattern above crops up quite a bit in the source code
// for the compiler itself, e.g. the auto-generated rewrite code]
// Note that we don't look for GOTO statements here, so it's possible
// we'll get the wrong result for a loop with complicated control
// jumps via gotos.
function has_top_level_loop_body_return_or_break(loop_body: ir::Nodes) -> boolean {
    for n in loop_body {
        if n.op() == ir::ORETURN or n.op() == ir::OBREAK {
            return true
        }
    }
    return false
}

// CallSiteTableBuilder.containing_assignment returns the top-level assignment statement
// for a statement level function call "n". Examples:
// x := foo()
// x, y := bar(z, baz())
// if blah() { ...
// Here the top-level assignment statement for the foo() call is the
// statement assigning to "x"; the top-level assignment for "bar()"
// call is the assignment to x,y. For the baz() and blah() calls,
// there is no top level assignment statement.
// The unstated goal here is that we want to use the containing
// assignment to establish a connection between a given call and the
// variables to which its results/returns are being assigned.
// Note that for the "bar" command above, the front end sometimes
// decomposes this into two assignments, the first one assigning the
// call to a pair of auto-temps, then the second one assigning the
// auto-temps to the user-visible vars. This helper will return the
// second (outer) of these two.
function (cstb: &CallSiteTableBuilder).containing_assignment(n: ir::Node) -> ir::Node {
    let parent = cstb.nstack[cstb.nstack.length() - 1]
    let assigns_only_auto_temps = function(x: ir::Node) -> boolean {
        let mutable alst = assert_as<&ir::AssignListStmt>(x)
        let oa2init = alst.mini_stmt.init()
        if oa2init.length() == 0 {
            return false
        }
        for v in oa2init {
            let d = assert_as<&ir::Decl>(v)
            if not ir::is_auto_tmp(d.x) {
                return false
            }
        }
        return true
    }
    if parent.op() == ir::OAS {
        return parent
    }
    if parent.op() == ir::OAS2_FUNC {
        if assigns_only_auto_temps(parent) {
            let par2 = cstb.nstack[cstb.nstack.length() - 2]
            if par2.op() == ir::OAS2 {
                return par2
            }
            if par2.op() == ir::OCONVNOP {
                let par3 = cstb.nstack[cstb.nstack.length() - 3]
                if par3.op() == ir::OAS2 {
                    return par3
                }
            }
        }
    }
    return nil
}

// update_callsite_table handles updating of callerfn's call site table
// after an inlined has been carried out, e.g. the call at 'n' as been
// turned into the inlined call expression 'ic' within function
// callerfn. The chief thing of interest here is to make sure that any
// call nodes within 'ic' are added to the call site table for
// 'callerfn' and scored appropriately.
export function update_callsite_table(callerfn: &ir::Func, mutable n: &ir::CallExpr, ic: &ir::InlinedCallExpr) {
    enable_debug_trace_if_env()
    defer disable_debug_trace()
    let (func_inl_heur, mutable ok) = fpmap[callerfn]
    if not ok {
        if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
            fmt::fprintf(os::stderr, "=-= early exit, no entry for caller fn %v\n", callerfn)
        }
        return
    }
    if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
        fmt::fprintf(os::stderr, "=-= UpdateCallsiteTable(caller=%v, cs=%s)\n", callerfn, fmt_full_pos(n.mini_expr.mini_node.pos()))
    }
    let mutable oldcs: &CallSite = nil
    (oldcs, ok) = func_inl_heur.cstab[n]
    if not ok {
        return
    }
    oldcs.aux |= CS_AUX_INLINED
    if DEBUG_TRACE & DEBUG_TRACE_CALLS != 0 {
        fmt::fprintf(os::stderr, "=-= marked as inlined: callee=%v %s\n", oldcs.callee, encode_call_site_key(oldcs))
    }
    let mutable icp: Pstate = 0
    if oldcs.flags & CALL_SITE_ON_PANIC_PATH != 0 {
        icp = PS_CALLS_PANIC
    }
    let mutable loop_nest_level: integer = 0
    if oldcs.flags & CALL_SITE_IN_LOOP != 0 {
        loop_nest_level = 1
    }
    let ptab = { ic: icp }
    let nf = new_name_finder(nil)
    let icstab = compute_call_site_table(callerfn, ic.body, nil, ptab, loop_nest_level, nf)
    for cs in icstab.values() {
        cs.parent = oldcs
    }
    let mutable csa = make_call_site_analyzer(nil)
    const DO_CALL_RESULTS = false
    csa.score_calls_region(callerfn, ic.body, icstab, DO_CALL_RESULTS, ic)
}

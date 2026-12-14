// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package loopvar applies the proper variable capture, according
// to experiment, flags, language version, etc.

// Translated from go1.27.5 src/cmd/compile/internal/loopvar/loopvar.go
module loopvar

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src
import fmt

export struct VarAndLoop {
    export name: &ir::Name,
    export loop: ir::Node,
    export last_pos: src::XPos,
}

// for_capture transforms for and range loops that declare variables that might be
// captured by a closure or escaped to the heap, using a syntactic check that
// conservatively overestimates the loops where capture occurs, but still avoids
// transforming the (large) majority of loops. It returns the list of names
// subject to this change, that may (once transformed) be heap allocated in the
// process. (This allows checking after escape analysis to call out any such
// variables, in case it causes allocation/performance problems).
// The decision to transform loops is normally encoded in the For/Range loop node
// field DistinctVars but is also dependent on base.LoopVarHash, and some values
// of base.Debug.LoopVar (which is set per-package).  Decisions encoded in DistinctVars
// are preserved across inlining, so if package a calls b.F and loops in b.F are
// transformed, then they are always transformed, whether b.F is inlined or not.
// Per-package, the debug flag settings that affect this transformer:
// base.LoopVarHash != nil => use hash setting to govern transformation.
// note that LoopVarHash != nil sets base.Debug.LoopVar to 1 (unless it is >= 11, for testing/debugging).
// base.Debug.LoopVar == 11 => transform ALL loops ignoring syntactic/potential escape. Do not log, can be in addition to GOEXPERIMENT.
// The effect of GOEXPERIMENT=loopvar is to change the default value (0) of base.Debug.LoopVar to 1 for all packages.
export function for_capture(fn: &ir::Func) -> [VarAndLoop] {
    let mutable transformed: [VarAndLoop] = nil
    let describe = function(mutable n: &ir::Name) -> string {
        let pos = n.mini_expr.mini_node.pos()
        let inner = base::ctxt.innermost_pos(pos)
        let outer = base::ctxt.outermost_pos(pos)
        if inner == outer {
            return fmt::sprintf("loop variable %v now per-iteration", n)
        }
        return fmt::sprintf("loop variable %v now per-iteration (loop inlined into %s:%d)", n, outer.filename(), outer.lico.line())
    }
    let for_capture = function() {
        let mutable seq = 1
        let mutable dcl_fixups = ({&ir::Name: ir::Stmt})::new()
        let mutable possibly_leaked = ({&ir::Name: boolean})::new()
        let mutable loop_depth = 0
        let mutable return_in_loop_depth = 0
        let note_may_leak = function(x: ir::Node) {
            {
                let (mutable n, ok) = try_as<&ir::Name>(x)
                if ok {
                    if n.mini_expr.type().kind() == types::TBLANK {
                        return
                    }
                    possibly_leaked[n] = base::debug.loop_var >= 11
                }
            }
        }
        let mutable last_pos = src::XPos {}
        let update_last_pos = function(p: src::XPos) {
            let pl = p.lico.line()
            let ll = last_pos.lico.line()
            if p.same_file(last_pos) and (pl > ll or (pl == ll and p.lico.col() > last_pos.lico.col())) {
                last_pos = p
            }
        }
        let maybe_replace_var = function(k: ir::Node, mutable x: &ir::RangeStmt) -> ir::Node {
            {
                let (mutable n, ok) = try_as<&ir::Name>(k)
                if ok and possibly_leaked[n] {
                    let desc = function() -> string {
                        return describe(n)
                    }
                    if base::loop_var_hash.match_pos(n.mini_expr.mini_node.pos(), desc) {
                        transformed = transformed.appending(VarAndLoop { name: n, loop: x, last_pos: last_pos })
                        let mutable tk = typecheck::temp_at(base::pos, fn, n.mini_expr.type())
                        tk.mini_expr.mini_node.set_typecheck(1)
                        let mutable as = ir::new_assign_stmt(x.mini_stmt.mini_node.pos(), n, tk)
                        as.def = true
                        as.mini_stmt.mini_node.set_typecheck(1)
                        x.body.prepend(as)
                        dcl_fixups[n] = as
                        return tk
                    }
                }
            }
            return k
        }
        let mutable scan_children_then_transform: (ir::Node) -> boolean = nil
        scan_children_then_transform = function(n: ir::Node) -> boolean {
            if loop_depth > 0 {
                update_last_pos(n.pos())
            }
            when n is {
                &ir::ClosureExpr as x => {
                    if return_in_loop_depth >= loop_depth {
                        break
                    }
                    for cv in x.func.closure_vars {
                        let v = cv.canonical()
                        {
                            let (_, ok) = possibly_leaked[v]
                            if ok {
                                possibly_leaked[v] = true
                            }
                        }
                    }
                }
                &ir::AddrExpr as x => {
                    if return_in_loop_depth >= loop_depth {
                        break
                    }
                    let y = ir::outer_value(x.x)
                    if y.op() != ir::ONAME {
                        break
                    }
                    let (z, ok) = try_as<&ir::Name>(y)
                    if not ok {
                        break
                    }
                    when z.class is {
                        ir::PAUTO | ir::PPARAM | ir::PPARAMOUT | ir::PAUTOHEAP => {
                            {
                                let (_, ok) = possibly_leaked[z]
                                if ok {
                                    possibly_leaked[z] = true
                                }
                            }
                        }
                    }
                }
                &ir::ReturnStmt => {
                    let saved_rild = return_in_loop_depth
                    return_in_loop_depth = loop_depth
                    defer function() {
                        return_in_loop_depth = saved_rild
                    }()
                }
                &ir::RangeStmt as x => {
                    if not (x.def and x.distinct_vars) {
                        x.distinct_vars = false
                        break
                    }
                    note_may_leak(x.key)
                    note_may_leak(x.value)
                    loop_depth += 1
                    let saved_last_pos = last_pos
                    last_pos = x.mini_stmt.mini_node.pos()
                    ir::do_children(n, scan_children_then_transform)
                    loop_depth -= 1
                    x.key = maybe_replace_var(x.key, x)
                    x.value = maybe_replace_var(x.value, x)
                    let this_last_pos = last_pos
                    last_pos = saved_last_pos
                    update_last_pos(this_last_pos)
                    x.distinct_vars = false
                    return false
                }
                &ir::ForStmt as x => {
                    if not x.distinct_vars {
                        break
                    }
                    for_all_def_in_init(x, note_may_leak)
                    loop_depth += 1
                    let saved_last_pos = last_pos
                    last_pos = x.mini_stmt.mini_node.pos()
                    ir::do_children(n, scan_children_then_transform)
                    loop_depth -= 1
                    let mutable leaked: [&ir::Name] = nil
                    for_all_def_in_init(x, function(z: ir::Node) {
                        {
                            let (mutable n, ok) = try_as<&ir::Name>(z)
                            if ok and possibly_leaked[n] {
                                let desc = function() -> string {
                                    return describe(n)
                                }
                                if base::loop_var_hash.match_pos(n.mini_expr.mini_node.pos(), desc) {
                                    leaked = leaked.appending(n)
                                }
                            }
                        }
                    })
                    if leaked.length() > 0 {
                        let mutable pre_body: ir::Nodes = nil
                        let mutable post_body: ir::Nodes = nil
                        let mutable z_prime_for_z = ({&ir::Name: &ir::Name})::new()
                        for z in leaked {
                            transformed = transformed.appending(VarAndLoop { name: z, loop: x, last_pos: last_pos })
                            let mutable tz = typecheck::temp_at(base::pos, fn, z.mini_expr.type())
                            tz.mini_expr.mini_node.set_typecheck(1)
                            z_prime_for_z[z] = tz
                            let mutable as = ir::new_assign_stmt(x.mini_stmt.mini_node.pos(), z, tz)
                            as.def = true
                            as.mini_stmt.mini_node.set_typecheck(1)
                            z.defn = as
                            pre_body.append(as)
                            dcl_fixups[z] = as
                            as = ir::new_assign_stmt(x.mini_stmt.mini_node.pos(), tz, z)
                            as.mini_stmt.mini_node.set_typecheck(1)
                            post_body.append(as)
                        }
                        let label = typecheck::lookup(fmt::sprintf(".3clNext_%d", seq))
                        seq += 1
                        let mutable label_stmt = ir::new_label_stmt(x.mini_stmt.mini_node.pos(), label)
                        label_stmt.mini_stmt.mini_node.set_typecheck(1)
                        let loop_label = x.label
                        let mutable loop_depth = 0
                        let mutable edit_continues: (ir::Node) -> boolean = nil
                        edit_continues = function(x: ir::Node) -> boolean {
                            when x is {
                                &ir::BranchStmt as c => {
                                    if c.mini_stmt.mini_node.op() == ir::OCONTINUE and ((loop_depth == 0 and c.label == nil) or (loop_label != nil and c.label == loop_label)) {
                                        c.label = label
                                        c.set_op(ir::OGOTO)
                                    }
                                }
                                &ir::RangeStmt | &ir::ForStmt => {
                                    loop_depth += 1
                                    ir::do_children(x, edit_continues)
                                    loop_depth -= 1
                                    return false
                                }
                            }
                            ir::do_children(x, edit_continues)
                            return false
                        }
                        for y in x.body {
                            edit_continues(y)
                        }
                        let body_continue = x.body
                        for_all_def_in_init_update(x, function(z: ir::Node, mutable pz: &ir::Node) {
                            {
                                let (n, ok) = try_as<&ir::Name>(z)
                                if ok and possibly_leaked[n] and z_prime_for_z[n] != nil {
                                    *pz = z_prime_for_z[n]
                                }
                            }
                        })
                        let post_not_nil = x.post != nil
                        let mutable tmp_first_dcl: ir::Node = nil
                        if post_not_nil {
                            let tmp_first = typecheck::temp_at(base::pos, fn, types::types[types::TBOOL])
                            tmp_first_dcl = typecheck::stmt(ir::new_assign_stmt(x.mini_stmt.mini_node.pos(), tmp_first, ir::new_bool(base::pos, true)))
                            let tmp_first_set_false = typecheck::stmt(ir::new_assign_stmt(x.mini_stmt.mini_node.pos(), tmp_first, ir::new_bool(base::pos, false)))
                            let mutable if_tmp_first = ir::new_if_stmt(x.mini_stmt.mini_node.pos(), tmp_first, [tmp_first_set_false], [x.post])
                            if_tmp_first.mini_stmt.ptr_init().append(typecheck::stmt(ir::new_decl(base::pos, ir::ODCL, tmp_first)))
                            pre_body.append(typecheck::stmt(if_tmp_first))
                        }
                        if x.cond != nil {
                            let mutable not_cond = ir::new_unary_expr(x.cond.pos(), ir::ONOT, x.cond)
                            not_cond.mini_expr.set_type(x.cond.type())
                            not_cond.mini_expr.mini_node.set_typecheck(1)
                            let mutable new_break = ir::new_branch_stmt(x.mini_stmt.mini_node.pos(), ir::OBREAK, nil)
                            new_break.mini_stmt.mini_node.set_typecheck(1)
                            let mutable if_not_cond = ir::new_if_stmt(x.mini_stmt.mini_node.pos(), not_cond, [new_break], nil)
                            if_not_cond.mini_stmt.mini_node.set_typecheck(1)
                            pre_body.append(if_not_cond)
                        }
                        if post_not_nil {
                            x.mini_stmt.ptr_init().append(tmp_first_dcl)
                        }
                        pre_body.append(body_continue...)
                        pre_body.append(label_stmt)
                        pre_body.append(post_body...)
                        x.body = pre_body
                        x.cond = nil
                        x.post = nil
                    }
                    let this_last_pos = last_pos
                    last_pos = saved_last_pos
                    update_last_pos(this_last_pos)
                    x.distinct_vars = false
                    return false
                }
            }
            ir::do_children(n, scan_children_then_transform)
            return false
        }
        scan_children_then_transform(fn)
        if transformed.length() > 0 {
            let edit_nodes = function(mutable c: ir::Nodes) -> ir::Nodes {
                let mutable j = 0
                for n in c {
                    {
                        let (d, ok) = try_as<&ir::Decl>(n)
                        if ok {
                            {
                                let s = dcl_fixups[d.x]
                                if s != nil {
                                    when s is {
                                        &ir::AssignStmt as a => {
                                            a.mini_stmt.ptr_init().prepend(d)
                                            dcl_fixups.remove(d.x)
                                        }
                                        _ => {
                                            base::fatalf("not implemented yet for node type %v", s.op())
                                        }
                                    }
                                    continue
                                }
                            }
                        }
                    }
                    c[j] = n
                    j += 1
                }
                {
                    let mutable k = j
                    while k < c.length() {
                        c[k] = nil
                        k += 1
                    }
                }
                return c[..<j]
            }
            rewrite_nodes(fn, edit_nodes)
        }
    }
    ir::with_func(fn, for_capture)
    if ir::match_ast_dump(fn, "loopvar") {
        ir::ast_dump(fn, "loopvar, " + ir::func_name(fn))
    }
    return transformed
}

// for_all_def_in_init_update applies "do" to all the defining assignments in the Init clause of a ForStmt.
// This abstracts away some of the boilerplate from the already complex and verbose for-3-clause case.
function for_all_def_in_init_update(mutable x: &ir::ForStmt, do: (ir::Node, &ir::Node) -> unit) {
    for s in x.mini_stmt.init() {
        when s is {
            &ir::AssignListStmt as y => {
                if not y.def {
                    continue
                }
                for (i, z) in y.lhs {
                    do(z, &y.lhs[i])
                }
            }
            &ir::AssignStmt as y => {
                if not y.def {
                    continue
                }
                do(y.x, &y.x)
            }
        }
    }
}

// for_all_def_in_init is forAllDefInInitUpdate without the update option.
function for_all_def_in_init(x: &ir::ForStmt, do: (ir::Node) -> unit) {
    for_all_def_in_init_update(x, function(z: ir::Node, _: &ir::Node) {
        do(z)
    })
}

// rewrite_nodes applies editNodes to all statement lists in fn.
function rewrite_nodes(fn: &ir::Func, edit_nodes: (ir::Nodes) -> ir::Nodes) {
    let mutable for_nodes: (ir::Node) -> boolean = nil
    for_nodes = function(n: ir::Node) -> boolean {
        {
            let (stmt, ok) = try_as<ir::InitNode>(n)
            if ok {
                stmt.set_init(edit_nodes(stmt.init()))
            }
        }
        when n is {
            &ir::Func as x => {
                x.body = edit_nodes(x.body)
            }
            &ir::InlinedCallExpr as x => {
                x.body = edit_nodes(x.body)
            }
            &ir::CaseClause as x => {
                x.body = edit_nodes(x.body)
            }
            &ir::CommClause as x => {
                x.body = edit_nodes(x.body)
            }
            &ir::BlockStmt as x => {
                x.list = edit_nodes(x.list)
            }
            &ir::ForStmt as x => {
                x.body = edit_nodes(x.body)
            }
            &ir::RangeStmt as x => {
                x.body = edit_nodes(x.body)
            }
            &ir::IfStmt as x => {
                x.body = edit_nodes(x.body)
                x.else = edit_nodes(x.else)
            }
            &ir::SelectStmt as x => {
                x.compiled = edit_nodes(x.compiled)
            }
            &ir::SwitchStmt as x => {
                x.compiled = edit_nodes(x.compiled)
            }
        }
        ir::do_children(n, for_nodes)
        return false
    }
    for_nodes(fn)
}

export function log_transformations(transformed: [VarAndLoop]) {
    let print = 2 <= base::debug.loop_var and base::debug.loop_var != 11
    if print or logopt::enabled() {
        let mutable file_to_pos_base = ({string: &src::PosBase})::new()
        let true_inlined_pos = function(mutable inner: src::Pos) -> src::XPos {
            let afn = inner.abs_filename()
            let (mutable pb, ok) = file_to_pos_base[afn]
            if not ok {
                pb = src::new_file_base(inner.filename(), afn)
                file_to_pos_base[afn] = pb
            }
            inner.set_base(pb)
            return base::ctxt.pos_table.x_pos(inner)
        }
        struct UnitType {}
        let mutable loops_seen = ({ir::Node: UnitType})::new()
        struct LoopPos {
            loop: ir::Node,
            last: src::XPos,
            curfn: &ir::Func,
        }
        let mutable loops: [LoopPos] = nil
        for lv in transformed {
            let mutable n = lv.name
            {
                let (_, ok) = loops_seen[lv.loop]
                if not ok {
                    let l = lv.loop
                    loops_seen[l] = UnitType {}
                    loops = loops.appending(LoopPos { loop: l, last: lv.last_pos, curfn: n.curfn })
                }
            }
            let pos = n.mini_expr.mini_node.pos()
            let inner = base::ctxt.innermost_pos(pos)
            let outer = base::ctxt.outermost_pos(pos)
            if logopt::enabled() {
                let mutable n_string: any = n
                if inner != outer {
                    n_string = fmt::sprintf("%v (from inline)", n)
                }
                if n.mini_expr.mini_node.esc() == ir::ESC_HEAP {
                    logopt::log_opt(pos, "iteration-variable-to-heap", "loopvar", ir::func_name(n.curfn), n_string)
                } else {
                    logopt::log_opt(pos, "iteration-variable-to-stack", "loopvar", ir::func_name(n.curfn), n_string)
                }
            }
            if print {
                if inner == outer {
                    if n.mini_expr.mini_node.esc() == ir::ESC_HEAP {
                        base::warnf_at(pos, "loop variable %v now per-iteration, heap-allocated", n)
                    } else {
                        base::warnf_at(pos, "loop variable %v now per-iteration, stack-allocated", n)
                    }
                } else {
                    let inner_x_pos = true_inlined_pos(inner)
                    if n.mini_expr.mini_node.esc() == ir::ESC_HEAP {
                        base::warnf_at(inner_x_pos, "loop variable %v now per-iteration, heap-allocated (loop inlined into %s:%d)", n, outer.filename(), outer.lico.line())
                    } else {
                        base::warnf_at(inner_x_pos, "loop variable %v now per-iteration, stack-allocated (loop inlined into %s:%d)", n, outer.filename(), outer.lico.line())
                    }
                }
            }
        }
        for l in loops {
            let mutable pos = l.loop.pos()
            let mutable last = l.last
            let mutable loop_kind = "range"
            {
                let (_, ok) = try_as<&ir::ForStmt>(l.loop)
                if ok {
                    loop_kind = "for"
                }
            }
            if logopt::enabled() {
                logopt::log_opt_range(pos, last, "loop-modified-" + loop_kind, "loopvar", ir::func_name(l.curfn))
            }
            if print and 4 <= base::debug.loop_var {
                let inner = base::ctxt.innermost_pos(pos)
                let outer = base::ctxt.outermost_pos(pos)
                if inner == outer {
                    base::warnf_at(pos, "%s loop ending at %d:%d was modified", loop_kind, last.lico.line(), last.lico.col())
                } else {
                    pos = true_inlined_pos(inner)
                    last = true_inlined_pos(base::ctxt.innermost_pos(last))
                    base::warnf_at(pos, "%s loop ending at %d:%d was modified (loop inlined into %s:%d)", loop_kind, last.lico.line(), last.lico.col(), outer.filename(), outer.lico.line())
                }
            }
        }
    }
}

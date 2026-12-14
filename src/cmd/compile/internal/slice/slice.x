// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/slice/slice.go
module slice

import cmd.compile.internal.base
import cmd.compile.internal.escape
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata

export function funcs(all: [&ir::Func]) {
    if base::flag.n != 0 {
        return
    }
    for fn in all {
        analyze(fn)
    }
    for fn in all {
        if ir::match_ast_dump(fn, "slice") {
            ir::ast_dump(fn, "slice, " + ir::func_name(fn))
        }
    }
}

function analyze(fn: &ir::Func) {
    struct SliceInfo {
        s: &ir::Name,
        ok_uses: int32,
        all_uses: int32,
        transition: ir::Stmt,
        appends: [&ir::CallExpr],
        append_weight: integer,
        decl_depth: integer,
        cap_used: boolean,
    }
    let mutable have_local_slice = false
    let max_stack_size = base::debug.variable_make_threshold as int64
    let mutable named_rets: [&ir::Name] = nil
    for s in fn.dcl {
        if not s.mini_expr.type().is_slice() {
            continue
        }
        if s.mini_expr.type().elem().size() > max_stack_size {
            continue
        }
        if not base::variable_make_hash.match_pos(s.mini_expr.mini_node.pos(), nil) {
            continue
        }
        s.opt = &SliceInfo { s: s }
        have_local_slice = true
        if s.class == ir::PPARAMOUT {
            named_rets = named_rets.appending(s)
        }
    }
    if not have_local_slice {
        return
    }
    let mutable loop_depth = 0
    let tracking = function(n: ir::Node) -> &SliceInfo {
        if n == nil or n.op() != ir::ONAME {
            return nil
        }
        let s = assert_as<&ir::Name>(n)
        if s.opt == nil {
            return nil
        }
        return assert_as<&SliceInfo>(s.opt)
    }
    let add_transition = function(mutable i: &SliceInfo, loc: ir::Stmt) {
        if i.transition != nil {
            i.s.opt = nil
            return
        }
        if loop_depth > i.decl_depth {
            i.s.opt = nil
            return
        }
        i.transition = loc
    }
    let assign = function(x: ir::Node, y: ir::Node, stmt: ir::Stmt) {
        {
            let mutable i = tracking(x)
            if i != nil {
                if y == nil or y.op() == ir::ONIL {
                    i.ok_uses += 1
                } else if y.op() == ir::OSLICELIT {
                    i.ok_uses += 1
                    i.cap_used = true
                } else if y.op() == ir::OSLICE {
                    let y = assert_as<&ir::SliceExpr>(y)
                    if y.x == i.s {
                        i.ok_uses += 2
                        i.cap_used = true
                    }
                } else if y.op() == ir::OAPPEND {
                    let y = assert_as<&ir::CallExpr>(y)
                    if y.args[0] == i.s {
                        i.ok_uses += 2
                        i.appends = i.appends.appending(y)
                        i.append_weight += 1 + loop_depth - i.decl_depth
                    }
                }
            }
        }
        {
            let mutable i = tracking(y)
            if i != nil {
                i.ok_uses += 1
                add_transition(i, stmt)
            }
        }
    }
    let mutable do: (ir::Node) -> boolean = nil
    do = function(n: ir::Node) -> boolean {
        if n == nil {
            return false
        }
        when n.op() is {
            ir::ONAME => {
                {
                    let mutable i = tracking(n)
                    if i != nil {
                        i.all_uses += 1
                    }
                }
            }
            ir::ODCL => {
                let n = assert_as<&ir::Decl>(n)
                {
                    let mutable i = tracking(n.x)
                    if i != nil {
                        i.ok_uses += 1
                        i.decl_depth = loop_depth
                    }
                }
            }
            ir::OINDEX => {
                let n = assert_as<&ir::IndexExpr>(n)
                {
                    let mutable i = tracking(n.x)
                    if i != nil {
                        i.ok_uses += 1
                    }
                }
            }
            ir::OLEN => {
                let n = assert_as<&ir::UnaryExpr>(n)
                {
                    let mutable i = tracking(n.x)
                    if i != nil {
                        i.ok_uses += 1
                    }
                }
            }
            ir::OCAP => {
                let n = assert_as<&ir::UnaryExpr>(n)
                {
                    let mutable i = tracking(n.x)
                    if i != nil {
                        i.ok_uses += 1
                        i.cap_used = true
                    }
                }
            }
            ir::OADDR => {
                let n = assert_as<&ir::AddrExpr>(n)
                let mutable x = n.x
                while x != nil {
                    when x.op() is {
                        ir::ODOT => {
                            x = (assert_as<&ir::SelectorExpr>(x)).x
                            continue
                        }
                        ir::OINDEX => {
                            let idx = assert_as<&ir::IndexExpr>(x)
                            if idx.x.type().is_array() {
                                x = idx.x
                                continue
                            }
                            {
                                let mutable i = tracking(idx.x)
                                if i != nil {
                                    i.s.opt = nil
                                }
                            }
                        }
                    }
                    break
                }
            }
            ir::ORETURN => {
                let n = assert_as<&ir::ReturnStmt>(n)
                for x in n.results {
                    {
                        let mutable i = tracking(x)
                        if i != nil {
                            i.ok_uses += 1
                            add_transition(i, n)
                        }
                    }
                }
                if n.results.length() == 0 {
                    for x in named_rets {
                        {
                            let i = tracking(x)
                            if i != nil {
                                add_transition(i, n)
                            }
                        }
                    }
                }
            }
            ir::OCALLFUNC => {
                let n = assert_as<&ir::CallExpr>(n)
                for (idx, arg) in n.args {
                    {
                        let mutable i = tracking(arg)
                        if i != nil {
                            if not arg_leak(n, idx) {
                                i.ok_uses += 1
                                i.cap_used = true
                            }
                        }
                    }
                }
            }
            ir::ORANGE => {
                let n = assert_as<&ir::RangeStmt>(n)
                {
                    let mutable i = tracking(n.x)
                    if i != nil {
                        i.ok_uses += 1
                        add_transition(i, n)
                    }
                }
            }
            ir::OAS => {
                let n = assert_as<&ir::AssignStmt>(n)
                assign(n.x, n.y, n)
            }
            ir::OAS2 => {
                let n = assert_as<&ir::AssignListStmt>(n)
                for i in 0..<n.lhs.length() {
                    assign(n.lhs[i], n.rhs[i], n)
                }
            }
            ir::OCLOSURE => {
                let n = assert_as<&ir::ClosureExpr>(n)
                for v in n.func.closure_vars {
                    do(v.outer)
                }
            }
        }
        if n.op() == ir::OFOR or n.op() == ir::ORANGE {
            loop_depth += 1
            defer function() {
                loop_depth -= 1
            }()
        }
        ir::do_children(n, do)
        return false
    }
    for stmt in fn.body {
        do(stmt)
    }
    for s in fn.dcl {
        if s.opt == nil {
            continue
        }
        let mutable i = assert_as<&SliceInfo>(s.opt)
        s.opt = nil
        if i.ok_uses != i.all_uses {
            continue
        }
        if i.transition == nil {
            continue
        }
        if i.append_weight < 2 {
            continue
        }
        let mutable move = ir::new_move_to_heap_expr(i.transition.pos(), i.s)
        if i.cap_used {
            move.preserve_capacity = true
        }
        move.r_type = reflectdata::append_elem_r_type(i.transition.pos(), i.appends[0])
        move.mini_expr.set_type(i.s.mini_expr.type())
        move.mini_expr.mini_node.set_typecheck(1)
        let mutable as = ir::new_assign_stmt(i.transition.pos(), i.s, move)
        as.mini_stmt.mini_node.set_typecheck(1)
        i.transition.ptr_init().prepend(as)
        for a in i.appends {
            a.mini_expr.mini_node.set_esc(ir::ESC_NONE)
            if i.cap_used {
                a.use_buf = true
            }
        }
    }
}

// arg_leak reports if the idx'th argument to the call n escapes anywhere
// (to the heap, another argument, return value, etc.)
// If unknown returns true.
function arg_leak(mutable n: &ir::CallExpr, mutable idx: integer) -> boolean {
    if n.mini_expr.mini_node.op() != ir::OCALLFUNC {
        return true
    }
    let mutable fn = ir::static_callee_name(ir::static_value(n.fun))
    if fn == nil {
        return true
    }
    let mutable fntype = fn.mini_expr.type()
    {
        let recv = fntype.recv()
        if recv != nil {
            if idx == 0 {
                return escape::parse_leaks(recv.note).any()
            }
            idx -= 1
        }
    }
    return escape::parse_leaks(fntype.params()[idx].note).any()
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/utils.go
module escape

import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types

function is_slice_self_assign(dst: ir::Node, src: ir::Node) -> boolean {
    let mutable dst_x: ir::Node = nil
    when dst.op() is {
        ir::ODEREF => {
            let dst = assert_as<&ir::StarExpr>(dst)
            dst_x = dst.x
        }
        ir::ODOTPTR => {
            let dst = assert_as<&ir::SelectorExpr>(dst)
            dst_x = dst.x
        }
        _ => {
            return false
        }
    }
    if dst_x.op() != ir::ONAME {
        return false
    }
    when src.op() is {
        ir::OSLICE | ir::OSLICE3 | ir::OSLICESTR => {
        }
        ir::OSLICEARR | ir::OSLICE3_ARR => {
            let src = assert_as<&ir::SliceExpr>(src)
            if src.x.op() == ir::OADDR {
                return false
            }
        }
        _ => {
            return false
        }
    }
    let mutable base_x: ir::Node = nil
    {
        let base = (assert_as<&ir::SliceExpr>(src)).x
        when base.op() is {
            ir::ODEREF => {
                let base = assert_as<&ir::StarExpr>(base)
                base_x = base.x
            }
            ir::ODOTPTR => {
                let base = assert_as<&ir::SelectorExpr>(base)
                base_x = base.x
            }
            _ => {
                return false
            }
        }
    }
    if base_x.op() != ir::ONAME {
        return false
    }
    return assert_as<&ir::Name>(dst_x) == assert_as<&ir::Name>(base_x)
}

// is_self_assign reports whether assignment from src to dst can
// be ignored by the escape analysis as it's effectively a self-assignment.
function is_self_assign(dst: ir::Node, src: ir::Node) -> boolean {
    if is_slice_self_assign(dst, src) {
        return true
    }
    if dst == nil or src == nil or dst.op() != src.op() {
        return false
    }
    when dst.op() is {
        ir::ODOT | ir::ODOTPTR => {
            let dst = assert_as<&ir::SelectorExpr>(dst)
            let src = assert_as<&ir::SelectorExpr>(src)
            return ir::same_safe_expr(dst.x, src.x)
        }
        ir::OINDEX => {
            let dst = assert_as<&ir::IndexExpr>(dst)
            let src = assert_as<&ir::IndexExpr>(src)
            if may_affect_memory(dst.index) or may_affect_memory(src.index) {
                return false
            }
            return ir::same_safe_expr(dst.x, src.x)
        }
        _ => {
            return false
        }
    }
}

// may_affect_memory reports whether evaluation of n may affect the program's
// memory state. If the expression can't affect memory state, then it can be
// safely ignored by the escape analysis.
function may_affect_memory(n: ir::Node) -> boolean {
    when n.op() is {
        ir::ONAME | ir::OLITERAL | ir::ONIL => {
            return false
        }
        ir::OADD | ir::OSUB | ir::OOR | ir::OXOR | ir::OMUL | ir::OLSH | ir::ORSH | ir::OAND | ir::OANDNOT | ir::ODIV | ir::OMOD => {
            let n = assert_as<&ir::BinaryExpr>(n)
            return may_affect_memory(n.x) or may_affect_memory(n.y)
        }
        ir::OINDEX => {
            let n = assert_as<&ir::IndexExpr>(n)
            return may_affect_memory(n.x) or may_affect_memory(n.index)
        }
        ir::OCONVNOP | ir::OCONV => {
            let n = assert_as<&ir::ConvExpr>(n)
            return may_affect_memory(n.x)
        }
        ir::OLEN | ir::OCAP | ir::ONOT | ir::OBITNOT | ir::OPLUS | ir::ONEG => {
            let n = assert_as<&ir::UnaryExpr>(n)
            return may_affect_memory(n.x)
        }
        ir::ODOT | ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            return may_affect_memory(n.x)
        }
        ir::ODEREF => {
            let n = assert_as<&ir::StarExpr>(n)
            return may_affect_memory(n.x)
        }
        _ => {
            return true
        }
    }
}

// heap_alloc_reason returns the reason the given Node must be heap
// allocated, or the empty string if it doesn't.
export function heap_alloc_reason(n: ir::Node) -> string {
    if n == nil or n.type() == nil {
        return ""
    }
    if n.op() == ir::ONAME {
        let n = assert_as<&ir::Name>(n)
        if n.class == ir::PPARAM or n.class == ir::PPARAMOUT {
            return ""
        }
    }
    if n.type().size() > ir::max_stack_var_size {
        return "too large for stack"
    }
    if n.type().alignment() > types::ptr_size as int64 {
        return "too aligned for stack"
    }
    if (n.op() == ir::ONEW or n.op() == ir::OPTRLIT) and n.type().elem().size() > ir::max_implicit_stack_var_size {
        return "too large for stack"
    }
    if (n.op() == ir::ONEW or n.op() == ir::OPTRLIT) and n.type().elem().alignment() > types::ptr_size as int64 {
        return "too aligned for stack"
    }
    if n.op() == ir::OCLOSURE and typecheck::closure_type(assert_as<&ir::ClosureExpr>(n)).size() > ir::max_implicit_stack_var_size {
        return "too large for stack"
    }
    if n.op() == ir::OMETHVALUE and typecheck::method_value_type(assert_as<&ir::SelectorExpr>(n)).size() > ir::max_implicit_stack_var_size {
        return "too large for stack"
    }
    if n.op() == ir::OMAKESLICE {
        let mutable n = assert_as<&ir::MakeExpr>(n)
        let mutable r = n.cap
        if n.cap == nil {
            r = n.len
        }
        let mutable elem = n.mini_expr.type().elem()
        if elem.size() == 0 {
            return "zero-sized element"
        }
        if not ir::is_small_int_const(r) {
            return ""
        }
        if ir::int64_val(r) > ir::max_implicit_stack_var_size / elem.size() {
            return "too large for stack"
        }
    }
    return ""
}

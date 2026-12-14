// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package compare contains code for generating comparison
// routines for structs, strings and interfaces.

// Translated from go1.27.5 src/cmd/compile/internal/compare/compare.go
module compare

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import fmt
import math.bits
import sort

// is_regular_memory reports whether t can be compared/hashed as regular memory.
export function is_regular_memory(t: &types::Type) -> boolean {
    return types::alg_type(t) == types::AMEM
}

// memrun finds runs of struct fields for which memory-only algs are appropriate.
// t is the parent struct type, and start is the field index at which to start the run.
// size is the length in bytes of the memory included in the run.
// next is the index just after the end of the memory run.
export function memrun(mutable t: &types::Type, start: integer) -> (int64, integer) {
    let mutable next: integer = 0
    next = start
    loop {
        next += 1
        if next == t.num_fields() {
            break
        }
        if types::is_padded_field(t, next - 1) {
            break
        }
        {
            let mutable f = t.field(next)
            if f.sym.is_blank() or not is_regular_memory(f.type) {
                break
            }
        }
        if base::ctxt.arch.arch.alignment > 1 {
            let mutable align = t.alignment()
            {
                let off = t.field(start).offset
                if off & (align - 1) != 0 {
                    align = 1 << (bits::trailing_zeros64(off as uint64) as uint)
                }
            }
            let size = t.field(next).end() - t.field(start).offset
            if size > align {
                break
            }
        }
    }
    return (t.field(next - 1).end() - t.field(start).offset, next)
}

// eq_can_panic reports whether == on type t could panic (has an interface somewhere).
// t must be comparable.
export function eq_can_panic(mutable t: &types::Type) -> boolean {
    when t.kind() is {
        types::TINTER => {
            return true
        }
        types::TARRAY => {
            return eq_can_panic(t.elem())
        }
        types::TSTRUCT => {
            for f in t.fields() {
                if not f.sym.is_blank() and eq_can_panic(f.type) {
                    return true
                }
            }
            return false
        }
        _ => {
            return false
        }
    }
}

// eq_struct_cost returns the cost of an equality comparison of two structs.
// The cost is determined using an algorithm which takes into consideration
// the size of the registers in the current architecture and the size of the
// memory-only fields in the struct.
export function eq_struct_cost(mutable t: &types::Type) -> int64 {
    let mutable cost = 0 as int64
    {
        let mutable i = 0
        let fields = t.fields()
        while i < fields.length() {
            let mutable f = fields[i]
            if f.sym.is_blank() {
                i += 1
                continue
            }
            let (n, _, next) = eq_struct_field_cost(t, i)
            cost += n
            i = next
        }
    }
    return cost
}

// eq_struct_field_cost returns the cost of an equality comparison of two struct fields.
// t is the parent struct type, and i is the index of the field in the parent struct type.
// eqStructFieldCost may compute the cost of several adjacent fields at once. It returns
// the cost, the size of the set of fields it computed the cost for (in bytes), and the
// index of the first field not part of the set of fields for which the cost
// has already been calculated.
function eq_struct_field_cost(mutable t: &types::Type, i: integer) -> (int64, int64, integer) {
    let mutable cost = 0 as int64
    let reg_size = types::reg_size as int64
    let mutable size: int64 = 0
    let mutable next: integer = 0
    if base::ctxt.arch.arch.can_merge_loads {
        (size, next) = memrun(t, i)
        cost = size / reg_size
        if size % reg_size != 0 {
            cost += 1
        }
        return (cost, size, next)
    }
    let mutable ft = t.field(i).type
    size = ft.size()
    next = i + 1
    return (calculate_cost_for_type(ft), size, next)
}

function calculate_cost_for_type(mutable t: &types::Type) -> int64 {
    let mutable cost: int64 = 0
    when t.kind() is {
        types::TSTRUCT => {
            return eq_struct_cost(t)
        }
        types::TSLICE => {
            base::fatalf("calculateCostForType: unexpected slice type")
        }
        types::TARRAY => {
            let elem_cost = calculate_cost_for_type(t.elem())
            cost = t.num_elem() * elem_cost
        }
        types::TSTRING | types::TINTER | types::TCOMPLEX64 | types::TCOMPLEX128 => {
            cost = 2
        }
        types::TINT64 | types::TUINT64 => {
            cost = 8 / (types::reg_size as int64)
        }
        _ => {
            cost = 1
        }
    }
    return cost
}

// eq_struct compares two structs np and nq for equality.
// It works by building a list of boolean conditions to satisfy.
// Conditions must be evaluated in the returned order and
// properly short-circuited by the caller.
// The first return value is the flattened list of conditions,
// the second value is a boolean indicating whether any of the
// comparisons could panic.
export function eq_struct(mutable t: &types::Type, np: ir::Node, nq: ir::Node) -> ([ir::Node], boolean) {
    let mutable conds: [[ir::Node]] = nil
    conds = conds.appending([])
    let and_also = function(n: ir::Node) {
        let i = conds.length() - 1
        conds[i] = conds[i].appending(n)
    }
    {
        let mutable i = 0
        let fields = t.fields()
        while i < fields.length() {
            let mutable f = fields[i]
            if f.sym.is_blank() {
                i += 1
                continue
            }
            let type_can_panic = eq_can_panic(f.type)
            if not is_regular_memory(f.type) {
                if type_can_panic {
                    conds = conds.appending([])
                }
                when {
                    f.type.is_string() => {
                        let p = typecheck::dot_field(base::pos, typecheck::expr(np), i)
                        let q = typecheck::dot_field(base::pos, typecheck::expr(nq), i)
                        let (eqlen, eqmem) = eq_string(p, q)
                        and_also(eqlen)
                        and_also(eqmem)
                    }
                    _ => {
                        and_also(eqfield(np, nq, i))
                    }
                }
                if type_can_panic {
                    conds = conds.appending([])
                }
                i += 1
                continue
            }
            let (cost, size, next) = eq_struct_field_cost(t, i)
            if cost <= 4 {
                {
                    let mutable j = i
                    while j < next {
                        and_also(eqfield(np, nq, j))
                        j += 1
                    }
                }
            } else {
                let cc = eqmem(np, nq, i, size)
                and_also(cc)
            }
            i = next
        }
    }
    let mutable flat_conds: [ir::Node] = nil
    for c in conds {
        let is_call = function(n: ir::Node) -> boolean {
            return n.op() == ir::OCALL or n.op() == ir::OCALLFUNC
        }
        sort::slice_stable(c, function(i: integer, j: integer) -> boolean {
            return not is_call(c[i]) and is_call(c[j])
        })
        flat_conds = flat_conds.extend(c)
    }
    return (flat_conds, conds.length() > 1)
}

// eq_string returns the nodes
// s.length() == t.length()
// and
// memequal(s.ptr, t.ptr, s.length())
// which can be used to construct string equality comparison.
// eqlen must be evaluated before eqmem, and shortcircuiting is required.
export function eq_string(mutable s: ir::Node, mutable t: ir::Node) -> (&ir::BinaryExpr, &ir::CallExpr) {
    s = typecheck::conv(s, types::types[types::TSTRING])
    t = typecheck::conv(t, types::types[types::TSTRING])
    let sptr = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUNSAFEPTR], ir::new_unary_expr(base::pos, ir::OSPTR, s))
    let tptr = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUNSAFEPTR], ir::new_unary_expr(base::pos, ir::OSPTR, t))
    let slen = typecheck::conv(ir::new_unary_expr(base::pos, ir::OLEN, s), types::types[types::TUINTPTR])
    let tlen = typecheck::conv(ir::new_unary_expr(base::pos, ir::OLEN, t), types::types[types::TUINTPTR])
    let probably_constant = function(mutable n: ir::Node) -> boolean {
        if n.op() == ir::OCONVNOP {
            n = (assert_as<&ir::ConvExpr>(n)).x
        }
        if n.op() == ir::OLITERAL {
            return true
        }
        if n.op() != ir::ONAME {
            return false
        }
        let name = assert_as<&ir::Name>(n)
        if name.class != ir::PAUTO {
            return false
        }
        {
            let def = name.defn
            if def == nil {
                return true
            } else if def.op() == ir::OAS and ((assert_as<&ir::AssignStmt>(def)).y == nil or (assert_as<&ir::AssignStmt>(def)).y.op() == ir::OLITERAL) {
                return true
            }
        }
        return false
    }
    let mutable cmplen = slen
    if probably_constant(t) and not probably_constant(s) {
        cmplen = tlen
    }
    let fn = typecheck::lookup_runtime("memequal")
    let call = assert_as<&ir::CallExpr>(typecheck::call(base::pos, fn, [sptr, tptr, ir::copy(cmplen)], false))
    let mutable cmp = ir::new_binary_expr(base::pos, ir::OEQ, slen, tlen)
    cmp = assert_as<&ir::BinaryExpr>(typecheck::expr(cmp))
    cmp.mini_expr.set_type(types::types[types::TBOOL])
    return (cmp, call)
}

// eq_interface returns the nodes
// s.tab == t.tab (or s.typ == t.typ, as appropriate)
// and
// ifaceeq(s.tab, s.data, t.data) (or efaceeq(s.typ, s.data, t.data), as appropriate)
// which can be used to construct interface equality comparison.
// eqtab must be evaluated before eqdata, and shortcircuiting is required.
export function eq_interface(s: ir::Node, t: ir::Node) -> (&ir::BinaryExpr, &ir::CallExpr) {
    if not types::identical(s.type(), t.type()) {
        base::fatalf("EqInterface %v %v", s.type(), t.type())
    }
    let mutable fn: ir::Node = nil
    if s.type().is_empty_interface() {
        fn = typecheck::lookup_runtime("efaceeq")
    } else {
        fn = typecheck::lookup_runtime("ifaceeq")
    }
    let stab = ir::new_unary_expr(base::pos, ir::OITAB, s)
    let ttab = ir::new_unary_expr(base::pos, ir::OITAB, t)
    let mutable sdata = ir::new_unary_expr(base::pos, ir::OIDATA, s)
    let mutable tdata = ir::new_unary_expr(base::pos, ir::OIDATA, t)
    sdata.mini_expr.set_type(types::types[types::TUNSAFEPTR])
    tdata.mini_expr.set_type(types::types[types::TUNSAFEPTR])
    sdata.mini_expr.mini_node.set_typecheck(1)
    tdata.mini_expr.mini_node.set_typecheck(1)
    let call = assert_as<&ir::CallExpr>(typecheck::call(base::pos, fn, [stab, sdata, tdata], false))
    let mutable cmp = ir::new_binary_expr(base::pos, ir::OEQ, stab, ttab)
    cmp = assert_as<&ir::BinaryExpr>(typecheck::expr(cmp))
    cmp.mini_expr.set_type(types::types[types::TBOOL])
    return (cmp, call)
}

// eqfield returns the node
// p.field == q.field
function eqfield(p: ir::Node, q: ir::Node, field: integer) -> ir::Node {
    let nx = typecheck::dot_field(base::pos, typecheck::expr(p), field)
    let ny = typecheck::dot_field(base::pos, typecheck::expr(q), field)
    return typecheck::expr(ir::new_binary_expr(base::pos, ir::OEQ, nx, ny))
}

// eqmem returns the node
// memequal(&p.field, &q.field, size)
function eqmem(p: ir::Node, q: ir::Node, field: integer, size: int64) -> ir::Node {
    let nx = typecheck::expr(typecheck::nod_addr(typecheck::dot_field(base::pos, p, field)))
    let ny = typecheck::expr(typecheck::nod_addr(typecheck::dot_field(base::pos, q, field)))
    let (fn, needsize) = eqmemfunc(size, nx.type().elem())
    let mutable call = ir::new_call_expr(base::pos, ir::OCALL, fn, nil)
    call.args.append(nx)
    call.args.append(ny)
    if needsize {
        call.args.append(ir::new_int(base::pos, size))
    }
    return call
}

function eqmemfunc(mutable size: int64, mutable t: &types::Type) -> (&ir::Name, boolean) {
    if not base::ctxt.arch.arch.can_merge_loads and t.alignment() < base::ctxt.arch.arch.alignment as int64 and t.alignment() < t.size() {
        size = 0
    }
    when size is {
        1 | 2 | 4 | 8 | 16 => {
            let buf = fmt::sprintf("memequal%d", (size as integer) * 8)
            return (typecheck::lookup_runtime(buf, t, t), false)
        }
    }
    return (typecheck::lookup_runtime("memequal", t, t), true)
}

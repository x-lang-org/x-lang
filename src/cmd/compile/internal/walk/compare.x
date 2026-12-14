// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/compare.go
module walk

import encoding.binary
import fmt
import go.constant
import hash.fnv
import io
import cmd.compile.internal.base
import cmd.compile.internal.compare
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.ssagen
import cmd.compile.internal.typecheck
import cmd.compile.internal.types

function fake_pc(n: ir::Node) -> ir::Node {
    let hash = fnv::new32()
    io::write_string(hash, base::ctxt.pkgpath)
    io::write_string(hash, base::ctxt.pos_table.pos(n.pos()).abs_filename())
    binary::write(hash, binary::little_endian, n.pos().lico.line() as int64)
    binary::write(hash, binary::little_endian, n.pos().lico.col() as int64)
    io::write_string(hash, fmt::sprintf("%v", n))
    return ir::new_int(base::pos, hash.sum32() as int64)
}

// The result of walkCompare MUST be assigned back to n, e.g.
// n.Left = walkCompare(n.Left, init)
function walk_compare(mutable n: &ir::BinaryExpr, mutable init: &ir::Nodes) -> ir::Node {
    if n.x.type().is_interface() and n.y.type().is_interface() and n.x.op() != ir::ONIL and n.y.op() != ir::ONIL {
        return walk_compare_interface(n, init)
    }
    if n.x.type().is_string() and n.y.type().is_string() {
        return walk_compare_string(n, init)
    }
    n.x = walk_expr(n.x, init)
    n.y = walk_expr(n.y, init)
    if n.x.type().is_interface() != n.y.type().is_interface() {
        let mutable l = cheap_expr(n.x, init)
        let mutable r = cheap_expr(n.y, init)
        if n.y.type().is_interface() {
            (l, r) = (r, l)
        }
        let eq = n.mini_expr.mini_node.op()
        let mutable andor = ir::OOROR
        if eq == ir::OEQ {
            andor = ir::OANDAND
        }
        let mutable eqtype: ir::Node = nil
        let mutable tab = ir::new_unary_expr(base::pos, ir::OITAB, l)
        let rtyp = reflectdata::compare_r_type(base::pos, n)
        if l.type().is_empty_interface() {
            tab.mini_expr.set_type(types::new_ptr(types::types[types::TUINT8]))
            tab.mini_expr.mini_node.set_typecheck(1)
            eqtype = ir::new_binary_expr(base::pos, eq, tab, rtyp)
        } else {
            let nonnil = ir::new_binary_expr(base::pos, brcom(eq), typecheck::nod_nil(), tab)
            let match = ir::new_binary_expr(base::pos, eq, itab_type(tab), rtyp)
            eqtype = ir::new_logical_expr(base::pos, andor, nonnil, match)
        }
        let eqdata = ir::new_binary_expr(base::pos, eq, iface_data(n.mini_expr.mini_node.pos(), l, r.type()), r)
        let expr = ir::new_logical_expr(base::pos, andor, eqtype, eqdata)
        return finish_compare(n, expr, init)
    }
    let mutable t = n.x.type()
    let mutable inline: boolean = false
    let mutable maxcmpsize = 4 as int64
    let unaligned_load = ssagen::arch.link_arch.arch.can_merge_loads
    if unaligned_load {
        maxcmpsize = 2 * (ssagen::arch.link_arch.arch.reg_size as int64)
    }
    when t.kind() is {
        types::TARRAY => {
            inline = t.num_elem() <= 1 or (types::is_simple[t.elem().kind()] and (t.num_elem() <= 4 or t.elem().size() * t.num_elem() <= maxcmpsize))
        }
        types::TSTRUCT => {
            inline = compare::eq_struct_cost(t) <= 4
        }
        _ => {
            if base::debug.libfuzzer != 0 and t.is_integer() and (n.x.name() == nil or not n.x.name().libfuzzer8_bit_counter()) {
                n.x = cheap_expr(n.x, init)
                n.y = cheap_expr(n.y, init)
                let mutable l = n.x
                let mutable r = n.y
                if r.op() == ir::OLITERAL {
                    (l, r) = (r, l)
                }
                let constcmp = l.op() == ir::OLITERAL and r.op() != ir::OLITERAL
                let mutable fn: string = ""
                let mutable param_type: &types::Type = nil
                when t.size() is {
                    1 => {
                        fn = "libfuzzerTraceCmp1"
                        if constcmp {
                            fn = "libfuzzerTraceConstCmp1"
                        }
                        param_type = types::types[types::TUINT8]
                    }
                    2 => {
                        fn = "libfuzzerTraceCmp2"
                        if constcmp {
                            fn = "libfuzzerTraceConstCmp2"
                        }
                        param_type = types::types[types::TUINT16]
                    }
                    4 => {
                        fn = "libfuzzerTraceCmp4"
                        if constcmp {
                            fn = "libfuzzerTraceConstCmp4"
                        }
                        param_type = types::types[types::TUINT32]
                    }
                    8 => {
                        fn = "libfuzzerTraceCmp8"
                        if constcmp {
                            fn = "libfuzzerTraceConstCmp8"
                        }
                        param_type = types::types[types::TUINT64]
                    }
                    _ => {
                        base::fatalf("unexpected integer size %d for %v", t.size(), t)
                    }
                }
                init.append(mkcall(fn, nil, init, tracecmp_arg(l, param_type, init), tracecmp_arg(r, param_type, init), fake_pc(n)))
            }
            return n
        }
    }
    let mutable cmpl = n.x
    while cmpl != nil and cmpl.op() == ir::OCONVNOP {
        cmpl = (assert_as<&ir::ConvExpr>(cmpl)).x
    }
    let mutable cmpr = n.y
    while cmpr != nil and cmpr.op() == ir::OCONVNOP {
        cmpr = (assert_as<&ir::ConvExpr>(cmpr)).x
    }
    if not inline {
        if not ir::is_addressable(cmpl) or not ir::is_addressable(cmpr) {
            base::fatalf("arguments of comparison must be lvalues - %v %v", cmpl, cmpr)
        }
        let (fn, needs_length) = reflectdata::eq_for(t)
        let mutable call = ir::new_call_expr(base::pos, ir::OCALL, fn, nil)
        let addr_cmp_l = typecheck::nod_addr(cmpl)
        let addr_cmp_r = typecheck::nod_addr(cmpr)
        if not types::is_no_race_pkg(types::local_pkg) and base::flag.race {
            let ptr_l = typecheck::conv(typecheck::conv(addr_cmp_l, types::types[types::TUNSAFEPTR]), types::types[types::TUINTPTR])
            let ptr_r = typecheck::conv(typecheck::conv(addr_cmp_r, types::types[types::TUNSAFEPTR]), types::types[types::TUINTPTR])
            let race_fn = typecheck::lookup_runtime("racereadrange")
            let size = ir::new_int(base::pos, t.size())
            call.mini_expr.ptr_init().append(mkcall1(race_fn, nil, init, ptr_l, size))
            call.mini_expr.ptr_init().append(mkcall1(race_fn, nil, init, ptr_r, size))
        }
        call.args.append(typecheck::conv(addr_cmp_l, types::types[types::TUNSAFEPTR]))
        call.args.append(typecheck::conv(addr_cmp_r, types::types[types::TUNSAFEPTR]))
        if needs_length {
            call.args.append(ir::new_int(base::pos, t.size()))
        }
        let mutable res = call as ir::Node
        if n.mini_expr.mini_node.op() != ir::OEQ {
            res = ir::new_unary_expr(base::pos, ir::ONOT, res)
        }
        return finish_compare(n, res, init)
    }
    let mutable andor = ir::OANDAND
    if n.mini_expr.mini_node.op() == ir::ONE {
        andor = ir::OOROR
    }
    let mutable expr: ir::Node = nil
    let comp = function(el: ir::Node, er: ir::Node) {
        let a = ir::new_binary_expr(base::pos, n.mini_expr.mini_node.op(), el, er)
        if expr == nil {
            expr = a
        } else {
            expr = ir::new_logical_expr(base::pos, andor, expr, a)
        }
    }
    let and_also = function(cond: ir::Node) {
        if expr == nil {
            expr = cond
        } else {
            expr = ir::new_logical_expr(base::pos, andor, expr, cond)
        }
    }
    cmpl = safe_expr(cmpl, init)
    cmpr = safe_expr(cmpr, init)
    if t.is_struct() {
        let (conds, _) = compare::eq_struct(t, cmpl, cmpr)
        if n.mini_expr.mini_node.op() == ir::OEQ {
            for cond in conds {
                and_also(cond)
            }
        } else {
            for cond in conds {
                let not_cond = ir::new_unary_expr(base::pos, ir::ONOT, cond)
                and_also(not_cond)
            }
        }
    } else {
        let mutable step = 1 as int64
        let mutable remains = t.num_elem() * t.elem().size()
        let combine64bit = unaligned_load and types::reg_size == 8 and t.elem().size() <= 4 and t.elem().is_integer()
        let combine32bit = unaligned_load and t.elem().size() <= 2 and t.elem().is_integer()
        let combine16bit = unaligned_load and t.elem().size() == 1 and t.elem().is_integer()
        {
            let mutable i = 0 as int64
            while remains > 0 {
                let mutable conv_type: &types::Type = nil
                when {
                    remains >= 8 and combine64bit => {
                        conv_type = types::types[types::TINT64]
                        step = 8 / t.elem().size()
                    }
                    remains >= 4 and combine32bit => {
                        conv_type = types::types[types::TUINT32]
                        step = 4 / t.elem().size()
                    }
                    remains >= 2 and combine16bit => {
                        conv_type = types::types[types::TUINT16]
                        step = 2 / t.elem().size()
                    }
                    _ => {
                        step = 1
                    }
                }
                if step == 1 {
                    comp(ir::new_index_expr(base::pos, cmpl, ir::new_int(base::pos, i)), ir::new_index_expr(base::pos, cmpr, ir::new_int(base::pos, i)))
                    i += 1
                    remains -= t.elem().size()
                } else {
                    let elem_type = t.elem().to_unsigned()
                    let mutable cmplw = ir::new_index_expr(base::pos, cmpl, ir::new_int(base::pos, i)) as ir::Node
                    cmplw = typecheck::conv(cmplw, elem_type)
                    cmplw = typecheck::conv(cmplw, conv_type)
                    let mutable cmprw = ir::new_index_expr(base::pos, cmpr, ir::new_int(base::pos, i)) as ir::Node
                    cmprw = typecheck::conv(cmprw, elem_type)
                    cmprw = typecheck::conv(cmprw, conv_type)
                    {
                        let mutable offset = 1 as int64
                        while offset < step {
                            let mutable lb = ir::new_index_expr(base::pos, cmpl, ir::new_int(base::pos, i + offset)) as ir::Node
                            lb = typecheck::conv(lb, elem_type)
                            lb = typecheck::conv(lb, conv_type)
                            lb = ir::new_binary_expr(base::pos, ir::OLSH, lb, ir::new_int(base::pos, 8 * t.elem().size() * offset))
                            cmplw = ir::new_binary_expr(base::pos, ir::OOR, cmplw, lb)
                            let mutable rb = ir::new_index_expr(base::pos, cmpr, ir::new_int(base::pos, i + offset)) as ir::Node
                            rb = typecheck::conv(rb, elem_type)
                            rb = typecheck::conv(rb, conv_type)
                            rb = ir::new_binary_expr(base::pos, ir::OLSH, rb, ir::new_int(base::pos, 8 * t.elem().size() * offset))
                            cmprw = ir::new_binary_expr(base::pos, ir::OOR, cmprw, rb)
                            offset += 1
                        }
                    }
                    comp(cmplw, cmprw)
                    i += step
                    remains -= step * t.elem().size()
                }
            }
        }
    }
    if expr == nil {
        expr = ir::new_bool(base::pos, n.mini_expr.mini_node.op() == ir::OEQ)
        let a1 = typecheck::stmt(ir::new_assign_stmt(base::pos, ir::blank_node, cmpl))
        let a2 = typecheck::stmt(ir::new_assign_stmt(base::pos, ir::blank_node, cmpr))
        init.append(a1, a2)
    }
    return finish_compare(n, expr, init)
}

function walk_compare_interface(mutable n: &ir::BinaryExpr, init: &ir::Nodes) -> ir::Node {
    let swap = n.x.op() != ir::OCONVIFACE and n.y.op() == ir::OCONVIFACE
    n.y = cheap_expr(n.y, init)
    n.x = cheap_expr(n.x, init)
    if swap {
        (n.x, n.y) = (n.y, n.x)
    }
    let (mutable eqtab, eqdata) = compare::eq_interface(n.x, n.y)
    let mutable cmp: ir::Node = nil
    if n.mini_expr.mini_node.op() == ir::OEQ {
        cmp = ir::new_logical_expr(base::pos, ir::OANDAND, eqtab, eqdata)
    } else {
        eqtab.set_op(ir::ONE)
        cmp = ir::new_logical_expr(base::pos, ir::OOROR, eqtab, ir::new_unary_expr(base::pos, ir::ONOT, eqdata))
    }
    return finish_compare(n, cmp, init)
}

function walk_compare_string(mutable n: &ir::BinaryExpr, mutable init: &ir::Nodes) -> ir::Node {
    if base::debug.libfuzzer != 0 {
        if not ir::is_const(n.x, constant::STRING) or not ir::is_const(n.y, constant::STRING) {
            let fn = "libfuzzerHookStrCmp"
            n.x = cheap_expr(n.x, init)
            n.y = cheap_expr(n.y, init)
            let param_type = types::types[types::TSTRING]
            init.append(mkcall(fn, nil, init, tracecmp_arg(n.x, param_type, init), tracecmp_arg(n.y, param_type, init), fake_pc(n)))
        }
    }
    let mutable cs: ir::Node = nil
    let mutable ncs: ir::Node = nil
    when {
        ir::is_const(n.x, constant::STRING) and ir::is_const(n.y, constant::STRING) => {
        }
        ir::is_const(n.x, constant::STRING) => {
            cs = n.x
            ncs = n.y
        }
        ir::is_const(n.y, constant::STRING) => {
            cs = n.y
            ncs = n.x
        }
    }
    if cs != nil {
        let mutable cmp = n.mini_expr.mini_node.op()
        if ir::is_const(n.x, constant::STRING) {
            cmp = brrev(cmp)
        }
        let mutable max_rewrite_len = 6
        let can_combine_loads = ssagen::arch.link_arch.arch.can_merge_loads
        let mutable combine64bit = false
        if can_combine_loads {
            max_rewrite_len = 2 * ssagen::arch.link_arch.arch.reg_size
            combine64bit = ssagen::arch.link_arch.arch.reg_size >= 8
        }
        let mutable and_also: ir::Op = 0
        when cmp is {
            ir::OEQ => {
                and_also = ir::OANDAND
            }
            ir::ONE => {
                and_also = ir::OOROR
            }
            _ => {
                max_rewrite_len = 0
            }
        }
        {
            let s = ir::string_val(cs)
            if s.length() <= max_rewrite_len {
                if s.length() > 0 {
                    ncs = safe_expr(ncs, init)
                }
                let mutable r = ir::new_binary_expr(base::pos, cmp, ir::new_unary_expr(base::pos, ir::OLEN, ncs), ir::new_int(base::pos, s.length() as int64)) as ir::Node
                let mutable remains = s.length()
                {
                    let mutable i = 0
                    while remains > 0 {
                        if remains == 1 or not can_combine_loads {
                            let cb = ir::new_int(base::pos, s[i] as int64)
                            let ncb = ir::new_index_expr(base::pos, ncs, ir::new_int(base::pos, i as int64))
                            r = ir::new_logical_expr(base::pos, and_also, r, ir::new_binary_expr(base::pos, cmp, ncb, cb))
                            remains -= 1
                            i += 1
                            continue
                        }
                        let mutable step: integer = 0
                        let mutable conv_type: &types::Type = nil
                        when {
                            remains >= 8 and combine64bit => {
                                conv_type = types::types[types::TINT64]
                                step = 8
                            }
                            remains >= 4 => {
                                conv_type = types::types[types::TUINT32]
                                step = 4
                            }
                            remains >= 2 => {
                                conv_type = types::types[types::TUINT16]
                                step = 2
                            }
                        }
                        let mutable ncsubstr = typecheck::conv(ir::new_index_expr(base::pos, ncs, ir::new_int(base::pos, i as int64)), conv_type)
                        let mutable csubstr = s[i] as int64
                        {
                            let mutable offset = 1
                            while offset < step {
                                let mutable b = typecheck::conv(ir::new_index_expr(base::pos, ncs, ir::new_int(base::pos, (i + offset) as int64)), conv_type)
                                b = ir::new_binary_expr(base::pos, ir::OLSH, b, ir::new_int(base::pos, (8 * offset) as int64))
                                ncsubstr = ir::new_binary_expr(base::pos, ir::OOR, ncsubstr, b)
                                csubstr |= (s[i + offset] as int64) << ((8 * offset) as uint8)
                                offset += 1
                            }
                        }
                        let csubstr_part = ir::new_int(base::pos, csubstr)
                        r = ir::new_logical_expr(base::pos, and_also, r, ir::new_binary_expr(base::pos, cmp, csubstr_part, ncsubstr))
                        remains -= step
                        i += step
                    }
                }
                return finish_compare(n, r, init)
            }
        }
    }
    let mutable r: ir::Node = nil
    if n.mini_expr.mini_node.op() == ir::OEQ or n.mini_expr.mini_node.op() == ir::ONE {
        n.x = cheap_expr(n.x, init)
        n.y = cheap_expr(n.y, init)
        let (mutable eqlen, eqmem) = compare::eq_string(n.x, n.y)
        if n.mini_expr.mini_node.op() == ir::OEQ {
            r = ir::new_logical_expr(base::pos, ir::OANDAND, eqlen, eqmem)
        } else {
            eqlen.set_op(ir::ONE)
            r = ir::new_logical_expr(base::pos, ir::OOROR, eqlen, ir::new_unary_expr(base::pos, ir::ONOT, eqmem))
        }
    } else {
        r = mkcall("cmpstring", types::types[types::TINT], init, typecheck::conv(n.x, types::types[types::TSTRING]), typecheck::conv(n.y, types::types[types::TSTRING]))
        r = ir::new_binary_expr(base::pos, n.mini_expr.mini_node.op(), r, ir::new_int(base::pos, 0))
    }
    return finish_compare(n, r, init)
}

// The result of finishCompare MUST be assigned back to n, e.g.
// n.Left = finishCompare(n.Left, x, r, init)
function finish_compare(mutable n: &ir::BinaryExpr, mutable r: ir::Node, init: &ir::Nodes) -> ir::Node {
    r = typecheck::expr(r)
    r = typecheck::conv(r, n.mini_expr.type())
    r = walk_expr(r, init)
    return r
}

// brcom returns !(op).
// For example, brcom(==) is !=.
function brcom(op: ir::Op) -> ir::Op {
    when op is {
        ir::OEQ => {
            return ir::ONE
        }
        ir::ONE => {
            return ir::OEQ
        }
        ir::OLT => {
            return ir::OGE
        }
        ir::OGT => {
            return ir::OLE
        }
        ir::OLE => {
            return ir::OGT
        }
        ir::OGE => {
            return ir::OLT
        }
    }
    base::fatalf("brcom: no com for %v\n", op)
    return op
}

// brrev returns reverse(op).
// For example, Brrev(<) is >.
function brrev(op: ir::Op) -> ir::Op {
    when op is {
        ir::OEQ => {
            return ir::OEQ
        }
        ir::ONE => {
            return ir::ONE
        }
        ir::OLT => {
            return ir::OGT
        }
        ir::OGT => {
            return ir::OLT
        }
        ir::OLE => {
            return ir::OGE
        }
        ir::OGE => {
            return ir::OLE
        }
    }
    base::fatalf("brrev: no rev for %v\n", op)
    return op
}

function tracecmp_arg(mutable n: ir::Node, t: &types::Type, init: &ir::Nodes) -> ir::Node {
    if n.op() == ir::OLITERAL and n.type().is_signed() and ir::int64_val(n) < 0 {
        n = copy_expr(n, n.type(), init)
    }
    return typecheck::conv(n, t)
}

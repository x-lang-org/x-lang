// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/complit.go
module walk

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.ssa
import cmd.compile.internal.staticdata
import cmd.compile.internal.staticinit
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj

// walk_comp_lit walks a composite literal node:
// OARRAYLIT, OSLICELIT, OMAPLIT, OSTRUCTLIT (all CompLitExpr), or OPTRLIT (AddrExpr).
function walk_comp_lit(n: ir::Node, init: &ir::Nodes) -> ir::Node {
    if is_static_composite_literal(n) and not ssa::can_ssa(n.type()) {
        let mutable n = assert_as<&ir::CompLitExpr>(n)
        let vstat = readonlystaticname(n.mini_expr.type())
        fixedlit(INIT_KIND_STATIC, n, vstat, init)
        return typecheck::expr(vstat)
    }
    let var_ = typecheck::temp_at(base::pos, ir::cur_func, n.type())
    anylit(n, var_, init)
    return var_
}

// readonlystaticname returns a name backed by a read-only static data symbol.
function readonlystaticname(t: &types::Type) -> &ir::Name {
    let mutable n = staticinit::static_name(t)
    n.mark_readonly()
    n.linksym().attribute.set(obj::ATTR_CONTENT_ADDRESSABLE, true)
    n.linksym().attribute.set(obj::ATTR_LOCAL, true)
    return n
}

function is_simple_name(nn: ir::Node) -> boolean {
    if nn.op() != ir::ONAME or ir::is_blank(nn) {
        return false
    }
    let mutable n = assert_as<&ir::Name>(nn)
    return n.on_stack()
}

// InitGenType is a bitmap indicating the types of generation that will occur for a static value.
type InitGenType = uint8

const INIT_DYNAMIC: InitGenType = 1

const INIT_CONST: InitGenType = 2

// getdyn calculates the initGenType for n.
// If top is false, getdyn is recursing.
function getdyn(n: ir::Node, top: boolean) -> InitGenType {
    when n.op() is {
        ir::OSLICELIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            if not top {
                return INIT_DYNAMIC
            }
            if n.len / 4 > n.list.length() as int64 {
                return INIT_DYNAMIC
            }
        }
        ir::OARRAYLIT | ir::OSTRUCTLIT => {
        }
        _ => {
            if is_static_literal(n) {
                return INIT_CONST
            }
            return INIT_DYNAMIC
        }
    }
    let lit = assert_as<&ir::CompLitExpr>(n)
    let mutable mode: InitGenType = 0
    for n1 in lit.list {
        when n1.op() is {
            ir::OKEY => {
                n1 = (assert_as<&ir::KeyExpr>(n1)).value
            }
            ir::OSTRUCTKEY => {
                n1 = (assert_as<&ir::StructKeyExpr>(n1)).value
            }
        }
        mode |= getdyn(n1, false)
        if mode == INIT_DYNAMIC | INIT_CONST {
            break
        }
    }
    return mode
}

// is_static_literal reports whether n is a compile-time (non-composite)
// constant, which can be represented in the read-only data section.
function is_static_literal(n: ir::Node) -> boolean {
    return ir::is_const_node(n) and not (base::ctxt.is_fips() and n.type().is_string())
}

// is_static_composite_literal reports whether a composite literal n
// is a compile-time constant, which can be represented in the
// read-only data section.
function is_static_composite_literal(n: ir::Node) -> boolean {
    when n.op() is {
        ir::OSLICELIT => {
            return false
        }
        ir::OARRAYLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            for r in n.list {
                if r.op() == ir::OKEY {
                    r = (assert_as<&ir::KeyExpr>(r)).value
                }
                if not is_static_composite_literal(r) {
                    return false
                }
            }
            return true
        }
        ir::OSTRUCTLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            for r in n.list {
                let r = assert_as<&ir::StructKeyExpr>(r)
                if not is_static_composite_literal(r.value) {
                    return false
                }
            }
            return true
        }
        ir::ONIL => {
            return true
        }
        ir::OLITERAL => {
            return is_static_literal(n)
        }
        ir::OCONVIFACE => {
            if base::ctxt.is_fips() and base::ctxt.flag_shared {
                return false
            }
            let n = assert_as<&ir::ConvExpr>(n)
            let mutable val = n as ir::Node
            while val.op() == ir::OCONVIFACE {
                val = (assert_as<&ir::ConvExpr>(val)).x
            }
            if val.type().is_interface() {
                return val.op() == ir::ONIL
            }
            if types::is_direct_iface(val.type()) and val.op() == ir::ONIL {
                return true
            }
            return is_static_composite_literal(val)
        }
    }
    return false
}

// InitKind is a kind of static initialization: static, dynamic, or local.
// Static initialization represents literals and
// literal components of composite literals.
// Dynamic initialization represents non-literals and
// non-literal components of composite literals.
// LocalCode initialization represents initialization
// that occurs purely in generated code local to the function of use.
// Initialization code is sometimes generated in passes,
// first static then dynamic.
type InitKind = uint8

const INIT_KIND_STATIC: InitKind = 1

const INIT_KIND_DYNAMIC: InitKind = 2

const INIT_KIND_LOCAL_CODE: InitKind = 3

// fixedlit handles struct, array, and slice literals.
// TODO: expand documentation.
function fixedlit(kind: InitKind, mutable n: &ir::CompLitExpr, var_: ir::Node, init: &ir::Nodes) {
    let is_blank = var_ == ir::blank_node
    let mutable splitnode: (ir::Node) -> (ir::Node, ir::Node) = nil
    when n.mini_expr.mini_node.op() is {
        ir::OARRAYLIT | ir::OSLICELIT => {
            let mutable k: int64 = 0
            splitnode = function(mutable r: ir::Node) -> (ir::Node, ir::Node) {
                if r.op() == ir::OKEY {
                    let kv = assert_as<&ir::KeyExpr>(r)
                    k = typecheck::index_const(kv.key)
                    r = kv.value
                }
                let a = ir::new_index_expr(base::pos, var_, ir::new_int(base::pos, k))
                k += 1
                if is_blank {
                    return (ir::blank_node, r)
                }
                return (a, r)
            }
        }
        ir::OSTRUCTLIT => {
            splitnode = function(rn: ir::Node) -> (ir::Node, ir::Node) {
                let mutable r = assert_as<&ir::StructKeyExpr>(rn)
                if r.sym().is_blank() or is_blank {
                    return (ir::blank_node, r.value)
                }
                ir::set_pos(r)
                return (ir::new_selector_expr(base::pos, ir::OXDOT, var_, r.sym()), r.value)
            }
        }
        _ => {
            base::fatalf("fixedlit bad op: %v", n.mini_expr.mini_node.op())
        }
    }
    for r in n.list {
        let (a, value) = splitnode(r)
        if a == ir::blank_node and not staticinit::any_side_effects(value) {
            continue
        }
        when value.op() is {
            ir::OSLICELIT => {
                let value = assert_as<&ir::CompLitExpr>(value)
                if kind == INIT_KIND_DYNAMIC {
                    slicelit(value, a, init)
                    continue
                }
            }
            ir::OARRAYLIT | ir::OSTRUCTLIT => {
                let value = assert_as<&ir::CompLitExpr>(value)
                fixedlit(kind, value, a, init)
                continue
            }
        }
        let islit = is_static_literal(value)
        if (kind == INIT_KIND_STATIC and not islit) or (kind == INIT_KIND_DYNAMIC and islit) {
            continue
        }
        ir::set_pos(a)
        let mutable as = ir::new_assign_stmt(base::pos, a, value)
        as = assert_as<&ir::AssignStmt>(typecheck::stmt(as))
        when kind is {
            INIT_KIND_STATIC => {
                gen_as_static(as)
            }
            INIT_KIND_DYNAMIC | INIT_KIND_LOCAL_CODE => {
                append_walk_stmt(init, order_stmt_in_place(as, ({string: [&ir::Name]})::new()))
            }
            _ => {
                base::fatalf("fixedlit: bad kind %d", kind)
            }
        }
    }
}

function is_small_slice_lit(mutable n: &ir::CompLitExpr) -> boolean {
    if n.mini_expr.mini_node.op() != ir::OSLICELIT {
        return false
    }
    return n.mini_expr.type().elem().size() == 0 or n.len <= ir::max_small_array_size / n.mini_expr.type().elem().size()
}

function slicelit(mutable n: &ir::CompLitExpr, var_: ir::Node, init: &ir::Nodes) {
    let t = types::new_array(n.mini_expr.type().elem(), n.len)
    types::calc_size(t)
    let mutable vstat: ir::Node = nil
    let mode = getdyn(n, true)
    if mode & INIT_CONST != 0 and not is_small_slice_lit(n) {
        vstat = readonlystaticname(t)
        fixedlit(INIT_KIND_STATIC, n, vstat, init)
    }
    let vauto = typecheck::temp_at(base::pos, ir::cur_func, types::new_ptr(t))
    let mutable a: ir::Node = nil
    {
        let mutable x = n.prealloc
        if x != nil {
            if not types::identical(t, x.mini_expr.type()) {
                panic("dotdotdot base type does not match order's assigned type")
            }
            a = init_stack_temp(init, x, vstat)
        } else if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
            a = init_stack_temp(init, typecheck::temp_at(base::pos, ir::cur_func, t), vstat)
        } else {
            a = ir::new_unary_expr(base::pos, ir::ONEW, ir::type_node(t))
        }
    }
    append_walk_stmt(init, ir::new_assign_stmt(base::pos, vauto, a))
    if vstat != nil and n.prealloc == nil and n.mini_expr.mini_node.esc() != ir::ESC_NONE {
        a = ir::new_star_expr(base::pos, vauto)
        append_walk_stmt(init, ir::new_assign_stmt(base::pos, a, vstat))
    }
    let mutable index: int64 = 0
    for value in n.list {
        if value.op() == ir::OKEY {
            let kv = assert_as<&ir::KeyExpr>(value)
            index = typecheck::index_const(kv.key)
            value = kv.value
        }
        let mutable a = ir::new_index_expr(base::pos, vauto, ir::new_int(base::pos, index))
        a.mini_expr.set_bounded(true)
        index += 1
        when value.op() is {
            ir::OSLICELIT => {
                break
            }
            ir::OARRAYLIT | ir::OSTRUCTLIT => {
                let value = assert_as<&ir::CompLitExpr>(value)
                let mutable k = INIT_KIND_DYNAMIC
                if vstat == nil {
                    k = INIT_KIND_LOCAL_CODE
                }
                fixedlit(k, value, a, init)
                continue
            }
        }
        if vstat != nil and is_static_literal(value) {
            continue
        }
        ir::set_pos(value)
        let as = ir::new_assign_stmt(base::pos, a, value)
        append_walk_stmt(init, order_stmt_in_place(typecheck::stmt(as), ({string: [&ir::Name]})::new()))
    }
    a = ir::new_assign_stmt(base::pos, var_, ir::new_slice_expr(base::pos, ir::OSLICE, vauto, nil, nil, nil))
    append_walk_stmt(init, order_stmt_in_place(typecheck::stmt(a), ({string: [&ir::Name]})::new()))
}

function maplit(mutable n: &ir::CompLitExpr, m: ir::Node, init: &ir::Nodes) {
    let args: [ir::Node] = [ir::type_node(n.mini_expr.type()), ir::new_int(base::pos, n.len + (n.list.length() as int64))]
    let mutable a = assert_as<&ir::MakeExpr>(typecheck::expr(ir::new_call_expr(base::pos, ir::OMAKE, nil, args)))
    a.r_type = n.r_type
    a.mini_expr.mini_node.set_esc(n.mini_expr.mini_node.esc())
    append_walk_stmt(init, ir::new_assign_stmt(base::pos, m, a))
    let entries = n.list
    for r in entries {
        let r = assert_as<&ir::KeyExpr>(r)
        if not is_static_composite_literal(r.key) or not is_static_composite_literal(r.value) {
            base::fatalf("maplit: entry is not a literal: %v", r)
        }
    }
    if entries.length() > 25 {
        let mutable tk = types::new_array(n.mini_expr.type().key(), entries.length() as int64)
        let te = types::new_array(n.mini_expr.type().elem(), entries.length() as int64)
        types::calc_size(tk)
        types::calc_size(te)
        let vstatk = readonlystaticname(tk)
        let vstate = readonlystaticname(te)
        let mutable datak = ir::new_comp_lit_expr(base::pos, ir::OARRAYLIT, nil, nil)
        let mutable datae = ir::new_comp_lit_expr(base::pos, ir::OARRAYLIT, nil, nil)
        for r in entries {
            let r = assert_as<&ir::KeyExpr>(r)
            datak.list.append(r.key)
            datae.list.append(r.value)
        }
        fixedlit(INIT_KIND_STATIC, datak, vstatk, init)
        fixedlit(INIT_KIND_STATIC, datae, vstate, init)
        let i = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
        let mutable rhs = ir::new_index_expr(base::pos, vstate, i)
        rhs.mini_expr.set_bounded(true)
        let mutable kidx = ir::new_index_expr(base::pos, vstatk, i)
        kidx.mini_expr.set_bounded(true)
        let mutable lhs = assert_as<&ir::IndexExpr>(typecheck::assign_expr(ir::new_index_expr(base::pos, m, kidx)))
        base::assertf_at(lhs.mini_expr.mini_node.op() == ir::OINDEXMAP, lhs.mini_expr.mini_node.pos(), "want OINDEXMAP, have %+v", lhs)
        lhs.r_type = n.r_type
        let zero = ir::new_assign_stmt(base::pos, i, ir::new_int(base::pos, 0))
        let cond = ir::new_binary_expr(base::pos, ir::OLT, i, ir::new_int(base::pos, tk.num_elem()))
        let incr = ir::new_assign_stmt(base::pos, i, ir::new_binary_expr(base::pos, ir::OADD, i, ir::new_int(base::pos, 1)))
        let mutable body: ir::Node = ir::new_assign_stmt(base::pos, lhs, rhs)
        body = typecheck::stmt(body)
        body = order_stmt_in_place(body, ({string: [&ir::Name]})::new())
        let mutable loop_count = ir::new_for_stmt(base::pos, nil, cond, incr, nil, false)
        loop_count.body = [body]
        loop_count.mini_stmt.set_init([zero])
        append_walk_stmt(init, loop_count)
        return
    }
    let tmpkey = typecheck::temp_at(base::pos, ir::cur_func, m.type().key())
    let tmpelem = typecheck::temp_at(base::pos, ir::cur_func, m.type().elem())
    for r in entries {
        let r = assert_as<&ir::KeyExpr>(r)
        let index = r.key
        let elem = r.value
        ir::set_pos(index)
        append_walk_stmt(init, ir::new_assign_stmt(base::pos, tmpkey, index))
        ir::set_pos(elem)
        append_walk_stmt(init, ir::new_assign_stmt(base::pos, tmpelem, elem))
        ir::set_pos(tmpelem)
        let mutable lhs = assert_as<&ir::IndexExpr>(typecheck::assign_expr(ir::new_index_expr(base::pos, m, tmpkey)))
        base::assertf_at(lhs.mini_expr.mini_node.op() == ir::OINDEXMAP, lhs.mini_expr.mini_node.pos(), "want OINDEXMAP, have %+v", lhs)
        lhs.r_type = n.r_type
        let mutable a: ir::Node = ir::new_assign_stmt(base::pos, lhs, tmpelem)
        a = typecheck::stmt(a)
        a = order_stmt_in_place(a, ({string: [&ir::Name]})::new())
        append_walk_stmt(init, a)
    }
}

function anylit(n: ir::Node, mutable var_: ir::Node, init: &ir::Nodes) {
    let mutable t = n.type()
    when n.op() is {
        ir::ONAME => {
            let n = assert_as<&ir::Name>(n)
            append_walk_stmt(init, ir::new_assign_stmt(base::pos, var_, n))
        }
        ir::OMETHEXPR => {
            let mutable n = assert_as<&ir::SelectorExpr>(n)
            anylit(n.func_name(), var_, init)
        }
        ir::OPTRLIT => {
            let mutable n = assert_as<&ir::AddrExpr>(n)
            if not t.is_ptr() {
                base::fatalf("anylit: not ptr")
            }
            let mutable r: ir::Node = nil
            if n.prealloc != nil {
                r = init_stack_temp(init, n.prealloc, nil)
            } else {
                r = ir::new_unary_expr(base::pos, ir::ONEW, ir::type_node(n.x.type()))
                r.set_esc(n.mini_expr.mini_node.esc())
            }
            append_walk_stmt(init, ir::new_assign_stmt(base::pos, var_, r))
            var_ = ir::new_star_expr(base::pos, var_)
            var_ = typecheck::assign_expr(var_)
            anylit(n.x, var_, init)
        }
        ir::OSTRUCTLIT | ir::OARRAYLIT => {
            let mutable n = assert_as<&ir::CompLitExpr>(n)
            if not t.is_struct() and not t.is_array() {
                base::fatalf("anylit: not struct/array")
            }
            if is_simple_name(var_) and n.list.length() > 4 {
                let vstat = readonlystaticname(t)
                fixedlit(INIT_KIND_STATIC, n, vstat, init)
                append_walk_stmt(init, ir::new_assign_stmt(base::pos, var_, vstat))
                fixedlit(INIT_KIND_DYNAMIC, n, var_, init)
                break
            }
            let mutable components: int64 = 0
            if n.mini_expr.mini_node.op() == ir::OARRAYLIT {
                components = t.num_elem()
            } else {
                components = t.num_fields() as int64
            }
            if is_simple_name(var_) or n.list.length() as int64 < components {
                append_walk_stmt(init, ir::new_assign_stmt(base::pos, var_, nil))
            }
            fixedlit(INIT_KIND_LOCAL_CODE, n, var_, init)
        }
        ir::OSLICELIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            slicelit(n, var_, init)
        }
        ir::OMAPLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            if not t.is_map() {
                base::fatalf("anylit: not map")
            }
            maplit(n, var_, init)
        }
        _ => {
            base::fatalf("anylit: not lit, op=%v node=%v", n.op(), n)
        }
    }
}

// oaslit handles special composite literal assignments.
// It returns true if n's effects have been added to init,
// in which case n should be dropped from the program by the caller.
function oaslit(n: &ir::AssignStmt, init: &ir::Nodes) -> boolean {
    if n.x == nil or n.y == nil {
        return false
    }
    if n.x.type() == nil or n.y.type() == nil {
        return false
    }
    if not is_simple_name(n.x) {
        return false
    }
    let mutable x = assert_as<&ir::Name>(n.x)
    if not types::identical(n.x.type(), n.y.type()) {
        return false
    }
    if x.addrtaken() {
        return false
    }
    when n.y.op() is {
        ir::OSTRUCTLIT | ir::OARRAYLIT | ir::OSLICELIT | ir::OMAPLIT => {
            if ir::any_val(n.y, function(y: ir::Node) -> boolean {
                return ir::uses(y, x)
            }) {
                return false
            }
            anylit(n.y, n.x, init)
        }
        _ => {
            return false
        }
    }
    return true
}

function gen_as_static(as: &ir::AssignStmt) {
    if as.x.type() == nil {
        base::fatalf("genAsStatic as.Left not typechecked")
    }
    let (name, offset, ok) = staticinit::static_loc(as.x)
    if not ok or (name.class != ir::PEXTERN and as.x != ir::blank_node) {
        base::fatalf("genAsStatic: lhs %v", as.x)
    }
    {
        let r = as.y
        when r.op() is {
            ir::OLITERAL => {
                staticdata::init_const(name, offset, r, r.type().size() as integer)
                return
            }
            ir::OMETHEXPR => {
                let mutable r = assert_as<&ir::SelectorExpr>(r)
                staticdata::init_addr(name, offset, staticdata::func_linksym(r.func_name()))
                return
            }
            ir::ONAME => {
                let r = assert_as<&ir::Name>(r)
                if r.offset_ != 0 {
                    base::fatalf("genAsStatic %+v", as)
                }
                if r.class == ir::PFUNC {
                    staticdata::init_addr(name, offset, staticdata::func_linksym(r))
                    return
                }
            }
        }
    }
    base::fatalf("genAsStatic: rhs %v", as.y)
}

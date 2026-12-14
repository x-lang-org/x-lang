// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/expr.go
module typecheck

import fmt
import internal.types.errors
import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src

function tc_shift(n: ir::Node, l: ir::Node, mutable r: ir::Node) -> (ir::Node, ir::Node, &types::Type) {
    if l.type() == nil or r.type() == nil {
        return (l, r, nil)
    }
    r = default_lit(r, types::types[types::TUINT])
    let mutable t = r.type()
    if not t.is_integer() {
        base::errorf("invalid operation: %v (shift count type %v, must be integer)", n, r.type())
        return (l, r, nil)
    }
    t = l.type()
    if t != nil and t.kind() != types::TIDEAL and not t.is_integer() {
        base::errorf("invalid operation: %v (shift of type %v)", n, t)
        return (l, r, nil)
    }
    t = l.type()
    if (l.type() == types::untyped_float or l.type() == types::untyped_complex) and r.op() == ir::OLITERAL {
        t = types::untyped_int
    }
    return (l, r, t)
}

// tc_arith typechecks operands of a binary arithmetic expression.
// The result of tcArith MUST be assigned back to original operands,
// t is the type of the expression, and should be set by the caller. e.g:
// n.X, n.Y, t = tcArith(n, op, n.X, n.Y)
// n.SetType(t)
function tc_arith(n: ir::Node, op: ir::Op, mutable l: ir::Node, mutable r: ir::Node) -> (ir::Node, ir::Node, &types::Type) {
    (l, r) = defaultlit2(l, r, false)
    if l.type() == nil or r.type() == nil {
        return (l, r, nil)
    }
    let mutable t = l.type()
    if t.kind() == types::TIDEAL {
        t = r.type()
    }
    let mutable aop = ir::OXXX
    if n.op().is_cmp() and t.kind() != types::TIDEAL and not types::identical(l.type(), r.type()) {
        let mutable converted = false
        if r.type().kind() != types::TBLANK {
            (aop, _) = assign_op(l.type(), r.type())
            if aop != ir::OXXX {
                if r.type().is_interface() and not l.type().is_interface() and not types::is_comparable(l.type()) {
                    base::errorf("invalid operation: %v (operator %v not defined on %s)", n, op, typekind_inner(l.type()))
                    return (l, r, nil)
                }
                types::calc_size(l.type())
                if r.type().is_interface() == l.type().is_interface() or l.type().size() >= 1 << 16 {
                    l = ir::new_conv_expr(base::pos, aop, r.type(), l)
                    l.set_typecheck(1)
                }
                t = r.type()
                converted = true
            }
        }
        if not converted and l.type().kind() != types::TBLANK {
            (aop, _) = assign_op(r.type(), l.type())
            if aop != ir::OXXX {
                if l.type().is_interface() and not r.type().is_interface() and not types::is_comparable(r.type()) {
                    base::errorf("invalid operation: %v (operator %v not defined on %s)", n, op, typekind_inner(r.type()))
                    return (l, r, nil)
                }
                types::calc_size(r.type())
                if r.type().is_interface() == l.type().is_interface() or r.type().size() >= 1 << 16 {
                    r = ir::new_conv_expr(base::pos, aop, l.type(), r)
                    r.set_typecheck(1)
                }
                t = l.type()
            }
        }
    }
    if t.kind() != types::TIDEAL and not types::identical(l.type(), r.type()) {
        (l, r) = defaultlit2(l, r, true)
        if l.type() == nil or r.type() == nil {
            return (l, r, nil)
        }
        if l.type().is_interface() == r.type().is_interface() or aop == 0 {
            base::errorf("invalid operation: %v (mismatched types %v and %v)", n, l.type(), r.type())
            return (l, r, nil)
        }
    }
    if t.kind() == types::TIDEAL {
        t = mix_untyped(l.type(), r.type())
    }
    {
        let mutable dt = default_type(t)
        if not okfor[op][dt.kind()] {
            base::errorf("invalid operation: %v (operator %v not defined on %s)", n, op, typekind_inner(t))
            return (l, r, nil)
        }
    }
    if l.type().is_array() and not types::is_comparable(l.type()) {
        base::errorf("invalid operation: %v (%v cannot be compared)", n, l.type())
        return (l, r, nil)
    }
    if l.type().is_slice() and not ir::is_nil(l) and not ir::is_nil(r) {
        base::errorf("invalid operation: %v (slice can only be compared to nil)", n)
        return (l, r, nil)
    }
    if l.type().is_map() and not ir::is_nil(l) and not ir::is_nil(r) {
        base::errorf("invalid operation: %v (map can only be compared to nil)", n)
        return (l, r, nil)
    }
    if l.type().kind() == types::TFUNC and not ir::is_nil(l) and not ir::is_nil(r) {
        base::errorf("invalid operation: %v (func can only be compared to nil)", n)
        return (l, r, nil)
    }
    if l.type().is_struct() {
        {
            let f = types::incomparable_field(l.type())
            if f != nil {
                base::errorf("invalid operation: %v (struct containing %v cannot be compared)", n, f.type)
                return (l, r, nil)
            }
        }
    }
    return (l, r, t)
}

// The result of tcCompLit MUST be assigned back to n, e.g.
// n.Left = tcCompLit(n.Left)
function tc_comp_lit(mutable n: &ir::CompLitExpr) -> ir::Node {
    let mutable res: ir::Node = nil
    if base::ENABLE_TRACE and base::flag.lower_t {
        defer trace_print("tcCompLit", n)(&res)
    }
    let lno = base::pos
    defer function() {
        base::pos = lno
    }()
    ir::set_pos(n)
    let mutable t = n.mini_expr.type()
    base::assertf_at(t != nil, n.mini_expr.mini_node.pos(), "missing type in composite literal")
    when t.kind() is {
        types::TARRAY => {
            typecheckarraylit(t.elem(), t.num_elem(), n.list, "array literal")
            n.set_op(ir::OARRAYLIT)
        }
        types::TSLICE => {
            let length = typecheckarraylit(t.elem(), -1, n.list, "slice literal")
            n.set_op(ir::OSLICELIT)
            n.len = length
        }
        types::TMAP => {
            for (i3, l) in n.list {
                ir::set_pos(l)
                if l.op() != ir::OKEY {
                    n.list[i3] = expr(l)
                    base::errorf("missing key in map literal")
                    continue
                }
                let mutable l = assert_as<&ir::KeyExpr>(l)
                let mutable r = l.key
                r = expr(r)
                l.key = assign_conv(r, t.key(), "map key")
                r = l.value
                r = expr(r)
                l.value = assign_conv(r, t.elem(), "map value")
            }
            n.set_op(ir::OMAPLIT)
        }
        types::TSTRUCT => {
            types::calc_size(t)
            let mutable errored = false
            if n.list.length() != 0 and nokeys(n.list) {
                let mutable ls = n.list
                for (i, n1) in ls {
                    ir::set_pos(n1)
                    n1 = expr(n1)
                    ls[i] = n1
                    if i >= t.num_fields() {
                        if not errored {
                            base::errorf("too many values in %v", n)
                            errored = true
                        }
                        continue
                    }
                    let f = t.field(i)
                    let mutable s = f.sym
                    if not (ir::cur_func != nil and strings::contains(ir::cur_func.nname.sym().name, "[")) {
                        if s != nil and not s.is_exported() and s.pkg != types::local_pkg {
                            base::errorf("implicit assignment of unexported field '%s' in %v literal", s.name, t)
                        }
                    }
                    n1 = assign_conv(n1, f.type, "field value")
                    ls[i] = ir::new_struct_key_expr(base::pos, f, n1)
                }
                if ls.length() < t.num_fields() {
                    base::errorf("too few values in %v", n)
                }
            } else {
                let hash = ({string: boolean})::new()
                let mutable ls = n.list
                for (i, n) in ls {
                    ir::set_pos(n)
                    let (mutable sk, ok) = try_as<&ir::StructKeyExpr>(n)
                    if not ok {
                        let (kv, ok) = try_as<&ir::KeyExpr>(n)
                        if not ok {
                            if not errored {
                                base::errorf("mixture of field:value and value initializers")
                                errored = true
                            }
                            ls[i] = expr(n)
                            continue
                        }
                        sk = tc_struct_lit_key(t, kv)
                        if sk == nil {
                            continue
                        }
                        fielddup(sk.sym().name, hash)
                    }
                    sk.value = expr(sk.value)
                    sk.value = assign_conv(sk.value, sk.field.type, "field value")
                    ls[i] = sk
                }
            }
            n.set_op(ir::OSTRUCTLIT)
        }
        _ => {
            base::errorf("invalid composite literal type %v", t)
            n.mini_expr.set_type(nil)
        }
    }
    return n
}

// tc_struct_lit_key typechecks an OKEY node that appeared within a
// struct literal.
function tc_struct_lit_key(mutable typ: &types::Type, mutable kv: &ir::KeyExpr) -> &ir::StructKeyExpr {
    let key = kv.key
    let mutable sym = key.sym()
    if sym == nil or sym.pkg != types::local_pkg or key.op() == ir::OXDOT or sym.is_blank() {
        base::errorf("invalid field name %v in struct initializer", key)
        return nil
    }
    {
        let f = lookdot1(nil, sym, typ, typ.fields(), 0)
        if f != nil {
            return ir::new_struct_key_expr(kv.mini_expr.mini_node.pos(), f, kv.value)
        }
    }
    let mutable f: &types::Field = nil
    {
        let (p, ambig) = dotpath(sym, typ, &f, false)
        if p != nil {
            if ambig {
                base::errorf("ambiguous promoted field '%v' in struct literal of type %v", sym, typ)
                return nil
            }
            if f.is_method() {
                base::errorf("cannot use method '%v' in struct literal of type %v", sym, typ)
                return nil
            }
            return ir::new_struct_key_expr(kv.mini_expr.mini_node.pos(), f, kv.value)
        }
    }
    {
        let ci = lookdot1(nil, sym, typ, typ.fields(), 2)
        if ci != nil {
            if visible(ci.sym) {
                base::errorf("unknown field '%v' in struct literal of type %v (but does have %v)", sym, typ, ci.sym)
            } else if nonexported(sym) and sym.name == ci.sym.name {
                base::errorf("cannot refer to unexported field '%v' in struct literal of type %v", sym, typ)
            } else {
                base::errorf("unknown field '%v' in struct literal of type %v", sym, typ)
            }
            return nil
        }
    }
    let (p, _) = dotpath(sym, typ, &f, true)
    if p == nil or f.is_method() {
        base::errorf("unknown field '%v' in struct literal of type %v", sym, typ)
        return nil
    }
    let mutable ep: [string] = nil
    {
        let mutable ei = p.length() - 1
        while ei >= 0 {
            ep = ep.appending(p[ei].field.sym.name)
            ei -= 1
        }
    }
    ep = ep.appending(f.sym.name)
    base::errorf("unknown field '%v' in struct literal of type %v (but does have %v)", sym, typ, strings::join(ep, "."))
    return nil
}

// tc_conv typechecks an OCONV node.
function tc_conv(mutable n: &ir::ConvExpr) -> ir::Node {
    types::check_size(n.mini_expr.type())
    n.x = expr(n.x)
    n.x = convlit1(n.x, n.mini_expr.type(), true, nil)
    let mutable t = n.x.type()
    if t == nil or n.mini_expr.type() == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    let (op, why) = convert_op(n.x.op() == ir::OLITERAL, t, n.mini_expr.type())
    if op == ir::OXXX {
        base::errorf_at(n.mini_expr.mini_node.pos(), errors::INVALID_CONVERSION, "cannot convert %L to type %v%s", n.x, n.mini_expr.type(), why)
        n.mini_expr.set_type(nil)
        return n
    }
    n.set_op(op)
    when n.mini_expr.mini_node.op() is {
        ir::OCONVNOP => {
            if t.kind() == n.mini_expr.type().kind() {
                when t.kind() is {
                    types::TFLOAT32 | types::TFLOAT64 | types::TCOMPLEX64 | types::TCOMPLEX128 => {
                        n.set_op(ir::OCONV)
                    }
                }
            }
        }
        ir::OSTR2_BYTES => {
        }
        ir::OSTR2_RUNES => {
            if n.x.op() == ir::OLITERAL {
                return stringtoruneslit(n)
            }
        }
        ir::OBYTES2_STR => {
            if t.elem() != types::byte_type and t.elem() != types::types[types::TUINT8] {
                n.x = ir::new_conv_expr(n.x.pos(), ir::OCONVNOP, types::new_slice(types::byte_type), n.x)
                n.x.set_typecheck(1)
            }
        }
        ir::ORUNES2_STR => {
            if t.elem() != types::rune_type and t.elem() != types::types[types::TINT32] {
                n.x = ir::new_conv_expr(n.x.pos(), ir::OCONVNOP, types::new_slice(types::rune_type), n.x)
                n.x.set_typecheck(1)
            }
        }
    }
    return n
}

// dot_field returns a field selector expression that selects the
// index'th field of the given expression, which must be of struct or
// pointer-to-struct type.
export function dot_field(pos: src::XPos, x: ir::Node, index: integer) -> &ir::SelectorExpr {
    let mutable op = ir::ODOT
    let mutable typ = x.type()
    if typ.is_ptr() {
        (op, typ) = (ir::ODOTPTR, typ.elem())
    }
    if not typ.is_struct() {
        base::fatalf_at(pos, "DotField of non-struct: %L", x)
    }
    types::calc_size(typ)
    let field = typ.field(index)
    return dot(pos, field.type, op, x, field)
}

function dot(pos: src::XPos, typ: &types::Type, op: ir::Op, x: ir::Node, selection: &types::Field) -> &ir::SelectorExpr {
    let mutable n = ir::new_selector_expr(pos, op, x, selection.sym)
    n.selection = selection
    n.mini_expr.set_type(typ)
    n.mini_expr.mini_node.set_typecheck(1)
    return n
}

// x_dot_field returns an expression representing the field selection
// x.sym. If any implicit field selection are necessary, those are
// inserted too.
export function x_dot_field(pos: src::XPos, x: ir::Node, sym: &types::Sym) -> &ir::SelectorExpr {
    let mutable n = assert_as<&ir::SelectorExpr>(expr(ir::new_selector_expr(pos, ir::OXDOT, x, sym)))
    if n.mini_expr.mini_node.op() != ir::ODOT and n.mini_expr.mini_node.op() != ir::ODOTPTR {
        base::fatalf_at(pos, "unexpected result op: %v (%v)", n.mini_expr.mini_node.op(), n)
    }
    return n
}

// x_dot_method returns an expression representing the method value
// x.sym (i.e., x is a value, not a type). If any implicit field
// selection are necessary, those are inserted too.
// If callee is true, the result is an ODOTMETH/ODOTINTER, otherwise
// an OMETHVALUE.
export function x_dot_method(pos: src::XPos, x: ir::Node, sym: &types::Sym, callee: boolean) -> &ir::SelectorExpr {
    let mutable n = ir::new_selector_expr(pos, ir::OXDOT, x, sym)
    if callee {
        n = assert_as<&ir::SelectorExpr>(callee(n))
        if n.mini_expr.mini_node.op() != ir::ODOTMETH and n.mini_expr.mini_node.op() != ir::ODOTINTER {
            base::fatalf_at(pos, "unexpected result op: %v (%v)", n.mini_expr.mini_node.op(), n)
        }
    } else {
        n = assert_as<&ir::SelectorExpr>(expr(n))
        if n.mini_expr.mini_node.op() != ir::OMETHVALUE {
            base::fatalf_at(pos, "unexpected result op: %v (%v)", n.mini_expr.mini_node.op(), n)
        }
    }
    return n
}

// tc_dot typechecks an OXDOT or ODOT node.
function tc_dot(mutable n: &ir::SelectorExpr, top: integer) -> ir::Node {
    if n.mini_expr.mini_node.op() == ir::OXDOT {
        n = add_implicit_dots(n)
        n.set_op(ir::ODOT)
        if n.x == nil {
            n.mini_expr.set_type(nil)
            return n
        }
    }
    n.x = expr(n.x)
    n.x = default_lit(n.x, nil)
    let mutable t = n.x.type()
    if t == nil {
        base::update_error_dot(ir::line(n), fmt::sprint(n.x), fmt::sprint(n))
        n.mini_expr.set_type(nil)
        return n
    }
    if n.x.op() == ir::OTYPE {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "use NewMethodExpr to construct OMETHEXPR")
    }
    if t.is_ptr() and not t.elem().is_interface() {
        t = t.elem()
        if t == nil {
            n.mini_expr.set_type(nil)
            return n
        }
        n.set_op(ir::ODOTPTR)
        types::check_size(t)
    }
    if n.sel.is_blank() {
        base::errorf("cannot refer to blank field or method")
        n.mini_expr.set_type(nil)
        return n
    }
    if lookdot(n, t, 0) == nil {
        when {
            t.is_empty_interface() => {
                base::errorf("%v undefined (type %v is interface with no methods)", n, n.x.type())
            }
            t.is_ptr() and t.elem().is_interface() => {
                base::errorf("%v undefined (type %v is pointer to interface, not interface)", n, n.x.type())
            }
            lookdot(n, t, 1) != nil => {
                base::errorf("%v undefined (cannot refer to unexported field or method %v)", n, n.sel)
            }
            _ => {
                {
                    let mt = lookdot(n, t, 2)
                    if mt != nil and visible(mt.sym) {
                        base::errorf("%v undefined (type %v has no field or method %v, but does have %v)", n, n.x.type(), n.sel, mt.sym)
                    } else {
                        base::errorf("%v undefined (type %v has no field or method %v)", n, n.x.type(), n.sel)
                    }
                }
            }
        }
        n.mini_expr.set_type(nil)
        return n
    }
    if (n.mini_expr.mini_node.op() == ir::ODOTINTER or n.mini_expr.mini_node.op() == ir::ODOTMETH) and top & CTX_CALLEE == 0 {
        n.set_op(ir::OMETHVALUE)
        n.mini_expr.set_type(new_method_type(n.mini_expr.type(), nil))
    }
    return n
}

// tc_dot_type typechecks an ODOTTYPE node.
function tc_dot_type(mutable n: &ir::TypeAssertExpr) -> ir::Node {
    n.x = expr(n.x)
    n.x = default_lit(n.x, nil)
    let l = n.x
    let mutable t = l.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if not t.is_interface() {
        base::errorf("invalid type assertion: %v (non-interface type %v on left)", n, t)
        n.mini_expr.set_type(nil)
        return n
    }
    base::assertf_at(n.mini_expr.type() != nil, n.mini_expr.mini_node.pos(), "missing type: %v", n)
    if n.mini_expr.type() != nil and not n.mini_expr.type().is_interface() {
        let why = implements_explain(n.mini_expr.type(), t)
        if why != "" {
            base::fatalf("impossible type assertion:\n\t%s", why)
            n.mini_expr.set_type(nil)
            return n
        }
    }
    return n
}

// tc_i_tab typechecks an OITAB node.
function tc_i_tab(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    let mutable t = n.x.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if not t.is_interface() {
        base::fatalf("OITAB of %v", t)
    }
    n.mini_expr.set_type(types::new_ptr(types::types[types::TUINTPTR]))
    return n
}

// tc_index typechecks an OINDEX node.
function tc_index(mutable n: &ir::IndexExpr) -> ir::Node {
    n.x = expr(n.x)
    n.x = default_lit(n.x, nil)
    n.x = implicitstar(n.x)
    let l = n.x
    n.index = expr(n.index)
    let r = n.index
    let mutable t = l.type()
    if t == nil or r.type() == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    when t.kind() is {
        types::TSTRING | types::TARRAY | types::TSLICE => {
            n.index = indexlit(n.index)
            if t.is_string() {
                n.mini_expr.set_type(types::byte_type)
            } else {
                n.mini_expr.set_type(t.elem())
            }
            let mutable why = "string"
            if t.is_array() {
                why = "array"
            } else if t.is_slice() {
                why = "slice"
            }
            if n.index.type() != nil and not n.index.type().is_integer() {
                base::errorf("non-integer %s index %v", why, n.index)
                return n
            }
        }
        types::TMAP => {
            n.index = assign_conv(n.index, t.key(), "map index")
            n.mini_expr.set_type(t.elem())
            n.set_op(ir::OINDEXMAP)
            n.assigned = false
        }
        _ => {
            base::errorf("invalid operation: %v (type %v does not support indexing)", n, t)
            n.mini_expr.set_type(nil)
            return n
        }
    }
    return n
}

// tc_len_cap typechecks an OLEN or OCAP node.
function tc_len_cap(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    n.x = default_lit(n.x, nil)
    let l = n.x
    let mutable t = l.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    let mutable ok: boolean = false
    if t.is_ptr() and t.elem().is_array() {
        ok = true
    } else if n.mini_expr.mini_node.op() == ir::OLEN {
        ok = okforlen[t.kind()]
    } else {
        ok = okforcap[t.kind()]
    }
    if not ok {
        base::errorf("invalid argument %L for %v", l, n.mini_expr.mini_node.op())
        n.mini_expr.set_type(nil)
        return n
    }
    n.mini_expr.set_type(types::types[types::TINT])
    return n
}

// tc_unsafe_data typechecks an OUNSAFESLICEDATA or OUNSAFESTRINGDATA node.
function tc_unsafe_data(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    n.x = default_lit(n.x, nil)
    let l = n.x
    let mutable t = l.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    let mutable kind: types::Kind = 0
    if n.mini_expr.mini_node.op() == ir::OUNSAFESLICEDATA {
        kind = types::TSLICE
    } else {
        kind = types::TSTRING
    }
    if t.kind() != kind {
        base::errorf("invalid argument %L for %v", l, n.mini_expr.mini_node.op())
        n.mini_expr.set_type(nil)
        return n
    }
    if kind == types::TSTRING {
        t = types::byte_type
    } else {
        t = t.elem()
    }
    n.mini_expr.set_type(types::new_ptr(t))
    return n
}

// tc_recv typechecks an ORECV node.
function tc_recv(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    n.x = default_lit(n.x, nil)
    let l = n.x
    let mutable t = l.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if not t.is_chan() {
        base::errorf("invalid operation: %v (receive from non-chan type %v)", n, t)
        n.mini_expr.set_type(nil)
        return n
    }
    if not t.chan_dir().can_recv() {
        base::errorf("invalid operation: %v (receive from send-only type %v)", n, t)
        n.mini_expr.set_type(nil)
        return n
    }
    n.mini_expr.set_type(t.elem())
    return n
}

// tc_s_ptr typechecks an OSPTR node.
function tc_s_ptr(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    let mutable t = n.x.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if not t.is_slice() and not t.is_string() {
        base::fatalf("OSPTR of %v", t)
    }
    if t.is_string() {
        n.mini_expr.set_type(types::new_ptr(types::types[types::TUINT8]))
    } else {
        n.mini_expr.set_type(types::new_ptr(t.elem()))
    }
    return n
}

// tc_slice typechecks an OSLICE or OSLICE3 node.
function tc_slice(mutable n: &ir::SliceExpr) -> ir::Node {
    n.x = default_lit(expr(n.x), nil)
    n.low = indexlit(expr(n.low))
    n.high = indexlit(expr(n.high))
    n.max = indexlit(expr(n.max))
    let hasmax = n.mini_expr.mini_node.op().is_slice3()
    let mutable l = n.x
    if l.type() == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if l.type().is_array() {
        if not ir::is_addressable(n.x) {
            base::errorf("invalid operation %v (slice of unaddressable value)", n)
            n.mini_expr.set_type(nil)
            return n
        }
        let mutable addr = nod_addr(n.x)
        addr.set_implicit(true)
        n.x = expr(addr)
        l = n.x
    }
    let mutable t = l.type()
    let mutable tp: &types::Type = nil
    if t.is_string() {
        if hasmax {
            base::errorf("invalid operation %v (3-index slice of string)", n)
            n.mini_expr.set_type(nil)
            return n
        }
        n.mini_expr.set_type(t)
        n.set_op(ir::OSLICESTR)
    } else if t.is_ptr() and t.elem().is_array() {
        tp = t.elem()
        n.mini_expr.set_type(types::new_slice(tp.elem()))
        types::calc_size(n.mini_expr.type())
        if hasmax {
            n.set_op(ir::OSLICE3_ARR)
        } else {
            n.set_op(ir::OSLICEARR)
        }
    } else if t.is_slice() {
        n.mini_expr.set_type(t)
    } else {
        base::errorf("cannot slice %v (type %v)", l, t)
        n.mini_expr.set_type(nil)
        return n
    }
    if n.low != nil and not checksliceindex(n.low) {
        n.mini_expr.set_type(nil)
        return n
    }
    if n.high != nil and not checksliceindex(n.high) {
        n.mini_expr.set_type(nil)
        return n
    }
    if n.max != nil and not checksliceindex(n.max) {
        n.mini_expr.set_type(nil)
        return n
    }
    return n
}

// tc_slice_header typechecks an OSLICEHEADER node.
function tc_slice_header(mutable n: &ir::SliceHeaderExpr) -> ir::Node {
    let mutable t = n.mini_expr.type()
    if t == nil {
        base::fatalf("no type specified for OSLICEHEADER")
    }
    if not t.is_slice() {
        base::fatalf("invalid type %v for OSLICEHEADER", n.mini_expr.type())
    }
    if n.ptr == nil or n.ptr.type() == nil or not n.ptr.type().is_unsafe_ptr() {
        base::fatalf("need unsafe.Pointer for OSLICEHEADER")
    }
    n.ptr = expr(n.ptr)
    n.len = default_lit(expr(n.len), types::types[types::TINT])
    n.cap = default_lit(expr(n.cap), types::types[types::TINT])
    return n
}

// tc_string_header typechecks an OSTRINGHEADER node.
function tc_string_header(mutable n: &ir::StringHeaderExpr) -> ir::Node {
    let mutable t = n.mini_expr.type()
    if t == nil {
        base::fatalf("no type specified for OSTRINGHEADER")
    }
    if not t.is_string() {
        base::fatalf("invalid type %v for OSTRINGHEADER", n.mini_expr.type())
    }
    if n.ptr == nil or n.ptr.type() == nil or not n.ptr.type().is_unsafe_ptr() {
        base::fatalf("need unsafe.Pointer for OSTRINGHEADER")
    }
    n.ptr = expr(n.ptr)
    n.len = default_lit(expr(n.len), types::types[types::TINT])
    return n
}

// tc_star typechecks an ODEREF node, which may be an expression or a type.
function tc_star(mutable n: &ir::StarExpr, top: integer) -> ir::Node {
    n.x = typecheck(n.x, CTX_EXPR | CTX_TYPE)
    let l = n.x
    let mutable t = l.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if l.op() == ir::OTYPE {
        base::fatalf("unexpected type in deref expression: %v", l)
    }
    if not t.is_ptr() {
        if top & (CTX_EXPR | CTX_STMT) != 0 {
            base::errorf("invalid indirect of %L", n.x)
            n.mini_expr.set_type(nil)
            return n
        }
        base::errorf("%v is not a type", l)
        return n
    }
    n.mini_expr.set_type(t.elem())
    return n
}

// tc_unary_arith typechecks a unary arithmetic expression.
function tc_unary_arith(mutable n: &ir::UnaryExpr) -> ir::Node {
    n.x = expr(n.x)
    let l = n.x
    let t = l.type()
    if t == nil {
        n.mini_expr.set_type(nil)
        return n
    }
    if not okfor[n.mini_expr.mini_node.op()][default_type(t).kind()] {
        base::errorf("invalid operation: %v (operator %v not defined on %s)", n, n.mini_expr.mini_node.op(), typekind_inner(t))
        n.mini_expr.set_type(nil)
        return n
    }
    n.mini_expr.set_type(t)
    return n
}

// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/order.go
module walk

import fmt
import go.constant
import internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.ssa
import cmd.compile.internal.staticinit
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.objabi
import cmd.internal.src

// OrderState holds state during the ordering process.
struct OrderState {
    out: [ir::Node],
    temp: [&ir::Name],
    free: {string: [&ir::Name]},
    edit: (ir::Node) -> ir::Node,
}

// order rewrites fn.Nbody to apply the ordering constraints
// described in the comment at the top of the file.
function order(mutable fn: &ir::Func) {
    if base::flag.w > 1 {
        let s = fmt::sprintf("\nbefore order %v", fn.sym())
        ir::dump_list(s, fn.body)
    }
    ir::set_pos(fn)
    order_block(&fn.body, ({string: [&ir::Name]})::new())
}

// OrderState.append typechecks stmt and appends it to out.
function (mutable o: &OrderState).append(stmt: ir::Node) {
    o.out = o.out.appending(typecheck::stmt(stmt))
}

// OrderState.new_temp allocates a new temporary with the given type,
// pushes it onto the temp stack, and returns it.
// If clear is true, newTemp emits code to zero the temporary.
function (mutable o: &OrderState).new_temp(mutable t: &types::Type, clear: boolean) -> &ir::Name {
    let mutable v: &ir::Name = nil
    let key = t.link_string()
    {
        let a = o.free[key]
        if a.length() > 0 {
            v = a[a.length() - 1]
            if not types::identical(t, v.mini_expr.type()) {
                base::fatalf("expected %L to have type %v", v, t)
            }
            o.free[key] = a[..<a.length() - 1]
        } else {
            v = typecheck::temp_at(base::pos, ir::cur_func, t)
        }
    }
    if clear {
        o.append(ir::new_assign_stmt(base::pos, v, nil))
    }
    o.temp = o.temp.appending(v)
    return v
}

// OrderState.copy_expr behaves like newTemp but also emits
// code to initialize the temporary to the value n.
function (mutable o: &OrderState).copy_expr(n: ir::Node) -> &ir::Name {
    return o.copy_expr1(n, false)
}

// OrderState.copy_expr_clear is like copyExpr but clears the temp before assignment.
// It is provided for use when the evaluation of tmp = n turns into
// a function call that is passed a pointer to the temporary as the output space.
// If the call blocks before tmp has been written,
// the garbage collector will still treat the temporary as live,
// so we must zero it before entering that call.
// Today, this only happens for channel receive operations.
// (The other candidate would be map access, but map access
// returns a pointer to the result data instead of taking a pointer
// to be filled in.)
function (mutable o: &OrderState).copy_expr_clear(n: ir::Node) -> &ir::Name {
    return o.copy_expr1(n, true)
}

function (mutable o: &OrderState).copy_expr1(n: ir::Node, clear: boolean) -> &ir::Name {
    let t = n.type()
    let v = o.new_temp(t, clear)
    o.append(ir::new_assign_stmt(base::pos, v, n))
    return v
}

// OrderState.cheap_expr returns a cheap version of n.
// The definition of cheap is that n is a variable or constant.
// If not, cheapExpr allocates a new tmp, emits tmp = n,
// and then returns tmp.
function (mutable o: &OrderState).cheap_expr(n: ir::Node) -> ir::Node {
    if n == nil {
        return nil
    }
    when n.op() is {
        ir::ONAME | ir::OLITERAL | ir::ONIL => {
            return n
        }
        ir::OLEN | ir::OCAP => {
            let n = assert_as<&ir::UnaryExpr>(n)
            let l = o.cheap_expr(n.x)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::UnaryExpr>(ir::copy(n))
            a.x = l
            return typecheck::expr(a)
        }
    }
    return o.copy_expr(n)
}

// OrderState.safe_expr returns a safe version of n.
// The definition of safe is that n can appear multiple times
// without violating the semantics of the original program,
// and that assigning to the safe version has the same effect
// as assigning to the original n.
// The intended use is to apply to x when rewriting x += y into x = x + y.
function (mutable o: &OrderState).safe_expr(n: ir::Node) -> ir::Node {
    when n.op() is {
        ir::ONAME | ir::OLITERAL | ir::ONIL => {
            return n
        }
        ir::OLEN | ir::OCAP => {
            let n = assert_as<&ir::UnaryExpr>(n)
            let l = o.safe_expr(n.x)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::UnaryExpr>(ir::copy(n))
            a.x = l
            return typecheck::expr(a)
        }
        ir::ODOT => {
            let n = assert_as<&ir::SelectorExpr>(n)
            let l = o.safe_expr(n.x)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::SelectorExpr>(ir::copy(n))
            a.x = l
            return typecheck::expr(a)
        }
        ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            let l = o.cheap_expr(n.x)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::SelectorExpr>(ir::copy(n))
            a.x = l
            return typecheck::expr(a)
        }
        ir::ODEREF => {
            let n = assert_as<&ir::StarExpr>(n)
            let l = o.cheap_expr(n.x)
            if l == n.x {
                return n
            }
            let mutable a = assert_as<&ir::StarExpr>(ir::copy(n))
            a.x = l
            return typecheck::expr(a)
        }
        ir::OINDEX | ir::OINDEXMAP => {
            let n = assert_as<&ir::IndexExpr>(n)
            let mutable l: ir::Node = nil
            if n.x.type().is_array() {
                l = o.safe_expr(n.x)
            } else {
                l = o.cheap_expr(n.x)
            }
            let r = o.cheap_expr(n.index)
            if l == n.x and r == n.index {
                return n
            }
            let mutable a = assert_as<&ir::IndexExpr>(ir::copy(n))
            a.x = l
            a.index = r
            return typecheck::expr(a)
        }
        _ => {
            base::fatalf("order.safeExpr %v", n.op())
            return nil
        }
    }
}

// OrderState.addr_temp ensures that n is okay to pass by address to runtime routines.
// If the original argument n is not okay, addrTemp creates a tmp, emits
// tmp = n, and then returns tmp.
// The result of addrTemp MUST be assigned back to n, e.g.
// n.Left = o.addrTemp(n.Left)
function (mutable o: &OrderState).addr_temp(mutable n: ir::Node) -> ir::Node {
    if n.op() == ir::ONIL or (n.op() == ir::OLITERAL and not base::ctxt.is_fips()) {
        n = typecheck::default_lit(n, nil)
        types::calc_size(n.type())
        let mutable vstat = readonlystaticname(n.type())
        let mutable s = staticinit::Schedule {}
        s.static_assign(vstat, 0, n, n.type())
        if s.out != nil {
            base::fatalf("staticassign of const generated code: %+v", n)
        }
        vstat = assert_as<&ir::Name>(typecheck::expr(vstat))
        return vstat
    }
    let mutable v = static_value(n)
    if v == nil {
        v = n
    }
    let opt_enabled = function(n: ir::Node) -> boolean {
        return base::literal_alloc_hash.match_pos(n.pos(), nil)
    }
    if (v.op() == ir::OSTRUCTLIT or v.op() == ir::OARRAYLIT) and not base::ctxt.is_fips() {
        if ir::is_zero(v) and 0 < v.type().size() and v.type().size() <= abi::ZERO_VAL_SIZE and opt_enabled(n) {
            let zero_val = ir::new_linksym_expr(v.pos(), ir::syms.zero_val, n.type())
            let vstat = assert_as<&ir::LinksymOffsetExpr>(typecheck::expr(zero_val))
            return vstat
        }
        if is_static_composite_literal(v) and opt_enabled(n) {
            let lit = assert_as<&ir::CompLitExpr>(v)
            let mutable vstat = readonlystaticname(n.type())
            fixedlit(INIT_KIND_STATIC, lit, vstat, nil)
            vstat = assert_as<&ir::Name>(typecheck::expr(vstat))
            return vstat
        }
    }
    if ir::is_addressable(n) {
        {
            let (mutable name, ok) = try_as<&ir::Name>(ir::outer_value(n))
            if ok and name.mini_expr.mini_node.op() == ir::ONAME {
                if name.class == ir::PAUTO and not name.addrtaken() and ssa::can_ssa(name.mini_expr.type()) {
                    jump 'copy
                }
            }
        }
        return n
    }
    label 'copy:
    return o.copy_expr(n)
}

// OrderState.map_key_temp prepares n to be a key in a map runtime call and returns n.
// The first parameter is the position of n's containing node, for use in case
// that n's position is not unique (e.g., if n is an ONAME).
function (mutable o: &OrderState).map_key_temp(outer_pos: src::XPos, t: &types::Type, mutable n: ir::Node) -> ir::Node {
    let mutable pos = outer_pos
    if ir::has_unique_pos(n) {
        pos = n.pos()
    }
    let alg = mapfast(t)
    if alg == MAPSLOW {
        return o.addr_temp(n)
    }
    let mutable kt: &types::Type = nil
    when alg is {
        MAPFAST32 => {
            kt = types::types[types::TUINT32]
        }
        MAPFAST64 => {
            kt = types::types[types::TUINT64]
        }
        MAPFAST32PTR | MAPFAST64PTR => {
            kt = types::types[types::TUNSAFEPTR]
        }
        MAPFASTSTR => {
            kt = types::types[types::TSTRING]
        }
    }
    let mutable nt = n.type()
    when {
        nt == kt => {
            return n
        }
        nt.kind() == kt.kind() | nt.is_ptr_shaped() and kt.is_ptr_shaped() => {
            return typecheck::expr(ir::new_conv_expr(pos, ir::OCONVNOP, kt, n))
        }
        nt.is_integer() and kt.is_integer() => {
            if n.op() == ir::OLITERAL and nt.is_signed() {
                n = ir::new_const_expr(constant::make_uint64(ir::int64_val(n) as uint64), n)
                n.set_type(kt)
                return n
            }
            return typecheck::expr(ir::new_conv_expr(pos, ir::OCONV, kt, n))
        }
        _ => {
            if kt.alignment() as uint8 < nt.alignment() as uint8 {
                base::fatalf("mapKeyTemp: key type is not sufficiently aligned, kt=%v nt=%v", kt, nt)
            }
            let tmp = o.new_temp(kt, true)
            let mutable e: ir::Node = typecheck::nod_addr(tmp)
            e = ir::new_conv_expr(pos, ir::OCONVNOP, nt.ptr_to(), e)
            e = ir::new_star_expr(pos, e)
            o.append(ir::new_assign_stmt(pos, e, n))
            return tmp
        }
    }
}

// map_key_replace_str_conv replaces OBYTES2STR by OBYTES2STRTMP
// in n to avoid string allocations for keys in map lookups.
// Returns a bool that signals if a modification was made.
// For:
// x = m[string(k)]
// x = m[T1{... Tn{..., string(k), ...}}]
// where k is [byte], T1 to Tn is a nesting of struct and array literals,
// the allocation of backing bytes for the string can be avoided
// by reusing the [byte] backing array. These are special cases
// for avoiding allocations when converting byte slices to strings.
// It would be nice to handle these generally, but because
// [byte] keys are not allowed in maps, the use of string(k)
// comes up in important cases in practice. See issue 3512.
// Note that this code does not handle the case:
// s := string(k)
// x = m[s]
// Cases like this are handled during SSA, search for slicebytetostring
// in ../ssa/_gen/generic.rules.
function map_key_replace_str_conv(n: ir::Node) -> boolean {
    let mutable replaced: boolean = false
    when n.op() is {
        ir::OBYTES2_STR => {
            let mutable n = assert_as<&ir::ConvExpr>(n)
            n.set_op(ir::OBYTES2_STRTMP)
            replaced = true
        }
        ir::OSTRUCTLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            for elem in n.list {
                let elem = assert_as<&ir::StructKeyExpr>(elem)
                if map_key_replace_str_conv(elem.value) {
                    replaced = true
                }
            }
        }
        ir::OARRAYLIT => {
            let n = assert_as<&ir::CompLitExpr>(n)
            for elem in n.list {
                if elem.op() == ir::OKEY {
                    elem = (assert_as<&ir::KeyExpr>(elem)).value
                }
                if map_key_replace_str_conv(elem) {
                    replaced = true
                }
            }
        }
    }
    return replaced
}

type Ordermarker = integer

// OrderState.mark_temp returns the top of the temporary variable stack.
function (o: &OrderState).mark_temp() -> Ordermarker {
    return o.temp.length() as Ordermarker
}

// OrderState.pop_temp pops temporaries off the stack until reaching the mark,
// which must have been returned by markTemp.
function (mutable o: &OrderState).pop_temp(mark: Ordermarker) {
    for n in o.temp[mark..] {
        let key = n.mini_expr.type().link_string()
        o.free[key] = o.free[key].appending(n)
    }
    o.temp = o.temp[..<mark]
}

// OrderState.stmt_list orders each of the statements in the list.
function (mutable o: &OrderState).stmt_list(l: ir::Nodes) {
    let s = l
    for i in 0..<s.length() {
        order_make_slice_copy(s[i..])
        o.stmt(s[i])
    }
}

// order_make_slice_copy matches the pattern:
// m = OMAKESLICE([]T, x); OCOPY(m, s)
// and rewrites it to:
// m = OMAKESLICECOPY([]T, x, s); nil
function order_make_slice_copy(mutable s: [ir::Node]) {
    if base::flag.n != 0 or base::flag.cfg.instrumenting {
        return
    }
    if s.length() < 2 or s[0] == nil or s[0].op() != ir::OAS or s[1] == nil or s[1].op() != ir::OCOPY {
        return
    }
    let mutable as = assert_as<&ir::AssignStmt>(s[0])
    let cp = assert_as<&ir::BinaryExpr>(s[1])
    if as.y == nil or as.y.op() != ir::OMAKESLICE or ir::is_blank(as.x) or as.x.op() != ir::ONAME or cp.x.op() != ir::ONAME or cp.y.op() != ir::ONAME or as.x.name() != cp.x.name() or cp.x.name() == cp.y.name() {
        return
    }
    let mutable mk = assert_as<&ir::MakeExpr>(as.y)
    if mk.mini_expr.mini_node.esc() == ir::ESC_NONE or mk.len == nil or mk.cap != nil {
        return
    }
    mk.set_op(ir::OMAKESLICECOPY)
    mk.cap = cp.y
    mk.mini_expr.set_bounded(mk.len.op() == ir::OLEN and ir::same_safe_expr((assert_as<&ir::UnaryExpr>(mk.len)).x, cp.y))
    as.y = typecheck::expr(mk)
    s[1] = nil
}

// OrderState.edge inserts coverage instrumentation for libfuzzer.
function (mutable o: &OrderState).edge() {
    if base::debug.libfuzzer == 0 {
        return
    }
    let mutable counter = staticinit::static_name(types::types[types::TUINT8])
    counter.set_libfuzzer8_bit_counter(true)
    counter.linksym().type = objabi::SLIBFUZZER_8_BIT_COUNTER
    o.append(ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OEQ, counter, ir::new_int(base::pos, 0xff)), [ir::new_assign_stmt(base::pos, counter, ir::new_int(base::pos, 1))], [ir::new_assign_op_stmt(base::pos, ir::OADD, counter, ir::new_int(base::pos, 1))]))
}

// order_block orders the block of statements in n into a new slice,
// and then replaces the old slice in n with the new slice.
// free is a map that can be used to obtain temporary variables by type.
function order_block(mutable n: &ir::Nodes, free: {string: [&ir::Name]}) {
    if (*n).length() != 0 {
        ir::set_pos((*n)[0])
    }
    let mutable order = OrderState {}
    order.free = free
    let mark = order.mark_temp()
    order.edge()
    order.stmt_list(*n)
    order.pop_temp(mark)
    *n = order.out
}

// OrderState.expr_in_place orders the side effects in *np and
// leaves them as the init list of the final *np.
// The result of exprInPlace MUST be assigned back to n, e.g.
// n.Left = o.exprInPlace(n.Left)
function (mutable o: &OrderState).expr_in_place(mutable n: ir::Node) -> ir::Node {
    let mutable order = OrderState {}
    order.free = o.free
    n = order.expr(n, nil)
    n = ir::init_expr(order.out, n)
    o.temp = o.temp.extend(order.temp)
    return n
}

// order_stmt_in_place orders the side effects of the single statement *np
// and replaces it with the resulting statement list.
// The result of orderStmtInPlace MUST be assigned back to n, e.g.
// n.Left = orderStmtInPlace(n.Left)
// free is a map that can be used to obtain temporary variables by type.
function order_stmt_in_place(n: ir::Node, free: {string: [&ir::Name]}) -> ir::Node {
    let mutable order = OrderState {}
    order.free = free
    let mark = order.mark_temp()
    order.stmt(n)
    order.pop_temp(mark)
    return ir::new_block_stmt(src::no_x_pos, order.out)
}

// OrderState.init moves n's init list to o.out.
function (mutable o: &OrderState).init(n: ir::Node) {
    if ir::may_be_shared(n) {
        if n.init().length() > 0 {
            base::fatalf("order.init shared node with ninit")
        }
        return
    }
    o.stmt_list(ir::take_init(n))
}

// OrderState.call orders the call expression n.
// n.Op is OCALLFUNC/OCALLINTER or a builtin like OCOPY.
function (mutable o: &OrderState).call(nn: ir::Node) {
    if nn.init().length() > 0 {
        base::fatalf("%v with unexpected ninit", nn.op())
    }
    if nn.op() == ir::OCALLMETH {
        base::fatalf_at(nn.pos(), "OCALLMETH missed by typecheck")
    }
    if nn.op() != ir::OCALLFUNC and nn.op() != ir::OCALLINTER {
        when nn is {
            _ => {
                base::fatalf("unexpected call: %+v", n)
            }
            &ir::UnaryExpr as n => {
                n.x = o.expr(n.x, nil)
            }
            &ir::ConvExpr as n => {
                n.x = o.expr(n.x, nil)
            }
            &ir::BinaryExpr as n => {
                n.x = o.expr(n.x, nil)
                n.y = o.expr(n.y, nil)
            }
            &ir::MakeExpr as n => {
                n.len = o.expr(n.len, nil)
                n.cap = o.expr(n.cap, nil)
            }
            &ir::CallExpr as n => {
                o.expr_list(n.args)
            }
        }
        return
    }
    let mutable n = assert_as<&ir::CallExpr>(nn)
    typecheck::assert_fixed_call(n)
    if ir::is_func_pc_intrinsic(n) and ir::is_iface_of_func(n.args[0]) != nil {
        return
    }
    n.fun = o.expr(n.fun, nil)
    o.expr_list(n.args)
}

// OrderState.map_assign appends n to o.out.
function (mutable o: &OrderState).map_assign(n: ir::Node) {
    when n.op() is {
        ir::OAS => {
            let mutable n = assert_as<&ir::AssignStmt>(n)
            if n.x.op() == ir::OINDEXMAP {
                n.y = o.safe_map_rhs(n.y)
            }
            o.out = o.out.appending(n)
        }
        ir::OASOP => {
            let mutable n = assert_as<&ir::AssignOpStmt>(n)
            if n.x.op() == ir::OINDEXMAP {
                n.y = o.safe_map_rhs(n.y)
            }
            o.out = o.out.appending(n)
        }
        _ => {
            base::fatalf("order.mapAssign %v", n.op())
        }
    }
}

function (mutable o: &OrderState).safe_map_rhs(r: ir::Node) -> ir::Node {
    if r.op() == ir::OAPPEND {
        let r = assert_as<&ir::CallExpr>(r)
        let mutable s = r.args[1..]
        for (i, n) in s {
            s[i] = o.cheap_expr(n)
        }
        return r
    }
    return o.cheap_expr(r)
}

// OrderState.stmt orders the statement n, appending to o.out.
function (mutable o: &OrderState).stmt(n: ir::Node) {
    if n == nil {
        return
    }
    let lno = ir::set_pos(n)
    o.init(n)
    when n.op() is {
        ir::OINLMARK => {
            o.out = o.out.appending(n)
        }
        ir::OAS => {
            let mutable n = assert_as<&ir::AssignStmt>(n)
            let t = o.mark_temp()
            let map_append = n.x.op() == ir::OINDEXMAP and n.y.op() == ir::OAPPEND and ir::same_safe_expr(n.x, (assert_as<&ir::CallExpr>(n.y)).args[0])
            n.x = o.expr(n.x, nil)
            if map_append {
                let mutable index_lhs = assert_as<&ir::IndexExpr>(n.x)
                index_lhs.x = o.cheap_expr(index_lhs.x)
                index_lhs.index = o.cheap_expr(index_lhs.index)
                let call = assert_as<&ir::CallExpr>(n.y)
                let mutable arg0 = call.args[0]
                while arg0.op() == ir::OCONVNOP {
                    arg0 = (assert_as<&ir::ConvExpr>(arg0)).x
                }
                let mutable index_rhs = assert_as<&ir::IndexExpr>(arg0)
                index_rhs.x = index_lhs.x
                index_rhs.index = index_lhs.index
                o.expr_list(call.args[1..])
            } else {
                n.y = o.expr(n.y, n.x)
            }
            o.map_assign(n)
            o.pop_temp(t)
        }
        ir::OASOP => {
            let mutable n = assert_as<&ir::AssignOpStmt>(n)
            let t = o.mark_temp()
            n.x = o.expr(n.x, nil)
            n.y = o.expr(n.y, nil)
            if base::flag.cfg.instrumenting or (n.x.op() == ir::OINDEXMAP and (n.as_op == ir::ODIV or n.as_op == ir::OMOD)) {
                let l1 = o.safe_expr(n.x)
                let mutable l2 = ir::deep_copy(src::no_x_pos, l1)
                if l2.op() == ir::OINDEXMAP {
                    let mutable l2 = assert_as<&ir::IndexExpr>(l2)
                    l2.assigned = false
                }
                l2 = o.copy_expr(l2)
                let r = o.expr(typecheck::expr(ir::new_binary_expr(n.mini_stmt.mini_node.pos(), n.as_op, l2, n.y)), nil)
                let as = typecheck::stmt(ir::new_assign_stmt(n.mini_stmt.mini_node.pos(), l1, r))
                o.map_assign(as)
                o.pop_temp(t)
                return
            }
            o.map_assign(n)
            o.pop_temp(t)
        }
        ir::OAS2 => {
            let n = assert_as<&ir::AssignListStmt>(n)
            let t = o.mark_temp()
            o.expr_list(n.lhs)
            o.expr_list(n.rhs)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OAS2_FUNC => {
            let mutable n = assert_as<&ir::AssignListStmt>(n)
            let t = o.mark_temp()
            o.expr_list(n.lhs)
            let call = n.rhs[0]
            o.init(call)
            {
                let (ic, ok) = try_as<&ir::InlinedCallExpr>(call)
                if ok {
                    o.stmt_list(ic.body)
                    n.set_op(ir::OAS2)
                    n.rhs = ic.return_vars
                    o.expr_list(n.rhs)
                    o.out = o.out.appending(n)
                } else {
                    o.call(call)
                    o.as2func(n)
                }
            }
            o.pop_temp(t)
        }
        ir::OAS2_DOTTYPE | ir::OAS2_RECV | ir::OAS2_MAPR => {
            let n = assert_as<&ir::AssignListStmt>(n)
            let t = o.mark_temp()
            o.expr_list(n.lhs)
            {
                let r = n.rhs[0]
                when r.op() is {
                    ir::ODOTTYPE2 => {
                        let mutable r = assert_as<&ir::TypeAssertExpr>(r)
                        r.x = o.expr(r.x, nil)
                    }
                    ir::ODYNAMICDOTTYPE2 => {
                        let mutable r = assert_as<&ir::DynamicTypeAssertExpr>(r)
                        r.x = o.expr(r.x, nil)
                        r.r_type = o.expr(r.r_type, nil)
                        r.i_tab = o.expr(r.i_tab, nil)
                    }
                    ir::ORECV => {
                        let mutable r = assert_as<&ir::UnaryExpr>(r)
                        r.x = o.expr(r.x, nil)
                    }
                    ir::OINDEXMAP => {
                        let mutable r = assert_as<&ir::IndexExpr>(r)
                        r.x = o.expr(r.x, nil)
                        r.index = o.expr(r.index, nil)
                        _ = map_key_replace_str_conv(r.index)
                        r.index = o.map_key_temp(r.mini_expr.mini_node.pos(), r.x.type(), r.index)
                    }
                    _ => {
                        base::fatalf("order.stmt: %v", r.op())
                    }
                }
            }
            o.as2ok(n)
            o.pop_temp(t)
        }
        ir::OBLOCK => {
            let n = assert_as<&ir::BlockStmt>(n)
            o.stmt_list(n.list)
        }
        ir::OBREAK | ir::OCONTINUE | ir::ODCL | ir::OFALL | ir::OGOTO | ir::OLABEL | ir::OTAILCALL => {
            o.out = o.out.appending(n)
        }
        ir::OCALLFUNC | ir::OCALLINTER => {
            let n = assert_as<&ir::CallExpr>(n)
            let t = o.mark_temp()
            o.call(n)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OINLCALL => {
            let n = assert_as<&ir::InlinedCallExpr>(n)
            o.stmt_list(n.body)
            for result in n.return_vars {
                if staticinit::any_side_effects(result) {
                    base::fatalf_at(result.pos(), "inlined call result has side effects: %v", result)
                }
            }
        }
        ir::OCHECKNIL | ir::OCLEAR | ir::OCLOSE | ir::OPANIC | ir::ORECV => {
            let mutable n = assert_as<&ir::UnaryExpr>(n)
            let t = o.mark_temp()
            n.x = o.expr(n.x, nil)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OCOPY => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            let t = o.mark_temp()
            n.x = o.expr(n.x, nil)
            n.y = o.expr(n.y, nil)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OPRINT | ir::OPRINTLN | ir::ORECOVER => {
            let n = assert_as<&ir::CallExpr>(n)
            let t = o.mark_temp()
            o.call(n)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::ODEFER | ir::OGO => {
            let n = assert_as<&ir::GoDeferStmt>(n)
            let t = o.mark_temp()
            o.init(n.call)
            o.call(n.call)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::ODELETE => {
            let mutable n = assert_as<&ir::CallExpr>(n)
            let t = o.mark_temp()
            n.args[0] = o.expr(n.args[0], nil)
            n.args[1] = o.expr(n.args[1], nil)
            n.args[1] = o.map_key_temp(n.mini_expr.mini_node.pos(), n.args[0].type(), n.args[1])
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OFOR => {
            let mutable n = assert_as<&ir::ForStmt>(n)
            let t = o.mark_temp()
            n.cond = o.expr_in_place(n.cond)
            order_block(&n.body, o.free)
            n.post = order_stmt_in_place(n.post, o.free)
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OIF => {
            let mutable n = assert_as<&ir::IfStmt>(n)
            let t = o.mark_temp()
            n.cond = o.expr_in_place(n.cond)
            o.pop_temp(t)
            order_block(&n.body, o.free)
            order_block(&n.else, o.free)
            o.out = o.out.appending(n)
        }
        ir::ORANGE => {
            let mutable n = assert_as<&ir::RangeStmt>(n)
            {
                let (mutable x, ok) = try_as<&ir::ConvExpr>(n.x)
                if ok {
                    when x.mini_expr.mini_node.op() is {
                        ir::OSTR2_BYTES => {
                            x.set_op(ir::OSTR2_BYTESTMP)
                            {
                                x.mini_expr.mark_non_nil()
                            }
                        }
                        ir::OSTR2_BYTESTMP => {
                            x.mini_expr.mark_non_nil()
                        }
                    }
                }
            }
            let t = o.mark_temp()
            n.x = o.expr(n.x, nil)
            let mutable order_body = true
            let mutable xt = typecheck::range_expr_type(n.x.type())
            {
                let k = xt.kind()
                when {
                    types::is_int[k] => {
                    }
                    k == types::TARRAY | k == types::TSLICE => {
                        if n.value == nil or ir::is_blank(n.value) {
                            break
                        }
                        {
                            let mutable r = n.x
                            if r.type().is_string() and r.type() != types::types[types::TSTRING] {
                                r = ir::new_conv_expr(base::pos, ir::OCONV, nil, r)
                                r.set_type(types::types[types::TSTRING])
                                r = typecheck::expr(r)
                            }
                            n.x = o.copy_expr(r)
                        }
                    }
                    k == types::TCHAN | k == types::TSTRING => {
                        let mutable r = n.x
                        if r.type().is_string() and r.type() != types::types[types::TSTRING] {
                            r = ir::new_conv_expr(base::pos, ir::OCONV, nil, r)
                            r.set_type(types::types[types::TSTRING])
                            r = typecheck::expr(r)
                        }
                        n.x = o.copy_expr(r)
                    }
                    k == types::TMAP => {
                        if is_map_clear(n) {
                            order_body = false
                            break
                        }
                        let r = n.x
                        n.x = o.copy_expr(r)
                        n.prealloc = o.new_temp(reflectdata::map_iter_type(), true)
                    }
                    _ => {
                        base::fatalf("order.stmt range %v", n.mini_stmt.mini_node.type())
                    }
                }
            }
            n.key = o.expr_in_place(n.key)
            n.value = o.expr_in_place(n.value)
            if order_body {
                order_block(&n.body, o.free)
            }
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::ORETURN => {
            let n = assert_as<&ir::ReturnStmt>(n)
            o.expr_list(n.results)
            o.out = o.out.appending(n)
        }
        ir::OSELECT => {
            let n = assert_as<&ir::SelectStmt>(n)
            let t = o.mark_temp()
            for ncas in n.cases {
                let r = ncas.comm
                ir::set_pos(ncas)
                if ncas.mini_stmt.init().length() != 0 {
                    base::fatalf("order select ninit")
                }
                if r == nil {
                    continue
                }
                when r.op() is {
                    ir::OSELRECV2 => {
                        let mutable r = assert_as<&ir::AssignListStmt>(r)
                        let mutable recv = assert_as<&ir::UnaryExpr>(r.rhs[0])
                        recv.x = o.expr(recv.x, nil)
                        if not ir::is_auto_tmp(recv.x) {
                            recv.x = o.copy_expr(recv.x)
                        }
                        let mutable init = ir::take_init(r)
                        let colas = r.def
                        let do = function(i: integer, mutable t: &types::Type) {
                            let n = r.lhs[i]
                            if ir::is_blank(n) {
                                return
                            }
                            if colas {
                                if init.length() > 0 and init[0].op() == ir::ODCL and (assert_as<&ir::Decl>(init[0])).x == n {
                                    init = init[1..]
                                    if init.length() > 0 and init[0].op() == ir::OAS and (assert_as<&ir::AssignStmt>(init[0])).x == n {
                                        init = init[1..]
                                    }
                                }
                                let dcl = typecheck::stmt(ir::new_decl(base::pos, ir::ODCL, assert_as<&ir::Name>(n)))
                                ncas.mini_stmt.ptr_init().append(dcl)
                            }
                            let tmp = o.new_temp(t, t.has_pointers())
                            let as = typecheck::stmt(ir::new_assign_stmt(base::pos, n, typecheck::conv(tmp, n.type())))
                            ncas.mini_stmt.ptr_init().append(as)
                            r.lhs[i] = tmp
                        }
                        do(0, recv.x.type().elem())
                        do(1, types::types[types::TBOOL])
                        if init.length() != 0 {
                            ir::dump_list("ninit", init)
                            base::fatalf("ninit on select recv")
                        }
                        order_block(ncas.mini_stmt.ptr_init(), o.free)
                    }
                    ir::OSEND => {
                        let mutable r = assert_as<&ir::SendStmt>(r)
                        if r.mini_stmt.init().length() != 0 {
                            ir::dump_list("ninit", r.mini_stmt.init())
                            base::fatalf("ninit on select send")
                        }
                        r.chan = o.expr(r.chan, nil)
                        if not ir::is_auto_tmp(r.chan) {
                            r.chan = o.copy_expr(r.chan)
                        }
                        r.value = o.expr(r.value, nil)
                        if not ir::is_auto_tmp(r.value) {
                            r.value = o.copy_expr(r.value)
                        }
                    }
                    _ => {
                        ir::dump("select case", r)
                        base::fatalf("unknown op in select %v", r.op())
                    }
                }
            }
            for cas in n.cases {
                order_block(&cas.body, o.free)
                cas.body.prepend(ir::take_init(cas)...)
            }
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OSEND => {
            let mutable n = assert_as<&ir::SendStmt>(n)
            let t = o.mark_temp()
            n.chan = o.expr(n.chan, nil)
            n.value = o.expr(n.value, nil)
            if base::flag.cfg.instrumenting {
                n.value = o.copy_expr(n.value)
            } else {
                n.value = o.addr_temp(n.value)
            }
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        ir::OSWITCH => {
            let mutable n = assert_as<&ir::SwitchStmt>(n)
            if base::debug.libfuzzer != 0 and not has_default_case(n) {
                n.cases = n.cases.appending(ir::new_case_stmt(base::pos, nil, nil))
            }
            let t = o.mark_temp()
            n.tag = o.expr(n.tag, nil)
            for ncas in n.cases {
                o.expr_list_in_place(ncas.list)
                order_block(&ncas.body, o.free)
            }
            o.out = o.out.appending(n)
            o.pop_temp(t)
        }
        _ => {
            base::fatalf("order.stmt %v", n.op())
        }
    }
    base::pos = lno
}

function has_default_case(n: &ir::SwitchStmt) -> boolean {
    for ncas in n.cases {
        if ncas.list.length() == 0 {
            return true
        }
    }
    return false
}

// OrderState.expr_list orders the expression list l into o.
function (mutable o: &OrderState).expr_list(l: ir::Nodes) {
    let mutable s = l
    for i in 0..<s.length() {
        s[i] = o.expr(s[i], nil)
    }
}

// OrderState.expr_list_in_place orders the expression list l but saves
// the side effects on the individual expression ninit lists.
function (mutable o: &OrderState).expr_list_in_place(l: ir::Nodes) {
    let mutable s = l
    for i in 0..<s.length() {
        s[i] = o.expr_in_place(s[i])
    }
}

function (mutable o: &OrderState).expr_no_lhs(n: ir::Node) -> ir::Node {
    return o.expr(n, nil)
}

// OrderState.expr orders a single expression, appending side
// effects to o.out as needed.
// If this is part of an assignment lhs = *np, lhs is given.
// Otherwise lhs == nil. (When lhs != nil it may be possible
// to avoid copying the result of the expression to a temporary.)
// The result of expr MUST be assigned back to n, e.g.
// n.Left = o.expr(n.Left, lhs)
function (mutable o: &OrderState).expr(mutable n: ir::Node, lhs: ir::Node) -> ir::Node {
    if n == nil {
        return n
    }
    let lno = ir::set_pos(n)
    n = o.expr1(n, lhs)
    base::pos = lno
    return n
}

function (mutable o: &OrderState).expr1(n: ir::Node, lhs: ir::Node) -> ir::Node {
    o.init(n)
    when n.op() is {
        ir::OADDSTR => {
            let mutable n = assert_as<&ir::AddStringExpr>(n)
            o.expr_list(n.list)
            if n.list.length() > 5 {
                let t = types::new_array(types::types[types::TSTRING], n.list.length() as int64)
                n.prealloc = o.new_temp(t, false)
            }
            let mutable hasbyte = false
            let mutable haslit = false
            for n1 in n.list {
                hasbyte = hasbyte or n1.op() == ir::OBYTES2_STR
                haslit = haslit or (n1.op() == ir::OLITERAL and ir::string_val(n1).length() != 0)
            }
            if haslit and hasbyte {
                for n2 in n.list {
                    if n2.op() == ir::OBYTES2_STR {
                        let mutable n2 = assert_as<&ir::ConvExpr>(n2)
                        n2.set_op(ir::OBYTES2_STRTMP)
                    }
                }
            }
            return n
        }
        ir::OINDEXMAP => {
            let mutable n = assert_as<&ir::IndexExpr>(n)
            n.x = o.expr(n.x, nil)
            n.index = o.expr(n.index, nil)
            let mutable need_copy = false
            if not n.assigned {
                need_copy = map_key_replace_str_conv(n.index)
                if base::flag.cfg.instrumenting {
                    need_copy = true
                }
            }
            n.index = o.map_key_temp(n.mini_expr.mini_node.pos(), n.x.type(), n.index)
            if need_copy {
                return o.copy_expr(n)
            }
            return n
        }
        ir::OCONVIFACE => {
            let mutable n = assert_as<&ir::ConvExpr>(n)
            n.x = o.expr(n.x, nil)
            if n.x.type().is_interface() {
                return n
            }
            {
                let (_, _, needsaddr) = data_word_func_name(n.x.type())
                if needsaddr or is_static_composite_literal(n.x) {
                    n.x = o.addr_temp(n.x)
                }
            }
            return n
        }
        ir::OCONVNOP => {
            let mutable n = assert_as<&ir::ConvExpr>(n)
            if n.x.op() == ir::OCALLMETH {
                base::fatalf_at(n.x.pos(), "OCALLMETH missed by typecheck")
            }
            if n.mini_expr.type().is_kind(types::TUNSAFEPTR) and n.x.type().is_kind(types::TUINTPTR) and (n.x.op() == ir::OCALLFUNC or n.x.op() == ir::OCALLINTER) {
                let call = assert_as<&ir::CallExpr>(n.x)
                o.init(call)
                o.call(call)
                if lhs == nil or lhs.op() != ir::ONAME or base::flag.cfg.instrumenting {
                    return o.copy_expr(n)
                }
            } else {
                n.x = o.expr(n.x, nil)
            }
            return n
        }
        ir::OANDAND | ir::OOROR => {
            let mutable n = assert_as<&ir::LogicalExpr>(n)
            let r = o.new_temp(n.mini_expr.type(), false)
            let lhs = o.expr(n.x, nil)
            o.out = o.out.appending(typecheck::stmt(ir::new_assign_stmt(base::pos, r, lhs)))
            let saveout = o.out
            o.out = nil
            let t = o.mark_temp()
            o.edge()
            let rhs = o.expr(n.y, nil)
            o.out = o.out.appending(typecheck::stmt(ir::new_assign_stmt(base::pos, r, rhs)))
            o.pop_temp(t)
            let gen = o.out
            o.out = saveout
            let mutable nif = ir::new_if_stmt(base::pos, r, nil, nil)
            if n.mini_expr.mini_node.op() == ir::OANDAND {
                nif.body = gen
            } else {
                nif.else = gen
            }
            o.out = o.out.appending(nif)
            return r
        }
        ir::OCALLMETH => {
            base::fatalf_at(n.pos(), "OCALLMETH missed by typecheck")
            panic("unreachable")
        }
        ir::OCALLFUNC | ir::OCALLINTER | ir::OCAP | ir::OCOMPLEX | ir::OCOPY | ir::OIMAG | ir::OLEN | ir::OMAKECHAN | ir::OMAKEMAP | ir::OMAKESLICE | ir::OMAKESLICECOPY | ir::OMAX | ir::OMIN | ir::ONEW | ir::OREAL | ir::ORECOVER | ir::OSTR2_BYTES | ir::OSTR2_BYTESTMP | ir::OSTR2_RUNES => {
            if is_rune_count(n) {
                let mutable conv = assert_as<&ir::ConvExpr>((assert_as<&ir::UnaryExpr>(n)).x)
                conv.x = o.expr(conv.x, nil)
            } else {
                o.call(n)
            }
            if lhs == nil or lhs.op() != ir::ONAME or base::flag.cfg.instrumenting {
                return o.copy_expr(n)
            }
            return n
        }
        ir::OINLCALL => {
            let mutable n = assert_as<&ir::InlinedCallExpr>(n)
            o.stmt_list(n.body)
            return n.single_result()
        }
        ir::OAPPEND => {
            let mutable n = assert_as<&ir::CallExpr>(n)
            if is_append_of_make(n) {
                n.args[0] = o.expr(n.args[0], nil)
                let mutable mk = assert_as<&ir::MakeExpr>(n.args[1])
                mk.len = o.expr(mk.len, nil)
            } else {
                o.expr_list(n.args)
            }
            if lhs == nil or (lhs.op() != ir::ONAME and not ir::same_safe_expr(lhs, n.args[0])) {
                return o.copy_expr(n)
            }
            return n
        }
        ir::OSLICE | ir::OSLICEARR | ir::OSLICESTR | ir::OSLICE3 | ir::OSLICE3_ARR => {
            let mutable n = assert_as<&ir::SliceExpr>(n)
            n.x = o.expr(n.x, nil)
            n.low = o.cheap_expr(o.expr(n.low, nil))
            n.high = o.cheap_expr(o.expr(n.high, nil))
            n.max = o.cheap_expr(o.expr(n.max, nil))
            if lhs == nil or (lhs.op() != ir::ONAME and not ir::same_safe_expr(lhs, n.x)) {
                return o.copy_expr(n)
            }
            return n
        }
        ir::OCLOSURE => {
            let mutable n = assert_as<&ir::ClosureExpr>(n)
            if n.mini_expr.transient() and n.func.closure_vars.length() > 0 {
                n.prealloc = o.new_temp(typecheck::closure_type(n), false)
            }
            return n
        }
        ir::OMETHVALUE => {
            let mutable n = assert_as<&ir::SelectorExpr>(n)
            n.x = o.expr(n.x, nil)
            if n.mini_expr.transient() {
                let t = typecheck::method_value_type(n)
                n.prealloc = o.new_temp(t, false)
            }
            return n
        }
        ir::OSLICELIT => {
            let mutable n = assert_as<&ir::CompLitExpr>(n)
            o.expr_list(n.list)
            if n.mini_expr.transient() {
                let t = types::new_array(n.mini_expr.type().elem(), n.len)
                n.prealloc = o.new_temp(t, false)
            }
            return n
        }
        ir::ODOTTYPE | ir::ODOTTYPE2 => {
            let mutable n = assert_as<&ir::TypeAssertExpr>(n)
            n.x = o.expr(n.x, nil)
            if not types::is_direct_iface(n.mini_expr.type()) or base::flag.cfg.instrumenting {
                return o.copy_expr_clear(n)
            }
            return n
        }
        ir::ORECV => {
            let mutable n = assert_as<&ir::UnaryExpr>(n)
            n.x = o.expr(n.x, nil)
            return o.copy_expr_clear(n)
        }
        ir::OEQ | ir::ONE | ir::OLT | ir::OLE | ir::OGT | ir::OGE => {
            let mutable n = assert_as<&ir::BinaryExpr>(n)
            n.x = o.expr(n.x, nil)
            n.y = o.expr(n.y, nil)
            let mutable t = n.x.type()
            when {
                t.is_string() => {
                    if n.x.op() == ir::OBYTES2_STR {
                        (assert_as<&ir::ConvExpr>(n.x)).set_op(ir::OBYTES2_STRTMP)
                    }
                    if n.y.op() == ir::OBYTES2_STR {
                        (assert_as<&ir::ConvExpr>(n.y)).set_op(ir::OBYTES2_STRTMP)
                    }
                }
                t.is_struct() or t.is_array() => {
                    n.x = o.addr_temp(n.x)
                    n.y = o.addr_temp(n.y)
                }
            }
            return n
        }
        ir::OMAPLIT => {
            let mutable n = assert_as<&ir::CompLitExpr>(n)
            let entries = n.list
            let mutable statics = entries[..<0]
            let mutable dynamics: [&ir::KeyExpr] = nil
            for r in entries {
                let mutable r = assert_as<&ir::KeyExpr>(r)
                if not is_static_composite_literal(r.key) or not is_static_composite_literal(r.value) {
                    dynamics = dynamics.appending(r)
                    continue
                }
                r = assert_as<&ir::KeyExpr>(o.expr(r, nil))
                if not is_static_composite_literal(r.key) or not is_static_composite_literal(r.value) {
                    dynamics = dynamics.appending(r)
                    continue
                }
                statics = statics.appending(r)
            }
            n.list = statics
            if dynamics.length() == 0 {
                return n
            }
            let m = o.new_temp(n.mini_expr.type(), false)
            let as = ir::new_assign_stmt(base::pos, m, n)
            typecheck::stmt(as)
            o.stmt(as)
            for r in dynamics {
                let mutable lhs = assert_as<&ir::IndexExpr>(typecheck::assign_expr(ir::new_index_expr(base::pos, m, r.key)))
                base::assertf_at(lhs.mini_expr.mini_node.op() == ir::OINDEXMAP, lhs.mini_expr.mini_node.pos(), "want OINDEXMAP, have %+v", lhs)
                lhs.r_type = n.r_type
                let as = ir::new_assign_stmt(base::pos, lhs, r.value)
                typecheck::stmt(as)
                o.stmt(as)
            }
            n.len += dynamics.length() as int64
            return m
        }
        _ => {
            if o.edit == nil {
                o.edit = o.expr_no_lhs
            }
            ir::edit_children(n, o.edit)
            return n
        }
    }
}

// OrderState.as2func orders OAS2FUNC nodes. It creates temporaries to ensure left-to-right assignment.
// The caller should order the right-hand side of the assignment before calling order.as2func.
// It rewrites,
// a, b, a = ...
// as
// tmp1, tmp2, tmp3 = ...
// a, b, a = tmp1, tmp2, tmp3
// This is necessary to ensure left to right assignment order.
function (mutable o: &OrderState).as2func(mutable n: &ir::AssignListStmt) {
    let mutable results = n.rhs[0].type()
    let mutable as = ir::new_assign_list_stmt(n.mini_stmt.mini_node.pos(), ir::OAS2, nil, nil)
    for (i, nl) in n.lhs {
        if not ir::is_blank(nl) {
            let mutable typ = results.field(i).type
            let tmp = o.new_temp(typ, typ.has_pointers())
            n.lhs[i] = tmp
            as.lhs = as.lhs.appending(nl)
            as.rhs = as.rhs.appending(tmp)
        }
    }
    o.out = o.out.appending(n)
    o.stmt(typecheck::stmt(as))
}

// OrderState.as2ok orders OAS2XXX with ok.
// Just like as2func, this also adds temporaries to ensure left-to-right assignment.
function (mutable o: &OrderState).as2ok(mutable n: &ir::AssignListStmt) {
    let mutable as = ir::new_assign_list_stmt(n.mini_stmt.mini_node.pos(), ir::OAS2, nil, nil)
    let do = function(i: integer, mutable typ: &types::Type) {
        {
            let nl = n.lhs[i]
            if not ir::is_blank(nl) {
                let mutable tmp: ir::Node = o.new_temp(typ, typ.has_pointers())
                n.lhs[i] = tmp
                as.lhs = as.lhs.appending(nl)
                if i == 1 {
                    tmp = typecheck::conv(tmp, nl.type())
                }
                as.rhs = as.rhs.appending(tmp)
            }
        }
    }
    do(0, n.rhs[0].type())
    do(1, types::types[types::TBOOL])
    o.out = o.out.appending(n)
    o.stmt(typecheck::stmt(as))
}

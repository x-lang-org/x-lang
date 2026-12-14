// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/assign.go
module walk

import go.constant
import internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

// walk_assign walks an OAS (AssignExpr) or OASOP (AssignOpExpr) node.
function walk_assign(mutable init: &ir::Nodes, mutable n: ir::Node) -> ir::Node {
    init.append(ir::take_init(n)...)
    let mutable left: ir::Node = nil
    let mutable right: ir::Node = nil
    when n.op() is {
        ir::OAS => {
            let n = assert_as<&ir::AssignStmt>(n)
            (left, right) = (n.x, n.y)
        }
        ir::OASOP => {
            let n = assert_as<&ir::AssignOpStmt>(n)
            (left, right) = (n.x, n.y)
        }
    }
    let mutable map_append: &ir::CallExpr = nil
    if left.op() == ir::OINDEXMAP and right.op() == ir::OAPPEND {
        let left = assert_as<&ir::IndexExpr>(left)
        map_append = assert_as<&ir::CallExpr>(right)
        if not ir::same_safe_expr(left, map_append.args[0]) {
            base::fatalf("not same expressions: %v != %v", left, map_append.args[0])
        }
    }
    left = walk_expr(left, init)
    left = safe_expr(left, init)
    if map_append != nil {
        map_append.args[0] = left
    }
    if n.op() == ir::OASOP {
        n = ir::new_assign_stmt(base::pos, left, typecheck::expr(ir::new_binary_expr(base::pos, (assert_as<&ir::AssignOpStmt>(n)).as_op, left, right)))
    } else {
        (assert_as<&ir::AssignStmt>(n)).x = left
    }
    let mutable as = assert_as<&ir::AssignStmt>(n)
    if oaslit(as, init) {
        return ir::new_block_stmt(as.mini_stmt.mini_node.pos(), nil)
    }
    if as.y == nil {
        return as
    }
    if not base::flag.cfg.instrumenting and ir::is_zero(as.y) {
        return as
    }
    when as.y.op() is {
        ir::ORECV => {
            let mutable recv = assert_as<&ir::UnaryExpr>(as.y)
            recv.x = walk_expr(recv.x, init)
            let n1 = typecheck::nod_addr(as.x)
            let r = recv.x
            return mkcall1(chanfn("chanrecv1", 2, r.type()), nil, init, r, n1)
        }
        ir::OAPPEND => {
            let mutable call = assert_as<&ir::CallExpr>(as.y)
            if call.mini_expr.type().elem().not_in_heap() {
                base::errorf("%v can't be allocated in Go; it is incomplete (or unallocatable)", call.mini_expr.type().elem())
            }
            let mutable r: ir::Node = nil
            when {
                is_append_of_make(call) => {
                    r = extend_slice(call, init)
                }
                call.is_ddd => {
                    r = append_slice(call, init)
                }
                _ => {
                    r = walk_append(call, init, as)
                }
            }
            as.y = r
            if r.op() == ir::OAPPEND {
                let mutable r = assert_as<&ir::CallExpr>(r)
                r.fun = reflectdata::append_elem_r_type(base::pos, r)
                return as
            }
        }
        _ => {
            as.y = walk_expr(as.y, init)
        }
    }
    if as.x != nil and as.y != nil {
        return convas(as, init)
    }
    return as
}

// walk_assign_dot_type walks an OAS2DOTTYPE node.
function walk_assign_dot_type(mutable n: &ir::AssignListStmt, mutable init: &ir::Nodes) -> ir::Node {
    walk_expr_list_safe(n.lhs, init)
    {
        let (mutable r, ok) = try_as<&ir::TypeAssertExpr>(n.rhs[0])
        if ok and r.mini_expr.mini_node.op() == ir::ODOTTYPE2 and not r.mini_expr.type().is_interface() {
            if shape_type_assert_impossible(r.x, r.mini_expr.type()) {
                init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, ir::blank_node, walk_expr(r.x, init))))
                init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, n.lhs[0], ir::new_zero(base::pos, r.mini_expr.type()))))
                init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, n.lhs[1], ir::new_bool(base::pos, false))))
                return ir::new_block_stmt(base::pos, nil)
            }
        }
    }
    n.rhs[0] = walk_expr(n.rhs[0], init)
    return n
}

// walk_assign_func walks an OAS2FUNC node.
function walk_assign_func(mutable init: &ir::Nodes, mutable n: &ir::AssignListStmt) -> ir::Node {
    init.append(ir::take_init(n)...)
    let mutable r = n.rhs[0]
    walk_expr_list_safe(n.lhs, init)
    r = walk_expr(r, init)
    if ir::is_intrinsic_call(assert_as<&ir::CallExpr>(r)) {
        n.rhs = [r]
        return n
    }
    init.append(r)
    let ll = ascompatet(n.lhs, r.type())
    return ir::new_block_stmt(src::no_x_pos, ll)
}

// walk_assign_list walks an OAS2 node.
function walk_assign_list(mutable init: &ir::Nodes, n: &ir::AssignListStmt) -> ir::Node {
    init.append(ir::take_init(n)...)
    return ir::new_block_stmt(src::no_x_pos, ascompatee(ir::OAS, n.lhs, n.rhs))
}

// walk_assign_map_read walks an OAS2MAPR node.
function walk_assign_map_read(mutable init: &ir::Nodes, mutable n: &ir::AssignListStmt) -> ir::Node {
    init.append(ir::take_init(n)...)
    let mutable r = assert_as<&ir::IndexExpr>(n.rhs[0])
    walk_expr_list_safe(n.lhs, init)
    r.x = walk_expr(r.x, init)
    r.index = walk_expr(r.index, init)
    let mutable t = r.x.type()
    let fast = mapfast(t)
    let key = map_key_arg(fast, r, r.index, false)
    let a = n.lhs[0]
    let mutable call: &ir::CallExpr = nil
    {
        let w = t.elem().size()
        if w <= abi::ZERO_VAL_SIZE {
            let fn = mapfn(mapaccess2[fast], t, false)
            call = mkcall1(fn, fn.type().results_tuple(), init, reflectdata::index_map_r_type(base::pos, r), r.x, key)
        } else {
            let fn = mapfn("mapaccess2_fat", t, true)
            let z = reflectdata::zero_addr(w)
            call = mkcall1(fn, fn.type().results_tuple(), init, reflectdata::index_map_r_type(base::pos, r), r.x, key, z)
        }
    }
    {
        let ok = n.lhs[1]
        if not ir::is_blank(ok) and ok.type().is_boolean() {
            call.mini_expr.type().field(1).type = ok.type()
        }
    }
    n.rhs = [call]
    n.set_op(ir::OAS2_FUNC)
    if ir::is_blank(a) {
        return walk_expr(typecheck::stmt(n), init)
    }
    let mutable var_ = typecheck::temp_at(base::pos, ir::cur_func, types::new_ptr(t.elem()))
    var_.mini_expr.mini_node.set_typecheck(1)
    var_.mini_expr.mark_non_nil()
    n.lhs[0] = var_
    init.append(walk_expr(n, init))
    let as = ir::new_assign_stmt(base::pos, a, ir::new_star_expr(base::pos, var_))
    return walk_expr(typecheck::stmt(as), init)
}

// walk_assign_recv walks an OAS2RECV node.
function walk_assign_recv(mutable init: &ir::Nodes, n: &ir::AssignListStmt) -> ir::Node {
    init.append(ir::take_init(n)...)
    let mutable r = assert_as<&ir::UnaryExpr>(n.rhs[0])
    walk_expr_list_safe(n.lhs, init)
    r.x = walk_expr(r.x, init)
    let mutable n1: ir::Node = nil
    if ir::is_blank(n.lhs[0]) {
        n1 = typecheck::nod_nil()
    } else {
        n1 = typecheck::nod_addr(n.lhs[0])
    }
    let fn = chanfn("chanrecv2", 2, r.x.type())
    let ok = n.lhs[1]
    let call = mkcall1(fn, types::types[types::TBOOL], init, r.x, n1)
    return walk_assign(init, typecheck::stmt(ir::new_assign_stmt(base::pos, ok, call)))
}

// walk_return walks an ORETURN node.
function walk_return(mutable n: &ir::ReturnStmt) -> ir::Node {
    let mutable fn = ir::cur_func
    fn.num_returns += 1
    if n.results.length() == 0 {
        return n
    }
    let results = fn.type().results()
    let mutable dsts = ([ir::Node])::with_length(results.length())
    for (i, v) in results {
        dsts[i] = typecheck::assign_expr(assert_as<&ir::Name>(v.nname))
    }
    n.results = ascompatee(n.mini_stmt.mini_node.op(), dsts, n.results)
    return n
}

// check assign type list to
// an expression list. called in
// expr-list = func()
function ascompatet(nl: ir::Nodes, mutable nr: &types::Type) -> [ir::Node] {
    if nl.length() != nr.num_fields() {
        base::fatalf("ascompatet: assignment count mismatch: %d = %d", nl.length(), nr.num_fields())
    }
    let mutable nn: ir::Nodes = nil
    for (i, l) in nl {
        if ir::is_blank(l) {
            continue
        }
        let r = nr.field(i)
        {
            let (mutable tmp, ok) = try_as<&ir::Name>(l)
            if not ok or not tmp.auto_temp() or not types::identical(tmp.mini_expr.type(), r.type) {
                base::fatalf_at(l.pos(), "assigning %v to %+v", r.type, l)
            }
        }
        let mutable res = ir::new_result_expr(base::pos, nil, types::BADWIDTH)
        res.index = i as int64
        res.mini_expr.set_type(r.type)
        res.mini_expr.mini_node.set_typecheck(1)
        nn.append(ir::new_assign_stmt(base::pos, l, res))
    }
    return nn
}

// check assign expression list to
// an expression list. called in
// expr-list = expr-list
function ascompatee(op: ir::Op, nl: [ir::Node], nr: [ir::Node]) -> [ir::Node] {
    if nl.length() != nr.length() {
        base::fatalf("assignment operands mismatch: %+v / %+v", nl as ir::Nodes, nr as ir::Nodes)
    }
    let mutable assigned: ir::NameSet = nil
    let mutable mem_write: boolean = false
    let mutable defer_result_write: boolean = false
    let affected = function(n: ir::Node) -> boolean {
        if defer_result_write {
            return true
        }
        return ir::any_val(n, function(n: ir::Node) -> boolean {
            if n.op() == ir::ONAME and assigned.has(assert_as<&ir::Name>(n)) {
                return true
            }
            if mem_write and reads_memory(n) {
                return true
            }
            return false
        })
    }
    let mutable early: ir::Nodes = nil
    let save = function(mutable np: &ir::Node) {
        {
            let n = *np
            if affected(n) {
                *np = copy_expr(n, n.type(), &early)
            }
        }
    }
    let mutable late: ir::Nodes = nil
    for (i, lorig) in nl {
        let mutable l = lorig
        let mutable r = nr[i]
        if op == ir::ORETURN and ir::same_safe_expr(l, r) {
            continue
        }
        loop {
            let init = ir::take_init(l)
            walk_stmt_list(init)
            early.append(init...)
            when l is {
                &ir::IndexExpr as ll => {
                    if ll.x.type().is_array() {
                        save(&ll.index)
                        l = ll.x
                        continue
                    }
                }
                &ir::ParenExpr as ll => {
                    l = ll.x
                    continue
                }
                &ir::SelectorExpr as ll => {
                    if ll.mini_expr.mini_node.op() == ir::ODOT {
                        l = ll.x
                        continue
                    }
                }
            }
            break
        }
        let mutable name: &ir::Name = nil
        when l.op() is {
            ir::ONAME => {
                name = assert_as<&ir::Name>(l)
            }
            ir::OINDEX | ir::OINDEXMAP => {
                let mutable l = assert_as<&ir::IndexExpr>(l)
                save(&l.x)
                save(&l.index)
            }
            ir::ODEREF => {
                let mutable l = assert_as<&ir::StarExpr>(l)
                save(&l.x)
            }
            ir::ODOTPTR => {
                let mutable l = assert_as<&ir::SelectorExpr>(l)
                save(&l.x)
            }
            _ => {
                base::fatalf("unexpected lvalue %v", l.op())
            }
        }
        save(&r)
        append_walk_stmt(&late, convas(ir::new_assign_stmt(base::pos, lorig, r), &late))
        if name == nil {
            mem_write = true
            continue
        }
        if name.class == ir::PPARAMOUT and ir::cur_func.has_defer() {
            defer_result_write = true
            continue
        }
        if ir::is_blank(name) {
            continue
        }
        if name.addrtaken() or not name.on_stack() {
            mem_write = true
            continue
        }
        assigned.add(name)
    }
    early.append(late.take()...)
    return early
}

// reads_memory reports whether the evaluation n directly reads from
// memory that might be written to indirectly.
function reads_memory(n: ir::Node) -> boolean {
    when n.op() is {
        ir::ONAME => {
            let mutable n = assert_as<&ir::Name>(n)
            if n.class == ir::PFUNC {
                return false
            }
            return n.addrtaken() or not n.on_stack()
        }
        ir::OADD | ir::OAND | ir::OANDAND | ir::OANDNOT | ir::OBITNOT | ir::OCONV | ir::OCONVIFACE | ir::OCONVNOP | ir::ODIV | ir::ODOT | ir::ODOTTYPE | ir::OLITERAL | ir::OLSH | ir::OMOD | ir::OMUL | ir::ONEG | ir::ONIL | ir::OOR | ir::OOROR | ir::OPAREN | ir::OPLUS | ir::ORSH | ir::OSUB | ir::OXOR => {
            return false
        }
    }
    return true
}

// expand append(l1, l2...) to
// init {
// s := l1
// newLen := s.len + l2.len
// // Compare as uint so growslice can panic on overflow.
// if uint(newLen) <= uint(s.cap) {
// s = s[:newLen]
// } else {
// s = growslice(s.ptr, s.len, s.cap, l2.len, T)
// }
// memmove(&s[s.len-l2.len], &l2[0], l2.len*sizeof(T))
// }
// s
// l2 is allowed to be a string.
function append_slice(mutable n: &ir::CallExpr, mutable init: &ir::Nodes) -> ir::Node {
    walk_append_args(n, init)
    let l1 = n.args[0]
    let mutable l2 = n.args[1]
    l2 = cheap_expr(l2, init)
    n.args[1] = l2
    let mutable nodes: ir::Nodes = nil
    let mutable s = typecheck::temp_at(base::pos, ir::cur_func, l1.type())
    nodes.append(ir::new_assign_stmt(base::pos, s, l1))
    let mutable elemtype = s.mini_expr.type().elem()
    let old_ptr = ir::new_unary_expr(base::pos, ir::OSPTR, s)
    let old_len = ir::new_unary_expr(base::pos, ir::OLEN, s)
    let old_cap = ir::new_unary_expr(base::pos, ir::OCAP, s)
    let num = ir::new_unary_expr(base::pos, ir::OLEN, l2)
    let new_len = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
    nodes.append(ir::new_assign_stmt(base::pos, new_len, ir::new_binary_expr(base::pos, ir::OADD, old_len, num)))
    let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
    let nuint = typecheck::conv(new_len, types::types[types::TUINT])
    let scapuint = typecheck::conv(old_cap, types::types[types::TUINT])
    nif.cond = ir::new_binary_expr(base::pos, ir::OLE, nuint, scapuint)
    nif.likely = true
    let mutable slice = ir::new_slice_expr(base::pos, ir::OSLICE, s, nil, new_len, nil)
    slice.mini_expr.set_bounded(true)
    nif.body = [ir::new_assign_stmt(base::pos, s, slice)]
    let call = walk_growslice(s, nif.mini_stmt.ptr_init(), old_ptr, new_len, old_cap, num)
    nif.else = [ir::new_assign_stmt(base::pos, s, call)]
    nodes.append(nif)
    let idx = ir::new_binary_expr(base::pos, ir::OSUB, new_len, ir::new_unary_expr(base::pos, ir::OLEN, l2))
    let mutable ncopy: ir::Node = nil
    if elemtype.has_pointers() {
        let mutable slice = ir::new_slice_expr(base::pos, ir::OSLICE, s, idx, nil, nil)
        slice.mini_expr.set_type(s.mini_expr.type())
        slice.mini_expr.set_bounded(true)
        ir::cur_func.set_wb_pos(n.mini_expr.mini_node.pos())
        let fn = typecheck::lookup_runtime("typedslicecopy", l1.type().elem(), l2.type().elem())
        let (ptr1, len1) = backing_array_ptr_len(cheap_expr(slice, &nodes))
        let (ptr2, len2) = backing_array_ptr_len(l2)
        ncopy = mkcall1(fn, types::types[types::TINT], &nodes, reflectdata::append_elem_r_type(base::pos, n), ptr1, len1, ptr2, len2)
    } else if base::flag.cfg.instrumenting and not base::flag.compiling_runtime {
        let mutable slice = ir::new_slice_expr(base::pos, ir::OSLICE, s, idx, nil, nil)
        slice.mini_expr.set_type(s.mini_expr.type())
        slice.mini_expr.set_bounded(true)
        let (ptr1, len1) = backing_array_ptr_len(cheap_expr(slice, &nodes))
        let (ptr2, len2) = backing_array_ptr_len(l2)
        let fn = typecheck::lookup_runtime("slicecopy", ptr1.type().elem(), ptr2.type().elem())
        ncopy = mkcall1(fn, types::types[types::TINT], &nodes, ptr1, len1, ptr2, len2, ir::new_int(base::pos, elemtype.size()))
    } else {
        let mutable ix = ir::new_index_expr(base::pos, s, idx)
        ix.mini_expr.set_bounded(true)
        let addr = typecheck::nod_addr(ix)
        let sptr = ir::new_unary_expr(base::pos, ir::OSPTR, l2)
        let mutable nwid = cheap_expr(typecheck::conv(ir::new_unary_expr(base::pos, ir::OLEN, l2), types::types[types::TUINTPTR]), &nodes)
        nwid = ir::new_binary_expr(base::pos, ir::OMUL, nwid, ir::new_int(base::pos, elemtype.size()))
        let fn = typecheck::lookup_runtime("memmove", elemtype, elemtype)
        ncopy = mkcall1(fn, nil, &nodes, addr, sptr, nwid)
    }
    let ln = nodes.appending(ncopy)
    typecheck::stmts(ln)
    walk_stmt_list(ln)
    init.append(ln...)
    return s
}

// is_append_of_make reports whether n is of the form append(x, make([]T, y)...).
// isAppendOfMake assumes n has already been typechecked.
function is_append_of_make(n: ir::Node) -> boolean {
    if base::flag.n != 0 or base::flag.cfg.instrumenting {
        return false
    }
    if n.typecheck() == 0 {
        base::fatalf("missing typecheck: %+v", n)
    }
    if n.op() != ir::OAPPEND {
        return false
    }
    let call = assert_as<&ir::CallExpr>(n)
    if not call.is_ddd or call.args.length() != 2 or call.args[1].op() != ir::OMAKESLICE {
        return false
    }
    let mk = assert_as<&ir::MakeExpr>(call.args[1])
    if mk.cap != nil {
        return false
    }
    let y = mk.len
    if not ir::is_const(y, constant::INT) and y.type().size() > types::types[types::TUINT].size() {
        return false
    }
    return true
}

function extend_slice(mutable n: &ir::CallExpr, mutable init: &ir::Nodes) -> ir::Node {
    let mutable l2 = typecheck::conv((assert_as<&ir::MakeExpr>(n.args[1])).len, types::types[types::TINT])
    l2 = typecheck::expr(l2)
    n.args[1] = l2
    walk_append_args(n, init)
    let l1 = n.args[0]
    l2 = n.args[1]
    let mutable nodes: [ir::Node] = nil
    let mutable nifneg = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OGE, l2, ir::new_int(base::pos, 0)), nil, nil)
    nifneg.likely = true
    nifneg.else = [mkcall("panicmakeslicelen", nil, init)]
    nodes = nodes.appending(nifneg)
    let mutable s = typecheck::temp_at(base::pos, ir::cur_func, l1.type())
    nodes = nodes.appending(ir::new_assign_stmt(base::pos, s, l1))
    let mutable nifnz = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::ONE, l2, ir::new_int(base::pos, 0)), nil, nil)
    nifnz.likely = true
    nodes = nodes.appending(nifnz)
    let mutable elemtype = s.mini_expr.type().elem()
    let nn = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
    nifnz.body = nifnz.body.appending(ir::new_assign_stmt(base::pos, nn, ir::new_binary_expr(base::pos, ir::OADD, ir::new_unary_expr(base::pos, ir::OLEN, s), l2)))
    let nuint = typecheck::conv(nn, types::types[types::TUINT])
    let capuint = typecheck::conv(ir::new_unary_expr(base::pos, ir::OCAP, s), types::types[types::TUINT])
    let mutable nif = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OLE, nuint, capuint), nil, nil)
    nif.likely = true
    let mutable nt = ir::new_slice_expr(base::pos, ir::OSLICE, s, nil, nn, nil)
    nt.mini_expr.set_bounded(true)
    nif.body = [ir::new_assign_stmt(base::pos, s, nt)]
    nif.else = [ir::new_assign_stmt(base::pos, s, walk_growslice(s, nif.mini_stmt.ptr_init(), ir::new_unary_expr(base::pos, ir::OSPTR, s), nn, ir::new_unary_expr(base::pos, ir::OCAP, s), l2))]
    nifnz.body = nifnz.body.appending(nif)
    let mutable ix = ir::new_index_expr(base::pos, s, ir::new_binary_expr(base::pos, ir::OSUB, ir::new_unary_expr(base::pos, ir::OLEN, s), l2))
    ix.mini_expr.set_bounded(true)
    let hp = typecheck::conv_nop(typecheck::nod_addr(ix), types::types[types::TUNSAFEPTR])
    let hn = typecheck::conv(ir::new_binary_expr(base::pos, ir::OMUL, l2, ir::new_int(base::pos, elemtype.size())), types::types[types::TUINTPTR])
    let mutable clrname = "memclrNoHeapPointers"
    let has_pointers = elemtype.has_pointers()
    if has_pointers {
        clrname = "memclrHasPointers"
        ir::cur_func.set_wb_pos(n.mini_expr.mini_node.pos())
    }
    let mutable clr: ir::Nodes = nil
    let clrfn = mkcall(clrname, nil, &clr, hp, hn)
    clr.append(clrfn)
    if has_pointers {
        nif.body = nif.body.extend(clr)
    } else {
        nifnz.body = nifnz.body.extend(clr)
    }
    typecheck::stmts(nodes)
    walk_stmt_list(nodes)
    init.append(nodes...)
    return s
}

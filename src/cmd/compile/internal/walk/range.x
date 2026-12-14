// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/range.go
module walk

import go.constant
import unicode.utf8
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.ssagen
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src
import cmd.internal.sys

function cheap_computable_index(width: int64) -> boolean {
    when ssagen::arch.link_arch.arch.family is {
        sys::LOONG64 | sys::PPC64 | sys::S390_X => {
            return width == 1
        }
        sys::AMD64 | sys::I386 | sys::ARM64 | sys::ARM => {
            when width is {
                1 | 2 | 4 | 8 => {
                    return true
                }
            }
        }
    }
    return false
}

// walk_range transforms various forms of ORANGE into
// simpler forms.  The result must be assigned back to n.
// Node n may also be modified in place, and may also be
// the returned node.
function walk_range(mutable nrange: &ir::RangeStmt) -> ir::Node {
    base::assert(not nrange.distinct_vars)
    if is_map_clear(nrange) {
        return map_range_clear(nrange)
    }
    let mutable nfor = ir::new_for_stmt(nrange.mini_stmt.mini_node.pos(), nil, nil, nil, nil, nrange.distinct_vars)
    nfor.mini_stmt.set_init(nrange.mini_stmt.init())
    nfor.label = nrange.label
    let a = nrange.x
    let mutable t = a.type()
    let lno = ir::set_pos(a)
    let mutable v1 = nrange.key
    let mutable v2 = nrange.value
    if ir::is_blank(v2) {
        v2 = nil
    }
    if ir::is_blank(v1) and v2 == nil {
        v1 = nil
    }
    if v1 == nil and v2 != nil {
        base::fatalf("walkRange: v2 != nil while v1 == nil")
    }
    let mutable body: [ir::Node] = nil
    let mutable init: [ir::Node] = nil
    {
        let k = t.kind()
        when {
            types::is_int[k] => {
                {
                    let nn = array_range_clear(nrange, v1, v2, a)
                    if nn != nil {
                        base::pos = lno
                        return nn
                    }
                }
                let hv1 = typecheck::temp_at(base::pos, ir::cur_func, t)
                let hn = typecheck::temp_at(base::pos, ir::cur_func, t)
                init = init.appending(ir::new_assign_stmt(base::pos, hv1, nil))
                init = init.appending(ir::new_assign_stmt(base::pos, hn, a))
                nfor.cond = ir::new_binary_expr(base::pos, ir::OLT, hv1, hn)
                nfor.post = ir::new_assign_stmt(base::pos, hv1, ir::new_binary_expr(base::pos, ir::OADD, hv1, ir::new_int(base::pos, 1)))
                if v1 != nil {
                    body = [range_assign(nrange, hv1)]
                }
            }
            k == types::TARRAY | k == types::TSLICE | k == types::TPTR => {
                {
                    let nn = array_range_clear(nrange, v1, v2, a)
                    if nn != nil {
                        base::pos = lno
                        return nn
                    }
                }
                let mutable elem: &types::Type = nil
                when t.kind() is {
                    types::TSLICE | types::TARRAY => {
                        elem = t.elem()
                    }
                    types::TPTR => {
                        elem = t.elem().elem()
                    }
                }
                let ha = a
                let hv1 = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
                let hn = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
                init = init.appending(ir::new_assign_stmt(base::pos, hv1, nil))
                init = init.appending(ir::new_assign_stmt(base::pos, hn, ir::new_unary_expr(base::pos, ir::OLEN, ha)))
                nfor.cond = ir::new_binary_expr(base::pos, ir::OLT, hv1, hn)
                nfor.post = ir::new_assign_stmt(base::pos, hv1, ir::new_binary_expr(base::pos, ir::OADD, hv1, ir::new_int(base::pos, 1)))
                if v1 == nil {
                    break
                }
                if v2 == nil {
                    body = [range_assign(nrange, hv1)]
                    break
                }
                if cheap_computable_index(elem.size()) {
                    let mutable tmp = ir::new_index_expr(base::pos, ha, hv1)
                    tmp.mini_expr.set_bounded(true)
                    body = [range_assign2(nrange, hv1, tmp)]
                    break
                }
                let mutable hs: ir::Node = nil
                if t.is_slice() {
                    hs = ha
                } else {
                    let mutable arr: ir::Node = nil
                    if t.is_ptr() {
                        arr = ha
                    } else {
                        arr = typecheck::nod_addr(ha)
                        arr.set_type(t.ptr_to())
                        arr.set_typecheck(1)
                    }
                    hs = ir::new_slice_expr(base::pos, ir::OSLICEARR, arr, nil, nil, nil)
                    hs.set_type(types::new_slice(elem))
                    hs.set_typecheck(1)
                }
                let mutable ptr = ir::new_unary_expr(base::pos, ir::OSPTR, hs)
                ptr.mini_expr.set_bounded(true)
                let mutable hu_val = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUNSAFEPTR], ptr)
                hu_val = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUINTPTR], hu_val)
                let hu = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TUINTPTR])
                init = init.appending(ir::new_assign_stmt(base::pos, hu, hu_val))
                let mutable hp_val = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUNSAFEPTR], hu)
                hp_val.set_check_ptr(true)
                hp_val = ir::new_conv_expr(base::pos, ir::OCONVNOP, elem.ptr_to(), hp_val)
                let hp = typecheck::temp_at(base::pos, ir::cur_func, elem.ptr_to())
                body = body.appending(ir::new_assign_stmt(base::pos, hp, hp_val))
                let mutable e = ir::new_star_expr(base::pos, hp)
                e.mini_expr.set_bounded(true)
                let a = range_assign2(nrange, hv1, e)
                body = body.appending(a)
                hu_val = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUNSAFEPTR], hp)
                hu_val = ir::new_conv_expr(base::pos, ir::OCONVNOP, types::types[types::TUINTPTR], hu_val)
                let as = ir::new_assign_stmt(base::pos, hu, ir::new_binary_expr(base::pos, ir::OADD, hu_val, ir::new_int(base::pos, elem.size())))
                nfor.post = ir::new_block_stmt(base::pos, [nfor.post, as])
            }
            k == types::TMAP => {
                let ha = a
                let mutable hit = nrange.prealloc
                let mutable th = hit.mini_expr.type()
                let keysym = th.field(0).sym
                let elemsym = th.field(1).sym
                let iter_init = "mapIterStart"
                let iter_next = "mapIterNext"
                let mutable fn = typecheck::lookup_runtime(iter_init, t.key(), t.elem(), th)
                init = init.appending(mkcallstmt1(fn, reflectdata::range_map_r_type(base::pos, nrange), ha, typecheck::nod_addr(hit)))
                nfor.cond = ir::new_binary_expr(base::pos, ir::ONE, ir::new_selector_expr(base::pos, ir::ODOT, hit, keysym), typecheck::nod_nil())
                fn = typecheck::lookup_runtime(iter_next, th)
                nfor.post = mkcallstmt1(fn, typecheck::nod_addr(hit))
                let key = ir::new_star_expr(base::pos, typecheck::conv_nop(ir::new_selector_expr(base::pos, ir::ODOT, hit, keysym), types::new_ptr(t.key())))
                if v1 == nil {
                    body = nil
                } else if v2 == nil {
                    body = [range_assign(nrange, key)]
                } else {
                    let elem = ir::new_star_expr(base::pos, typecheck::conv_nop(ir::new_selector_expr(base::pos, ir::ODOT, hit, elemsym), types::new_ptr(t.elem())))
                    body = [range_assign2(nrange, key, elem)]
                }
            }
            k == types::TCHAN => {
                let ha = a
                let mutable hv1 = typecheck::temp_at(base::pos, ir::cur_func, t.elem())
                hv1.mini_expr.mini_node.set_typecheck(1)
                if t.elem().has_pointers() {
                    init = init.appending(ir::new_assign_stmt(base::pos, hv1, nil))
                }
                let hb = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TBOOL])
                nfor.cond = ir::new_binary_expr(base::pos, ir::ONE, hb, ir::new_bool(base::pos, false))
                let lhs: [ir::Node] = [hv1, hb]
                let rhs: [ir::Node] = [ir::new_unary_expr(base::pos, ir::ORECV, ha)]
                let mutable a = ir::new_assign_list_stmt(base::pos, ir::OAS2_RECV, lhs, rhs)
                a.mini_stmt.mini_node.set_typecheck(1)
                nfor.cond = ir::init_expr([a], nfor.cond)
                if v1 == nil {
                    body = nil
                } else {
                    body = [range_assign(nrange, hv1)]
                }
                body = body.appending(ir::new_assign_stmt(base::pos, hv1, nil))
            }
            k == types::TSTRING => {
                let ha = a
                let hv1 = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
                let hv1t = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
                let hv2 = typecheck::temp_at(base::pos, ir::cur_func, types::rune_type)
                init = init.appending(ir::new_assign_stmt(base::pos, hv1, nil))
                nfor.cond = ir::new_binary_expr(base::pos, ir::OLT, hv1, ir::new_unary_expr(base::pos, ir::OLEN, ha))
                if v1 != nil {
                    body = body.appending(ir::new_assign_stmt(base::pos, hv1t, hv1))
                }
                let mutable nind = ir::new_index_expr(base::pos, ha, hv1)
                nind.mini_expr.set_bounded(true)
                body = body.appending(ir::new_assign_stmt(base::pos, hv2, typecheck::conv(nind, types::rune_type)))
                let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
                nif.cond = ir::new_binary_expr(base::pos, ir::OLE, hv2, ir::new_int(base::pos, utf8::RUNE_SELF - 1))
                nif.body = [ir::new_assign_stmt(base::pos, hv1, ir::new_binary_expr(base::pos, ir::OADD, hv1, ir::new_int(base::pos, 1)))]
                let mutable fn = typecheck::lookup_runtime("decoderune")
                let call = mkcall1(fn, fn.mini_expr.type().results_tuple(), &nif.else, ha, hv1)
                let a = ir::new_assign_list_stmt(base::pos, ir::OAS2, [hv2, hv1], [call])
                nif.else.append(a)
                body = body.appending(nif)
                if v1 != nil {
                    if v2 != nil {
                        body = body.appending(range_assign2(nrange, hv1t, hv2))
                    } else {
                        body = body.appending(range_assign(nrange, hv1t))
                    }
                }
            }
            _ => {
                base::fatalf("walkRange")
            }
        }
    }
    typecheck::stmts(init)
    nfor.mini_stmt.ptr_init().append(init...)
    typecheck::stmts(nfor.cond.init())
    nfor.cond = typecheck::expr(nfor.cond)
    nfor.cond = typecheck::default_lit(nfor.cond, nil)
    nfor.post = typecheck::stmt(nfor.post)
    typecheck::stmts(body)
    nfor.body.append(body...)
    nfor.body.append(nrange.body...)
    let mutable n: ir::Node = nfor
    n = walk_stmt(n)
    base::pos = lno
    return n
}

// range_assign returns "n.Key = key".
function range_assign(mutable n: &ir::RangeStmt, mutable key: ir::Node) -> ir::Node {
    key = range_convert(n, n.key.type(), key, n.key_type_word, n.key_src_r_type)
    return ir::new_assign_stmt(n.mini_stmt.mini_node.pos(), n.key, key)
}

// range_assign2 returns "n.Key, n.Value = key, value".
function range_assign2(mutable n: &ir::RangeStmt, mutable key: ir::Node, mutable value: ir::Node) -> ir::Node {
    key = range_convert(n, n.key.type(), key, n.key_type_word, n.key_src_r_type)
    value = range_convert(n, n.value.type(), value, n.value_type_word, n.value_src_r_type)
    return ir::new_assign_list_stmt(n.mini_stmt.mini_node.pos(), ir::OAS2, [n.key, n.value], [key, value])
}

// range_convert returns src, converted to dst if necessary. If a
// conversion is necessary, then typeWord and srcRType are copied to
// their respective ConvExpr fields.
function range_convert(mutable nrange: &ir::RangeStmt, mutable dst: &types::Type, mutable src: ir::Node, type_word: ir::Node, src_r_type: ir::Node) -> ir::Node {
    src = typecheck::expr(src)
    if dst.kind() == types::TBLANK or types::identical(dst, src.type()) {
        return src
    }
    let mutable n = ir::new_conv_expr(nrange.mini_stmt.mini_node.pos(), ir::OCONV, dst, src)
    n.type_word = type_word
    n.src_r_type = src_r_type
    return typecheck::expr(n)
}

// is_map_clear checks if n is of the form:
// for k := range m {
// delete(m, k)
// }
// where == for keys of map m is reflexive.
function is_map_clear(mutable n: &ir::RangeStmt) -> boolean {
    if base::flag.n != 0 or base::flag.cfg.instrumenting {
        return false
    }
    let mutable t = n.x.type()
    if n.mini_stmt.mini_node.op() != ir::ORANGE or t.kind() != types::TMAP or n.key == nil or n.value != nil {
        return false
    }
    let k = n.key
    if not ir::declared_by(k, n) {
        return false
    }
    if n.body.length() != 1 {
        return false
    }
    let stmt = n.body[0]
    if stmt == nil or stmt.op() != ir::ODELETE {
        return false
    }
    let m = n.x
    {
        let delete = assert_as<&ir::CallExpr>(stmt)
        if not ir::same_safe_expr(delete.args[0], m) or not ir::same_safe_expr(delete.args[1], k) {
            return false
        }
    }
    if not types::is_reflexive(t.key()) {
        return false
    }
    return true
}

// map_range_clear constructs a call to runtime.mapclear for the map range idiom.
function map_range_clear(nrange: &ir::RangeStmt) -> ir::Node {
    let m = nrange.x
    let orig_pos = ir::set_pos(m)
    defer function() {
        base::pos = orig_pos
    }()
    return map_clear(m, reflectdata::range_map_r_type(base::pos, nrange))
}

// map_clear constructs a call to runtime.mapclear for the map m.
function map_clear(m: ir::Node, rtyp: ir::Node) -> ir::Node {
    let mutable t = m.type()
    let fn = typecheck::lookup_runtime("mapclear", t.key(), t.elem())
    let n = mkcallstmt1(fn, rtyp, m)
    return typecheck::stmt(n)
}

// Lower n into runtime·memclr if possible, for
// fast zeroing of slices and arrays (issue 5373).
// Look for instances of
// for i := range a {
// a[i] = zero
// }
// in which the evaluation of a is side-effect-free.
// Parameters are as in walkRange: "for v1, v2 = range a".
function array_range_clear(loop_count: &ir::RangeStmt, v1: ir::Node, v2: ir::Node, a: ir::Node) -> ir::Node {
    if base::flag.n != 0 or base::flag.cfg.instrumenting {
        return nil
    }
    if v1 == nil or v2 != nil {
        return nil
    }
    if loop_count.body.length() != 1 or loop_count.body[0] == nil {
        return nil
    }
    let stmt1 = loop_count.body[0]
    if stmt1.op() != ir::OAS {
        return nil
    }
    let mutable stmt = assert_as<&ir::AssignStmt>(stmt1)
    if stmt.x.op() != ir::OINDEX {
        return nil
    }
    let lhs = assert_as<&ir::IndexExpr>(stmt.x)
    let x = lhs.x
    let mutable n = (-1) as int64
    if ir::is_const(a, constant::INT) {
        n = ir::int64_val(a)
    } else if a.type().is_array() {
        n = a.type().num_elem()
    } else if a.type().is_ptr() and a.type().elem().is_array() {
        n = a.type().elem().num_elem()
    }
    if n >= 0 {
        if not x.type().is_array() {
            return nil
        }
        if x.type().num_elem() != n {
            return nil
        }
    } else {
        if not ir::same_safe_expr(x, a) {
            return nil
        }
    }
    if not ir::same_safe_expr(lhs.index, v1) {
        return nil
    }
    if not ir::is_zero(stmt.y) {
        return nil
    }
    return array_clear(stmt.mini_stmt.mini_node.pos(), x, loop_count)
}

// array_clear constructs a call to runtime.memclr for fast zeroing of slices and arrays.
function array_clear(wb_pos: src::XPos, a: ir::Node, nrange: &ir::RangeStmt) -> ir::Node {
    let elemsize = typecheck::range_expr_type(a.type()).elem().size()
    if elemsize <= 0 {
        return nil
    }
    let mutable n = ir::new_if_stmt(base::pos, nil, nil, nil)
    let ln = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
    let as = ir::new_assign_stmt(base::pos, ln, ir::new_unary_expr(base::pos, ir::OLEN, a))
    n.mini_stmt.ptr_init().append(typecheck::stmt(as))
    n.cond = ir::new_binary_expr(base::pos, ir::ONE, ln, ir::new_int(base::pos, 0))
    let hp = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TUNSAFEPTR])
    let mutable ix = ir::new_index_expr(base::pos, a, ir::new_int(base::pos, 0))
    ix.mini_expr.set_bounded(true)
    let addr = typecheck::conv_nop(typecheck::nod_addr(ix), types::types[types::TUNSAFEPTR])
    n.body.append(ir::new_assign_stmt(base::pos, hp, addr))
    let hn = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TUINTPTR])
    let mul = typecheck::conv(ir::new_binary_expr(base::pos, ir::OMUL, ln, ir::new_int(base::pos, elemsize)), types::types[types::TUINTPTR])
    n.body.append(ir::new_assign_stmt(base::pos, hn, mul))
    let mutable fn: ir::Node = nil
    if a.type().elem().has_pointers() {
        ir::cur_func.set_wb_pos(wb_pos)
        fn = mkcallstmt("memclrHasPointers", hp, hn)
    } else {
        fn = mkcallstmt("memclrNoHeapPointers", hp, hn)
    }
    n.body.append(fn)
    if nrange != nil {
        let idx = ir::new_assign_stmt(base::pos, nrange.key, typecheck::conv(ir::new_binary_expr(base::pos, ir::OSUB, ln, ir::new_int(base::pos, 1)), nrange.key.type()))
        n.body.append(idx)
    }
    n.cond = typecheck::expr(n.cond)
    n.cond = typecheck::default_lit(n.cond, nil)
    typecheck::stmts(n.body)
    return walk_stmt(n)
}

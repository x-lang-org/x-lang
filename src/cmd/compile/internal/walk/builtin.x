// Copyright 2009 The Go Authors. All rights reserved.walk/bui
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/builtin.go
module walk

import fmt
import go.constant
import go.token
import internal.abi
import strings
import cmd.compile.internal.base
import cmd.compile.internal.escape
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.typecheck
import cmd.compile.internal.types

// Rewrite append(src, x, y, z) so that any side effects in
// x, y, z (including runtime panics) are evaluated in
// initialization statements before the append.
// For normal code generation, stop there and leave the
// rest to ssagen.
// For race detector, expand append(src, a [, b]* ) to
// init {
// s := src
// const argc = args.length() - 1
// newLen := s.len + argc
// if uint(newLen) <= uint(s.cap) {
// s = s[:newLen]
// } else {
// s = growslice(s.ptr, newLen, s.cap, argc, elemType)
// }
// s[s.len - argc] = a
// s[s.len - argc + 1] = b
// ...
// }
// s
function walk_append(mutable n: &ir::CallExpr, mutable init: &ir::Nodes, dst: ir::Node) -> ir::Node {
    if not ir::same_safe_expr(dst, n.args[0]) {
        n.args[0] = safe_expr(n.args[0], init)
        n.args[0] = walk_expr(n.args[0], init)
    }
    walk_expr_list_safe(n.args[1..], init)
    let nsrc = n.args[0]
    let mutable ls = n.args[1..]
    for (i, n) in ls {
        n = cheap_expr(n, init)
        if not types::identical(n.type(), nsrc.type().elem()) {
            n = typecheck::assign_conv(n, nsrc.type().elem(), "append")
            n = walk_expr(n, init)
        }
        ls[i] = n
    }
    let argc = n.args.length() - 1
    if argc < 1 {
        return nsrc
    }
    if not base::flag.cfg.instrumenting or base::flag.compiling_runtime {
        return n
    }
    let mutable l: [ir::Node] = nil
    let s = typecheck::temp_at(base::pos, ir::cur_func, nsrc.type())
    l = l.appending(ir::new_assign_stmt(base::pos, s, nsrc))
    let num = ir::new_int(base::pos, argc as int64)
    let new_len = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
    l = l.appending(ir::new_assign_stmt(base::pos, new_len, ir::new_binary_expr(base::pos, ir::OADD, ir::new_unary_expr(base::pos, ir::OLEN, s), num)))
    let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
    nif.cond = ir::new_binary_expr(base::pos, ir::OLE, typecheck::conv(new_len, types::types[types::TUINT]), typecheck::conv(ir::new_unary_expr(base::pos, ir::OCAP, s), types::types[types::TUINT]))
    nif.likely = true
    let mutable slice = ir::new_slice_expr(base::pos, ir::OSLICE, s, nil, new_len, nil)
    slice.mini_expr.set_bounded(true)
    nif.body = [ir::new_assign_stmt(base::pos, s, slice)]
    nif.else = [ir::new_assign_stmt(base::pos, s, walk_growslice(s, nif.mini_stmt.ptr_init(), ir::new_unary_expr(base::pos, ir::OSPTR, s), new_len, ir::new_unary_expr(base::pos, ir::OCAP, s), num))]
    l = l.appending(nif)
    ls = n.args[1..]
    for (i, n) in ls {
        let mutable ix = ir::new_index_expr(base::pos, s, ir::new_binary_expr(base::pos, ir::OSUB, new_len, ir::new_int(base::pos, (argc - i) as int64)))
        ix.mini_expr.set_bounded(true)
        l = l.appending(ir::new_assign_stmt(base::pos, ix, n))
    }
    typecheck::stmts(l)
    walk_stmt_list(l)
    init.append(l...)
    return s
}

// growslice(ptr *T, newLen, oldCap, num int, <type>) (ret []T)
function walk_growslice(mutable slice: &ir::Name, init: &ir::Nodes, old_ptr: ir::Node, new_len: ir::Node, old_cap: ir::Node, num: ir::Node) -> &ir::CallExpr {
    let elemtype = slice.mini_expr.type().elem()
    let fn = typecheck::lookup_runtime("growslice", elemtype, elemtype)
    let elemtypeptr = reflectdata::type_ptr_at(base::pos, elemtype)
    return mkcall1(fn, slice.mini_expr.type(), init, old_ptr, new_len, old_cap, num, elemtypeptr)
}

// walk_clear walks an OCLEAR node.
function walk_clear(mutable n: &ir::UnaryExpr, init: &ir::Nodes) -> ir::Node {
    let x = walk_expr(n.x, init)
    let mutable typ = n.x.type()
    when {
        typ.is_slice() => {
            {
                let n = array_clear(x.pos(), x, nil)
                if n != nil {
                    return n
                }
            }
            return ir::new_block_stmt(n.mini_expr.mini_node.pos(), nil)
        }
        typ.is_map() => {
            return map_clear(x, reflectdata::type_ptr_at(x.pos(), typ))
        }
    }
    panic("unreachable")
}

// walk_close walks an OCLOSE node.
function walk_close(n: &ir::UnaryExpr, init: &ir::Nodes) -> ir::Node {
    return mkcall1(chanfn("closechan", 1, n.x.type()), nil, init, n.x)
}

// Lower copy(a, b) to a memmove call or a runtime call.
// init {
// n := a.length()
// if n > b.length() { n = b.length() }
// if a.ptr != b.ptr { memmove(a.ptr, b.ptr, n*sizeof(elem(a))) }
// }
// n;
// Also works if b is a string.
function walk_copy(mutable n: &ir::BinaryExpr, mutable init: &ir::Nodes, runtimecall: boolean) -> ir::Node {
    if n.x.type().elem().has_pointers() {
        ir::cur_func.set_wb_pos(n.mini_expr.mini_node.pos())
        let fn = writebarrierfn("typedslicecopy", n.x.type().elem(), n.y.type().elem())
        n.x = cheap_expr(n.x, init)
        let (ptr_l, len_l) = backing_array_ptr_len(n.x)
        n.y = cheap_expr(n.y, init)
        let (ptr_r, len_r) = backing_array_ptr_len(n.y)
        return mkcall1(fn, n.mini_expr.type(), init, reflectdata::copy_elem_r_type(base::pos, n), ptr_l, len_l, ptr_r, len_r)
    }
    if runtimecall {
        n.x = cheap_expr(n.x, init)
        let (ptr_l, len_l) = backing_array_ptr_len(n.x)
        n.y = cheap_expr(n.y, init)
        let (ptr_r, len_r) = backing_array_ptr_len(n.y)
        let fn = typecheck::lookup_runtime("slicecopy", ptr_l.type().elem(), ptr_r.type().elem())
        return mkcall1(fn, n.mini_expr.type(), init, ptr_l, len_l, ptr_r, len_r, ir::new_int(base::pos, n.x.type().elem().size()))
    }
    n.x = walk_expr(n.x, init)
    n.y = walk_expr(n.y, init)
    let mutable nl = typecheck::temp_at(base::pos, ir::cur_func, n.x.type())
    let nr = typecheck::temp_at(base::pos, ir::cur_func, n.y.type())
    let mutable l: [ir::Node] = nil
    l = l.appending(ir::new_assign_stmt(base::pos, nl, n.x))
    l = l.appending(ir::new_assign_stmt(base::pos, nr, n.y))
    let nfrm = ir::new_unary_expr(base::pos, ir::OSPTR, nr)
    let nto = ir::new_unary_expr(base::pos, ir::OSPTR, nl)
    let nlen = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TINT])
    l = l.appending(ir::new_assign_stmt(base::pos, nlen, ir::new_unary_expr(base::pos, ir::OLEN, nl)))
    let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
    nif.cond = ir::new_binary_expr(base::pos, ir::OGT, nlen, ir::new_unary_expr(base::pos, ir::OLEN, nr))
    nif.body.append(ir::new_assign_stmt(base::pos, nlen, ir::new_unary_expr(base::pos, ir::OLEN, nr)))
    l = l.appending(nif)
    let mutable ne = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::ONE, nto, nfrm), nil, nil)
    ne.likely = true
    l = l.appending(ne)
    let fn = typecheck::lookup_runtime("memmove", nl.mini_expr.type().elem(), nl.mini_expr.type().elem())
    let mutable nwid = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TUINTPTR]) as ir::Node
    let setwid = ir::new_assign_stmt(base::pos, nwid, typecheck::conv(nlen, types::types[types::TUINTPTR]))
    ne.body.append(setwid)
    nwid = ir::new_binary_expr(base::pos, ir::OMUL, nwid, ir::new_int(base::pos, nl.mini_expr.type().elem().size()))
    let call = mkcall1(fn, nil, init, nto, nfrm, nwid)
    ne.body.append(call)
    typecheck::stmts(l)
    walk_stmt_list(l)
    init.append(l...)
    return nlen
}

// walk_delete walks an ODELETE node.
function walk_delete(mutable init: &ir::Nodes, n: &ir::CallExpr) -> ir::Node {
    init.append(ir::take_init(n)...)
    let mutable map_ = n.args[0]
    let mutable key = n.args[1]
    map_ = walk_expr(map_, init)
    key = walk_expr(key, init)
    let t = map_.type()
    let fast = mapfast(t)
    key = map_key_arg(fast, n, key, false)
    return mkcall1(mapfndel(mapdelete[fast], t), nil, init, reflectdata::delete_map_r_type(base::pos, n), map_, key)
}

// walk_len_cap walks an OLEN or OCAP node.
function walk_len_cap(mutable n: &ir::UnaryExpr, mutable init: &ir::Nodes) -> ir::Node {
    if is_rune_count(n) {
        return mkcall("countrunes", n.mini_expr.type(), init, typecheck::conv((assert_as<&ir::ConvExpr>(n.x)).x, types::types[types::TSTRING]))
    }
    if is_byte_count(n) {
        let mutable conv = assert_as<&ir::ConvExpr>(n.x)
        walk_stmt_list(conv.mini_expr.init())
        init.append(ir::take_init(conv)...)
        let (_, len) = backing_array_ptr_len(cheap_expr(conv.x, init))
        return len
    }
    if is_chan_len_cap(n) {
        let mutable name = "chanlen"
        if n.mini_expr.mini_node.op() == ir::OCAP {
            name = "chancap"
        }
        let fn = typecheck::lookup_runtime(name, n.x.type())
        return mkcall1(fn, n.mini_expr.type(), init, n.x)
    }
    n.x = walk_expr(n.x, init)
    let mutable t = n.x.type()
    if t.is_ptr() {
        t = t.elem()
    }
    if t.is_array() {
        append_walk_stmt(init, ir::new_assign_stmt(base::pos, ir::blank_node, n.x))
        let con = ir::new_const_expr(constant::make_int64(t.num_elem()), n)
        con.set_typecheck(1)
        return con
    }
    return n
}

// walk_make_chan walks an OMAKECHAN node.
function walk_make_chan(mutable n: &ir::MakeExpr, init: &ir::Nodes) -> ir::Node {
    let size = n.len
    let mutable fnname = "makechan64"
    let mutable argtype = types::types[types::TINT64]
    if size.type().is_kind(types::TIDEAL) or size.type().size() <= types::types[types::TUINT].size() {
        fnname = "makechan"
        argtype = types::types[types::TINT]
    }
    return mkcall1(chanfn(fnname, 1, n.mini_expr.type()), n.mini_expr.type(), init, reflectdata::make_chan_r_type(base::pos, n), typecheck::conv(size, argtype))
}

// walk_make_map walks an OMAKEMAP node.
function walk_make_map(mutable n: &ir::MakeExpr, init: &ir::Nodes) -> ir::Node {
    let mutable t = n.mini_expr.type()
    let mutable map_type = reflectdata::map_type()
    let hint = n.len
    let mutable m: ir::Node = nil
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        m = stack_temp_addr(init, map_type)
        if not ir::is_const(hint, constant::INT) or constant::compare(hint.val(), token::LEQ, constant::make_int64(abi::MAP_GROUP_SLOTS)) {
            let mutable nif = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OLE, hint, ir::new_int(base::pos, abi::MAP_GROUP_SLOTS)), nil, nil)
            nif.likely = true
            let mutable group_type = reflectdata::map_group_type(t)
            let g = stack_temp_addr(&nif.body, group_type)
            let empty = ir::new_basic_lit(base::pos, types::untyped_int, constant::make_uint64(abi::MAP_CTRL_EMPTY))
            let csym = group_type.field(0).sym
            let ca = ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, g, csym), empty)
            nif.body.append(ca)
            let dsym = map_type.field(2).sym
            let na = ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, m, dsym), typecheck::conv_nop(g, types::types[types::TUNSAFEPTR]))
            nif.body.append(na)
            append_walk_stmt(init, nif)
        }
    }
    if ir::is_const(hint, constant::INT) and constant::compare(hint.val(), token::LEQ, constant::make_int64(abi::MAP_GROUP_SLOTS)) {
        if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
            let rand = mkcall("rand", types::types[types::TUINT64], init)
            let seed_sym = map_type.field(1).sym
            append_walk_stmt(init, ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, m, seed_sym), typecheck::conv(rand, types::types[types::TUINTPTR])))
            return typecheck::conv_nop(m, t)
        }
        let fn = typecheck::lookup_runtime("makemap_small", t.key(), t.elem())
        return mkcall1(fn, n.mini_expr.type(), init)
    }
    if n.mini_expr.mini_node.esc() != ir::ESC_NONE {
        m = typecheck::nod_nil()
    }
    let mutable fnname = "makemap64"
    let mutable argtype = types::types[types::TINT64]
    if hint.type().is_kind(types::TIDEAL) or hint.type().size() <= types::types[types::TUINT].size() {
        fnname = "makemap"
        argtype = types::types[types::TINT]
    }
    let fn = typecheck::lookup_runtime(fnname, map_type, t.key(), t.elem())
    return mkcall1(fn, n.mini_expr.type(), init, reflectdata::make_map_r_type(base::pos, n), typecheck::conv(hint, argtype), m)
}

// walk_make_slice walks an OMAKESLICE node.
function walk_make_slice(mutable n: &ir::MakeExpr, mutable init: &ir::Nodes) -> ir::Node {
    let mutable len = n.len
    let mutable cap = n.cap
    len = safe_expr(len, init)
    if cap != nil {
        cap = safe_expr(cap, init)
    } else {
        cap = len
    }
    let mutable t = n.mini_expr.type()
    if t.elem().not_in_heap() {
        base::errorf("%v can't be allocated in Go; it is incomplete (or unallocatable)", t.elem())
    }
    let mutable try_stack = false
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        {
            let why = escape::heap_alloc_reason(n)
            if why != "" {
                base::fatalf("%v has EscNone, but %v", n, why)
            }
        }
        if ir::is_small_int_const(cap) {
            let cap = typecheck::index_const(cap)
            let mutable nif = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OGT, typecheck::conv(len, types::types[types::TUINT64]), ir::new_int(base::pos, cap)), nil, nil)
            let mutable niflen = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OLT, len, ir::new_int(base::pos, 0)), nil, nil)
            niflen.body = [mkcall("panicmakeslicelen", nil, init)]
            nif.body.append(niflen, mkcall("panicmakeslicecap", nil, init))
            append_walk_stmt(init, nif)
            let t = types::new_array(t.elem(), cap)
            let arr = typecheck::temp_at(base::pos, ir::cur_func, t)
            append_walk_stmt(init, ir::new_assign_stmt(base::pos, arr, nil))
            let s = ir::new_slice_expr(base::pos, ir::OSLICE, arr, nil, len, nil)
            return walk_expr(typecheck::expr(typecheck::conv(s, n.mini_expr.type())), init)
        }
        try_stack = base::flag.n == 0 and base::variable_make_hash.match_pos(n.mini_expr.mini_node.pos(), nil)
    }
    let slice = typecheck::temp_at(base::pos, ir::cur_func, n.mini_expr.type())
    if try_stack {
        let max_stack_size = base::debug.variable_make_threshold as int64
        let k = max_stack_size / t.elem().size()
        if k > 0 {
            let mutable nif = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OLE, typecheck::conv(cap, types::types[types::TUINT64]), ir::new_int(base::pos, k)), nil, nil)
            let mutable len_cap = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OGT, typecheck::conv(len, types::types[types::TUINT64]), typecheck::conv(cap, types::types[types::TUINT64])), nil, nil)
            let mutable len_zero = ir::new_if_stmt(base::pos, ir::new_binary_expr(base::pos, ir::OLT, len, ir::new_int(base::pos, 0)), nil, nil)
            len_zero.body.append(mkcall("panicmakeslicelen", nil, &len_zero.body))
            len_cap.body.append(len_zero)
            len_cap.body.append(mkcall("panicmakeslicecap", nil, &len_cap.body))
            nif.body.append(len_cap)
            let mutable t = types::new_array(t.elem(), k)
            let field = typecheck::lookup("arr")
            t = types::new_struct([&types::Field { types::blank_sym, types::new_array(types::types[types::TUINTPTR], 0) }, &types::Field { field, t }])
            t.set_noalg(true)
            let store = typecheck::temp_at(base::pos, ir::cur_func, t)
            nif.body.append(ir::new_assign_stmt(base::pos, store, nil))
            let arr = ir::new_selector_expr(base::pos, ir::ODOT, store, field)
            let s = ir::new_slice_expr(base::pos, ir::OSLICE, arr, nil, len, cap)
            nif.body.append(ir::new_assign_stmt(base::pos, slice, s))
            append_walk_stmt(init, typecheck::stmt(nif))
            init = &nif.else
        }
    }
    let mutable fnname = "makeslice64"
    let mutable argtype = types::types[types::TINT64]
    if (len.type().is_kind(types::TIDEAL) or len.type().size() <= types::types[types::TUINT].size()) and (cap.type().is_kind(types::TIDEAL) or cap.type().size() <= types::types[types::TUINT].size()) {
        fnname = "makeslice"
        argtype = types::types[types::TINT]
    }
    let fn = typecheck::lookup_runtime(fnname)
    let mutable ptr = mkcall1(fn, types::types[types::TUNSAFEPTR], init, reflectdata::make_slice_elem_r_type(base::pos, n), typecheck::conv(len, argtype), typecheck::conv(cap, argtype))
    ptr.mini_expr.mark_non_nil()
    len = typecheck::conv(len, types::types[types::TINT])
    cap = typecheck::conv(cap, types::types[types::TINT])
    let s = ir::new_slice_header_expr(base::pos, t, ptr, len, cap)
    append_walk_stmt(init, ir::new_assign_stmt(base::pos, slice, s))
    return slice
}

// walk_make_slice_copy walks an OMAKESLICECOPY node.
function walk_make_slice_copy(mutable n: &ir::MakeExpr, mutable init: &ir::Nodes) -> ir::Node {
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        base::fatalf("OMAKESLICECOPY with EscNone: %v", n)
    }
    let mutable t = n.mini_expr.type()
    if t.elem().not_in_heap() {
        base::errorf("%v can't be allocated in Go; it is incomplete (or unallocatable)", t.elem())
    }
    let length = typecheck::conv(n.len, types::types[types::TINT])
    let copylen = ir::new_unary_expr(base::pos, ir::OLEN, n.cap)
    let copyptr = ir::new_unary_expr(base::pos, ir::OSPTR, n.cap)
    if not t.elem().has_pointers() and n.mini_expr.bounded() {
        let size = ir::new_binary_expr(base::pos, ir::OMUL, typecheck::conv(length, types::types[types::TUINTPTR]), typecheck::conv(ir::new_int(base::pos, t.elem().size()), types::types[types::TUINTPTR]))
        let mutable fn = typecheck::lookup_runtime("mallocgc")
        let mutable ptr = mkcall1(fn, types::types[types::TUNSAFEPTR], init, size, typecheck::nod_nil(), ir::new_bool(base::pos, false))
        ptr.mini_expr.mark_non_nil()
        let sh = ir::new_slice_header_expr(base::pos, t, ptr, length, length)
        let s = typecheck::temp_at(base::pos, ir::cur_func, t)
        let mutable r = typecheck::stmt(ir::new_assign_stmt(base::pos, s, sh))
        r = walk_expr(r, init)
        init.append(r)
        fn = typecheck::lookup_runtime("memmove", t.elem(), t.elem())
        let ncopy = mkcall1(fn, nil, init, ir::new_unary_expr(base::pos, ir::OSPTR, s), copyptr, size)
        init.append(walk_expr(typecheck::stmt(ncopy), init))
        return s
    }
    let fn = typecheck::lookup_runtime("makeslicecopy")
    let mutable ptr = mkcall1(fn, types::types[types::TUNSAFEPTR], init, reflectdata::make_slice_elem_r_type(base::pos, n), length, copylen, typecheck::conv(copyptr, types::types[types::TUNSAFEPTR]))
    ptr.mini_expr.mark_non_nil()
    let sh = ir::new_slice_header_expr(base::pos, t, ptr, length, length)
    return walk_expr(typecheck::expr(sh), init)
}

// walk_new walks an ONEW node.
function walk_new(mutable n: &ir::UnaryExpr, init: &ir::Nodes) -> ir::Node {
    let mutable t = n.mini_expr.type().elem()
    if t.not_in_heap() {
        base::errorf("%v can't be allocated in Go; it is incomplete (or unallocatable)", n.mini_expr.type().elem())
    }
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        if t.size() > ir::max_implicit_stack_var_size {
            base::fatalf("large ONEW with EscNone: %v", n)
        }
        return stack_temp_addr(init, t)
    }
    types::calc_size(t)
    n.mini_expr.mark_non_nil()
    return n
}

function walk_min_max(n: &ir::CallExpr, mutable init: &ir::Nodes) -> ir::Node {
    init.append(ir::take_init(n)...)
    walk_expr_list(n.args, init)
    return n
}

// generate code for print.
function walk_print(mutable nn: &ir::CallExpr, init: &ir::Nodes) -> ir::Node {
    walk_expr_list_cheap(nn.args, init)
    if nn.mini_expr.mini_node.op() == ir::OPRINTLN {
        let s = nn.args
        let mutable t = ([ir::Node])::with_capacity(s.length() * 2)
        for (i, n) in s {
            if i != 0 {
                t = t.appending(ir::new_string(base::pos, " "))
            }
            t = t.appending(n)
        }
        t = t.appending(ir::new_string(base::pos, "\n"))
        nn.args = t
    }
    let s = nn.args
    let mutable t = ([ir::Node])::with_capacity(s.length())
    {
        let mutable i = 0
        while i < s.length() {
            let mutable strs: [string] = nil
            while i < s.length() and ir::is_const(s[i], constant::STRING) {
                strs = strs.appending(ir::string_val(s[i]))
                i += 1
            }
            if strs.length() > 0 {
                t = t.appending(ir::new_string(base::pos, strings::join(strs, "")))
            }
            if i < s.length() {
                t = t.appending(s[i])
                i += 1
            }
        }
    }
    nn.args = t
    let mutable calls: [ir::Node] = [mkcall("printlock", nil, init)]
    for (i, n) in nn.args {
        if n.op() == ir::OLITERAL {
            if n.type() == types::untyped_rune {
                n = typecheck::default_lit(n, types::rune_type)
            }
            when n.val().kind() is {
                constant::INT => {
                    n = typecheck::default_lit(n, types::types[types::TINT64])
                }
                constant::FLOAT => {
                    n = typecheck::default_lit(n, types::types[types::TFLOAT64])
                }
            }
        }
        if n.op() != ir::OLITERAL and n.type() != nil and n.type().kind() == types::TIDEAL {
            n = typecheck::default_lit(n, types::types[types::TINT64])
        }
        n = typecheck::default_lit(n, nil)
        nn.args[i] = n
        if n.type() == nil or n.type().kind() == types::TFORW {
            continue
        }
        let mutable on: &ir::Name = nil
        when n.type().kind() is {
            types::TINTER => {
                if n.type().is_empty_interface() {
                    on = typecheck::lookup_runtime("printeface", n.type())
                } else {
                    on = typecheck::lookup_runtime("printiface", n.type())
                }
            }
            types::TPTR => {
                if n.type().elem().not_in_heap() {
                    on = typecheck::lookup_runtime("printuintptr")
                    n = ir::new_conv_expr(base::pos, ir::OCONV, nil, n)
                    n.set_type(types::types[types::TUNSAFEPTR])
                    n = ir::new_conv_expr(base::pos, ir::OCONV, nil, n)
                    n.set_type(types::types[types::TUINTPTR])
                    break
                }
                {
                    on = typecheck::lookup_runtime("printpointer", n.type())
                }
            }
            types::TCHAN | types::TMAP | types::TFUNC | types::TUNSAFEPTR => {
                on = typecheck::lookup_runtime("printpointer", n.type())
            }
            types::TSLICE => {
                on = typecheck::lookup_runtime("printslice", n.type())
            }
            types::TUINT | types::TUINT8 | types::TUINT16 | types::TUINT32 | types::TUINT64 | types::TUINTPTR => {
                if types::runtime_sym_name(n.type().sym()) == "hex" {
                    on = typecheck::lookup_runtime("printhex")
                } else {
                    on = typecheck::lookup_runtime("printuint")
                }
            }
            types::TINT | types::TINT8 | types::TINT16 | types::TINT32 | types::TINT64 => {
                on = typecheck::lookup_runtime("printint")
            }
            types::TFLOAT32 => {
                on = typecheck::lookup_runtime("printfloat32")
            }
            types::TFLOAT64 => {
                on = typecheck::lookup_runtime("printfloat64")
            }
            types::TCOMPLEX64 => {
                on = typecheck::lookup_runtime("printcomplex64")
            }
            types::TCOMPLEX128 => {
                on = typecheck::lookup_runtime("printcomplex128")
            }
            types::TBOOL => {
                on = typecheck::lookup_runtime("printbool")
            }
            types::TSTRING => {
                let mutable cs = ""
                if ir::is_const(n, constant::STRING) {
                    cs = ir::string_val(n)
                }
                if types::runtime_sym_name(n.type().sym()) == "quoted" {
                    on = typecheck::lookup_runtime("printquoted")
                } else {
                    when cs is {
                        " " => {
                            on = typecheck::lookup_runtime("printsp")
                        }
                        "\n" => {
                            on = typecheck::lookup_runtime("printnl")
                        }
                        _ => {
                            on = typecheck::lookup_runtime("printstring")
                        }
                    }
                }
            }
            _ => {
                badtype(nn.mini_expr.mini_node.op(), n.type(), nil)
                continue
            }
        }
        let mutable r = ir::new_call_expr(base::pos, ir::OCALL, on, nil)
        {
            let params = on.mini_expr.type().params()
            if params.length() > 0 {
                let t = params[0].type
                n = typecheck::conv(n, t)
                r.args.append(n)
            }
        }
        calls = calls.appending(r)
    }
    calls = calls.appending(mkcall("printunlock", nil, init))
    typecheck::stmts(calls)
    walk_expr_list(calls, init)
    let mutable r = ir::new_block_stmt(base::pos, nil)
    r.list = calls
    return walk_stmt(typecheck::stmt(r))
}

// walk_recover walks an ORECOVER node.
function walk_recover(mutable nn: &ir::CallExpr, init: &ir::Nodes) -> ir::Node {
    return mkcall("gorecover", nn.mini_expr.type(), init)
}

// walk_unsafe_data walks an OUNSAFESLICEDATA or OUNSAFESTRINGDATA expression.
function walk_unsafe_data(mutable n: &ir::UnaryExpr, init: &ir::Nodes) -> ir::Node {
    let slice = walk_expr(n.x, init)
    let res = typecheck::expr(ir::new_unary_expr(n.mini_expr.mini_node.pos(), ir::OSPTR, slice))
    res.set_type(n.mini_expr.type())
    return walk_expr(res, init)
}

function walk_unsafe_slice(mutable n: &ir::BinaryExpr, mutable init: &ir::Nodes) -> ir::Node {
    let ptr = safe_expr(n.x, init)
    let len = safe_expr(n.y, init)
    let mutable slice_type = n.mini_expr.type()
    let mutable len_type = types::types[types::TINT64]
    let unsafe_ptr = typecheck::conv(ptr, types::types[types::TUNSAFEPTR])
    if ir::should_check_ptr(ir::cur_func, 1) {
        let fnname = "unsafeslicecheckptr"
        let fn = typecheck::lookup_runtime(fnname)
        init.append(mkcall1(fn, nil, init, reflectdata::unsafe_slice_elem_r_type(base::pos, n), unsafe_ptr, typecheck::conv(len, len_type)))
    } else {
        if len.type().is_kind(types::TIDEAL) or len.type().size() <= types::types[types::TUINT].size() {
            len_type = types::types[types::TINT]
        } else {
            let len64 = typecheck::conv(len, len_type)
            let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
            nif.cond = ir::new_binary_expr(base::pos, ir::ONE, typecheck::conv(typecheck::conv(len64, types::types[types::TINT]), len_type), len64)
            nif.body.append(mkcall("panicunsafeslicelen", nil, &nif.body))
            append_walk_stmt(init, nif)
        }
        let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
        nif.cond = ir::new_binary_expr(base::pos, ir::OLT, typecheck::conv(len, len_type), ir::new_int(base::pos, 0))
        nif.body.append(mkcall("panicunsafeslicelen", nil, &nif.body))
        append_walk_stmt(init, nif)
        if slice_type.elem().size() == 0 {
            let mutable nif_ptr = ir::new_if_stmt(base::pos, nil, nil, nil)
            let is_nil = ir::new_binary_expr(base::pos, ir::OEQ, unsafe_ptr, typecheck::nod_nil())
            let gt_zero = ir::new_binary_expr(base::pos, ir::OGT, typecheck::conv(len, len_type), ir::new_int(base::pos, 0))
            nif_ptr.cond = ir::new_logical_expr(base::pos, ir::OANDAND, is_nil, gt_zero)
            nif_ptr.body.append(mkcall("panicunsafeslicenilptr", nil, &nif_ptr.body))
            append_walk_stmt(init, nif_ptr)
            let h = ir::new_slice_header_expr(n.mini_expr.mini_node.pos(), slice_type, typecheck::conv(ptr, types::types[types::TUNSAFEPTR]), typecheck::conv(len, types::types[types::TINT]), typecheck::conv(len, types::types[types::TINT]))
            return walk_expr(typecheck::expr(h), init)
        }
        let mem = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TUINTPTR])
        let overflow = typecheck::temp_at(base::pos, ir::cur_func, types::types[types::TBOOL])
        let decl = types::new_signature(nil, [types::new_field(base::pos, nil, types::types[types::TUINTPTR]), types::new_field(base::pos, nil, types::types[types::TUINTPTR])], [types::new_field(base::pos, nil, types::types[types::TUINTPTR]), types::new_field(base::pos, nil, types::types[types::TBOOL])])
        let mutable fn = ir::new_func(n.mini_expr.mini_node.pos(), n.mini_expr.mini_node.pos(), math_mul_uintptr, decl)
        let call = mkcall1(fn.nname, fn.type().results_tuple(), init, ir::new_int(base::pos, slice_type.elem().size()), typecheck::conv(typecheck::conv(len, len_type), types::types[types::TUINTPTR]))
        append_walk_stmt(init, ir::new_assign_list_stmt(base::pos, ir::OAS2, [mem, overflow], [call]))
        nif = ir::new_if_stmt(base::pos, nil, nil, nil)
        let mem_cond = ir::new_binary_expr(base::pos, ir::OGT, mem, ir::new_unary_expr(base::pos, ir::ONEG, typecheck::conv(unsafe_ptr, types::types[types::TUINTPTR])))
        nif.cond = ir::new_logical_expr(base::pos, ir::OOROR, overflow, mem_cond)
        let mutable nif_ptr = ir::new_if_stmt(base::pos, nil, nil, nil)
        nif_ptr.cond = ir::new_binary_expr(base::pos, ir::OEQ, unsafe_ptr, typecheck::nod_nil())
        nif_ptr.body.append(mkcall("panicunsafeslicenilptr", nil, &nif_ptr.body))
        nif.body.append(nif_ptr, mkcall("panicunsafeslicelen", nil, &nif.body))
        append_walk_stmt(init, nif)
    }
    let h = ir::new_slice_header_expr(n.mini_expr.mini_node.pos(), slice_type, typecheck::conv(ptr, types::types[types::TUNSAFEPTR]), typecheck::conv(len, types::types[types::TINT]), typecheck::conv(len, types::types[types::TINT]))
    return walk_expr(typecheck::expr(h), init)
}

let math_mul_uintptr = &types::Sym { pkg: types::new_pkg("internal/runtime/math", "math"), name: "MulUintptr" }

function walk_unsafe_string(mutable n: &ir::BinaryExpr, mutable init: &ir::Nodes) -> ir::Node {
    let ptr = safe_expr(n.x, init)
    let len = safe_expr(n.y, init)
    let mutable len_type = types::types[types::TINT64]
    let unsafe_ptr = typecheck::conv(ptr, types::types[types::TUNSAFEPTR])
    if ir::should_check_ptr(ir::cur_func, 1) {
        let fnname = "unsafestringcheckptr"
        let fn = typecheck::lookup_runtime(fnname)
        init.append(mkcall1(fn, nil, init, unsafe_ptr, typecheck::conv(len, len_type)))
    } else {
        if len.type().is_kind(types::TIDEAL) or len.type().size() <= types::types[types::TUINT].size() {
            len_type = types::types[types::TINT]
        } else {
            let len64 = typecheck::conv(len, len_type)
            let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
            nif.cond = ir::new_binary_expr(base::pos, ir::ONE, typecheck::conv(typecheck::conv(len64, types::types[types::TINT]), len_type), len64)
            nif.body.append(mkcall("panicunsafestringlen", nil, &nif.body))
            append_walk_stmt(init, nif)
        }
        let mutable nif = ir::new_if_stmt(base::pos, nil, nil, nil)
        nif.cond = ir::new_binary_expr(base::pos, ir::OLT, typecheck::conv(len, len_type), ir::new_int(base::pos, 0))
        nif.body.append(mkcall("panicunsafestringlen", nil, &nif.body))
        append_walk_stmt(init, nif)
        let mutable nif_len = ir::new_if_stmt(base::pos, nil, nil, nil)
        nif_len.cond = ir::new_binary_expr(base::pos, ir::OGT, typecheck::conv(len, types::types[types::TUINTPTR]), ir::new_unary_expr(base::pos, ir::ONEG, typecheck::conv(unsafe_ptr, types::types[types::TUINTPTR])))
        let mutable nif_ptr = ir::new_if_stmt(base::pos, nil, nil, nil)
        nif_ptr.cond = ir::new_binary_expr(base::pos, ir::OEQ, unsafe_ptr, typecheck::nod_nil())
        nif_ptr.body.append(mkcall("panicunsafestringnilptr", nil, &nif_ptr.body))
        nif_len.body.append(nif_ptr, mkcall("panicunsafestringlen", nil, &nif_len.body))
        append_walk_stmt(init, nif_len)
    }
    let h = ir::new_string_header_expr(n.mini_expr.mini_node.pos(), typecheck::conv(ptr, types::types[types::TUNSAFEPTR]), typecheck::conv(len, types::types[types::TINT]))
    return walk_expr(typecheck::expr(h), init)
}

function badtype(op: ir::Op, mutable tl: &types::Type, mutable tr: &types::Type) {
    let mutable s: string = ""
    if tl != nil {
        s += fmt::sprintf("\n\t%v", tl)
    }
    if tr != nil {
        s += fmt::sprintf("\n\t%v", tr)
    }
    if tl != nil and tr != nil and tl.is_ptr() and tr.is_ptr() {
        if tl.elem().is_struct() and tr.elem().is_interface() {
            s += "\n\t(*struct vs *interface)"
        } else if tl.elem().is_interface() and tr.elem().is_struct() {
            s += "\n\t(*interface vs *struct)"
        }
    }
    base::errorf("illegal types for operand: %v%s", op, s)
}

function writebarrierfn(name: string, l: &types::Type, r: &types::Type) -> ir::Node {
    return typecheck::lookup_runtime(name, l, r)
}

// is_rune_count reports whether n is of the form len([]character(string)).
// These are optimized into a call to runtime.countrunes.
function is_rune_count(n: ir::Node) -> boolean {
    return base::flag.n == 0 and not base::flag.cfg.instrumenting and n.op() == ir::OLEN and (assert_as<&ir::UnaryExpr>(n)).x.op() == ir::OSTR2_RUNES
}

// is_byte_count reports whether n is of the form len(string([byte])).
function is_byte_count(n: ir::Node) -> boolean {
    return base::flag.n == 0 and not base::flag.cfg.instrumenting and n.op() == ir::OLEN and ((assert_as<&ir::UnaryExpr>(n)).x.op() == ir::OBYTES2_STR or (assert_as<&ir::UnaryExpr>(n)).x.op() == ir::OBYTES2_STRTMP)
}

// is_chan_len_cap reports whether n is of the form c.length() or c.capacity() for a channel c.
// Note that this does not check for -n or instrumenting because this
// is a correctness rewrite, not an optimization.
function is_chan_len_cap(n: ir::Node) -> boolean {
    return (n.op() == ir::OLEN or n.op() == ir::OCAP) and (assert_as<&ir::UnaryExpr>(n)).x.type().is_chan()
}

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/walk/convert.go
module walk

import encoding.binary
import go.constant
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.reflectdata
import cmd.compile.internal.ssagen
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.sys

// walk_conv walks an OCONV or OCONVNOP (but not OCONVIFACE) node.
function walk_conv(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    if n.mini_expr.mini_node.op() == ir::OCONVNOP and n.mini_expr.type() == n.x.type() {
        return n.x
    }
    if n.mini_expr.mini_node.op() == ir::OCONVNOP and ir::should_check_ptr(ir::cur_func, 1) {
        if n.mini_expr.type().is_unsafe_ptr() and n.x.type().is_uintptr() {
            return walk_check_ptr_arithmetic(n, init)
        }
    }
    let (param, result) = rtconvfn(n.x.type(), n.mini_expr.type())
    if param == types::TXXX {
        return n
    }
    let fn = types::basic_type_names[param] + "to" + types::basic_type_names[result]
    return typecheck::conv(mkcall(fn, types::types[result], init, typecheck::conv(n.x, types::types[param])), n.mini_expr.type())
}

// walk_conv_interface walks an OCONVIFACE node.
function walk_conv_interface(mutable n: &ir::ConvExpr, mutable init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    let mutable from_type = n.x.type()
    let mutable to_type = n.mini_expr.type()
    if not from_type.is_interface() and not ir::is_blank(ir::cur_func.nname) {
        if from_type.has_shape() {
        } else {
            reflectdata::mark_type_used_in_interface(from_type, ir::cur_func.l_sym)
        }
    }
    if not from_type.is_interface() {
        let type_word = reflectdata::conv_iface_type_word(base::pos, n)
        let mutable l = ir::new_binary_expr(base::pos, ir::OMAKEFACE, type_word, data_word(n, init))
        l.mini_expr.set_type(to_type)
        l.mini_expr.mini_node.set_typecheck(n.mini_expr.mini_node.typecheck())
        return l
    }
    if from_type.is_empty_interface() {
        base::fatalf("OCONVIFACE can't operate on an empty interface")
    }
    let c = typecheck::temp_at(base::pos, ir::cur_func, from_type)
    init.append(ir::new_assign_stmt(base::pos, c, n.x))
    if to_type.is_empty_interface() {
        let mutable itab = ir::new_unary_expr(base::pos, ir::OITAB, c)
        itab.mini_expr.set_type(types::types[types::TUINTPTR].ptr_to())
        itab.mini_expr.mini_node.set_typecheck(1)
        let mutable data = ir::new_unary_expr(n.mini_expr.mini_node.pos(), ir::OIDATA, c)
        data.mini_expr.set_type(types::types[types::TUINT8].ptr_to())
        data.mini_expr.mini_node.set_typecheck(1)
        let mutable type_word = typecheck::temp_at(base::pos, ir::cur_func, types::new_ptr(types::types[types::TUINT8]))
        init.append(ir::new_assign_stmt(base::pos, type_word, typecheck::conv(typecheck::conv(itab, types::types[types::TUNSAFEPTR]), type_word.mini_expr.type())))
        let mutable nif = ir::new_if_stmt(base::pos, typecheck::expr(ir::new_binary_expr(base::pos, ir::ONE, type_word, typecheck::nod_nil())), nil, nil)
        nif.body = [ir::new_assign_stmt(base::pos, type_word, itab_type(type_word))]
        init.append(nif)
        let mutable e = ir::new_binary_expr(base::pos, ir::OMAKEFACE, type_word, data)
        e.mini_expr.set_type(to_type)
        e.mini_expr.mini_node.set_typecheck(1)
        return e
    }
    let mutable rhs: ir::Node = nil
    if n.type_word == nil or (n.type_word.op() == ir::OADDR and (assert_as<&ir::AddrExpr>(n.type_word)).x.op() == ir::OLINKSYMOFFSET) {
        let mutable ta = ir::new_type_assert_expr(base::pos, c, to_type)
        ta.set_op(ir::ODOTTYPE2)
        ta.descriptor = make_type_assert_descriptor(to_type, true)
        rhs = ta
    } else {
        let ta = ir::new_dynamic_type_assert_expr(base::pos, ir::ODYNAMICDOTTYPE2, c, n.type_word)
        rhs = ta
    }
    rhs.set_type(to_type)
    rhs.set_typecheck(1)
    let res = typecheck::temp_at(base::pos, ir::cur_func, to_type)
    let as = ir::new_assign_list_stmt(base::pos, ir::OAS2_DOTTYPE, [res, ir::blank_node], [rhs])
    init.append(as)
    return res
}

// Returns the data word (the second word) used to represent conv.X in
// an interface.
function data_word(mutable conv: &ir::ConvExpr, mutable init: &ir::Nodes) -> ir::Node {
    let pos = conv.mini_expr.mini_node.pos()
    let mutable n = conv.x
    let mutable from_type = n.type()
    if types::is_direct_iface(from_type) {
        return n
    }
    let mutable is_integer = from_type.is_integer()
    let mutable is_bool = from_type.is_boolean()
    {
        let mutable sc = from_type.sole_component()
        if sc != nil {
            is_integer = sc.is_integer()
            is_bool = sc.is_boolean()
        }
    }
    let diagnose = function(msg: string, n: ir::Node) {
        if base::debug.escape_debug > 0 {
            base::warnf_at(n.pos(), "convert: %s: %v", msg, n)
        }
    }
    let mutable value: ir::Node = nil
    when {
        from_type.size() == 0 => {
            diagnose("using global for zero-sized interface value", n)
            cheap_expr(n, init)
            value = ir::new_linksym_expr(base::pos, ir::syms.zerobase, types::types[types::TUINTPTR])
        }
        is_bool or (from_type.size() == 1 and is_integer) => {
            diagnose("using global for single-byte interface value", n)
            n = cheap_expr(n, init)
            n = sole_component(init, n)
            let mutable index = ir::new_binary_expr(base::pos, ir::OLSH, byteindex(n), ir::new_int(base::pos, 3))
            if ssagen::arch.link_arch.arch.byte_order == binary::big_endian {
                index = ir::new_binary_expr(base::pos, ir::OADD, index, ir::new_int(base::pos, 7))
            }
            let staticuint64s = ir::new_linksym_expr(base::pos, ir::syms.staticuint64s, types::new_array(types::types[types::TUINT8], 256 * 8))
            let mutable xe = ir::new_index_expr(base::pos, staticuint64s, index)
            xe.mini_expr.set_bounded(true)
            value = xe
        }
        n.op() == ir::OLINKSYMOFFSET and (assert_as<&ir::LinksymOffsetExpr>(n)).linksym == ir::syms.zero_val and (assert_as<&ir::LinksymOffsetExpr>(n)).offset_ == 0 => {
            diagnose("using global for zero value interface value", conv)
            value = n
        }
        n.op() == ir::ONAME and (assert_as<&ir::Name>(n)).class == ir::PEXTERN and (assert_as<&ir::Name>(n)).readonly() => {
            diagnose("using global for interface value", n)
            value = n
        }
        conv.mini_expr.mini_node.esc() == ir::ESC_NONE and from_type.size() <= 1024 => {
            diagnose("using stack temporary for interface value", n)
            value = typecheck::temp_at(base::pos, ir::cur_func, from_type)
            init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, value, n)))
        }
    }
    if value != nil {
        return typecheck::expr(typecheck::nod_addr(value))
    }
    let (fnname, mutable arg_type, needsaddr) = data_word_func_name(from_type)
    let mutable fn: &ir::Name = nil
    let mutable args: [ir::Node] = nil
    if needsaddr {
        if not ir::is_addressable(n) {
            n = copy_expr(n, from_type, init)
        }
        fn = typecheck::lookup_runtime(fnname, from_type)
        args = [reflectdata::conv_iface_src_r_type(base::pos, conv), typecheck::nod_addr(n)]
    } else {
        fn = typecheck::lookup_runtime(fnname)
        let mutable arg: ir::Node = nil
        when {
            from_type == arg_type => {
                arg = n
            }
            from_type.kind() == arg_type.kind() | from_type.is_ptr_shaped() and arg_type.is_ptr_shaped() => {
                arg = ir::new_conv_expr(pos, ir::OCONVNOP, arg_type, n)
            }
            from_type.is_integer() and arg_type.is_integer() => {
                arg = ir::new_conv_expr(pos, ir::OCONV, arg_type, n)
            }
            _ => {
                arg = copy_expr(n, from_type, init)
                let mutable addr: ir::Node = typecheck::nod_addr(arg)
                addr = ir::new_conv_expr(pos, ir::OCONVNOP, arg_type.ptr_to(), addr)
                arg = ir::new_star_expr(pos, addr)
                arg.set_type(arg_type)
            }
        }
        args = [arg]
    }
    let mutable call = ir::new_call_expr(base::pos, ir::OCALL, fn, nil)
    call.args = args
    return safe_expr(walk_expr(typecheck::expr(call), init), init)
}

// walk_bytes_runes_to_string walks an OBYTES2STR or ORUNES2STR node.
function walk_bytes_runes_to_string(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    let mutable a = typecheck::nod_nil()
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        a = stack_buf_addr(TMPSTRINGBUFSIZE, types::types[types::TUINT8])
    }
    if n.mini_expr.mini_node.op() == ir::ORUNES2_STR {
        return mkcall("slicerunetostring", n.mini_expr.type(), init, a, n.x)
    }
    n.x = cheap_expr(n.x, init)
    let (ptr, len) = backing_array_ptr_len(n.x)
    return mkcall("slicebytetostring", n.mini_expr.type(), init, a, ptr, len)
}

// walk_bytes_to_string_temp walks an OBYTES2STRTMP node.
function walk_bytes_to_string_temp(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    if not base::flag.cfg.instrumenting {
        return n
    }
    n.x = cheap_expr(n.x, init)
    let (ptr, len) = backing_array_ptr_len(n.x)
    return mkcall("slicebytetostringtmp", n.mini_expr.type(), init, ptr, len)
}

// walk_rune_to_string walks an ORUNESTR node.
function walk_rune_to_string(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    let mutable a = typecheck::nod_nil()
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        a = stack_buf_addr(4, types::types[types::TUINT8])
    }
    return mkcall("intstring", n.mini_expr.type(), init, a, typecheck::conv(n.x, types::types[types::TINT64]))
}

// walk_string_to_bytes walks an OSTR2BYTES node.
function walk_string_to_bytes(mutable n: &ir::ConvExpr, mutable init: &ir::Nodes) -> ir::Node {
    let s = n.x
    {
        let (expr, ok) = try_as<&ir::AddStringExpr>(s)
        if ok {
            return walk_add_string(expr, init, n)
        }
    }
    if ir::is_const(s, constant::STRING) {
        let sc = ir::string_val(s)
        let mutable t = types::new_array(types::types[types::TUINT8], sc.length() as int64)
        let mutable a: ir::Node = nil
        if n.mini_expr.mini_node.esc() == ir::ESC_NONE and sc.length() <= ir::max_implicit_stack_var_size as integer {
            a = stack_buf_addr(t.num_elem(), t.elem())
        } else {
            types::calc_size(t)
            a = ir::new_unary_expr(base::pos, ir::ONEW, nil)
            a.set_type(types::new_ptr(t))
            a.set_typecheck(1)
            a.mark_non_nil()
        }
        let p = typecheck::temp_at(base::pos, ir::cur_func, t.ptr_to())
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, p, a)))
        if sc.length() > 0 {
            let mutable sptr = ir::new_unary_expr(base::pos, ir::OSPTR, s)
            sptr.mini_expr.set_bounded(true)
            let as = ir::new_assign_stmt(base::pos, ir::new_star_expr(base::pos, p), ir::new_star_expr(base::pos, typecheck::conv_nop(sptr, t.ptr_to())))
            append_walk_stmt(init, as)
        }
        let mutable slice = ir::new_slice_expr(n.mini_expr.mini_node.pos(), ir::OSLICEARR, p, nil, nil, nil)
        slice.mini_expr.set_type(n.mini_expr.type())
        slice.mini_expr.mini_node.set_typecheck(1)
        return walk_expr(slice, init)
    }
    let mutable a = typecheck::nod_nil()
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        a = stack_buf_addr(TMPSTRINGBUFSIZE, types::types[types::TUINT8])
    }
    return mkcall("stringtoslicebyte", n.mini_expr.type(), init, a, typecheck::conv(s, types::types[types::TSTRING]))
}

// walk_string_to_bytes_temp walks an OSTR2BYTESTMP node.
function walk_string_to_bytes_temp(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    n.x = walk_expr(n.x, init)
    return n
}

// walk_string_to_runes walks an OSTR2RUNES node.
function walk_string_to_runes(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    let mutable a = typecheck::nod_nil()
    if n.mini_expr.mini_node.esc() == ir::ESC_NONE {
        a = stack_buf_addr(TMPSTRINGBUFSIZE, types::types[types::TINT32])
    }
    return mkcall("stringtoslicerune", n.mini_expr.type(), init, a, typecheck::conv(n.x, types::types[types::TSTRING]))
}

// data_word_func_name returns the name of the function used to convert a value of type "from"
// to the data word of an interface.
// argType is the type the argument needs to be coerced to.
// needsaddr reports whether the value should be passed (needaddr==false) or its address (needsaddr==true).
function data_word_func_name(mutable from: &types::Type) -> (string, &types::Type, boolean) {
    if from.is_interface() {
        base::fatalf("can only handle non-interfaces")
    }
    when {
        from.size() == 2 and from.alignment() as uint8 == 2 => {
            return ("convT16", types::types[types::TUINT16], false)
        }
        from.size() == 4 and from.alignment() as uint8 == 4 and not from.has_pointers() => {
            return ("convT32", types::types[types::TUINT32], false)
        }
        from.size() == 8 and from.alignment() as uint8 == types::types[types::TUINT64].alignment() as uint8 and not from.has_pointers() => {
            return ("convT64", types::types[types::TUINT64], false)
        }
    }
    {
        let mutable sc = from.sole_component()
        if sc != nil {
            when {
                sc.is_string() => {
                    return ("convTstring", types::types[types::TSTRING], false)
                }
                sc.is_slice() => {
                    return ("convTslice", types::new_slice(types::types[types::TUINT8]), false)
                }
            }
        }
    }
    if from.has_pointers() {
        return ("convT", types::types[types::TUNSAFEPTR], true)
    }
    return ("convTnoptr", types::types[types::TUNSAFEPTR], true)
}

// rtconvfn returns the parameter and result types that will be used by a
// runtime function to convert from type src to type dst. The runtime function
// name can be derived from the names of the returned types.
// If no such function is necessary, it returns (Txxx, Txxx).
function rtconvfn(mutable src: &types::Type, mutable dst: &types::Type) -> (types::Kind, types::Kind) {
    if ssagen::arch.soft_float {
        return (types::TXXX, types::TXXX)
    }
    when ssagen::arch.link_arch.arch.family is {
        sys::ARM | sys::MIPS => {
            if src.is_float() {
                when dst.kind() is {
                    types::TINT64 | types::TUINT64 => {
                        return (types::TFLOAT64, dst.kind())
                    }
                }
            }
            if dst.is_float() {
                when src.kind() is {
                    types::TINT64 | types::TUINT64 => {
                        return (src.kind(), dst.kind())
                    }
                }
            }
        }
        sys::I386 => {
            if src.is_float() {
                when dst.kind() is {
                    types::TINT64 | types::TUINT64 => {
                        return (types::TFLOAT64, dst.kind())
                    }
                    types::TUINT32 | types::TUINT | types::TUINTPTR => {
                        return (types::TFLOAT64, types::TUINT32)
                    }
                }
            }
            if dst.is_float() {
                when src.kind() is {
                    types::TINT64 | types::TUINT64 => {
                        return (src.kind(), dst.kind())
                    }
                    types::TUINT32 | types::TUINT | types::TUINTPTR => {
                        return (types::TUINT32, types::TFLOAT64)
                    }
                }
            }
        }
    }
    return (types::TXXX, types::TXXX)
}

function sole_component(init: &ir::Nodes, mutable n: ir::Node) -> ir::Node {
    if n.type().sole_component() == nil {
        return n
    }
    loop {
        when {
            n.type().is_struct() => {
                if n.type().field(0).sym.is_blank() {
                    n = typecheck::temp_at(base::pos, ir::cur_func, n.type().field(0).type)
                    append_walk_stmt(init, ir::new_assign_stmt(base::pos, n, nil))
                    continue
                }
                n = typecheck::dot_field(n.pos(), n, 0)
            }
            n.type().is_array() => {
                n = typecheck::expr(ir::new_index_expr(n.pos(), n, ir::new_int(base::pos, 0)))
            }
            _ => {
                return n
            }
        }
    }
}

// byteindex converts n, which is byte-sized, to an int used to index into an array.
// We cannot use conv, because we allow converting bool to int here,
// which is forbidden in user code.
function byteindex(mutable n: ir::Node) -> ir::Node {
    if not types::identical(n.type(), types::types[types::TUINT8]) {
        n = ir::new_conv_expr(base::pos, ir::OCONV, nil, n)
        n.set_type(types::types[types::TUINT8])
        n.set_typecheck(1)
    }
    n = ir::new_conv_expr(base::pos, ir::OCONV, nil, n)
    n.set_type(types::types[types::TINT])
    n.set_typecheck(1)
    return n
}

function walk_check_ptr_arithmetic(mutable n: &ir::ConvExpr, mutable init: &ir::Nodes) -> ir::Node {
    if n.check_ptr() {
        return n
    }
    n.set_check_ptr(true)
    defer n.set_check_ptr(false)
    when n.x.op() is {
        ir::OCALLMETH => {
            base::fatalf_at(n.x.pos(), "OCALLMETH missed by typecheck")
        }
        ir::OCALLFUNC | ir::OCALLINTER => {
            return n
        }
    }
    if n.x.op() == ir::ODOTPTR and ir::is_reflect_header_data_field(n.x) {
        return n
    }
    let mutable originals: [ir::Node] = nil
    let mutable walk: (ir::Node) -> unit = nil
    walk = function(n: ir::Node) {
        when n.op() is {
            ir::OADD => {
                let n = assert_as<&ir::BinaryExpr>(n)
                walk(n.x)
                walk(n.y)
            }
            ir::OSUB | ir::OANDNOT => {
                let n = assert_as<&ir::BinaryExpr>(n)
                walk(n.x)
            }
            ir::OCONVNOP => {
                let mutable n = assert_as<&ir::ConvExpr>(n)
                if n.x.type().is_unsafe_ptr() {
                    n.x = cheap_expr(n.x, init)
                    originals = originals.appending(typecheck::conv_nop(n.x, types::types[types::TUNSAFEPTR]))
                }
            }
        }
    }
    walk(n.x)
    let cheap = cheap_expr(n, init)
    let slice = typecheck::make_dot_args(base::pos, types::new_slice(types::types[types::TUNSAFEPTR]), originals)
    slice.set_esc(ir::ESC_NONE)
    init.append(mkcall("checkptrArithmetic", nil, init, typecheck::conv_nop(cheap, types::types[types::TUNSAFEPTR]), slice))
    return cheap
}

// walk_slice_to_array walks an OSLICE2ARR expression.
function walk_slice_to_array(mutable n: &ir::ConvExpr, init: &ir::Nodes) -> ir::Node {
    let conv = assert_as<&ir::ConvExpr>(typecheck::expr(ir::new_conv_expr(base::pos, ir::OCONV, types::new_ptr(n.mini_expr.type()), n.x)))
    let mutable deref = assert_as<&ir::StarExpr>(typecheck::expr(ir::new_star_expr(base::pos, conv)))
    deref.mini_expr.set_bounded(true)
    return walk_expr(deref, init)
}

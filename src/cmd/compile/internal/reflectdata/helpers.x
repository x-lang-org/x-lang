// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/reflectdata/helpers.go
module reflectdata

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src

function has_r_type(n: ir::Node, rtype: ir::Node, field_name: string) -> boolean {
    if rtype != nil {
        return true
    }
    return false
}

// assert_op asserts that n is an op.
function assert_op(n: ir::Node, op: ir::Op) {
    base::assertf_at(n.op() == op, n.pos(), "want %v, have %v", op, n)
}

// assert_op2 asserts that n is an op1 or op2.
function assert_op2(n: ir::Node, op1: ir::Op, op2: ir::Op) {
    base::assertf_at(n.op() == op1 or n.op() == op2, n.pos(), "want %v or %v, have %v", op1, op2, n)
}

// kind_r_type asserts that typ has the given kind, and returns an
// expression that yields the *runtime._type value representing typ.
function kind_r_type(pos: src::XPos, mutable typ: &types::Type, k: types::Kind) -> ir::Node {
    base::assertf_at(typ.kind() == k, pos, "want %v type, have %v", k, typ)
    return type_ptr_at(pos, typ)
}

// map_r_type asserts that typ is a map type, and returns an expression
// that yields the *runtime._type value representing typ.
function map_r_type(pos: src::XPos, typ: &types::Type) -> ir::Node {
    return kind_r_type(pos, typ, types::TMAP)
}

// chan_r_type asserts that typ is a map type, and returns an expression
// that yields the *runtime._type value representing typ.
function chan_r_type(pos: src::XPos, typ: &types::Type) -> ir::Node {
    return kind_r_type(pos, typ, types::TCHAN)
}

// slice_elem_r_type asserts that typ is a slice type, and returns an
// expression that yields the *runtime._type value representing typ's
// element type.
function slice_elem_r_type(pos: src::XPos, mutable typ: &types::Type) -> ir::Node {
    base::assertf_at(typ.is_slice(), pos, "want slice type, have %v", typ)
    return type_ptr_at(pos, typ.elem())
}

// concrete_r_type asserts that typ is not an interface type, and
// returns an expression that yields the *runtime._type value
// representing typ.
function concrete_r_type(pos: src::XPos, mutable typ: &types::Type) -> ir::Node {
    base::assertf_at(not typ.is_interface(), pos, "want non-interface type, have %v", typ)
    return type_ptr_at(pos, typ)
}

// append_elem_r_type asserts that n is an "append" operation, and
// returns an expression that yields the *runtime._type value
// representing the result slice type's element type.
export function append_elem_r_type(pos: src::XPos, mutable n: &ir::CallExpr) -> ir::Node {
    assert_op(n, ir::OAPPEND)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return slice_elem_r_type(pos, n.mini_expr.type())
}

// compare_r_type asserts that n is a comparison (== or !=) operation
// between expressions of interface and non-interface type, and
// returns an expression that yields the *runtime._type value
// representing the non-interface type.
export function compare_r_type(pos: src::XPos, mutable n: &ir::BinaryExpr) -> ir::Node {
    assert_op2(n, ir::OEQ, ir::ONE)
    base::assertf_at(n.x.type().is_interface() != n.y.type().is_interface(), n.mini_expr.mini_node.pos(), "expect mixed interface and non-interface, have %L and %L", n.x, n.y)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    let mutable typ = n.x.type()
    if typ.is_interface() {
        typ = n.y.type()
    }
    return concrete_r_type(pos, typ)
}

// conv_iface_type_word asserts that n is conversion to interface type,
// and returns an expression that yields the *runtime._type or
// *runtime.itab value necessary for implementing the conversion.
// - *runtime._type for the destination type, for I2I conversions
// - *runtime.itab, for T2I conversions
// - *runtime._type for the source type, for T2E conversions
export function conv_iface_type_word(pos: src::XPos, mutable n: &ir::ConvExpr) -> ir::Node {
    assert_op(n, ir::OCONVIFACE)
    let mutable src = n.x.type()
    let mutable dst = n.mini_expr.type()
    base::assertf_at(dst.is_interface(), n.mini_expr.mini_node.pos(), "want interface type, have %L", n)
    if has_r_type(n, n.type_word, "TypeWord") {
        return n.type_word
    }
    if dst.is_empty_interface() {
        return concrete_r_type(pos, src)
    }
    if not src.is_interface() {
        return i_tab_addr_at(pos, src, dst)
    }
    return type_ptr_at(pos, dst)
}

// conv_iface_src_r_type asserts that n is a conversion from
// non-interface type to interface type, and
// returns an expression that yields the *runtime._type for copying
// the convertee value to the heap.
export function conv_iface_src_r_type(pos: src::XPos, n: &ir::ConvExpr) -> ir::Node {
    assert_op(n, ir::OCONVIFACE)
    if has_r_type(n, n.src_r_type, "SrcRType") {
        return n.src_r_type
    }
    return concrete_r_type(pos, n.x.type())
}

// copy_elem_r_type asserts that n is a "copy" operation, and returns an
// expression that yields the *runtime._type value representing the
// destination slice type's element type.
export function copy_elem_r_type(pos: src::XPos, n: &ir::BinaryExpr) -> ir::Node {
    assert_op(n, ir::OCOPY)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return slice_elem_r_type(pos, n.x.type())
}

// delete_map_r_type asserts that n is a "delete" operation, and returns
// an expression that yields the *runtime._type value representing the
// map type.
export function delete_map_r_type(pos: src::XPos, n: &ir::CallExpr) -> ir::Node {
    assert_op(n, ir::ODELETE)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return map_r_type(pos, n.args[0].type())
}

// index_map_r_type asserts that n is a map index operation, and returns
// an expression that yields the *runtime._type value representing the
// map type.
export function index_map_r_type(pos: src::XPos, n: &ir::IndexExpr) -> ir::Node {
    assert_op(n, ir::OINDEXMAP)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return map_r_type(pos, n.x.type())
}

// make_chan_r_type asserts that n is a "make" operation for a channel
// type, and returns an expression that yields the *runtime._type
// value representing that channel type.
export function make_chan_r_type(pos: src::XPos, mutable n: &ir::MakeExpr) -> ir::Node {
    assert_op(n, ir::OMAKECHAN)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return chan_r_type(pos, n.mini_expr.type())
}

// make_map_r_type asserts that n is a "make" operation for a map type,
// and returns an expression that yields the *runtime._type value
// representing that map type.
export function make_map_r_type(pos: src::XPos, mutable n: &ir::MakeExpr) -> ir::Node {
    assert_op(n, ir::OMAKEMAP)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return map_r_type(pos, n.mini_expr.type())
}

// make_slice_elem_r_type asserts that n is a "make" operation for a slice
// type, and returns an expression that yields the *runtime._type
// value representing that slice type's element type.
export function make_slice_elem_r_type(pos: src::XPos, mutable n: &ir::MakeExpr) -> ir::Node {
    assert_op2(n, ir::OMAKESLICE, ir::OMAKESLICECOPY)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return slice_elem_r_type(pos, n.mini_expr.type())
}

// range_map_r_type asserts that n is a "range" loop over a map value,
// and returns an expression that yields the *runtime._type value
// representing that map type.
export function range_map_r_type(pos: src::XPos, n: &ir::RangeStmt) -> ir::Node {
    assert_op(n, ir::ORANGE)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return map_r_type(pos, n.x.type())
}

// unsafe_slice_elem_r_type asserts that n is an "unsafe.Slice" operation,
// and returns an expression that yields the *runtime._type value
// representing the result slice type's element type.
export function unsafe_slice_elem_r_type(pos: src::XPos, mutable n: &ir::BinaryExpr) -> ir::Node {
    assert_op(n, ir::OUNSAFESLICE)
    if has_r_type(n, n.r_type, "RType") {
        return n.r_type
    }
    return slice_elem_r_type(pos, n.mini_expr.type())
}

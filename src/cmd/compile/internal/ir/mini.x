// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:generate go run mknode.go

// X 0.0.1 — src/cmd/compile/internal/ir/mini.x
module ir

import cmd.compile.internal.types
import cmd.internal.src
import fmt
import go.constant

// A miniNode is a minimal node implementation,
// meant to be embedded as the first field in a larger node implementation,
// at a cost of 12 bytes.
// A miniNode is NOT a valid Node by itself: the embedding struct
// must at the least provide:
// func (n *MyNode) String() string { return fmt.Sprint(n) }
// func (n *MyNode) rawCopy() Node { c := *n; return &c }
// func (n *MyNode) Format(s fmt.State, verb character) { FmtNode(n, s, verb) }
// The embedding struct should also fill in n.op in its constructor,
// for more useful panic messages when invalid methods are called,
// instead of implementing Op itself.
struct MiniNode {
    pos_field: src::XPos,
    op_field: Op,
    bits: Bitset8,
    esc_field: uint16,
}

// op can be read, but not written.
// An embedding implementation can provide a SetOp if desired.
// (The panicking SetOp is with the other panics below.)
export function (n: &MiniNode).op() -> Op {
    return n.op_field
}

export function (n: &MiniNode).pos() -> src::XPos {
    return n.pos_field
}

export function (mutable n: &MiniNode).set_pos(x: src::XPos) {
    n.pos_field = x
}

export function (n: &MiniNode).esc() -> uint16 {
    return n.esc_field
}

export function (mutable n: &MiniNode).set_esc(x: uint16) {
    n.esc_field = x
}

const MINI_TYPECHECK_SHIFT = 0

const MINI_WALKED = 1 << 2

export function (n: &MiniNode).typecheck() -> uint8 {
    return n.bits.get2(MINI_TYPECHECK_SHIFT)
}

export function (mutable n: &MiniNode).set_typecheck(x: uint8) {
    if x > 2 {
        panic(fmt::sprintf("cannot SetTypecheck %d", x))
    }
    n.bits.set2(MINI_TYPECHECK_SHIFT, x)
}

export function (n: &MiniNode).walked() -> boolean {
    return n.bits & MINI_WALKED != 0
}

export function (mutable n: &MiniNode).set_walked(x: boolean) {
    n.bits.set(MINI_WALKED, x)
}

export function (n: &MiniNode).init() -> Nodes {
    return Nodes::with_length(0)
}

function (n: &MiniNode).no(name: string) -> string {
    return "cannot " + name + " on " + n.op_field.string()
}

export function (n: &MiniNode).type() -> &types::Type {
    return nil
}

export function (mutable n: &MiniNode).set_type(_: &types::Type) {
    panic(n.no("SetType"))
}

export function (n: &MiniNode).name() -> &Name {
    return nil
}

export function (n: &MiniNode).sym() -> &types::Sym {
    return nil
}

export function (mutable n: &MiniNode).val() -> constant::Value {
    panic(n.no("Val"))
}

export function (mutable n: &MiniNode).set_val(v: constant::Value) {
    panic(n.no("SetVal"))
}

export function (n: &MiniNode).non_nil() -> boolean {
    return false
}

export function (mutable n: &MiniNode).mark_non_nil() {
    panic(n.no("MarkNonNil"))
}

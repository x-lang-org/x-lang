// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/type.go
module ir

import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.src
import go.constant

// A typeNode is a Node wrapper for type t.
struct TypeNode {
    mini_node: MiniNode,
    typ: &types::Type,
}

export function (self_recv: &TypeNode).esc() -> uint16 {
    return self_recv.mini_node.esc()
}

export function (self_recv: &TypeNode).init() -> Nodes {
    return self_recv.mini_node.init()
}

export function (self_recv: &TypeNode).mark_non_nil() {
    self_recv.mini_node.mark_non_nil()
}

export function (self_recv: &TypeNode).name() -> &Name {
    return self_recv.mini_node.name()
}

export function (self_recv: &TypeNode).non_nil() -> boolean {
    return self_recv.mini_node.non_nil()
}

export function (self_recv: &TypeNode).op() -> Op {
    return self_recv.mini_node.op()
}

export function (self_recv: &TypeNode).pos() -> src::XPos {
    return self_recv.mini_node.pos()
}

export function (self_recv: &TypeNode).set_esc(x: uint16) {
    self_recv.mini_node.set_esc(x)
}

export function (self_recv: &TypeNode).set_pos(x: src::XPos) {
    self_recv.mini_node.set_pos(x)
}

export function (self_recv: &TypeNode).set_type(p_0: &types::Type) {
    self_recv.mini_node.set_type(p_0)
}

export function (self_recv: &TypeNode).set_typecheck(x: byte) {
    self_recv.mini_node.set_typecheck(x)
}

export function (self_recv: &TypeNode).set_val(v: constant::Value) {
    self_recv.mini_node.set_val(v)
}

export function (self_recv: &TypeNode).set_walked(x: boolean) {
    self_recv.mini_node.set_walked(x)
}

export function (self_recv: &TypeNode).typecheck() -> byte {
    return self_recv.mini_node.typecheck()
}

export function (self_recv: &TypeNode).val() -> constant::Value {
    return self_recv.mini_node.val()
}

export function (self_recv: &TypeNode).walked() -> boolean {
    return self_recv.mini_node.walked()
}

function (self_recv: &TypeNode).no(name: string) -> string {
    return self_recv.mini_node.no(name)
}

function new_type_node(typ: &types::Type) -> &TypeNode {
    let mutable n = &TypeNode { typ: typ }
    n.mini_node.pos_field = src::no_x_pos
    n.mini_node.op_field = OTYPE
    n.mini_node.set_typecheck(1)
    return n
}

export function (n: &TypeNode).type() -> &types::Type {
    return n.typ
}

export function (mutable n: &TypeNode).sym() -> &types::Sym {
    return n.typ.sym()
}

// type_node returns the Node representing the type t.
export function type_node(mutable t: &types::Type) -> Node {
    {
        let n = t.obj()
        if n != nil {
            if n.type() != t {
                base::fatalf("type skew: %v has type %v, but expected %v", n, n.type(), t)
            }
            return assert_as<&Name>(n)
        }
    }
    return new_type_node(t)
}

// A DynamicType represents a type expression whose exact type must be
// computed dynamically.
// TODO(adonovan): I think "dynamic" is a misnomer here; it's really a
// type with free type parameters that needs to be instantiated to obtain
// a ground type for which an rtype can exist.
export struct DynamicType {
    mini_expr: MiniExpr,
    export r_type: Node,
    export i_tab: Node,
}

export function (self_recv: &DynamicType).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &DynamicType).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &DynamicType).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &DynamicType).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &DynamicType).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &DynamicType).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &DynamicType).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &DynamicType).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &DynamicType).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &DynamicType).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &DynamicType).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &DynamicType).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &DynamicType).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &DynamicType).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &DynamicType).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &DynamicType).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &DynamicType).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &DynamicType).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &DynamicType).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &DynamicType).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &DynamicType).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &DynamicType).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &DynamicType).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &DynamicType).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &DynamicType).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &DynamicType).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_dynamic_type(pos: src::XPos, rtype: Node) -> &DynamicType {
    let mutable n = &DynamicType { r_type: rtype }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = ODYNAMICTYPE
    return n
}

// DynamicType.to_static returns static type of dt if it is actually static.
export function (mutable dt: &DynamicType).to_static() -> Node {
    if dt.mini_expr.mini_node.typecheck() == 0 {
        base::fatalf("missing typecheck: %v", dt)
    }
    if dt.r_type != nil and dt.r_type.op() == OADDR {
        let addr = assert_as<&AddrExpr>(dt.r_type)
        if addr.x.op() == OLINKSYMOFFSET {
            return type_node(dt.mini_expr.type())
        }
    }
    if dt.i_tab != nil and dt.i_tab.op() == OADDR {
        let addr = assert_as<&AddrExpr>(dt.i_tab)
        if addr.x.op() == OLINKSYMOFFSET {
            return type_node(dt.mini_expr.type())
        }
    }
    return nil
}

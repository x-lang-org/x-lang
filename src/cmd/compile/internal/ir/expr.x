// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ir/expr.x
module ir

import bytes
import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import fmt
import go.constant
import go.token

// An Expr is a Node that can appear as an expression.
export interface Expr extends Node {
    private function is_expr()
}

// A miniExpr is a miniNode with extra fields common to expressions.
// TODO(rsc): Once we are sure about the contents, compact the bools
// into a bit field and leave extra bits available for implementations
// embedding miniExpr. Right now there are ~24 unused bits sitting here.
struct MiniExpr {
    mini_node: MiniNode,
    flags: Bitset8,
    typ: &types::Type,
    init_field: Nodes,
}

export function (self_recv: &MiniExpr).esc() -> uint16 {
    return self_recv.mini_node.esc()
}

export function (self_recv: &MiniExpr).name() -> &Name {
    return self_recv.mini_node.name()
}

export function (self_recv: &MiniExpr).op() -> Op {
    return self_recv.mini_node.op()
}

export function (self_recv: &MiniExpr).pos() -> src::XPos {
    return self_recv.mini_node.pos()
}

export function (self_recv: &MiniExpr).set_esc(x: uint16) {
    self_recv.mini_node.set_esc(x)
}

export function (self_recv: &MiniExpr).set_pos(x: src::XPos) {
    self_recv.mini_node.set_pos(x)
}

export function (self_recv: &MiniExpr).set_typecheck(x: byte) {
    self_recv.mini_node.set_typecheck(x)
}

export function (self_recv: &MiniExpr).set_val(v: constant::Value) {
    self_recv.mini_node.set_val(v)
}

export function (self_recv: &MiniExpr).set_walked(x: boolean) {
    self_recv.mini_node.set_walked(x)
}

export function (self_recv: &MiniExpr).sym() -> &types::Sym {
    return self_recv.mini_node.sym()
}

export function (self_recv: &MiniExpr).typecheck() -> byte {
    return self_recv.mini_node.typecheck()
}

export function (self_recv: &MiniExpr).val() -> constant::Value {
    return self_recv.mini_node.val()
}

export function (self_recv: &MiniExpr).walked() -> boolean {
    return self_recv.mini_node.walked()
}

function (self_recv: &MiniExpr).no(name: string) -> string {
    return self_recv.mini_node.no(name)
}

const MINI_EXPR_NON_NIL = 1

const MINI_EXPR_TRANSIENT = 2

const MINI_EXPR_BOUNDED = 4

const MINI_EXPR_IMPLICIT = 8

const MINI_EXPR_CHECK_PTR = 16

function (&MiniExpr).is_expr() {
}

export function (n: &MiniExpr).type() -> &types::Type {
    return n.typ
}

export function (mutable n: &MiniExpr).set_type(x: &types::Type) {
    n.typ = x
}

export function (n: &MiniExpr).non_nil() -> boolean {
    return n.flags & MINI_EXPR_NON_NIL != 0
}

export function (mutable n: &MiniExpr).mark_non_nil() {
    n.flags |= MINI_EXPR_NON_NIL
}

export function (n: &MiniExpr).transient() -> boolean {
    return n.flags & MINI_EXPR_TRANSIENT != 0
}

export function (mutable n: &MiniExpr).set_transient(b: boolean) {
    n.flags.set(MINI_EXPR_TRANSIENT, b)
}

export function (n: &MiniExpr).bounded() -> boolean {
    return n.flags & MINI_EXPR_BOUNDED != 0
}

export function (mutable n: &MiniExpr).set_bounded(b: boolean) {
    n.flags.set(MINI_EXPR_BOUNDED, b)
}

export function (n: &MiniExpr).init() -> Nodes {
    return n.init_field
}

export function (mutable n: &MiniExpr).ptr_init() -> &Nodes {
    return &n.init_field
}

export function (mutable n: &MiniExpr).set_init(x: Nodes) {
    n.init_field = x
}

// An AddStringExpr is a string concatenation List[0] + List[1] + ... + List[List.length()-1].
export struct AddStringExpr {
    mini_expr: MiniExpr,
    export list: Nodes,
    export prealloc: &Name,
}

export function (self_recv: &AddStringExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &AddStringExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &AddStringExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &AddStringExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &AddStringExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &AddStringExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &AddStringExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &AddStringExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &AddStringExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &AddStringExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &AddStringExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &AddStringExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &AddStringExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &AddStringExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &AddStringExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &AddStringExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &AddStringExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &AddStringExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &AddStringExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &AddStringExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &AddStringExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &AddStringExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &AddStringExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &AddStringExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &AddStringExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &AddStringExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_add_string_expr(pos: src::XPos, list: [Node]) -> &AddStringExpr {
    let mutable n = &AddStringExpr {}
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OADDSTR
    n.list = list
    return n
}

// An AddrExpr is an address-of expression &X.
// It may end up being a normal address-of or an allocation of a composite literal.
export struct AddrExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export prealloc: &Name,
}

export function (self_recv: &AddrExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &AddrExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &AddrExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &AddrExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &AddrExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &AddrExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &AddrExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &AddrExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &AddrExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &AddrExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &AddrExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &AddrExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &AddrExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &AddrExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &AddrExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &AddrExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &AddrExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &AddrExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &AddrExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &AddrExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &AddrExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &AddrExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &AddrExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &AddrExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &AddrExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &AddrExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_addr_expr(pos: src::XPos, x: Node) -> &AddrExpr {
    if x == nil or x.typecheck() != 1 {
        base::fatalf_at(pos, "missed typecheck: %L", x)
    }
    let mutable n = &AddrExpr { x: x }
    n.mini_expr.mini_node.pos_field = pos
    when x.op() is {
        OARRAYLIT | OMAPLIT | OSLICELIT | OSTRUCTLIT => {
            n.mini_expr.mini_node.op_field = OPTRLIT
        }
        _ => {
            n.mini_expr.mini_node.op_field = OADDR
            {
                let (mutable r, ok) = try_as<&Name>(outer_value(x))
                if ok and r.mini_expr.mini_node.op() == ONAME {
                    r.set_addrtaken(true)
                    if r.is_closure_var() and not r.byval() {
                        r.canonical().set_addrtaken(true)
                    }
                }
            }
        }
    }
    n.mini_expr.set_type(types::new_ptr(x.type()))
    n.mini_expr.mini_node.set_typecheck(1)
    return n
}

export function (n: &AddrExpr).implicit() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_IMPLICIT != 0
}

export function (mutable n: &AddrExpr).set_implicit(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_IMPLICIT, b)
}

export function (mutable n: &AddrExpr).set_op(op: Op) {
    when op is {
        OADDR | OPTRLIT => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A BasicLit is a literal of basic type.
export struct BasicLit {
    mini_expr: MiniExpr,
    val_field: constant::Value,
}

export function (self_recv: &BasicLit).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &BasicLit).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &BasicLit).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &BasicLit).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &BasicLit).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &BasicLit).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &BasicLit).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &BasicLit).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &BasicLit).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &BasicLit).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &BasicLit).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &BasicLit).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &BasicLit).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &BasicLit).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &BasicLit).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &BasicLit).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &BasicLit).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &BasicLit).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &BasicLit).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &BasicLit).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &BasicLit).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &BasicLit).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &BasicLit).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &BasicLit).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

// new_basic_lit returns an OLITERAL representing val with the given type.
export function new_basic_lit(pos: src::XPos, typ: &types::Type, val: constant::Value) -> Node {
    assert_valid_type_for_const(typ, val)
    let mutable n = &BasicLit { val_field: val }
    n.mini_expr.mini_node.op_field = OLITERAL
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.set_type(typ)
    n.mini_expr.mini_node.set_typecheck(1)
    return n
}

export function (n: &BasicLit).val() -> constant::Value {
    return n.val_field
}

export function (mutable n: &BasicLit).set_val(val: constant::Value) {
    n.val_field = val
}

// new_const_expr returns an OLITERAL representing val, copying the
// position and type from orig.
export function new_const_expr(val: constant::Value, orig: Node) -> Node {
    return new_basic_lit(orig.pos(), orig.type(), val)
}

// A BinaryExpr is a binary expression X Op Y,
// or Op(X, Y) for builtin functions that do not become calls.
export struct BinaryExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export y: Node,
    export r_type: Node `mknode:"-"`,
}

export function (self_recv: &BinaryExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &BinaryExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &BinaryExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &BinaryExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &BinaryExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &BinaryExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &BinaryExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &BinaryExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &BinaryExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &BinaryExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &BinaryExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &BinaryExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &BinaryExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &BinaryExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &BinaryExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &BinaryExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &BinaryExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &BinaryExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &BinaryExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &BinaryExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &BinaryExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &BinaryExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &BinaryExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &BinaryExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &BinaryExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &BinaryExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_binary_expr(pos: src::XPos, op: Op, x: Node, y: Node) -> &BinaryExpr {
    let mutable n = &BinaryExpr { x: x, y: y }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    return n
}

export function (mutable n: &BinaryExpr).set_op(op: Op) {
    when op is {
        OADD | OADDSTR | OAND | OANDNOT | ODIV | OEQ | OGE | OGT | OLE | OLSH | OLT | OMOD | OMUL | ONE | OOR | ORSH | OSUB | OXOR | OCOPY | OCOMPLEX | OUNSAFEADD | OUNSAFESLICE | OUNSAFESTRING | OMAKEFACE => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A CallExpr is a function call Fun(Args).
export struct CallExpr {
    mini_expr: MiniExpr,
    export fun: Node,
    export args: Nodes,
    export defer_at: Node,
    export r_type: Node `mknode:"-"`,
    export keep_alive: [&Name],
    export is_ddd: boolean,
    export go_defer: boolean,
    export no_inline: boolean,
    export use_buf: boolean,
    export append_no_alias: boolean,
    export is_compiler_var_live: boolean,
    export reshape: boolean,
}

export function (self_recv: &CallExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &CallExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &CallExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &CallExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &CallExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &CallExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &CallExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &CallExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &CallExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &CallExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &CallExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &CallExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &CallExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &CallExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &CallExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &CallExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &CallExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &CallExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &CallExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &CallExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &CallExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &CallExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &CallExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &CallExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &CallExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &CallExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_call_expr(pos: src::XPos, op: Op, fun: Node, args: [Node]) -> &CallExpr {
    let mutable n = &CallExpr { fun: fun }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    n.args = args
    return n
}

function (&CallExpr).is_stmt() {
}

export function (mutable n: &CallExpr).set_op(op: Op) {
    when op is {
        OAPPEND | OCALL | OCALLFUNC | OCALLINTER | OCALLMETH | ODELETE | OGETG | OGETCALLERSP | OMAKE | OMAX | OMIN | OPRINT | OPRINTLN | ORECOVER => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A ClosureExpr is a function literal expression.
export struct ClosureExpr {
    mini_expr: MiniExpr,
    export func: &Func `mknode:"-"`,
    export prealloc: &Name,
    export is_go_wrap: boolean,
}

export function (self_recv: &ClosureExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &ClosureExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &ClosureExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &ClosureExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &ClosureExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &ClosureExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &ClosureExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &ClosureExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &ClosureExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &ClosureExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &ClosureExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &ClosureExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &ClosureExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &ClosureExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &ClosureExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &ClosureExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &ClosureExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &ClosureExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &ClosureExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &ClosureExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &ClosureExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &ClosureExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &ClosureExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &ClosureExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &ClosureExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &ClosureExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

// A CompLitExpr is a composite literal Type{Vals}.
// Before type-checking, the type is Ntype.
export struct CompLitExpr {
    mini_expr: MiniExpr,
    export list: Nodes,
    export r_type: Node `mknode:"-"`,
    export prealloc: &Name,
    export len: int64,
}

export function (self_recv: &CompLitExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &CompLitExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &CompLitExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &CompLitExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &CompLitExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &CompLitExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &CompLitExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &CompLitExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &CompLitExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &CompLitExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &CompLitExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &CompLitExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &CompLitExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &CompLitExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &CompLitExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &CompLitExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &CompLitExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &CompLitExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &CompLitExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &CompLitExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &CompLitExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &CompLitExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &CompLitExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &CompLitExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &CompLitExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &CompLitExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_comp_lit_expr(pos: src::XPos, op: Op, typ: &types::Type, list: [Node]) -> &CompLitExpr {
    let mutable n = &CompLitExpr { list: list }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    if typ != nil {
        n.mini_expr.set_type(typ)
    }
    return n
}

export function (n: &CompLitExpr).implicit() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_IMPLICIT != 0
}

export function (mutable n: &CompLitExpr).set_implicit(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_IMPLICIT, b)
}

export function (mutable n: &CompLitExpr).set_op(op: Op) {
    when op is {
        OARRAYLIT | OCOMPLIT | OMAPLIT | OSTRUCTLIT | OSLICELIT => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A ConvExpr is a conversion Type(X).
// It may end up being a value or a type.
export struct ConvExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export type_word: Node `mknode:"-"`,
    export src_r_type: Node `mknode:"-"`,
    export elem_r_type: Node `mknode:"-"`,
    export elem_elem_r_type: Node `mknode:"-"`,
}

export function (self_recv: &ConvExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &ConvExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &ConvExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &ConvExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &ConvExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &ConvExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &ConvExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &ConvExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &ConvExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &ConvExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &ConvExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &ConvExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &ConvExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &ConvExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &ConvExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &ConvExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &ConvExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &ConvExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &ConvExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &ConvExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &ConvExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &ConvExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &ConvExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &ConvExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &ConvExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &ConvExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_conv_expr(pos: src::XPos, op: Op, typ: &types::Type, x: Node) -> &ConvExpr {
    let mutable n = &ConvExpr { x: x }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.typ = typ
    n.set_op(op)
    return n
}

export function (n: &ConvExpr).implicit() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_IMPLICIT != 0
}

export function (mutable n: &ConvExpr).set_implicit(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_IMPLICIT, b)
}

export function (n: &ConvExpr).check_ptr() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_CHECK_PTR != 0
}

export function (mutable n: &ConvExpr).set_check_ptr(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_CHECK_PTR, b)
}

export function (mutable n: &ConvExpr).set_op(op: Op) {
    when op is {
        OCONV | OCONVIFACE | OCONVNOP | OBYTES2_STR | OBYTES2_STRTMP | ORUNES2_STR | OSTR2_BYTES | OSTR2_BYTESTMP | OSTR2_RUNES | ORUNESTR | OSLICE2_ARR | OSLICE2_ARRPTR => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// An IndexExpr is an index expression X[Index].
export struct IndexExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export index: Node,
    export r_type: Node `mknode:"-"`,
    export assigned: boolean,
}

export function (self_recv: &IndexExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &IndexExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &IndexExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &IndexExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &IndexExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &IndexExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &IndexExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &IndexExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &IndexExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &IndexExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &IndexExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &IndexExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &IndexExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &IndexExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &IndexExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &IndexExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &IndexExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &IndexExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &IndexExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &IndexExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &IndexExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &IndexExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &IndexExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &IndexExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &IndexExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &IndexExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_index_expr(pos: src::XPos, x: Node, index: Node) -> &IndexExpr {
    let mutable n = &IndexExpr { x: x, index: index }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OINDEX
    return n
}

export function (mutable n: &IndexExpr).set_op(op: Op) {
    when op is {
        OINDEX | OINDEXMAP => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A KeyExpr is a Key: Value composite literal key.
export struct KeyExpr {
    mini_expr: MiniExpr,
    export key: Node,
    export value: Node,
}

export function (self_recv: &KeyExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &KeyExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &KeyExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &KeyExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &KeyExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &KeyExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &KeyExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &KeyExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &KeyExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &KeyExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &KeyExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &KeyExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &KeyExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &KeyExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &KeyExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &KeyExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &KeyExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &KeyExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &KeyExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &KeyExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &KeyExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &KeyExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &KeyExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &KeyExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &KeyExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &KeyExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_key_expr(pos: src::XPos, key: Node, value: Node) -> &KeyExpr {
    let mutable n = &KeyExpr { key: key, value: value }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OKEY
    return n
}

// A StructKeyExpr is a Field: Value composite literal key.
export struct StructKeyExpr {
    mini_expr: MiniExpr,
    export field: &types::Field,
    export value: Node,
}

export function (self_recv: &StructKeyExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &StructKeyExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &StructKeyExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &StructKeyExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &StructKeyExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &StructKeyExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &StructKeyExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &StructKeyExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &StructKeyExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &StructKeyExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &StructKeyExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &StructKeyExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &StructKeyExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &StructKeyExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &StructKeyExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &StructKeyExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &StructKeyExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &StructKeyExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &StructKeyExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &StructKeyExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &StructKeyExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &StructKeyExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &StructKeyExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &StructKeyExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &StructKeyExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_struct_key_expr(pos: src::XPos, field: &types::Field, value: Node) -> &StructKeyExpr {
    let mutable n = &StructKeyExpr { field: field, value: value }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OSTRUCTKEY
    return n
}

export function (n: &StructKeyExpr).sym() -> &types::Sym {
    return n.field.sym
}

// An InlinedCallExpr is an inlined function call.
export struct InlinedCallExpr {
    mini_expr: MiniExpr,
    export body: Nodes,
    export return_vars: Nodes,
    export reshape: boolean,
}

export function (self_recv: &InlinedCallExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &InlinedCallExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &InlinedCallExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &InlinedCallExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &InlinedCallExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &InlinedCallExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &InlinedCallExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &InlinedCallExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &InlinedCallExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &InlinedCallExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &InlinedCallExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &InlinedCallExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &InlinedCallExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &InlinedCallExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &InlinedCallExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &InlinedCallExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &InlinedCallExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &InlinedCallExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &InlinedCallExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &InlinedCallExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &InlinedCallExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &InlinedCallExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &InlinedCallExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &InlinedCallExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &InlinedCallExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &InlinedCallExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_inlined_call_expr(pos: src::XPos, body: [Node], retvars: [Node]) -> &InlinedCallExpr {
    let mutable n = &InlinedCallExpr {}
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OINLCALL
    n.body = body
    n.return_vars = retvars
    return n
}

export function (mutable n: &InlinedCallExpr).single_result() -> Node {
    {
        let have = n.return_vars.length()
        if have != 1 {
            base::fatalf_at(n.mini_expr.mini_node.pos(), "inlined call has %v results, expected 1", have)
        }
    }
    let mutable need_implicit_conv = not n.mini_expr.type().has_shape() and n.return_vars[0].type().has_shape()
    if n.reshape {
        need_implicit_conv = true
    }
    if need_implicit_conv {
        let mutable r = new_conv_expr(n.mini_expr.mini_node.pos(), OCONVNOP, n.mini_expr.type(), n.return_vars[0])
        r.mini_expr.mini_node.set_typecheck(1)
        return r
    }
    return n.return_vars[0]
}

// A LogicalExpr is an expression X Op Y where Op is && or ||.
// It is separate from BinaryExpr to make room for statements
// that must be executed before Y but after X.
export struct LogicalExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export y: Node,
}

export function (self_recv: &LogicalExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &LogicalExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &LogicalExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &LogicalExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &LogicalExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &LogicalExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &LogicalExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &LogicalExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &LogicalExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &LogicalExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &LogicalExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &LogicalExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &LogicalExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &LogicalExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &LogicalExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &LogicalExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &LogicalExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &LogicalExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &LogicalExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &LogicalExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &LogicalExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &LogicalExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &LogicalExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &LogicalExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &LogicalExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &LogicalExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_logical_expr(pos: src::XPos, op: Op, x: Node, y: Node) -> &LogicalExpr {
    let mutable n = &LogicalExpr { x: x, y: y }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    return n
}

export function (mutable n: &LogicalExpr).set_op(op: Op) {
    when op is {
        OANDAND | OOROR => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A MakeExpr is a make expression: make(Type[, Len[, Cap]]).
// Op is OMAKECHAN, OMAKEMAP, OMAKESLICE, or OMAKESLICECOPY,
// but *not* OMAKE (that's a pre-typechecking CallExpr).
export struct MakeExpr {
    mini_expr: MiniExpr,
    export r_type: Node `mknode:"-"`,
    export len: Node,
    export cap: Node,
}

export function (self_recv: &MakeExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &MakeExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &MakeExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &MakeExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &MakeExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &MakeExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &MakeExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &MakeExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &MakeExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &MakeExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &MakeExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &MakeExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &MakeExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &MakeExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &MakeExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &MakeExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &MakeExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &MakeExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &MakeExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &MakeExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &MakeExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &MakeExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &MakeExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &MakeExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &MakeExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &MakeExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_make_expr(pos: src::XPos, op: Op, len: Node, cap: Node) -> &MakeExpr {
    let mutable n = &MakeExpr { len: len, cap: cap }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    return n
}

export function (mutable n: &MakeExpr).set_op(op: Op) {
    when op is {
        OMAKECHAN | OMAKEMAP | OMAKESLICE | OMAKESLICECOPY => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A NilExpr represents the predefined untyped constant nil.
export struct NilExpr {
    mini_expr: MiniExpr,
}

export function (self_recv: &NilExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &NilExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &NilExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &NilExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &NilExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &NilExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &NilExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &NilExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &NilExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &NilExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &NilExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &NilExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &NilExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &NilExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &NilExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &NilExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &NilExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &NilExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &NilExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &NilExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &NilExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &NilExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &NilExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &NilExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &NilExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &NilExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_nil_expr(pos: src::XPos, typ: &types::Type) -> &NilExpr {
    if typ == nil {
        base::fatalf_at(pos, "missing type")
    }
    let mutable n = &NilExpr {}
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = ONIL
    n.mini_expr.set_type(typ)
    n.mini_expr.mini_node.set_typecheck(1)
    return n
}

// A ParenExpr is a parenthesized expression (X).
// It may end up being a value or a type.
export struct ParenExpr {
    mini_expr: MiniExpr,
    export x: Node,
}

export function (self_recv: &ParenExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &ParenExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &ParenExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &ParenExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &ParenExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &ParenExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &ParenExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &ParenExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &ParenExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &ParenExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &ParenExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &ParenExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &ParenExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &ParenExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &ParenExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &ParenExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &ParenExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &ParenExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &ParenExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &ParenExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &ParenExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &ParenExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &ParenExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &ParenExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &ParenExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &ParenExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_paren_expr(pos: src::XPos, x: Node) -> &ParenExpr {
    let mutable n = &ParenExpr { x: x }
    n.mini_expr.mini_node.op_field = OPAREN
    n.mini_expr.mini_node.pos_field = pos
    return n
}

export function (n: &ParenExpr).implicit() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_IMPLICIT != 0
}

export function (mutable n: &ParenExpr).set_implicit(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_IMPLICIT, b)
}

// A ResultExpr represents a direct access to a result.
export struct ResultExpr {
    mini_expr: MiniExpr,
    export index: int64,
}

export function (self_recv: &ResultExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &ResultExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &ResultExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &ResultExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &ResultExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &ResultExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &ResultExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &ResultExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &ResultExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &ResultExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &ResultExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &ResultExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &ResultExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &ResultExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &ResultExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &ResultExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &ResultExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &ResultExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &ResultExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &ResultExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &ResultExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &ResultExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &ResultExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &ResultExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &ResultExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &ResultExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_result_expr(pos: src::XPos, typ: &types::Type, index: int64) -> &ResultExpr {
    let mutable n = &ResultExpr { index: index }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = ORESULT
    n.mini_expr.typ = typ
    return n
}

// A LinksymOffsetExpr refers to an offset within a global variable.
// It is like a SelectorExpr but without the field name.
export struct LinksymOffsetExpr {
    mini_expr: MiniExpr,
    export linksym: &obj::LSym,
    export offset_: int64,
}

export function (self_recv: &LinksymOffsetExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &LinksymOffsetExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &LinksymOffsetExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &LinksymOffsetExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &LinksymOffsetExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &LinksymOffsetExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &LinksymOffsetExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &LinksymOffsetExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &LinksymOffsetExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &LinksymOffsetExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &LinksymOffsetExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &LinksymOffsetExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &LinksymOffsetExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &LinksymOffsetExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &LinksymOffsetExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &LinksymOffsetExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &LinksymOffsetExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &LinksymOffsetExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &LinksymOffsetExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &LinksymOffsetExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &LinksymOffsetExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &LinksymOffsetExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &LinksymOffsetExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &LinksymOffsetExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &LinksymOffsetExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &LinksymOffsetExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_linksym_offset_expr(pos: src::XPos, lsym: &obj::LSym, offset: int64, typ: &types::Type) -> &LinksymOffsetExpr {
    if typ == nil {
        base::fatalf_at(pos, "nil type")
    }
    let mutable n = &LinksymOffsetExpr { linksym: lsym, offset_: offset }
    n.mini_expr.typ = typ
    n.mini_expr.mini_node.op_field = OLINKSYMOFFSET
    n.mini_expr.mini_node.set_typecheck(1)
    return n
}

// new_linksym_expr is NewLinksymOffsetExpr, but with offset fixed at 0.
export function new_linksym_expr(pos: src::XPos, lsym: &obj::LSym, typ: &types::Type) -> &LinksymOffsetExpr {
    return new_linksym_offset_expr(pos, lsym, 0, typ)
}

// new_name_offset_expr is NewLinksymOffsetExpr, but taking a *Name
// representing a global variable instead of an *obj.LSym directly.
export function new_name_offset_expr(pos: src::XPos, mutable name: &Name, offset: int64, typ: &types::Type) -> &LinksymOffsetExpr {
    if name == nil or is_blank(name) or not (name.mini_expr.mini_node.op() == ONAME and name.class == PEXTERN) {
        base::fatalf_at(pos, "cannot take offset of nil, blank name or non-global variable: %v", name)
    }
    return new_linksym_offset_expr(pos, name.linksym(), offset, typ)
}

// A SelectorExpr is a selector expression X.Sel.
export struct SelectorExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export sel: &types::Sym,
    export selection: &types::Field,
    export prealloc: &Name,
}

export function (self_recv: &SelectorExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &SelectorExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &SelectorExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &SelectorExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &SelectorExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &SelectorExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &SelectorExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &SelectorExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &SelectorExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &SelectorExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &SelectorExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &SelectorExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &SelectorExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &SelectorExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &SelectorExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &SelectorExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &SelectorExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &SelectorExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &SelectorExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &SelectorExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &SelectorExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &SelectorExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &SelectorExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &SelectorExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &SelectorExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_selector_expr(pos: src::XPos, op: Op, x: Node, sel: &types::Sym) -> &SelectorExpr {
    let mutable n = &SelectorExpr { x: x, sel: sel }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    return n
}

export function (mutable n: &SelectorExpr).set_op(op: Op) {
    when op is {
        OXDOT | ODOT | ODOTPTR | ODOTMETH | ODOTINTER | OMETHVALUE | OMETHEXPR => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

export function (n: &SelectorExpr).sym() -> &types::Sym {
    return n.sel
}

export function (n: &SelectorExpr).implicit() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_IMPLICIT != 0
}

export function (mutable n: &SelectorExpr).set_implicit(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_IMPLICIT, b)
}

export function (n: &SelectorExpr).offset() -> int64 {
    return n.selection.offset
}

export function (mutable n: &SelectorExpr).func_name() -> &Name {
    if n.mini_expr.mini_node.op() != OMETHEXPR {
        panic(n.mini_expr.mini_node.no("FuncName"))
    }
    let mutable fn = new_name_at(n.selection.pos, method_sym(n.x.type(), n.sel), n.mini_expr.type())
    fn.class = PFUNC
    if n.selection.nname != nil {
        fn.func = (assert_as<&Name>(n.selection.nname)).func
    }
    return fn
}

// A SliceExpr is a slice expression X[Low:High] or X[Low:High:Max].
export struct SliceExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export low: Node,
    export high: Node,
    export max: Node,
}

export function (self_recv: &SliceExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &SliceExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &SliceExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &SliceExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &SliceExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &SliceExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &SliceExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &SliceExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &SliceExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &SliceExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &SliceExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &SliceExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &SliceExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &SliceExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &SliceExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &SliceExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &SliceExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &SliceExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &SliceExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &SliceExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &SliceExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &SliceExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &SliceExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &SliceExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &SliceExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &SliceExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_slice_expr(pos: src::XPos, op: Op, x: Node, low: Node, high: Node, max: Node) -> &SliceExpr {
    let mutable n = &SliceExpr { x: x, low: low, high: high, max: max }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = op
    return n
}

export function (mutable n: &SliceExpr).set_op(op: Op) {
    when op is {
        OSLICE | OSLICEARR | OSLICESTR | OSLICE3 | OSLICE3_ARR => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// Op.is_slice3 reports whether o is a slice3 op (OSLICE3, OSLICE3ARR).
// o must be a slicing op.
export function (o: Op).is_slice3() -> boolean {
    when o is {
        OSLICE | OSLICEARR | OSLICESTR => {
            return false
        }
        OSLICE3 | OSLICE3_ARR => {
            return true
        }
    }
    base::fatalf("IsSlice3 op %v", o)
    return false
}

// A SliceHeaderExpr constructs a slice header from its parts.
export struct SliceHeaderExpr {
    mini_expr: MiniExpr,
    export ptr: Node,
    export len: Node,
    export cap: Node,
}

export function (self_recv: &SliceHeaderExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &SliceHeaderExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &SliceHeaderExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &SliceHeaderExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &SliceHeaderExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &SliceHeaderExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &SliceHeaderExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &SliceHeaderExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &SliceHeaderExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &SliceHeaderExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &SliceHeaderExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &SliceHeaderExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &SliceHeaderExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &SliceHeaderExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &SliceHeaderExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &SliceHeaderExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &SliceHeaderExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &SliceHeaderExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &SliceHeaderExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &SliceHeaderExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &SliceHeaderExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &SliceHeaderExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &SliceHeaderExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &SliceHeaderExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &SliceHeaderExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &SliceHeaderExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_slice_header_expr(pos: src::XPos, typ: &types::Type, ptr: Node, len: Node, cap: Node) -> &SliceHeaderExpr {
    let mutable n = &SliceHeaderExpr { ptr: ptr, len: len, cap: cap }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OSLICEHEADER
    n.mini_expr.typ = typ
    return n
}

// A StringHeaderExpr expression constructs a string header from its parts.
export struct StringHeaderExpr {
    mini_expr: MiniExpr,
    export ptr: Node,
    export len: Node,
}

export function (self_recv: &StringHeaderExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &StringHeaderExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &StringHeaderExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &StringHeaderExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &StringHeaderExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &StringHeaderExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &StringHeaderExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &StringHeaderExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &StringHeaderExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &StringHeaderExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &StringHeaderExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &StringHeaderExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &StringHeaderExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &StringHeaderExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &StringHeaderExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &StringHeaderExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &StringHeaderExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &StringHeaderExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &StringHeaderExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &StringHeaderExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &StringHeaderExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &StringHeaderExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &StringHeaderExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &StringHeaderExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &StringHeaderExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &StringHeaderExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_string_header_expr(pos: src::XPos, ptr: Node, len: Node) -> &StringHeaderExpr {
    let mutable n = &StringHeaderExpr { ptr: ptr, len: len }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OSTRINGHEADER
    n.mini_expr.typ = types::types[types::TSTRING]
    return n
}

// A StarExpr is a dereference expression *X.
// It may end up being a value or a type.
export struct StarExpr {
    mini_expr: MiniExpr,
    export x: Node,
}

export function (self_recv: &StarExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &StarExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &StarExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &StarExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &StarExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &StarExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &StarExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &StarExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &StarExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &StarExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &StarExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &StarExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &StarExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &StarExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &StarExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &StarExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &StarExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &StarExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &StarExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &StarExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &StarExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &StarExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &StarExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &StarExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &StarExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &StarExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_star_expr(pos: src::XPos, x: Node) -> &StarExpr {
    let mutable n = &StarExpr { x: x }
    n.mini_expr.mini_node.op_field = ODEREF
    n.mini_expr.mini_node.pos_field = pos
    return n
}

export function (n: &StarExpr).implicit() -> boolean {
    return n.mini_expr.flags & MINI_EXPR_IMPLICIT != 0
}

export function (mutable n: &StarExpr).set_implicit(b: boolean) {
    n.mini_expr.flags.set(MINI_EXPR_IMPLICIT, b)
}

// A TypeAssertExpr is a selector expression X.(Type).
// Before type-checking, the type is Ntype.
export struct TypeAssertExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export i_tab: Node `mknode:"-"`,
    export descriptor: &obj::LSym,
    export use_nil_panic: boolean,
}

export function (self_recv: &TypeAssertExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &TypeAssertExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &TypeAssertExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &TypeAssertExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &TypeAssertExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &TypeAssertExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &TypeAssertExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &TypeAssertExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &TypeAssertExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &TypeAssertExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &TypeAssertExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &TypeAssertExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &TypeAssertExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &TypeAssertExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &TypeAssertExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &TypeAssertExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &TypeAssertExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &TypeAssertExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &TypeAssertExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &TypeAssertExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &TypeAssertExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &TypeAssertExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &TypeAssertExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &TypeAssertExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &TypeAssertExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &TypeAssertExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_type_assert_expr(pos: src::XPos, x: Node, typ: &types::Type) -> &TypeAssertExpr {
    let mutable n = &TypeAssertExpr { x: x }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = ODOTTYPE
    if typ != nil {
        n.mini_expr.set_type(typ)
    }
    return n
}

export function (mutable n: &TypeAssertExpr).set_op(op: Op) {
    when op is {
        ODOTTYPE | ODOTTYPE2 => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A DynamicTypeAssertExpr asserts that X is of dynamic type RType.
export struct DynamicTypeAssertExpr {
    mini_expr: MiniExpr,
    export x: Node,
    export src_r_type: Node,
    export r_type: Node,
    export i_tab: Node,
}

export function (self_recv: &DynamicTypeAssertExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &DynamicTypeAssertExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &DynamicTypeAssertExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &DynamicTypeAssertExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &DynamicTypeAssertExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &DynamicTypeAssertExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &DynamicTypeAssertExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &DynamicTypeAssertExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &DynamicTypeAssertExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &DynamicTypeAssertExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &DynamicTypeAssertExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &DynamicTypeAssertExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &DynamicTypeAssertExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &DynamicTypeAssertExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &DynamicTypeAssertExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &DynamicTypeAssertExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &DynamicTypeAssertExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &DynamicTypeAssertExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &DynamicTypeAssertExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &DynamicTypeAssertExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &DynamicTypeAssertExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &DynamicTypeAssertExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &DynamicTypeAssertExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &DynamicTypeAssertExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &DynamicTypeAssertExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &DynamicTypeAssertExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_dynamic_type_assert_expr(pos: src::XPos, op: Op, x: Node, rtype: Node) -> &DynamicTypeAssertExpr {
    let mutable n = &DynamicTypeAssertExpr { x: x, r_type: rtype }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = op
    return n
}

export function (mutable n: &DynamicTypeAssertExpr).set_op(op: Op) {
    when op is {
        ODYNAMICDOTTYPE | ODYNAMICDOTTYPE2 => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

// A UnaryExpr is a unary expression Op X,
// or Op(X) for a builtin function that does not end up being a call.
export struct UnaryExpr {
    mini_expr: MiniExpr,
    export x: Node,
}

export function (self_recv: &UnaryExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &UnaryExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &UnaryExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &UnaryExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &UnaryExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &UnaryExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &UnaryExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &UnaryExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &UnaryExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &UnaryExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &UnaryExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &UnaryExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &UnaryExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &UnaryExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &UnaryExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &UnaryExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &UnaryExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &UnaryExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &UnaryExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &UnaryExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &UnaryExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &UnaryExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &UnaryExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &UnaryExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &UnaryExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &UnaryExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_unary_expr(pos: src::XPos, op: Op, x: Node) -> &UnaryExpr {
    let mutable n = &UnaryExpr { x: x }
    n.mini_expr.mini_node.pos_field = pos
    n.set_op(op)
    return n
}

export function (mutable n: &UnaryExpr).set_op(op: Op) {
    when op is {
        OBITNOT | ONEG | ONOT | OPLUS | ORECV | OCAP | OCLEAR | OCLOSE | OIMAG | OLEN | ONEW | OPANIC | OREAL | OCHECKNIL | OCFUNC | OIDATA | OITAB | OSPTR | OUNSAFESTRINGDATA | OUNSAFESLICEDATA => {
            n.mini_expr.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_expr.mini_node.no("SetOp " + op.string()))
        }
    }
}

export function is_zero(n: Node) -> boolean {
    when n.op() is {
        ONIL => {
            return true
        }
        OLITERAL => {
            {
                let u = n.val()
                when u.kind() is {
                    constant::STRING => {
                        return constant::string_val(u) == ""
                    }
                    constant::BOOL => {
                        return not constant::bool_val(u)
                    }
                    _ => {
                        return constant::sign(u) == 0
                    }
                }
            }
        }
        OARRAYLIT => {
            let n = assert_as<&CompLitExpr>(n)
            for n1 in n.list {
                if n1.op() == OKEY {
                    n1 = (assert_as<&KeyExpr>(n1)).value
                }
                if not is_zero(n1) {
                    return false
                }
            }
            return true
        }
        OSTRUCTLIT => {
            let n = assert_as<&CompLitExpr>(n)
            for n1 in n.list {
                let n1 = assert_as<&StructKeyExpr>(n1)
                if not is_zero(n1.value) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

// lvalue etc
export function is_addressable(n: Node) -> boolean {
    when n.op() is {
        OINDEX => {
            let n = assert_as<&IndexExpr>(n)
            if n.x.type() != nil and n.x.type().is_array() {
                return is_addressable(n.x)
            }
            if n.x.type() != nil and n.x.type().is_string() {
                return false
            }
            {
                return true
            }
        }
        ODEREF | ODOTPTR => {
            return true
        }
        ODOT => {
            let n = assert_as<&SelectorExpr>(n)
            return is_addressable(n.x)
        }
        ONAME => {
            let n = assert_as<&Name>(n)
            if n.class == PFUNC {
                return false
            }
            return true
        }
        OLINKSYMOFFSET => {
            return true
        }
    }
    return false
}

// static_value analyzes n to find the earliest expression that always
// evaluates to the same value as n, which might be from an enclosing
// function.
// For example, given:
// var x int = g()
// func() {
// y := x
// *p = int(y)
// }
// calling StaticValue on the "int(y)" expression returns the outer
// "g()" expression.
// NOTE: StaticValue can return a result with a different type than
// n's type because it can traverse through OCONVNOP operations.
// TODO: consider reapplying OCONVNOP operations to the result. See https://go.dev/cl/676517.
export function static_value(mutable n: Node) -> Node {
    loop {
        when n is {
            &ConvExpr as n1 => {
                if n1.mini_expr.mini_node.op() == OCONVNOP {
                    n = n1.x
                    continue
                }
            }
            &InlinedCallExpr as n1 => {
                if n1.mini_expr.mini_node.op() == OINLCALL {
                    n = n1.single_result()
                    continue
                }
            }
            &ParenExpr as n1 => {
                n = n1.x
                continue
            }
        }
        let n1 = static_value1(n)
        if n1 == nil {
            return n
        }
        n = n1
    }
}

function static_value1(nn: Node) -> Node {
    if nn.op() != ONAME {
        return nil
    }
    let n = (assert_as<&Name>(nn)).canonical()
    if n.class != PAUTO {
        return nil
    }
    let defn = n.defn
    if defn == nil {
        return nil
    }
    let mutable rhs: Node = nil
    label 'find_rhs:
    when defn.op() is {
        OAS => {
            let defn = assert_as<&AssignStmt>(defn)
            rhs = defn.y
        }
        OAS2 => {
            let mutable defn = assert_as<&AssignListStmt>(defn)
            for (i, lhs) in defn.lhs {
                if lhs == n {
                    rhs = defn.rhs[i]
                    break 'find_rhs
                }
            }
            base::fatalf_at(defn.mini_stmt.mini_node.pos(), "%v missing from LHS of %v", n, defn)
        }
        _ => {
            return nil
        }
    }
    if rhs == nil {
        base::fatalf_at(defn.pos(), "RHS is nil: %v", defn)
    }
    if reassigned(n) {
        return nil
    }
    return rhs
}

// reassigned takes an ONAME node, walks the function in which it is
// defined, and returns a boolean indicating whether the name has any
// assignments other than its declaration.
// NB: global variables are always considered to be re-assigned.
// TODO: handle initial declaration not including an assignment and
// followed by a single assignment?
// NOTE: any changes made here should also be made in the corresponding
// code in the ReassignOracle.Init method.
export function reassigned(mutable name: &Name) -> boolean {
    if name.mini_expr.mini_node.op() != ONAME {
        base::fatalf("reassigned %v", name)
    }
    if name.curfn == nil {
        return true
    }
    if name.addrtaken() {
        return true
    }
    let is_name = function(x: Node) -> boolean {
        if x == nil {
            return false
        }
        let (mutable n, ok) = try_as<&Name>(outer_value(x))
        return ok and n.canonical() == name
    }
    let mutable do: (Node) -> boolean = nil
    do = function(n: Node) -> boolean {
        when n.op() is {
            OAS => {
                let n = assert_as<&AssignStmt>(n)
                if is_name(n.x) and n != name.defn {
                    return true
                }
            }
            OAS2 | OAS2_FUNC | OAS2_MAPR | OAS2_DOTTYPE | OAS2_RECV | OSELRECV2 => {
                let n = assert_as<&AssignListStmt>(n)
                for p in n.lhs {
                    if is_name(p) and n != name.defn {
                        return true
                    }
                }
            }
            OASOP => {
                let n = assert_as<&AssignOpStmt>(n)
                if is_name(n.x) {
                    return true
                }
            }
            OADDR => {
                let mutable n = assert_as<&AddrExpr>(n)
                if is_name(n.x) {
                    base::fatalf_at(n.mini_expr.mini_node.pos(), "%v not marked addrtaken", name)
                }
            }
            ORANGE => {
                let n = assert_as<&RangeStmt>(n)
                if is_name(n.key) or is_name(n.value) {
                    return true
                }
            }
            OCLOSURE => {
                let n = assert_as<&ClosureExpr>(n)
                if any_val(n.func, do) {
                    return true
                }
            }
        }
        return false
    }
    return any_val(name.curfn, do)
}

// static_callee_name returns the ONAME/PFUNC for n, if known.
export function static_callee_name(n: Node) -> &Name {
    when n.op() is {
        OMETHEXPR => {
            let n = assert_as<&SelectorExpr>(n)
            return method_expr_name(n)
        }
        ONAME => {
            let n = assert_as<&Name>(n)
            if n.class == PFUNC {
                return n
            }
        }
        OCLOSURE => {
            return (assert_as<&ClosureExpr>(n)).func.nname
        }
    }
    return nil
}

// is_intrinsic_call reports whether the compiler back end will treat the call as an intrinsic operation.
export let is_intrinsic_call = function(_: &CallExpr) -> boolean {
    return false
}

// is_intrinsic_sym reports whether the compiler back end will treat a call to this symbol as an intrinsic operation.
export let is_intrinsic_sym = function(_: &types::Sym) -> boolean {
    return false
}

// same_safe_expr checks whether it is safe to reuse one of l and r
// instead of computing both. SameSafeExpr assumes that l and r are
// used in the same statement or expression. In order for it to be
// safe to reuse l or r, they must:
// - be the same expression
// - not have side-effects (no function calls, no channel ops);
// however, panics are ok
// - not cause inappropriate aliasing; e.g. two string to [byte]
// conversions, must result in two distinct slices
// The handling of OINDEXMAP is subtle. OINDEXMAP can occur both
// as an lvalue (map assignment) and an rvalue (map access). This is
// currently OK, since the only place SameSafeExpr gets used on an
// lvalue expression is for OSLICE and OAPPEND optimizations, and it
// is correct in those settings.
export function same_safe_expr(mutable l: Node, mutable r: Node) -> boolean {
    while l.op() == OCONVNOP {
        l = (assert_as<&ConvExpr>(l)).x
    }
    while r.op() == OCONVNOP {
        r = (assert_as<&ConvExpr>(r)).x
    }
    if l.op() != r.op() or not types::identical(l.type(), r.type()) {
        return false
    }
    when l.op() is {
        ONAME => {
            return l == r
        }
        ODOT | ODOTPTR => {
            let l = assert_as<&SelectorExpr>(l)
            let r = assert_as<&SelectorExpr>(r)
            return l.sel != nil and r.sel != nil and l.sel == r.sel and same_safe_expr(l.x, r.x)
        }
        ODEREF => {
            let l = assert_as<&StarExpr>(l)
            let r = assert_as<&StarExpr>(r)
            return same_safe_expr(l.x, r.x)
        }
        ONOT | OBITNOT | OPLUS | ONEG => {
            let l = assert_as<&UnaryExpr>(l)
            let r = assert_as<&UnaryExpr>(r)
            return same_safe_expr(l.x, r.x)
        }
        OCONV => {
            let mutable l = assert_as<&ConvExpr>(l)
            let r = assert_as<&ConvExpr>(r)
            return types::is_simple[l.mini_expr.type().kind()] and same_safe_expr(l.x, r.x)
        }
        OINDEX | OINDEXMAP => {
            let l = assert_as<&IndexExpr>(l)
            let r = assert_as<&IndexExpr>(r)
            return same_safe_expr(l.x, r.x) and same_safe_expr(l.index, r.index)
        }
        OADD | OSUB | OOR | OXOR | OMUL | OLSH | ORSH | OAND | OANDNOT | ODIV | OMOD => {
            let l = assert_as<&BinaryExpr>(l)
            let r = assert_as<&BinaryExpr>(r)
            return same_safe_expr(l.x, r.x) and same_safe_expr(l.y, r.y)
        }
        OLITERAL => {
            return constant::compare(l.val(), token::EQL, r.val())
        }
        ONIL => {
            return true
        }
    }
    return false
}

// should_check_ptr reports whether pointer checking should be enabled for
// function fn at a given level. See debugHelpFooter for defined
// levels.
export function should_check_ptr(fn: &Func, level: integer) -> boolean {
    return base::debug.checkptr >= level and fn.pragma & NO_CHECK_PTR == 0
}

// should_asan_check_ptr reports whether pointer checking should be enabled for
// function fn when -asan is enabled.
export function should_asan_check_ptr(fn: &Func) -> boolean {
    return base::flag.a_san and fn.pragma & NO_CHECK_PTR == 0
}

// is_reflect_header_data_field reports whether l is an expression p.Data
// where p has type reflect.SliceHeader or reflect.StringHeader.
export function is_reflect_header_data_field(l: Node) -> boolean {
    if l.type() != types::types[types::TUINTPTR] {
        return false
    }
    let mutable tsym: &types::Sym = nil
    when l.op() is {
        ODOT => {
            let l = assert_as<&SelectorExpr>(l)
            tsym = l.x.type().sym()
        }
        ODOTPTR => {
            let l = assert_as<&SelectorExpr>(l)
            tsym = l.x.type().elem().sym()
        }
        _ => {
            return false
        }
    }
    if tsym == nil or l.sym().name != "Data" or tsym.pkg.path != "reflect" {
        return false
    }
    return tsym.name == "SliceHeader" or tsym.name == "StringHeader"
}

export function param_names(mutable ft: &types::Type) -> [Node] {
    let mutable args = ([Node])::with_length(ft.num_params())
    for (i, f) in ft.params() {
        args[i] = assert_as<&Name>(f.nname)
    }
    return args
}

export function recv_param_names(mutable ft: &types::Type) -> [Node] {
    let mutable args = ([Node])::with_length(ft.num_recvs() + ft.num_params())
    for (i, f) in ft.recv_params() {
        args[i] = assert_as<&Name>(f.nname)
    }
    return args
}

// method_sym returns the method symbol representing a method name
// associated with a specific receiver type.
// Method symbols can be used to distinguish the same method appearing
// in different method sets. For example, T.M and (*T).M have distinct
// method symbols.
// The returned symbol will be marked as a function.
export function method_sym(recv: &types::Type, msym: &types::Sym) -> &types::Sym {
    let mutable sym = method_sym_suffix(recv, msym, "")
    sym.set_func(true)
    return sym
}

// method_sym_suffix is like MethodSym, but allows attaching a
// distinguisher suffix. To avoid collisions, the suffix must not
// start with a letter, number, or period.
export function method_sym_suffix(mutable recv: &types::Type, mutable msym: &types::Sym, suffix: string) -> &types::Sym {
    if msym.is_blank() {
        base::fatalf("blank method name")
    }
    let mutable rsym = recv.sym()
    if recv.is_ptr() {
        if rsym != nil {
            base::fatalf("declared pointer receiver type: %v", recv)
        }
        rsym = recv.elem().sym()
    }
    let mutable rpkg = pkgs.go
    if rsym != nil {
        rpkg = rsym.pkg
    }
    let mutable b = bytes::Buffer {}
    if recv.is_ptr() {
        fmt::fprintf(&b, "(%-S)", recv)
    } else {
        fmt::fprintf(&b, "%-S", recv)
    }
    if not msym.is_exported() and msym.pkg != rpkg {
        b.write_string(".")
        b.write_string(msym.pkg.prefix)
    }
    b.write_string(".")
    b.write_string(msym.name)
    b.write_string(suffix)
    return rpkg.lookup_bytes(b.bytes())
}

// lookup_method_selector returns the types.Sym of the selector for a method
// named in local symbol name, as well as the types.Sym of the receiver.
// TODO(prattmic): this does not attempt to handle method suffixes (wrappers).
export function lookup_method_selector(mutable pkg: &types::Pkg, name: string) -> (&types::Sym, &types::Sym, Error) {
    let mutable typ: &types::Sym = nil
    let mutable meth: &types::Sym = nil
    let (mutable type_name, meth_name) = split_type(name)
    if type_name == "" {
        return (nil, nil, fmt::errorf("%s doesn't contain type split", name))
    }
    if type_name.length() > 3 and type_name[..<2] == "(*" and type_name[type_name.length() - 1] == ')' {
        type_name = type_name[2..<type_name.length() - 1]
    }
    typ = pkg.lookup(type_name)
    meth = pkg.selector(meth_name)
    return (typ, meth, nil)
}

// split_type splits a local symbol name into type and method (fn). If this a
// free function, typ == "".
// N.B. closures and methods can be ambiguous (e.g., bar.func1). These cases
// are returned as methods.
function split_type(name: string) -> (string, string) {
    let mutable bracket = 0
    for (i, r) in name {
        if r == '.' and bracket == 0 {
            return (name[..<i], name[i + 1..])
        }
        if r == '[' {
            bracket += 1
        }
        if r == ']' {
            bracket -= 1
        }
    }
    return ("", name)
}

// method_expr_name returns the ONAME representing the method
// referenced by expression n, which must be a method selector,
// method expression, or method value.
export function method_expr_name(n: Node) -> &Name {
    let (name, _) = try_as<&Name>(method_expr_func(n).nname)
    return name
}

// method_expr_func is like MethodExprName, but returns the types.Field instead.
export function method_expr_func(n: Node) -> &types::Field {
    when n.op() is {
        ODOTMETH | OMETHEXPR | OMETHVALUE => {
            return (assert_as<&SelectorExpr>(n)).selection
        }
    }
    base::fatalf("unexpected node: %v (%v)", n, n.op())
    panic("unreachable")
}

// A MoveToHeapExpr takes a slice as input and moves it to the
// heap (by copying the backing store if it is not already
// on the heap).
export struct MoveToHeapExpr {
    mini_expr: MiniExpr,
    export slice: Node,
    export r_type: Node,
    export preserve_capacity: boolean,
}

export function (self_recv: &MoveToHeapExpr).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &MoveToHeapExpr).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &MoveToHeapExpr).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &MoveToHeapExpr).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &MoveToHeapExpr).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &MoveToHeapExpr).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &MoveToHeapExpr).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &MoveToHeapExpr).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &MoveToHeapExpr).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &MoveToHeapExpr).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &MoveToHeapExpr).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &MoveToHeapExpr).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &MoveToHeapExpr).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &MoveToHeapExpr).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &MoveToHeapExpr).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &MoveToHeapExpr).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &MoveToHeapExpr).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &MoveToHeapExpr).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &MoveToHeapExpr).sym() -> &types::Sym {
    return self_recv.mini_expr.mini_node.sym()
}

export function (self_recv: &MoveToHeapExpr).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &MoveToHeapExpr).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &MoveToHeapExpr).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &MoveToHeapExpr).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &MoveToHeapExpr).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &MoveToHeapExpr).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &MoveToHeapExpr).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_move_to_heap_expr(pos: src::XPos, slice: Node) -> &MoveToHeapExpr {
    let mutable n = &MoveToHeapExpr { slice: slice }
    n.mini_expr.mini_node.pos_field = pos
    n.mini_expr.mini_node.op_field = OMOVE2_HEAP
    return n
}

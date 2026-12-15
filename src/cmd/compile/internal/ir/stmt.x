// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ir/stmt.x
module ir

import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import go.constant

// A Decl is a declaration of a const, type, or var. (A declared func is a Func.)
export struct Decl {
    mini_node: MiniNode,
    export x: &Name,
}

export function (self_recv: &Decl).esc() -> uint16 {
    return self_recv.mini_node.esc()
}

export function (self_recv: &Decl).init() -> Nodes {
    return self_recv.mini_node.init()
}

export function (self_recv: &Decl).mark_non_nil() {
    self_recv.mini_node.mark_non_nil()
}

export function (self_recv: &Decl).name() -> &Name {
    return self_recv.mini_node.name()
}

export function (self_recv: &Decl).non_nil() -> boolean {
    return self_recv.mini_node.non_nil()
}

export function (self_recv: &Decl).op() -> Op {
    return self_recv.mini_node.op()
}

export function (self_recv: &Decl).pos() -> src::XPos {
    return self_recv.mini_node.pos()
}

export function (self_recv: &Decl).set_esc(x: uint16) {
    self_recv.mini_node.set_esc(x)
}

export function (self_recv: &Decl).set_pos(x: src::XPos) {
    self_recv.mini_node.set_pos(x)
}

export function (self_recv: &Decl).set_type(p_0: &types::Type) {
    self_recv.mini_node.set_type(p_0)
}

export function (self_recv: &Decl).set_typecheck(x: byte) {
    self_recv.mini_node.set_typecheck(x)
}

export function (self_recv: &Decl).set_val(v: constant::Value) {
    self_recv.mini_node.set_val(v)
}

export function (self_recv: &Decl).set_walked(x: boolean) {
    self_recv.mini_node.set_walked(x)
}

export function (self_recv: &Decl).sym() -> &types::Sym {
    return self_recv.mini_node.sym()
}

export function (self_recv: &Decl).type() -> &types::Type {
    return self_recv.mini_node.type()
}

export function (self_recv: &Decl).typecheck() -> byte {
    return self_recv.mini_node.typecheck()
}

export function (self_recv: &Decl).val() -> constant::Value {
    return self_recv.mini_node.val()
}

export function (self_recv: &Decl).walked() -> boolean {
    return self_recv.mini_node.walked()
}

function (self_recv: &Decl).no(name: string) -> string {
    return self_recv.mini_node.no(name)
}

export function new_decl(pos: src::XPos, op: Op, x: &Name) -> &Decl {
    let mutable n = &Decl { x: x }
    n.mini_node.pos_field = pos
    when op is {
        ODCL => {
            n.mini_node.op_field = op
        }
        _ => {
            panic("invalid Decl op " + op.string())
        }
    }
    return n
}

function (&Decl).is_stmt() {
}

// A Stmt is a Node that can appear as a statement.
// This includes statement-like expressions such as f().
// (It's possible it should include <-c, but that would require
// splitting ORECV out of UnaryExpr, which hasn't yet been
// necessary. Maybe instead we will introduce ExprStmt at
// some point.)
export interface Stmt extends Node {
    private function is_stmt()
    function ptr_init() -> &Nodes
}

// A miniStmt is a miniNode with extra fields common to statements.
struct MiniStmt {
    mini_node: MiniNode,
    init_field: Nodes,
}

export function (self_recv: &MiniStmt).esc() -> uint16 {
    return self_recv.mini_node.esc()
}

export function (self_recv: &MiniStmt).mark_non_nil() {
    self_recv.mini_node.mark_non_nil()
}

export function (self_recv: &MiniStmt).name() -> &Name {
    return self_recv.mini_node.name()
}

export function (self_recv: &MiniStmt).non_nil() -> boolean {
    return self_recv.mini_node.non_nil()
}

export function (self_recv: &MiniStmt).op() -> Op {
    return self_recv.mini_node.op()
}

export function (self_recv: &MiniStmt).pos() -> src::XPos {
    return self_recv.mini_node.pos()
}

export function (self_recv: &MiniStmt).set_esc(x: uint16) {
    self_recv.mini_node.set_esc(x)
}

export function (self_recv: &MiniStmt).set_pos(x: src::XPos) {
    self_recv.mini_node.set_pos(x)
}

export function (self_recv: &MiniStmt).set_type(p_0: &types::Type) {
    self_recv.mini_node.set_type(p_0)
}

export function (self_recv: &MiniStmt).set_typecheck(x: byte) {
    self_recv.mini_node.set_typecheck(x)
}

export function (self_recv: &MiniStmt).set_val(v: constant::Value) {
    self_recv.mini_node.set_val(v)
}

export function (self_recv: &MiniStmt).set_walked(x: boolean) {
    self_recv.mini_node.set_walked(x)
}

export function (self_recv: &MiniStmt).sym() -> &types::Sym {
    return self_recv.mini_node.sym()
}

export function (self_recv: &MiniStmt).type() -> &types::Type {
    return self_recv.mini_node.type()
}

export function (self_recv: &MiniStmt).typecheck() -> byte {
    return self_recv.mini_node.typecheck()
}

export function (self_recv: &MiniStmt).val() -> constant::Value {
    return self_recv.mini_node.val()
}

export function (self_recv: &MiniStmt).walked() -> boolean {
    return self_recv.mini_node.walked()
}

function (self_recv: &MiniStmt).no(name: string) -> string {
    return self_recv.mini_node.no(name)
}

function (&MiniStmt).is_stmt() {
}

export function (n: &MiniStmt).init() -> Nodes {
    return n.init_field
}

export function (mutable n: &MiniStmt).set_init(x: Nodes) {
    n.init_field = x
}

export function (mutable n: &MiniStmt).ptr_init() -> &Nodes {
    return &n.init_field
}

// An AssignListStmt is an assignment statement with
// more than one item on at least one side: Lhs = Rhs.
// If Def is true, the assignment is a :=.
export struct AssignListStmt {
    mini_stmt: MiniStmt,
    export lhs: Nodes,
    export def: boolean,
    export rhs: Nodes,
}

export function (self_recv: &AssignListStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &AssignListStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &AssignListStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &AssignListStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &AssignListStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &AssignListStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &AssignListStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &AssignListStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &AssignListStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &AssignListStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &AssignListStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &AssignListStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &AssignListStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &AssignListStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &AssignListStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &AssignListStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &AssignListStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &AssignListStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &AssignListStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &AssignListStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &AssignListStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &AssignListStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_assign_list_stmt(pos: src::XPos, op: Op, lhs: [Node], rhs: [Node]) -> &AssignListStmt {
    let mutable n = &AssignListStmt {}
    n.mini_stmt.mini_node.pos_field = pos
    n.set_op(op)
    n.lhs = lhs
    n.rhs = rhs
    return n
}

export function (mutable n: &AssignListStmt).set_op(op: Op) {
    when op is {
        OAS2 | OAS2_DOTTYPE | OAS2_FUNC | OAS2_MAPR | OAS2_RECV | OSELRECV2 => {
            n.mini_stmt.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_stmt.mini_node.no("SetOp " + op.string()))
        }
    }
}

// An AssignStmt is a simple assignment statement: X = Y.
// If Def is true, the assignment is a :=.
export struct AssignStmt {
    mini_stmt: MiniStmt,
    export x: Node,
    export def: boolean,
    export y: Node,
}

export function (self_recv: &AssignStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &AssignStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &AssignStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &AssignStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &AssignStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &AssignStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &AssignStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &AssignStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &AssignStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &AssignStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &AssignStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &AssignStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &AssignStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &AssignStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &AssignStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &AssignStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &AssignStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &AssignStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &AssignStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &AssignStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &AssignStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &AssignStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_assign_stmt(pos: src::XPos, x: Node, y: Node) -> &AssignStmt {
    let mutable n = &AssignStmt { x: x, y: y }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OAS
    return n
}

export function (mutable n: &AssignStmt).set_op(op: Op) {
    when op is {
        OAS => {
            n.mini_stmt.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_stmt.mini_node.no("SetOp " + op.string()))
        }
    }
}

// An AssignOpStmt is an AsOp= assignment statement: X AsOp= Y.
export struct AssignOpStmt {
    mini_stmt: MiniStmt,
    export x: Node,
    export as_op: Op,
    export y: Node,
    export inc_dec: boolean,
}

export function (self_recv: &AssignOpStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &AssignOpStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &AssignOpStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &AssignOpStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &AssignOpStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &AssignOpStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &AssignOpStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &AssignOpStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &AssignOpStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &AssignOpStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &AssignOpStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &AssignOpStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &AssignOpStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &AssignOpStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &AssignOpStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &AssignOpStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &AssignOpStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &AssignOpStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &AssignOpStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &AssignOpStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &AssignOpStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &AssignOpStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_assign_op_stmt(pos: src::XPos, as_op: Op, x: Node, y: Node) -> &AssignOpStmt {
    let mutable n = &AssignOpStmt { as_op: as_op, x: x, y: y }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OASOP
    return n
}

// A BlockStmt is a block: { List }.
export struct BlockStmt {
    mini_stmt: MiniStmt,
    export list: Nodes,
}

export function (self_recv: &BlockStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &BlockStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &BlockStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &BlockStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &BlockStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &BlockStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &BlockStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &BlockStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &BlockStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &BlockStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &BlockStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &BlockStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &BlockStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &BlockStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &BlockStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &BlockStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &BlockStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &BlockStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &BlockStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &BlockStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &BlockStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &BlockStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_block_stmt(pos: src::XPos, list: [Node]) -> &BlockStmt {
    let mutable n = &BlockStmt {}
    n.mini_stmt.mini_node.pos_field = pos
    if not pos.is_known() {
        n.mini_stmt.mini_node.pos_field = base::pos
        if list.length() > 0 {
            n.mini_stmt.mini_node.pos_field = list[0].pos()
        }
    }
    n.mini_stmt.mini_node.op_field = OBLOCK
    n.list = list
    return n
}

// A BranchStmt is a break, continue, fallthrough, or goto statement.
export struct BranchStmt {
    mini_stmt: MiniStmt,
    export label: &types::Sym,
}

export function (self_recv: &BranchStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &BranchStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &BranchStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &BranchStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &BranchStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &BranchStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &BranchStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &BranchStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &BranchStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &BranchStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &BranchStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &BranchStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &BranchStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &BranchStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &BranchStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &BranchStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &BranchStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &BranchStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &BranchStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &BranchStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &BranchStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_branch_stmt(pos: src::XPos, op: Op, label: &types::Sym) -> &BranchStmt {
    when op is {
        OBREAK | OCONTINUE | OFALL | OGOTO => {
        }
        _ => {
            panic("NewBranch " + op.string())
        }
    }
    let mutable n = &BranchStmt { label: label }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = op
    return n
}

export function (mutable n: &BranchStmt).set_op(op: Op) {
    when op is {
        OBREAK | OCONTINUE | OFALL | OGOTO => {
            n.mini_stmt.mini_node.op_field = op
        }
        _ => {
            panic(n.mini_stmt.mini_node.no("SetOp " + op.string()))
        }
    }
}

export function (n: &BranchStmt).sym() -> &types::Sym {
    return n.label
}

// A CaseClause is a case statement in a switch or select: case List: Body.
export struct CaseClause {
    mini_stmt: MiniStmt,
    export var: &Name,
    export list: Nodes,
    export r_types: Nodes,
    export body: Nodes,
}

export function (self_recv: &CaseClause).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &CaseClause).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &CaseClause).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &CaseClause).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &CaseClause).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &CaseClause).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &CaseClause).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &CaseClause).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &CaseClause).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &CaseClause).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &CaseClause).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &CaseClause).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &CaseClause).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &CaseClause).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &CaseClause).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &CaseClause).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &CaseClause).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &CaseClause).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &CaseClause).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &CaseClause).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &CaseClause).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &CaseClause).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_case_stmt(pos: src::XPos, list: [Node], body: [Node]) -> &CaseClause {
    let mutable n = &CaseClause { list: list, body: body }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OCASE
    return n
}

export struct CommClause {
    mini_stmt: MiniStmt,
    export comm: Node,
    export body: Nodes,
}

export function (self_recv: &CommClause).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &CommClause).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &CommClause).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &CommClause).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &CommClause).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &CommClause).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &CommClause).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &CommClause).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &CommClause).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &CommClause).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &CommClause).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &CommClause).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &CommClause).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &CommClause).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &CommClause).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &CommClause).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &CommClause).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &CommClause).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &CommClause).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &CommClause).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &CommClause).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &CommClause).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_comm_stmt(pos: src::XPos, comm: Node, body: [Node]) -> &CommClause {
    let mutable n = &CommClause { comm: comm, body: body }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OCASE
    return n
}

// A ForStmt is a non-range for loop: for Init; Cond; Post { Body }
export struct ForStmt {
    mini_stmt: MiniStmt,
    export label: &types::Sym,
    export cond: Node,
    export post: Node,
    export body: Nodes,
    export distinct_vars: boolean,
}

export function (self_recv: &ForStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &ForStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &ForStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &ForStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &ForStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &ForStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &ForStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &ForStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &ForStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &ForStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &ForStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &ForStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &ForStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &ForStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &ForStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &ForStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &ForStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &ForStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &ForStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &ForStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &ForStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &ForStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_for_stmt(pos: src::XPos, init: Node, cond: Node, post: Node, body: [Node], distinct_vars: boolean) -> &ForStmt {
    let mutable n = &ForStmt { cond: cond, post: post }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OFOR
    if init != nil {
        n.mini_stmt.init_field = ([Node]) { init }
    }
    n.body = body
    n.distinct_vars = distinct_vars
    return n
}

// A GoDeferStmt is a go or defer statement: go Call / defer Call.
// The two opcodes use a single syntax because the implementations
// are very similar: both are concerned with saving Call and running it
// in a different context (a separate task or a later time).
export struct GoDeferStmt {
    mini_stmt: MiniStmt,
    export call: Node,
    export defer_at: Expr,
}

export function (self_recv: &GoDeferStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &GoDeferStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &GoDeferStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &GoDeferStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &GoDeferStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &GoDeferStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &GoDeferStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &GoDeferStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &GoDeferStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &GoDeferStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &GoDeferStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &GoDeferStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &GoDeferStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &GoDeferStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &GoDeferStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &GoDeferStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &GoDeferStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &GoDeferStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &GoDeferStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &GoDeferStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &GoDeferStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &GoDeferStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_go_defer_stmt(pos: src::XPos, op: Op, call: Node) -> &GoDeferStmt {
    let mutable n = &GoDeferStmt { call: call }
    n.mini_stmt.mini_node.pos_field = pos
    when op is {
        ODEFER | OGO => {
            n.mini_stmt.mini_node.op_field = op
        }
        _ => {
            panic("NewGoDeferStmt " + op.string())
        }
    }
    return n
}

// An IfStmt is a return statement: if Init; Cond { Body } else { Else }.
export struct IfStmt {
    mini_stmt: MiniStmt,
    export cond: Node,
    export body: Nodes,
    export else: Nodes,
    export likely: boolean,
}

export function (self_recv: &IfStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &IfStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &IfStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &IfStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &IfStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &IfStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &IfStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &IfStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &IfStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &IfStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &IfStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &IfStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &IfStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &IfStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &IfStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &IfStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &IfStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &IfStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &IfStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &IfStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &IfStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &IfStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_if_stmt(pos: src::XPos, cond: Node, body: [Node], els: [Node]) -> &IfStmt {
    let mutable n = &IfStmt { cond: cond }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OIF
    n.body = body
    n.else = els
    return n
}

// A JumpTableStmt is used to implement switches. Its semantics are:
// tmp := jt.Idx
// if tmp == Cases[0] goto Targets[0]
// if tmp == Cases[1] goto Targets[1]
// ...
// if tmp == Cases[n] goto Targets[n]
// Note that a JumpTableStmt is more like a multiway-goto than
// a multiway-if. In particular, the case bodies are just
// labels to jump to, not full Nodes lists.
export struct JumpTableStmt {
    mini_stmt: MiniStmt,
    export idx: Node,
    export cases: [constant::Value],
    export targets: [&types::Sym],
}

export function (self_recv: &JumpTableStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &JumpTableStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &JumpTableStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &JumpTableStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &JumpTableStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &JumpTableStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &JumpTableStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &JumpTableStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &JumpTableStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &JumpTableStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &JumpTableStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &JumpTableStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &JumpTableStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &JumpTableStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &JumpTableStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &JumpTableStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &JumpTableStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &JumpTableStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &JumpTableStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &JumpTableStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &JumpTableStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &JumpTableStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_jump_table_stmt(pos: src::XPos, idx: Node) -> &JumpTableStmt {
    let mutable n = &JumpTableStmt { idx: idx }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OJUMPTABLE
    return n
}

// An InterfaceSwitchStmt is used to implement type switches.
// Its semantics are:
// if RuntimeType implements Descriptor.Cases[0] {
// Case, Itab = 0, itab<RuntimeType, Descriptor.Cases[0]>
// } else if RuntimeType implements Descriptor.Cases[1] {
// Case, Itab = 1, itab<RuntimeType, Descriptor.Cases[1]>
// ...
// } else if RuntimeType implements Descriptor.Cases[N-1] {
// Case, Itab = N-1, itab<RuntimeType, Descriptor.Cases[N-1]>
// } else {
// Case, Itab = cases.length(), nil
// }
// RuntimeType must be a non-nil *runtime._type.
// Hash must be the hash field of RuntimeType (or its copy loaded from an itab).
// Descriptor must represent an abi.InterfaceSwitch global variable.
export struct InterfaceSwitchStmt {
    mini_stmt: MiniStmt,
    export case: Node,
    export itab: Node,
    export runtime_type: Node,
    export hash: Node,
    export descriptor: &obj::LSym,
}

export function (self_recv: &InterfaceSwitchStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &InterfaceSwitchStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &InterfaceSwitchStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &InterfaceSwitchStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &InterfaceSwitchStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &InterfaceSwitchStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &InterfaceSwitchStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &InterfaceSwitchStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &InterfaceSwitchStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &InterfaceSwitchStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &InterfaceSwitchStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &InterfaceSwitchStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &InterfaceSwitchStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &InterfaceSwitchStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &InterfaceSwitchStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &InterfaceSwitchStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &InterfaceSwitchStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &InterfaceSwitchStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &InterfaceSwitchStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &InterfaceSwitchStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &InterfaceSwitchStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &InterfaceSwitchStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_interface_switch_stmt(pos: src::XPos, case_: Node, itab: Node, runtime_type: Node, hash: Node, descriptor: &obj::LSym) -> &InterfaceSwitchStmt {
    let mutable n = &InterfaceSwitchStmt { case: case_, itab: itab, runtime_type: runtime_type, hash: hash, descriptor: descriptor }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OINTERFACESWITCH
    return n
}

// An InlineMarkStmt is a marker placed just before an inlined body.
export struct InlineMarkStmt {
    mini_stmt: MiniStmt,
    export index: int64,
}

export function (self_recv: &InlineMarkStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &InlineMarkStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &InlineMarkStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &InlineMarkStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &InlineMarkStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &InlineMarkStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &InlineMarkStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &InlineMarkStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &InlineMarkStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &InlineMarkStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &InlineMarkStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &InlineMarkStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &InlineMarkStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &InlineMarkStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &InlineMarkStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &InlineMarkStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &InlineMarkStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &InlineMarkStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &InlineMarkStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &InlineMarkStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &InlineMarkStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &InlineMarkStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_inline_mark_stmt(pos: src::XPos, index: int64) -> &InlineMarkStmt {
    let mutable n = &InlineMarkStmt { index: index }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OINLMARK
    return n
}

export function (n: &InlineMarkStmt).offset() -> int64 {
    return n.index
}

export function (mutable n: &InlineMarkStmt).set_offset(x: int64) {
    n.index = x
}

// A LabelStmt is a label statement (just the label, not including the statement it labels).
export struct LabelStmt {
    mini_stmt: MiniStmt,
    export label: &types::Sym,
}

export function (self_recv: &LabelStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &LabelStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &LabelStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &LabelStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &LabelStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &LabelStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &LabelStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &LabelStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &LabelStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &LabelStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &LabelStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &LabelStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &LabelStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &LabelStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &LabelStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &LabelStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &LabelStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &LabelStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &LabelStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &LabelStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &LabelStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_label_stmt(pos: src::XPos, label: &types::Sym) -> &LabelStmt {
    let mutable n = &LabelStmt { label: label }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OLABEL
    return n
}

export function (n: &LabelStmt).sym() -> &types::Sym {
    return n.label
}

// A RangeStmt is a range loop: for Key, Value = range X { Body }
export struct RangeStmt {
    mini_stmt: MiniStmt,
    export label: &types::Sym,
    export def: boolean,
    export x: Node,
    export r_type: Node `mknode:"-"`,
    export key: Node,
    export value: Node,
    export body: Nodes,
    export distinct_vars: boolean,
    export prealloc: &Name,
    export key_type_word: Node `mknode:"-"`,
    export key_src_r_type: Node `mknode:"-"`,
    export value_type_word: Node `mknode:"-"`,
    export value_src_r_type: Node `mknode:"-"`,
}

export function (self_recv: &RangeStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &RangeStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &RangeStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &RangeStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &RangeStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &RangeStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &RangeStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &RangeStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &RangeStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &RangeStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &RangeStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &RangeStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &RangeStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &RangeStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &RangeStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &RangeStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &RangeStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &RangeStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &RangeStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &RangeStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &RangeStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &RangeStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_range_stmt(pos: src::XPos, key: Node, value: Node, x: Node, body: [Node], distinct_vars: boolean) -> &RangeStmt {
    let mutable n = &RangeStmt { x: x, key: key, value: value }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = ORANGE
    n.body = body
    n.distinct_vars = distinct_vars
    return n
}

// A ReturnStmt is a return statement.
export struct ReturnStmt {
    mini_stmt: MiniStmt,
    export results: Nodes,
}

export function (self_recv: &ReturnStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &ReturnStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &ReturnStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &ReturnStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &ReturnStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &ReturnStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &ReturnStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &ReturnStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &ReturnStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &ReturnStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &ReturnStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &ReturnStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &ReturnStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &ReturnStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &ReturnStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &ReturnStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &ReturnStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &ReturnStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &ReturnStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &ReturnStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &ReturnStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &ReturnStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_return_stmt(pos: src::XPos, results: [Node]) -> &ReturnStmt {
    let mutable n = &ReturnStmt {}
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = ORETURN
    n.results = results
    return n
}

// A SelectStmt is a block: { Cases }.
export struct SelectStmt {
    mini_stmt: MiniStmt,
    export label: &types::Sym,
    export cases: [&CommClause],
    export compiled: Nodes,
}

export function (self_recv: &SelectStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &SelectStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &SelectStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &SelectStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &SelectStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &SelectStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &SelectStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &SelectStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &SelectStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &SelectStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &SelectStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &SelectStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &SelectStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &SelectStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &SelectStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &SelectStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &SelectStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &SelectStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &SelectStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &SelectStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &SelectStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &SelectStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_select_stmt(pos: src::XPos, cases: [&CommClause]) -> &SelectStmt {
    let mutable n = &SelectStmt { cases: cases }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OSELECT
    return n
}

// A SendStmt is a send statement: X <- Y.
export struct SendStmt {
    mini_stmt: MiniStmt,
    export chan: Node,
    export value: Node,
}

export function (self_recv: &SendStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &SendStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &SendStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &SendStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &SendStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &SendStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &SendStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &SendStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &SendStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &SendStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &SendStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &SendStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &SendStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &SendStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &SendStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &SendStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &SendStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &SendStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &SendStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &SendStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &SendStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &SendStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_send_stmt(pos: src::XPos, ch: Node, value: Node) -> &SendStmt {
    let mutable n = &SendStmt { chan: ch, value: value }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OSEND
    return n
}

// A SwitchStmt is a switch statement: switch Init; Tag { Cases }.
export struct SwitchStmt {
    mini_stmt: MiniStmt,
    export tag: Node,
    export cases: [&CaseClause],
    export label: &types::Sym,
    export compiled: Nodes,
}

export function (self_recv: &SwitchStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &SwitchStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &SwitchStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &SwitchStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &SwitchStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &SwitchStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &SwitchStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &SwitchStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &SwitchStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &SwitchStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &SwitchStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &SwitchStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &SwitchStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &SwitchStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &SwitchStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &SwitchStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &SwitchStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &SwitchStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &SwitchStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &SwitchStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &SwitchStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &SwitchStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_switch_stmt(pos: src::XPos, tag: Node, cases: [&CaseClause]) -> &SwitchStmt {
    let mutable n = &SwitchStmt { tag: tag, cases: cases }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OSWITCH
    return n
}

// A TailCallStmt is a tail call statement, which is used for back-end
// code generation to jump directly to another function entirely.
export struct TailCallStmt {
    mini_stmt: MiniStmt,
    export call: &CallExpr,
}

export function (self_recv: &TailCallStmt).esc() -> uint16 {
    return self_recv.mini_stmt.mini_node.esc()
}

export function (self_recv: &TailCallStmt).init() -> Nodes {
    return self_recv.mini_stmt.init()
}

export function (self_recv: &TailCallStmt).mark_non_nil() {
    self_recv.mini_stmt.mini_node.mark_non_nil()
}

export function (self_recv: &TailCallStmt).name() -> &Name {
    return self_recv.mini_stmt.mini_node.name()
}

export function (self_recv: &TailCallStmt).non_nil() -> boolean {
    return self_recv.mini_stmt.mini_node.non_nil()
}

export function (self_recv: &TailCallStmt).op() -> Op {
    return self_recv.mini_stmt.mini_node.op()
}

export function (self_recv: &TailCallStmt).pos() -> src::XPos {
    return self_recv.mini_stmt.mini_node.pos()
}

export function (self_recv: &TailCallStmt).ptr_init() -> &Nodes {
    return self_recv.mini_stmt.ptr_init()
}

export function (self_recv: &TailCallStmt).set_esc(x: uint16) {
    self_recv.mini_stmt.mini_node.set_esc(x)
}

export function (self_recv: &TailCallStmt).set_init(x: Nodes) {
    self_recv.mini_stmt.set_init(x)
}

export function (self_recv: &TailCallStmt).set_pos(x: src::XPos) {
    self_recv.mini_stmt.mini_node.set_pos(x)
}

export function (self_recv: &TailCallStmt).set_type(p_0: &types::Type) {
    self_recv.mini_stmt.mini_node.set_type(p_0)
}

export function (self_recv: &TailCallStmt).set_typecheck(x: byte) {
    self_recv.mini_stmt.mini_node.set_typecheck(x)
}

export function (self_recv: &TailCallStmt).set_val(v: constant::Value) {
    self_recv.mini_stmt.mini_node.set_val(v)
}

export function (self_recv: &TailCallStmt).set_walked(x: boolean) {
    self_recv.mini_stmt.mini_node.set_walked(x)
}

export function (self_recv: &TailCallStmt).sym() -> &types::Sym {
    return self_recv.mini_stmt.mini_node.sym()
}

export function (self_recv: &TailCallStmt).type() -> &types::Type {
    return self_recv.mini_stmt.mini_node.type()
}

export function (self_recv: &TailCallStmt).typecheck() -> byte {
    return self_recv.mini_stmt.mini_node.typecheck()
}

export function (self_recv: &TailCallStmt).val() -> constant::Value {
    return self_recv.mini_stmt.mini_node.val()
}

export function (self_recv: &TailCallStmt).walked() -> boolean {
    return self_recv.mini_stmt.mini_node.walked()
}

function (self_recv: &TailCallStmt).is_stmt() {
    self_recv.mini_stmt.is_stmt()
}

function (self_recv: &TailCallStmt).no(name: string) -> string {
    return self_recv.mini_stmt.mini_node.no(name)
}

export function new_tail_call_stmt(pos: src::XPos, call: &CallExpr) -> &TailCallStmt {
    let mutable n = &TailCallStmt { call: call }
    n.mini_stmt.mini_node.pos_field = pos
    n.mini_stmt.mini_node.op_field = OTAILCALL
    return n
}

// A TypeSwitchGuard is the [Name :=] X.(type) in a type switch.
export struct TypeSwitchGuard {
    mini_node: MiniNode,
    export tag: &Ident,
    export x: Node,
    export used: boolean,
}

export function (self_recv: &TypeSwitchGuard).esc() -> uint16 {
    return self_recv.mini_node.esc()
}

export function (self_recv: &TypeSwitchGuard).init() -> Nodes {
    return self_recv.mini_node.init()
}

export function (self_recv: &TypeSwitchGuard).mark_non_nil() {
    self_recv.mini_node.mark_non_nil()
}

export function (self_recv: &TypeSwitchGuard).name() -> &Name {
    return self_recv.mini_node.name()
}

export function (self_recv: &TypeSwitchGuard).non_nil() -> boolean {
    return self_recv.mini_node.non_nil()
}

export function (self_recv: &TypeSwitchGuard).op() -> Op {
    return self_recv.mini_node.op()
}

export function (self_recv: &TypeSwitchGuard).pos() -> src::XPos {
    return self_recv.mini_node.pos()
}

export function (self_recv: &TypeSwitchGuard).set_esc(x: uint16) {
    self_recv.mini_node.set_esc(x)
}

export function (self_recv: &TypeSwitchGuard).set_pos(x: src::XPos) {
    self_recv.mini_node.set_pos(x)
}

export function (self_recv: &TypeSwitchGuard).set_type(p_0: &types::Type) {
    self_recv.mini_node.set_type(p_0)
}

export function (self_recv: &TypeSwitchGuard).set_typecheck(x: byte) {
    self_recv.mini_node.set_typecheck(x)
}

export function (self_recv: &TypeSwitchGuard).set_val(v: constant::Value) {
    self_recv.mini_node.set_val(v)
}

export function (self_recv: &TypeSwitchGuard).set_walked(x: boolean) {
    self_recv.mini_node.set_walked(x)
}

export function (self_recv: &TypeSwitchGuard).sym() -> &types::Sym {
    return self_recv.mini_node.sym()
}

export function (self_recv: &TypeSwitchGuard).type() -> &types::Type {
    return self_recv.mini_node.type()
}

export function (self_recv: &TypeSwitchGuard).typecheck() -> byte {
    return self_recv.mini_node.typecheck()
}

export function (self_recv: &TypeSwitchGuard).val() -> constant::Value {
    return self_recv.mini_node.val()
}

export function (self_recv: &TypeSwitchGuard).walked() -> boolean {
    return self_recv.mini_node.walked()
}

function (self_recv: &TypeSwitchGuard).no(name: string) -> string {
    return self_recv.mini_node.no(name)
}

export function new_type_switch_guard(pos: src::XPos, tag: &Ident, x: Node) -> &TypeSwitchGuard {
    let mutable n = &TypeSwitchGuard { tag: tag, x: x }
    n.mini_node.pos_field = pos
    n.mini_node.op_field = OTYPESW
    return n
}

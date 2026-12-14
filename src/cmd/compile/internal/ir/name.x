// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/name.go
module ir

import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import fmt
import go.constant

// An Ident is an identifier, possibly qualified.
export struct Ident {
    mini_expr: MiniExpr,
    sym_field: &types::Sym,
}

export function (self_recv: &Ident).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &Ident).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &Ident).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &Ident).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &Ident).name() -> &Name {
    return self_recv.mini_expr.mini_node.name()
}

export function (self_recv: &Ident).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &Ident).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &Ident).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &Ident).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &Ident).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &Ident).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &Ident).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &Ident).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &Ident).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &Ident).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &Ident).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &Ident).set_val(v: constant::Value) {
    self_recv.mini_expr.mini_node.set_val(v)
}

export function (self_recv: &Ident).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &Ident).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &Ident).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &Ident).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &Ident).val() -> constant::Value {
    return self_recv.mini_expr.mini_node.val()
}

export function (self_recv: &Ident).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &Ident).is_expr() {
    self_recv.mini_expr.is_expr()
}

function (self_recv: &Ident).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

export function new_ident(pos: src::XPos, sym: &types::Sym) -> &Ident {
    let mutable n = &Ident {}
    n.mini_expr.mini_node.op_field = ONONAME
    n.mini_expr.mini_node.pos_field = pos
    n.sym_field = sym
    return n
}

export function (n: &Ident).sym() -> &types::Sym {
    return n.sym_field
}

// Name holds Node fields used only by named nodes (ONAME, OTYPE, some OLITERAL).
export struct Name {
    mini_expr: MiniExpr,
    export builtin_op: Op,
    export class: Class,
    pragma_field: PragmaFlag,
    flags: Bitset16,
    export dict_index: uint16,
    sym_field: &types::Sym,
    export func: &Func,
    export offset_: int64,
    val_field: constant::Value,
    export opt: any,
    export embed: &[Embed],
    export defn: Node,
    export curfn: &Func,
    export heapaddr: &Name,
    export outer: &Name,
}

export function (self_recv: &Name).bounded() -> boolean {
    return self_recv.mini_expr.bounded()
}

export function (self_recv: &Name).esc() -> uint16 {
    return self_recv.mini_expr.mini_node.esc()
}

export function (self_recv: &Name).init() -> Nodes {
    return self_recv.mini_expr.init()
}

export function (self_recv: &Name).mark_non_nil() {
    self_recv.mini_expr.mark_non_nil()
}

export function (self_recv: &Name).non_nil() -> boolean {
    return self_recv.mini_expr.non_nil()
}

export function (self_recv: &Name).op() -> Op {
    return self_recv.mini_expr.mini_node.op()
}

export function (self_recv: &Name).pos() -> src::XPos {
    return self_recv.mini_expr.mini_node.pos()
}

export function (self_recv: &Name).ptr_init() -> &Nodes {
    return self_recv.mini_expr.ptr_init()
}

export function (self_recv: &Name).set_bounded(b: boolean) {
    self_recv.mini_expr.set_bounded(b)
}

export function (self_recv: &Name).set_esc(x: uint16) {
    self_recv.mini_expr.mini_node.set_esc(x)
}

export function (self_recv: &Name).set_init(x: Nodes) {
    self_recv.mini_expr.set_init(x)
}

export function (self_recv: &Name).set_pos(x: src::XPos) {
    self_recv.mini_expr.mini_node.set_pos(x)
}

export function (self_recv: &Name).set_transient(b: boolean) {
    self_recv.mini_expr.set_transient(b)
}

export function (self_recv: &Name).set_type(x: &types::Type) {
    self_recv.mini_expr.set_type(x)
}

export function (self_recv: &Name).set_typecheck(x: byte) {
    self_recv.mini_expr.mini_node.set_typecheck(x)
}

export function (self_recv: &Name).set_walked(x: boolean) {
    self_recv.mini_expr.mini_node.set_walked(x)
}

export function (self_recv: &Name).transient() -> boolean {
    return self_recv.mini_expr.transient()
}

export function (self_recv: &Name).type() -> &types::Type {
    return self_recv.mini_expr.type()
}

export function (self_recv: &Name).typecheck() -> byte {
    return self_recv.mini_expr.mini_node.typecheck()
}

export function (self_recv: &Name).walked() -> boolean {
    return self_recv.mini_expr.mini_node.walked()
}

function (self_recv: &Name).no(name: string) -> string {
    return self_recv.mini_expr.mini_node.no(name)
}

function (n: &Name).is_expr() {
}

function (mutable n: &Name).copy() -> Node {
    panic(n.mini_expr.mini_node.no("copy"))
}

function (n: &Name).do_children(do: (Node) -> boolean) -> boolean {
    return false
}

function (n: &Name).do_children_with_hidden(do: (Node) -> boolean) -> boolean {
    return false
}

function (n: &Name).edit_children(edit: (Node) -> Node) {
}

function (n: &Name).edit_children_with_hidden(edit: (Node) -> Node) {
}

// Name.record_frame_offset records the frame offset for the name.
// It is used by package types when laying out function arguments.
export function (mutable n: &Name).record_frame_offset(offset: int64) {
    n.set_frame_offset(offset)
}

// new_name_at returns a new ONAME Node associated with symbol s at position pos.
// The caller is responsible for setting Curfn.
export function new_name_at(pos: src::XPos, sym: &types::Sym, typ: &types::Type) -> &Name {
    if sym == nil {
        base::fatalf("NewNameAt nil")
    }
    let mutable n = new_name_at_inner(pos, ONAME, sym)
    if typ != nil {
        n.mini_expr.set_type(typ)
        n.mini_expr.mini_node.set_typecheck(1)
    }
    return n
}

// new_builtin returns a new Name representing a builtin function,
// either predeclared or from package unsafe.
export function new_builtin(mutable sym: &types::Sym, op: Op) -> &Name {
    let mutable n = new_name_at_inner(src::no_x_pos, ONAME, sym)
    n.builtin_op = op
    n.mini_expr.mini_node.set_typecheck(1)
    sym.def = n
    return n
}

// Func.new_local returns a new function-local variable with the given name and type.
export function (mutable fn: &Func).new_local(pos: src::XPos, sym: &types::Sym, typ: &types::Type) -> &Name {
    if fn.dcl == nil {
        base::fatalf_at(pos, "must call DeclParams on %v first", fn)
    }
    let mutable n = new_name_at(pos, sym, typ)
    n.class = PAUTO
    n.curfn = fn
    fn.dcl = fn.dcl.appending(n)
    return n
}

// new_decl_name_at returns a new Name associated with symbol s at position pos.
// The caller is responsible for setting Curfn.
export function new_decl_name_at(pos: src::XPos, op: Op, sym: &types::Sym) -> &Name {
    if sym == nil {
        base::fatalf("NewDeclNameAt nil")
    }
    when op is {
        ONAME | OTYPE | OLITERAL => {
        }
        _ => {
            base::fatalf("NewDeclNameAt op %v", op)
        }
    }
    return new_name_at_inner(pos, op, sym)
}

// new_const_at returns a new OLITERAL Node associated with symbol s at position pos.
export function new_const_at(pos: src::XPos, sym: &types::Sym, typ: &types::Type, val: constant::Value) -> &Name {
    if sym == nil {
        base::fatalf("NewConstAt nil")
    }
    let mutable n = new_name_at_inner(pos, OLITERAL, sym)
    n.mini_expr.set_type(typ)
    n.mini_expr.mini_node.set_typecheck(1)
    n.set_val(val)
    return n
}

// new_name_at_inner is like NewNameAt but allows sym == nil.
function new_name_at_inner(pos: src::XPos, op: Op, sym: &types::Sym) -> &Name {
    let mutable n = &Name {}
    n.mini_expr.mini_node.op_field = op
    n.mini_expr.mini_node.pos_field = pos
    n.sym_field = sym
    return n
}

export function (n: &Name).name() -> &Name {
    return n
}

export function (n: &Name).sym() -> &types::Sym {
    return n.sym_field
}

export function (mutable n: &Name).set_sym(x: &types::Sym) {
    n.sym_field = x
}

export function (n: &Name).sub_op() -> Op {
    return n.builtin_op
}

export function (mutable n: &Name).set_sub_op(x: Op) {
    n.builtin_op = x
}

export function (mutable n: &Name).set_func(x: &Func) {
    n.func = x
}

export function (n: &Name).frame_offset() -> int64 {
    return n.offset_
}

export function (mutable n: &Name).set_frame_offset(x: int64) {
    n.offset_ = x
}

export function (mutable n: &Name).linksym() -> &obj::LSym {
    return n.sym_field.linksym()
}

export function (mutable n: &Name).linksym_abi(abi: obj::ABI) -> &obj::LSym {
    return n.sym_field.linksym_abi(abi)
}

export function (&Name).can_be_ntype() {
}

export function (&Name).can_be_an_ssa_sym() {
}

export function (&Name).can_be_an_ssa_aux() {
}

// Name.diag_name returns the symbol name for diagnostics.
// XXX should it be part of the formatter?
export function (mutable n: &Name).diag_name() -> string {
    return obj::trim_inline_hash(fmt::sprint(n.sym()))
}

// Name.pragma returns the PragmaFlag for p, which must be for an OTYPE.
export function (n: &Name).pragma() -> PragmaFlag {
    return n.pragma_field
}

// Name.set_pragma sets the PragmaFlag for p, which must be for an OTYPE.
export function (mutable n: &Name).set_pragma(flag: PragmaFlag) {
    n.pragma_field = flag
}

// Name.alias reports whether p, which must be for an OTYPE, is a type alias.
export function (n: &Name).alias() -> boolean {
    return n.flags & NAME_ALIAS != 0
}

// Name.set_alias sets whether p, which must be for an OTYPE, is a type alias.
export function (mutable n: &Name).set_alias(alias: boolean) {
    n.flags.set(NAME_ALIAS, alias)
}

const NAME_READONLY = 1

const NAME_BYVAL = 2

const NAME_NEEDZERO = 4

const NAME_AUTO_TEMP = 8

const NAME_USED = 16

const NAME_IS_CLOSURE_VAR = 32

const NAME_IS_OUTPUT_PARAM_HEAP_ADDR = 64

const NAME_IS_OUTPUT_PARAM_IN_REGISTERS = 128

const NAME_ADDRTAKEN = 256

const NAME_INL_FORMAL = 512

const NAME_INL_LOCAL = 1024

const NAME_OPEN_DEFER_SLOT = 2048

const NAME_LIBFUZZER8_BIT_COUNTER = 4096

const NAME_COVERAGE_AUX_VAR = 8192

const NAME_ALIAS = 16384

const NAME_NON_MERGEABLE = 32768

export function (n: &Name).readonly() -> boolean {
    return n.flags & NAME_READONLY != 0
}

export function (n: &Name).needzero() -> boolean {
    return n.flags & NAME_NEEDZERO != 0
}

export function (n: &Name).auto_temp() -> boolean {
    return n.flags & NAME_AUTO_TEMP != 0
}

export function (n: &Name).used() -> boolean {
    return n.flags & NAME_USED != 0
}

export function (n: &Name).is_closure_var() -> boolean {
    return n.flags & NAME_IS_CLOSURE_VAR != 0
}

export function (n: &Name).is_output_param_heap_addr() -> boolean {
    return n.flags & NAME_IS_OUTPUT_PARAM_HEAP_ADDR != 0
}

export function (n: &Name).is_output_param_in_registers() -> boolean {
    return n.flags & NAME_IS_OUTPUT_PARAM_IN_REGISTERS != 0
}

export function (n: &Name).addrtaken() -> boolean {
    return n.flags & NAME_ADDRTAKEN != 0
}

export function (n: &Name).inl_formal() -> boolean {
    return n.flags & NAME_INL_FORMAL != 0
}

export function (n: &Name).inl_local() -> boolean {
    return n.flags & NAME_INL_LOCAL != 0
}

export function (n: &Name).open_defer_slot() -> boolean {
    return n.flags & NAME_OPEN_DEFER_SLOT != 0
}

export function (n: &Name).libfuzzer8_bit_counter() -> boolean {
    return n.flags & NAME_LIBFUZZER8_BIT_COUNTER != 0
}

export function (n: &Name).coverage_aux_var() -> boolean {
    return n.flags & NAME_COVERAGE_AUX_VAR != 0
}

export function (n: &Name).non_mergeable() -> boolean {
    return n.flags & NAME_NON_MERGEABLE != 0
}

function (mutable n: &Name).set_readonly(b: boolean) {
    n.flags.set(NAME_READONLY, b)
}

export function (mutable n: &Name).set_needzero(b: boolean) {
    n.flags.set(NAME_NEEDZERO, b)
}

export function (mutable n: &Name).set_auto_temp(b: boolean) {
    n.flags.set(NAME_AUTO_TEMP, b)
}

export function (mutable n: &Name).set_used(b: boolean) {
    n.flags.set(NAME_USED, b)
}

export function (mutable n: &Name).set_is_closure_var(b: boolean) {
    n.flags.set(NAME_IS_CLOSURE_VAR, b)
}

export function (mutable n: &Name).set_is_output_param_heap_addr(b: boolean) {
    n.flags.set(NAME_IS_OUTPUT_PARAM_HEAP_ADDR, b)
}

export function (mutable n: &Name).set_is_output_param_in_registers(b: boolean) {
    n.flags.set(NAME_IS_OUTPUT_PARAM_IN_REGISTERS, b)
}

export function (mutable n: &Name).set_addrtaken(b: boolean) {
    n.flags.set(NAME_ADDRTAKEN, b)
}

export function (mutable n: &Name).set_inl_formal(b: boolean) {
    n.flags.set(NAME_INL_FORMAL, b)
}

export function (mutable n: &Name).set_inl_local(b: boolean) {
    n.flags.set(NAME_INL_LOCAL, b)
}

export function (mutable n: &Name).set_open_defer_slot(b: boolean) {
    n.flags.set(NAME_OPEN_DEFER_SLOT, b)
}

export function (mutable n: &Name).set_libfuzzer8_bit_counter(b: boolean) {
    n.flags.set(NAME_LIBFUZZER8_BIT_COUNTER, b)
}

export function (mutable n: &Name).set_coverage_aux_var(b: boolean) {
    n.flags.set(NAME_COVERAGE_AUX_VAR, b)
}

export function (mutable n: &Name).set_non_mergeable(b: boolean) {
    n.flags.set(NAME_NON_MERGEABLE, b)
}

// Name.on_stack reports whether variable n may reside on the stack.
export function (mutable n: &Name).on_stack() -> boolean {
    if n.mini_expr.mini_node.op() == ONAME {
        when n.class is {
            PPARAM | PPARAMOUT | PAUTO => {
                return n.mini_expr.mini_node.esc() != ESC_HEAP
            }
            PEXTERN | PAUTOHEAP => {
                return false
            }
        }
    }
    panic(fmt::sprintf("%v: not a variable: %v", base::fmt_pos(n.mini_expr.mini_node.pos()), n))
}

// Name.mark_readonly indicates that n is an ONAME with readonly contents.
export function (mutable n: &Name).mark_readonly() {
    if n.mini_expr.mini_node.op() != ONAME {
        base::fatalf("Node.MarkReadonly %v", n.mini_expr.mini_node.op())
    }
    n.set_readonly(true)
    n.linksym().type = objabi::SRODATA
}

// Name.val returns the constant.Value for the node.
export function (n: &Name).val() -> constant::Value {
    if n.val_field == nil {
        return constant::make_unknown()
    }
    return n.val_field
}

// Name.set_val sets the constant.Value for the node.
export function (mutable n: &Name).set_val(v: constant::Value) {
    if n.mini_expr.mini_node.op_field != OLITERAL {
        panic(n.mini_expr.mini_node.no("SetVal"))
    }
    assert_valid_type_for_const(n.mini_expr.type(), v)
    n.val_field = v
}

// Name.canonical returns the logical declaration that n represents. If n
// is a closure variable, then Canonical returns the original Name as
// it appears in the function that immediately contains the
// declaration. Otherwise, Canonical simply returns n itself.
export function (mutable n: &Name).canonical() -> &Name {
    if n.is_closure_var() and n.defn != nil {
        n = assert_as<&Name>(n.defn)
    }
    return n
}

export function (mutable n: &Name).set_byval(b: boolean) {
    if n.canonical() != n {
        base::fatalf("SetByval called on non-canonical variable: %v", n)
    }
    n.flags.set(NAME_BYVAL, b)
}

export function (mutable n: &Name).byval() -> boolean {
    return n.canonical().flags & NAME_BYVAL != 0
}

// new_closure_var returns a new closure variable for fn to refer to
// outer variable n.
export function new_closure_var(pos: src::XPos, mutable fn: &Func, mutable n: &Name) -> &Name {
    when n.class is {
        PAUTO | PPARAM | PPARAMOUT | PAUTOHEAP => {
        }
        _ => {
            base::fatalf("NewClosureVar: %+v", n)
        }
    }
    let mutable c = new_name_at(pos, n.sym(), n.mini_expr.type())
    c.curfn = fn
    c.class = PAUTOHEAP
    c.set_is_closure_var(true)
    c.defn = n.canonical()
    c.outer = n
    fn.closure_vars = fn.closure_vars.appending(c)
    return c
}

// new_hidden_param returns a new hidden parameter for fn with the given
// name and type.
export function new_hidden_param(pos: src::XPos, mutable fn: &Func, sym: &types::Sym, typ: &types::Type) -> &Name {
    if fn.o_closure != nil {
        base::fatalf_at(fn.mini_node.pos(), "cannot add hidden parameters to closures")
    }
    fn.set_needctxt(true)
    let mutable fake = new_name_at(pos, sym, typ)
    fake.class = PPARAM
    fake.set_byval(true)
    return new_closure_var(pos, fn, fake)
}

// same_source reports whether two nodes refer to the same source
// element.
// It exists to help incrementally migrate the compiler towards
// allowing the introduction of IdentExpr (#42990). Once we have
// IdentExpr, it will no longer be safe to directly compare Node
// values to tell if they refer to the same Name. Instead, code will
// need to explicitly get references to the underlying Name object(s),
// and compare those instead.
// It will still be safe to compare Nodes directly for checking if two
// nodes are syntactically the same. The SameSource function exists to
// indicate code that intentionally compares Nodes for syntactic
// equality as opposed to code that has yet to be updated in
// preparation for IdentExpr.
export function same_source(n1: Node, n2: Node) -> boolean {
    return n1 == n2
}

// uses reports whether expression x is a (direct) use of the given
// variable.
export function uses(x: Node, mutable v: &Name) -> boolean {
    if v == nil or v.mini_expr.mini_node.op() != ONAME {
        base::fatalf("RefersTo bad Name: %v", v)
    }
    return x.op() == ONAME and x.name() == v
}

// declared_by reports whether expression x refers (directly) to a
// variable that was declared by the given statement.
export function declared_by(x: Node, stmt: Node) -> boolean {
    if stmt == nil {
        base::fatalf("DeclaredBy nil")
    }
    return x.op() == ONAME and same_source(x.name().defn, stmt)
}

// The Class of a variable/function describes the "storage class"
// of a variable or function. During parsing, storage classes are
// called declaration contexts.
export type Class = uint8

export const PXXX: Class = 0

export const PEXTERN: Class = 1

export const PAUTO: Class = 2

export const PAUTOHEAP: Class = 3

export const PPARAM: Class = 4

export const PPARAMOUT: Class = 5

export const PTYPEPARAM: Class = 6

export const PFUNC: Class = 7

export struct Embed {
    export pos: src::XPos,
    export patterns: [string],
}

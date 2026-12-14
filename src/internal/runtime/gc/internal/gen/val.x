// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/internal/gen/val.go
module gen

import sync
import io
import unsafe as _

export interface Value {
    private function kind() -> &Kind
    private function get_op() -> &Op
}

export interface Word extends Value {
    private function is_word()
}

// Wrap is an unfortunate necessity so that we can pass Value types around as
// values (not pointers), but still have generic functions that can construct a
// new Value. Ideally we would just have a method on Value to initialize its op,
// but that needs to have a non-pointer receiver to satisfy the interface and
// then it can't mutate the Value.
interface Wrap<T: Value> extends Value {
    private function wrap(x: &Op) -> T
}

struct Kind {
    typ: string,
    reg: RegClass,
}

struct Void {
    val_any: ValAny,
}

export function (self_recv: Void).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: Void).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: Void).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &Void).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: Void).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

//go:linkname void_kind internal/runtime/gc/internal/gen.voidKind
let void_kind = &Kind { typ: "void", reg: REG_CLASS_NONE }

function (Void).kind() -> &Kind {
    return void_kind
}

export struct Ptr<T: Value> {
    val_gp: ValGP,
}

export function (self_recv: Ptr<T>).string() -> string {
    return self_recv.val_gp.val_any.op.string()
}

function (self_recv: Ptr<T>).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_gp.val_any.op.equal_no_name(o2)
}

function (self_recv: Ptr<T>).get_op() -> &Op {
    return self_recv.val_gp.val_any.get_op()
}

function (self_recv: &Ptr<T>).init_op(x: &Op) {
    self_recv.val_gp.val_any.init_op(x)
}

function (self_recv: Ptr<T>).is_word() {
    self_recv.val_gp.is_word()
}

function (self_recv: Ptr<T>).write(w: io::Writer) {
    self_recv.val_gp.val_any.op.write(w)
}

//go:linkname ptr_kinds internal/runtime/gc/internal/gen.ptrKinds
let mutable ptr_kinds = sync::Map {}

function (Ptr<T>).kind() -> &Kind {
    let x: T = T::zero()
    let xk = x.kind()
    let (mutable pk, ok) = ptr_kinds.load(xk)
    if not ok {
        let k = &Kind { typ: "Ptr[" + x.kind().typ + "]", reg: REG_CLASS_GP }
        (pk, _) = ptr_kinds.load_or_store(xk, k)
    }
    return assert_as<&Kind>(pk)
}

function (Ptr<T>).wrap(x: &Op) -> Ptr<T> {
    let mutable y = Ptr<T> {}
    y.val_gp.val_any.init_op(x)
    return y
}

export function (x: Ptr<T>).add_const(mutable off: integer) -> Ptr<T> {
    let mutable y = Ptr<T> {}
    let mutable base = x.val_gp.val_any.op
    while base.op == "addConst" {
        off += assert_as<integer>(base.args[1].c)
        base = base.args[0]
    }
    y.val_gp.val_any.init_op(&Op { op: "addConst", kind: y.kind(), args: [base, imm(off)] })
    return y
}

export function deref<W: Wrap<T>, T: Value>(ptr: Ptr<W>) -> T {
    let mutable off: integer = 0
    let mutable base = ptr.val_gp.val_any.op
    while base.op == "addConst" {
        off += assert_as<integer>(base.args[1].c)
        base = base.args[0]
    }
    let y: W = W::zero()
    return y.wrap(&Op { op: "deref", kind: y.kind(), args: [base], c: off })
}

export struct Array<T: Value> {
    val_any: ValAny,
}

export function (self_recv: Array<T>).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: Array<T>).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: Array<T>).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &Array<T>).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: Array<T>).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

export function const_array<T: Value>(vals: [T], name: string) -> Array<T> {
    let mutable y = Array<T> {}
    y.val_any.init_op(&Op { op: "const", kind: y.kind(), c: vals, name: name })
    return y
}

function (Array<T>).kind() -> &Kind {
    let x: T = T::zero()
    return &Kind { typ: "Array[" + x.kind().typ + "]", reg: REG_CLASS_NONE }
}

struct ValGP {
    val_any: ValAny,
}

export function (self_recv: ValGP).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: ValGP).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: ValGP).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &ValGP).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: ValGP).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

function (ValGP).is_word() {
}

struct ValAny {
    op: &Op,
}

export function (self_recv: ValAny).string() -> string {
    return self_recv.op.string()
}

function (self_recv: ValAny).equal_no_name(o2: &Op) -> boolean {
    return self_recv.op.equal_no_name(o2)
}

function (self_recv: ValAny).write(w: io::Writer) {
    self_recv.op.write(w)
}

function (mutable v: &ValAny).init_op(x: &Op) {
    if v.op != nil {
        panic("double init of val")
    }
    if x.kind == nil {
        panic("val missing kind")
    }
    v.op = x
    for arg in x.args {
        {
            let mutable fn = arg.fn
            if fn != nil {
                fn.attach(x)
                break
            }
        }
    }
}

function (v: ValAny).get_op() -> &Op {
    return v.op
}

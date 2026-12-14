// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/internal/gen/gp.go
module gen

import io
import unsafe as _

export struct Uint64 {
    val_gp: ValGP,
}

export function (self_recv: Uint64).string() -> string {
    return self_recv.val_gp.val_any.op.string()
}

function (self_recv: Uint64).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_gp.val_any.op.equal_no_name(o2)
}

function (self_recv: Uint64).get_op() -> &Op {
    return self_recv.val_gp.val_any.get_op()
}

function (self_recv: &Uint64).init_op(x: &Op) {
    self_recv.val_gp.val_any.init_op(x)
}

function (self_recv: Uint64).is_word() {
    self_recv.val_gp.is_word()
}

function (self_recv: Uint64).write(w: io::Writer) {
    self_recv.val_gp.val_any.op.write(w)
}

//go:linkname kind_uint64 internal/runtime/gc/internal/gen.kindUint64
let kind_uint64 = &Kind { typ: "Uint64", reg: REG_CLASS_GP }

//go:linkname const_uint64 internal/runtime/gc/internal/gen.ConstUint64
export function const_uint64(c: uint64, name: string) -> Uint64 {
    let mutable y = Uint64 {}
    y.val_gp.val_any.init_op(&Op { op: "const", kind: y.kind(), c: c, name: name })
    return y
}

function (Uint64).kind() -> &Kind {
    return kind_uint64
}

function (Uint64).wrap(x: &Op) -> Uint64 {
    let mutable y = Uint64 {}
    y.val_gp.val_any.init_op(x)
    return y
}

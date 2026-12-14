// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/internal/gen/simd.go
module gen

import io
import unsafe as _

export struct Uint8x64 {
    val_any: ValAny,
}

export function (self_recv: Uint8x64).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: Uint8x64).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: Uint8x64).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &Uint8x64).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: Uint8x64).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

//go:linkname kind_uint8x64 internal/runtime/gc/internal/gen.kindUint8x64
let kind_uint8x64 = &Kind { typ: "Uint8x64", reg: REG_CLASS_Z }

//go:linkname const_uint8x64 internal/runtime/gc/internal/gen.ConstUint8x64
export function const_uint8x64(c: [uint8; 64], name: string) -> Uint8x64 {
    let mutable y = Uint8x64 {}
    y.val_any.init_op(&Op { op: "const", kind: y.kind(), c: c, name: name })
    return y
}

function (Uint8x64).kind() -> &Kind {
    return kind_uint8x64
}

function (Uint8x64).wrap(x: &Op) -> Uint8x64 {
    let mutable y = Uint8x64 {}
    y.val_any.init_op(x)
    return y
}

export function (x: Uint8x64).to_uint64x8() -> Uint64x8 {
    let mutable z = Uint64x8 {}
    z.val_any.op = x.val_any.op
    return z
}

export function (x: Uint8x64).shuffle(shuf: Uint8x64) -> Uint8x64 {
    let mutable y = Uint8x64 {}
    if shuf.val_any.op.op == "const" {
        for (i, inp) in assert_as<[uint8; 64]>(shuf.val_any.op.c) {
            if not (inp == 0xff or inp < 64) {
                fatalf("shuffle[%d] = %d out of range [0, %d) or 0xff", i, inp, 64)
            }
        }
    }
    let args: [&Op] = [x.val_any.op, shuf.val_any.op]
    y.val_any.init_op(&Op { op: "VPERMB", kind: y.kind(), args: args })
    return y
}

export function (x: Uint8x64).shuffle_zeroed(shuf: Uint8x64, mask: Mask64) -> Uint8x64 {
    let mutable y = Uint8x64 {}
    let args: [&Op] = [x.val_any.op, shuf.val_any.op, mask.val_any.op]
    y.val_any.init_op(&Op { op: "VPERMB.Z", kind: y.kind(), args: args })
    return y
}

export function (x: Uint8x64).shuffle_masked(shuf: Uint8x64, mask: Mask64) -> Uint8x64 {
    let mutable y = Uint8x64 {}
    let args: [&Op] = [x.val_any.op, shuf.val_any.op, mask.val_any.op]
    y.val_any.init_op(&Op { op: "VPERMB.mask", kind: y.kind(), args: args })
    return y
}

export function (x: Uint8x64).shuffle2(y: Uint8x64, shuf: Uint8x64) -> Uint8x64 {
    let mutable z = Uint8x64 {}
    let args: [&Op] = [y.val_any.op, x.val_any.op, shuf.val_any.op]
    z.val_any.init_op(&Op { op: "VPERMI2B", kind: z.kind(), args: args })
    return z
}

export function (x: Uint8x64).shuffle2_zeroed(y: Uint8x64, shuf: Uint8x64, mask: Mask64) -> Uint8x64 {
    let mutable z = Uint8x64 {}
    let args: [&Op] = [y.val_any.op, x.val_any.op, mask.val_any.op, shuf.val_any.op]
    z.val_any.init_op(&Op { op: "VPERMI2B.Z", kind: z.kind(), args: args })
    return z
}

export function (x: Uint8x64).shuffle2_masked(y: Uint8x64, shuf: Uint8x64, mask: Mask64) -> Uint8x64 {
    let mutable z = Uint8x64 {}
    let args: [&Op] = [y.val_any.op, x.val_any.op, mask.val_any.op, shuf.val_any.op]
    z.val_any.init_op(&Op { op: "VPERMI2B.mask", kind: z.kind(), args: args })
    return z
}

export struct Uint64x8 {
    val_any: ValAny,
}

export function (self_recv: Uint64x8).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: Uint64x8).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: Uint64x8).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &Uint64x8).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: Uint64x8).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

//go:linkname kind_uint64x8 internal/runtime/gc/internal/gen.kindUint64x8
let kind_uint64x8 = &Kind { typ: "Uint64x8", reg: REG_CLASS_Z }

//go:linkname const_uint64x8 internal/runtime/gc/internal/gen.ConstUint64x8
export function const_uint64x8(c: [uint64; 8], name: string) -> Uint64x8 {
    let mutable y = Uint64x8 {}
    y.val_any.init_op(&Op { op: "const", kind: y.kind(), c: c, name: name })
    return y
}

//go:linkname broadcast_uint64x8_zeroed internal/runtime/gc/internal/gen.BroadcastUint64x8Zeroed
export function broadcast_uint64x8_zeroed(src: Uint64, mask: Mask8) -> Uint64x8 {
    let mutable z = Uint64x8 {}
    z.val_any.init_op(&Op { op: "VPBROADCASTQ.Z", kind: z.kind(), args: [src.val_gp.val_any.op, mask.val_any.op] })
    return z
}

export function (x: Uint64x8).broadcast_masked(src: Uint64, mask: Mask8) -> Uint64x8 {
    let mutable z = Uint64x8 {}
    z.val_any.init_op(&Op { op: "VPBROADCASTQ.mask", kind: z.kind(), args: [src.val_gp.val_any.op, mask.val_any.op, x.val_any.op] })
    return z
}

function (Uint64x8).kind() -> &Kind {
    return kind_uint64x8
}

function (Uint64x8).wrap(x: &Op) -> Uint64x8 {
    let mutable y = Uint64x8 {}
    y.val_any.init_op(x)
    return y
}

export function (x: Uint64x8).or(y: Uint64x8) -> Uint64x8 {
    let mutable z = Uint64x8 {}
    z.val_any.init_op(&Op { op: "VPORQ", kind: z.kind(), args: [y.val_any.op, x.val_any.op] })
    return z
}

export function (x: Uint64x8).sub(y: Uint64x8) -> Uint64x8 {
    let mutable z = Uint64x8 {}
    z.val_any.init_op(&Op { op: "VPSUBQ", kind: z.kind(), args: [y.val_any.op, x.val_any.op] })
    return z
}

export function (x: Uint64x8).to_uint8x64() -> Uint8x64 {
    let mutable z = Uint8x64 {}
    z.val_any.op = x.val_any.op
    return z
}

export function (x: Uint64x8).gf2_p8_affine(y: Uint8x64) -> Uint8x64 {
    let mutable z = Uint8x64 {}
    z.val_any.init_op(&Op { op: "VGF2P8AFFINEQB", kind: z.kind(), args: [x.val_any.op, y.val_any.op] })
    return z
}

export function (x: Uint64x8).shuffle_bits(y: Uint8x64) -> Mask64 {
    let mutable z = Mask64 {}
    z.val_any.init_op(&Op { op: "VPSHUFBITQMB", kind: z.kind(), args: [y.val_any.op, x.val_any.op] })
    return z
}

export function (x: Uint64x8).shuffle_bits_masked(y: Uint8x64, mask: Mask64) -> Mask64 {
    let mutable z = Mask64 {}
    z.val_any.init_op(&Op { op: "VPSHUFBITQMB", kind: z.kind(), args: [y.val_any.op, x.val_any.op, mask.val_any.op] })
    return z
}

export struct Mask8 {
    val_any: ValAny,
}

export function (self_recv: Mask8).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: Mask8).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: Mask8).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &Mask8).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: Mask8).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

//go:linkname kind_mask8 internal/runtime/gc/internal/gen.kindMask8
let kind_mask8 = &Kind { typ: "Mask8", reg: REG_CLASS_K }

//go:linkname const_mask8 internal/runtime/gc/internal/gen.ConstMask8
export function const_mask8(c: uint8) -> Mask8 {
    let mutable y = Mask8 {}
    let mutable tmp = Uint64 {}
    tmp.val_gp.val_any.init_op(&Op { op: "MOVQ", kind: tmp.kind(), args: [imm(c)] })
    y.val_any.init_op(&Op { op: "KMOVB", kind: y.kind(), args: [tmp.val_gp.val_any.op] })
    return y
}

function (Mask8).kind() -> &Kind {
    return kind_mask8
}

function (Mask8).wrap(x: &Op) -> Mask8 {
    let mutable y = Mask8 {}
    y.val_any.init_op(x)
    return y
}

export function (x: Mask8).to_uint8() -> Uint64 {
    let mutable z = Uint64 {}
    z.val_gp.val_any.init_op(&Op { op: "KMOVB", kind: z.kind(), args: [x.val_any.op] })
    return z
}

export function (x: Mask8).or(y: Mask8) -> Mask8 {
    let mutable z = Mask8 {}
    z.val_any.init_op(&Op { op: "KORQ", kind: z.kind(), args: [y.val_any.op, x.val_any.op] })
    return z
}

export function (x: Mask8).shift_left(c: uint8) -> Mask8 {
    let mutable z = Mask8 {}
    if c == 0 {
        z = x
    } else {
        z.val_any.init_op(&Op { op: "KSHIFTLB", kind: z.kind(), args: [imm(c), x.val_any.op] })
    }
    return z
}

export struct Mask64 {
    val_any: ValAny,
}

export function (self_recv: Mask64).string() -> string {
    return self_recv.val_any.op.string()
}

function (self_recv: Mask64).equal_no_name(o2: &Op) -> boolean {
    return self_recv.val_any.op.equal_no_name(o2)
}

function (self_recv: Mask64).get_op() -> &Op {
    return self_recv.val_any.get_op()
}

function (self_recv: &Mask64).init_op(x: &Op) {
    self_recv.val_any.init_op(x)
}

function (self_recv: Mask64).write(w: io::Writer) {
    self_recv.val_any.op.write(w)
}

//go:linkname kind_mask64 internal/runtime/gc/internal/gen.kindMask64
let kind_mask64 = &Kind { typ: "Mask64", reg: REG_CLASS_K }

//go:linkname const_mask64 internal/runtime/gc/internal/gen.ConstMask64
export function const_mask64(c: uint64) -> Mask64 {
    let mutable y = Mask64 {}
    let mutable tmp = Uint64 {}
    tmp.val_gp.val_any.init_op(&Op { op: "MOVQ", kind: tmp.kind(), args: [imm(c)] })
    y.val_any.init_op(&Op { op: "KMOVQ", kind: y.kind(), args: [tmp.val_gp.val_any.op] })
    return y
}

function (Mask64).kind() -> &Kind {
    return kind_mask64
}

function (Mask64).wrap(x: &Op) -> Mask64 {
    let mutable y = Mask64 {}
    y.val_any.init_op(x)
    return y
}

export function (x: Mask64).to_uint64() -> Uint64 {
    let mutable z = Uint64 {}
    z.val_gp.val_any.init_op(&Op { op: "KMOVQ", kind: z.kind(), args: [x.val_any.op] })
    return z
}

export function (x: Mask64).or(y: Mask64) -> Mask64 {
    let mutable z = Mask64 {}
    z.val_any.init_op(&Op { op: "KORQ", kind: z.kind(), args: [y.val_any.op, x.val_any.op] })
    return z
}

export function (x: Mask64).shift_left(c: uint8) -> Mask64 {
    let mutable z = Mask64 {}
    if c == 0 {
        z = x
    } else {
        z.val_any.init_op(&Op { op: "KSHIFTLQ", kind: z.kind(), args: [imm(c), x.val_any.op] })
    }
    return z
}

export function (x: Mask64).shift_right(c: uint8) -> Mask64 {
    let mutable z = Mask64 {}
    if c == 0 {
        z = x
    } else {
        z.val_any.init_op(&Op { op: "KSHIFTRQ", kind: z.kind(), args: [imm(c), x.val_any.op] })
    }
    return z
}

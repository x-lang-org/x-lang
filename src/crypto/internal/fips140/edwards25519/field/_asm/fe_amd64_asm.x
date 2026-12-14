// Copyright (c) 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/_asm/fe_amd64_asm.go
module main

import fmt
import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/gotypes" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function main() {
    package("crypto/internal/fips140/edwards25519/field")
    constraint_expr("!purego")
    fe_mul()
    generate()
}

struct NamedComponent {
    export component: Component,
    name: string,
}

export function (c: NamedComponent).string() -> string {
    return c.name
}

struct Uint128 {
    name: string,
    hi: GPVirtual,
    lo: GPVirtual,
}

export function (c: Uint128).string() -> string {
    return c.name
}

function fe_mul() {
    text("feMul", nosplit, "func(out, a, b *Element)")
    doc("feMul sets out = a * b. It works like feMulGeneric.")
    pragma("noescape")
    let a = dereference(param("a"))
    let a0 = NamedComponent { component: a.field("l0"), name: "a0" }
    let a1 = NamedComponent { component: a.field("l1"), name: "a1" }
    let a2 = NamedComponent { component: a.field("l2"), name: "a2" }
    let a3 = NamedComponent { component: a.field("l3"), name: "a3" }
    let a4 = NamedComponent { component: a.field("l4"), name: "a4" }
    let b = dereference(param("b"))
    let b0 = NamedComponent { component: b.field("l0"), name: "b0" }
    let b1 = NamedComponent { component: b.field("l1"), name: "b1" }
    let b2 = NamedComponent { component: b.field("l2"), name: "b2" }
    let b3 = NamedComponent { component: b.field("l3"), name: "b3" }
    let b4 = NamedComponent { component: b.field("l4"), name: "b4" }
    let mutable r0 = Uint128 { name: "r0", hi: gp64(), lo: gp64() }
    mul64(r0, 1, a0, b0)
    add_mul64(r0, 19, a1, b4)
    add_mul64(r0, 19, a2, b3)
    add_mul64(r0, 19, a3, b2)
    add_mul64(r0, 19, a4, b1)
    let mutable r1 = Uint128 { name: "r1", hi: gp64(), lo: gp64() }
    mul64(r1, 1, a0, b1)
    add_mul64(r1, 1, a1, b0)
    add_mul64(r1, 19, a2, b4)
    add_mul64(r1, 19, a3, b3)
    add_mul64(r1, 19, a4, b2)
    let mutable r2 = Uint128 { name: "r2", hi: gp64(), lo: gp64() }
    mul64(r2, 1, a0, b2)
    add_mul64(r2, 1, a1, b1)
    add_mul64(r2, 1, a2, b0)
    add_mul64(r2, 19, a3, b4)
    add_mul64(r2, 19, a4, b3)
    let mutable r3 = Uint128 { name: "r3", hi: gp64(), lo: gp64() }
    mul64(r3, 1, a0, b3)
    add_mul64(r3, 1, a1, b2)
    add_mul64(r3, 1, a2, b1)
    add_mul64(r3, 1, a3, b0)
    add_mul64(r3, 19, a4, b4)
    let mutable r4 = Uint128 { name: "r4", hi: gp64(), lo: gp64() }
    mul64(r4, 1, a0, b4)
    add_mul64(r4, 1, a1, b3)
    add_mul64(r4, 1, a2, b2)
    add_mul64(r4, 1, a3, b1)
    add_mul64(r4, 1, a4, b0)
    comment("First reduction chain")
    let mask_low51_bits = gp64()
    movq(imm((1 << 51) - 1), mask_low51_bits)
    let (c0, r0lo) = shift_right_by51(&r0)
    let (c1, r1lo) = shift_right_by51(&r1)
    let (c2, r2lo) = shift_right_by51(&r2)
    let (c3, r3lo) = shift_right_by51(&r3)
    let (c4, r4lo) = shift_right_by51(&r4)
    mask_and_add(r0lo, mask_low51_bits, c4, 19)
    mask_and_add(r1lo, mask_low51_bits, c0, 1)
    mask_and_add(r2lo, mask_low51_bits, c1, 1)
    mask_and_add(r3lo, mask_low51_bits, c2, 1)
    mask_and_add(r4lo, mask_low51_bits, c3, 1)
    comment("Second reduction chain (carryPropagate)")
    movq(r0lo, c0)
    shrq(imm(51), c0)
    movq(r1lo, c1)
    shrq(imm(51), c1)
    movq(r2lo, c2)
    shrq(imm(51), c2)
    movq(r3lo, c3)
    shrq(imm(51), c3)
    movq(r4lo, c4)
    shrq(imm(51), c4)
    mask_and_add(r0lo, mask_low51_bits, c4, 19)
    mask_and_add(r1lo, mask_low51_bits, c0, 1)
    mask_and_add(r2lo, mask_low51_bits, c1, 1)
    mask_and_add(r3lo, mask_low51_bits, c2, 1)
    mask_and_add(r4lo, mask_low51_bits, c3, 1)
    comment("Store output")
    let out = dereference(param("out"))
    store(r0lo, out.field("l0"))
    store(r1lo, out.field("l1"))
    store(r2lo, out.field("l2"))
    store(r3lo, out.field("l3"))
    store(r4lo, out.field("l4"))
    ret()
}

// mul64 sets r to i * aX * bX.
function mul64(r: Uint128, i: integer, a_x: NamedComponent, b_x: NamedComponent) {
    when i is {
        1 => {
            comment(fmt::sprintf("%s = %s×%s", r, a_x, b_x))
            load(a_x, rax)
        }
        2 => {
            comment(fmt::sprintf("%s = 2×%s×%s", r, a_x, b_x))
            load(a_x, rax)
            shlq(imm(1), rax)
        }
        _ => {
            panic("unsupported i value")
        }
    }
    mulq(must_addr(b_x))
    movq(rax, r.lo)
    movq(rdx, r.hi)
}

// add_mul64 sets r to r + i * aX * bX.
function add_mul64(r: Uint128, i: uint64, a_x: NamedComponent, b_x: NamedComponent) {
    when i is {
        1 => {
            comment(fmt::sprintf("%s += %s×%s", r, a_x, b_x))
            load(a_x, rax)
        }
        2 => {
            comment(fmt::sprintf("%s += %d×%s×%s", r, i, a_x, b_x))
            load(a_x, rax)
            shlq(u8(1), rax)
        }
        19 => {
            comment(fmt::sprintf("%s += %d×%s×%s", r, i, a_x, b_x))
            let tmp = load(a_x, gp64())
            leaq(Mem { base: tmp, index: tmp, scale: 8 }, rax)
            leaq(Mem { base: tmp, index: rax, scale: 2 }, rax)
        }
        38 => {
            comment(fmt::sprintf("%s += %d×%s×%s", r, i, a_x, b_x))
            let tmp = load(a_x, gp64())
            leaq(Mem { base: tmp, index: tmp, scale: 8 }, rax)
            leaq(Mem { base: tmp, index: rax, scale: 2 }, rax)
            shlq(u8(1), rax)
        }
        _ => {
            comment(fmt::sprintf("%s += %d×%s×%s", r, i, a_x, b_x))
            imul3_q(imm(i), load(a_x, gp64()), rax)
        }
    }
    mulq(must_addr(b_x))
    addq(rax, r.lo)
    adcq(rdx, r.hi)
}

// shift_right_by51 returns r >> 51 and r.lo.
// After this function is called, the uint128 may not be used anymore.
function shift_right_by51(mutable r: &Uint128) -> (GPVirtual, GPVirtual) {
    let mutable out: GPVirtual = any::zero()
    let mutable lo: GPVirtual = any::zero()
    out = r.hi
    lo = r.lo
    shlq(imm(64 - 51), r.lo, r.hi)
    (r.lo, r.hi) = (nil, nil)
    return (out, lo)
}

// mask_and_add sets r = r&mask + c*i.
function mask_and_add(r: GPVirtual, mask: GPVirtual, c: GPVirtual, i: uint64) {
    andq(mask, r)
    if i != 1 {
        imul3_q(imm(i), c, c)
    }
    addq(c, r)
}

function must_addr(c: Component) -> Op {
    let (b, err) = c.resolve()
    if err != nil {
        panic(err)
    }
    return b.addr
}

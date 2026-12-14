// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/bigmod/_asm/nat_amd64_asm.go
module main

import strconv
import "github.com/mmcloughlin/avo/build" as .
import "github.com/mmcloughlin/avo/operand" as .
import "github.com/mmcloughlin/avo/reg" as .

function main() {
    package("crypto/internal/fips140/bigmod")
    constraint_expr("!purego")
    add_mul_vvw(1024)
    add_mul_vvw(1536)
    add_mul_vvw(2048)
    generate()
}

function add_mul_vvw(bits: integer) {
    if bits % 64 != 0 {
        panic("bit size unsupported")
    }
    implement("addMulVVW" + strconv::itoa(bits))
    cmpb(Mem { symbol: Symbol { name: "·supportADX" }, base: static_base }, imm(1))
    jeq(label_ref("adx"))
    let mutable z = Mem { base: load(param("z"), gp64()) }
    let mutable x = Mem { base: load(param("x"), gp64()) }
    let y = load(param("y"), gp64())
    let mutable carry = gp64()
    xorq(carry, carry)
    {
        let mutable i = 0
        while i < bits / 64 {
            comment("Iteration " + strconv::itoa(i))
            let hi = rdx
            let lo = rax
            movq(x.offset(i * 8), lo)
            mulq(y)
            addq(z.offset(i * 8), lo)
            adcq(imm(0), hi)
            addq(carry, lo)
            adcq(imm(0), hi)
            movq(hi, carry)
            movq(lo, z.offset(i * 8))
            i += 1
        }
    }
    store(carry, return_index(0))
    ret()
    label("adx")
    z = Mem { base: load(param("z"), gp64()) }
    x = Mem { base: load(param("x"), gp64()) }
    load(param("y"), rdx)
    carry = gp64()
    xorq(carry, carry)
    let z0 = gp64()
    xorq(z0, z0)
    {
        let mutable i = 0
        while i < bits / 64 {
            let hi = gp64()
            let lo = gp64()
            comment("Iteration " + strconv::itoa(i))
            mulxq(x.offset(i * 8), lo, hi)
            adcxq(carry, lo)
            adoxq(z.offset(i * 8), lo)
            movq(lo, z.offset(i * 8))
            i += 1
            comment("Iteration " + strconv::itoa(i))
            mulxq(x.offset(i * 8), lo, carry)
            adcxq(hi, lo)
            adoxq(z.offset(i * 8), lo)
            movq(lo, z.offset(i * 8))
            i += 1
        }
    }
    comment("Add back carry flags and return")
    adcxq(z0, carry)
    adoxq(z0, carry)
    store(carry, return_index(0))
    ret()
}

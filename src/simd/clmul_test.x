// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/clmul_test.go
module simd_test

import fmt
import math.bits
import math.rand
import simd
import testing
import unsafe as _

function vpsumd(xlo: uint64, xhi: uint64, ylo: uint64, yhi: uint64) -> (uint64, uint64) {
    let mutable lo: uint64 = 0
    let mutable hi: uint64 = 0
    (lo, hi) = clmul64(xhi, yhi)
    let (l, h) = clmul64(xlo, ylo)
    hi ^= h
    lo ^= l
    return (lo, hi)
}

function clmul64(a: uint64, b: uint64) -> (uint64, uint64) {
    let mutable lo: uint64 = 0
    let mutable hi: uint64 = 0
    {
        let mutable i: uint = 0
        while i < 64 as uint {
            if (a >> i) & 1 == 1 {
                if i == 0 {
                    lo ^= b
                } else {
                    lo ^= b << i
                    hi ^= b >> (64 - i)
                }
            }
            i += 1
        }
    }
    return (lo, hi)
}

function em2(xlo: uint64, xhi: uint64, ylo: uint64, yhi: uint64) -> string {
    let lx = new_t(xlo, 0)
    let ly = new_t(ylo, 0)
    let hx = new_t(xhi, 0)
    let hy = new_t(yhi, 0)
    let z = lx.cl_mul(ly).xor(hx.cl_mul(hy))
    return fmt::sprintf("0x%08x%08x", z.b, z.a)
}

function em1(a: uint64, b: uint64, c: uint64, d: uint64) -> string {
    let (lo, hi) = vpsumd(a, b, c, d)
    return fmt::sprintf("0x%08x%08x", hi, lo)
}

function set0(v: uint64) -> simd::Uint64s {
    let a = ([uint64; 2]) { v, 0 }
    let (r, _) = simd::load_uint64s_part(a[..])
    return r
}

function get(v: simd::Uint64s) -> (uint64, uint64) {
    let a: [uint64; 2] = ([uint64; 2])::zero()
    v.store_part(a[..])
    return (a[0], a[1])
}

function em3(xlo: uint64, xhi: uint64, ylo: uint64, yhi: uint64) -> string {
    let lx = set0(xlo)
    let ly = set0(ylo)
    let hx = set0(xhi)
    let hy = set0(yhi)
    let z = lx.carryless_multiply_even(ly).xor(hx.carryless_multiply_even(hy))
    let (lo, hi) = get(z)
    return fmt::sprintf("0x%08x%08x", hi, lo)
}

//go:linkname test_cl_mul simd.TestClMul
export function test_cl_mul(mutable t: &testing::T) {
    fmt::println("Vector length:", simd::vector_bit_size())
    fmt::println("Emulated:", simd::emulated())
    fmt::println("HasHWCLMUL:", simd::has_hardware_carryless_multiply())
    let x = 0x0807060504030201 as uint64
    let y = 0x0101010101010101 as uint64
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable c: uint64 = 0
    let mutable d: uint64 = 0
    (a, b, c, d) = (0x66b32838754f59a3, 0xaeba319ab2418c50, 0x45678b3c7f11fc73, 0xd62ef8ae5f7b693)
    fmt::println("EMULATION 1")
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, x, 1, 16, em1(x, x, 1, 16))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, y, 1, 16, em1(x, y, 1, 16))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, y, x, y, em1(x, y, x, y))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", 1, 2, y * 4, y, em1(1, 2, y * 4, y))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", a, b, c, d, em1(a, b, c, d))
    fmt::println("EMULATION 2")
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, x, 1, 16, em2(x, x, 1, 16))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, y, 1, 16, em2(x, y, 1, 16))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, y, x, y, em2(x, y, x, y))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", 1, 2, y * 4, y, em2(1, 2, y * 4, y))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", a, b, c, d, em2(a, b, c, d))
    fmt::println("EMULATION 3")
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, x, 1, 16, em3(x, x, 1, 16))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, y, 1, 16, em3(x, y, 1, 16))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", x, y, x, y, em3(x, y, x, y))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", 1, 2, y * 4, y, em3(1, 2, y * 4, y))
    fmt::printf("clmul(0x%08x, 0x%08x, 0x%08x, 0x%08x) = %s\n", a, b, c, d, em3(a, b, c, d))
    for i in 0..<10000 {
        let a = rand::uint64_val()
        let b = rand::uint64_val()
        let c = rand::uint64_val()
        let d = rand::uint64_val()
        let e1 = em1(a, b, c, d)
        let e2 = em2(a, b, c, d)
        let e3 = em3(a, b, c, d)
        if e1 != e2 or e1 != e3 {
            t.errorf("Mismatch at %d, a,b,c,d = 0x%08x, 0x%08x, 0x%08x, 0x%08x; e1=%s, e2=%s, e3=%s", i, a, b, c, d, e1, e2, e3)
            if i > 5 {
                return
            }
        }
    }
}

export struct T {
    a: uint64,
    b: uint64,
}

//go:linkname new_t simd.newT
function new_t(lo: uint64, hi: uint64) -> T {
    return T { a: lo, b: hi }
}

export function (x: T).and(y: T) -> T {
    return T { a: x.a & y.a, b: x.b & y.b }
}

export function (x: T).xor(y: T) -> T {
    return T { a: x.a ^ y.a, b: x.b ^ y.b }
}

export function (x: T).or(y: T) -> T {
    return T { a: x.a | y.a, b: x.b | y.b }
}

export function (x: T).mwl(y: T) -> T {
    let (hi, lo) = bits::mul64(x.a, y.a)
    return T { a: lo, b: hi }
}

export function (x: T).cl_mul(y: T) -> T {
    let m1 = new_t(0x1084210842108421, 0x2108421084210842)
    let m2 = new_t(0x2108421084210842, 0x4210842108421084)
    let m3 = new_t(0x4210842108421084, 0x8421084210842108)
    let m4 = new_t(0x8421084210842108, 0x0842108421084210)
    let m5 = new_t(0x0842108421084210, 0x1084210842108421)
    let x1 = x.and(m1)
    let x2 = x.and(m2)
    let x3 = x.and(m3)
    let x4 = x.and(m4)
    let x5 = x.and(m5)
    let y1 = y.and(m1)
    let y2 = y.and(m2)
    let y3 = y.and(m3)
    let y4 = y.and(m4)
    let y5 = y.and(m5)
    let mutable z = x1.mwl(y1).xor(x2.mwl(y5)).xor(x5.mwl(y2)).xor(x3.mwl(y4)).xor(x4.mwl(y3)).and(m1)
    z = x4.mwl(y4).xor(x3.mwl(y5)).xor(x5.mwl(y3)).xor(x1.mwl(y2)).xor(x2.mwl(y1)).and(m2).or(z)
    z = x2.mwl(y2).xor(x4.mwl(y5)).xor(x5.mwl(y4)).xor(x1.mwl(y3)).xor(x3.mwl(y1)).and(m3).or(z)
    z = x5.mwl(y5).xor(x1.mwl(y4)).xor(x4.mwl(y1)).xor(x2.mwl(y3)).xor(x3.mwl(y2)).and(m4).or(z)
    z = x3.mwl(y3).xor(x1.mwl(y5)).xor(x5.mwl(y1)).xor(x2.mwl(y4)).xor(x4.mwl(y2)).and(m5).or(z)
    return z
}

// errorcheck -0 -d=ssa/cpufeatures/debug=1,ssa/rewrite_tern/debug=1
//x:build goexperiment.simd && amd64
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/simd.x
module foo

import fmt
import simd.archsimd

function f1(x: archsimd::Int8x16) {
    return
}

function g1() -> archsimd::Int8x16 {
    let x = archsimd::Int8x16 {}
    return x
}

export type T1 = archsimd::Int8x16

function (x: T1).h() {
    return
}

function f2(x: archsimd::Int8x64) {
    return
}

function g2() -> archsimd::Int8x64 {
    let x = archsimd::Int8x64 {}
    return x
}

export type T2 = archsimd::Int8x64

function (x: T2).h() {
    return
}

let mutable a: integer

function f() {
    if a == 0 {
        if not archsimd::x86.avx512() {
            return
        }
        println("has avx512")
    } else {
        if not archsimd::x86.avx2() {
            return
        }
        println("has avx2")
    }
    println("has something")
}

function g() {
    if archsimd::x86.avx2() {
        for _ in 0..<5 {
            if a < 0 {
                a += 1
            }
        }
    }
    println("ahoy!")
    if a > 0 {
        a -= 1
    }
}

//x:noinline
function p() -> boolean {
    return true
}

function has_irreducible_loop() {
    if archsimd::x86.avx2() {
        jump 'a
    } else {
        jump 'b
    }
    label 'a:
    println("a")
    if p() {
        jump 'c
    }
    label 'b:
    println("b")
    if p() {
        jump 'a
    }
    label 'c:
    println("c")
}

function tern_rewrite(m: archsimd::Int32x16, w: archsimd::Int32x16, x: archsimd::Int32x16, y: archsimd::Int32x16, z: archsimd::Int32x16) -> (archsimd::Int32x16, archsimd::Int32x16, archsimd::Int32x16) {
    let mutable t0 = archsimd::Int32x16 {}
    let mutable t1 = archsimd::Int32x16 {}
    let mutable t2 = archsimd::Int32x16 {}
    if not archsimd::x86.avx512() {
        return (t0, t1, t2)
    }
    t0 = w.xor(y).xor(z)
    t1 = m.and(w.xor(y).xor(z.not()))
    t2 = x.xor(y).xor(z).and(x.xor(y).xor(z.not()))
    return (t0, t1, t2)
}

function tern_tricky1(x: archsimd::Int32x8, y: archsimd::Int32x8, z: archsimd::Int32x8) -> archsimd::Int32x8 {
    let a = x.xor(y).xor(z)
    let mutable w = archsimd::Int32x8 {}
    if not archsimd::x86.avx512() {
    } else {
        w = y.and_not(a)
    }
    return a.or(w)
}

function tern_tricky2(x: archsimd::Int32x8, y: archsimd::Int32x8, z: archsimd::Int32x8) -> archsimd::Int32x8 {
    let mutable a = archsimd::Int32x8 {}
    let mutable w = archsimd::Int32x8 {}
    if not archsimd::x86.avx512() {
    } else {
        a = x.xor(y).xor(z)
        w = y.and_not(a)
    }
    return a.or(w)
}

function tern_tricky3(x: archsimd::Int32x8, y: archsimd::Int32x8, z: archsimd::Int32x8) -> archsimd::Int32x8 {
    let a = x.xor(y).xor(z)
    let w = y.and_not(a)
    if not archsimd::x86.avx512() {
        return a
    }
    return a.or(w)
}

function vpternlogd_panic() {
    let mutable results_mask = archsimd::Mask64x8 {}
    loop {
        results_mask = archsimd::mask64x8_from_bits(0).or(archsimd::Float64x8 {}.less(archsimd::broadcast_float64x8(0))).or(results_mask)
        fmt::print(results_mask.and(results_mask.and(archsimd::Mask64x8 {})))
    }
}

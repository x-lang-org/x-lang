// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

// This is a copy of amd64 sample.go adapted for Float32x4 (NEON 128-bit registers).

module main

import fmt
import os
import simd.archsimd
import unsafe

function load(mutable s: [float32]) -> archsimd::Float32x4 {
    return archsimd::load_float32x4_array((s[..<4] as (&[float32; 4])))
}

export type S1 = archsimd::Float32x4

export type S2 = archsimd::Float32x4

export function (mutable s: S2).len() -> integer {
    return (s as archsimd::Float32x4).len()
}

export function (mutable s: S2).load(mutable a: [float32]) -> S2 {
    return (load(a) as S2)
}

export function (mutable s: S2).store(mutable a: &[float32; 4]) {
    (s as archsimd::Float32x4).store_array(a)
}

export function (mutable s: S2).add(mutable a: S2) -> S2 {
    return ((s as archsimd::Float32x4).add((a as archsimd::Float32x4)) as S2)
}

export function (mutable s: S2).mul(mutable a: S2) -> S2 {
    return ((s as archsimd::Float32x4).mul((a as archsimd::Float32x4)) as S2)
}

export struct S3 {
    export archsimd::Float32x4,
}

function ip32_0(mutable a: [float32], mutable b: [float32]) -> float32 {
    let mutable s: float32 = 0.0
    for i in 0..<a.length() {
        s += a[i] * b[i]
    }
    return s
}

function ip32_1(mutable a: [float32], mutable b: [float32]) -> float32 {
    let mutable z: S1 = archsimd::Float32x4 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = load(a[i..])
        let mutable vb = load(b[i..])
        sum = sum.add(va.mul(vb))
        i += stride
    }
    let mutable tmp: [float32; 4] = ([float32; 4])::zero()
    sum.store_array(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

function ip32_1a(mutable a: [float32], mutable b: [float32]) -> float32 {
    let mutable z: S1 = archsimd::Float32x4 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = load(a[i..])
        let mutable vb = load(b[i..])
        sum = fma(sum, va, vb)
        i += stride
    }
    let mutable tmp: [float32; 4] = ([float32; 4])::zero()
    sum.store_array(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

//x:noinline
export function fma(mutable a: archsimd::Float32x4, mutable b: archsimd::Float32x4, mutable c: archsimd::Float32x4) -> archsimd::Float32x4 {
    return a.add(b.mul(c))
}

function ip32_2(mutable a: [float32], mutable b: [float32]) -> float32 {
    let mutable z: S2 = archsimd::Float32x4 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = z.load(a[i..])
        let mutable vb = z.load(b[i..])
        sum = sum.add(va.mul(vb))
        i += stride
    }
    let mutable tmp: [float32; 4] = ([float32; 4])::zero()
    sum.store(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

function ip32_3(mutable a: [float32], mutable b: [float32]) -> float32 {
    let mutable z: S3 = S3 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = load(a[i..])
        let mutable vb = load(b[i..])
        sum = S3 { Float32x4: sum.add(va.mul(vb)) }
        i += stride
    }
    let mutable tmp: [float32; 4] = ([float32; 4])::zero()
    sum.store_array(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

function main() {
    let mutable a = ([float32]) { 1, 2, 3, 4, 5, 6, 7, 8 }
    let mutable ip0 = ip32_0(a, a)
    let mutable ip1 = ip32_1(a, a)
    let mutable ip1a = ip32_1a(a, a)
    let mutable ip2 = ip32_2(a, a)
    let mutable ip3 = ip32_3(a, a)
    fmt::printf("Test IP    = %f\n", ip0)
    fmt::printf("SIMD IP 1  = %f\n", ip1)
    fmt::printf("SIMD IP 1a = %f\n", ip1a)
    fmt::printf("SIMD IP 2  = %f\n", ip2)
    fmt::printf("SIMD IP 3 = %f\n", ip3)
    let mutable z1: S1 = archsimd::Float32x4 {}
    let mutable z2: S2 = archsimd::Float32x4 {}
    let mutable z3: S2 = archsimd::Float32x4 {}
    let (mutable s1, mutable s2, mutable s3) = (unsafe::sizeof(z1), unsafe::sizeof(z2), unsafe::sizeof(z3))
    fmt::printf("unsafe.Sizeof(z1, z2, z3)=%d, %d, %d\n", s1, s2, s3)
    let mutable fail = false
    if ((s1 != 16) or (s2 != 16)) or (s3 != 16) {
        fmt::println("Failed a sizeof check, should all be 16")
        fail = true
    }
    if (((ip1 != ip0) or (ip1a != ip0)) or (ip2 != ip0)) or (ip3 != ip0) {
        fmt::println("Failed an inner product check, should all be", ip0)
        fail = true
    }
    if fail {
        os::exit(1)
    }
}

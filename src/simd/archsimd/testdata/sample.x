// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import simd.archsimd
import unsafe

function load(mutable s: [float]) -> archsimd::Float64x4 {
    return archsimd::load_float64x4_array((s[..<4] as (&[float; 4])))
}

export type S1 = archsimd::Float64x4

export type S2 = archsimd::Float64x4

export function (mutable s: S2).len() -> integer {
    return (s as archsimd::Float64x4).len()
}

export function (mutable s: S2).load(mutable a: [float]) -> S2 {
    return (load(a) as S2)
}

export function (mutable s: S2).store(mutable a: &[float; 4]) {
    (s as archsimd::Float64x4).store_array(a)
}

export function (mutable s: S2).add(mutable a: S2) -> S2 {
    return ((s as archsimd::Float64x4).add((a as archsimd::Float64x4)) as S2)
}

export function (mutable s: S2).mul(mutable a: S2) -> S2 {
    return ((s as archsimd::Float64x4).mul((a as archsimd::Float64x4)) as S2)
}

export struct S3 {
    export archsimd::Float64x4,
}

function ip64_0(mutable a: [float], mutable b: [float]) -> float {
    let mutable s = 0.0
    for i in 0..<a.length() {
        s += a[i] * b[i]
    }
    return s
}

function ip64_1(mutable a: [float], mutable b: [float]) -> float {
    let mutable z: S1 = archsimd::Float64x4 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = load(a[i..])
        let mutable vb = load(b[i..])
        sum = sum.add(va.mul(vb))
        i += stride
    }
    let mutable tmp: [float; 4] = ([float; 4])::zero()
    sum.store_array(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

function ip64_1a(mutable a: [float], mutable b: [float]) -> float {
    let mutable z: S1 = archsimd::Float64x4 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = load(a[i..])
        let mutable vb = load(b[i..])
        sum = fma(sum, va, vb)
        i += stride
    }
    let mutable tmp: [float; 4] = ([float; 4])::zero()
    sum.store_array(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

//x:noinline
export function fma(mutable a: archsimd::Float64x4, mutable b: archsimd::Float64x4, mutable c: archsimd::Float64x4) -> archsimd::Float64x4 {
    return a.add(b.mul(c))
}

function ip64_2(mutable a: [float], mutable b: [float]) -> float {
    let mutable z: S2 = archsimd::Float64x4 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = z.load(a[i..])
        let mutable vb = z.load(b[i..])
        sum = sum.add(va.mul(vb))
        i += stride
    }
    let mutable tmp: [float; 4] = ([float; 4])::zero()
    sum.store(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

function ip64_3(mutable a: [float], mutable b: [float]) -> float {
    let mutable z: S3 = S3 {}
    let mutable sum = z
    let mutable i: integer = 0
    let mutable stride = z.len()
    while i <= (a.length() - stride) {
        let mutable va = load(a[i..])
        let mutable vb = load(b[i..])
        sum = S3 { Float64x4: sum.add(va.mul(vb)) }
        i += stride
    }
    let mutable tmp: [float; 4] = ([float; 4])::zero()
    sum.store_array(&tmp)
    return ((tmp[0] + tmp[1]) + tmp[2]) + tmp[3]
}

function main() {
    let mutable a = ([float]) { 1, 2, 3, 4, 5, 6, 7, 8 }
    let mutable ip0 = ip64_0(a, a)
    let mutable ip1 = ip64_1(a, a)
    let mutable ip1a = ip64_1a(a, a)
    let mutable ip2 = ip64_2(a, a)
    let mutable ip3 = ip64_3(a, a)
    fmt::printf("Test IP    = %f\n", ip0)
    fmt::printf("SIMD IP 1  = %f\n", ip1)
    fmt::printf("SIMD IP 1a = %f\n", ip1a)
    fmt::printf("SIMD IP 2  = %f\n", ip2)
    fmt::printf("SIMD IP 3 = %f\n", ip3)
    let mutable z1: S1 = archsimd::Float64x4 {}
    let mutable z2: S2 = archsimd::Float64x4 {}
    let mutable z3: S2 = archsimd::Float64x4 {}
    let (mutable s1, mutable s2, mutable s3) = (unsafe::sizeof(z1), unsafe::sizeof(z2), unsafe::sizeof(z3))
    fmt::printf("unsafe.Sizeof(z1, z2, z3)=%d, %d, %d\n", s1, s2, s3)
    let mutable fail = false
    if ((s1 != 32) or (s2 != 32)) or (s3 != 32) {
        fmt::println("Failed a sizeof check, should all be 32")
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

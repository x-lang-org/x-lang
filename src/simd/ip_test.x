// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/ip_test.go
module simd_test

import fmt
import math.rand.v2 as rand
import simd
import testing
import unsafe as _

function fill(mutable x: [float32], mutable y: [float32]) {
    for i in 0..<x.length() {
        x[i] = 2 * rand::float32_val() - 1
        y[i] = 2 * rand::float32_val() - 1
    }
}

//go:linkname check_errors simd.checkErrors
function check_errors(mutable b: &testing::B, errors: integer) {
    b.helper()
    if errors > 0 {
        b.logf("errors = %d", errors)
    }
}

//go:linkname benchmark_ipfma simd.BenchmarkIPFMA
// benchmark_ipfma is simd vector inner product computing using FMA.
export function benchmark_ipfma(mutable b: &testing::B) {
    let x = ([float32])::with_length(IP_BENCH_LEN)
    let y = ([float32])::with_length(IP_BENCH_LEN)
    fill(x, y)
    let (ip0, _, _) = ip_fma(x, y)
    let mutable errors: integer = 0
    while b.loop() {
        let (z, _, _) = ip_fma(x, y)
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

//go:linkname ip_fma simd.ipFMA
function ip_fma(x: [float32], y: [float32]) -> (float32, integer, boolean) {
    let mutable a = simd::Float32s {}
    let sum_width = a.len() * 32
    let emulated = simd::emulated()
    let mutable i: integer = 0
    {
        i = 0
        while i < x.length() - a.len() + 1 {
            let u = simd::load_float32s(x[i..<i + a.len()])
            let v = simd::load_float32s(y[i..<i + a.len()])
            a = u.mul_add(v, a)
            i += a.len()
        }
    }
    if i < x.length() {
        a = first(simd::load_float32s_part(x[i..])).mul_add(first(simd::load_float32s_part(y[i..])), a)
    }
    return (sum(a), sum_width, emulated)
}

//go:linkname test_ip simd.TestIP
export function test_ip(mutable t: &testing::T) {
    let mutable a: [float32; 50] = ([float32; 50])::zero()
    let mutable b: [float32; 50] = ([float32; 50])::zero()
    {
        let mutable i = 0
        while i < 50 {
            a[i] = i as float32
            b[i] = i as float32
            i += 1
        }
    }
    let (x, sum_width, emulated) = ip(a[..<50], b[..<50])
    if x != 40425 {
        t.errorf("Expected 40425, got %f", x)
    }
    fmt::printf("ip: sum was computed in width %d, emulated = %v\n", sum_width, emulated)
}

//go:linkname test_ip_go_to simd.TestIPGoTo
export function test_ip_go_to(mutable t: &testing::T) {
    let mutable a: [float32; 50] = ([float32; 50])::zero()
    let mutable b: [float32; 50] = ([float32; 50])::zero()
    {
        let mutable i = 0
        while i < 50 {
            a[i] = i as float32
            b[i] = i as float32
            i += 1
        }
    }
    let (x, sum_width, emulated) = ip_go_to(a[..<50], b[..<50])
    if x != 40425 {
        t.errorf("Expected 40425, got %f", x)
    }
    fmt::printf("ipgoto: sum was computed in width %d, emulated = %v\n", sum_width, emulated)
}

function first<T, U>(t: T, u: U) -> T {
    return t
}

const IP_BENCH_LEN = 300000

//go:linkname benchmark_ip simd.BenchmarkIP
// benchmark_ip is simd vector inner product, vanilla transcription.
export function benchmark_ip(mutable b: &testing::B) {
    let x = ([float32])::with_length(IP_BENCH_LEN)
    let y = ([float32])::with_length(IP_BENCH_LEN)
    fill(x, y)
    let (ip0, _, _) = ip(x, y)
    let mutable errors: integer = 0
    while b.loop() {
        let (z, _, _) = ip(x, y)
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

//go:linkname benchmark_ip_unroll simd.BenchmarkIPUnroll
// benchmark_ip_unroll is simd vector inner product, unrolled 4x vector ops.
export function benchmark_ip_unroll(mutable b: &testing::B) {
    let x = ([float32])::with_length(IP_BENCH_LEN)
    let y = ([float32])::with_length(IP_BENCH_LEN)
    fill(x, y)
    let (ip0, _, _) = ip_u(x, y)
    let mutable errors: integer = 0
    while b.loop() {
        let (z, _, _) = ip_u(x, y)
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

//go:linkname benchmark_ip_unroll_more simd.BenchmarkIPUnrollMore
// benchmark_ip_unroll_more is simd vector inner product, unrolled 5x vector ops
export function benchmark_ip_unroll_more(mutable b: &testing::B) {
    let x = ([float32])::with_length(IP_BENCH_LEN)
    let y = ([float32])::with_length(IP_BENCH_LEN)
    fill(x, y)
    let (ip0, _, _) = ip_umore(x, y)
    let mutable errors: integer = 0
    while b.loop() {
        let (z, _, _) = ip_umore(x, y)
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

//go:linkname ip_nosimd simd.ipNosimd
// ip_nosimd computes inner product with serial
// addition order of the terms (to make the)
// check comparison turn out right.
function ip_nosimd(x: [float32], y: [float32]) -> float32 {
    let mutable z: float32 = 0.0
    for (i, a) in x {
        z += a * y[i]
    }
    return z
}

//go:linkname benchmark_i_pnosimd0 simd.BenchmarkIPnosimd0
// BenchmarkIPnosimd1 is serial, just a vanilla inner product.
export function benchmark_i_pnosimd0(mutable b: &testing::B) {
    let x = ([float32])::with_length(IP_BENCH_LEN)
    let y = ([float32])::with_length(IP_BENCH_LEN)
    fill(x, y)
    let ip0 = ip_nosimd(x, y)
    let mutable errors: integer = 0
    while b.loop() {
        let mutable z: float32 = 0.0
        for (i, a) in x {
            z += a * y[i]
        }
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

//go:linkname benchmark_i_pnosimd1 simd.BenchmarkIPnosimd1
// benchmark_i_pnosimd1 is serial, but with a no-op subslice that
// makes it clear that x and y have the same length.
export function benchmark_i_pnosimd1(mutable b: &testing::B) {
    let x = ([float32])::with_length(IP_BENCH_LEN)
    let y = ([float32])::with_length(IP_BENCH_LEN)
    fill(x, y)
    let ip0 = ip_nosimd(x, y)
    let mutable errors: integer = 0
    while b.loop() {
        let mutable z: float32 = 0.0
        let yy = y[..<x.length()]
        for (i, a) in x {
            z += a * yy[i]
        }
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

//go:linkname benchmark_i_pnosimd_a simd.BenchmarkIPnosimdA
// benchmark_i_pnosimd_a is serial, rewritten to use arrays instead of slices,
// so no bounds checking, gosh darn it to heck.
export function benchmark_i_pnosimd_a(mutable b: &testing::B) {
    let x: [float32; IP_BENCH_LEN] = ([float32; 300000])::zero()
    let y: [float32; IP_BENCH_LEN] = ([float32; 300000])::zero()
    fill(x[..], y[..])
    let ip0 = ip_nosimd(x[..], y[..])
    let mutable errors: integer = 0
    while b.loop() {
        let mutable z: float32 = 0.0
        for (i, a) in x {
            z += a * y[i]
        }
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

let mutable x: [float32; IP_BENCH_LEN]

let mutable y: [float32; IP_BENCH_LEN]

let mutable ip0: float32

//go:linkname init_ip0 simd.initIp0
function init_ip0() {
    fill(x[..], y[..])
    ip0 = ip_nosimd(x[..], y[..])
}

//go:linkname benchmark_i_pnosimd_anot_bloop simd.BenchmarkIPnosimdAnotBloop
// benchmark_i_pnosimd_anot_bloop is serial, rewritten to use arrays instead of slices,
// and using a classic iterated loop to see if b.Loop affects subscript inference,
// so no bounds checking, gosh darn it to heck, this time, for sure.
export function benchmark_i_pnosimd_anot_bloop(b: &testing::B) {
    if ip0 == 0 {
        init_ip0()
    }
    let mutable errors: integer = 0
    for _ in 0..<b.n {
        let mutable z: float32 = 0.0
        for (i, a) in x {
            z += a * y[i]
        }
        if z != ip0 {
            errors += 1
        }
    }
    check_errors(b, errors)
}

function ip(x: [float32], y: [float32]) -> (float32, integer, boolean) {
    let mutable a = simd::Float32s {}
    let sum_width = a.len() * 32
    let emulated = simd::emulated()
    let mutable i: integer = 0
    {
        i = 0
        while i < x.length() - a.len() + 1 {
            let u = simd::load_float32s(x[i..<i + a.len()])
            let v = simd::load_float32s(y[i..<i + a.len()])
            a = a.add(u.mul(v))
            i += a.len()
        }
    }
    if i < x.length() {
        a = a.add(first(simd::load_float32s_part(x[i..])).mul(first(simd::load_float32s_part(y[i..]))))
    }
    return (sum(a), sum_width, emulated)
}

//go:linkname ip_u simd.ipU
function ip_u(x: [float32], y: [float32]) -> (float32, integer, boolean) {
    const U = 4
    let mutable a = simd::Float32s {}
    let mutable a0 = simd::Float32s {}
    let mutable a1 = simd::Float32s {}
    let mutable a2 = simd::Float32s {}
    let mutable a3 = simd::Float32s {}
    let sum_width = a.len() * 32
    let emulated = simd::emulated()
    let mutable i: integer = 0
    {
        i = 0
        while i < x.length() - U * a.len() + 1 {
            let i0 = i
            let i1 = i + a.len()
            let i2 = i + 2 * a.len()
            let i3 = i + 3 * a.len()
            let mutable u = simd::load_float32s(x[i0..<i0 + a.len()])
            let mutable v = simd::load_float32s(y[i0..<i0 + a.len()])
            a0 = a0.add(u.mul(v))
            u = simd::load_float32s(x[i1..<i1 + a.len()])
            v = simd::load_float32s(y[i1..<i1 + a.len()])
            a1 = a1.add(u.mul(v))
            u = simd::load_float32s(x[i2..<i2 + a.len()])
            v = simd::load_float32s(y[i2..<i2 + a.len()])
            a2 = a2.add(u.mul(v))
            u = simd::load_float32s(x[i3..<i3 + a.len()])
            v = simd::load_float32s(y[i3..<i3 + a.len()])
            a3 = a3.add(u.mul(v))
            i += U * a.len()
        }
    }
    a = a0.add(a1).add(a2.add(a3))
    while i < x.length() - a.len() + 1 {
        let u = simd::load_float32s(x[i..<i + a.len()])
        let v = simd::load_float32s(y[i..<i + a.len()])
        a = a.add(u.mul(v))
        i += a.len()
    }
    if i < x.length() {
        a = a.add(first(simd::load_float32s_part(x[i..])).mul(first(simd::load_float32s_part(y[i..]))))
    }
    return (sum(a), sum_width, emulated)
}

//go:linkname ip_umore simd.ipUmore
function ip_umore(x: [float32], y: [float32]) -> (float32, integer, boolean) {
    const U = 5
    let mutable a = simd::Float32s {}
    let mutable a0 = simd::Float32s {}
    let mutable a1 = simd::Float32s {}
    let mutable a2 = simd::Float32s {}
    let mutable a3 = simd::Float32s {}
    let mutable a4 = simd::Float32s {}
    let sum_width = a.len() * 32
    let emulated = simd::emulated()
    let mutable i: integer = 0
    {
        i = 0
        while i < x.length() - U * a.len() + 1 {
            let i0 = i
            let i1 = i + a.len()
            let i2 = i + 2 * a.len()
            let i3 = i + 3 * a.len()
            let i4 = i + 4 * a.len()
            let mutable u = simd::load_float32s(x[i0..<i0 + a.len()])
            let mutable v = simd::load_float32s(y[i0..<i0 + a.len()])
            a0 = a0.add(u.mul(v))
            u = simd::load_float32s(x[i1..<i1 + a.len()])
            v = simd::load_float32s(y[i1..<i1 + a.len()])
            a1 = a1.add(u.mul(v))
            u = simd::load_float32s(x[i2..<i2 + a.len()])
            v = simd::load_float32s(y[i2..<i2 + a.len()])
            a2 = a2.add(u.mul(v))
            u = simd::load_float32s(x[i3..<i3 + a.len()])
            v = simd::load_float32s(y[i3..<i3 + a.len()])
            a3 = a3.add(u.mul(v))
            u = simd::load_float32s(x[i4..<i4 + a.len()])
            v = simd::load_float32s(y[i4..<i4 + a.len()])
            a4 = a4.add(u.mul(v))
            i += U * a.len()
        }
    }
    a = a0.add(a1).add(a2.add(a3)).add(a4)
    while i < x.length() - a.len() + 1 {
        let u = simd::load_float32s(x[i..<i + a.len()])
        let v = simd::load_float32s(y[i..<i + a.len()])
        a = a.add(u.mul(v))
        i += a.len()
    }
    if i < x.length() {
        a = a.add(first(simd::load_float32s_part(x[i..])).mul(first(simd::load_float32s_part(y[i..]))))
    }
    return (sum(a), sum_width, emulated)
}

//go:linkname ip_go_to simd.ipGoTo
function ip_go_to(x: [float32], y: [float32]) -> (float32, integer, boolean) {
    let mutable a = simd::Float32s {}
    let sum_width = a.len() * 32
    let emulated = simd::emulated()
    let mutable i: integer = 0
    let mutable u = simd::Float32s {}
    let mutable v = simd::Float32s {}
    label 'loop:
    if not (i < x.length() - a.len() + 1) {
        jump 'done
    }
    u = simd::load_float32s(x[i..<i + a.len()])
    v = simd::load_float32s(y[i..<i + a.len()])
    a = a.add(u.mul(v))
    i += a.len()
    jump 'loop
    label 'done:
    if i < x.length() {
        a = a.add(first(simd::load_float32s_part(x[i..])).mul(first(simd::load_float32s_part(y[i..]))))
    }
    return (sum(a), sum_width, emulated)
}

//go:linkname boring_sum simd.boringSum
function boring_sum(x: simd::Float32s) -> float32 {
    let s = ([float32])::with_length(x.len())
    x.store(s)
    let mutable r: float32 = 0.0
    for e in s {
        r += e
    }
    return r
}

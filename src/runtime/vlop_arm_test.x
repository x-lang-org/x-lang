// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/vlop_arm_test.go
module runtime_test

import runtime
import testing
import unsafe as _

const NUMERATORS_SIZE = 1 << 21

let numerators = random_numerators()

struct Randstate {
    hi: uint32,
    lo: uint32,
}

function (mutable r: &Randstate).rand() -> uint32 {
    r.hi = (r.hi << 16) + (r.hi >> 16)
    r.hi += r.lo
    r.lo += r.hi
    return r.hi
}

//go:linkname random_numerators runtime.randomNumerators
function random_numerators() -> [uint32] {
    let mutable numerators = ([uint32])::with_length(NUMERATORS_SIZE)
    let mutable random = &Randstate { hi: 2147483563, lo: 2147483563 ^ 0x49616E42 }
    for i in 0..<numerators.length() {
        numerators[i] = random.rand()
    }
    return numerators
}

//go:linkname bm_uint32_div runtime.bmUint32Div
function bm_uint32_div(divisor: uint32, b: &testing::B) {
    let mutable sum: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            sum += numerators[i & (NUMERATORS_SIZE - 1)] / divisor
            i += 1
        }
    }
}

//go:linkname benchmark_uint32_div7 runtime.BenchmarkUint32Div7
export function benchmark_uint32_div7(b: &testing::B) {
    bm_uint32_div(7, b)
}

//go:linkname benchmark_uint32_div37 runtime.BenchmarkUint32Div37
export function benchmark_uint32_div37(b: &testing::B) {
    bm_uint32_div(37, b)
}

//go:linkname benchmark_uint32_div123 runtime.BenchmarkUint32Div123
export function benchmark_uint32_div123(b: &testing::B) {
    bm_uint32_div(123, b)
}

//go:linkname benchmark_uint32_div763 runtime.BenchmarkUint32Div763
export function benchmark_uint32_div763(b: &testing::B) {
    bm_uint32_div(763, b)
}

//go:linkname benchmark_uint32_div1247 runtime.BenchmarkUint32Div1247
export function benchmark_uint32_div1247(b: &testing::B) {
    bm_uint32_div(1247, b)
}

//go:linkname benchmark_uint32_div9305 runtime.BenchmarkUint32Div9305
export function benchmark_uint32_div9305(b: &testing::B) {
    bm_uint32_div(9305, b)
}

//go:linkname benchmark_uint32_div13307 runtime.BenchmarkUint32Div13307
export function benchmark_uint32_div13307(b: &testing::B) {
    bm_uint32_div(13307, b)
}

//go:linkname benchmark_uint32_div52513 runtime.BenchmarkUint32Div52513
export function benchmark_uint32_div52513(b: &testing::B) {
    bm_uint32_div(52513, b)
}

//go:linkname benchmark_uint32_div60978747 runtime.BenchmarkUint32Div60978747
export function benchmark_uint32_div60978747(b: &testing::B) {
    bm_uint32_div(60978747, b)
}

//go:linkname benchmark_uint32_div106956295 runtime.BenchmarkUint32Div106956295
export function benchmark_uint32_div106956295(b: &testing::B) {
    bm_uint32_div(106956295, b)
}

//go:linkname bm_uint32_mod runtime.bmUint32Mod
function bm_uint32_mod(divisor: uint32, b: &testing::B) {
    let mutable sum: uint32 = 0
    {
        let mutable i = 0
        while i < b.n {
            sum += numerators[i & (NUMERATORS_SIZE - 1)] % divisor
            i += 1
        }
    }
}

//go:linkname benchmark_uint32_mod7 runtime.BenchmarkUint32Mod7
export function benchmark_uint32_mod7(b: &testing::B) {
    bm_uint32_mod(7, b)
}

//go:linkname benchmark_uint32_mod37 runtime.BenchmarkUint32Mod37
export function benchmark_uint32_mod37(b: &testing::B) {
    bm_uint32_mod(37, b)
}

//go:linkname benchmark_uint32_mod123 runtime.BenchmarkUint32Mod123
export function benchmark_uint32_mod123(b: &testing::B) {
    bm_uint32_mod(123, b)
}

//go:linkname benchmark_uint32_mod763 runtime.BenchmarkUint32Mod763
export function benchmark_uint32_mod763(b: &testing::B) {
    bm_uint32_mod(763, b)
}

//go:linkname benchmark_uint32_mod1247 runtime.BenchmarkUint32Mod1247
export function benchmark_uint32_mod1247(b: &testing::B) {
    bm_uint32_mod(1247, b)
}

//go:linkname benchmark_uint32_mod9305 runtime.BenchmarkUint32Mod9305
export function benchmark_uint32_mod9305(b: &testing::B) {
    bm_uint32_mod(9305, b)
}

//go:linkname benchmark_uint32_mod13307 runtime.BenchmarkUint32Mod13307
export function benchmark_uint32_mod13307(b: &testing::B) {
    bm_uint32_mod(13307, b)
}

//go:linkname benchmark_uint32_mod52513 runtime.BenchmarkUint32Mod52513
export function benchmark_uint32_mod52513(b: &testing::B) {
    bm_uint32_mod(52513, b)
}

//go:linkname benchmark_uint32_mod60978747 runtime.BenchmarkUint32Mod60978747
export function benchmark_uint32_mod60978747(b: &testing::B) {
    bm_uint32_mod(60978747, b)
}

//go:linkname benchmark_uint32_mod106956295 runtime.BenchmarkUint32Mod106956295
export function benchmark_uint32_mod106956295(b: &testing::B) {
    bm_uint32_mod(106956295, b)
}

//go:linkname test_usplit runtime.TestUsplit
export function test_usplit(mutable t: &testing::T) {
    let den: uint32 = 1000000
    for x in [0, 1, 999999, 1000000, 1010101, 0xFFFFFFFF] {
        let (q1, r1) = runtime::usplit(x)
        let q2 = x / den
        let r2 = x % den
        if q1 != q2 or r1 != r2 {
            t.errorf("%d/1e6, %d%%1e6 = %d, %d, want %d, %d", x, x, q1, r1, q2, r2)
        }
    }
}

//go:linkname arm_float_write runtime.armFloatWrite
//go:noinline
function arm_float_write(mutable a: &[float; 129]) {
    a[128] = 128.0
}

//go:linkname test_arm_float_big_offset_write runtime.TestArmFloatBigOffsetWrite
export function test_arm_float_big_offset_write(mutable t: &testing::T) {
    let mutable a: [float; 129] = ([float; 129])::zero()
    {
        let mutable i = 0
        while i < 128 {
            a[i] = i as float
            i += 1
        }
    }
    arm_float_write(&a)
    for (i, x) in a {
        if x != i as float {
            t.errorf("bad entry %d:%f\n", i, x)
        }
    }
}

//go:linkname arm_float_read runtime.armFloatRead
//go:noinline
function arm_float_read(a: &[float; 129]) -> float {
    return a[128]
}

//go:linkname test_arm_float_big_offset_read runtime.TestArmFloatBigOffsetRead
export function test_arm_float_big_offset_read(mutable t: &testing::T) {
    let mutable a: [float; 129] = ([float; 129])::zero()
    {
        let mutable i = 0
        while i < 129 {
            a[i] = i as float
            i += 1
        }
    }
    {
        let x = arm_float_read(&a)
        if x != 128.0 {
            t.errorf("bad value %f\n", x)
        }
    }
}

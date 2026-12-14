// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test checks if the compiler's internal constant
// arithmetic correctly rounds up floating-point values
// that become the smallest denormal value.
//
// See also related issue 14553 and test issue14553.go.

// X 0.0.1 — test/fixedbugs/issue14651.x
module main

import fmt
import math

const P149 = 1.0 / (1 << 149)

const P500 = 1.0 / (1 << 500)

const P1074 = P500 * P500 / (1 << 74)

const M0000P149 = 0x0 / 16.0 * P149

const M1000P149 = 0x8 / 16.0 * P149

const M1001P149 = 0x9 / 16.0 * P149

const M1011P149 = 0xb / 16.0 * P149

const M1100P149 = 0xc / 16.0 * P149

const M0000P1074 = 0x0 / 16.0 * P1074

const M1000P1074 = 0x8 / 16.0 * P1074

const M1001P1074 = 0x9 / 16.0 * P1074

const M1011P1074 = 0xb / 16.0 * P1074

const M1100P1074 = 0xc / 16.0 * P1074

function main() {
    test32(M0000P149 as float32, f32(M0000P149))
    test32(M1000P149 as float32, f32(M1000P149))
    test32(M1001P149 as float32, f32(M1001P149))
    test32(M1011P149 as float32, f32(M1011P149))
    test32(M1100P149 as float32, f32(M1100P149))
    test64(M0000P1074 as float, f64(M0000P1074))
    test64(M1000P1074 as float, f64(M1000P1074))
    test64(M1001P1074 as float, f64(M1001P1074))
    test64(M1011P1074 as float, f64(M1011P1074))
    test64(M1100P1074 as float, f64(M1100P1074))
}

function f32(x: float) -> float32 {
    return x as float32
}

function f64(x: float) -> float {
    return x as float
}

function test32(a: float32, b: float32) {
    let abits = math::float32bits(a)
    let bbits = math::float32bits(b)
    if abits != bbits {
        panic(fmt::sprintf("%08x != %08x\n", abits, bbits))
    }
}

function test64(a: float, b: float) {
    let abits = math::float64bits(a)
    let bbits = math::float64bits(b)
    if abits != bbits {
        panic(fmt::sprintf("%016x != %016x\n", abits, bbits))
    }
}

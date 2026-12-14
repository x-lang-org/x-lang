// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/softfloat64_test.go
module runtime_test

import math
import math.rand
import runtime as .
import testing
import unsafe as _

// turn uint64 op into float64 op
function fop(f: (uint64, uint64) -> uint64) -> (float, float) -> float {
    return function(x: float, y: float) -> float {
        let bx = math::float64bits(x)
        let by = math::float64bits(y)
        return math::float64frombits(f(bx, by))
    }
}

function add(x: float, y: float) -> float {
    return x + y
}

function sub(x: float, y: float) -> float {
    return x - y
}

function mul(x: float, y: float) -> float {
    return x * y
}

function div(x: float, y: float) -> float {
    return x / y
}

//go:linkname test_float64 runtime.TestFloat64
export function test_float64(t: &testing::T) {
    let base = [
        0, math::copysign(0, -1), -1, 1, math::nan(), math::inf(+1), math::inf(-1), 0.1, 1.5,
        1.9999999999999998, 1.3333333333333333, 1.1428571428571428, 1.112536929253601e-308,
        -2.662107816930723e-301, 2.662107858822336e-301, 2, 4, 8, 16, 32, 64, 128, 256, 3, 12,
        1234, 123456, -0.1, -1.5, -1.9999999999999998, -1.3333333333333333, -1.1428571428571428,
        -2, -3, 1e-200, 1e-300, 1e-310, 5e-324, 1e-105, 1e-305, 1e+200, 1e+306, 1e+307, 1e+308
    ]
    let mutable all = ([float])::with_length(200)
    all.copy_from(base)
    {
        let mutable i = base.length()
        while i < all.length() {
            all[i] = rand::norm_float64()
            i += 1
        }
    }
    test(t, "+", add, fop(fadd64), all)
    test(t, "-", sub, fop(fsub64), all)
    if GOARCH != "386" {
        test(t, "*", mul, fop(fmul64), all)
        test(t, "/", div, fop(fdiv64), all)
    }
}

// 64 -hw-> 32 -hw-> 64
function trunc32(f: float) -> float {
    return f as float32 as float
}

// 64 -sw->32 -hw-> 64
function to32sw(f: float) -> float {
    return math::float32frombits(f64to32(math::float64bits(f))) as float
}

// 64 -hw->32 -sw-> 64
function to64sw(f: float) -> float {
    return math::float64frombits(f32to64(math::float32bits(f as float32)))
}

// float64 -hw-> int64 -hw-> float64
function hwint64(f: float) -> float {
    return f as int64 as float
}

// float64 -hw-> int32 -hw-> float64
function hwint32(f: float) -> float {
    return f as int32 as float
}

// float64 -sw-> int64 -hw-> float64
function toint64sw(f: float) -> float {
    let (mutable i, ok) = f64toint(math::float64bits(f))
    if not ok {
        i = f as int64
    }
    return i as float
}

// float64 -hw-> int64 -sw-> float64
function fromint64sw(f: float) -> float {
    return math::float64frombits(fintto64(f as int64))
}

let mutable nerr: integer

function err(mutable t: &testing::T, format: string, args: [any]...) {
    t.errorf(format, args...)
    {
        nerr += 1
        if nerr >= 10 {
            t.fatal("too many errors")
        }
    }
}

function test(t: &testing::T, op: string, hw: (float, float) -> float, sw: (float, float) -> float, all: [float]) {
    for f in all {
        for g in all {
            let h = hw(f, g)
            let s = sw(f, g)
            if not same(h, s) {
                err(t, "%g %s %g = sw %g, hw %g\n", f, op, g, s, h)
            }
            testu(t, "to32", trunc32, to32sw, h)
            testu(t, "to64", trunc32, to64sw, h)
            testu(t, "toint64", hwint64, toint64sw, h)
            testu(t, "fromint64", hwint64, fromint64sw, h)
            testcmp(t, f, h)
            testcmp(t, h, f)
            testcmp(t, g, h)
            testcmp(t, h, g)
        }
    }
}

function testu(t: &testing::T, op: string, hw: (float) -> float, sw: (float) -> float, v: float) {
    let h = hw(v)
    let s = sw(v)
    if not same(h, s) {
        err(t, "%s %g = sw %g, hw %g\n", op, v, s, h)
    }
}

function hwcmp(f: float, g: float) -> (integer, boolean) {
    when {
        f < g => {
            return (-1, false)
        }
        f > g => {
            return (+1, false)
        }
        f == g => {
            return (0, false)
        }
    }
    return (0, true)
}

function testcmp(t: &testing::T, f: float, g: float) {
    let (hcmp, hisnan) = hwcmp(f, g)
    let (scmp, sisnan) = fcmp64(math::float64bits(f), math::float64bits(g))
    if hcmp as int32 != scmp or hisnan != sisnan {
        err(t, "cmp(%g, %g) = sw %v, %v, hw %v, %v\n", f, g, scmp, sisnan, hcmp, hisnan)
    }
}

function same(f: float, g: float) -> boolean {
    if math::is_nan(f) and math::is_nan(g) {
        return true
    }
    if math::copysign(1, f) != math::copysign(1, g) {
        return false
    }
    return f == g
}

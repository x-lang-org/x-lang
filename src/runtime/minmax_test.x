// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/minmax_test.go
module runtime_test

import math
import strings
import testing
import unsafe

let zero = math::copysign(0, +1)

//go:linkname neg_zero runtime.negZero
let neg_zero = math::copysign(0, -1)

let inf = math::inf(+1)

//go:linkname neg_inf runtime.negInf
let neg_inf = math::inf(-1)

let nan = math::nan()

let tests: [struct { min: float, max: float }] = [
    struct { min: float, max: float } { min: 1, max: 2 },
    struct { min: float, max: float } { min: -2, max: 1 },
    struct { min: float, max: float } { min: neg_zero, max: zero },
    struct { min: float, max: float } { min: zero, max: inf },
    struct { min: float, max: float } { min: neg_inf, max: zero },
    struct { min: float, max: float } { min: neg_inf, max: inf },
    struct { min: float, max: float } { min: 1, max: inf },
    struct { min: float, max: float } { min: neg_inf, max: 1 }
]

let all = [1, 2, -1, -2, zero, neg_zero, inf, neg_inf, nan]

function eq(x: float, y: float) -> boolean {
    return x == y and math::signbit(x) == math::signbit(y)
}

//go:linkname test_min_float runtime.TestMinFloat
export function test_min_float(mutable t: &testing::T) {
    for tt in tests {
        {
            let z = min(tt.min, tt.max)
            if not eq(z, tt.min) {
                t.errorf("min(%v, %v) = %v, want %v", tt.min, tt.max, z, tt.min)
            }
        }
        {
            let z = min(tt.max, tt.min)
            if not eq(z, tt.min) {
                t.errorf("min(%v, %v) = %v, want %v", tt.max, tt.min, z, tt.min)
            }
        }
    }
    for x in all {
        {
            let z = min(nan, x)
            if not math::is_nan(z) {
                t.errorf("min(%v, %v) = %v, want %v", nan, x, z, nan)
            }
        }
        {
            let z = min(x, nan)
            if not math::is_nan(z) {
                t.errorf("min(%v, %v) = %v, want %v", nan, x, z, nan)
            }
        }
    }
}

//go:linkname test_max_float runtime.TestMaxFloat
export function test_max_float(mutable t: &testing::T) {
    for tt in tests {
        {
            let z = max(tt.min, tt.max)
            if not eq(z, tt.max) {
                t.errorf("max(%v, %v) = %v, want %v", tt.min, tt.max, z, tt.max)
            }
        }
        {
            let z = max(tt.max, tt.min)
            if not eq(z, tt.max) {
                t.errorf("max(%v, %v) = %v, want %v", tt.max, tt.min, z, tt.max)
            }
        }
    }
    for x in all {
        {
            let z = max(nan, x)
            if not math::is_nan(z) {
                t.errorf("max(%v, %v) = %v, want %v", nan, x, z, nan)
            }
        }
        {
            let z = max(x, nan)
            if not math::is_nan(z) {
                t.errorf("max(%v, %v) = %v, want %v", nan, x, z, nan)
            }
        }
    }
}

// test_min_max tests that min/max behave correctly on every pair of
// values in vals.
// vals should be a sequence of values in strictly ascending order.
function test_min_max<T: integer | uint8 | string>(mutable t: &testing::T, vals: [T]...) {
    for (i, x) in vals {
        for y in vals[i + 1..] {
            if not (x < y) {
                t.fatalf("values out of order: !(%v < %v)", x, y)
            }
            {
                let z = min(x, y)
                if z != x {
                    t.errorf("min(%v, %v) = %v, want %v", x, y, z, x)
                }
            }
            {
                let z = min(y, x)
                if z != x {
                    t.errorf("min(%v, %v) = %v, want %v", y, x, z, x)
                }
            }
            {
                let z = max(x, y)
                if z != y {
                    t.errorf("max(%v, %v) = %v, want %v", x, y, z, y)
                }
            }
            {
                let z = max(y, x)
                if z != y {
                    t.errorf("max(%v, %v) = %v, want %v", y, x, z, y)
                }
            }
        }
    }
}

//go:linkname test_min_max_int runtime.TestMinMaxInt
export function test_min_max_int(t: &testing::T) {
    test_min_max<integer>(t, -7, 0, 9)
}

//go:linkname test_min_max_uint8 runtime.TestMinMaxUint8
export function test_min_max_uint8(t: &testing::T) {
    test_min_max<uint8>(t, 0, 1, 2, 4, 7)
}

//go:linkname test_min_max_string runtime.TestMinMaxString
export function test_min_max_string(t: &testing::T) {
    test_min_max<string>(t, "a", "b", "c")
}

//go:linkname test_min_max_string_ties runtime.TestMinMaxStringTies
// test_min_max_string_ties ensures that min(a, b) returns a when a == b.
export function test_min_max_string_ties(mutable t: &testing::T) {
    let s = "xxx"
    let x = strings::split(s, "")
    let test = function(i: integer, j: integer, k: integer) {
        {
            let z = min(x[i], x[j], x[k])
            if unsafe::string_data(z) != unsafe::string_data(x[i]) {
                t.errorf("min(x[%v], x[%v], x[%v]) = %p, want %p", i, j, k, unsafe::string_data(z), unsafe::string_data(x[i]))
            }
        }
        {
            let z = max(x[i], x[j], x[k])
            if unsafe::string_data(z) != unsafe::string_data(x[i]) {
                t.errorf("max(x[%v], x[%v], x[%v]) = %p, want %p", i, j, k, unsafe::string_data(z), unsafe::string_data(x[i]))
            }
        }
    }
    test(0, 1, 2)
    test(0, 2, 1)
    test(1, 0, 2)
    test(1, 2, 0)
    test(2, 0, 1)
    test(2, 1, 0)
}

//go:linkname benchmark_min_float runtime.BenchmarkMinFloat
export function benchmark_min_float(b: &testing::B) {
    let mutable m: float = 0
    {
        let mutable i = 0
        while i < b.n {
            for f in all {
                m = min(m, f)
            }
            i += 1
        }
    }
}

//go:linkname benchmark_max_float runtime.BenchmarkMaxFloat
export function benchmark_max_float(b: &testing::B) {
    let mutable m: float = 0
    {
        let mutable i = 0
        while i < b.n {
            for f in all {
                m = max(m, f)
            }
            i += 1
        }
    }
}

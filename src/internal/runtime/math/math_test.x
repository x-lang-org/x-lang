// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/math/math_test.go
module math_test

import internal.runtime.math as .
import testing
import unsafe as _

export const UINTPTR_SIZE = 32 << (~(0 as uintptr) >> 63)

struct MulUintptrTest {
    a: uintptr,
    b: uintptr,
    overflow: boolean,
}

//go:linkname mul_uintptr_tests internal/runtime/math.mulUintptrTests
let mul_uintptr_tests: [MulUintptrTest] = [
    MulUintptrTest { a: 0, b: 0, overflow: false },
    MulUintptrTest { a: 1000, b: 1000, overflow: false },
    MulUintptrTest { a: MAX_UINTPTR, b: 0, overflow: false },
    MulUintptrTest { a: MAX_UINTPTR, b: 1, overflow: false },
    MulUintptrTest { a: MAX_UINTPTR / 2, b: 2, overflow: false },
    MulUintptrTest { a: MAX_UINTPTR / 2, b: 3, overflow: true },
    MulUintptrTest { a: MAX_UINTPTR, b: 10, overflow: true },
    MulUintptrTest { a: MAX_UINTPTR, b: 100, overflow: true },
    MulUintptrTest { a: MAX_UINTPTR / 100, b: 100, overflow: false },
    MulUintptrTest { a: MAX_UINTPTR / 1000, b: 1001, overflow: true },
    MulUintptrTest { a: (1 << (UINTPTR_SIZE / 2)) - 1, b: (1 << (UINTPTR_SIZE / 2)) - 1, overflow: false },
    MulUintptrTest { a: 1 << (UINTPTR_SIZE / 2), b: 1 << (UINTPTR_SIZE / 2), overflow: true },
    MulUintptrTest { a: MAX_UINTPTR >> 32, b: MAX_UINTPTR >> 32, overflow: false },
    MulUintptrTest { a: MAX_UINTPTR, b: MAX_UINTPTR, overflow: true }
]

//go:linkname test_mul_uintptr internal/runtime/math.TestMulUintptr
export function test_mul_uintptr(mutable t: &testing::T) {
    for test in mul_uintptr_tests {
        let mutable a = test.a
        let mutable b = test.b
        {
            let mutable i = 0
            while i < 2 {
                let (mul, overflow) = mul_uintptr(a, b)
                if mul != a * b or overflow != test.overflow {
                    t.errorf("MulUintptr(%v, %v) = %v, %v want %v, %v", a, b, mul, overflow, a * b, test.overflow)
                }
                (a, b) = (b, a)
                i += 1
            }
        }
    }
}

//go:linkname sink_uintptr internal/runtime/math.SinkUintptr
export let mutable sink_uintptr: uintptr

//go:linkname sink_bool internal/runtime/math.SinkBool
export let mutable sink_bool: boolean

let mutable x: uintptr

let mutable y: uintptr

//go:linkname benchmark_mul_uintptr internal/runtime/math.BenchmarkMulUintptr
export function benchmark_mul_uintptr(mutable b: &testing::B) {
    (x, y) = (1, 2)
    b.run("small", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable overflow: boolean = false
                (sink_uintptr, overflow) = mul_uintptr(x, y)
                if overflow {
                    sink_uintptr = 0
                }
                i += 1
            }
        }
    })
    (x, y) = (MAX_UINTPTR, MAX_UINTPTR - 1)
    b.run("large", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let mutable overflow: boolean = false
                (sink_uintptr, overflow) = mul_uintptr(x, y)
                if overflow {
                    sink_uintptr = 0
                }
                i += 1
            }
        }
    })
}

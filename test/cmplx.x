// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that incorrect invocations of the complex predeclared function are detected.
// Does not compile.

// X 0.0.1 — test/cmplx.x
module main

export type Float32 = float32

export type Float64 = float

export type Complex64 = complex32

export type Complex128 = complex64

let mutable f32_inner: float32

let mutable f64_inner: float

export let mutable f32: Float32

export let mutable f64: Float64

let mutable c64_inner: complex32

let mutable c128_inner: complex64

export let mutable c64: Complex64

export let mutable c128: Complex128

export function f1() -> integer {
    return 1
}

export function f3() -> (integer, integer, integer) {
    return (1, 2, 3)
}

function main() {
    c64_inner = complex(f32_inner, f32_inner)
    c128_inner = complex(f64_inner, f64_inner)
    _ = 0 as complex64
    _ = complex(f32_inner, f64_inner)
    _ = complex(f64_inner, f32_inner)
    _ = complex(f32_inner, f32)
    _ = complex(f32, f32_inner)
    _ = complex(f64_inner, f64)
    _ = complex(f64, f64_inner)
    _ = complex(f1())
    _ = complex(f3())
    _ = complex()
    c128_inner = complex(f32_inner, f32_inner)
    c64_inner = complex(f64_inner, f64_inner)
    c64_inner = complex(1.0, 2.0)
    c128_inner = complex(1.0, 2.0)
    c64 = complex(1.0, 2.0)
    c128 = complex(1.0, 2.0)
    c64 = complex(f32_inner, f32_inner)
    c128 = complex(f64_inner, f64_inner)
}

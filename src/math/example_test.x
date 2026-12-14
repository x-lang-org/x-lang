// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/example_test.go
module math_test

import fmt
import math
import unsafe as _

//go:linkname example_acos math.ExampleAcos
export function example_acos() {
    fmt::printf("%.2f", math::acos(1))
}

//go:linkname example_acosh math.ExampleAcosh
export function example_acosh() {
    fmt::printf("%.2f", math::acosh(1))
}

//go:linkname example_asin math.ExampleAsin
export function example_asin() {
    fmt::printf("%.2f", math::asin(0))
}

//go:linkname example_asinh math.ExampleAsinh
export function example_asinh() {
    fmt::printf("%.2f", math::asinh(0))
}

//go:linkname example_atan math.ExampleAtan
export function example_atan() {
    fmt::printf("%.2f", math::atan(0))
}

//go:linkname example_atan2 math.ExampleAtan2
export function example_atan2() {
    fmt::printf("%.2f", math::atan2(0, 0))
}

//go:linkname example_atanh math.ExampleAtanh
export function example_atanh() {
    fmt::printf("%.2f", math::atanh(0))
}

//go:linkname example_copysign math.ExampleCopysign
export function example_copysign() {
    fmt::printf("%.2f", math::copysign(3.2, -1))
}

//go:linkname example_cos math.ExampleCos
export function example_cos() {
    fmt::printf("%.2f", math::cos(math::PI / 2))
}

//go:linkname example_cosh math.ExampleCosh
export function example_cosh() {
    fmt::printf("%.2f", math::cosh(0))
}

//go:linkname example_sin math.ExampleSin
export function example_sin() {
    fmt::printf("%.2f", math::sin(math::PI))
}

//go:linkname example_sincos math.ExampleSincos
export function example_sincos() {
    let (sin, cos) = math::sincos(0)
    fmt::printf("%.2f, %.2f", sin, cos)
}

//go:linkname example_sinh math.ExampleSinh
export function example_sinh() {
    fmt::printf("%.2f", math::sinh(0))
}

//go:linkname example_tan math.ExampleTan
export function example_tan() {
    fmt::printf("%.2f", math::tan(0))
}

//go:linkname example_tanh math.ExampleTanh
export function example_tanh() {
    fmt::printf("%.2f", math::tanh(0))
}

//go:linkname example_sqrt math.ExampleSqrt
export function example_sqrt() {
    const A = 3
    const B = 4
    let c = math::sqrt(A * A + B * B)
    fmt::printf("%.1f", c)
}

//go:linkname example_ceil math.ExampleCeil
export function example_ceil() {
    let c = math::ceil(1.49)
    fmt::printf("%.1f", c)
}

//go:linkname example_floor math.ExampleFloor
export function example_floor() {
    let c = math::floor(1.51)
    fmt::printf("%.1f", c)
}

//go:linkname example_pow math.ExamplePow
export function example_pow() {
    let c = math::pow(2, 3)
    fmt::printf("%.1f", c)
}

//go:linkname example_pow10 math.ExamplePow10
export function example_pow10() {
    let c = math::pow10(2)
    fmt::printf("%.1f", c)
}

//go:linkname example_round math.ExampleRound
export function example_round() {
    let p = math::round(10.5)
    fmt::printf("%.1f\n", p)
    let n = math::round(-10.5)
    fmt::printf("%.1f\n", n)
}

//go:linkname example_round_to_even math.ExampleRoundToEven
export function example_round_to_even() {
    let u = math::round_to_even(11.5)
    fmt::printf("%.1f\n", u)
    let d = math::round_to_even(12.5)
    fmt::printf("%.1f\n", d)
}

//go:linkname example_log math.ExampleLog
export function example_log() {
    let x = math::log(1)
    fmt::printf("%.1f\n", x)
    let y = math::log(2.7183)
    fmt::printf("%.1f\n", y)
}

//go:linkname example_log2 math.ExampleLog2
export function example_log2() {
    fmt::printf("%.1f", math::log2(256))
}

//go:linkname example_log10 math.ExampleLog10
export function example_log10() {
    fmt::printf("%.1f", math::log10(100))
}

//go:linkname example_remainder math.ExampleRemainder
export function example_remainder() {
    fmt::printf("%.1f", math::remainder(100, 30))
}

//go:linkname example_mod math.ExampleMod
export function example_mod() {
    let c = math::mod(7, 4)
    fmt::printf("%.1f", c)
}

//go:linkname example_abs math.ExampleAbs
export function example_abs() {
    let x = math::abs(-2)
    fmt::printf("%.1f\n", x)
    let y = math::abs(2)
    fmt::printf("%.1f\n", y)
}

//go:linkname example_dim math.ExampleDim
export function example_dim() {
    fmt::printf("%.2f\n", math::dim(4, -2))
    fmt::printf("%.2f\n", math::dim(-4, 2))
}

//go:linkname example_exp math.ExampleExp
export function example_exp() {
    fmt::printf("%.2f\n", math::exp(1))
    fmt::printf("%.2f\n", math::exp(2))
    fmt::printf("%.2f\n", math::exp(-1))
}

//go:linkname example_exp2 math.ExampleExp2
export function example_exp2() {
    fmt::printf("%.2f\n", math::exp2(1))
    fmt::printf("%.2f\n", math::exp2(-3))
}

//go:linkname example_expm1 math.ExampleExpm1
export function example_expm1() {
    fmt::printf("%.6f\n", math::expm1(0.01))
    fmt::printf("%.6f\n", math::expm1(-1))
}

//go:linkname example_trunc math.ExampleTrunc
export function example_trunc() {
    fmt::printf("%.2f\n", math::trunc(math::PI))
    fmt::printf("%.2f\n", math::trunc(-1.2345))
}

//go:linkname example_cbrt math.ExampleCbrt
export function example_cbrt() {
    fmt::printf("%.2f\n", math::cbrt(8))
    fmt::printf("%.2f\n", math::cbrt(27))
}

//go:linkname example_modf math.ExampleModf
export function example_modf() {
    let (mutable int_val, mutable frac) = math::modf(3.14)
    fmt::printf("%.2f, %.2f\n", int_val, frac)
    (int_val, frac) = math::modf(-2.71)
    fmt::printf("%.2f, %.2f\n", int_val, frac)
}

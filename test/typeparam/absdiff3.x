// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// absdiff example using a function argument rather than attaching an
// Abs method to a structure containing base types.

// X 0.0.1 — test/typeparam/absdiff3.x
module main

import fmt
import math

export interface Numeric = OrderedNumeric | Complex

// abs_difference computes the absolute value of the difference of
// a and b, where the absolute value is determined by the abs function.
function abs_difference<T: Numeric>(a: T, b: T, abs: (T) -> T) -> T {
    return abs(a - b)
}

// OrderedNumeric matches numeric types that support the < operator.
export interface OrderedNumeric = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

export function abs<T: OrderedNumeric>(a: T) -> T {
    if a < 0 {
        return -a
    }
    return a
}

// Complex matches the two complex types, which do not have a < operator.
export interface Complex = complex32 | complex64

function realimag(x: any) -> (float, float) {
    let mutable re: float = 0.0
    let mutable im: float = 0.0
    when x is {
        complex32 as z => {
            re = z.real() as float
            im = z.imag() as float
        }
        complex64 as z => {
            re = z.real()
            im = z.imag()
        }
        _ => {
            panic("unknown complex type")
        }
    }
    return (re, im)
}

export function complex_abs<T: Complex>(a: T) -> T {
    let (r, i) = realimag(a)
    let d = math::sqrt(r * r + i * i)
    return complex(d, 0) as T
}

// ordered_abs_difference returns the absolute value of the difference
// between a and b, where a and b are of an ordered type.
export function ordered_abs_difference<T: OrderedNumeric>(a: T, b: T) -> T {
    return abs_difference(a, b, abs<T>)
}

// complex_abs_difference returns the absolute value of the difference
// between a and b, where a and b are of a complex type.
export function complex_abs_difference<T: Complex>(a: T, b: T) -> T {
    return abs_difference(a, b, complex_abs<T>)
}

function main() {
    {
        let got = ordered_abs_difference(1.0, -2.0)
        let want = 3.0
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = ordered_abs_difference(-1.0, 2.0)
        let want = 3.0
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = ordered_abs_difference(-20, 15)
        let want = 35
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = complex_abs_difference(5.0 + 2.0i, 2.0 - 2.0i)
        let want = 5 + 0i
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
    {
        let got = complex_abs_difference(2.0 - 2.0i, 5.0 + 2.0i)
        let want = 5 + 0i
        if got != want {
            panic(fmt::sprintf("got = %v, want = %v", got, want))
        }
    }
}

// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// absdiff example in which an Abs method is attached to a generic type, which is a
// structure with a single field that may be a list of possible basic types.

// X 0.0.1 — test/typeparam/absdiff2.x
module main

import fmt
import math

export interface Numeric = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | complex32 | complex64

// NumericAbs matches a struct containing a numeric type that has an Abs method.
interface NumericAbs<T: Numeric> {
    // satisfies: struct { export value_: T }
    function abs() -> T
    function value() -> T
}

// abs_difference computes the absolute value of the difference of
// a and b, where the absolute value is determined by the Abs method.
function abs_difference<T: Numeric, U: NumericAbs<T>>(a: U, b: U) -> T {
    let d = a.value() - b.value()
    let dt = U { value_: d }
    return dt.abs()
}

// OrderedNumeric matches numeric types that support the < operator.
interface OrderedNumeric = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

// Complex matches the two complex types, which do not have a < operator.
export interface Complex = complex32 | complex64

// OrderedAbs is a helper type that defines an Abs method for
// a struct containing an ordered numeric type.
struct OrderedAbs<T: OrderedNumeric> {
    export value_: T,
}

export function (a: OrderedAbs<T>).abs() -> T {
    if a.value_ < 0 {
        return -a.value_
    }
    return a.value_
}

export function (a: OrderedAbs<T>).value() -> T {
    return a.value_
}

// ComplexAbs is a helper type that defines an Abs method for
// a struct containing a complex type.
struct ComplexAbs<T: Complex> {
    export value_: T,
}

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

export function (a: ComplexAbs<T>).abs() -> T {
    let (r, i) = realimag(a.value_)
    let d = math::sqrt(r * r + i * i)
    return complex(d, 0) as T
}

export function (a: ComplexAbs<T>).value() -> T {
    return a.value_
}

// ordered_abs_difference returns the absolute value of the difference
// between a and b, where a and b are of an ordered type.
export function ordered_abs_difference<T: OrderedNumeric>(a: T, b: T) -> T {
    return abs_difference(OrderedAbs<T> { value_: a }, OrderedAbs<T> { value_: b })
}

// complex_abs_difference returns the absolute value of the difference
// between a and b, where a and b are of a complex type.
export function complex_abs_difference<T: Complex>(a: T, b: T) -> T {
    return abs_difference(ComplexAbs<T> { value_: a }, ComplexAbs<T> { value_: b })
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

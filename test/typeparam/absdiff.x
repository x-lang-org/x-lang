// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/absdiff.x
module main

export interface Numeric = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | complex32 | complex64

// NumericAbs matches numeric types with an Abs method.
interface NumericAbs<T> extends Numeric {
    function abs() -> T
}

// AbsDifference computes the absolute value of the difference of
// a and b, where the absolute value is determined by the Abs method.
function abs_difference<T: NumericAbs<T>>(a: T, b: T) -> T {
    let d = a - b
    return d.abs()
}

// OrderedNumeric matches numeric types that support the < operator.
interface OrderedNumeric = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

// Complex matches the two complex types, which do not have a < operator.
export interface Complex = complex32 | complex64

function main() {
}

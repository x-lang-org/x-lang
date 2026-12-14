// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cmp provides types and functions related to comparing
// ordered values.

// Translated from go1.27.5 src/cmp/cmp.go
module cmp

// Ordered is a constraint that permits any ordered type: any type
// that supports the operators < <= >= >.
// If future releases of Go add new ordered types,
// this constraint will be modified to include them.
// Note that floating-point types may contain NaN ("not-a-number") values.
// An operator such as == or < will always report false when
// comparing a NaN value with any other value, NaN or not.
// See the `compare` function for a consistent way to compare NaN values.
export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

// less reports whether x is less than y.
// For floating-point types, a NaN is considered less than any non-NaN,
// and -0.0 is not less than (is equal to) 0.0.
export function less<T: Ordered>(x: T, y: T) -> boolean {
    return (is_nan(x) and not is_nan(y)) or x < y
}

// compare returns
// -1 if x is less than y,
// 0 if x equals y,
// +1 if x is greater than y.
// For floating-point types, a NaN is considered less than any non-NaN,
// a NaN is considered equal to a NaN, and -0.0 is equal to 0.0.
export function compare<T: Ordered>(x: T, y: T) -> integer {
    let x_nan = is_nan(x)
    let y_nan = is_nan(y)
    if x_nan {
        if y_nan {
            return 0
        }
        return -1
    }
    if y_nan {
        return +1
    }
    if x < y {
        return -1
    }
    if x > y {
        return +1
    }
    return 0
}

// is_nan reports whether x is a NaN without requiring the math package.
// This will always return false if T is not floating-point.
function is_nan<T: Ordered>(x: T) -> boolean {
    return x != x
}

// or_else returns the first of its arguments that is not equal to the zero value.
// If no argument is non-zero, it returns the zero value.
export function or_else<T: Comparable>(vals: [T]...) -> T {
    let zero: T = T::zero()
    for val in vals {
        if val != zero {
            return val
        }
    }
    return zero
}

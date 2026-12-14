// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package subtle implements functions that are often useful in cryptographic
// code but require careful thought to use correctly.

// Translated from go1.27.5 src/crypto/subtle/constant_time.go
module subtle

import crypto.internal.constanttime
import crypto.internal.fips140.subtle

// constant_time_compare returns 1 if the two slices, x and y, have equal contents
// and 0 otherwise. The time taken is a function of the length of the slices and
// is independent of the contents. If the lengths of x and y do not match it
// returns 0 immediately.
export function constant_time_compare(x: [byte], y: [byte]) -> integer {
    return subtle::constant_time_compare(x, y)
}

// constant_time_select returns x if v == 1 and y if v == 0.
// Its behavior is undefined if v takes any other value.
export function constant_time_select(v: integer, x: integer, y: integer) -> integer {
    return constanttime::select(v, x, y)
}

// constant_time_byte_eq returns 1 if x == y and 0 otherwise.
export function constant_time_byte_eq(x: uint8, y: uint8) -> integer {
    return constanttime::byte_eq(x, y)
}

// constant_time_eq returns 1 if x == y and 0 otherwise.
export function constant_time_eq(x: int32, y: int32) -> integer {
    return constanttime::eq(x, y)
}

// constant_time_copy copies the contents of y into x (a slice of equal length)
// if v == 1. If v == 0, x is left unchanged. Its behavior is undefined if v
// takes any other value.
export function constant_time_copy(v: integer, x: [byte], y: [byte]) {
    subtle::constant_time_copy(v, x, y)
}

// constant_time_less_or_eq returns 1 if x <= y and 0 otherwise.
// Its behavior is undefined if x or y are negative or > 2**31 - 1.
export function constant_time_less_or_eq(x: integer, y: integer) -> integer {
    return constanttime::less_or_eq(x, y)
}

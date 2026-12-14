// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/constanttime/constant_time.go
module constanttime

// select returns x if v == 1 and y if v == 0.
// Its behavior is undefined if v takes any other value.
export function select(mutable v: integer, x: integer, y: integer) -> integer {
    v = bool_to_uint8(v != 0) as integer
    return (~(v - 1) & x) | ((v - 1) & y)
}

// byte_eq returns 1 if x == y and 0 otherwise.
export function byte_eq(x: uint8, y: uint8) -> integer {
    return bool_to_uint8(x == y) as integer
}

// eq returns 1 if x == y and 0 otherwise.
export function eq(x: int32, y: int32) -> integer {
    return bool_to_uint8(x == y) as integer
}

// less_or_eq returns 1 if x <= y and 0 otherwise.
// Its behavior is undefined if x or y are negative or > 2**31 - 1.
export function less_or_eq(x: integer, y: integer) -> integer {
    return bool_to_uint8(x <= y) as integer
}

// bool_to_uint8 is a compiler intrinsic.
// It returns 1 for true and 0 for false.
function bool_to_uint8(b: boolean) -> uint8 {
    panic("unreachable; must be intrinsicified")
}

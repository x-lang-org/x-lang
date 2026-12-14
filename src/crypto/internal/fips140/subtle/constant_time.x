// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/constant_time.go
module subtle

import crypto.internal.constanttime
import crypto.internal.fips140deps.byteorder
import math.bits
import unsafe as _

//go:linkname constant_time_compare crypto/internal/fips140/subtle.ConstantTimeCompare
// constant_time_compare returns 1 if the two slices, x and y, have equal contents
// and 0 otherwise. The time taken is a function of the length of the slices and
// is independent of the contents. If the lengths of x and y do not match it
// returns 0 immediately.
export function constant_time_compare(x: [byte], y: [byte]) -> integer {
    if x.length() != y.length() {
        return 0
    }
    let mutable v: byte = 0
    {
        let mutable i = 0
        while i < x.length() {
            v |= x[i] ^ y[i]
            i += 1
        }
    }
    return constanttime::byte_eq(v, 0)
}

//go:linkname constant_time_less_or_eq_bytes crypto/internal/fips140/subtle.ConstantTimeLessOrEqBytes
// constant_time_less_or_eq_bytes returns 1 if x <= y and 0 otherwise. The comparison
// is lexicographical, or big-endian. The time taken is a function of the length of
// the slices and is independent of the contents. If the lengths of x and y do not
// match it returns 0 immediately.
export function constant_time_less_or_eq_bytes(mutable x: [byte], mutable y: [byte]) -> integer {
    if x.length() != y.length() {
        return 0
    }
    let mutable b: uint64 = 0
    while x.length() > 8 {
        let x0 = byteorder::be_uint64(x[x.length() - 8..])
        let y0 = byteorder::be_uint64(y[y.length() - 8..])
        (_, b) = bits::sub64(y0, x0, b)
        x = x[..<x.length() - 8]
        y = y[..<y.length() - 8]
    }
    if x.length() > 0 {
        let xb = ([byte])::with_length(8)
        let yb = ([byte])::with_length(8)
        xb[8 - x.length()..].copy_from(x)
        yb[8 - y.length()..].copy_from(y)
        let x0 = byteorder::be_uint64(xb)
        let y0 = byteorder::be_uint64(yb)
        (_, b) = bits::sub64(y0, x0, b)
    }
    return (b ^ 1) as integer
}

//go:linkname constant_time_copy crypto/internal/fips140/subtle.ConstantTimeCopy
// constant_time_copy copies the contents of y into x (a slice of equal length)
// if v == 1. If v == 0, x is left unchanged. Its behavior is undefined if v
// takes any other value.
export function constant_time_copy(v: integer, mutable x: [byte], y: [byte]) {
    if x.length() != y.length() {
        panic("subtle: slices have different lengths")
    }
    let xmask = (v - 1) as byte
    let ymask = (~(v - 1)) as byte
    {
        let mutable i = 0
        while i < x.length() {
            x[i] = (x[i] & xmask) | (y[i] & ymask)
            i += 1
        }
    }
}

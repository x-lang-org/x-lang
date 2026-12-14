// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements multi-precision decimal numbers.
// The implementation is for float to decimal conversion only;
// not general purpose use.
// The only operations are precise conversion from binary to
// decimal and rounding.
//
// The key observation and some code (shr) is borrowed from
// strconv/decimal.go: conversion of binary fractional values can be done
// precisely in multi-precision decimal because 2 divides 10 (required for
// >> of mantissa); but conversion of decimal floating-point values cannot
// be done precisely in binary representation.
//
// In contrast to strconv/decimal.go, only right shift is implemented in
// decimal format - left shift can be done precisely in binary format.

// Translated from go1.27.5 src/math/big/decimal.go
module big

import unsafe as _

// A decimal represents an unsigned floating-point number in decimal representation.
// The value of a non-zero decimal d is d.mant * 10**d.exp with 0.1 <= d.mant < 1,
// with the most-significant mantissa digit at index 0. For the zero decimal, the
// mantissa length and exponent are 0.
// The zero value for decimal represents a ready-to-use 0.0.
struct Decimal {
    mant: [byte],
    exp: integer,
}

// Decimal.at returns the i'th mantissa digit, starting with the most significant digit at 0.
function (d: &Decimal).at(i: integer) -> byte {
    if 0 <= i and i < d.mant.length() {
        return d.mant[i]
    }
    return '0'
}

// Maximum shift amount that can be done in one pass without overflow.
// A Word has _W bits and (1<<maxShift - 1)*10 + 9 must fit into Word.
const MAX_SHIFT = W - 4

// Init initializes x to the decimal representation of m << shift (for
// shift >= 0), or m >> -shift (for shift < 0).
function (mutable x: &Decimal).init(mutable m: Nat, mutable shift: integer) {
    if m.length() == 0 {
        x.mant = x.mant[..<0]
        x.exp = 0
        return
    }
    if shift < 0 {
        let ntz = m.trailing_zero_bits()
        let mutable s = (-shift) as uint
        if s >= ntz {
            s = ntz
        }
        m = (nil as Nat).rsh(m, s)
        shift += s as integer
    }
    if shift > 0 {
        m = (nil as Nat).lsh(m, shift as uint)
        shift = 0
    }
    let s = m.utoa(10)
    let mutable n = s.length()
    x.exp = n
    while n > 0 and s[n - 1] == '0' {
        n -= 1
    }
    x.mant = x.mant[..<0].extend(s[..<n])
    if shift < 0 {
        while shift < -MAX_SHIFT {
            rsh(x, MAX_SHIFT)
            shift += MAX_SHIFT
        }
        rsh(x, (-shift) as uint)
    }
}

// rsh implements x >> s, for s <= maxShift.
function rsh(mutable x: &Decimal, s: uint) {
    let mutable r = 0
    let mutable n: Word = 0
    while n >> s == 0 and r < x.mant.length() {
        let ch = x.mant[r] as Word
        r += 1
        n = n * 10 + ch - '0'
    }
    if n == 0 {
        x.mant = x.mant[..<0]
        return
    }
    while n >> s == 0 {
        r += 1
        n *= 10
    }
    x.exp += 1 - r
    let mutable w = 0
    let mask = ((1 as Word) << s) - 1
    while r < x.mant.length() {
        let ch = x.mant[r] as Word
        r += 1
        let d = n >> s
        n &= mask
        x.mant[w] = (d + '0') as byte
        w += 1
        n = n * 10 + ch - '0'
    }
    while n > 0 and w < x.mant.length() {
        let d = n >> s
        n &= mask
        x.mant[w] = (d + '0') as byte
        w += 1
        n = n * 10
    }
    x.mant = x.mant[..<w]
    while n > 0 {
        let d = n >> s
        n &= mask
        x.mant = x.mant.appending((d + '0') as byte)
        n = n * 10
    }
    trim(x)
}

export function (x: &Decimal).string() -> string {
    if x.mant.length() == 0 {
        return "0"
    }
    let mutable buf: [byte] = nil
    when {
        x.exp <= 0 => {
            buf = ([byte])::with_capacity(2 + -x.exp + x.mant.length())
            buf = buf.extend("0.")
            buf = append_zeros(buf, -x.exp)
            buf = buf.extend(x.mant)
        }
        x.exp < x.mant.length() => {
            buf = ([byte])::with_capacity(1 + x.mant.length())
            buf = buf.extend(x.mant[..<x.exp])
            buf = buf.appending('.')
            buf = buf.extend(x.mant[x.exp..])
        }
        _ => {
            buf = ([byte])::with_capacity(x.exp)
            buf = buf.extend(x.mant)
            buf = append_zeros(buf, x.exp - x.mant.length())
        }
    }
    return buf as string
}

//go:linkname append_zeros math/big.appendZeros
// append_zeros appends n 0 digits to buf and returns buf.
function append_zeros(mutable buf: [byte], mutable n: integer) -> [byte] {
    while n > 0 {
        buf = buf.appending('0')
        n -= 1
    }
    return buf
}

//go:linkname should_round_up math/big.shouldRoundUp
// should_round_up reports if x should be rounded up
// if shortened to n digits. n must be a valid index
// for x.mant.
function should_round_up(x: &Decimal, n: integer) -> boolean {
    if x.mant[n] == '5' and n + 1 == x.mant.length() {
        return n > 0 and (x.mant[n - 1] - '0') & 1 != 0
    }
    return x.mant[n] >= '5'
}

// Decimal.round sets x to (at most) n mantissa digits by rounding it
// to the nearest even value with n (or fever) mantissa digits.
// If n < 0, x remains unchanged.
function (mutable x: &Decimal).round(n: integer) {
    if n < 0 or n >= x.mant.length() {
        return
    }
    if should_round_up(x, n) {
        x.round_up(n)
    } else {
        x.round_down(n)
    }
}

function (mutable x: &Decimal).round_up(mutable n: integer) {
    if n < 0 or n >= x.mant.length() {
        return
    }
    while n > 0 and x.mant[n - 1] >= '9' {
        n -= 1
    }
    if n == 0 {
        x.mant[0] = '1'
        x.mant = x.mant[..<1]
        x.exp += 1
        return
    }
    x.mant[n - 1] += 1
    x.mant = x.mant[..<n]
}

function (mutable x: &Decimal).round_down(n: integer) {
    if n < 0 or n >= x.mant.length() {
        return
    }
    x.mant = x.mant[..<n]
    trim(x)
}

// trim cuts off any trailing zeros from x's mantissa;
// they are meaningless for the value of x.
function trim(mutable x: &Decimal) {
    let mutable i = x.mant.length()
    while i > 0 and x.mant[i - 1] == '0' {
        i -= 1
    }
    x.mant = x.mant[..<i]
    if i == 0 {
        x.exp = 0
    }
}

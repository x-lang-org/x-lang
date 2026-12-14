// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/magic.go
module ssa

import math.big
import math.bits
import unsafe as _

//go:linkname umagic_ok cmd/compile/internal/ssa.umagicOK
// umagic_ok reports whether we should strength reduce a n-bit divide by c.
function umagic_ok(n: uint, c: int64) -> boolean {
    let d = ((c as uint64) << (64 - n)) >> (64 - n)
    return d & (d - 1) != 0
}

//go:linkname umagic_ok8 cmd/compile/internal/ssa.umagicOK8
// umagicOKn reports whether we should strength reduce an unsigned n-bit divide by c.
// We can strength reduce when c != 0 and c is not a power of two.
function umagic_ok8(c: int8) -> boolean {
    return c & (c - 1) != 0
}

//go:linkname umagic_ok16 cmd/compile/internal/ssa.umagicOK16
function umagic_ok16(c: int16) -> boolean {
    return c & (c - 1) != 0
}

//go:linkname umagic_ok32 cmd/compile/internal/ssa.umagicOK32
function umagic_ok32(c: int32) -> boolean {
    return c & (c - 1) != 0
}

//go:linkname umagic_ok64 cmd/compile/internal/ssa.umagicOK64
function umagic_ok64(c: int64) -> boolean {
    return c & (c - 1) != 0
}

struct UmagicData {
    s: int64,
    m: uint64,
}

// umagic computes the constants needed to strength reduce unsigned n-bit divides by the constant uint64(c).
// The return values satisfy for all 0 <= x < 2^n
// floor(x / uint64(c)) = x * (m + 2^n) >> (n+s)
function umagic(n: uint, c: int64) -> UmagicData {
    let d = ((c as uint64) << (64 - n)) >> (64 - n)
    let mutable c_1 = (&big::Int {}).set_uint64(d)
    let s = c_1.bit_len()
    let mutable m_1 = big::new_int(1)
    m_1.lsh(m_1, n + (s as uint))
    m_1.add(m_1, c_1)
    m_1.sub(m_1, big::new_int(1))
    m_1.div(m_1, c_1)
    if m_1.bit(n as integer) != 1 {
        panic("n+1st bit isn't set")
    }
    m_1.set_bit(m_1, n as integer, 0)
    let m = m_1.uint64()
    return UmagicData { s: s as int64, m: m }
}

function umagic8(c: int8) -> UmagicData {
    return umagic(8, c as int64)
}

function umagic16(c: int16) -> UmagicData {
    return umagic(16, c as int64)
}

function umagic32(c: int32) -> UmagicData {
    return umagic(32, c as int64)
}

function umagic64(c: int64) -> UmagicData {
    return umagic(64, c)
}

//go:linkname smagic_ok cmd/compile/internal/ssa.smagicOK
function smagic_ok(n: uint, c: int64) -> boolean {
    if c < 0 {
        return false
    }
    return c & (c - 1) != 0
}

//go:linkname smagic_ok8 cmd/compile/internal/ssa.smagicOK8
// smagicOKn reports whether we should strength reduce a signed n-bit divide by c.
function smagic_ok8(c: int8) -> boolean {
    return smagic_ok(8, c as int64)
}

//go:linkname smagic_ok16 cmd/compile/internal/ssa.smagicOK16
function smagic_ok16(c: int16) -> boolean {
    return smagic_ok(16, c as int64)
}

//go:linkname smagic_ok32 cmd/compile/internal/ssa.smagicOK32
function smagic_ok32(c: int32) -> boolean {
    return smagic_ok(32, c as int64)
}

//go:linkname smagic_ok64 cmd/compile/internal/ssa.smagicOK64
function smagic_ok64(c: int64) -> boolean {
    return smagic_ok(64, c)
}

struct SmagicData {
    s: int64,
    m: uint64,
}

// smagic computes the constants needed to strength reduce signed n-bit divides by the constant c.
// Must have c>0.
// The return values satisfy for all -2^(n-1) <= x < 2^(n-1)
// trunc(x / c) = x * m >> (n+s) + (x < 0 ? 1 : 0)
function smagic(n: uint, c: int64) -> SmagicData {
    let mutable c_1 = (&big::Int {}).set_int64(c)
    let s = c_1.bit_len() - 1
    let mutable m_1 = big::new_int(1)
    m_1.lsh(m_1, n + (s as uint))
    m_1.add(m_1, c_1)
    m_1.sub(m_1, big::new_int(1))
    m_1.div(m_1, c_1)
    if m_1.bit(n as integer) != 0 {
        panic("n+1st bit is set")
    }
    if m_1.bit((n - 1) as integer) == 0 {
        panic("nth bit is not set")
    }
    let m = m_1.uint64()
    return SmagicData { s: s as int64, m: m }
}

function smagic8(c: int8) -> SmagicData {
    return smagic(8, c as int64)
}

function smagic16(c: int16) -> SmagicData {
    return smagic(16, c as int64)
}

function smagic32(c: int32) -> SmagicData {
    return smagic(32, c as int64)
}

function smagic64(c: int64) -> SmagicData {
    return smagic(64, c)
}

//go:linkname udivisible_ok cmd/compile/internal/ssa.udivisibleOK
// udivisible_ok reports whether we should strength reduce an unsigned n-bit divisibility check by c.
function udivisible_ok(n: uint, c: int64) -> boolean {
    let d = ((c as uint64) << (64 - n)) >> (64 - n)
    return d & (d - 1) != 0
}

//go:linkname udivisible_ok8 cmd/compile/internal/ssa.udivisibleOK8
function udivisible_ok8(c: int8) -> boolean {
    return udivisible_ok(8, c as int64)
}

//go:linkname udivisible_ok16 cmd/compile/internal/ssa.udivisibleOK16
function udivisible_ok16(c: int16) -> boolean {
    return udivisible_ok(16, c as int64)
}

//go:linkname udivisible_ok32 cmd/compile/internal/ssa.udivisibleOK32
function udivisible_ok32(c: int32) -> boolean {
    return udivisible_ok(32, c as int64)
}

//go:linkname udivisible_ok64 cmd/compile/internal/ssa.udivisibleOK64
function udivisible_ok64(c: int64) -> boolean {
    return udivisible_ok(64, c)
}

struct UdivisibleData {
    k: int64,
    m: uint64,
    max: uint64,
}

function udivisible(n: uint, c: int64) -> UdivisibleData {
    let d = ((c as uint64) << (64 - n)) >> (64 - n)
    let k = bits::trailing_zeros64(d)
    let d0 = d >> (k as uint)
    let mask = ~(0 as uint64) >> (64 - n)
    let mutable m = d0
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m & mask
    let max = mask / d
    return UdivisibleData { k: k as int64, m: m, max: max }
}

function udivisible8(c: int8) -> UdivisibleData {
    return udivisible(8, c as int64)
}

function udivisible16(c: int16) -> UdivisibleData {
    return udivisible(16, c as int64)
}

function udivisible32(c: int32) -> UdivisibleData {
    return udivisible(32, c as int64)
}

function udivisible64(c: int64) -> UdivisibleData {
    return udivisible(64, c)
}

//go:linkname sdivisible_ok cmd/compile/internal/ssa.sdivisibleOK
// sdivisible_ok reports whether we should strength reduce a signed n-bit divisibility check by c.
function sdivisible_ok(n: uint, c: int64) -> boolean {
    if c < 0 {
        return false
    }
    return c & (c - 1) != 0
}

//go:linkname sdivisible_ok8 cmd/compile/internal/ssa.sdivisibleOK8
function sdivisible_ok8(c: int8) -> boolean {
    return sdivisible_ok(8, c as int64)
}

//go:linkname sdivisible_ok16 cmd/compile/internal/ssa.sdivisibleOK16
function sdivisible_ok16(c: int16) -> boolean {
    return sdivisible_ok(16, c as int64)
}

//go:linkname sdivisible_ok32 cmd/compile/internal/ssa.sdivisibleOK32
function sdivisible_ok32(c: int32) -> boolean {
    return sdivisible_ok(32, c as int64)
}

//go:linkname sdivisible_ok64 cmd/compile/internal/ssa.sdivisibleOK64
function sdivisible_ok64(c: int64) -> boolean {
    return sdivisible_ok(64, c)
}

struct SdivisibleData {
    k: int64,
    m: uint64,
    a: uint64,
    max: uint64,
}

function sdivisible(n: uint, c: int64) -> SdivisibleData {
    let d = c as uint64
    let k = bits::trailing_zeros64(d)
    let d0 = d >> (k as uint)
    let mask = ~(0 as uint64) >> (64 - n)
    let mutable m = d0
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m * (2 - m * d0)
    m = m & mask
    let a = ((mask >> 1) / d0) & -(1 << (k as uint))
    let max = (2 * a) >> (k as uint)
    return SdivisibleData { k: k as int64, m: m, a: a, max: max }
}

function sdivisible8(c: int8) -> SdivisibleData {
    return sdivisible(8, c as int64)
}

function sdivisible16(c: int16) -> SdivisibleData {
    return sdivisible(16, c as int64)
}

function sdivisible32(c: int32) -> SdivisibleData {
    return sdivisible(32, c as int64)
}

function sdivisible64(c: int64) -> SdivisibleData {
    return sdivisible(64, c)
}

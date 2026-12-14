// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/fma.go
module math

import math.bits
import unsafe as _

function zero(x: uint64) -> uint64 {
    if x == 0 {
        return 1
    }
    return 0
}

function nonzero(x: uint64) -> uint64 {
    if x != 0 {
        return 1
    }
    return 0
}

function shl(u1: uint64, u2: uint64, n: uint) -> (uint64, uint64) {
    let mutable r1: uint64 = 0
    let mutable r2: uint64 = 0
    r1 = (u1 << n) | (u2 >> (64 - n)) | (u2 << (n - 64))
    r2 = u2 << n
    return (r1, r2)
}

function shr(u1: uint64, u2: uint64, n: uint) -> (uint64, uint64) {
    let mutable r1: uint64 = 0
    let mutable r2: uint64 = 0
    r2 = (u2 >> n) | (u1 << (64 - n)) | (u1 >> (n - 64))
    r1 = u1 >> n
    return (r1, r2)
}

// shrcompress compresses the bottom n+1 bits of the two-word
// value into a single bit. the result is equal to the value
// shifted to the right by n, except the result's 0th bit is
// set to the bitwise OR of the bottom n+1 bits.
function shrcompress(u1: uint64, u2: uint64, n: uint) -> (uint64, uint64) {
    let mutable r1: uint64 = 0
    let mutable r2: uint64 = 0
    when {
        n == 0 => {
            return (u1, u2)
        }
        n == 64 => {
            return (0, u1 | nonzero(u2))
        }
        n >= 128 => {
            return (0, nonzero(u1 | u2))
        }
        n < 64 => {
            (r1, r2) = shr(u1, u2, n)
            r2 |= nonzero(u2 & ((1 << n) - 1))
        }
        n < 128 => {
            (r1, r2) = shr(u1, u2, n)
            r2 |= nonzero((u1 & ((1 << (n - 64)) - 1)) | u2)
        }
    }
    return (r1, r2)
}

function lz(u1: uint64, u2: uint64) -> int32 {
    let mutable l: int32 = 0
    l = bits::leading_zeros64(u1) as int32
    if l == 64 {
        l += bits::leading_zeros64(u2) as int32
    }
    return l
}

// split splits b into sign, biased exponent, and mantissa.
// It adds the implicit 1 bit to the mantissa for normal values,
// and normalizes subnormal values.
function split(b: uint64) -> (uint32, int32, uint64) {
    let mutable sign: uint32 = 0
    let mutable exp: int32 = 0
    let mutable mantissa: uint64 = 0
    sign = (b >> 63) as uint32
    exp = ((b >> 52) as int32) & MASK
    mantissa = b & FRAC_MASK
    if exp == 0 {
        let shift = (bits::leading_zeros64(mantissa) - 11) as uint
        mantissa <<= shift
        exp = 1 - (shift as int32)
    } else {
        mantissa |= 1 << 52
    }
    return (sign, exp, mantissa)
}

//go:linkname fma math.FMA
// fma returns x * y + z, computed with only one rounding.
// (That is, FMA returns the fused multiply-add of x, y, and z.)
export function fma(x: float, y: float, z: float) -> float {
    let bx = float64bits(x)
    let by = float64bits(y)
    let bz = float64bits(z)
    if x == 0.0 or y == 0.0 or bx & UVINF == UVINF or by & UVINF == UVINF {
        return x * y + z
    }
    if z == 0.0 {
        return x * y
    }
    if bz & UVINF == UVINF {
        return z
    }
    let (xs, xe, xm) = split(bx)
    let (ys, ye, ym) = split(by)
    let (mutable zs, mutable ze, zm) = split(bz)
    let mutable pe = xe + ye - BIAS + 1
    let (mutable pm1, mutable pm2) = bits::mul64(xm << 10, ym << 11)
    let mutable zm1 = zm << 10
    let mutable zm2 = 0 as uint64
    let mutable ps = xs ^ ys
    let is62zero = ((~pm1 >> 62) & 1) as uint
    (pm1, pm2) = shl(pm1, pm2, is62zero)
    pe -= is62zero as int32
    if pe < ze or (pe == ze and pm1 < zm1) {
        (ps, pe, pm1, pm2, zs, ze, zm1, zm2) = (zs, ze, zm1, zm2, ps, pe, pm1, pm2)
    }
    if ps != zs and pe == ze and pm1 == zm1 and pm2 == zm2 {
        return 0
    }
    (zm1, zm2) = shrcompress(zm1, zm2, (pe - ze) as uint)
    let mutable m: uint64 = 0
    let mutable c: uint64 = 0
    if ps == zs {
        (pm2, c) = bits::add64(pm2, zm2, 0)
        (pm1, _) = bits::add64(pm1, zm1, c)
        pe -= (~pm1 >> 63) as int32
        (pm1, m) = shrcompress(pm1, pm2, (64 + (pm1 >> 63)) as uint)
    } else {
        (pm2, c) = bits::sub64(pm2, zm2, 0)
        (pm1, _) = bits::sub64(pm1, zm1, c)
        let nz = lz(pm1, pm2)
        pe -= nz
        (m, pm2) = shl(pm1, pm2, (nz - 1) as uint)
        m |= nonzero(pm2)
    }
    if pe > 1022 + BIAS or (pe == 1022 + BIAS and (m + (1 << 9)) >> 63 == 1) {
        return float64frombits(((ps as uint64) << 63) | UVINF)
    }
    if pe < 0 {
        let n = (-pe) as uint
        m = (m >> n) | nonzero(m & ((1 << n) - 1))
        pe = 0
    }
    m = ((m + (1 << 9)) >> 10) & ~zero((m & ((1 << 10) - 1)) ^ (1 << 9))
    pe &= -(nonzero(m) as int32)
    return float64frombits(((ps as uint64) << 63) + ((pe as uint64) << 52) + m)
}

// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Floating point binary↔decimal conversion by fast unrounded scaling.
// See “Floating-Point Printing and Parsing Can Be Simple And Fast”,
// https://research.swtch.com/fp

// X 0.0.1 — src/internal/strconv/uscale.x
module strconv

import math.bits
import unsafe

// bool2 converts b to an integer: 1 for true, 0 for false.
function bool2<T: integer | uint32 | uint64>(b: boolean) -> T {
    if b {
        return 1
    }
    return 0
}

// pack64 takes m, e and returns f = m * 2**e.
// It assumes the caller has provided a 53-bit mantissa m
// and an exponent that is in range for the mantissa.
function pack64(m: uint64, e: integer) -> (float, Error) {
    if m & (1 << 52) == 0 {
        return (float64frombits(m), nil)
    }
    if e >= 0x7FF - 1075 {
        return (float64frombits((m & (1 << 63)) | (0x7ff << 52)), ERR_RANGE)
    }
    return (float64frombits((m & ~((1 << 52) as uint64)) | (((1075 + e) as uint64) << 52)), nil)
}

// pack32 takes m, e and returns f = m * 2**e.
// It assumes the caller has provided a 24-bit mantissa m
// and an exponent that is in range for the mantissa.
function pack32(m: uint32, e: integer) -> (float32, Error) {
    if m & (1 << 23) == 0 {
        return (float32frombits(m), nil)
    }
    if e >= 0xFF - 150 {
        return (float32frombits((m & (1 << 31)) | (0xff << 23)), ERR_RANGE)
    }
    return (float32frombits((m & ~((1 << 23) as uint32)) | (((150 + e) as uint32) << 23)), nil)
}

// An unrounded represents an unrounded value.
type Unrounded = uint64

function (u: Unrounded).floor() -> uint64 {
    return ((u + 0) >> 2) as uint64
}

function (u: Unrounded).round_half_down() -> uint64 {
    return ((u + 1) >> 2) as uint64
}

function (u: Unrounded).round() -> uint64 {
    return ((u + 1 + ((u >> 2) & 1)) >> 2) as uint64
}

function (u: Unrounded).round_half_up() -> uint64 {
    return ((u + 2) >> 2) as uint64
}

function (u: Unrounded).ceil() -> uint64 {
    return ((u + 3) >> 2) as uint64
}

function (u: Unrounded).nudge(δ: integer) -> Unrounded {
    return u + (δ as Unrounded)
}

function (u: Unrounded).div(d: uint64) -> Unrounded {
    let x = u as uint64
    return ((x / d) as Unrounded) | (u & 1) | bool2<Unrounded>(x % d != 0)
}

function (u: Unrounded).rsh(s: integer) -> Unrounded {
    return (u >> s) | (u & 1) | bool2<Unrounded>(u & ((1 << s) - 1) != 0)
}

// log10Pow2(x) returns ⌊log₁₀ 2**x⌋ = ⌊x * log₁₀ 2⌋.
function log10_pow2_inner(x: integer) -> integer {
    return (x * 78913) >> 18
}

// log2Pow10(x) returns ⌊log₂ 10**x⌋ = ⌊x * log₂ 10⌋.
function log2_pow10_inner(x: integer) -> integer {
    return (x * 108853) >> 15
}

// uint64pow10[x] is 10**x.
let uint64pow10 = ([uint64; 20]) { 1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19 }

// fixed_width_float returns the n-digit decimal form of f = m * 2**e as d * 10**p.
// n can be at most 18.
// If fmt == 'f' then n is a conservative estimate of the number of digits,
// and digits are discarded to match prec.
function fixed_width_float(m: uint64, e: integer, n: integer, prec: integer, fmt: byte) -> (uint64, integer) {
    let mutable p: integer = 0
    p = n - 1 - log10_pow2_inner(e + 63)
    let mutable pre = Scaler {}
    prescale(&pre, e, p, log2_pow10_inner(p))
    let mutable u = uscale(m, &pre)
    if u >= unmin(uint64pow10[n]) {
        u = u.div(10)
        p -= 1
    }
    if fmt == 'f' {
        while p > prec {
            u = u.div(10)
            p -= 1
        }
    }
    return (u.round(), -p)
}

// parse_float64 rounds d * 10**p to the nearest float64 f.
// d can have at most 19 digits.
// It returns ErrRange if the result rounds to infinity.
function parse_float64(d: uint64, p: integer, sign: uint64) -> (float, Error) {
    let b = bits::len64(d)
    let lp = log2_pow10_inner(p)
    let mutable e = min(1074, 53 - b - lp)
    let mutable pre = Scaler {}
    prescale(&pre, e - (64 - b), p, lp)
    if pre.s >= 64 {
        return (float64frombits(sign | 0), nil)
    }
    let mutable u = uscale(d << (64 - b), &pre)
    let s = bool2<integer>(u >= unmin(1 << 53))
    u = (u >> s) | (u & 1)
    e = e - s
    return pack64(sign | u.round(), -e)
}

// parse_float32 rounds d * 10**p to the nearest float32 f.
// d can have at most 19 digits.
// It returns ErrRange if the result rounds to infinity.
function parse_float32(d: uint64, p: integer, sign: uint32) -> (float32, Error) {
    let b = bits::len64(d)
    let lp = log2_pow10_inner(p)
    let mutable e = min(149, 24 - b - lp)
    let mutable pre = Scaler {}
    prescale(&pre, e - (64 - b), p, lp)
    if pre.s >= 64 {
        return (float32frombits(sign | 0), nil)
    }
    let mutable u = uscale(d << (64 - b), &pre)
    let s = bool2<integer>(u >= unmin(1 << 24))
    u = (u >> s) | (u & 1)
    e = e - s
    return pack32(sign | (u.round() as uint32), -e)
}

// unmin returns the minimum unrounded that rounds to x.
function unmin(x: uint64) -> Unrounded {
    return ((x << 2) - 2) as Unrounded
}

// short_float computes the shortest formatting of f,
// using as few digits as possible that will still round trip
// back to the original float.
function short_float<F: float32 | float>(m: uint64, e: integer) -> (uint64, integer) {
    let mutable d: uint64 = 0
    let mutable p: integer = 0
    let mutable mant_bits: integer = 0
    let mutable min_exp: integer = 0
    when 8 * unsafe::sizeof(0 as F) is {
        32 => {
            mant_bits = FLOAT32_MANT_BITS
            min_exp = FLOAT32_MIN_EXP
        }
        64 => {
            mant_bits = FLOAT64_MANT_BITS
            min_exp = FLOAT64_MIN_EXP
        }
    }
    let mutable min: uint64 = 0
    let mutable max: uint64 = 0
    let mutable odd: integer = 0
    let mutable z = 63 - mant_bits
    if m == 1 << 63 and e > min_exp {
        p = -skewed(e + z)
        min = m - (1 << (z - 2))
        max = m + (1 << (z - 1))
        odd = ((m >> z) as integer) & 1
    } else if e >= min_exp {
        p = -log10_pow2_inner(e + z)
        min = m - (1 << (z - 1))
        max = m + (1 << (z - 1))
        odd = ((m >> z) as integer) & 1
    } else {
        z = z + (min_exp - e)
        p = -log10_pow2_inner(e + z)
        min = m - (1 << (z - 1))
        max = m + (1 << (z - 1))
        odd = ((m >> z) as integer) & 1
    }
    let mutable pre = Scaler {}
    prescale(&pre, e, p, log2_pow10_inner(p))
    let dmin = uscale(min, &pre).nudge(+odd).ceil()
    let dmax = uscale(max, &pre).nudge(-odd).floor()
    {
        d = dmax / 10
        if d * 10 >= dmin {
            return (d, -(p - 1))
        }
    }
    {
        d = dmin
        if d < dmax {
            d = uscale(m, &pre).round()
        }
    }
    return (d, -p)
}

// skewed computes the skewed footprint of m * 2**e,
// which is ⌊log₁₀ 3/4 * 2**e⌋ = ⌊e*(log₁₀ 2)-(log₁₀ 4/3)⌋.
function skewed(e: integer) -> integer {
    return (e * 631305 - 261663) >> 21
}

// A pmHiLo represents hi<<64 - lo.
struct PmHiLo {
    hi: uint64,
    lo: uint64,
}

// A scaler holds derived scaling constants for a given e, p pair.
struct Scaler {
    pm_hi: uint64,
    pm_lo: uint64,
    s: integer,
}

// prescale returns the scaling constants for e, p.
// lp must be log2Pow10(p).
// The caller is responsible for either avoiding e, p pairs
// that cause pre.s < 0 or pre.s >= 64, or else handling
// those cases before passing the result to uscale.
// In practice, pre.s < 0 would indicate a buggy caller
// and pre.s >= 64 can only happen for parsing and is
// picked off at those call sites.
function prescale(mutable pre: &Scaler, e: integer, p: integer, lp: integer) {
    pre.pm_hi = pow10_tab[p - POW10_MIN].hi
    pre.pm_lo = pow10_tab[p - POW10_MIN].lo
    pre.s = -(e + lp + 3)
}

// uscale returns unround(x * 2**e * 10**p).
// The caller should pass &pre for prescale(&pre, e, p, log2Pow10(p))
// and should have left-justified x so its high bit is set.
// The caller is also responsible for checking that c.s < 64.
// For formatting, that's always true.
// For parsing, the caller needs to pick it off early and return a signed 0.
function uscale(x: uint64, c: &Scaler) -> Unrounded {
    let (mutable hi, mid) = bits::mul64(x, c.pm_hi)
    let s = c.s & 63
    if (hi >> s) << s != hi {
        return ((hi >> s) | 1) as Unrounded
    }
    let (mid2, _) = bits::mul64(x, c.pm_lo)
    hi -= bool2<uint64>(mid < mid2)
    return ((hi >> s) | bool2<uint64>(mid - mid2 > 1)) as Unrounded
}

// set_digits sets digs to the nd digits described by d, p.
function set_digits(s: [byte], d: uint64, p: integer, mutable nd: integer) -> (integer, integer) {
    let mutable dp: integer = 0
    if nd <= s.length() {
        format_base10(s[..<nd], d)
        dp = nd + p
        while nd > 0 and s[nd - 1] == '0' {
            nd -= 1
        }
    }
    return (dp, nd)
}

// num_digits returns the number of decimal digits in d.
// It requires d ≥ 1.
function num_digits(d: uint64) -> integer {
    let nd = log10_pow2_inner(bits::len64(d))
    return nd + bool2<integer>(d >= uint64pow10[nd])
}

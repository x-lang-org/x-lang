// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file provides Go implementations of elementary multi-precision
// arithmetic operations on word vectors. These have the suffix _g.
// These are needed for platforms without assembly implementations of these routines.
// This file also contains elementary operations that can be implemented
// sufficiently efficiently in Go.

// Translated from go1.27.5 src/math/big/arith.go
module big

import math.bits
import unsafe as _

// A Word represents a single digit of a multi-precision unsigned integer.
export type Word = uint

const S = W / 8

const W = bits::UINT_SIZE

const B = 1 << W

const M = B - 1

//go:linkname mul_ww math/big.mulWW
// z1<<_W + z0 = x*y
function mul_ww(x: Word, y: Word) -> (Word, Word) {
    let (hi, lo) = bits::mul(x as uint, y as uint)
    return (hi as Word, lo as Word)
}

//go:linkname mul_add_www_g math/big.mulAddWWW_g
// z1<<_W + z0 = x*y + c
function mul_add_www_g(x: Word, y: Word, c: Word) -> (Word, Word) {
    let (hi, mutable lo) = bits::mul(x as uint, y as uint)
    let mutable cc: uint = 0
    (lo, cc) = bits::add(lo, c as uint, 0)
    return ((hi + cc) as Word, lo as Word)
}

// nlz returns the number of leading zeros in x.
// Wraps bits.LeadingZeros call for convenience.
function nlz(x: Word) -> uint {
    return bits::leading_zeros(x as uint) as uint
}

//go:linkname add_vv_g math/big.addVV_g
// The resulting carry c is either 0 or 1.
function add_vv_g(mutable z: [Word], x: [Word], y: [Word]) -> Word {
    let mutable c: Word = 0
    if x.length() != z.length() or y.length() != z.length() {
        panic("addVV len")
    }
    for i in 0..<z.length() {
        let (zi, cc) = bits::add(x[i] as uint, y[i] as uint, c as uint)
        z[i] = zi as Word
        c = cc as Word
    }
    return c
}

//go:linkname sub_vv_g math/big.subVV_g
// The resulting carry c is either 0 or 1.
function sub_vv_g(mutable z: [Word], x: [Word], y: [Word]) -> Word {
    let mutable c: Word = 0
    if x.length() != z.length() or y.length() != z.length() {
        panic("subVV len")
    }
    for i in 0..<z.length() {
        let (zi, cc) = bits::sub(x[i] as uint, y[i] as uint, c as uint)
        z[i] = zi as Word
        c = cc as Word
    }
    return c
}

// add_vw sets z = x + y, returning the final carry c.
// The behavior is undefined if x.length() != z.length().
// If z.length() == 0, c = y; otherwise, c is 0 or 1.
// addVW should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname add_vw math/big.addVW
function add_vw(mutable z: [Word], mutable x: [Word], y: Word) -> Word {
    if x.length() != z.length() {
        panic("addVW len")
    }
    if z.length() == 0 {
        return y
    }
    let (zi, cc) = bits::add(x[0] as uint, y as uint, 0)
    z[0] = zi as Word
    if cc == 0 {
        if &z[0] != &x[0] {
            z[1..].copy_from(x[1..])
        }
        return 0
    }
    {
        let mutable i = 1
        while i < z.length() {
            let xi = x[i]
            if xi != ~(0 as Word) {
                z[i] = xi + 1
                if &z[0] != &x[0] {
                    z[i + 1..].copy_from(x[i + 1..])
                }
                return 0
            }
            z[i] = 0
            i += 1
        }
    }
    return 1
}

//go:linkname add_vw_ref math/big.addVW_ref
// add_vw_ref is the reference implementation for addVW, used only for testing.
function add_vw_ref(mutable z: [Word], x: [Word], y: Word) -> Word {
    let mutable c: Word = 0
    c = y
    for i in 0..<z.length() {
        let (zi, cc) = bits::add(x[i] as uint, c as uint, 0)
        z[i] = zi as Word
        c = cc as Word
    }
    return c
}

// sub_vw sets z = x - y, returning the final carry c.
// The behavior is undefined if x.length() != z.length().
// If z.length() == 0, c = y; otherwise, c is 0 or 1.
// subVW should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname sub_vw math/big.subVW
function sub_vw(mutable z: [Word], mutable x: [Word], y: Word) -> Word {
    if x.length() != z.length() {
        panic("subVW len")
    }
    if z.length() == 0 {
        return y
    }
    let (zi, cc) = bits::sub(x[0] as uint, y as uint, 0)
    z[0] = zi as Word
    if cc == 0 {
        if &z[0] != &x[0] {
            z[1..].copy_from(x[1..])
        }
        return 0
    }
    {
        let mutable i = 1
        while i < z.length() {
            let xi = x[i]
            if xi != 0 {
                z[i] = xi - 1
                if &z[0] != &x[0] {
                    z[i + 1..].copy_from(x[i + 1..])
                }
                return 0
            }
            z[i] = ~(0 as Word)
            i += 1
        }
    }
    return 1
}

//go:linkname sub_vw_ref math/big.subVW_ref
// sub_vw_ref is the reference implementation for subVW, used only for testing.
function sub_vw_ref(mutable z: [Word], x: [Word], y: Word) -> Word {
    let mutable c: Word = 0
    c = y
    for i in 0..<z.length() {
        let (zi, cc) = bits::sub(x[i] as uint, c as uint, 0)
        z[i] = zi as Word
        c = cc as Word
    }
    return c
}

//go:linkname lsh_vu_g math/big.lshVU_g
function lsh_vu_g(mutable z: [Word], x: [Word], mutable s: uint) -> Word {
    let mutable c: Word = 0
    if x.length() != z.length() {
        panic("lshVU len")
    }
    if s == 0 {
        z.copy_from(x)
        return c
    }
    if z.length() == 0 {
        return c
    }
    s &= W - 1
    let mutable ŝ = W - s
    ŝ &= W - 1
    c = x[z.length() - 1] >> ŝ
    {
        let mutable i = z.length() - 1
        while i > 0 {
            z[i] = (x[i] << s) | (x[i - 1] >> ŝ)
            i -= 1
        }
    }
    z[0] = x[0] << s
    return c
}

//go:linkname rsh_vu_g math/big.rshVU_g
function rsh_vu_g(mutable z: [Word], x: [Word], mutable s: uint) -> Word {
    let mutable c: Word = 0
    if x.length() != z.length() {
        panic("rshVU len")
    }
    if s == 0 {
        z.copy_from(x)
        return c
    }
    if z.length() == 0 {
        return c
    }
    s &= W - 1
    let mutable ŝ = W - s
    ŝ &= W - 1
    c = x[0] << ŝ
    {
        let mutable i = 1
        while i < z.length() {
            z[i - 1] = (x[i - 1] >> s) | (x[i] << ŝ)
            i += 1
        }
    }
    z[z.length() - 1] = x[z.length() - 1] >> s
    return c
}

//go:linkname mul_add_vww_g math/big.mulAddVWW_g
function mul_add_vww_g(mutable z: [Word], x: [Word], y: Word, r: Word) -> Word {
    let mutable c: Word = 0
    if x.length() != z.length() {
        panic("mulAddVWW len")
    }
    c = r
    for i in 0..<z.length() {
        (c, z[i]) = mul_add_www_g(x[i], y, c)
    }
    return c
}

//go:linkname add_mul_vvww_g math/big.addMulVVWW_g
function add_mul_vvww_g(mutable z: [Word], x: [Word], y: [Word], m: Word, a: Word) -> Word {
    let mutable c: Word = 0
    if x.length() != z.length() or y.length() != z.length() {
        panic("addMulVVWW len")
    }
    c = a
    for i in 0..<z.length() {
        let (z1, z0) = mul_add_www_g(y[i], m, x[i])
        let (lo, cc) = bits::add(z0 as uint, c as uint, 0)
        (c, z[i]) = (cc as Word, lo as Word)
        c += z1
    }
    return c
}

//go:linkname div_ww math/big.divWW
// q = ( x1 << _W + x0 - r)/y. m = floor(( _B^2 - 1 ) / d - _B). Requiring x1<y.
// An approximate reciprocal with a reference to "Improved Division by Invariant Integers
// (IEEE Transactions on Computers, 11 Jun. 2010)"
function div_ww(mutable x1: Word, mutable x0: Word, mutable y: Word, m: Word) -> (Word, Word) {
    let s = nlz(y)
    if s != 0 {
        x1 = (x1 << s) | (x0 >> (W - s))
        x0 <<= s
        y <<= s
    }
    let d = y as uint
    let (mutable t1, t0) = bits::mul(m as uint, x1 as uint)
    let (_, c) = bits::add(t0, x0 as uint, 0)
    (t1, _) = bits::add(t1, x1 as uint, c)
    let mutable qq = t1
    let (dq1, dq0) = bits::mul(d, qq)
    let (mutable r0, b) = bits::sub(x0 as uint, dq0, 0)
    let (r1, _) = bits::sub(x1 as uint, dq1, b)
    if r1 != 0 {
        qq += 1
        r0 -= d
    }
    if r0 >= d {
        qq += 1
        r0 -= d
    }
    return (qq as Word, (r0 >> s) as Word)
}

//go:linkname reciprocal_word math/big.reciprocalWord
// reciprocal_word return the reciprocal of the divisor. rec = floor(( _B^2 - 1 ) / u - _B). u = d1 << nlz(d1).
function reciprocal_word(d1: Word) -> Word {
    let u = (d1 << nlz(d1)) as uint
    let x1 = ~u
    let x0 = M as uint
    let (rec, _) = bits::div(x1, x0, u)
    return rec as Word
}

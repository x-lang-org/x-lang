// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the Bits type used for testing Float operations
// via an independent (albeit slower) representations for floating-point
// numbers.

// X 0.0.2 — src/math/big/bits_test.x
module big

import fmt
import slices
import testing
import unsafe as _

// A Bits value b represents a finite floating-point number x of the form
// x = 2**b[0] + 2**b[1] + ... 2**b[b.length()-1]
// The order of slice elements is not significant. Negative elements may be
// used to form fractions. A Bits value is normalized if each b[i] occurs at
// most once. For instance Bits{0, 0, 1} is not normalized but represents the
// same floating-point number as Bits{2}, which is normalized. The zero (nil)
// value of Bits is a ready to use Bits value and represents the value 0.
export type Bits = [integer]

function (x: Bits).add(y: Bits) -> Bits {
    return x.extend(y)
}

function (x: Bits).mul_inner(y: Bits) -> Bits {
    let mutable p: Bits = nil
    for x in x {
        for y in y {
            p = p.appending(x + y)
        }
    }
    return p
}

//x:linkname test_mul_bits math/big.TestMulBits
export function test_mul_bits(mutable t: &testing::T) {
    for test in (([struct { x: Bits, y: Bits, want: Bits }]) { struct { x: Bits, y: Bits, want: Bits } { x: nil, y: nil, want: nil }, struct { x: Bits, y: Bits, want: Bits } { x: Bits::with_length(0), y: Bits::with_length(0), want: nil }, struct { x: Bits, y: Bits, want: Bits } { x: Bits { 0 }, y: Bits { 0 }, want: Bits { 0 } }, struct { x: Bits, y: Bits, want: Bits } { x: Bits { 0 }, y: Bits { 1 }, want: Bits { 1 } }, struct { x: Bits, y: Bits, want: Bits } { x: Bits { 1 }, y: Bits { 1, 2, 3 }, want: Bits { 2, 3, 4 } }, struct { x: Bits, y: Bits, want: Bits } { x: Bits { -1 }, y: Bits { 1 }, want: Bits { 0 } }, struct { x: Bits, y: Bits, want: Bits } { x: Bits { -10, -1, 0, 1, 10 }, y: Bits { 1, 2, 3 }, want: Bits { -9, -8, -7, 0, 1, 2, 1, 2, 3, 2, 3, 4, 11, 12, 13 } } }) {
        let got = fmt::sprintf("%v", test.x.mul_inner(test.y))
        let want = fmt::sprintf("%v", test.want)
        if got != want {
            t.errorf("%v * %v = %s; want %s", test.x, test.y, got, want)
        }
    }
}

// Bits.norm returns the normalized bits for x: It removes multiple equal entries
// by treating them as an addition (e.g., Bits{5, 5} => Bits{6}), and it sorts
// the result list for reproducible results.
function (x: Bits).norm() -> Bits {
    let mutable m = ({integer: boolean})::new()
    for b in x {
        while m[b] {
            m[b] = false
            b += 1
        }
        m[b] = true
    }
    let mutable z: Bits = nil
    for (b, set) in m {
        if set {
            z = z.appending(b)
        }
    }
    slices::sort(z as [integer])
    return z
}

//x:linkname test_norm_bits math/big.TestNormBits
export function test_norm_bits(mutable t: &testing::T) {
    for test in (([struct { x: Bits, want: Bits }]) { struct { x: Bits, want: Bits } { x: nil, want: nil }, struct { x: Bits, want: Bits } { x: Bits::with_length(0), want: Bits::with_length(0) }, struct { x: Bits, want: Bits } { x: Bits { 0 }, want: Bits { 0 } }, struct { x: Bits, want: Bits } { x: Bits { 0, 0 }, want: Bits { 1 } }, struct { x: Bits, want: Bits } { x: Bits { 3, 1, 1 }, want: Bits { 2, 3 } }, struct { x: Bits, want: Bits } { x: Bits { 10, 9, 8, 7, 6, 6 }, want: Bits { 11 } } }) {
        let got = fmt::sprintf("%v", test.x.norm())
        let want = fmt::sprintf("%v", test.want)
        if got != want {
            t.errorf("normBits(%v) = %s; want %s", test.x, got, want)
        }
    }
}

// Bits.round returns the Float value corresponding to x after rounding x
// to prec bits according to mode.
function (mutable x: Bits).round(prec: uint, mode: RoundingMode) -> &FloatValue {
    x = x.norm()
    let mutable min: integer = 0
    let mutable max: integer = 0
    for (i, b) in x {
        if i == 0 or b < min {
            min = b
        }
        if i == 0 or b > max {
            max = b
        }
    }
    let prec0 = (max + 1 - min) as uint
    if prec >= prec0 {
        return x.float()
    }
    let mutable bit0: uint = 0
    let mutable rbit: uint = 0
    let mutable sbit: uint = 0
    let mutable z: Bits = nil
    let r = max - (prec as integer)
    for b in x {
        when {
            b == r => {
                rbit = 1
            }
            b < r => {
                sbit = 1
            }
            _ => {
                if b == r + 1 {
                    bit0 = 1
                }
                z = z.appending(b)
            }
        }
    }
    let mutable f = z.float()
    if mode == TO_NEAREST_AWAY {
        panic("not yet implemented")
    }
    if (mode == TO_NEAREST_EVEN and rbit == 1 and (sbit == 1 or (sbit == 0 and bit0 != 0))) or mode == AWAY_FROM_ZERO {
        f.set_mode(TO_ZERO).set_prec(prec)
        f.add(f, Bits { (r as integer) + 1 }.float())
    }
    return f
}

// Bits.float returns the *Float z of the smallest possible precision such that
// z = sum(2**bits[i]), with i = range bits. If multiple bits[i] are equal,
// they are added: Bits{0, 1, 0}.Float() == 2**0 + 2**1 + 2**0 = 4.
export function (bits: Bits).float() -> &FloatValue {
    if bits.length() == 0 {
        return &FloatValue {}
    }
    let mutable min: integer = 0
    for (i, b) in bits {
        if i == 0 or b < min {
            min = b
        }
    }
    let mutable x = new_int(0)
    for b in bits {
        let mutable badj = b - min
        while x.bit(badj) != 0 {
            x.set_bit(x, badj, 0)
            badj += 1
        }
        x.set_bit(x, badj, 1)
    }
    let mutable z = (&FloatValue {}).set_int(x)
    {
        let e = (z.exp as int64) + (min as int64)
        if MIN_EXP <= e and e <= MAX_EXP {
            z.exp = e as int32
        } else {
            panic("exponent out of range")
        }
    }
    return z
}

//x:linkname test_from_bits math/big.TestFromBits
export function test_from_bits(mutable t: &testing::T) {
    for test in (([struct { bits: Bits, want: string }]) { struct { bits: Bits, want: string } { bits: nil, want: "0" }, struct { bits: Bits, want: string } { bits: Bits { 0 }, want: "0x.8p+1" }, struct { bits: Bits, want: string } { bits: Bits { 1 }, want: "0x.8p+2" }, struct { bits: Bits, want: string } { bits: Bits { -1 }, want: "0x.8p+0" }, struct { bits: Bits, want: string } { bits: Bits { 63 }, want: "0x.8p+64" }, struct { bits: Bits, want: string } { bits: Bits { 33, -30 }, want: "0x.8000000000000001p+34" }, struct { bits: Bits, want: string } { bits: Bits { 255, 0 }, want: "0x.8000000000000000000000000000000000000000000000000000000000000001p+256" }, struct { bits: Bits, want: string } { bits: Bits { 0, 0 }, want: "0x.8p+2" }, struct { bits: Bits, want: string } { bits: Bits { 0, 0, 0, 0 }, want: "0x.8p+3" }, struct { bits: Bits, want: string } { bits: Bits { 0, 1, 0 }, want: "0x.8p+3" }, struct { bits: Bits, want: string } { bits: Bits { 2, 1, 0 }.extend(Bits { 3, 1 }), want: "0x.88p+5" } }) {
        let mutable f = test.bits.float()
        {
            let got = f.text('p', 0)
            if got != test.want {
                t.errorf("setBits(%v) = %s; want %s", test.bits, got, test.want)
            }
        }
    }
}

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run make_tables.go
// Package bits implements bit counting and manipulation
// functions for the predeclared unsigned integer types.
//
// Functions in this package may be implemented directly by
// the compiler, for better performance. For those functions
// the code in this package will not be used. Which
// functions are implemented by the compiler depends on the
// architecture and the Go release.

// Translated from go1.27.5 src/math/bits/bits.go
module bits

import unsafe as _

const UINT_SIZE_inner = 32 << (~(0 as uint) >> 63)

// UINT_SIZE is the size of a uint in bits.
export const UINT_SIZE = UINT_SIZE_inner

//go:linkname leading_zeros math/bits.LeadingZeros
// leading_zeros returns the number of leading zero bits in x; the result is `UINT_SIZE` for x == 0.
export function leading_zeros(x: uint) -> integer {
    return UINT_SIZE - len(x)
}

//go:linkname leading_zeros8 math/bits.LeadingZeros8
// leading_zeros8 returns the number of leading zero bits in x; the result is 8 for x == 0.
export function leading_zeros8(x: uint8) -> integer {
    return 8 - len8(x)
}

//go:linkname leading_zeros16 math/bits.LeadingZeros16
// leading_zeros16 returns the number of leading zero bits in x; the result is 16 for x == 0.
export function leading_zeros16(x: uint16) -> integer {
    return 16 - len16(x)
}

//go:linkname leading_zeros32 math/bits.LeadingZeros32
// leading_zeros32 returns the number of leading zero bits in x; the result is 32 for x == 0.
export function leading_zeros32(x: uint32) -> integer {
    return 32 - len32(x)
}

//go:linkname leading_zeros64 math/bits.LeadingZeros64
// leading_zeros64 returns the number of leading zero bits in x; the result is 64 for x == 0.
export function leading_zeros64(x: uint64) -> integer {
    return 64 - len64(x)
}

// See http://keithandkatie.com/keith/papers/debruijn.html
const DE_BRUIJN32 = 0x077CB531

//go:linkname de_bruijn32tab math/bits.deBruijn32tab
let de_bruijn32tab = ([byte; 32]) { 0, 1, 28, 2, 29, 14, 24, 3, 30, 22, 20, 15, 25, 17, 4, 8, 31, 27, 13, 23, 21, 19, 16, 7, 26, 12, 18, 6, 11, 5, 10, 9 }

const DE_BRUIJN64 = 0x03f79d71b4ca8b09

//go:linkname de_bruijn64tab math/bits.deBruijn64tab
let de_bruijn64tab = ([byte; 64]) { 0, 1, 56, 2, 57, 49, 28, 3, 61, 58, 42, 50, 38, 29, 17, 4, 62, 47, 59, 36, 45, 43, 51, 22, 53, 39, 33, 30, 24, 18, 12, 5, 63, 55, 48, 27, 60, 41, 37, 16, 46, 35, 44, 21, 52, 32, 23, 11, 54, 26, 40, 15, 34, 20, 31, 10, 25, 14, 19, 9, 13, 8, 7, 6 }

//go:linkname trailing_zeros math/bits.TrailingZeros
// trailing_zeros returns the number of trailing zero bits in x; the result is `UINT_SIZE` for x == 0.
export function trailing_zeros(x: uint) -> integer {
    if UINT_SIZE == 32 {
        return trailing_zeros32(x as uint32)
    }
    return trailing_zeros64(x as uint64)
}

//go:linkname trailing_zeros8 math/bits.TrailingZeros8
// trailing_zeros8 returns the number of trailing zero bits in x; the result is 8 for x == 0.
export function trailing_zeros8(x: uint8) -> integer {
    return NTZ8TAB[x] as integer
}

//go:linkname trailing_zeros16 math/bits.TrailingZeros16
// trailing_zeros16 returns the number of trailing zero bits in x; the result is 16 for x == 0.
export function trailing_zeros16(x: uint16) -> integer {
    if x == 0 {
        return 16
    }
    return de_bruijn32tab[(((x & -x) as uint32) * DE_BRUIJN32) >> (32 - 5)] as integer
}

//go:linkname trailing_zeros32 math/bits.TrailingZeros32
// trailing_zeros32 returns the number of trailing zero bits in x; the result is 32 for x == 0.
export function trailing_zeros32(x: uint32) -> integer {
    if x == 0 {
        return 32
    }
    return de_bruijn32tab[((x & -x) * DE_BRUIJN32) >> (32 - 5)] as integer
}

//go:linkname trailing_zeros64 math/bits.TrailingZeros64
// trailing_zeros64 returns the number of trailing zero bits in x; the result is 64 for x == 0.
export function trailing_zeros64(x: uint64) -> integer {
    if x == 0 {
        return 64
    }
    return de_bruijn64tab[((x & -x) * DE_BRUIJN64) >> (64 - 6)] as integer
}

const M0 = 0x5555555555555555

const M1 = 0x3333333333333333

const M2 = 0x0f0f0f0f0f0f0f0f

const M3 = 0x00ff00ff00ff00ff

const M4 = 0x0000ffff0000ffff

//go:linkname ones_count math/bits.OnesCount
// ones_count returns the number of one bits ("population count") in x.
export function ones_count(x: uint) -> integer {
    if UINT_SIZE == 32 {
        return ones_count32(x as uint32)
    }
    return ones_count64(x as uint64)
}

//go:linkname ones_count8 math/bits.OnesCount8
// ones_count8 returns the number of one bits ("population count") in x.
export function ones_count8(x: uint8) -> integer {
    return POP8TAB[x] as integer
}

//go:linkname ones_count16 math/bits.OnesCount16
// ones_count16 returns the number of one bits ("population count") in x.
export function ones_count16(x: uint16) -> integer {
    return (POP8TAB[x >> 8] + POP8TAB[x & 0xff]) as integer
}

//go:linkname ones_count32 math/bits.OnesCount32
// ones_count32 returns the number of one bits ("population count") in x.
export function ones_count32(x: uint32) -> integer {
    return (POP8TAB[x >> 24] + POP8TAB[(x >> 16) & 0xff] + POP8TAB[(x >> 8) & 0xff] + POP8TAB[x & 0xff]) as integer
}

//go:linkname ones_count64 math/bits.OnesCount64
// ones_count64 returns the number of one bits ("population count") in x.
export function ones_count64(mutable x: uint64) -> integer {
    // Implementation: Parallel summing of adjacent bits.
    // See "Hacker's Delight", Chap. 5: Counting Bits.
    // The following pattern shows the general approach:
    // x = x>>1&(m0&m) + x&(m0&m)
    // x = x>>2&(m1&m) + x&(m1&m)
    // x = x>>4&(m2&m) + x&(m2&m)
    // x = x>>8&(m3&m) + x&(m3&m)
    // x = x>>16&(m4&m) + x&(m4&m)
    // x = x>>32&(m5&m) + x&(m5&m)
    // return int(x)
    // Masking (& operations) can be left away when there's no
    // danger that a field's sum will carry over into the next
    // field: Since the result cannot be > 64, 8 bits is enough
    // and we can ignore the masks for the shifts by 8 and up.
    // Per "Hacker's Delight", the first line can be simplified
    // more, but it saves at best one instruction, so we leave
    // it alone for clarity.
    const M = (1 << 64) - 1
    x = ((x >> 1) & (M0 & M)) + (x & (M0 & M))
    x = ((x >> 2) & (M1 & M)) + (x & (M1 & M))
    x = ((x >> 4) + x) & (M2 & M)
    x += x >> 8
    x += x >> 16
    x += x >> 32
    return (x as integer) & ((1 << 7) - 1)
}

//go:linkname rotate_left math/bits.RotateLeft
// rotate_left returns the value of x rotated left by (k mod `UINT_SIZE`) bits.
// To rotate x right by k bits, call RotateLeft(x, -k).
// This function's execution time does not depend on the inputs.
export function rotate_left(x: uint, k: integer) -> uint {
    if UINT_SIZE == 32 {
        return rotate_left32(x as uint32, k) as uint
    }
    return rotate_left64(x as uint64, k) as uint
}

//go:linkname rotate_left8 math/bits.RotateLeft8
// rotate_left8 returns the value of x rotated left by (k mod 8) bits.
// To rotate x right by k bits, call RotateLeft8(x, -k).
// This function's execution time does not depend on the inputs.
export function rotate_left8(x: uint8, k: integer) -> uint8 {
    const N = 8
    let s = (k as uint) & (N - 1)
    return (x << s) | (x >> (N - s))
}

//go:linkname rotate_left16 math/bits.RotateLeft16
// rotate_left16 returns the value of x rotated left by (k mod 16) bits.
// To rotate x right by k bits, call RotateLeft16(x, -k).
// This function's execution time does not depend on the inputs.
export function rotate_left16(x: uint16, k: integer) -> uint16 {
    const N = 16
    let s = (k as uint) & (N - 1)
    return (x << s) | (x >> (N - s))
}

//go:linkname rotate_left32 math/bits.RotateLeft32
// rotate_left32 returns the value of x rotated left by (k mod 32) bits.
// To rotate x right by k bits, call RotateLeft32(x, -k).
// This function's execution time does not depend on the inputs.
export function rotate_left32(x: uint32, k: integer) -> uint32 {
    const N = 32
    let s = (k as uint) & (N - 1)
    return (x << s) | (x >> (N - s))
}

//go:linkname rotate_left64 math/bits.RotateLeft64
// rotate_left64 returns the value of x rotated left by (k mod 64) bits.
// To rotate x right by k bits, call RotateLeft64(x, -k).
// This function's execution time does not depend on the inputs.
export function rotate_left64(x: uint64, k: integer) -> uint64 {
    const N = 64
    let s = (k as uint) & (N - 1)
    return (x << s) | (x >> (N - s))
}

//go:linkname reverse math/bits.Reverse
// reverse returns the value of x with its bits in reversed order.
export function reverse(x: uint) -> uint {
    if UINT_SIZE == 32 {
        return reverse32(x as uint32) as uint
    }
    return reverse64(x as uint64) as uint
}

//go:linkname reverse8 math/bits.Reverse8
// reverse8 returns the value of x with its bits in reversed order.
export function reverse8(x: uint8) -> uint8 {
    return REV8TAB[x]
}

//go:linkname reverse16 math/bits.Reverse16
// reverse16 returns the value of x with its bits in reversed order.
export function reverse16(x: uint16) -> uint16 {
    return (REV8TAB[x >> 8] as uint16) | ((REV8TAB[x & 0xff] as uint16) << 8)
}

//go:linkname reverse32 math/bits.Reverse32
// reverse32 returns the value of x with its bits in reversed order.
export function reverse32(mutable x: uint32) -> uint32 {
    const M = (1 << 32) - 1
    x = ((x >> 1) & (M0 & M)) | ((x & (M0 & M)) << 1)
    x = ((x >> 2) & (M1 & M)) | ((x & (M1 & M)) << 2)
    x = ((x >> 4) & (M2 & M)) | ((x & (M2 & M)) << 4)
    return reverse_bytes32(x)
}

//go:linkname reverse64 math/bits.Reverse64
// reverse64 returns the value of x with its bits in reversed order.
export function reverse64(mutable x: uint64) -> uint64 {
    const M = (1 << 64) - 1
    x = ((x >> 1) & (M0 & M)) | ((x & (M0 & M)) << 1)
    x = ((x >> 2) & (M1 & M)) | ((x & (M1 & M)) << 2)
    x = ((x >> 4) & (M2 & M)) | ((x & (M2 & M)) << 4)
    return reverse_bytes64(x)
}

//go:linkname reverse_bytes math/bits.ReverseBytes
// reverse_bytes returns the value of x with its bytes in reversed order.
// This function's execution time does not depend on the inputs.
export function reverse_bytes(x: uint) -> uint {
    if UINT_SIZE == 32 {
        return reverse_bytes32(x as uint32) as uint
    }
    return reverse_bytes64(x as uint64) as uint
}

//go:linkname reverse_bytes16 math/bits.ReverseBytes16
// reverse_bytes16 returns the value of x with its bytes in reversed order.
// This function's execution time does not depend on the inputs.
export function reverse_bytes16(x: uint16) -> uint16 {
    return (x >> 8) | (x << 8)
}

//go:linkname reverse_bytes32 math/bits.ReverseBytes32
// reverse_bytes32 returns the value of x with its bytes in reversed order.
// This function's execution time does not depend on the inputs.
export function reverse_bytes32(mutable x: uint32) -> uint32 {
    const M = (1 << 32) - 1
    x = ((x >> 8) & (M3 & M)) | ((x & (M3 & M)) << 8)
    return (x >> 16) | (x << 16)
}

//go:linkname reverse_bytes64 math/bits.ReverseBytes64
// reverse_bytes64 returns the value of x with its bytes in reversed order.
// This function's execution time does not depend on the inputs.
export function reverse_bytes64(mutable x: uint64) -> uint64 {
    const M = (1 << 64) - 1
    x = ((x >> 8) & (M3 & M)) | ((x & (M3 & M)) << 8)
    x = ((x >> 16) & (M4 & M)) | ((x & (M4 & M)) << 16)
    return (x >> 32) | (x << 32)
}

//go:linkname len math/bits.Len
// len returns the minimum number of bits required to represent x; the result is 0 for x == 0.
export function len(x: uint) -> integer {
    if UINT_SIZE == 32 {
        return len32(x as uint32)
    }
    return len64(x as uint64)
}

//go:linkname len8 math/bits.Len8
// len8 returns the minimum number of bits required to represent x; the result is 0 for x == 0.
export function len8(x: uint8) -> integer {
    return LEN8TAB[x] as integer
}

//go:linkname len16 math/bits.Len16
// len16 returns the minimum number of bits required to represent x; the result is 0 for x == 0.
export function len16(mutable x: uint16) -> integer {
    let mutable n: integer = 0
    if x >= 1 << 8 {
        x >>= 8
        n = 8
    }
    return n + (LEN8TAB[x as uint8] as integer)
}

//go:linkname len32 math/bits.Len32
// len32 returns the minimum number of bits required to represent x; the result is 0 for x == 0.
export function len32(mutable x: uint32) -> integer {
    let mutable n: integer = 0
    if x >= 1 << 16 {
        x >>= 16
        n = 16
    }
    if x >= 1 << 8 {
        x >>= 8
        n += 8
    }
    return n + (LEN8TAB[x as uint8] as integer)
}

//go:linkname len64 math/bits.Len64
// len64 returns the minimum number of bits required to represent x; the result is 0 for x == 0.
export function len64(mutable x: uint64) -> integer {
    let mutable n: integer = 0
    if x >= 1 << 32 {
        x >>= 32
        n = 32
    }
    if x >= 1 << 16 {
        x >>= 16
        n += 16
    }
    if x >= 1 << 8 {
        x >>= 8
        n += 8
    }
    return n + (LEN8TAB[x as uint8] as integer)
}

//go:linkname add math/bits.Add
// add returns the sum with carry of x, y and carry: sum = x + y + carry.
// The carry input must be 0 or 1; otherwise the behavior is undefined.
// The carryOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
export function add(x: uint, y: uint, carry: uint) -> (uint, uint) {
    if UINT_SIZE == 32 {
        let (s32, c32) = add32(x as uint32, y as uint32, carry as uint32)
        return (s32 as uint, c32 as uint)
    }
    let (s64, c64) = add64(x as uint64, y as uint64, carry as uint64)
    return (s64 as uint, c64 as uint)
}

//go:linkname add32 math/bits.Add32
// add32 returns the sum with carry of x, y and carry: sum = x + y + carry.
// The carry input must be 0 or 1; otherwise the behavior is undefined.
// The carryOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
export function add32(x: uint32, y: uint32, carry: uint32) -> (uint32, uint32) {
    let mutable sum: uint32 = 0
    let mutable carry_out: uint32 = 0
    let sum64 = (x as uint64) + (y as uint64) + (carry as uint64)
    sum = sum64 as uint32
    carry_out = (sum64 >> 32) as uint32
    return (sum, carry_out)
}

//go:linkname add64 math/bits.Add64
// add64 returns the sum with carry of x, y and carry: sum = x + y + carry.
// The carry input must be 0 or 1; otherwise the behavior is undefined.
// The carryOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
export function add64(x: uint64, y: uint64, carry: uint64) -> (uint64, uint64) {
    let mutable sum: uint64 = 0
    let mutable carry_out: uint64 = 0
    sum = x + y + carry
    carry_out = ((x & y) | ((x | y) & ~sum)) >> 63
    return (sum, carry_out)
}

//go:linkname sub math/bits.Sub
// sub returns the difference of x, y and borrow: diff = x - y - borrow.
// The borrow input must be 0 or 1; otherwise the behavior is undefined.
// The borrowOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
export function sub(x: uint, y: uint, borrow: uint) -> (uint, uint) {
    if UINT_SIZE == 32 {
        let (d32, b32) = sub32(x as uint32, y as uint32, borrow as uint32)
        return (d32 as uint, b32 as uint)
    }
    let (d64, b64) = sub64(x as uint64, y as uint64, borrow as uint64)
    return (d64 as uint, b64 as uint)
}

//go:linkname sub32 math/bits.Sub32
// sub32 returns the difference of x, y and borrow, diff = x - y - borrow.
// The borrow input must be 0 or 1; otherwise the behavior is undefined.
// The borrowOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
export function sub32(x: uint32, y: uint32, borrow: uint32) -> (uint32, uint32) {
    let mutable diff: uint32 = 0
    let mutable borrow_out: uint32 = 0
    diff = x - y - borrow
    borrow_out = ((~x & y) | (~(x ^ y) & diff)) >> 31
    return (diff, borrow_out)
}

//go:linkname sub64 math/bits.Sub64
// sub64 returns the difference of x, y and borrow: diff = x - y - borrow.
// The borrow input must be 0 or 1; otherwise the behavior is undefined.
// The borrowOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
export function sub64(x: uint64, y: uint64, borrow: uint64) -> (uint64, uint64) {
    let mutable diff: uint64 = 0
    let mutable borrow_out: uint64 = 0
    diff = x - y - borrow
    borrow_out = ((~x & y) | (~(x ^ y) & diff)) >> 63
    return (diff, borrow_out)
}

//go:linkname mul math/bits.Mul
// mul returns the full-width product of x and y: (hi, lo) = x * y
// with the product bits' upper half returned in hi and the lower
// half returned in lo.
// This function's execution time does not depend on the inputs.
export function mul(x: uint, y: uint) -> (uint, uint) {
    if UINT_SIZE == 32 {
        let (h, l) = mul32(x as uint32, y as uint32)
        return (h as uint, l as uint)
    }
    let (h, l) = mul64(x as uint64, y as uint64)
    return (h as uint, l as uint)
}

//go:linkname mul32 math/bits.Mul32
// mul32 returns the 64-bit product of x and y: (hi, lo) = x * y
// with the product bits' upper half returned in hi and the lower
// half returned in lo.
// This function's execution time does not depend on the inputs.
export function mul32(x: uint32, y: uint32) -> (uint32, uint32) {
    let mutable hi: uint32 = 0
    let mutable lo: uint32 = 0
    let tmp = (x as uint64) * (y as uint64)
    (hi, lo) = ((tmp >> 32) as uint32, tmp as uint32)
    return (hi, lo)
}

//go:linkname mul64 math/bits.Mul64
// mul64 returns the 128-bit product of x and y: (hi, lo) = x * y
// with the product bits' upper half returned in hi and the lower
// half returned in lo.
// This function's execution time does not depend on the inputs.
export function mul64(x: uint64, y: uint64) -> (uint64, uint64) {
    let mutable hi: uint64 = 0
    let mutable lo: uint64 = 0
    const MASK32 = (1 << 32) - 1
    let x0 = x & MASK32
    let x1 = x >> 32
    let y0 = y & MASK32
    let y1 = y >> 32
    let w0 = x0 * y0
    let t = x1 * y0 + (w0 >> 32)
    let mutable w1 = t & MASK32
    let w2 = t >> 32
    w1 += x0 * y1
    hi = x1 * y1 + w2 + (w1 >> 32)
    lo = x * y
    return (hi, lo)
}

//go:linkname div math/bits.Div
// div returns the quotient and remainder of (hi, lo) divided by y:
// quo = (hi, lo)/y, rem = (hi, lo)%y with the dividend bits' upper
// half in parameter hi and the lower half in parameter lo.
// Div panics for y == 0 (division by zero) or y <= hi (quotient overflow).
export function div(hi: uint, lo: uint, y: uint) -> (uint, uint) {
    if UINT_SIZE == 32 {
        let (q, r) = div32(hi as uint32, lo as uint32, y as uint32)
        return (q as uint, r as uint)
    }
    let (q, r) = div64(hi as uint64, lo as uint64, y as uint64)
    return (q as uint, r as uint)
}

//go:linkname div32 math/bits.Div32
// div32 returns the quotient and remainder of (hi, lo) divided by y:
// quo = (hi, lo)/y, rem = (hi, lo)%y with the dividend bits' upper
// half in parameter hi and the lower half in parameter lo.
// Div32 panics for y == 0 (division by zero) or y <= hi (quotient overflow).
export function div32(hi: uint32, lo: uint32, y: uint32) -> (uint32, uint32) {
    let mutable quo: uint32 = 0
    let mutable rem: uint32 = 0
    if y != 0 and y <= hi {
        panic(overflow_error)
    }
    let z = ((hi as uint64) << 32) | (lo as uint64)
    (quo, rem) = ((z / (y as uint64)) as uint32, (z % (y as uint64)) as uint32)
    return (quo, rem)
}

//go:linkname div64 math/bits.Div64
// div64 returns the quotient and remainder of (hi, lo) divided by y:
// quo = (hi, lo)/y, rem = (hi, lo)%y with the dividend bits' upper
// half in parameter hi and the lower half in parameter lo.
// Div64 panics for y == 0 (division by zero) or y <= hi (quotient overflow).
export function div64(hi: uint64, lo: uint64, mutable y: uint64) -> (uint64, uint64) {
    if y == 0 {
        panic(divide_error)
    }
    if y <= hi {
        panic(overflow_error)
    }
    if hi == 0 {
        return (lo / y, lo % y)
    }
    let s = leading_zeros64(y) as uint
    y <<= s
    const TWO32 = 1 << 32
    const MASK32 = TWO32 - 1
    let yn1 = y >> 32
    let yn0 = y & MASK32
    let un32 = (hi << s) | (lo >> (64 - s))
    let un10 = lo << s
    let un1 = un10 >> 32
    let un0 = un10 & MASK32
    let mutable q1 = un32 / yn1
    let mutable rhat = un32 - q1 * yn1
    while q1 >= TWO32 or q1 * yn0 > TWO32 * rhat + un1 {
        q1 -= 1
        rhat += yn1
        if rhat >= TWO32 {
            break
        }
    }
    let un21 = un32 * TWO32 + un1 - q1 * y
    let mutable q0 = un21 / yn1
    rhat = un21 - q0 * yn1
    while q0 >= TWO32 or q0 * yn0 > TWO32 * rhat + un0 {
        q0 -= 1
        rhat += yn1
        if rhat >= TWO32 {
            break
        }
    }
    return (q1 * TWO32 + q0, (un21 * TWO32 + un0 - q0 * y) >> s)
}

//go:linkname rem math/bits.Rem
// rem returns the remainder of (hi, lo) divided by y. Rem panics for
// y == 0 (division by zero) but, unlike Div, it doesn't panic on a
// quotient overflow.
export function rem(hi: uint, lo: uint, y: uint) -> uint {
    if UINT_SIZE == 32 {
        return rem32(hi as uint32, lo as uint32, y as uint32) as uint
    }
    return rem64(hi as uint64, lo as uint64, y as uint64) as uint
}

//go:linkname rem32 math/bits.Rem32
// rem32 returns the remainder of (hi, lo) divided by y. Rem32 panics
// for y == 0 (division by zero) but, unlike `div32`, it doesn't panic
// on a quotient overflow.
export function rem32(hi: uint32, lo: uint32, y: uint32) -> uint32 {
    return ((((hi as uint64) << 32) | (lo as uint64)) % (y as uint64)) as uint32
}

//go:linkname rem64 math/bits.Rem64
// rem64 returns the remainder of (hi, lo) divided by y. Rem64 panics
// for y == 0 (division by zero) but, unlike `div64`, it doesn't panic
// on a quotient overflow.
export function rem64(hi: uint64, lo: uint64, y: uint64) -> uint64 {
    let (_, rem) = div64(hi % y, lo, y)
    return rem
}

// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/arithmetic.x
module codegen

export function add_large_const(a: uint64, mutable out: [uint64]) {
    out[0] = a + 0x100000000
    out[1] = a + 0xFFFFFFFE00000000
    out[2] = a + 1234567
    out[3] = a - 1234567
    out[4] = a + 0x7FFF7FFF
    out[5] = a - 2147483647
    out[6] = a - 2147483648
    out[7] = a + 0x7FFF8000
    out[8] = a - 32768
    out[9] = a - 32769
}

export function add_large_const2(a: integer, mutable out: [integer]) {
    out[0] = a + 0x10000
}

let mutable ef: integer

export function sub_mem(mutable arr: [integer], b: integer, c: integer, d: integer) -> integer {
    arr[2] -= b
    arr[3] -= b
    arr[4] -= 1
    arr[5] -= 20
    ef -= arr[b]
    arr[c] -= b
    arr[d] -= 15
    arr[b] -= 1
    arr[8] -= 1
    return arr[0] - arr[1]
}

export function sub_from_const(a: integer) -> integer {
    let b = 40 - a
    return b
}

export function sub_from_const_neg(a: integer) -> integer {
    let c = 40 - -a
    return c
}

export function sub_sub_from_const(a: integer) -> integer {
    let c = 40 - (20 - a)
    return c
}

export function add_sub_from_const(a: integer) -> integer {
    let c = 40 + 20 - a
    return c
}

export function neg_sub_from_const(a: integer) -> integer {
    let c = -(20 - a)
    return c
}

export function neg_add_from_const_neg(a: integer) -> integer {
    let c = -(-40 + a)
    return c
}

export function sub_sub_neg_simplify(a: integer, b: integer) -> integer {
    let r = a - b - a
    return r
}

export function sub_add_simplify(a: integer, b: integer) -> integer {
    let r = a + b - a
    return r
}

export function sub_add_simplify2(a: integer, b: integer, c: integer) -> (integer, integer, integer, integer, integer, integer) {
    let r = a + b - (a + c)
    let r1 = a + b - (c + a)
    let r2 = b + a - (a + c)
    let r3 = b + a - (c + a)
    let r4 = a - c + c + b
    let r5 = a - c + b + c
    return (r, r1, r2, r3, r4, r5)
}

export function sub_add_neg_simplify(a: integer, b: integer) -> integer {
    let r = a - (b + a)
    return r
}

export function add_add_sub_simplify(a: integer, b: integer, c: integer) -> integer {
    let r = a + b + c - a
    return r
}

export function neg_to_int32(a: integer) -> integer {
    let r = (-a) as int32 as integer
    return r
}

export function pow2_muls(n1: integer, n2: integer) -> (integer, integer) {
    let a = n1 * 32
    let b = -64 * n2
    return (a, b)
}

export function mul_2(n1: int32, n2: int64) -> (int32, int64) {
    let a = n1 * 2
    let b = n2 * 2
    return (a, b)
}

export function mul_96(n: integer) -> integer {
    return n * 96
}

export function mul_n120(n: integer) -> integer {
    return n * -120
}

export function mul_mem_src(mutable a: [uint32], mutable b: [float32]) {
    a[0] *= a[1]
    b[0] *= b[1]
}

export function merge_muls1(n: integer) -> integer {
    return 15 * n + 31 * n
}

export function merge_muls2(n: integer) -> integer {
    return 5 * n + 7 * (n + 1) + 11 * (n + 2)
}

export function merge_muls3(a: integer, n: integer) -> integer {
    return a * n + 19 * n
}

export function merge_muls4(n: integer) -> integer {
    return 23 * n - 9 * n
}

export function merge_muls5(a: integer, n: integer) -> integer {
    return a * n - 19 * n
}

export function fold_neg_mul(a: integer) -> integer {
    return -a * 11
}

export function fold2_neg_mul(a: integer, b: integer) -> integer {
    return -a * -b
}

export function mul32(a: int32, b: int32) -> int64 {
    return (a as int64) * (b as int64)
}

export function mul32_u(a: uint32, b: uint32) -> uint64 {
    return (a as uint64) * (b as uint64)
}

export function simplify_neg_mul_const(a: integer) -> integer {
    return -(a * -11)
}

export function simplify_neg_mul(a: integer, b: integer) -> integer {
    return -(-a * b)
}

export function div_mem_src(mutable a: [float]) {
    a[0] /= a[1]
}

export function pow2_divs(n1: uint, n2: integer) -> (uint, integer) {
    let a = n1 / 32
    let b = n2 / 64
    return (a, b)
}

// Check that constant divisions get turned into MULs
export function const_divs(n1: uint, n2: integer) -> (uint, integer) {
    let a = n1 / 17
    let b = n2 / 17
    return (a, b)
}

export function float_divs(a: [float32]) -> float32 {
    return a[1] / a[2]
}

export function pow2_mods(n1: uint, n2: integer) -> (uint, integer) {
    let a = n1 % 32
    let b = n2 % 64
    return (a, b)
}

// Check that signed divisibility checks get converted to AND on low bits
export function pow2_divisible_signed(n1: integer, n2: integer) -> (boolean, boolean) {
    let a = n1 % 64 == 0
    let b = n2 % 64 != 0
    return (a, b)
}

// Check that constant modulo divs get turned into MULs
export function const_mods(n1: uint, n2: integer) -> (uint, integer) {
    let a = n1 % 17
    let b = n2 % 17
    return (a, b)
}

// Check that divisibility checks x%c==0 are converted to MULs and rotates
export function divisible_u(n: uint) -> (boolean, boolean) {
    let even = n % 6 == 0
    let odd = n % 19 == 0
    return (even, odd)
}

export function divisible(n: integer) -> (boolean, boolean) {
    let even = n % 6 == 0
    let odd = n % 19 == 0
    return (even, odd)
}

// Check that fix-up code is not generated for divisions where it has been proven that
// that the divisor is not -1 or that the dividend is > MinIntNN.
export function no_fix64_a(divr: int64) -> (int64, int64) {
    let mutable d: int64 = 42
    let mutable e: int64 = 84
    if divr > 5 {
        d /= divr
        e %= divr
        d += e
    }
    return (d, e)
}

export function no_fix64_b(divd: int64) -> (int64, int64) {
    let mutable d: int64 = 0
    let mutable e: int64 = 0
    let divr: int64 = -1
    if divd > -9223372036854775808 {
        d = divd / divr
        e = divd % divr
        d += e
    }
    return (d, e)
}

export function no_fix32_a(divr: int32) -> (int32, int32) {
    let mutable d: int32 = 42
    let mutable e: int32 = 84
    if divr > 5 {
        d /= divr
        e %= divr
        d += e
    }
    return (d, e)
}

export function no_fix32_b(divd: int32) -> (int32, int32) {
    let mutable d: int32 = 0
    let mutable e: int32 = 0
    let divr: int32 = -1
    if divd > -2147483648 {
        d = divd / divr
        e = divd % divr
        d += e
    }
    return (d, e)
}

export function no_fix16_a(divr: int16) -> (int16, int16) {
    let mutable d: int16 = 42
    let mutable e: int16 = 84
    if divr > 5 {
        d /= divr
        e %= divr
        d += e
    }
    return (d, e)
}

export function no_fix16_b(divd: int16) -> (int16, int16) {
    let mutable d: int16 = 0
    let mutable e: int16 = 0
    let divr: int16 = -1
    if divd > -32768 {
        d = divd / divr
        e = divd % divr
        d += e
    }
    return (d, e)
}

export function len_div1(a: [integer]) -> integer {
    return a.length() / 1024
}

export function len_div2(s: string) -> integer {
    return s.length() / (4097 >> 1)
}

export function len_mod1(a: [integer]) -> integer {
    return a.length() % 1024
}

export function len_mod2(s: string) -> integer {
    return s.length() % (4097 >> 1)
}

export function cap_div(a: [integer]) -> integer {
    return a.capacity() / ((1 << 11) + 2048)
}

export function cap_mod(a: [integer]) -> integer {
    return a.capacity() % ((1 << 11) + 2048)
}

export function add_mul(x: integer) -> integer {
    return 2 * x + 1
}

export function add_shift(a: integer, b: integer) -> integer {
    return a + (b << 4)
}

export function mula(a: uint32, b: uint32, c: uint32) -> (uint32, uint32, uint32) {
    let r0 = a * b + c
    let r1 = c * 79 + a
    let r2 = b * 64 + c
    return (r0, r1, r2)
}

export function muls(a: uint32, b: uint32, c: uint32) -> (uint32, uint32, uint32) {
    let r0 = c - a * b
    let r1 = a - c * 79
    let r2 = c - b * 64
    return (r0, r1, r2)
}

function add_special(mutable a: uint32, mutable b: uint32, mutable c: uint32) -> (uint32, uint32, uint32) {
    a += 1
    b -= 1
    c += 128
    return (a, b, c)
}

// Divide -> shift rules usually require fixup for negative inputs.
// If the input is non-negative, make sure the unsigned form is generated.
function div_int(v: int64) -> int64 {
    if v < 0 {
        return v / 256
    }
    return v / 512
}

// The reassociate rules "x - (z + C) -> (x - z) - C" and
// "(z + C) -x -> C + (z - x)" can optimize the following cases.
function constant_fold1(i0: integer, j0: integer, i1: integer, j1: integer, i2: integer, j2: integer, i3: integer, j3: integer) -> (integer, integer, integer, integer) {
    let r0 = i0 + 3 - (j0 + 1)
    let r1 = i1 - 3 - (j1 + 1)
    let r2 = i2 + 3 - (j2 - 1)
    let r3 = i3 - 3 - (j3 - 1)
    return (r0, r1, r2, r3)
}

// The reassociate rules "x - (z + C) -> (x - z) - C" and
// "(C - z) - x -> C - (z + x)" can optimize the following cases.
function constant_fold2(i0: integer, j0: integer, i1: integer, j1: integer) -> (integer, integer) {
    let r0 = 3 - i0 - (j0 + 1)
    let r1 = 3 - i1 - (j1 - 1)
    return (r0, r1)
}

function constant_fold3(i: integer, j: integer) -> integer {
    let r = 5 * i * 6 * j
    return r
}

export function int64_min(a: int64, b: int64) -> int64 {
    return min(a, b)
}

export function int64_max(a: int64, b: int64) -> int64 {
    return max(a, b)
}

export function uint64_min(a: uint64, b: uint64) -> uint64 {
    return min(a, b)
}

export function uint64_max(a: uint64, b: uint64) -> uint64 {
    return max(a, b)
}

// PPC64x: Canonicalization of uint8/uint16 logical immediates
export function u16_and(v: uint16) -> uint16 {
    return v & (1 << 15)
}

export function u16_or(v: uint16) -> uint16 {
    return v | (1 << 15)
}

export function u16_xor(v: uint16) -> uint16 {
    return v ^ (1 << 15)
}

export function u8_and(v: uint8) -> uint8 {
    return v & (1 << 7)
}

export function u8_or(v: uint8) -> uint8 {
    return v | (1 << 7)
}

export function u8_xor(v: uint8) -> uint8 {
    return v ^ (1 << 7)
}

function mul9223372036854775808(a: uint64) -> uint64 {
    return a * 9223372036854775808
}

function mulneg17293822569102704640(a: uint64) -> uint64 {
    return a * 17293822569102704640
}

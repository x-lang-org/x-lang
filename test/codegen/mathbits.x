// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/mathbits.x
module codegen

import math.bits
import unsafe

export function leading_zeros(n: uint) -> integer {
    return bits::leading_zeros(n)
}

export function leading_zeros64(n: uint64) -> integer {
    return bits::leading_zeros64(n)
}

export function leading_zeros32(n: uint32) -> integer {
    return bits::leading_zeros32(n)
}

export function leading_zeros16(n: uint16) -> integer {
    return bits::leading_zeros16(n)
}

export function leading_zeros8(n: uint8) -> integer {
    return bits::leading_zeros8(n)
}

export function len(n: uint) -> integer {
    return bits::len(n)
}

export function len64(n: uint64) -> integer {
    return bits::len64(n)
}

export function sub_from_len64(n: uint64) -> integer {
    return 64 - bits::len64(n)
}

export function compare_with_len64(n: uint64) -> boolean {
    return bits::len64(n) < 9
}

export function len32(n: uint32) -> integer {
    return bits::len32(n)
}

export function len16(n: uint16) -> integer {
    return bits::len16(n)
}

export function len8(n: uint8) -> integer {
    return bits::len8(n)
}

// TODO(register args) Restore a m d 6 4 / v 1 :.*x86HasPOPCNT when only one ABI is tested.
export function ones_count(n: uint) -> integer {
    return bits::ones_count(n)
}

export function ones_count64(n: uint64) -> integer {
    return bits::ones_count64(n)
}

export function ones_count32(n: uint32) -> integer {
    return bits::ones_count32(n)
}

export function ones_count16(n: uint16) -> integer {
    return bits::ones_count16(n)
}

export function ones_count8(n: uint8) -> integer {
    return bits::ones_count8(n)
}

export function reverse(n: uint) -> uint {
    return bits::reverse(n)
}

export function reverse64(n: uint64) -> uint64 {
    return bits::reverse64(n)
}

export function reverse32(n: uint32) -> uint32 {
    return bits::reverse32(n)
}

export function reverse16(n: uint16) -> uint16 {
    return bits::reverse16(n)
}

export function reverse8(n: uint8) -> uint8 {
    return bits::reverse8(n)
}

export function reverse_bytes(n: uint) -> uint {
    return bits::reverse_bytes(n)
}

export function reverse_bytes64(n: uint64) -> uint64 {
    return bits::reverse_bytes64(n)
}

export function reverse_bytes32(n: uint32) -> uint32 {
    return bits::reverse_bytes32(n)
}

export function reverse_bytes16(n: uint16) -> uint16 {
    return bits::reverse_bytes16(n)
}

export function rotate_left64(n: uint64) -> uint64 {
    return bits::rotate_left64(n, 37)
}

export function rotate_left32(n: uint32) -> uint32 {
    return bits::rotate_left32(n, 9)
}

export function rotate_left16(n: uint16, s: integer) -> uint16 {
    return bits::rotate_left16(n, s)
}

export function rotate_left8(n: uint8, s: integer) -> uint8 {
    return bits::rotate_left8(n, s)
}

export function rotate_left_variable(n: uint, m: integer) -> uint {
    return bits::rotate_left(n, m)
}

export function rotate_left_variable64(n: uint64, m: integer) -> uint64 {
    return bits::rotate_left64(n, m)
}

export function rotate_left_variable32(n: uint32, m: integer) -> uint32 {
    return bits::rotate_left32(n, m)
}

export function trailing_zeros(n: uint) -> integer {
    return bits::trailing_zeros(n)
}

export function trailing_zeros64(n: uint64) -> integer {
    return bits::trailing_zeros64(n)
}

export function trailing_zeros64_subtract(n: uint64) -> integer {
    return bits::trailing_zeros64(1 - n)
}

export function trailing_zeros32(n: uint32) -> integer {
    return bits::trailing_zeros32(n)
}

export function trailing_zeros16(n: uint16) -> integer {
    return bits::trailing_zeros16(n)
}

export function trailing_zeros8(n: uint8) -> integer {
    return bits::trailing_zeros8(n)
}

export function iterate_bits(mutable n: uint) -> integer {
    let mutable i = 0
    while n != 0 {
        i += bits::trailing_zeros(n)
        n &= n - 1
    }
    return i
}

export function iterate_bits64(mutable n: uint64) -> integer {
    let mutable i = 0
    while n != 0 {
        i += bits::trailing_zeros64(n)
        n &= n - 1
    }
    return i
}

export function iterate_bits32(mutable n: uint32) -> integer {
    let mutable i = 0
    while n != 0 {
        i += bits::trailing_zeros32(n)
        n &= n - 1
    }
    return i
}

export function iterate_bits16(mutable n: uint16) -> integer {
    let mutable i = 0
    while n != 0 {
        i += bits::trailing_zeros16(n)
        n &= n - 1
    }
    return i
}

export function iterate_bits8(mutable n: uint8) -> integer {
    let mutable i = 0
    while n != 0 {
        i += bits::trailing_zeros8(n)
        n &= n - 1
    }
    return i
}

export function add(x: uint, y: uint, ci: uint) -> (uint, uint) {
    return bits::add(x, y, ci)
}

export function add_c(x: uint, ci: uint) -> (uint, uint) {
    return bits::add(x, 7, ci)
}

export function add_z(x: uint, y: uint) -> (uint, uint) {
    return bits::add(x, y, 0)
}

export function add_r(x: uint, y: uint, ci: uint) -> uint {
    let (r, _) = bits::add(x, y, ci)
    return r
}

export function add_m(p: &[uint; 3], q: &[uint; 3], mutable r: &[uint; 3]) {
    let mutable c: uint = 0
    (r[0], c) = bits::add(p[0], q[0], c)
    (r[1], c) = bits::add(p[1], q[1], c)
    (r[2], c) = bits::add(p[2], q[2], c)
}

export function add64(x: uint64, y: uint64, ci: uint64) -> (uint64, uint64) {
    return bits::add64(x, y, ci)
}

export function add64_c(x: uint64, ci: uint64) -> (uint64, uint64) {
    return bits::add64(x, 7, ci)
}

export function add64_z(x: uint64, y: uint64) -> (uint64, uint64) {
    return bits::add64(x, y, 0)
}

export function add64_r(x: uint64, y: uint64, ci: uint64) -> uint64 {
    let (r, _) = bits::add64(x, y, ci)
    return r
}

export function add64_m(p: &[uint64; 3], q: &[uint64; 3], mutable r: &[uint64; 3]) {
    let mutable c: uint64 = 0
    (r[0], c) = bits::add64(p[0], q[0], c)
    (r[1], c) = bits::add64(p[1], q[1], c)
    (r[2], c) = bits::add64(p[2], q[2], c)
}

export function add64_m0(p: &[uint64; 3], q: &[uint64; 3], mutable r: &[uint64; 3]) {
    let mutable c: uint64 = 0
    (r[0], c) = bits::add64(p[0], q[0], 0)
    (r[1], c) = bits::add64(p[1], 0, c)
    (r[2], c) = bits::add64(p[2], p[2], c)
}

export function add64_m_save_c(p: &[uint64; 2], q: &[uint64; 2], mutable r: &[uint64; 2], mutable c: &[uint64; 2]) {
    (r[0], c[0]) = bits::add64(p[0], q[0], 0)
    (r[1], c[1]) = bits::add64(p[1], q[1], c[0])
}

export function add64_panic_on_overflow_eq(a: uint64, b: uint64) -> uint64 {
    let (r, c) = bits::add64(a, b, 0)
    if c == 1 {
        panic("overflow")
    }
    return r
}

export function add64_panic_on_overflow_ne(a: uint64, b: uint64) -> uint64 {
    let (r, c) = bits::add64(a, b, 0)
    if c != 0 {
        panic("overflow")
    }
    return r
}

export function add64_panic_on_overflow_gt(a: uint64, b: uint64) -> uint64 {
    let (r, c) = bits::add64(a, b, 0)
    if c > 0 {
        panic("overflow")
    }
    return r
}

export function add64_m_panic_on_overflow_eq(a: [uint64; 2], b: [uint64; 2]) -> [uint64; 2] {
    let mutable r: [uint64; 2] = ([uint64; 2])::zero()
    let mutable c: uint64 = 0
    (r[0], c) = bits::add64(a[0], b[0], c)
    (r[1], c) = bits::add64(a[1], b[1], c)
    if c == 1 {
        panic("overflow")
    }
    return r
}

export function add64_m_panic_on_overflow_ne(a: [uint64; 2], b: [uint64; 2]) -> [uint64; 2] {
    let mutable r: [uint64; 2] = ([uint64; 2])::zero()
    let mutable c: uint64 = 0
    (r[0], c) = bits::add64(a[0], b[0], c)
    (r[1], c) = bits::add64(a[1], b[1], c)
    if c != 0 {
        panic("overflow")
    }
    return r
}

export function add64_m_panic_on_overflow_gt(a: [uint64; 2], b: [uint64; 2]) -> [uint64; 2] {
    let mutable r: [uint64; 2] = ([uint64; 2])::zero()
    let mutable c: uint64 = 0
    (r[0], c) = bits::add64(a[0], b[0], c)
    (r[1], c) = bits::add64(a[1], b[1], c)
    if c > 0 {
        panic("overflow")
    }
    return r
}

// Verify independent carry chain operations are scheduled efficiently
// and do not cause unnecessary save/restore of the CA bit.
// This is an example of why CarryChainTail priority must be lower
// (earlier in the block) than Memory. f[0]=f1 could be scheduled
// after the first two lower 64 bit limb adds, but before either
// high 64 bit limbs are added.
// This is what happened on PPC64 when compiling
// crypto/internal/edwards25519/field.feMulGeneric.
export function add64_multiple_chains(a: [uint64; 2], b: [uint64; 2], c: [uint64; 2], mutable d: [uint64; 2]) -> [uint64; 2] {
    let mutable cx: uint64 = 0
    let mutable d1: uint64 = 0
    let mutable d2: uint64 = 0
    let a1 = a[0]
    let a2 = a[1]
    let b1 = b[0]
    let b2 = b[1]
    let c1 = c[0]
    let c2 = c[1]
    (d1, cx) = bits::add64(a1, b1, 0)
    (d2, _) = bits::add64(a2, b2, cx)
    (d1, cx) = bits::add64(c1, d1, 0)
    (d2, _) = bits::add64(c2, d2, cx)
    d[0] = d1
    d[1] = d2
    return d
}

export function sub(x: uint, y: uint, ci: uint) -> (uint, uint) {
    return bits::sub(x, y, ci)
}

export function sub_c(x: uint, ci: uint) -> (uint, uint) {
    return bits::sub(x, 7, ci)
}

export function sub_z(x: uint, y: uint) -> (uint, uint) {
    return bits::sub(x, y, 0)
}

export function sub_r(x: uint, y: uint, ci: uint) -> uint {
    let (r, _) = bits::sub(x, y, ci)
    return r
}

export function sub_m(p: &[uint; 3], q: &[uint; 3], mutable r: &[uint; 3]) {
    let mutable c: uint = 0
    (r[0], c) = bits::sub(p[0], q[0], c)
    (r[1], c) = bits::sub(p[1], q[1], c)
    (r[2], c) = bits::sub(p[2], q[2], c)
}

export function sub64(x: uint64, y: uint64, ci: uint64) -> (uint64, uint64) {
    return bits::sub64(x, y, ci)
}

export function sub64_c(x: uint64, ci: uint64) -> (uint64, uint64) {
    return bits::sub64(x, 7, ci)
}

export function sub64_z(x: uint64, y: uint64) -> (uint64, uint64) {
    return bits::sub64(x, y, 0)
}

export function sub64_r(x: uint64, y: uint64, ci: uint64) -> uint64 {
    let (r, _) = bits::sub64(x, y, ci)
    return r
}

export function sub64_m(p: &[uint64; 3], q: &[uint64; 3], mutable r: &[uint64; 3]) {
    let mutable c: uint64 = 0
    (r[0], c) = bits::sub64(p[0], q[0], c)
    (r[1], c) = bits::sub64(p[1], q[1], c)
    (r[2], c) = bits::sub64(p[2], q[2], c)
}

export function sub64_m_save_c(p: &[uint64; 2], q: &[uint64; 2], mutable r: &[uint64; 2], mutable c: &[uint64; 2]) {
    (r[0], c[0]) = bits::sub64(p[0], q[0], 0)
    (r[1], c[1]) = bits::sub64(p[1], q[1], c[0])
}

export function sub64_panic_on_overflow_eq(a: uint64, mutable b: uint64) -> uint64 {
    let mutable r: uint64 = 0
    (r, b) = bits::sub64(a, b, 0)
    if b == 1 {
        panic("overflow")
    }
    return r
}

export function sub64_panic_on_overflow_ne(a: uint64, mutable b: uint64) -> uint64 {
    let mutable r: uint64 = 0
    (r, b) = bits::sub64(a, b, 0)
    if b != 0 {
        panic("overflow")
    }
    return r
}

export function sub64_panic_on_overflow_gt(a: uint64, mutable b: uint64) -> uint64 {
    let mutable r: uint64 = 0
    (r, b) = bits::sub64(a, b, 0)
    if b > 0 {
        panic("overflow")
    }
    return r
}

export function sub64_m_panic_on_overflow_eq(a: [uint64; 2], b: [uint64; 2]) -> [uint64; 2] {
    let mutable r: [uint64; 2] = ([uint64; 2])::zero()
    let mutable c: uint64 = 0
    (r[0], c) = bits::sub64(a[0], b[0], c)
    (r[1], c) = bits::sub64(a[1], b[1], c)
    if c == 1 {
        panic("overflow")
    }
    return r
}

export function sub64_m_panic_on_overflow_ne(a: [uint64; 2], b: [uint64; 2]) -> [uint64; 2] {
    let mutable r: [uint64; 2] = ([uint64; 2])::zero()
    let mutable c: uint64 = 0
    (r[0], c) = bits::sub64(a[0], b[0], c)
    (r[1], c) = bits::sub64(a[1], b[1], c)
    if c != 0 {
        panic("overflow")
    }
    return r
}

export function sub64_m_panic_on_overflow_gt(a: [uint64; 2], b: [uint64; 2]) -> [uint64; 2] {
    let mutable r: [uint64; 2] = ([uint64; 2])::zero()
    let mutable c: uint64 = 0
    (r[0], c) = bits::sub64(a[0], b[0], c)
    (r[1], c) = bits::sub64(a[1], b[1], c)
    if c > 0 {
        panic("overflow")
    }
    return r
}

export function mul(x: uint, y: uint) -> (uint, uint) {
    return bits::mul(x, y)
}

export function mul64(x: uint64, y: uint64) -> (uint64, uint64) {
    return bits::mul64(x, y)
}

export function mul64_hi_only(x: uint64, y: uint64) -> uint64 {
    let (hi, _) = bits::mul64(x, y)
    return hi
}

export function mul64_lo_only(x: uint64, y: uint64) -> uint64 {
    let (_, lo) = bits::mul64(x, y)
    return lo
}

export function mul64_const() -> (uint64, uint64) {
    return bits::mul64(99 + (88 << 8), 1 << 56)
}

export function mul_uint_overflow(p: &uint64) -> [uint64] {
    return unsafe::slice(p, 9)
}

export function div(hi: uint, lo: uint, x: uint) -> (uint, uint) {
    return bits::div(hi, lo, x)
}

export function div32(hi: uint32, lo: uint32, x: uint32) -> (uint32, uint32) {
    return bits::div32(hi, lo, x)
}

export function div64(hi: uint64, lo: uint64, x: uint64) -> (uint64, uint64) {
    return bits::div64(hi, lo, x)
}

export function div64degenerate(x: uint64) -> (uint64, uint64) {
    return bits::div64(0, x, 5)
}

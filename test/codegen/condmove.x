// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/condmove.x
module codegen

import crypto.subtle
import math.bits

function cmovint(c: integer) -> integer {
    let mutable x = c + 4
    if x < 0 {
        x = 182
    }
    return x
}

function cmovchan(mutable x: Channel<integer>, y: Channel<integer>) -> Channel<integer> {
    if x != y {
        x = y
    }
    return x
}

function cmovuintptr(mutable x: uintptr, y: uintptr) -> uintptr {
    if x < y {
        x = -y
    }
    return x
}

function cmov32bit(mutable x: uint32, y: uint32) -> uint32 {
    if x < y {
        x = -y
    }
    return x
}

function cmov16bit(mutable x: uint16, y: uint16) -> uint16 {
    if x < y {
        x = -y
    }
    return x
}

// Floating point comparison. For EQ/NE, we must
// generate special code to handle NaNs.
function cmovfloateq(x: float, y: float) -> integer {
    let mutable a = 128
    if x == y {
        a = 256
    }
    return a
}

function cmovfloatne(x: float, y: float) -> integer {
    let mutable a = 128
    if x != y {
        a = 256
    }
    return a
}

//x:noinline
function frexp(f: float) -> (float, integer) {
    return (1.0, 4)
}

//x:noinline
function ldexp(frac: float, exp: integer) -> float {
    return 1.0
}

// Generate a CMOV with a floating comparison and integer move.
function cmovfloatint2(x: float, y: float) -> float {
    let yfr = 4.0
    let yexp = 5
    let mutable r = x
    while r >= y {
        let (rfr, mutable rexp) = frexp(r)
        if rfr < yfr {
            rexp = rexp - 42
        }
        r = r - ldexp(y, rexp - yexp)
    }
    return r
}

function cmovloaded(x: [integer; 4], mutable y: integer) -> integer {
    if x[2] != 0 {
        y = x[2]
    } else {
        y = y >> 2
    }
    return y
}

function cmovuintptr2(x: uintptr, y: uintptr) -> uintptr {
    let mutable a = x * 2
    if a == 0 {
        a = 256
    }
    return a
}

// Floating point CMOVs are not supported by amd64/arm64/ppc64x
function cmovfloatmove(x: integer, y: integer) -> float {
    let mutable a = 1.0
    if x <= y {
        a = 2.0
    }
    return a
}

// On amd64, the following patterns trigger comparison inversion.
// Test that we correctly invert the CMOV condition
let mutable gsink: int64

let mutable gusink: uint64

function cmovinvert1(x: int64, mutable y: int64) -> int64 {
    if x < gsink {
        y = -y
    }
    return y
}

function cmovinvert2(x: int64, mutable y: int64) -> int64 {
    if x <= gsink {
        y = -y
    }
    return y
}

function cmovinvert3(x: int64, mutable y: int64) -> int64 {
    if x == gsink {
        y = -y
    }
    return y
}

function cmovinvert4(x: int64, mutable y: int64) -> int64 {
    if x != gsink {
        y = -y
    }
    return y
}

function cmovinvert5(x: uint64, mutable y: uint64) -> uint64 {
    if x > gusink {
        y = -y
    }
    return y
}

function cmovinvert6(x: uint64, mutable y: uint64) -> uint64 {
    if x >= gusink {
        y = -y
    }
    return y
}

function cmovload(a: [integer], mutable i: integer, b: boolean) -> integer {
    if b {
        i += 42
    }
    return a[i]
}

function cmovstore(mutable a: [integer], mutable i: integer, b: boolean) {
    if b {
        i += 42
    }
    a[i] = 7
}

let mutable r0: integer

let mutable r1: integer

let mutable r2: integer

let mutable r3: integer

let mutable r4: integer

let mutable r5: integer

function cmovinc(cond: boolean, a: integer, b: integer, mutable c: integer) {
    let mutable x0: integer = 0
    let mutable x1: integer = 0
    if cond {
        x0 = a
    } else {
        x0 = b + 1
    }
    r0 = x0
    if cond {
        x1 = b + 1
    } else {
        x1 = a
    }
    r1 = x1
    if cond {
        c += 1
    }
    r2 = c
}

function cmovinv(cond: boolean, a: integer, b: integer) {
    let mutable x0: integer = 0
    let mutable x1: integer = 0
    if cond {
        x0 = a
    } else {
        x0 = ~b
    }
    r0 = x0
    if cond {
        x1 = ~b
    } else {
        x1 = a
    }
    r1 = x1
}

function cmovneg(cond: boolean, a: integer, b: integer, c: integer) {
    let mutable x0: integer = 0
    let mutable x1: integer = 0
    if cond {
        x0 = a
    } else {
        x0 = -b
    }
    r0 = x0
    if cond {
        x1 = -b
    } else {
        x1 = a
    }
    r1 = x1
}

function cmovsetm(cond: boolean, x: integer) {
    let mutable x0: integer = 0
    let mutable x1: integer = 0
    if cond {
        x0 = -1
    } else {
        x0 = 0
    }
    r0 = x0
    if cond {
        x1 = 0
    } else {
        x1 = -1
    }
    r1 = x1
}

function cmov_fcmp0(s: float, t: float, a: integer, b: integer) {
    let mutable x0: integer = 0
    let mutable x1: integer = 0
    let mutable x2: integer = 0
    let mutable x3: integer = 0
    let mutable x4: integer = 0
    let mutable x5: integer = 0
    if s < t {
        x0 = a
    } else {
        x0 = b + 1
    }
    r0 = x0
    if s <= t {
        x1 = a
    } else {
        x1 = ~b
    }
    r1 = x1
    if s > t {
        x2 = a
    } else {
        x2 = -b
    }
    r2 = x2
    if s >= t {
        x3 = -1
    } else {
        x3 = 0
    }
    r3 = x3
    if s == t {
        x4 = a
    } else {
        x4 = b + 1
    }
    r4 = x4
    if s != t {
        x5 = a
    } else {
        x5 = b + 1
    }
    r5 = x5
}

function cmov_fcmp1(s: float, t: float, a: integer, b: integer) {
    let mutable x0: integer = 0
    let mutable x1: integer = 0
    let mutable x2: integer = 0
    let mutable x3: integer = 0
    let mutable x4: integer = 0
    let mutable x5: integer = 0
    if s < t {
        x0 = b + 1
    } else {
        x0 = a
    }
    r0 = x0
    if s <= t {
        x1 = ~b
    } else {
        x1 = a
    }
    r1 = x1
    if s > t {
        x2 = -b
    } else {
        x2 = a
    }
    r2 = x2
    if s >= t {
        x3 = 0
    } else {
        x3 = -1
    }
    r3 = x3
    if s == t {
        x4 = b + 1
    } else {
        x4 = a
    }
    r4 = x4
    if s != t {
        x5 = b + 1
    } else {
        x5 = a
    }
    r5 = x5
}

function cmovzero1(c: boolean) -> integer {
    let mutable x: integer = 0
    if c {
        x = 182
    }
    return x
}

function cmovzero2(c: boolean) -> integer {
    let mutable x: integer = 0
    if not c {
        x = 182
    }
    return x
}

// Conditionally selecting between a value or 0 can be done without
// an extra load of 0 to a register on PPC64 by using R0 (which always
// holds the value $0) instead. Verify both cases where either arg1
// or arg2 is zero.
function cmovzeroreg0(a: integer, b: integer) -> integer {
    let mutable x = 0
    if a == b {
        x = a
    }
    return x
}

function cmovzeroreg1(a: integer, b: integer) -> integer {
    let mutable x = a
    if a == b {
        x = 0
    }
    return x
}

function cmovmathadd(mutable a: uint, b: boolean) -> uint {
    if b {
        a += 1
    }
    return a
}

function cmovmathaddelse(mutable a: uint, b: boolean) -> uint {
    if not b {
        a += 1
    }
    return a
}

function cmovmathadd2(mutable a: uint, b: boolean) -> uint {
    if b {
        a += 2
    }
    return a
}

function cmovmathadd2else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a += 2
    }
    return a
}

function cmovmathadd4(mutable a: uint, b: boolean) -> uint {
    if b {
        a += 4
    }
    return a
}

function cmovmathadd4else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a += 4
    }
    return a
}

function cmovmathadd8(mutable a: uint, b: boolean) -> uint {
    if b {
        a += 8
    }
    return a
}

function cmovmathadd8else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a += 8
    }
    return a
}

function cmovmathadd9223372036854775808(mutable a: uint, b: boolean) -> uint {
    if b {
        a += 1 << 63
    }
    return a
}

function cmovmathadd9223372036854775808else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a += 1 << 63
    }
    return a
}

function cmovmathsub(mutable a: uint, b: boolean) -> uint {
    if b {
        a -= 1
    }
    return a
}

function cmovmathsubelse(mutable a: uint, b: boolean) -> uint {
    if not b {
        a -= 1
    }
    return a
}

function cmovmathsub2(mutable a: uint, b: boolean) -> uint {
    if b {
        a -= 2
    }
    return a
}

function cmovmathsub2else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a -= 2
    }
    return a
}

// Theses two are special because in fixed width two's complement -(1<<(size-1)) == 1<<(size-1).
// It doesn't matter if they are implemented with SUB or ADD.
function cmovmathsub9223372036854775808(mutable a: uint, b: boolean) -> uint {
    if b {
        a -= 1 << 63
    }
    return a
}

function cmovmathsub9223372036854775808else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a -= 1 << 63
    }
    return a
}

function cmovmathdouble(mutable a: uint, b: boolean) -> uint {
    if b {
        a *= 2
    }
    return a
}

function cmovmathdoubleelse(mutable a: uint, b: boolean) -> uint {
    if not b {
        a *= 2
    }
    return a
}

function cmovmathhalvei(mutable a: integer, b: boolean) -> integer {
    if b {
        a /= 2
    }
    return a
}

function cmovmathhalveielse(mutable a: integer, b: boolean) -> integer {
    if not b {
        a /= 2
    }
    return a
}

function cmovmathhalveu(mutable a: uint, b: boolean) -> uint {
    if b {
        a /= 2
    }
    return a
}

function cmovmathhalveuelse(mutable a: uint, b: boolean) -> uint {
    if not b {
        a /= 2
    }
    return a
}

function cmovmathor(mutable a: uint, b: boolean) -> uint {
    if b {
        a |= 1
    }
    return a
}

function cmovmathorelse(mutable a: uint, b: boolean) -> uint {
    if not b {
        a |= 1
    }
    return a
}

function cmovmathor2(mutable a: uint, b: boolean) -> uint {
    if b {
        a |= 2
    }
    return a
}

function cmovmathor2else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a |= 2
    }
    return a
}

function cmovmathor9223372036854775808(mutable a: uint, b: boolean) -> uint {
    if b {
        a |= 1 << 63
    }
    return a
}

function cmovmathor9223372036854775808else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a |= 1 << 63
    }
    return a
}

function cmovmathxor(mutable a: uint, b: boolean) -> uint {
    if b {
        a ^= 1
    }
    return a
}

function cmovmathxorelse(mutable a: uint, b: boolean) -> uint {
    if not b {
        a ^= 1
    }
    return a
}

function cmovmathxor2(mutable a: uint, b: boolean) -> uint {
    if b {
        a ^= 2
    }
    return a
}

function cmovmathxor2else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a ^= 2
    }
    return a
}

function cmovmathxor9223372036854775808(mutable a: uint, b: boolean) -> uint {
    if b {
        a ^= 1 << 63
    }
    return a
}

function cmovmathxor9223372036854775808else(mutable a: uint, b: boolean) -> uint {
    if not b {
        a ^= 1 << 63
    }
    return a
}

function branchless_bool_to_uint8(b: boolean) -> uint8 {
    let mutable r: uint8 = 0
    if b {
        r = 1
    }
    return r
}

function cmov_from_mul_from_flags64(x: uint64, b: boolean) -> uint64 {
    let r = branchless_bool_to_uint8(b) as uint64
    return x * r
}

function cmov_from_mul_from_flags64sext(x: int64, b: boolean) -> int64 {
    let r = branchless_bool_to_uint8(b) as int8 as int64
    return x * r
}

function constant_time_select(v: integer, x: integer, y: integer) -> integer {
    return subtle::constant_time_select(v, x, y)
}

function issue76056field_reduce_once_sub32(a: uint32) -> uint32 {
    const Q = 8380417
    let (x, b) = bits::sub32(a, Q, 0)
    return x + b * Q
}

function issue76056field_reduce_once2_sub32(a: uint32) -> uint32 {
    const Q = 8380417
    let (x, b) = bits::sub32(a, Q, 0)
    return subtle::constant_time_select(b as integer, a as integer, x as integer) as uint32
}

function issue76056field_reduce_once_sub64(a: uint32) -> uint32 {
    const Q = 8380417
    let (x, b) = bits::sub64(a as uint64, Q, 0)
    return (x as uint32) + (b as uint32) * Q
}

function issue76056field_reduce_once2_sub64(a: uint32) -> uint32 {
    const Q = 8380417
    let (x, b) = bits::sub64(a as uint64, Q, 0)
    return subtle::constant_time_select(b as integer, a as integer, x as integer) as uint32
}

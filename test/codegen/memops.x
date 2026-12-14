// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/memops.x
module codegen

let mutable x: [boolean; 2]

let mutable x8: [uint8; 2]

let mutable x16: [uint16; 2]

let mutable x32: [uint32; 2]

let mutable x64: [uint64; 2]

function comp_mem1() -> integer {
    if x[1] {
        return 1
    }
    if x8[1] == 7 {
        return 1
    }
    if x16[1] == 7 {
        return 1
    }
    if x32[1] == 7 {
        return 1
    }
    if x64[1] == 7 {
        return 1
    }
    return 0
}

export struct T {
    x: boolean,
    x8: uint8,
    x16: uint16,
    x32: uint32,
    x64: uint64,
    a: [integer; 2],
}

function comp_mem2(t: T) -> integer {
    if t.x {
        return 1
    }
    if t.x8 == 7 {
        return 1
    }
    if t.x16 == 7 {
        return 1
    }
    if t.x32 == 7 {
        return 1
    }
    if t.x64 == 7 {
        return 1
    }
    return 0
}

function comp_mem3(x: &integer, y: &integer) -> (integer, boolean) {
    let r = *x
    return (r, r < *y)
}

function idx_int8(mutable x: [int8], mutable y: [int8], i: integer) {
    let mutable t: int8 = 0
    t = x[i + 1]
    y[i + 1] = t
    x[i + 1] = 77
}

function idx_int16(mutable x: [int16], mutable y: [int16], i: integer) {
    let mutable t: int16 = 0
    t = x[i + 1]
    y[i + 1] = t
    t = x[16 * i + 1]
    y[16 * i + 1] = t
    x[i + 1] = 77
    x[16 * i + 1] = 77
}

function idx_int32(mutable x: [int32], mutable y: [int32], i: integer) {
    let mutable t: int32 = 0
    t = x[i + 1]
    y[i + 1] = t
    t = x[2 * i + 1]
    y[2 * i + 1] = t
    t = x[16 * i + 1]
    y[16 * i + 1] = t
    x[i + 1] = 77
    x[16 * i + 1] = 77
}

function idx_int64(mutable x: [int64], mutable y: [int64], i: integer) {
    let mutable t: int64 = 0
    t = x[i + 1]
    y[i + 1] = t
    t = x[16 * i + 1]
    y[16 * i + 1] = t
    x[i + 1] = 77
    x[16 * i + 1] = 77
}

function idx_float32(x: [float32], mutable y: [float32], i: integer) {
    let mutable t: float32 = 0.0
    t = x[i + 1]
    y[i + 1] = t
    t = x[16 * i + 1]
    y[16 * i + 1] = t
}

function idx_float64(x: [float], mutable y: [float], i: integer) {
    let mutable t: float = 0.0
    t = x[i + 1]
    y[i + 1] = t
    t = x[16 * i + 1]
    y[16 * i + 1] = t
}

function idx_load_plus_op32(x: [int32], i: integer) -> int32 {
    let mutable s = x[0]
    s += x[i + 1]
    s -= x[i + 2]
    s *= x[i + 3]
    s &= x[i + 4]
    s |= x[i + 5]
    s ^= x[i + 6]
    return s
}

function idx_load_plus_op64(x: [int64], i: integer) -> int64 {
    let mutable s = x[0]
    s += x[i + 1]
    s -= x[i + 2]
    s &= x[i + 3]
    s |= x[i + 4]
    s ^= x[i + 5]
    return s
}

function idx_store_plus_op32(mutable x: [int32], i: integer, v: int32) {
    x[i + 1] += v
    x[i + 2] -= v
    x[i + 3] &= v
    x[i + 4] |= v
    x[i + 5] ^= v
    x[i + 6] += 77
    x[i + 7] &= 77
    x[i + 8] |= 77
    x[i + 9] ^= 77
}

function idx_store_plus_op64(mutable x: [int64], i: integer, v: int64) {
    x[i + 1] += v
    x[i + 2] -= v
    x[i + 3] &= v
    x[i + 4] |= v
    x[i + 5] ^= v
    x[i + 6] += 77
    x[i + 7] &= 77
    x[i + 8] |= 77
    x[i + 9] ^= 77
}

function idx_compare(i: integer) -> integer {
    if x8[i + 1] < x8[0] {
        return 0
    }
    if x16[i + 1] < x16[0] {
        return 0
    }
    if x16[16 * i + 1] < x16[0] {
        return 0
    }
    if x32[i + 1] < x32[0] {
        return 0
    }
    if x32[16 * i + 1] < x32[0] {
        return 0
    }
    if x64[i + 1] < x64[0] {
        return 0
    }
    if x64[16 * i + 1] < x64[0] {
        return 0
    }
    if x8[i + 2] < 77 {
        return 0
    }
    if x16[i + 2] < 77 {
        return 0
    }
    if x16[16 * i + 2] < 77 {
        return 0
    }
    if x32[i + 2] < 77 {
        return 0
    }
    if x32[16 * i + 2] < 77 {
        return 0
    }
    if x64[i + 2] < 77 {
        return 0
    }
    if x64[16 * i + 2] < 77 {
        return 0
    }
    return 1
}

function idx_float_ops(a: [float], b: [float32], i: integer) -> (float, float32) {
    let mutable c = 7 as float
    c += a[i + 1]
    c -= a[i + 2]
    c *= a[i + 3]
    c /= a[i + 4]
    let mutable d = 8 as float32
    d += b[i + 1]
    d -= b[i + 2]
    d *= b[i + 3]
    d /= b[i + 4]
    return (c, d)
}

function store_test(mutable a: [boolean], v: integer, i: integer) {
    a[4] = v & 1 != 0
    a[3 + i] = v & 2 != 0
}

function bit_ops(mutable p: &[uint64; 12]) {
    p[0] |= 8
    p[1] |= 1 << 30
    p[2] |= 1 << 31
    p[3] |= 1 << 63
    p[4] &= ~(8 as uint64)
    p[5] &= ~((1 << 30) as uint64)
    p[6] &= ~((1 << 31) as uint64)
    p[7] &= ~((1 << 63) as uint64)
    p[8] ^= 8
    p[9] ^= 1 << 30
    p[10] ^= 1 << 31
    p[11] ^= 1 << 63
}

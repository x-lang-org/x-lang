// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/bits.x
module codegen

import math.bits

function bits_check_const_left_shift_u64(a: uint64) -> integer {
    if a & (1 << 63) != 0 {
        return 1
    }
    if a & (1 << 60) != 0 {
        return 1
    }
    if a & (1 << 0) != 0 {
        return 1
    }
    return 0
}

function bits_check_const_right_shift_u64(a: [uint64; 8]) -> integer {
    if (a[0] >> 63) & 1 != 0 {
        return 1
    }
    if a[1] >> 63 != 0 {
        return 1
    }
    if a[2] >> 63 == 0 {
        return 1
    }
    if (a[3] >> 60) & 1 == 0 {
        return 1
    }
    if (a[4] >> 1) & 1 == 0 {
        return 1
    }
    if (a[5] >> 0) & 1 == 0 {
        return 1
    }
    if (a[6] >> 5) & 4 == 0 {
        return 1
    }
    return 0
}

function bits_check_var_u64(a: uint64, b: uint64) -> integer {
    if a & (1 << (b & 63)) != 0 {
        return 1
    }
    if (b >> (a & 63)) & 1 != 0 {
        return 1
    }
    return 0
}

function bits_check_mask_u64(a: uint64) -> integer {
    if a & 0x8000000000000000 != 0 {
        return 1
    }
    if a & 0x800000000000000 != 0 {
        return 1
    }
    if a & 0x1 != 0 {
        return 1
    }
    return 0
}

function bits_set_u64(a: uint64, b: uint64) -> uint64 {
    let mutable n: uint64 = 0
    n += b | (1 << (a & 63))
    n += a | (1 << 63)
    n += a | (1 << 60)
    n += a | (1 << 0)
    return n
}

function bits_clear_u64(a: uint64, b: uint64) -> uint64 {
    let mutable n: uint64 = 0
    n += b & ~(1 << (a & 63))
    n += a & ~((1 << 63) as uint64)
    n += a & ~((1 << 60) as uint64)
    n += a & ~((1 << 0) as uint64)
    return n
}

function bits_clear_lowest(x: int64, y: int32) -> (int64, int32) {
    let a = (x >> 1) << 1
    let b = (y >> 1) << 1
    return (a, b)
}

function bits_flip_u64(a: uint64, b: uint64) -> uint64 {
    let mutable n: uint64 = 0
    n += b ^ (1 << (a & 63))
    n += a ^ (1 << 63)
    n += a ^ (1 << 60)
    n += a ^ (1 << 0)
    return n
}

function bits_check_const_shift_left_u32(a: uint32) -> integer {
    if a & (1 << 31) != 0 {
        return 1
    }
    if a & (1 << 28) != 0 {
        return 1
    }
    if a & (1 << 0) != 0 {
        return 1
    }
    return 0
}

function bits_check_const_right_shift_u32(a: [uint32; 8]) -> integer {
    if (a[0] >> 31) & 1 != 0 {
        return 1
    }
    if a[1] >> 31 != 0 {
        return 1
    }
    if a[2] >> 31 == 0 {
        return 1
    }
    if (a[3] >> 28) & 1 == 0 {
        return 1
    }
    if (a[4] >> 1) & 1 == 0 {
        return 1
    }
    if (a[5] >> 0) & 1 == 0 {
        return 1
    }
    if (a[6] >> 5) & 4 == 0 {
        return 1
    }
    return 0
}

function bits_check_var_u32(a: uint32, b: uint32) -> integer {
    if a & (1 << (b & 31)) != 0 {
        return 1
    }
    if (b >> (a & 31)) & 1 != 0 {
        return 1
    }
    return 0
}

function bits_check_mask_u32(a: uint32) -> integer {
    if a & 0x80000000 != 0 {
        return 1
    }
    if a & 0x8000000 != 0 {
        return 1
    }
    if a & 0x1 != 0 {
        return 1
    }
    return 0
}

function bits_set_u32(a: uint32, b: uint32) -> uint32 {
    let mutable n: uint32 = 0
    n += b | (1 << (a & 31))
    n += a | (1 << 31)
    n += a | (1 << 28)
    n += a | (1 << 0)
    return n
}

function bits_clear_u32(a: uint32, b: uint32) -> uint32 {
    let mutable n: uint32 = 0
    n += b & ~(1 << (a & 31))
    n += a & ~((1 << 31) as uint32)
    n += a & ~((1 << 28) as uint32)
    n += a & ~((1 << 0) as uint32)
    return n
}

function bits_flip_u32(a: uint32, b: uint32) -> uint32 {
    let mutable n: uint32 = 0
    n += b ^ (1 << (a & 31))
    n += a ^ (1 << 31)
    n += a ^ (1 << 28)
    n += a ^ (1 << 0)
    return n
}

function bits_op_on_mem(mutable a: [uint32], b: uint32, c: uint32, d: uint32) {
    a[0] &= 200
    a[1] |= 220
    a[2] ^= 240
}

function bits_check_most_negative(b: uint8) -> boolean {
    return b & 0x80 == 0x80
}

function bits_issue19857a(a: uint64) -> uint64 {
    return a & ((1 << 63) - 1)
}

function bits_issue19857b(a: uint64) -> uint64 {
    return a & (1 << 63)
}

function bits_issue19857c(mutable a: uint32, mutable b: uint32) -> (uint32, uint32) {
    a &= 0xffffaaaa
    b &= 0xffc003ff
    return (a, b)
}

function bits_and_not(x: uint32, y: uint32) -> uint32 {
    return x & ~y
}

function bits_xor_not(x: uint32, y: uint32, z: uint32, mutable a: [uint32], n: uint64, m: uint64) -> uint64 {
    a[0] = x ^ (y ^ 0xffffffff)
    a[1] = ~(y ^ z)
    a[2] = x ^ ~z
    return n ^ (m ^ 0xffffffffffffffff)
}

function bits_or_not(x: uint32, y: uint32) -> uint32 {
    return x | ~y
}

function bits_not_or(x: int64, mutable a: [int64]) {
    a[0] = ~(0x1234 | x)
    a[1] = -1 ^ x
    a[2] = ~(0x12 | 0x34)
}

function bits_set_power_of2_test(x: integer) -> boolean {
    return x & 8 == 8
}

function bits_set_test(x: integer) -> boolean {
    return x & 9 == 9
}

function bits_mask_contiguous_ones64_u(x: uint64) -> uint64 {
    return x & 0x0000ffffffff0000
}

function bits_mask_contiguous_zeroes64_u(x: uint64) -> uint64 {
    return x & 0xffff00000000ffff
}

function bits_issue44228a(a: [int64], i: integer) -> boolean {
    return a[i >> 6] & (1 << (i & 63)) != 0
}

function bits_issue44228b(a: [int32], i: integer) -> boolean {
    return a[i >> 5] & (1 << (i & 31)) != 0
}

function bits_issue48467(x: uint64, y: uint64) -> uint64 {
    let (d, borrow) = bits::sub64(x, y, 0)
    return x - (d & -borrow)
}

function bits_fold_const(x: uint64, y: uint64) -> uint64 {
    let (d, b) = bits::add64(x, 7, 0)
    return b & d
}

function bits_fold_const_out_of_range(a: uint64) -> uint64 {
    return a + 0x1234568
}

function bits_sign_extend_and_mask8to64_u(a: int8) -> (uint64, uint64) {
    let mutable s: uint64 = 0
    let mutable z: uint64 = 0
    s = (a as uint64) & 0x3F7
    z = (a as uint8 as uint64) & 0x3F7
    return (s, z)
}

function bits_zero_extend_and_mask8to_u64(a: int8, b: int16) -> (uint64, uint64) {
    let mutable x: uint64 = 0
    let mutable y: uint64 = 0
    x = (a as uint64) & 0xFF
    y = (b as uint64) & 0xFFFF
    return (x, y)
}

function bits_rotate_and_mask(mutable io64: [uint64; 8], mutable io32: [uint32; 4], mutable io16: [uint16; 4], mutable io8: [uint8; 4]) {
    io64[0] = io64[0] & 0xFFFFFFFFFFFF0000
    io64[1] = io64[1] & 0x0000FFFFFFFFFFFF
    io64[2] = (io64[2] >> 4) & 0x0000FFFFFFFFFFFF
    io64[3] = (io64[3] >> 28) & 0x00000007FFFFFFFF
    io64[4] = (bits::rotate_left32(io32[0], 1) & 0xF000000F) as uint64
    io32[0] = io32[0] & 0x0FFFF000
    io32[1] = io32[1] & 0xF0000FFF
    io32[2] = io32[2] & 0xFFFF0002
    let bigc: uint32 = 0x12345678
    io16[0] = io16[0] & (bigc as uint16)
    io8[0] = io8[0] & (bigc as uint8)
}

function bits_op_xor1(x: uint32, y: uint32) -> uint32 {
    return (x | y) & ~(x & y)
}

function bits_op_xor2(x: uint32, y: uint32) -> uint32 {
    return (x & ~y) | (~x & y)
}

// Absorption: x & (x | y) => x, x | (x & y) => x
function absorption_and64(x: uint64, y: uint64) -> uint64 {
    return x & (x | y)
}

function absorption_or64(x: uint64, y: uint64) -> uint64 {
    return x | (x & y)
}

function absorption_and32(x: uint32, y: uint32) -> uint32 {
    return x & (x | y)
}

function absorption_or32(x: uint32, y: uint32) -> uint32 {
    return x | (x & y)
}

// Absorption with commuted arguments
function absorption_and_commuted64(x: uint64, y: uint64) -> uint64 {
    return (x | y) & x
}

function absorption_or_commuted64(x: uint64, y: uint64) -> uint64 {
    return (x & y) | x
}

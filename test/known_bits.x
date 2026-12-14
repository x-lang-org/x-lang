// errorcheck -0 -d=ssa/known_bits/debug=1
//x:build amd64 || arm64 || s390x || ppc64le || riscv64
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/known_bits.x
module a

function known_bits_phi_and(cond: boolean) -> integer {
    let mutable x = 1
    if cond {
        x = 3
    }
    return x & 1
}

function known_bits_phi_and_garbage(cond: boolean, mutable x: integer) -> integer {
    x &= ~1
    if cond {
        x = 2
    }
    return x & 1
}

function unknown_bits_phi_and(cond: boolean) -> integer {
    let mutable x = 1
    if cond {
        x = 2
    }
    return x & 1
}

function known_bits_or_garbage(mutable x: integer, unknown: integer) -> integer {
    x |= 7
    x |= unknown & ~3
    return x & 3
}

function unknown_bits_or_garbage(mutable x: integer, unknown: integer) -> integer {
    x |= 1
    x |= unknown
    return x & 3
}

function known_bits_defer_pattern(a: boolean, b: boolean) -> integer {
    let mutable bits = 0
    bits |= 1 << 0
    if a {
        bits |= 1 << 1
    }
    bits |= 1 << 2
    if b {
        bits |= 1 << 3
    }
    return bits & ((1 << 2) | (1 << 0))
}

function known_bits_defer_pattern_garbage(a: boolean, b: boolean, garbage: integer) -> integer {
    let mutable bits = 0
    bits |= 1 << 0
    if a {
        bits |= 1 << 1
    }
    bits |= 1 << 2
    if b {
        bits |= 1 << 3
    }
    bits ^= garbage & ~((1 << 2) | (1 << 0))
    return bits & ((1 << 2) | (1 << 0))
}

function known_bits_xor_toggle(a: boolean, b: boolean, c: boolean) -> integer {
    let mutable bits = 0
    bits ^= 1 << 0
    if a {
        bits ^= 1 << 1
    }
    bits ^= 1 << 2
    if b {
        bits ^= 1 << 3
    }
    bits ^= 1 << 2
    if c {
        bits ^= 1 << 4
    }
    return bits & ((1 << 2) | (1 << 0))
}

function known_bits_xor_toggle_garbage(a: boolean, b: boolean, c: boolean, garbage: integer) -> integer {
    let mutable bits = 0
    bits ^= 1 << 0
    if a {
        bits ^= 1 << 1
    }
    bits ^= 1 << 2
    if b {
        bits ^= 1 << 3
    }
    bits ^= 1 << 2
    if c {
        bits ^= 1 << 4
    }
    bits ^= garbage & ~((1 << 2) | (1 << 0))
    return bits & ((1 << 2) | (1 << 0))
}

function unknown_bits_xor_toggle(a: boolean, b: boolean, c: boolean) -> integer {
    let mutable bits = 0
    bits ^= 1 << 0
    if a {
        bits ^= 1 << 1
    }
    bits ^= 1 << 2
    if b {
        bits ^= 1 << 2
    }
    bits ^= 1 << 2
    if c {
        bits ^= 1 << 4
    }
    return bits & ((1 << 2) | (1 << 0))
}

function known_bits_phi_com_and(cond: boolean) -> integer {
    let mutable x = 1
    if cond {
        x = 3
    }
    return ~x & 1
}

function known_bits_phi_com_and_garbage(cond: boolean, garbage: integer) -> integer {
    let mutable x = 1
    if cond {
        x = 3
    }
    x ^= garbage & ~1
    return ~x & 1
}

function unknown_bits_phi_com_and(cond: boolean) -> integer {
    let mutable x = 1
    if cond {
        x = 2
    }
    return ~x & 1
}

function known_bits_eq_false(mutable x: uint64, mutable y: uint64) -> boolean {
    x |= 1
    y &= ~(1 as uint64)
    return x == y
}

function known_bits_eq_true(mutable x: uint64, cond: boolean) -> boolean {
    x |= ((1 << 32) - 1) << 32
    if cond {
        x |= 42
    }
    x |= (1 << 32) - 1
    return x == (1 << 64) - 1
}

function unknown_bits_eq(mutable x: uint64, y: uint64) -> boolean {
    x |= 1
    return x == y
}

function known_bits_neq_true(mutable x: uint64, mutable y: uint64) -> boolean {
    x |= 1
    y &= ~(1 as uint64)
    return x != y
}

function known_bits_neq_false(mutable x: uint64, cond: boolean) -> boolean {
    x |= ((1 << 32) - 1) << 32
    if cond {
        x |= 42
    }
    x |= (1 << 32) - 1
    return x != (1 << 64) - 1
}

function unknown_bits_neq(mutable x: uint64, y: uint64) -> boolean {
    x |= 1
    return x != y
}

function known_bits_zero_ext_pass_through(mutable x: uint8) -> uint64 {
    x |= 6
    return (x as uint64) & 6
}

function known_bits_zero_ext_upper_half(x: uint16) -> uint32 {
    return (x as uint32) & 0xFFFF0000
}

function unknown_bits_zero_ext(mutable x: uint16) -> uint32 {
    x |= 0xAAAA
    return (x as uint32) & 0xFFFFF000
}

function cvt_bool_to_uint8(cond: boolean) -> uint8 {
    let mutable r: uint8 = 0
    if cond {
        r = 1
    }
    return r
}

function known_bits_cvt_bool_to_uint8_false(mutable x: uint64, mutable y: uint64) -> uint8 {
    x |= 1
    y &= ~(1 as uint64)
    let bool_val = x == y
    return cvt_bool_to_uint8(bool_val) & 1
}

function known_bits_cvt_bool_to_uint8_true(mutable x: int64, cond: boolean) -> uint8 {
    x |= 6
    if cond {
        x |= 1
        x |= 4
    }
    let mutable r = cvt_bool_to_uint8(x & 6 == 6)
    if cond {
        r |= 4
    }
    return r & 3
}

function unknown_bits_cvt_bool_to_uint8(cond: boolean) -> uint8 {
    return cvt_bool_to_uint8(cond) & 1
}

function known_bits_sign_ext_pass_through(mutable x: int8) -> int64 {
    x |= 6
    return (x as int64) & 6
}

function known_bits_sign_ext_upper_half(mutable x: int16) -> int32 {
    x |= -1 << 15
    return (x as int32) & (-1 << 16)
}

function unknown_bits_sign_ext(mutable x: int16) -> int32 {
    x |= -0b010101010101010
    return ((x as int32) & -1) << 12
}

function known_bits_lsh(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 2
    return (x << y) & 0b11000
}

function known_bits_lsh_zero(mutable x: uint64, mutable y: uint64) -> uint64 {
    x &= ~(2 as uint64)
    y &= ~(2 as uint64)
    y |= 128
    return (x << y) & 8
}

function unknown_bits_lsh_left_side_msb(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 2
    return (x << y) & 0b111000
}

function unknown_bits_lsh_left_side_lsb(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 2
    return (x << y) & 0b011100
}

function unknown_bits_lsh_right_side(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 6
    return (x << y) & 0b11000
}

function known_bits_rsh_u(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 2
    return (x >> y) & 0b110
}

function known_bits_rsh_u_zero(mutable x: uint64, mutable y: uint64) -> uint64 {
    x &= ~(4 as uint64)
    y &= ~(2 as uint64)
    y |= 128
    return (x >> y) & 1
}

function unknown_bits_rsh_u_left_side_msb(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 2
    return (x >> y) & 0b1110
}

function unknown_bits_rsh_u_left_side_lsb(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 2
    return (x >> y) & 0b111
}

function unknown_bits_rsh_u_right_side(mutable x: uint32, mutable y: uint32) -> uint32 {
    x |= 0b11110
    x &= ~(0b100000 as uint32)
    y &= 6
    return (x >> y) & 0b110
}

function known_bits_rsh(mutable x: int32, mutable y: int32) -> int32 {
    x |= 0b11110
    x &= ~0b100000
    y &= 2
    return (x >> y) & 0b110
}

function known_bits_rsh_sign_copy(mutable x: int64, mutable y: int64) -> int64 {
    x |= -1 << 63
    y |= 128
    return (x >> y) & 1
}

function unknown_bits_rsh_left_side_msb(mutable x: int32, mutable y: int32) -> int32 {
    x |= 0b11110
    x &= ~0b100000
    y &= 2
    return (x >> y) & 0b1110
}

function unknown_bits_rsh_left_side_lsb(mutable x: int32, mutable y: int32) -> int32 {
    x |= 0b11110
    x &= ~0b100000
    y &= 2
    return (x >> y) & 0b111
}

function unknown_bits_rsh_right_side(mutable x: int32, mutable y: int32) -> int32 {
    x |= 0b11110
    x &= ~0b100000
    y &= 6
    return (x >> y) & 0b110
}

function known_bits_trunc(mutable x: int64, cond: boolean) -> int32 {
    x |= 2
    if cond {
        x = 3
    }
    return (x as int32) & 2
}

function unknown_bits_trunc(mutable x: int64, cond: boolean) -> int32 {
    x |= 2
    if cond {
        x = 3
    }
    return (x as int32) & 1
}

function known_bits_sext_after_trunc(mutable x: int64, cond1: boolean, cond2: boolean) -> int64 {
    x |= -1 << 31
    if cond1 {
        x = -3
    }
    let mutable truncated = x as int32
    if cond2 {
        truncated |= 4
    }
    return (truncated as int64) & (-1 << 63)
}

function unknown_bits_sext_after_trunc(mutable x: int64, cond1: boolean, cond2: boolean) -> int64 {
    x |= 2
    if cond1 {
        x = 3
    }
    let mutable truncated = x as int32
    if cond2 {
        truncated |= 4
    }
    return (truncated as int64) & (-1 << 63)
}

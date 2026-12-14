// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/shift.x
module codegen

function lsh_const64x64(v: int64) -> int64 {
    return v << (33 as uint64)
}

function rsh_const64_ux64(v: uint64) -> uint64 {
    return v >> (33 as uint64)
}

function rsh_const64_ux64_overflow32(v: uint32) -> uint64 {
    return (v as uint64) >> 32
}

function rsh_const64_ux64_overflow16(v: uint16) -> uint64 {
    return (v as uint64) >> 16
}

function rsh_const64_ux64_overflow8(v: uint8) -> uint64 {
    return (v as uint64) >> 8
}

function rsh_const64x64(v: int64) -> int64 {
    return v >> (33 as uint64)
}

function rsh_const64x64_overflow32(v: int32) -> int64 {
    return (v as int64) >> 32
}

function rsh_const64x64_overflow16(v: int16) -> int64 {
    return (v as int64) >> 16
}

function rsh_const64x64_overflow8(v: int8) -> int64 {
    return (v as int64) >> 8
}

function lsh_const32x1(v: int32) -> int32 {
    return v << 1
}

function lsh_const64x1(v: int64) -> int64 {
    return v << 1
}

function lsh_const32x64(v: int32) -> int32 {
    return v << (29 as uint64)
}

function rsh_const32_ux64(v: uint32) -> uint32 {
    return v >> (29 as uint64)
}

function rsh_const32x64(v: int32) -> int32 {
    return v >> (29 as uint64)
}

function lsh_const64x32(v: int64) -> int64 {
    return v << (33 as uint32)
}

function rsh_const64_ux32(v: uint64) -> uint64 {
    return v >> (33 as uint32)
}

function rsh_const64x32(v: int64) -> int64 {
    return v >> (33 as uint32)
}

function lsh_const32x1_add(x: int32) -> int32 {
    return (x + x) << 1
}

function lsh_const64x1_add(x: int64) -> int64 {
    return (x + x) << 1
}

function lsh_const32x2_add(x: int32) -> int32 {
    return (x + x) << 2
}

function lsh_const64x2_add(x: int64) -> int64 {
    return (x + x) << 2
}

function lsh_const32x31_add(x: int32) -> int32 {
    return (x + x) << 31
}

function lsh_const64x63_add(x: int64) -> int64 {
    return (x + x) << 63
}

function lsh_mask64x64(v: int64, s: uint64) -> int64 {
    return v << (s & 63)
}

function rsh_mask64_ux64(v: uint64, s: uint64) -> uint64 {
    return v >> (s & 63)
}

function rsh_mask64x64(v: int64, s: uint64) -> int64 {
    return v >> (s & 63)
}

function lsh_mask32x64(v: int32, s: uint64) -> int32 {
    return v << (s & 63)
}

function lsh5_mask32x64(v: int32, s: uint64) -> int32 {
    return v << (s & 31)
}

function rsh_mask32_ux64(v: uint32, s: uint64) -> uint32 {
    return v >> (s & 63)
}

function rsh5_mask32_ux64(v: uint32, s: uint64) -> uint32 {
    return v >> (s & 31)
}

function rsh_mask32x64(v: int32, s: uint64) -> int32 {
    return v >> (s & 63)
}

function rsh5_mask32x64(v: int32, s: uint64) -> int32 {
    return v >> (s & 31)
}

function lsh_mask64x32(v: int64, s: uint32) -> int64 {
    return v << (s & 63)
}

function rsh_mask64_ux32(v: uint64, s: uint32) -> uint64 {
    return v >> (s & 63)
}

function rsh_mask64x32(v: int64, s: uint32) -> int64 {
    return v >> (s & 63)
}

function lsh_mask64x32_ext(v: int64, s: int32) -> int64 {
    return v << ((s & 63) as uint)
}

function rsh_mask64_ux32_ext(v: uint64, s: int32) -> uint64 {
    return v >> ((s & 63) as uint)
}

function rsh_mask64x32_ext(v: int64, s: int32) -> int64 {
    return v >> ((s & 63) as uint)
}

// We do want to generate a test + panicshift for these cases.
function lsh_signed(v8: int8, v16: int16, v32: int32, v64: int64, x: integer) {
    _ = x << v8
    _ = x << v16
    _ = x << v32
    _ = x << v64
}

// We want to avoid generating a test + panicshift for these cases.
function lsh_signed_masked(v8: int8, v16: int16, v32: int32, v64: int64, x: integer) {
    _ = x << (v8 & 7)
    _ = x << (v16 & 15)
    _ = x << (v32 & 31)
    _ = x << (v64 & 63)
}

function lsh_guarded64(v: int64, s: uint) -> int64 {
    if s < 64 {
        return v << s
    }
    panic("shift too large")
}

function rsh_guarded64_u(v: uint64, s: uint) -> uint64 {
    if s < 64 {
        return v >> s
    }
    panic("shift too large")
}

function rsh_guarded64(v: int64, s: uint) -> int64 {
    if s < 64 {
        return v >> s
    }
    panic("shift too large")
}

function proved_unsigned_shift_left(val64: uint64, val32: uint32, val16: uint16, val8: uint8, shift: integer) -> (uint64, uint32, uint16, uint8) {
    let mutable r1: uint64 = 0
    let mutable r2: uint32 = 0
    let mutable r3: uint16 = 0
    let mutable r4: uint8 = 0
    if shift >= 0 and shift < 64 {
        r1 = val64 << shift
    }
    if shift >= 0 and shift < 32 {
        r2 = val32 << shift
    }
    if shift >= 0 and shift < 16 {
        r3 = val16 << shift
    }
    if shift >= 0 and shift < 8 {
        r4 = val8 << shift
    }
    return (r1, r2, r3, r4)
}

function proved_signed_shift_left(val64: int64, val32: int32, val16: int16, val8: int8, shift: integer) -> (int64, int32, int16, int8) {
    let mutable r1: int64 = 0
    let mutable r2: int32 = 0
    let mutable r3: int16 = 0
    let mutable r4: int8 = 0
    if shift >= 0 and shift < 64 {
        r1 = val64 << shift
    }
    if shift >= 0 and shift < 32 {
        r2 = val32 << shift
    }
    if shift >= 0 and shift < 16 {
        r3 = val16 << shift
    }
    if shift >= 0 and shift < 8 {
        r4 = val8 << shift
    }
    return (r1, r2, r3, r4)
}

function proved_unsigned_shift_right(val64: uint64, val32: uint32, val16: uint16, val8: uint8, shift: integer) -> (uint64, uint32, uint16, uint8) {
    let mutable r1: uint64 = 0
    let mutable r2: uint32 = 0
    let mutable r3: uint16 = 0
    let mutable r4: uint8 = 0
    if shift >= 0 and shift < 64 {
        r1 = val64 >> shift
    }
    if shift >= 0 and shift < 32 {
        r2 = val32 >> shift
    }
    if shift >= 0 and shift < 16 {
        r3 = val16 >> shift
    }
    if shift >= 0 and shift < 8 {
        r4 = val8 >> shift
    }
    return (r1, r2, r3, r4)
}

function proved_signed_shift_right(val64: int64, val32: int32, val16: int16, val8: int8, shift: integer) -> (int64, int32, int16, int8) {
    let mutable r1: int64 = 0
    let mutable r2: int32 = 0
    let mutable r3: int16 = 0
    let mutable r4: int8 = 0
    if shift >= 0 and shift < 64 {
        r1 = val64 >> shift
    }
    if shift >= 0 and shift < 32 {
        r2 = val32 >> shift
    }
    if shift >= 0 and shift < 16 {
        r3 = val16 >> shift
    }
    if shift >= 0 and shift < 8 {
        r4 = val8 >> shift
    }
    return (r1, r2, r3, r4)
}

function check_unneeded_trunc(tab: &[uint32; 100000], d: uint64, v: uint32, h: uint16, b: byte) -> (uint32, uint64) {
    let mutable f = tab[(v as byte) ^ b]
    f += tab[(v as byte) & b]
    f += tab[(v as byte) | b]
    f += tab[(v as uint16) & h]
    f += tab[(v as uint16) ^ h]
    f += tab[(v as uint16) | h]
    f += tab[v & 0xff]
    f += 2 * (d as uint16 as uint32)
    let g = 2 * (d as uint32 as uint64)
    return (f, g)
}

function check_combined_shifts(v8: uint8, v16: uint16, v32: uint32, x32: int32, v64: uint64) -> (uint8, uint16, uint32, uint64, int64) {
    let mutable f = (v8 & 0xF) << 2
    f += (v16 as byte) << 3
    let g = (v16 & 0xFF) << 3
    let h = (v32 & 0xFFFFF) << 2
    let mutable i = (v64 & 0xFFFFFFFF) << 5
    i += (v64 & 0xFFFFFFF) << 38
    i += (v64 & 0xFFFF00) << 10
    let j = ((x32 + 32) as int64) * 8
    return (f, g, h, i, j)
}

function check_widen_after_shift(v: int64, u: uint64) -> (int64, uint64) {
    let mutable f = (v >> 32) as int32
    f += (v >> 31) as int32
    let mutable g = (v >> 48) as int16
    g += (v >> 30) as int16
    g += (f >> 16) as int16
    let mutable h = (v >> 56) as int8
    h += (v >> 28) as int8
    h += (f >> 24) as int8
    h += (f >> 16) as int8
    return (h as int64, g as uint64)
}

function check_shift_and_mask32(mutable v: [uint32]) {
    let mutable i = 0
    v[i] = (v[i] & 0xFF00000) >> 8
    i += 1
    v[i] = (v[i] & 0xFF00) >> 6
    i += 1
    v[i] = (v[i] & 0xFF) >> 8
    i += 1
    v[i] = (v[i] & 0xF000000) >> 28
    i += 1
    v[i] = (v[i] >> 6) & 0xFF
    i += 1
    v[i] = (v[i] >> 6) & 0xFF000
    i += 1
    v[i] = (v[i] >> 20) & 0xFF000
    i += 1
    v[i] = (v[i] >> 24) & 0xFF00
    i += 1
}

function check_merged_shifts32(mutable a: [uint32; 256], mutable b: [uint64; 256], u: uint32, v: uint32) {
    a[0] = a[(v >> 24) as uint8]
    b[0] = b[(v >> 24) as uint8]
    b[1] = b[(v >> 20) & 0xFF]
    b[2] = b[v >> 25]
}

function check_merged_shifts64(mutable a: [uint32; 256], mutable b: [uint64; 256], mutable c: [byte; 256], v: uint64) {
    a[0] = a[(v >> 24) as uint8]
    a[1] = a[(v >> 25) as uint8]
    a[2] = a[(v >> 25) & 0x7F]
    a[3] = a[(v >> 31) & 0x01]
    b[0] = b[(v >> 23) as uint8]
    b[1] = b[(v >> 20) & 0xFF]
    b[2] = b[((((v as uint32) >> 21) as uint64) & 0x3f) << 4]
    b[3] = (b[3] << 24) & 0xFFFFFF000000
    b[4] = (b[4] << 24) & 0xFF000000
    b[5] = (b[5] << 24) & 0xFF00000F
    b[6] = (b[6] << 0) & 0xFF00000F
    b[7] = (b[7] >> 28) & 0xF
    c[0] = c[((v >> 5) & 0x3F) << 16]
    c[1] = c[((v >> 7) & 0x3F) << 7]
}

function check_shift_mask(a: uint32, b: uint64, mutable z: [uint32], mutable y: [uint64]) {
    _ = y[128]
    _ = z[128]
    z[0] = (a >> 5) as uint8 as uint32
    z[1] = ((a >> 4) & 0x7e) as uint8 as uint32
    z[2] = ((a >> 7) as uint8 as uint32) & 0x1c
    y[0] = ((a >> 6) & 0x1c) as uint64
    y[1] = (((b as uint32) << 6) as uint64) + 1
    y[2] = (((a as uint16) >> 9) & 0x1F) as uint64
    y[3] = ((((a as uint16) & 0xFF0) >> 9) & 0x1F) as uint64
}

function check_shift_to_mask(mutable u: [uint64], mutable s: [int64]) {
    u[0] = (u[0] >> 5) << 5
    s[0] = (s[0] >> 5) << 5
    u[1] = (u[1] << 5) >> 5
}

function check_left_shift_with_addition(mutable a: int64, b: int64) -> int64 {
    a = a + (b << 1)
    a = a + (b << 2)
    a = a + (b << 3)
    return a
}

function rsh64_uto32_u(v: uint64) -> uint32 {
    let mutable x = v as uint32
    if x > 8 {
        x >>= 2
    }
    return x
}

function rsh64_uto16_u(v: uint64) -> uint16 {
    let mutable x = v as uint16
    if x > 8 {
        x >>= 2
    }
    return x
}

function rsh64_uto8_u(v: uint64) -> uint8 {
    let mutable x = v as uint8
    if x > 8 {
        x >>= 2
    }
    return x
}

function rsh64to32(v: int64) -> int32 {
    let mutable x = v as int32
    if x > 8 {
        x >>= 2
    }
    return x
}

function rsh64to16(v: int64) -> int16 {
    let mutable x = v as int16
    if x > 8 {
        x >>= 2
    }
    return x
}

function rsh64to8(v: int64) -> int8 {
    let mutable x = v as int8
    if x > 8 {
        x >>= 2
    }
    return x
}

// We don't need to worry about shifting
// more than the type size.
// (There is still a negative shift test, but
// no shift-too-big test.)
function signed_mod_shift(i: integer) -> int64 {
    return 1 << (i % 64)
}

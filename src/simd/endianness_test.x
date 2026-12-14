// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/endianness_test.go
module simd_test

import simd
import testing
import unsafe as _

function assert_eq<T: Number>(mutable t: &testing::T, x: T, y: T, what: string) {
    t.helper()
    if x != y {
        t.errorf("%v != %v, %s", x, y, what)
    }
}

function make_slice<T: Number>(l: integer) -> [T] {
    let mutable x = ([T])::with_length(l)
    let mutable i: T = T::zero()
    while i as integer < x.length() {
        x[i as integer] = i + 1
        i += 1
    }
    return x
}

//go:linkname test_len simd.TestLen
export function test_len(t: &testing::T) {
    let u64s = simd::Uint64s {}
    let u32s = simd::Uint32s {}
    let u16s = simd::Uint16s {}
    let u8s = simd::Uint8s {}
    assert_eq(t, 2 * u64s.len(), u32s.len(), "2*U64s.Len()==U32s.Len()")
    assert_eq(t, 2 * u32s.len(), u16s.len(), "2*U32.Len()==U16s.Len()")
    assert_eq(t, 2 * u16s.len(), u8s.len(), "2*U16s.Len()==U8s.Len()")
}

//go:linkname get_elem64 simd.getElem64
function get_elem64(x: simd::Uint64s, i: integer) -> uint64 {
    let s = ([uint64])::with_length(x.len())
    x.store(s)
    return s[i]
}

//go:linkname get_elem32 simd.getElem32
function get_elem32(x: simd::Uint32s, i: integer) -> uint32 {
    let s = ([uint32])::with_length(x.len())
    x.store(s)
    return s[i]
}

//go:linkname get_elem16 simd.getElem16
function get_elem16(x: simd::Uint16s, i: integer) -> uint16 {
    let s = ([uint16])::with_length(x.len())
    x.store(s)
    return s[i]
}

//go:linkname get_elem8 simd.getElem8
function get_elem8(x: simd::Uint8s, i: integer) -> uint8 {
    let s = ([uint8])::with_length(x.len())
    x.store(s)
    return s[i]
}

//go:linkname test_endian simd.TestEndian
export function test_endian(t: &testing::T) {
    let mutable u64s_1 = simd::Uint64s {}
    let mutable u32s_1 = simd::Uint32s {}
    let mutable u16s_1 = simd::Uint16s {}
    let mutable u8s_1 = simd::Uint8s {}
    let u64s = make_slice<uint64>(u64s_1.len())
    let u32s = make_slice<uint32>(u32s_1.len())
    let u16s = make_slice<uint16>(u16s_1.len())
    let u8s = make_slice<uint8>(u8s_1.len())
    u64s_1 = simd::load_uint64s(u64s)
    u32s_1 = simd::load_uint32s(u32s)
    u16s_1 = simd::load_uint16s(u16s)
    u8s_1 = simd::load_uint8s(u8s)
    assert_eq(t, get_elem64(u64s_1, 1), 2, "U64s[1] == 2")
    assert_eq(t, get_elem32(u32s_1, 1), 2, "U32s[1] == 2")
    assert_eq(t, get_elem16(u16s_1, 1), 2, "U16s[1] == 2")
    assert_eq(t, get_elem8(u8s_1, 1), 2, "U8s[1] == 2")
}

//go:linkname test_reshape simd.TestReshape
export function test_reshape(mutable t: &testing::T) {
    let mutable u64s_1 = simd::Uint64s {}
    let mutable u32s_1 = simd::Uint32s {}
    let mutable u16s_1 = simd::Uint16s {}
    let mutable u8s_1 = simd::Uint8s {}
    let u64s = make_slice<uint64>(u64s_1.len())
    let u32s = make_slice<uint32>(u32s_1.len())
    let u16s = make_slice<uint16>(u16s_1.len())
    let u8s = make_slice<uint8>(u8s_1.len())
    u64s_1 = simd::load_uint64s(u64s)
    u32s_1 = simd::load_uint32s(u32s)
    u16s_1 = simd::load_uint16s(u16s)
    u8s_1 = simd::load_uint8s(u8s)
    assert_eq(t, get_elem8(u8s_1, 0), 1, "U8s[0] == 1")
    assert_eq(t, get_elem8(u16s_1.reshape_to_uint8s(), 0), 1, "U16s.ReshapeToUint8s()[0] == 1")
    assert_eq(t, get_elem8(u32s_1.reshape_to_uint8s(), 0), 1, "U32s.ReshapeToUint8s()[0] == 1")
    assert_eq(t, get_elem8(u64s_1.reshape_to_uint8s(), 0), 1, "U64s.ReshapeToUint8s()[0] == 1")
    assert_eq(t, get_elem16(u8s_1.reshape_to_uint16s(), 0), 0x0201, "U8s.ReshapeToUint16s()[0] == 0x0201")
    assert_eq(t, get_elem16(u16s_1, 0), 1, "U16s[0] == 1")
    assert_eq(t, get_elem16(u32s_1.reshape_to_uint16s(), 0), 1, "U32s.ReshapeToUint16s()[0] == 1")
    assert_eq(t, get_elem16(u64s_1.reshape_to_uint16s(), 0), 1, "U64s.ReshapeToUint16s()[0] == 1")
    assert_eq(t, get_elem32(u8s_1.reshape_to_uint32s(), 0), 0x04030201, "U8s.ReshapeToUint16s()[0] == 0x04030201")
    assert_eq(t, get_elem32(u16s_1.reshape_to_uint32s(), 0), 0x00020001, "U16s.ReshapeToUint32s()[0] == 0x00020001")
    assert_eq(t, get_elem32(u32s_1, 0), 1, "U32s[0] == 1")
    assert_eq(t, get_elem32(u64s_1.reshape_to_uint32s(), 0), 1, "U64s.ReshapeToUint32s()[0] == 1")
    assert_eq(t, get_elem64(u8s_1.reshape_to_uint64s(), 0), 0x0807060504030201, "U8s.ReshapeToUint64s()[0] == 0x0807060504030201")
    assert_eq(t, get_elem64(u16s_1.reshape_to_uint64s(), 0), 0x0004000300020001, "U16s.ReshapeToUint64s()[0] == 0x0004000300020001")
    assert_eq(t, get_elem64(u32s_1.reshape_to_uint64s(), 0), 0x0000000200000001, "U32s.ReshapeToUint64s()[0] == 0x0000000200000001")
    assert_eq(t, get_elem64(u64s_1, 0), 1, "U64s[0] == 1")
    t.logf("U8s=%v", u8s_1)
    t.logf("U16s=%v", u16s_1)
    t.logf("U32s=%v", u32s_1)
    t.logf("U64s=%v", u64s_1)
}

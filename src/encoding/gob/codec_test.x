// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/codec_test.go
module gob

import bytes
import errors
import flag
import math
import math.rand
import reflect
import strings
import testing
import time
import unsafe

let do_fuzz_tests = flag::bool("gob.fuzz", false, "run the fuzz tests, which are large and very slow")

// Guarantee encoding format by comparing some encodings to hand-written values
export struct EncodeT {
    x: uint64,
    b: [byte],
}

let encode_t: [EncodeT] = [
    EncodeT { x: 0x00, b: [0x00] }, EncodeT { x: 0x0F, b: [0x0F] },
    EncodeT { x: 0xFF, b: [0xFF, 0xFF] }, EncodeT { x: 0xFFFF, b: [0xFE, 0xFF, 0xFF] },
    EncodeT { x: 0xFFFFFF, b: [0xFD, 0xFF, 0xFF, 0xFF] },
    EncodeT { x: 0xFFFFFFFF, b: [0xFC, 0xFF, 0xFF, 0xFF, 0xFF] },
    EncodeT { x: 0xFFFFFFFFFF, b: [0xFB, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF] },
    EncodeT { x: 0xFFFFFFFFFFFF, b: [0xFA, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF] },
    EncodeT { x: 0xFFFFFFFFFFFFFF, b: [0xF9, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF] },
    EncodeT { x: 0xFFFFFFFFFFFFFFFF, b: [0xF8, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF] },
    EncodeT { x: 0x1111, b: [0xFE, 0x11, 0x11] },
    EncodeT { x: 0x1111111111111111, b: [0xF8, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x11] },
    EncodeT { x: 0x8888888888888888, b: [0xF8, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88, 0x88] },
    EncodeT { x: 1 << 63, b: [0xF8, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00] }
]

// test_error is meant to be used as a deferred function to turn a panic(gobError) into a
// plain test.Error call.
function test_error(mutable t: &testing::T) {
    {
        let e = recover()
        if e != nil {
            t.common.error((assert_as<GobError>(e)).err)
        }
    }
}

function new_dec_buffer(data: [byte]) -> &DecBuffer {
    return &DecBuffer { data: data }
}

// Test basic encode/decode routines for unsigned integers
export function test_uint_codec(mutable t: &testing::T) {
    defer test_error(t)
    let mutable b = &EncBuffer {}
    let mutable enc_state = new_encoder_state(b)
    for tt in encode_t {
        b.reset()
        enc_state.encode_uint(tt.x)
        if not bytes::equal(tt.b, b.bytes()) {
            t.common.errorf("encodeUint: %#x encode: expected % x got % x", tt.x, tt.b, b.bytes())
        }
    }
    {
        let mutable u = 0 as uint64
        loop {
            b.reset()
            enc_state.encode_uint(u)
            let mutable dec_state = new_decode_state(new_dec_buffer(b.bytes()))
            let v = dec_state.decode_uint()
            if u != v {
                t.common.errorf("Encode/Decode: sent %#x received %#x", u, v)
            }
            if u & (1 << 63) != 0 {
                break
            }
            u = (u + 1) * 7
        }
    }
}

function verify_int(i: int64, mutable t: &testing::T) {
    defer test_error(t)
    let mutable b = &EncBuffer {}
    let mutable enc_state = new_encoder_state(b)
    enc_state.encode_int(i)
    let mutable dec_state = new_decode_state(new_dec_buffer(b.bytes()))
    let j = dec_state.decode_int()
    if i != j {
        t.common.errorf("Encode/Decode: sent %#x received %#x", i as uint64, j as uint64)
    }
}

// Test basic encode/decode routines for signed integers
export function test_int_codec(t: &testing::T) {
    {
        let mutable u = 0 as uint64
        loop {
            let i = u as int64
            verify_int(i, t)
            verify_int(-i, t)
            verify_int(~i, t)
            if u & (1 << 63) != 0 {
                break
            }
            u = (u + 1) * 7
        }
    }
    verify_int(-1 << 63, t)
}

// The result of encoding a true boolean with field number 7
let bool_result: [byte] = [0x07, 0x01]

// The result of encoding a number 17 with field number 7
let signed_result: [byte] = [0x07, 2 * 17]

let unsigned_result: [byte] = [0x07, 17]

let float_result: [byte] = [0x07, 0xFE, 0x31, 0x40]

// The result of encoding a number 17+19i with field number 7
let complex_result: [byte] = [0x07, 0xFE, 0x31, 0x40, 0xFE, 0x33, 0x40]

// The result of encoding "hello" with field number 7
let bytes_result: [byte] = [0x07, 0x05, 'h', 'e', 'l', 'l', 'o']

function new_decode_state(buf: &DecBuffer) -> &DecoderState {
    let mutable d = &DecoderState {}
    d.b = buf
    return d
}

function new_encoder_state(mutable b: &EncBuffer) -> &EncoderState {
    b.reset()
    let mutable state = &EncoderState { enc: nil, b: b }
    state.fieldnum = -1
    return state
}

// Test instruction execution for encoding.
// Do not run the machine yet; instead do individual instructions crafted by hand.
export function test_scalar_enc_instructions(mutable t: &testing::T) {
    let mutable b = &EncBuffer {}
    {
        let data: boolean = true
        let instr = &EncInstr { op: enc_bool, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(bool_result, b.bytes()) {
            t.common.errorf("bool enc instructions: expected % x got % x", bool_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: integer = 17
        let instr = &EncInstr { op: enc_int, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(signed_result, b.bytes()) {
            t.common.errorf("int enc instructions: expected % x got % x", signed_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: uint = 17
        let instr = &EncInstr { op: enc_uint, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(unsigned_result, b.bytes()) {
            t.common.errorf("uint enc instructions: expected % x got % x", unsigned_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: int8 = 17
        let instr = &EncInstr { op: enc_int, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(signed_result, b.bytes()) {
            t.common.errorf("int8 enc instructions: expected % x got % x", signed_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: uint8 = 17
        let instr = &EncInstr { op: enc_uint, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(unsigned_result, b.bytes()) {
            t.common.errorf("uint8 enc instructions: expected % x got % x", unsigned_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: int16 = 17
        let instr = &EncInstr { op: enc_int, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(signed_result, b.bytes()) {
            t.common.errorf("int16 enc instructions: expected % x got % x", signed_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: uint16 = 17
        let instr = &EncInstr { op: enc_uint, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(unsigned_result, b.bytes()) {
            t.common.errorf("uint16 enc instructions: expected % x got % x", unsigned_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: int32 = 17
        let instr = &EncInstr { op: enc_int, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(signed_result, b.bytes()) {
            t.common.errorf("int32 enc instructions: expected % x got % x", signed_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: uint32 = 17
        let instr = &EncInstr { op: enc_uint, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(unsigned_result, b.bytes()) {
            t.common.errorf("uint32 enc instructions: expected % x got % x", unsigned_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: int64 = 17
        let instr = &EncInstr { op: enc_int, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(signed_result, b.bytes()) {
            t.common.errorf("int64 enc instructions: expected % x got % x", signed_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: uint64 = 17
        let instr = &EncInstr { op: enc_uint, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(unsigned_result, b.bytes()) {
            t.common.errorf("uint64 enc instructions: expected % x got % x", unsigned_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: float32 = 17
        let instr = &EncInstr { op: enc_float, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(float_result, b.bytes()) {
            t.common.errorf("float32 enc instructions: expected % x got % x", float_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: float = 17
        let instr = &EncInstr { op: enc_float, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(float_result, b.bytes()) {
            t.common.errorf("float64 enc instructions: expected % x got % x", float_result, b.bytes())
        }
    }
    {
        b.reset()
        let data = "hello" as [byte]
        let instr = &EncInstr { op: enc_uint8_array, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(bytes_result, b.bytes()) {
            t.common.errorf("bytes enc instructions: expected % x got % x", bytes_result, b.bytes())
        }
    }
    {
        b.reset()
        let data: string = "hello"
        let instr = &EncInstr { op: enc_string, field: 6, index: nil, indir: 0 }
        let state = new_encoder_state(b)
        instr.op(instr, state, reflect::value_of(data))
        if not bytes::equal(bytes_result, b.bytes()) {
            t.common.errorf("string enc instructions: expected % x got % x", bytes_result, b.bytes())
        }
    }
}

function exec_dec(instr: &DecInstr, mutable state: &DecoderState, mutable t: &testing::T, value: reflect::Value) {
    defer test_error(t)
    let v = state.decode_uint() as integer
    if v + state.fieldnum != 6 {
        t.common.fatalf("decoding field number %d, got %d", 6, v + state.fieldnum)
    }
    instr.op(instr, state, value.elem())
    state.fieldnum = 6
}

function new_decode_state_from_data(data: [byte]) -> &DecoderState {
    let b = new_dec_buffer(data)
    let mutable state = new_decode_state(b)
    state.fieldnum = -1
    return state
}

// Test instruction execution for decoding.
// Do not run the machine yet; instead do individual instructions crafted by hand.
export function test_scalar_dec_instructions(mutable t: &testing::T) {
    let ovfl = errors::new("overflow")
    {
        let mutable data: boolean = false
        let instr = &DecInstr { op: dec_bool, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(bool_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != true {
            t.common.errorf("bool a = %v not true", data)
        }
    }
    {
        let mutable data: integer = 0
        let instr = &DecInstr { op: dec_op_table[reflect::INT], field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(signed_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("int a = %v not 17", data)
        }
    }
    {
        let mutable data: uint = 0
        let instr = &DecInstr { op: dec_op_table[reflect::UINT], field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(unsigned_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("uint a = %v not 17", data)
        }
    }
    {
        let mutable data: int8 = 0
        let instr = &DecInstr { op: dec_int8, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(signed_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("int8 a = %v not 17", data)
        }
    }
    {
        let mutable data: uint8 = 0
        let instr = &DecInstr { op: dec_uint8, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(unsigned_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("uint8 a = %v not 17", data)
        }
    }
    {
        let mutable data: int16 = 0
        let instr = &DecInstr { op: dec_int16, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(signed_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("int16 a = %v not 17", data)
        }
    }
    {
        let mutable data: uint16 = 0
        let instr = &DecInstr { op: dec_uint16, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(unsigned_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("uint16 a = %v not 17", data)
        }
    }
    {
        let mutable data: int32 = 0
        let instr = &DecInstr { op: dec_int32, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(signed_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("int32 a = %v not 17", data)
        }
    }
    {
        let mutable data: uint32 = 0
        let instr = &DecInstr { op: dec_uint32, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(unsigned_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("uint32 a = %v not 17", data)
        }
    }
    {
        let mutable data: uintptr = 0
        let instr = &DecInstr { op: dec_op_table[reflect::UINTPTR], field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(unsigned_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("uintptr a = %v not 17", data)
        }
    }
    {
        let mutable data: int64 = 0
        let instr = &DecInstr { op: dec_int64, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(signed_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("int64 a = %v not 17", data)
        }
    }
    {
        let mutable data: uint64 = 0
        let instr = &DecInstr { op: dec_uint64, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(unsigned_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("uint64 a = %v not 17", data)
        }
    }
    {
        let mutable data: float32 = 0.0
        let instr = &DecInstr { op: dec_float32, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(float_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("float32 a = %v not 17", data)
        }
    }
    {
        let mutable data: float = 0.0
        let instr = &DecInstr { op: dec_float64, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(float_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 {
            t.common.errorf("float64 a = %v not 17", data)
        }
    }
    {
        let mutable data: complex32 = 0.0
        let instr = &DecInstr { op: dec_op_table[reflect::COMPLEX64], field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(complex_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 + 19i {
            t.common.errorf("complex a = %v not 17+19i", data)
        }
    }
    {
        let mutable data: complex64 = 0.0
        let instr = &DecInstr { op: dec_op_table[reflect::COMPLEX128], field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(complex_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != 17 + 19i {
            t.common.errorf("complex a = %v not 17+19i", data)
        }
    }
    {
        let mutable data: [byte] = nil
        let instr = &DecInstr { op: dec_uint8_slice, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(bytes_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data as string != "hello" {
            t.common.errorf("bytes a = %q not \"hello\"", data as string)
        }
    }
    {
        let mutable data: string = ""
        let instr = &DecInstr { op: dec_string, field: 6, index: nil, ovfl: ovfl }
        let state = new_decode_state_from_data(bytes_result)
        exec_dec(instr, state, t, reflect::value_of(&data))
        if data != "hello" {
            t.common.errorf("bytes a = %q not \"hello\"", data)
        }
    }
}

export function test_end_to_end(mutable t: &testing::T) {
    struct T2 {
        export t: string,
    }
    struct T3 {
        export x: float,
        export z: &integer,
    }
    struct T1 {
        export a: integer,
        export b: integer,
        export c: integer,
        export m: {string: &float},
        export m2: {integer: T3},
        export mstring: {string: string},
        export mintptr: {integer: &integer},
        export mcomp: {complex64: complex64},
        export marr: {[string; 2]: [&float; 2]},
        export empty_map: {string: integer},
        export n: &[float; 3],
        export strs: &[string; 2],
        export int64s: &[int64],
        export ri: complex32,
        export s: string,
        export y: [byte],
        export t: &T2,
    }
    let mutable pi = 3.14159
    let mutable e = 2.71828
    let mutable two = 2.0
    let mutable meaning = 42
    let mutable fingers = 5
    let s1 = "string1"
    let s2 = "string2"
    let comp1: complex64 = complex(1.0, 1.0)
    let comp2: complex64 = complex(1.0, 1.0)
    let mutable arr1: [string; 2] = ([string; 2])::zero()
    arr1[0] = s1
    arr1[1] = s2
    let mutable arr2: [string; 2] = ([string; 2])::zero()
    arr2[0] = s2
    arr2[1] = s1
    let mutable float_arr1: [&float; 2] = ([&float; 2])::zero()
    float_arr1[0] = &pi
    float_arr1[1] = &e
    let mutable float_arr2: [&float; 2] = ([&float; 2])::zero()
    float_arr2[0] = &e
    float_arr2[1] = &two
    let t1 = &T1 {
        a: 17,
        b: 18,
        c: -5,
        m: { "pi": &pi, "e": &e },
        m2: { 4: T3 { x: pi, z: &meaning }, 10: T3 { x: e, z: &fingers } },
        mstring: { "pi": "3.14", "e": "2.71" },
        mintptr: { meaning: &fingers, fingers: &meaning },
        mcomp: { comp1: comp2, comp2: comp1 },
        marr: { arr1: float_arr1, arr2: float_arr2 },
        empty_map: ({string: integer})::new(),
        n: &[1.5, 2.5, 3.5],
        strs: &[s1, s2],
        int64s: &[77, 89, 123412342134],
        ri: 17 - 23i,
        s: "Now is the time",
        y: "hello, sailor" as [byte],
        t: &T2 { t: "this is T2" },
    }
    let b = &bytes::Buffer {}
    let mutable err = new_encoder(b).encode(t1)
    if err != nil {
        t.common.error("encode:", err)
    }
    let mutable t1_1 = T1 {}
    err = new_decoder(b).decode(&t1_1)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if not reflect::deep_equal(t1, &t1_1) {
        t.common.errorf("encode expected %v got %v", *t1, t1_1)
    }
    if t1.empty_map == nil {
        t.common.errorf("nil map sent")
    }
    if t1_1.empty_map == nil {
        t.common.errorf("nil map received")
    }
}

export function test_overflow(mutable t: &testing::T) {
    struct InputT {
        export maxi: int64,
        export mini: int64,
        export maxu: uint64,
        export maxf: float,
        export minf: float,
        export maxc: complex64,
        export minc: complex64,
    }
    let mutable it = InputT {}
    let mutable err: Error = nil
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable dec = new_decoder(b)
    b.reset()
    it = InputT { maxi: math::MAX_INT8 + 1 }
    struct Outi8 {
        export maxi: int8,
        export mini: int8,
    }
    let mutable o1 = Outi8 {}
    enc.encode(it)
    err = dec.decode(&o1)
    if err == nil or err.error() != "value for \"Maxi\" out of range" {
        t.common.error("wrong overflow error for int8:", err)
    }
    it = InputT { mini: math::MIN_INT8 - 1 }
    b.reset()
    enc.encode(it)
    err = dec.decode(&o1)
    if err == nil or err.error() != "value for \"Mini\" out of range" {
        t.common.error("wrong underflow error for int8:", err)
    }
    b.reset()
    it = InputT { maxi: math::MAX_INT16 + 1 }
    struct Outi16 {
        export maxi: int16,
        export mini: int16,
    }
    let mutable o2 = Outi16 {}
    enc.encode(it)
    err = dec.decode(&o2)
    if err == nil or err.error() != "value for \"Maxi\" out of range" {
        t.common.error("wrong overflow error for int16:", err)
    }
    it = InputT { mini: math::MIN_INT16 - 1 }
    b.reset()
    enc.encode(it)
    err = dec.decode(&o2)
    if err == nil or err.error() != "value for \"Mini\" out of range" {
        t.common.error("wrong underflow error for int16:", err)
    }
    b.reset()
    it = InputT { maxi: math::MAX_INT32 + 1 }
    struct Outi32 {
        export maxi: int32,
        export mini: int32,
    }
    let mutable o3 = Outi32 {}
    enc.encode(it)
    err = dec.decode(&o3)
    if err == nil or err.error() != "value for \"Maxi\" out of range" {
        t.common.error("wrong overflow error for int32:", err)
    }
    it = InputT { mini: math::MIN_INT32 - 1 }
    b.reset()
    enc.encode(it)
    err = dec.decode(&o3)
    if err == nil or err.error() != "value for \"Mini\" out of range" {
        t.common.error("wrong underflow error for int32:", err)
    }
    b.reset()
    it = InputT { maxu: math::MAX_UINT8 + 1 }
    struct Outu8 {
        export maxu: uint8,
    }
    let mutable o4 = Outu8 {}
    enc.encode(it)
    err = dec.decode(&o4)
    if err == nil or err.error() != "value for \"Maxu\" out of range" {
        t.common.error("wrong overflow error for uint8:", err)
    }
    b.reset()
    it = InputT { maxu: math::MAX_UINT16 + 1 }
    struct Outu16 {
        export maxu: uint16,
    }
    let mutable o5 = Outu16 {}
    enc.encode(it)
    err = dec.decode(&o5)
    if err == nil or err.error() != "value for \"Maxu\" out of range" {
        t.common.error("wrong overflow error for uint16:", err)
    }
    b.reset()
    it = InputT { maxu: math::MAX_UINT32 + 1 }
    struct Outu32 {
        export maxu: uint32,
    }
    let mutable o6 = Outu32 {}
    enc.encode(it)
    err = dec.decode(&o6)
    if err == nil or err.error() != "value for \"Maxu\" out of range" {
        t.common.error("wrong overflow error for uint32:", err)
    }
    b.reset()
    it = InputT { maxf: math::MAX_FLOAT32 * 2 }
    struct Outf32 {
        export maxf: float32,
        export minf: float32,
    }
    let mutable o7 = Outf32 {}
    enc.encode(it)
    err = dec.decode(&o7)
    if err == nil or err.error() != "value for \"Maxf\" out of range" {
        t.common.error("wrong overflow error for float32:", err)
    }
    b.reset()
    it = InputT { maxc: complex(math::MAX_FLOAT32 * 2, math::MAX_FLOAT32 * 2) }
    struct Outc64 {
        export maxc: complex32,
        export minc: complex32,
    }
    let mutable o8 = Outc64 {}
    enc.encode(it)
    err = dec.decode(&o8)
    if err == nil or err.error() != "value for \"Maxc\" out of range" {
        t.common.error("wrong overflow error for complex64:", err)
    }
}

export function test_nesting(mutable t: &testing::T) {
    struct RT {
        export a: string,
        export next: &RT,
    }
    let mutable rt = &RT {}
    rt.a = "level1"
    rt.next = &RT {}
    rt.next.a = "level2"
    let b = &bytes::Buffer {}
    new_encoder(b).encode(rt)
    let mutable drt = RT {}
    let mutable dec = new_decoder(b)
    let err = dec.decode(&drt)
    if err != nil {
        t.common.fatal("decoder error:", err)
    }
    if drt.a != rt.a {
        t.common.errorf("nesting: encode expected %v got %v", *rt, drt)
    }
    if drt.next == nil {
        t.common.errorf("nesting: recursion failed")
    }
    if drt.next.a != rt.next.a {
        t.common.errorf("nesting: encode expected %v got %v", *rt.next, *drt.next)
    }
}

// These three structures have the same data with different indirections
export struct T0 {
    export a: integer,
    export b: integer,
    export c: integer,
    export d: integer,
}

export struct T1 {
    export a: integer,
    export b: &integer,
    export c: &&integer,
    export d: &&&integer,
}

export struct T2 {
    export a: &&&integer,
    export b: &&integer,
    export c: &integer,
    export d: integer,
}

export function test_auto_indirection(mutable t: &testing::T) {
    let mutable t1 = T1 {}
    t1.a = 17
    t1.b = &integer::zero()
    *t1.b = 177
    t1.c = &(&integer)::zero()
    *t1.c = &integer::zero()
    **t1.c = 1777
    t1.d = &(&&integer)::zero()
    *t1.d = &(&integer)::zero()
    **t1.d = &integer::zero()
    ***t1.d = 17777
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    enc.encode(t1)
    let mutable dec = new_decoder(b)
    let mutable t0 = T0 {}
    dec.decode(&t0)
    if t0.a != 17 or t0.b != 177 or t0.c != 1777 or t0.d != 17777 {
        t.common.errorf("t1->t0: expected {17 177 1777 17777}; got %v", t0)
    }
    let mutable t2 = T2 {}
    t2.d = 17777
    t2.c = &integer::zero()
    *t2.c = 1777
    t2.b = &(&integer)::zero()
    *t2.b = &integer::zero()
    **t2.b = 177
    t2.a = &(&&integer)::zero()
    *t2.a = &(&integer)::zero()
    **t2.a = &integer::zero()
    ***t2.a = 17
    b.reset()
    enc.encode(t2)
    t0 = T0 {}
    dec.decode(&t0)
    if t0.a != 17 or t0.b != 177 or t0.c != 1777 or t0.d != 17777 {
        t.common.errorf("t2->t0 expected {17 177 1777 17777}; got %v", t0)
    }
    t0 = T0 { a: 17, b: 177, c: 1777, d: 17777 }
    b.reset()
    enc.encode(t0)
    t1 = T1 {}
    dec.decode(&t1)
    if t1.a != 17 or *t1.b != 177 or **t1.c != 1777 or ***t1.d != 17777 {
        t.common.errorf("t0->t1 expected {17 177 1777 17777}; got {%d %d %d %d}", t1.a, *t1.b, **t1.c, ***t1.d)
    }
    b.reset()
    enc.encode(t0)
    t2 = T2 {}
    dec.decode(&t2)
    if ***t2.a != 17 or **t2.b != 177 or *t2.c != 1777 or t2.d != 17777 {
        t.common.errorf("t0->t2 expected {17 177 1777 17777}; got {%d %d %d %d}", ***t2.a, **t2.b, *t2.c, t2.d)
    }
    b.reset()
    enc.encode(t0)
    ***t2.a = 0
    **t2.b = 0
    *t2.c = 0
    t2.d = 0
    dec.decode(&t2)
    if ***t2.a != 17 or **t2.b != 177 or *t2.c != 1777 or t2.d != 17777 {
        t.common.errorf("t0->t2 expected {17 177 1777 17777}; got {%d %d %d %d}", ***t2.a, **t2.b, *t2.c, t2.d)
    }
}

export struct RT0 {
    export a: integer,
    export b: string,
    export c: float,
}

export struct RT1 {
    export c: float,
    export b: string,
    export a: integer,
    export not_set: string,
}

export function test_reordered_fields(mutable t: &testing::T) {
    let mutable rt0 = RT0 {}
    rt0.a = 17
    rt0.b = "hello"
    rt0.c = 3.14159
    let b = &bytes::Buffer {}
    new_encoder(b).encode(rt0)
    let mutable dec = new_decoder(b)
    let mutable rt1 = RT1 {}
    let err = dec.decode(&rt1)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if rt0.a != rt1.a or rt0.b != rt1.b or rt0.c != rt1.c {
        t.common.errorf("rt1->rt0: expected %v; got %v", rt0, rt1)
    }
}

// Like an RT0 but with fields we'll ignore on the decode side.
export struct IT0 {
    export a: int64,
    export b: string,
    export ignore_d: [integer],
    export ignore_e: [float; 3],
    export ignore_f: boolean,
    export ignore_g: string,
    export ignore_h: [byte],
    export ignore_i: &RT1,
    export ignore_m: {string: integer},
    export c: float,
}

export function test_ignored_fields(mutable t: &testing::T) {
    let mutable it0 = IT0 {}
    it0.a = 17
    it0.b = "hello"
    it0.c = 3.14159
    it0.ignore_d = [1, 2, 3]
    it0.ignore_e[0] = 1.0
    it0.ignore_e[1] = 2.0
    it0.ignore_e[2] = 3.0
    it0.ignore_f = true
    it0.ignore_g = "pay no attention"
    it0.ignore_h = "to the curtain" as [byte]
    it0.ignore_i = &RT1 { c: 3.1, b: "hi", a: 7, not_set: "hello" }
    it0.ignore_m = { "one": 1, "two": 2 }
    let b = &bytes::Buffer {}
    new_encoder(b).encode(it0)
    let mutable dec = new_decoder(b)
    let mutable rt1 = RT1 {}
    let err = dec.decode(&rt1)
    if err != nil {
        t.common.error("error: ", err)
    }
    if it0.a as integer != rt1.a or it0.b != rt1.b or it0.c != rt1.c {
        t.common.errorf("rt0->rt1: expected %v; got %v", it0, rt1)
    }
}

export function test_bad_recursive_type(mutable t: &testing::T) {
    type Rec = &&&Rec
    let mutable rec: Rec = nil
    let b = &bytes::Buffer {}
    let err = new_encoder(b).encode(&rec)
    if err == nil {
        t.common.error("expected error; got none")
    } else if not strings::contains(err.error(), "recursive") {
        t.common.error("expected recursive type error; got", err)
    }
}

export struct Indirect {
    export a: &&&[integer; 3],
    export s: &&&[integer],
    export m: &&&&{string: integer},
}

export struct Direct {
    export a: [integer; 3],
    export s: [integer],
    export m: {string: integer},
}

export function test_indirect_slice_map_array(mutable t: &testing::T) {
    let mutable i = &Indirect {}
    i.a = &(&&[integer; 3])::zero()
    *i.a = &(&[integer; 3])::zero()
    **i.a = &([integer; 3])::zero()
    ***i.a = [1, 2, 3]
    i.s = &(&&[integer])::zero()
    *i.s = &(&[integer])::zero()
    **i.s = &([integer])::zero()
    ***i.s = [4, 5, 6]
    i.m = &(&&&{string: integer})::zero()
    *i.m = &(&&{string: integer})::zero()
    **i.m = &(&{string: integer})::zero()
    ***i.m = &({string: integer})::zero()
    ****i.m = { "one": 1, "two": 2, "three": 3 }
    let mutable b = &bytes::Buffer {}
    new_encoder(b).encode(i)
    let mutable dec = new_decoder(b)
    let mutable d = Direct {}
    let mutable err = dec.decode(&d)
    if err != nil {
        t.common.error("error: ", err)
    }
    if d.a.length() != 3 or d.a[0] != 1 or d.a[1] != 2 or d.a[2] != 3 {
        t.common.errorf("indirect to direct: d.A is %v not %v", d.a, ***i.a)
    }
    if d.s.length() != 3 or d.s[0] != 4 or d.s[1] != 5 or d.s[2] != 6 {
        t.common.errorf("indirect to direct: d.S is %v not %v", d.s, ***i.s)
    }
    if d.m.length() != 3 or d.m["one"] != 1 or d.m["two"] != 2 or d.m["three"] != 3 {
        t.common.errorf("indirect to direct: d.M is %v not %v", d.m, ***i.m)
    }
    d.a = [11, 22, 33]
    d.s = [44, 55, 66]
    d.m = { "four": 4, "five": 5, "six": 6 }
    i = &Indirect {}
    b.reset()
    new_encoder(b).encode(d)
    dec = new_decoder(b)
    err = dec.decode(&i)
    if err != nil {
        t.common.fatal("error: ", err)
    }
    if (***i.a).length() != 3 or (***i.a)[0] != 11 or (***i.a)[1] != 22 or (***i.a)[2] != 33 {
        t.common.errorf("direct to indirect: ***i.A is %v not %v", ***i.a, d.a)
    }
    if (***i.s).length() != 3 or (***i.s)[0] != 44 or (***i.s)[1] != 55 or (***i.s)[2] != 66 {
        t.common.errorf("direct to indirect: ***i.S is %v not %v", ***i.s, ***i.s)
    }
    if (****i.m).length() != 3 or (****i.m)["four"] != 4 or (****i.m)["five"] != 5 or (****i.m)["six"] != 6 {
        t.common.errorf("direct to indirect: ****i.M is %v not %v", ****i.m, d.m)
    }
}

// An interface with several implementations
export interface Squarer {
    function square() -> integer
}

export type Int = integer

export function (i: Int).square() -> integer {
    return (i * i) as integer
}

export type FloatValue = float

export function (f: FloatValue).square() -> integer {
    return (f * f) as integer
}

export type Vector = [integer]

export function (v: Vector).square() -> integer {
    let mutable sum = 0
    for x in v {
        sum += x * x
    }
    return sum
}

export struct Point {
    export x: integer,
    export y: integer,
}

export function (p: Point).square() -> integer {
    return p.x * p.x + p.y * p.y
}

// A struct with interfaces in it.
export struct InterfaceItem {
    export i: integer,
    export sq1: Squarer,
    export sq2: Squarer,
    export sq3: Squarer,
    export f: float,
    export sq: [Squarer],
}

// The same struct without interfaces
export struct NoInterfaceItem {
    export i: integer,
    export f: float,
}

export function test_interface(mutable t: &testing::T) {
    let i_val = 3 as Int
    let f_val = 5 as FloatValue
    let v_val = [1, 2, 3]
    let b = &bytes::Buffer {}
    let item1 = &InterfaceItem { i: 1, sq1: i_val, sq2: f_val, sq3: v_val, f: 11.5, sq: [i_val, f_val, nil, v_val] }
    register(0 as Int)
    register(0 as FloatValue)
    register([])
    let mutable err = new_encoder(b).encode(item1)
    if err != nil {
        t.common.error("expected no encode error; got", err)
    }
    let mutable item2 = InterfaceItem {}
    err = new_decoder(b).decode(&item2)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if item2.i != item1.i {
        t.common.error("normal int did not decode correctly")
    }
    if item2.sq1 == nil or item2.sq1.square() != i_val.square() {
        t.common.error("Int did not decode correctly")
    }
    if item2.sq2 == nil or item2.sq2.square() != f_val.square() {
        t.common.error("Float did not decode correctly")
    }
    if item2.sq3 == nil or item2.sq3.square() != v_val.square() {
        t.common.error("Vector did not decode correctly")
    }
    if item2.f != item1.f {
        t.common.error("normal float did not decode correctly")
    }
    if item1.sq.length() != item2.sq.length() {
        t.common.fatalf("[]Squarer length wrong: got %d; expected %d", item2.sq.length(), item1.sq.length())
    }
    for (i, v1) in item1.sq {
        let v2 = item2.sq[i]
        if v1 == nil or v2 == nil {
            if v1 != nil or v2 != nil {
                t.common.errorf("item %d inconsistent nils", i)
            }
        } else if v1.square() != v2.square() {
            t.common.errorf("item %d inconsistent values: %v %v", i, v1, v2)
        }
    }
}

// A struct with all basic types, stored in interfaces.
export struct BasicInterfaceItem {
    export int: any,
    export int8: any,
    export int16: any,
    export int32: any,
    export int64: any,
    export uint: any,
    export uint8: any,
    export uint16: any,
    export uint32: any,
    export uint64: any,
    export float32: any,
    export float64: any,
    export complex64: any,
    export complex128: any,
    export bool: any,
    export string: any,
    export bytes: any,
}

export function test_interface_basic(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let item1 = &BasicInterfaceItem {
        int: 1 as integer,
        int8: 1 as int8,
        int16: 1 as int16,
        int32: 1 as int32,
        int64: 1 as int64,
        uint: 1 as uint,
        uint8: 1 as uint8,
        uint16: 1 as uint16,
        uint32: 1 as uint32,
        uint64: 1 as uint64,
        float32: 1 as float32,
        float64: 1.0,
        complex64: 1i as complex32,
        complex128: 1i as complex64,
        bool: true,
        string: "hello",
        bytes: "sailor" as [byte],
    }
    let mutable err = new_encoder(b).encode(item1)
    if err != nil {
        t.common.error("expected no encode error; got", err)
    }
    let mutable item2 = &BasicInterfaceItem {}
    err = new_decoder(b).decode(&item2)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if not reflect::deep_equal(item1, item2) {
        t.common.errorf("encode expected %v got %v", item1, item2)
    }
    {
        let (v, ok) = try_as<boolean>(item2.bool)
        if not ok or not v {
            t.common.error("boolean should be true")
        }
    }
    {
        let (v, ok) = try_as<string>(item2.string)
        if not ok or v != assert_as<string>(item1.string) {
            t.common.errorf("string should be %v is %v", item1.string, v)
        }
    }
}

export type StringValue = string

export struct PtrInterfaceItem {
    export str1: any,
    export str2: any,
}

// We'll send pointers; should receive values.
// Also check that we can register T but send *T.
export function test_interface_pointer(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable str1 = "howdy"
    let mutable str2 = "kiddo" as StringValue
    let item1 = &PtrInterfaceItem { str1: &str1, str2: &str2 }
    register(str2)
    let mutable err = new_encoder(b).encode(item1)
    if err != nil {
        t.common.error("expected no encode error; got", err)
    }
    let mutable item2 = &PtrInterfaceItem {}
    err = new_decoder(b).decode(&item2)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    {
        let (v, ok) = try_as<string>(item2.str1)
        if not ok or v != str1 {
            t.common.errorf("basic string failed: %q should be %q", v, str1)
        }
    }
    {
        let (v, ok) = try_as<StringValue>(item2.str2)
        if not ok or v != str2 {
            t.common.errorf("derived type String failed: %q should be %q", v, str2)
        }
    }
}

export function test_ignore_interface(mutable t: &testing::T) {
    let i_val = 3 as Int
    let f_val = 5 as FloatValue
    let p_val = Point { x: 2, y: 3 }
    let b = &bytes::Buffer {}
    let item1 = &InterfaceItem { i: 1, sq1: i_val, sq2: f_val, sq3: p_val, f: 11.5, sq: nil }
    register(0 as Int)
    register(0 as FloatValue)
    register(Point {})
    let mutable err = new_encoder(b).encode(item1)
    if err != nil {
        t.common.error("expected no encode error; got", err)
    }
    let mutable item2 = NoInterfaceItem {}
    err = new_decoder(b).decode(&item2)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if item2.i != item1.i {
        t.common.error("normal int did not decode correctly")
    }
    if item2.f != item1.f {
        t.common.error("normal float did not decode correctly")
    }
}

export struct U {
    export a: integer,
    export b: string,
    c: float,
    export d: uint,
}

export function test_unexported_fields(mutable t: &testing::T) {
    let mutable u0 = U {}
    u0.a = 17
    u0.b = "hello"
    u0.c = 3.14159
    u0.d = 23
    let b = &bytes::Buffer {}
    new_encoder(b).encode(u0)
    let mutable dec = new_decoder(b)
    let mutable u1 = U {}
    u1.c = 1234.
    let err = dec.decode(&u1)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
    if u0.a != u1.a or u0.b != u1.b or u0.d != u1.d {
        t.common.errorf("u1->u0: expected %v; got %v", u0, u1)
    }
    if u1.c != 1234. {
        t.common.error("u1.c modified")
    }
}

let singletons: [any] = [true, 7, 10 as uint, 3.2, "hello", [11, 22, 33], [0.5, 0.25, 0.125], { "one": 1, "two": 2 }]

export function test_debug_singleton(mutable t: &testing::T) {
    if debug_func == nil {
        return
    }
    let b = &bytes::Buffer {}
    for x in singletons {
        let err = new_encoder(b).encode(x)
        if err != nil {
            t.common.fatal("encode:", err)
        }
    }
    debug_func(b)
}

// A type that won't be defined in the gob until we send it in an interface value.
export struct OnTheFly {
    export a: integer,
}

export struct DT {
    export a: integer,
    export b: string,
    export c: float,
    export i: any,
    export j: any,
    export i_nil: any,
    export m: {string: integer},
    export t: [integer; 3],
    export s: [string],
}

function new_dt() -> DT {
    let mutable dt = DT {}
    dt.a = 17
    dt.b = "hello"
    dt.c = 3.14159
    dt.i = 271828
    dt.j = OnTheFly { a: 3 }
    dt.i_nil = nil
    dt.m = { "one": 1, "two": 2 }
    dt.t = [11, 22, 33]
    dt.s = ["hi", "joe"]
    return dt
}

export function test_debug_struct(mutable t: &testing::T) {
    if debug_func == nil {
        return
    }
    register(OnTheFly {})
    let dt = new_dt()
    let mutable b = &bytes::Buffer {}
    let mutable err = new_encoder(b).encode(dt)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    let debug_buffer = bytes::new_buffer(b.bytes())
    let mutable dt2 = &DT {}
    err = new_decoder(b).decode(&dt2)
    if err != nil {
        t.common.error("decode:", err)
    }
    debug_func(debug_buffer)
}

function enc_fuzz_dec(mutable rng: &rand::Rand, mutable in: any) -> Error {
    let mutable buf = &bytes::Buffer {}
    let mutable enc = new_encoder(buf)
    {
        let err = enc.encode(&in)
        if err != nil {
            return err
        }
    }
    let mutable b = buf.bytes()
    for (i, bi) in b {
        if rng.intn(10) < 3 {
            b[i] = bi + (rng.intn(256) as uint8)
        }
    }
    let mutable dec = new_decoder(buf)
    let mutable e: any = nil
    {
        let err = dec.decode(&e)
        if err != nil {
            return err
        }
    }
    return nil
}

// This does some "fuzz testing" by attempting to decode a sequence of random bytes.
export function test_fuzz(mutable t: &testing::T) {
    if not (*do_fuzz_tests) {
        t.common.skipf("disabled; run with -gob.fuzz to enable")
    }
    let input: [any] = [
        &integer::zero(), &float32::zero(), &float::zero(), &complex64::zero(),
        &ByteStruct { a: 255 }, &ArrayStruct {}, &StringStruct { s: "hello" },
        &GobTest1 { x: 0, g: &StringStruct { s: "hello" } }
    ]
    test_fuzz_inner(t, time::now().unix_nano(), 100, input...)
}

export function test_fuzz_regressions(mutable t: &testing::T) {
    if not (*do_fuzz_tests) {
        t.common.skipf("disabled; run with -gob.fuzz to enable")
    }
    test_fuzz_inner(t, 1328492090837718000, 100, &float32::zero())
    test_fuzz_inner(t, 1330522872628565000, 100, &integer::zero())
}

function test_fuzz_inner(mutable t: &testing::T, seed: int64, n: integer, input: [any]...) {
    for e in input {
        t.common.logf("seed=%d n=%d e=%T", seed, n, e)
        let rng = rand::new(rand::new_source(seed))
        {
            let mutable i = 0
            while i < n {
                enc_fuzz_dec(rng, e)
                i += 1
            }
        }
    }
}

// test_fuzz_one_byte tries to decode corrupted input sequences
// and checks that no panic occurs.
export function test_fuzz_one_byte(mutable t: &testing::T) {
    if not (*do_fuzz_tests) {
        t.common.skipf("disabled; run with -gob.fuzz to enable")
    }
    let mutable buf = &strings::Builder {}
    register(OnTheFly {})
    let dt = new_dt()
    {
        let err = new_encoder(buf).encode(dt)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let s = buf.string()
    let mutable indices = ([integer])::with_capacity(s.length())
    {
        let mutable i = 0
        while i < s.length() {
            when i is {
                14 | 167 | 231 | 265 => {
                    i += 1
                    continue
                }
                248 => {
                    i += 1
                    continue
                }
            }
            indices = indices.appending(i)
            i += 1
        }
    }
    if testing::short() {
        indices = [1, 111, 178]
    }
    for i in indices {
        {
            let mutable j = 0
            while j < 256 {
                let mutable b = s as [byte]
                b[i] ^= j as byte
                let mutable e = DT {}
                function() {
                    defer function() {
                        {
                            let p = recover()
                            if p != nil {
                                t.common.errorf("crash for b[%d] ^= 0x%x", i, j)
                                panic(p)
                            }
                        }
                    }()
                    let err = new_decoder(bytes::new_reader(b)).decode(&e)
                    _ = err
                }()
                j += 3
            }
        }
    }
}

// Don't crash, just give error with invalid type id.
// Issue 9649.
export function test_error_invalid_type_id(mutable t: &testing::T) {
    let data: [byte] = [0x01, 0x00, 0x01, 0x00]
    let mutable d = new_decoder(bytes::new_reader(data))
    {
        let mutable i = 0
        while i < 2 {
            let mutable foo = struct {}
            let err = d.decode(&foo)
            if err != err_bad_type {
                t.common.fatalf("decode: expected %s, got %s", err_bad_type, err)
            }
            i += 1
        }
    }
}

export struct LargeSliceByte {
    export s: [byte],
}

export struct LargeSliceInt8 {
    export s: [int8],
}

export struct StringPair {
    export a: string,
    export b: string,
}

export struct LargeSliceStruct {
    export s: [StringPair],
}

export struct LargeSliceString {
    export s: [string],
}

function test_encode_decode(mutable t: &testing::T, in: any, out: any) {
    t.common.helper()
    let mutable b = bytes::Buffer {}
    let mutable err = new_encoder(&b).encode(in)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    err = new_decoder(&b).decode(out)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if not reflect::deep_equal(in, out) {
        t.common.errorf("output mismatch")
    }
}

export function test_large_slice(mutable t: &testing::T) {
    t.run("byte", function(mutable t: &testing::T) {
        if unsafe::sizeof(0 as uintptr) > 4 {
            t.parallel()
        }
        let mutable s = ([byte])::with_length(10 << 21)
        for i in 0..<s.length() {
            s[i] = i as byte
        }
        let st = &LargeSliceByte { s: s }
        let rt = &LargeSliceByte {}
        test_encode_decode(t, st, rt)
    })
    t.run("int8", function(mutable t: &testing::T) {
        if unsafe::sizeof(0 as uintptr) > 4 {
            t.parallel()
        }
        let mutable s = ([int8])::with_length(10 << 21)
        for i in 0..<s.length() {
            s[i] = i as int8
        }
        let st = &LargeSliceInt8 { s: s }
        let rt = &LargeSliceInt8 {}
        test_encode_decode(t, st, rt)
    })
    t.run("struct", function(mutable t: &testing::T) {
        if unsafe::sizeof(0 as uintptr) > 4 {
            t.parallel()
        }
        let mutable s = ([StringPair])::with_length(1 << 21)
        for i in 0..<s.length() {
            s[i].a = i as character as string
            s[i].b = s[i].a
        }
        let st = &LargeSliceStruct { s: s }
        let rt = &LargeSliceStruct {}
        test_encode_decode(t, st, rt)
    })
    t.run("string", function(mutable t: &testing::T) {
        if unsafe::sizeof(0 as uintptr) > 4 {
            t.parallel()
        }
        let mutable s = ([string])::with_length(1 << 21)
        for i in 0..<s.length() {
            s[i] = i as character as string
        }
        let st = &LargeSliceString { s: s }
        let rt = &LargeSliceString {}
        test_encode_decode(t, st, rt)
    })
}

export function test_local_remote_types_mismatch(mutable t: &testing::T) {
    let test_data: [byte] = [9, 127, 3, 1, 2, 255, 128, 0, 0, 0, 3, 255, 128, 0]
    let mutable v: [&struct {}] = nil
    let buf = bytes::new_buffer(test_data)
    let err = new_decoder(buf).decode(&v)
    if err == nil {
        t.common.error("Encode/Decode: expected error but got err == nil")
    }
}

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/encoder_test.go
module gob

import bytes
import cmp
import encoding.hex
import fmt
import io
import maps
import math
import reflect
import slices
import strings
import testing

// Test basic operations in a safe manner.
export function test_basic_encoder_decoder(mutable t: &testing::T) {
    let values: [any] = [
        true, 123 as integer, 123 as int8, (-12345) as int16, 123456 as int32, (-1234567) as int64,
        123 as uint, 123 as uint8, 12345 as uint16, 123456 as uint32, 1234567 as uint64,
        12345678 as uintptr, 1.2345 as float32, 1.2345678 as float,
        (1.2345 + 2.3456i) as complex32, (1.2345678 + 2.3456789i) as complex64, "hello" as [byte],
        "hello" as string
    ]
    for value in values {
        let b = &bytes::Buffer {}
        let mutable enc = new_encoder(b)
        let mutable err = enc.encode(value)
        if err != nil {
            t.common.error("encoder fail:", err)
        }
        let mutable dec = new_decoder(b)
        let result = reflect::new(reflect::type_of(value))
        err = dec.decode(result.interface())
        if err != nil {
            t.common.fatalf("error decoding %T: %v:", reflect::type_of(value), err)
        }
        if not reflect::deep_equal(value, result.elem().interface()) {
            t.common.fatalf("%T: expected %v got %v", value, value, result.elem().interface())
        }
    }
}

export function test_encode_int_slice(mutable t: &testing::T) {
    let s8: [int8] = [1, 5, 12, 22, 35, 51, 70, 92, 117]
    let s16: [int16] = [145, 176, 210, 247, 287, 330, 376, 425, 477]
    let s32: [int32] = [532, 590, 651, 715, 782, 852, 925, 1001, 1080]
    let s64: [int64] = [1162, 1247, 1335, 1426, 1520, 1617, 1717, 1820, 1926]
    t.run("int8", function(mutable t: &testing::T) {
        let mutable sink = bytes::Buffer {}
        let mutable enc = new_encoder(&sink)
        enc.encode(s8)
        let mutable dec = new_decoder(&sink)
        let mutable res = ([int8])::with_length(9)
        dec.decode(&res)
        if not slices::equal(s8, res) {
            t.common.fatalf("EncodeIntSlice: expected %v, got %v", s8, res)
        }
    })
    t.run("int16", function(mutable t: &testing::T) {
        let mutable sink = bytes::Buffer {}
        let mutable enc = new_encoder(&sink)
        enc.encode(s16)
        let mutable dec = new_decoder(&sink)
        let mutable res = ([int16])::with_length(9)
        dec.decode(&res)
        if not slices::equal(s16, res) {
            t.common.fatalf("EncodeIntSlice: expected %v, got %v", s16, res)
        }
    })
    t.run("int32", function(mutable t: &testing::T) {
        let mutable sink = bytes::Buffer {}
        let mutable enc = new_encoder(&sink)
        enc.encode(s32)
        let mutable dec = new_decoder(&sink)
        let mutable res = ([int32])::with_length(9)
        dec.decode(&res)
        if not slices::equal(s32, res) {
            t.common.fatalf("EncodeIntSlice: expected %v, got %v", s32, res)
        }
    })
    t.run("int64", function(mutable t: &testing::T) {
        let mutable sink = bytes::Buffer {}
        let mutable enc = new_encoder(&sink)
        enc.encode(s64)
        let mutable dec = new_decoder(&sink)
        let mutable res = ([int64])::with_length(9)
        dec.decode(&res)
        if not slices::equal(s64, res) {
            t.common.fatalf("EncodeIntSlice: expected %v, got %v", s64, res)
        }
    })
}

export struct ET0 {
    export a: integer,
    export b: string,
}

export struct ET2 {
    export x: string,
}

export struct ET1 {
    export a: integer,
    export et2: &ET2,
    export next: &ET1,
}

// Like ET1 but with a different name for a field
export struct ET3 {
    export a: integer,
    export et2: &ET2,
    export different_next: &ET1,
}

// Like ET1 but with a different type for a field
export struct ET4 {
    export a: integer,
    export et2: float,
    export next: integer,
}

export function test_encoder_decoder(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable et0 = &ET0 {}
    et0.a = 7
    et0.b = "gobs of fun"
    let mutable err = enc.encode(et0)
    if err != nil {
        t.common.error("encoder fail:", err)
    }
    let mutable dec = new_decoder(b)
    let new_et0 = &ET0 {}
    err = dec.decode(new_et0)
    if err != nil {
        t.common.fatal("error decoding ET0:", err)
    }
    if not reflect::deep_equal(et0, new_et0) {
        t.common.fatalf("invalid data for et0: expected %+v; got %+v", *et0, *new_et0)
    }
    if b.len() != 0 {
        t.common.error("not at eof;", b.len(), "bytes left")
    }
    b = &bytes::Buffer {}
    enc = new_encoder(b)
    let mutable et1 = &ET1 {}
    et1.a = 7
    et1.et2 = &ET2 {}
    err = enc.encode(et1)
    if err != nil {
        t.common.error("encoder fail:", err)
    }
    dec = new_decoder(b)
    let mutable new_et1 = &ET1 {}
    err = dec.decode(new_et1)
    if err != nil {
        t.common.fatal("error decoding ET1:", err)
    }
    if not reflect::deep_equal(et1, new_et1) {
        t.common.fatalf("invalid data for et1: expected %+v; got %+v", *et1, *new_et1)
    }
    if b.len() != 0 {
        t.common.error("not at eof;", b.len(), "bytes left")
    }
    enc.encode(et1)
    new_et1 = &ET1 {}
    err = dec.decode(new_et1)
    if err != nil {
        t.common.fatal("round 2: error decoding ET1:", err)
    }
    if not reflect::deep_equal(et1, new_et1) {
        t.common.fatalf("round 2: invalid data for et1: expected %+v; got %+v", *et1, *new_et1)
    }
    if b.len() != 0 {
        t.common.error("round 2: not at eof;", b.len(), "bytes left")
    }
    err = enc.encode(et1)
    if err != nil {
        t.common.error("round 3: encoder fail:", err)
    }
    let new_et2 = &ET2 {}
    err = dec.decode(new_et2)
    if err == nil {
        t.common.fatal("round 3: expected `bad type' error decoding ET2")
    }
}

// Run one value through the encoder/decoder, but use the wrong type.
// Input is always an ET1; we compare it to whatever is under 'e'.
function bad_type_check(e: any, should_fail: boolean, msg: string, mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable et1 = &ET1 {}
    et1.a = 7
    et1.et2 = &ET2 {}
    let mutable err = enc.encode(et1)
    if err != nil {
        t.common.error("encoder fail:", err)
    }
    let mutable dec = new_decoder(b)
    err = dec.decode(e)
    if should_fail and err == nil {
        t.common.error("expected error for", msg)
    }
    if not should_fail and err != nil {
        t.common.error("unexpected error for", msg, err)
    }
}

// Test that we recognize a bad type the first time.
export function test_wrong_type_decoder(t: &testing::T) {
    bad_type_check(&ET2 {}, true, "no fields in common", t)
    bad_type_check(&ET3 {}, false, "different name of field", t)
    bad_type_check(&ET4 {}, true, "different type of field", t)
}

// Types not supported at top level by the Encoder.
let unsupported_values: [any] = [Channel<integer>::new(), function(a: integer) -> boolean {
    return true
}]

export function test_unsupported(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let mutable enc = new_encoder(&b)
    for v in unsupported_values {
        let err = enc.encode(v)
        if err == nil {
            t.common.errorf("expected error for %T; got none", v)
        }
    }
}

function enc_and_dec(in: any, out: any) -> Error {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(in)
    if err != nil {
        return err
    }
    let mutable dec = new_decoder(b)
    err = dec.decode(out)
    if err != nil {
        return err
    }
    return nil
}

export function test_type_to_ptr_type(mutable t: &testing::T) {
    // Encode a T, decode a *T
    struct Type0 {
        export a: integer,
    }
    let t0 = Type0 { a: 7 }
    let t0p = &Type0 {}
    {
        let err = enc_and_dec(t0, t0p)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_ptr_type_to_type(mutable t: &testing::T) {
    // Encode a *T, decode a T
    struct Type1 {
        export a: uint,
    }
    let t1p = &Type1 { a: 17 }
    let t1 = Type1 {}
    {
        let err = enc_and_dec(t1, t1p)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_type_to_ptr_ptr_ptr_ptr_type(mutable t: &testing::T) {
    struct Type2 {
        export a: &&&&float,
    }
    let mutable t2 = Type2 {}
    t2.a = &(&&&float)::zero()
    *t2.a = &(&&float)::zero()
    **t2.a = &(&float)::zero()
    ***t2.a = &float::zero()
    ****t2.a = 27.4
    let t2pppp = &(&&&Type2)::zero()
    {
        let err = enc_and_dec(t2, t2pppp)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if ****(****t2pppp).a != ****t2.a {
        t.common.errorf("wrong value after decode: %g not %g", ****(****t2pppp).a, ****t2.a)
    }
}

export function test_slice(mutable t: &testing::T) {
    struct Type3 {
        export a: [string],
    }
    let t3p = &Type3 { a: ["hello", "world"] }
    let t3 = Type3 {}
    {
        let err = enc_and_dec(t3, t3p)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_value_error(mutable t: &testing::T) {
    // Encode a *T, decode a T
    struct Type4 {
        export a: integer,
    }
    let t4p = &Type4 { a: 3 }
    let t4 = Type4 {}
    {
        let err = enc_and_dec(t4p, t4)
        if err == nil or not strings::contains(err.error(), "pointer") {
            t.common.error("expected error about pointer; got", err)
        }
    }
}

export function test_array(mutable t: &testing::T) {
    struct Type5 {
        export a: [string; 3],
        export b: [byte; 3],
    }
    struct Type6 {
        export a: [string; 2],
    }
    let t5 = Type5 { a: ["hello", ",", "world"], b: [1, 2, 3] }
    let mutable t5p = Type5 {}
    {
        let err = enc_and_dec(t5, &t5p)
        if err != nil {
            t.common.error(err)
        }
    }
    let mutable t6 = Type6 {}
    {
        let err = enc_and_dec(t5, &t6)
        if err == nil {
            t.common.error("should fail with mismatched array sizes")
        }
    }
}

export function test_recursive_map_type(mutable t: &testing::T) {
    type RecursiveMap = {string: RecursiveMap}
    let r1 = { "A": { "B": nil, "C": nil }, "D": nil }
    let mutable r2 = RecursiveMap::new()
    {
        let err = enc_and_dec(r1, &r2)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_recursive_slice_type(mutable t: &testing::T) {
    type RecursiveSlice = [RecursiveSlice]
    let r1: RecursiveSlice = [[nil], nil]
    let mutable r2 = RecursiveSlice::with_length(0)
    {
        let err = enc_and_dec(r1, &r2)
        if err != nil {
            t.common.error(err)
        }
    }
}

// Regression test for bug: must send zero values inside arrays
export function test_defaults_in_array(mutable t: &testing::T) {
    struct Type7 {
        export b: [boolean],
        export i: [integer],
        export s: [string],
        export f: [float],
    }
    let t7 = Type7 { b: [false, false, true], i: [0, 0, 1], s: ["hi", "", "there"], f: [0, 0, 1] }
    let mutable t7p = Type7 {}
    {
        let err = enc_and_dec(t7, &t7p)
        if err != nil {
            t.common.error(err)
        }
    }
}

let mutable test_int: integer = 0

let mutable test_float32: float32 = 0.0

let mutable test_string: string = ""

let mutable test_slice_inner: [string] = nil

let mutable test_map: {string: integer} = nil

let mutable test_array_inner: [integer; 7] = ([integer; 7])::zero()

export struct SingleTest {
    in: any,
    out: any,
    err: string,
}

let single_tests: [SingleTest] = [
    SingleTest { in: 17, out: &test_int, err: "" },
    SingleTest { in: 17.5 as float32, out: &test_float32, err: "" },
    SingleTest { in: "bike shed", out: &test_string, err: "" },
    SingleTest { in: ["bike", "shed", "paint", "color"], out: &test_slice_inner, err: "" },
    SingleTest { in: { "seven": 7, "twelve": 12 }, out: &test_map, err: "" },
    SingleTest { in: [4, 55, 0, 0, 0, 0, 0], out: &test_array_inner, err: "" },
    SingleTest { in: [4, 55, 1, 44, 22, 66, 1234], out: &test_array_inner, err: "" },
    SingleTest { in: 172, out: &test_float32, err: "type" }
]

export function test_singletons(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable dec = new_decoder(b)
    for test in single_tests {
        b.reset()
        let mutable err = enc.encode(test.in)
        if err != nil {
            t.common.errorf("error encoding %v: %s", test.in, err)
            continue
        }
        err = dec.decode(test.out)
        when {
            err != nil and test.err == "" => {
                t.common.errorf("error decoding %v: %s", test.in, err)
                continue
            }
            err == nil and test.err != "" => {
                t.common.errorf("expected error decoding %v: %s", test.in, test.err)
                continue
            }
            err != nil and test.err != "" => {
                if not strings::contains(err.error(), test.err) {
                    t.common.errorf("wrong error decoding %v: wanted %s, got %v", test.in, test.err, err)
                }
                continue
            }
        }
        let val = reflect::value_of(test.out).elem().interface()
        if not reflect::deep_equal(test.in, val) {
            t.common.errorf("decoding singleton: expected %v got %v", test.in, val)
        }
    }
}

export function test_struct_non_struct(mutable t: &testing::T) {
    struct Struct {
        export a: string,
    }
    type NonStruct = string
    let mutable s = Struct { a: "hello" }
    let mutable sp = Struct {}
    {
        let err = enc_and_dec(s, &sp)
        if err != nil {
            t.common.error(err)
        }
    }
    let mutable ns: NonStruct = ""
    {
        let err = enc_and_dec(s, &ns)
        if err == nil {
            t.common.error("should get error for struct/non-struct")
        } else if not strings::contains(err.error(), "type") {
            t.common.error("for struct/non-struct expected type error; got", err)
        }
    }
    let mutable nsp: NonStruct = ""
    {
        let err = enc_and_dec(ns, &nsp)
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = enc_and_dec(ns, &s)
        if err == nil {
            t.common.error("should get error for non-struct/struct")
        } else if not strings::contains(err.error(), "type") {
            t.common.error("for non-struct/struct expected type error; got", err)
        }
    }
}

interface InterfaceIndirectTestI {
    function f() -> boolean
}

struct InterfaceIndirectTestT {}

export function (this: &InterfaceIndirectTestT).f() -> boolean {
    return true
}

// A version of a bug reported on golang-nuts. Also tests top-level
// slice of interfaces. The issue was registering *T caused T to be
// stored as the concrete type.
export function test_interface_indirect(mutable t: &testing::T) {
    register(&InterfaceIndirectTestT {})
    let b = &bytes::Buffer {}
    let w: [InterfaceIndirectTestI] = [&InterfaceIndirectTestT {}]
    let mutable err = new_encoder(b).encode(w)
    if err != nil {
        t.common.fatal("encode error:", err)
    }
    let mutable r: [InterfaceIndirectTestI] = nil
    err = new_decoder(b).decode(&r)
    if err != nil {
        t.common.fatal("decode error:", err)
    }
}

export struct Struct0 {
    export i: any,
}

export struct NewType0 {
    export s: string,
}

struct IgnoreTest {
    in: any,
    out: any,
}

let ignore_tests: [IgnoreTest] = [
    IgnoreTest { in: &struct { export a: integer } { a: 23 }, out: &struct {} },
    IgnoreTest { in: &struct { export a: integer } { a: 23 }, out: nil },
    IgnoreTest { in: "hello, world", out: nil }, IgnoreTest { in: [1, 2, 3, 4], out: nil },
    IgnoreTest { in: &Struct0 { i: &NewType0 { s: "value0" } }, out: nil },
    IgnoreTest { in: ["hi", &NewType0 { s: "value1" }, 23], out: nil }
]

export function test_decode_into_nothing(mutable t: &testing::T) {
    register(&NewType0 {})
    for (i, test) in ignore_tests {
        let b = &bytes::Buffer {}
        let mutable enc = new_encoder(b)
        let mutable err = enc.encode(test.in)
        if err != nil {
            t.common.errorf("%d: encode error %s:", i, err)
            continue
        }
        let mutable dec = new_decoder(b)
        err = dec.decode(test.out)
        if err != nil {
            t.common.errorf("%d: decode error: %s", i, err)
            continue
        }
        let str = fmt::sprintf("Value %d", i)
        err = enc.encode(&NewType0 { s: str })
        if err != nil {
            t.common.fatalf("%d: NewType0 encode error: %s", i, err)
        }
        let ns = &NewType0 {}
        err = dec.decode(ns)
        if err != nil {
            t.common.fatalf("%d: NewType0 decode error: %s", i, err)
        }
        if ns.s != str {
            t.common.fatalf("%d: expected %q got %q", i, str, ns.s)
        }
    }
}

export function test_ignore_recursive_type(mutable t: &testing::T) {
    let data: [byte] = [
        0x1d, 0xff, 0xd3, 0x02, 0x01, 0x01, 0x0e, 0x72, 0x65, 0x63, 0x75, 0x72, 0x73, 0x69, 0x76,
        0x65, 0x53, 0x6c, 0x69, 0x63, 0x65, 0x01, 0xff, 0xd4, 0x00, 0x01, 0xff, 0xd4, 0x00, 0x00,
        0x07, 0xff, 0xd4, 0x00, 0x02, 0x01, 0x00, 0x00
    ]
    let mutable dec = new_decoder(bytes::new_reader(data))
    let err = dec.decode(nil)
    if err != nil {
        t.common.fatal(err)
    }
}

// Another bug from golang-nuts, involving nested interfaces.
export struct Bug0Outer {
    export bug0_field: any,
}

export struct Bug0Inner {
    export a: integer,
}

export function test_nested_interfaces(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable e = new_encoder(&buf)
    let mutable d = new_decoder(&buf)
    register(&Bug0Outer {})
    register(&Bug0Inner {})
    let f = &Bug0Outer { bug0_field: &Bug0Outer { bug0_field: &Bug0Inner { a: 7 } } }
    let mutable v: any = f
    let mutable err = e.encode(&v)
    if err != nil {
        t.common.fatal("Encode:", err)
    }
    err = d.decode(&v)
    if err != nil {
        t.common.fatal("Decode:", err)
    }
    let (outer1, mutable ok) = try_as<&Bug0Outer>(v)
    if not ok {
        t.common.fatalf("v not Bug0Outer: %T", v)
    }
    let mutable outer2: &Bug0Outer = nil
    (outer2, ok) = try_as<&Bug0Outer>(outer1.bug0_field)
    if not ok {
        t.common.fatalf("v.Bug0Field not Bug0Outer: %T", outer1.bug0_field)
    }
    let mutable inner: &Bug0Inner = nil
    (inner, ok) = try_as<&Bug0Inner>(outer2.bug0_field)
    if not ok {
        t.common.fatalf("v.Bug0Field.Bug0Field not Bug0Inner: %T", outer2.bug0_field)
    }
    if inner.a != 7 {
        t.common.fatalf("final value %d; expected %d", inner.a, 7)
    }
}

export struct Bug1Elem {
    export name: string,
    export id: integer,
}

export type Bug1StructMap = {string: Bug1Elem}

export function test_map_bug1(mutable t: &testing::T) {
    let mutable in = Bug1StructMap::new()
    in["val1"] = Bug1Elem { name: "elem1", id: 1 }
    in["val2"] = Bug1Elem { name: "elem2", id: 2 }
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    let mutable err = enc.encode(in)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    let mutable dec = new_decoder(b)
    let mutable out = Bug1StructMap::new()
    err = dec.decode(&out)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if not maps::equal(in, out) {
        t.common.errorf("mismatch: %v %v", in, out)
    }
}

export function test_gob_map_interface_encode(mutable t: &testing::T) {
    let m = {
        "up": 0 as uintptr,
        "i0": [-1],
        "i1": [-1],
        "i2": [-1],
        "i3": [-1],
        "i4": [-1],
        "u0": [1],
        "u1": [1],
        "u2": [1],
        "u3": [1],
        "u4": [1],
        "f0": [1],
        "f1": [1],
        "c0": [complex(2, -2)],
        "c1": [complex(2, (-2) as float)],
        "us": [0],
        "bo": [false],
        "st": ["s"],
    }
    let mutable enc = new_encoder(&bytes::Buffer {})
    let err = enc.encode(m)
    if err != nil {
        t.common.errorf("encode map: %s", err)
    }
}

export function test_slice_reuses_memory(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    {
        let x = "abcd" as [byte]
        let mutable enc = new_encoder(buf)
        let mutable err = enc.encode(x)
        if err != nil {
            t.common.errorf("bytes: encode: %s", err)
        }
        let mutable y = "ABCDE" as [byte]
        let addr = &y[0]
        let mutable dec = new_decoder(buf)
        err = dec.decode(&y)
        if err != nil {
            t.common.fatal("bytes: decode:", err)
        }
        if not bytes::equal(x, y) {
            t.common.errorf("bytes: expected %q got %q\n", x, y)
        }
        if addr != &y[0] {
            t.common.errorf("bytes: unnecessary reallocation")
        }
    }
    {
        let x = "abcd" as [character]
        let mutable enc = new_encoder(buf)
        let mutable err = enc.encode(x)
        if err != nil {
            t.common.errorf("ints: encode: %s", err)
        }
        let mutable y = "ABCDE" as [character]
        let addr = &y[0]
        let mutable dec = new_decoder(buf)
        err = dec.decode(&y)
        if err != nil {
            t.common.fatal("ints: decode:", err)
        }
        if not slices::equal(x, y) {
            t.common.errorf("ints: expected %q got %q\n", x, y)
        }
        if addr != &y[0] {
            t.common.errorf("ints: unnecessary reallocation")
        }
    }
}

// Used to crash: negative count in recvMessage.
export function test_bad_count(mutable t: &testing::T) {
    let b: [byte] = [0xfb, 0xa5, 0x82, 0x2f, 0xca, 0x1]
    {
        let err = new_decoder(bytes::new_reader(b)).decode(nil)
        if err == nil {
            t.common.error("expected error from bad count")
        } else if err.error() != err_bad_count.error() {
            t.common.error("expected bad count error; got", err)
        }
    }
}

// Verify that sequential Decoders built on a single input will
// succeed if the input implements ReadByte and there is no
// type information in the stream.
export function test_sequential_decoder(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable enc = new_encoder(b)
    const COUNT = 10
    {
        let mutable i = 0
        while i < COUNT {
            let s = fmt::sprintf("%d", i)
            {
                let err = enc.encode(s)
                if err != nil {
                    t.common.error("encoder fail:", err)
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < COUNT {
            let mutable dec = new_decoder(b)
            let mutable s: string = ""
            {
                let err = dec.decode(&s)
                if err != nil {
                    t.common.fatal("decoder fail:", err)
                }
            }
            if s != fmt::sprintf("%d", i) {
                t.common.fatalf("decode expected %d got %s", i, s)
            }
            i += 1
        }
    }
}

// Should be able to have unrepresentable fields (chan, func, *chan etc.); we just ignore them.
export struct Bug2 {
    export a: integer,
    export c: Channel<integer>,
    export cp: &Channel<integer>,
    export f: () -> unit,
    export fpp: &&() -> unit,
}

export function test_chan_func_ignored(mutable t: &testing::T) {
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
    }
    let mutable fp = &f
    let b0 = Bug2 { a: 23, c: c, cp: &c, f: f, fpp: &fp }
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    {
        let err = enc.encode(b0)
        if err != nil {
            t.common.fatal("error encoding:", err)
        }
    }
    let mutable b1 = Bug2 {}
    let err = new_decoder(&buf).decode(&b1)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if b1.a != b0.a {
        t.common.fatalf("got %d want %d", b1.a, b0.a)
    }
    if b1.c != nil or b1.cp != nil or b1.f != nil or b1.fpp != nil {
        t.common.fatal("unexpected value for chan or func")
    }
}

export function test_slice_incompatibility(mutable t: &testing::T) {
    let in: [byte] = [1, 2, 3]
    let mutable out: [integer] = nil
    {
        let err = enc_and_dec(in, &out)
        if err == nil {
            t.common.error("expected compatibility error")
        }
    }
}

// Mutually recursive slices of structs caused problems.
export struct Bug3 {
    export num: integer,
    export children: [&Bug3],
}

export function test_gob_ptr_slices(mutable t: &testing::T) {
    let mutable in: [&Bug3] = [&Bug3 { 1, nil }, &Bug3 { 2, nil }]
    let b = &bytes::Buffer {}
    let mutable err = new_encoder(b).encode(&in)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    let mutable out: [&Bug3] = nil
    err = new_decoder(b).decode(&out)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if not reflect::deep_equal(in, out) {
        t.common.fatalf("got %v; wanted %v", out, in)
    }
}

// getDecEnginePtr cached engine for ut.base instead of ut.user so we passed
// a *map and then tried to reuse its engine to decode the inner map.
export function test_ptr_to_map_of_map(mutable t: &testing::T) {
    register(({string: any})::new())
    let mutable subdata = ({string: any})::new()
    subdata["bar"] = "baz"
    let mutable data = ({string: any})::new()
    data["foo"] = subdata
    let b = &bytes::Buffer {}
    let mutable err = new_encoder(b).encode(data)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    let mutable new_data: {string: any} = nil
    err = new_decoder(b).decode(&new_data)
    if err != nil {
        t.common.fatal("decode:", err)
    }
    if not reflect::deep_equal(data, new_data) {
        t.common.fatalf("expected %v got %v", data, new_data)
    }
}

// Test that untyped nils generate an error, not a panic.
// See Issue 16204.
export function test_catch_invalid_nil_value(mutable t: &testing::T) {
    let (encode_err, panic_err) = encode_and_recover(nil)
    if panic_err != nil {
        t.common.fatalf("panicErr=%v, should not panic encoding untyped nil", panic_err)
    }
    if encode_err == nil {
        t.common.errorf("got err=nil, want non-nil error when encoding untyped nil value")
    } else if not strings::contains(encode_err.error(), "nil value") {
        t.common.errorf("expected 'nil value' error; got err=%v", encode_err)
    }
}

// A top-level nil pointer generates a panic with a helpful string-valued message.
export function test_top_level_nil_pointer(mutable t: &testing::T) {
    let ip: &integer = nil
    let (encode_err, panic_err) = encode_and_recover(ip)
    if encode_err != nil {
        t.common.fatal("error in encode:", encode_err)
    }
    if panic_err == nil {
        t.common.fatal("top-level nil pointer did not panic")
    }
    let err_msg = panic_err.error()
    if not strings::contains(err_msg, "nil pointer") {
        t.common.fatal("expected nil pointer error, got:", err_msg)
    }
}

function encode_and_recover(value: any) -> (Error, Error) {
    let mutable encode_err: Error = nil
    let mutable panic_err: Error = nil
    defer function() {
        let e = recover()
        if e != nil {
            when e is {
                Error as err => {
                    panic_err = err
                }
                _ => {
                    panic_err = fmt::errorf("%v", err)
                }
            }
        }
    }()
    encode_err = new_encoder(io::discard).encode(value)
    return (encode_err, panic_err)
}

export function test_nil_pointer_panics(mutable t: &testing::T) {
    let nil_string_ptr: &string = nil
    let mutable int_map = ({integer: integer})::new()
    let int_map_ptr = &int_map
    let nil_int_map_ptr: &{integer: integer} = nil
    let zero: integer = 0
    let nil_bool_channel: Channel<boolean> = nil
    let nil_bool_channel_ptr: &Channel<boolean> = nil
    let nil_string_slice: [string] = nil
    let string_slice = ([string])::with_length(1)
    let nil_string_slice_ptr: &[string] = nil
    let test_cases: [struct { value: any, must_panic: boolean }] = [
        struct { value: any, must_panic: boolean } { value: nil_string_ptr, must_panic: true },
        struct { value: any, must_panic: boolean } { value: int_map, must_panic: false },
        struct { value: any, must_panic: boolean } { value: int_map_ptr, must_panic: false },
        struct { value: any, must_panic: boolean } { value: nil_int_map_ptr, must_panic: true },
        struct { value: any, must_panic: boolean } { value: zero, must_panic: false },
        struct { value: any, must_panic: boolean } { value: nil_string_slice, must_panic: false },
        struct { value: any, must_panic: boolean } { value: string_slice, must_panic: false },
        struct { value: any, must_panic: boolean } { value: nil_string_slice_ptr, must_panic: true },
        struct { value: any, must_panic: boolean } { value: nil_bool_channel, must_panic: false },
        struct { value: any, must_panic: boolean } { value: nil_bool_channel_ptr, must_panic: true }
    ]
    for tt in test_cases {
        let (_, panic_err) = encode_and_recover(tt.value)
        if tt.must_panic {
            if panic_err == nil {
                t.common.errorf("expected panic with input %#v, did not panic", tt.value)
            }
            continue
        }
        if panic_err != nil {
            t.common.fatalf("expected no panic with input %#v, got panic=%v", tt.value, panic_err)
        }
    }
}

export function test_nil_pointer_inside_interface(mutable t: &testing::T) {
    let ip: &integer = nil
    let si = struct { export i: any } { i: ip }
    let buf = &bytes::Buffer {}
    let err = new_encoder(buf).encode(si)
    if err == nil {
        t.common.fatal("expected error, got none")
    }
    let err_msg = err.error()
    if not strings::contains(err_msg, "nil pointer") or not strings::contains(err_msg, "interface") {
        t.common.fatal("expected error about nil pointer and interface, got:", err_msg)
    }
}

export struct Bug4Public {
    export name: string,
    export secret: Bug4Secret,
}

export struct Bug4Secret {
    a: integer,
}

// Test that a failed compilation doesn't leave around an executable encoder.
// Issue 3723.
export function test_multiple_encodings_of_bad_type(mutable t: &testing::T) {
    let x = Bug4Public { name: "name", secret: Bug4Secret { a: 1 } }
    let mutable buf = &bytes::Buffer {}
    let mutable enc = new_encoder(buf)
    let mutable err = enc.encode(x)
    if err == nil {
        t.common.fatal("first encoding: expected error")
    }
    buf.reset()
    enc = new_encoder(buf)
    err = enc.encode(x)
    if err == nil {
        t.common.fatal("second encoding: expected error")
    }
    if not strings::contains(err.error(), "no exported fields") {
        t.common.errorf("expected error about no exported fields; got %v", err)
    }
}

export struct Z {}

export function test29_element_slice(mutable t: &testing::T) {
    register(Z {})
    let mutable src = ([any])::with_length(100)
    for i in 0..<src.length() {
        src[i] = Z {}
    }
    let buf = &bytes::Buffer {}
    let mutable err = new_encoder(buf).encode(src)
    if err != nil {
        t.common.fatalf("encode: %v", err)
        return
    }
    let mutable dst: [any] = nil
    err = new_decoder(buf).decode(&dst)
    if err != nil {
        t.common.errorf("decode: %v", err)
        return
    }
}

// Don't crash, just give error when allocating a huge slice.
// Issue 8084.
export function test_error_for_huge_slice(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable slice = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    let mutable err = new_encoder(buf).encode(slice)
    if err != nil {
        t.common.fatal("encode:", err)
    }
    buf.bytes()[buf.len() - slice.length() - 1] = 0xfa
    err = new_decoder(buf).decode(&slice)
    if err == nil {
        t.common.fatal("decode: no error")
    }
    if not strings::contains(err.error(), "slice too big") {
        t.common.fatalf("decode: expected slice too big error, got %s", err.error())
    }
}

struct BadDataTest {
    input: string,
    error: string,
    data: any,
}

let bad_data_tests: [BadDataTest] = [
    BadDataTest { input: "", error: "EOF", data: nil },
    BadDataTest { input: "7F6869", error: "unexpected EOF", data: nil },
    BadDataTest { input: "036e6f77206973207468652074696d6520666f7220616c6c20676f6f64206d656e", error: "unknown type id", data: &ET2 {} },
    BadDataTest { input: "0424666f6f", error: "field numbers out of bounds", data: &ET2 {} },
    BadDataTest { input: "05100028557b02027f8302", error: "interface encoding", data: nil },
    BadDataTest { input: "130a00fb5dad0bf8ff020263e70002fa28020202a89859", error: "slice length too large", data: nil },
    BadDataTest { input: "0f1000fb285d003316020735ff023a65c5", error: "interface encoding", data: nil },
    BadDataTest { input: "03fffb0616fffc00f902ff02ff03bf005d02885802a311a8120228022c028ee7", error: "GobDecoder", data: nil },
    BadDataTest { input: "10fe010f020102fe01100001fe010e000016fe010d030102fe010e00010101015801fe01100000000bfe011000f85555555555555555", error: "exceeds input size", data: nil }
]

// test_bad_data tests that various problems caused by malformed input
// are caught as errors and do not cause panics.
export function test_bad_data(mutable t: &testing::T) {
    for (i, test) in bad_data_tests {
        let (data, mutable err) = hex::decode_string(test.input)
        if err != nil {
            t.common.fatalf("#%d: hex error: %s", i, err)
        }
        let mutable d = new_decoder(bytes::new_reader(data))
        err = d.decode(test.data)
        if err == nil {
            t.common.errorf("decode: no error")
            continue
        }
        if not strings::contains(err.error(), test.error) {
            t.common.errorf("#%d: decode: expected %q error, got %s", i, test.error, err.error())
        }
    }
}

export function test_decode_error_multiple_types(mutable t: &testing::T) {
    struct Test {
        export a: string,
        export b: integer,
    }
    let mutable b = bytes::Buffer {}
    new_encoder(&b).encode(Test { a: "one", b: 1 })
    let mutable result = Test {}
    let mutable result2 = Test {}
    let mutable dec = new_decoder(&b)
    let mutable err = dec.decode(&result)
    if err != nil {
        t.common.errorf("decode: unexpected error %v", err)
    }
    b.reset()
    new_encoder(&b).encode(Test { a: "two", b: 2 })
    err = dec.decode(&result2)
    if err == nil {
        t.common.errorf("decode: expected duplicate type error, got nil")
    } else if not strings::contains(err.error(), "duplicate type") {
        t.common.errorf("decode: expected duplicate type error, got %s", err.error())
    }
}

// Issue 24075
export function test_marshal_float_map(mutable t: &testing::T) {
    let nan1 = math::nan()
    let nan2 = math::float64frombits(math::float64bits(nan1) ^ 1)
    let in = { nan1: "a", nan1: "b", nan2: "c" }
    let mutable b = bytes::Buffer {}
    let mutable enc = new_encoder(&b)
    {
        let err = enc.encode(in)
        if err != nil {
            t.common.errorf("Encode : %v", err)
        }
    }
    let mutable out = ({float: string})::new()
    let mutable dec = new_decoder(&b)
    {
        let err = dec.decode(&out)
        if err != nil {
            t.common.fatalf("Decode : %v", err)
        }
    }
    struct MapEntry {
        key_bits: uint64,
        value: string,
    }
    let read_map = function(m: {float: string}) -> [MapEntry] {
        let mutable entries: [MapEntry] = nil
        for (k, v) in m {
            entries = entries.appending(MapEntry { key_bits: math::float64bits(k), value: v })
        }
        slices::sort_func(entries, function(a: MapEntry, b: MapEntry) -> integer {
            let r = cmp::compare(a.key_bits, b.key_bits)
            if r != 0 {
                return r
            }
            return cmp::compare(a.value, b.value)
        })
        return entries
    }
    let got = read_map(out)
    let want = read_map(in)
    if not slices::equal(got, want) {
        t.common.fatalf("\nEncode: %v\nDecode: %v", want, got)
    }
}

export function test_decode_partial(mutable t: &testing::T) {
    struct T {
        export x: [integer],
        export y: string,
    }
    let mutable buf = bytes::Buffer {}
    let mutable t1 = T { x: [1, 2, 3], y: "foo" }
    let mutable t2 = T { x: [4, 5, 6], y: "bar" }
    let mutable enc = new_encoder(&buf)
    let t1start = 0
    {
        let err = enc.encode(&t1)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let t2start = buf.len()
    {
        let err = enc.encode(&t2)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let data = buf.bytes()
    {
        let mutable i = 0
        while i <= data.length() {
            let bufr = bytes::new_reader(data[..<i])
            let mutable t1b = T {}
            let mutable t2b = T {}
            let mutable dec = new_decoder(bufr)
            let mutable err: Error = nil
            err = dec.decode(&t1b)
            if err == nil {
                err = dec.decode(&t2b)
            }
            when i is {
                t1start | t2start => {
                    if err != io::eof {
                        t.common.errorf("%d/%d: expected io.EOF: %v", i, data.length(), err)
                    }
                }
                data.length() => {
                    if err != nil {
                        t.common.errorf("%d/%d: unexpected error: %v", i, data.length(), err)
                    }
                    if not reflect::deep_equal(t1b, t1) {
                        t.common.fatalf("t1 value mismatch: got %v, want %v", t1b, t1)
                    }
                    if not reflect::deep_equal(t2b, t2) {
                        t.common.fatalf("t2 value mismatch: got %v, want %v", t2b, t2)
                    }
                }
                _ => {
                    if err != io::err_unexpected_eof {
                        t.common.errorf("%d/%d: expected io.ErrUnexpectedEOF: %v", i, data.length(), err)
                    }
                }
            }
            i += 1
        }
    }
}

export function test_decoder_overflow(mutable t: &testing::T) {
    let mutable dec = new_decoder(bytes::new_reader([
        0x12, 0xff, 0xff, 0x2, 0x2, 0x20, 0x0, 0xf8, 0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
        0xff, 0xff, 0xff, 0xff, 0x20, 0x20, 0x20, 0x20, 0x20
    ]))
    let r: any = nil
    let err = dec.decode(r)
    if err == nil {
        t.common.fatalf("expected an error")
    }
}

// Issue 79756.
export function test_large_map(mutable t: &testing::T) {
    t.parallel()
    type Array = [byte; 8192]
    const ENTRIES = 2500
    let mutable m = ({int16: Array})::with_capacity(ENTRIES)
    for i in 0..<ENTRIES {
        m[i as int16] = Array::zero()
    }
    let mutable b = bytes::Buffer {}
    let mutable enc = new_encoder(&b)
    {
        let err = enc.encode(m)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable dec = new_decoder(&b)
    m = nil
    {
        let err = dec.decode(&m)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if m.length() != ENTRIES {
        t.common.errorf("got %d entries, want %d", m.length(), ENTRIES)
    }
}

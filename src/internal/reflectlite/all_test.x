// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/reflectlite/all_test.go
module reflectlite_test

import encoding.base64
import fmt
import internal.abi
import internal.reflectlite as .
import math
import reflect
import runtime
import testing
import unsafe

//go:linkname to_value internal/reflectlite.ToValue
export function to_value(v: Value) -> reflect::Value {
    return reflect::value_of(to_interface(v))
}

//go:linkname type_string internal/reflectlite.TypeString
export function type_string(t: Type) -> string {
    return fmt::sprintf("%T", to_interface(zero(t)))
}

type IntegerValue = integer

export struct T {
    a: integer,
    b: float,
    c: string,
    d: &integer,
}

struct Pair {
    i: any,
    s: string,
}

function assert(mutable t: &testing::T, s: string, want: string) {
    t.helper()
    if s != want {
        t.errorf("have %#q want %#q", s, want)
    }
}

//go:linkname type_tests internal/reflectlite.typeTests
let type_tests: [Pair] = [
    Pair { i: struct { x: integer } {}, s: "int" },
    Pair { i: struct { x: int8 } {}, s: "int8" },
    Pair { i: struct { x: int16 } {}, s: "int16" },
    Pair { i: struct { x: int32 } {}, s: "int32" },
    Pair { i: struct { x: int64 } {}, s: "int64" },
    Pair { i: struct { x: uint } {}, s: "uint" },
    Pair { i: struct { x: uint8 } {}, s: "uint8" },
    Pair { i: struct { x: uint16 } {}, s: "uint16" },
    Pair { i: struct { x: uint32 } {}, s: "uint32" },
    Pair { i: struct { x: uint64 } {}, s: "uint64" },
    Pair { i: struct { x: float32 } {}, s: "float32" },
    Pair { i: struct { x: float } {}, s: "float64" },
    Pair { i: struct { x: int8 } {}, s: "int8" },
    Pair { i: struct { x: &&int8 } {}, s: "**int8" },
    Pair { i: struct { x: &&IntegerValue } {}, s: "**reflectlite_test.integer" },
    Pair { i: struct { x: [int32; 32] } {}, s: "[32]int32" },
    Pair { i: struct { x: [int8] } {}, s: "[]int8" },
    Pair { i: struct { x: {string: int32} } {}, s: "map[string]int32" },
    Pair { i: struct { x: Channel<string> } {}, s: "chan<- string" },
    Pair { i: struct { x: struct { c: Channel<&int32>, d: float32 } } {}, s: "struct { c chan *int32; d float32 }" },
    Pair { i: struct { x: (int8, int32) -> unit } {}, s: "func(int8, int32)" },
    Pair { i: struct { x: struct { c: (Channel<&IntegerValue>, &int8) -> unit } } {}, s: "struct { c func(chan *reflectlite_test.integer, *int8) }" },
    Pair { i: struct { x: struct { a: int8, b: int32 } } {}, s: "struct { a int8; b int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int32 } } {}, s: "struct { a int8; b int8; c int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int8, d: int32 } } {}, s: "struct { a int8; b int8; c int8; d int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int8, d: int8, e: int32 } } {}, s: "struct { a int8; b int8; c int8; d int8; e int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int8, d: int8, e: int8, f: int32 } } {}, s: "struct { a int8; b int8; c int8; d int8; e int8; f int32 }" },
    Pair { i: struct { x: struct { a: int8 } } {}, s: "struct { a int8 \"reflect:\\\"hi there\\\"\" }" },
    Pair { i: struct { x: struct { a: int8 } } {}, s: "struct { a int8 \"reflect:\\\"hi \\\\x00there\\\\t\\\\n\\\\\\\"\\\\\\\\\\\"\" }" },
    Pair { i: struct { x: struct { f: ([integer]) -> unit } } {}, s: "struct { f func(...int) }" },
    Pair { i: struct { x: struct { int32: int32, int64: int64 } } {}, s: "struct { int32; int64 }" }
]

//go:linkname value_tests internal/reflectlite.valueTests
let value_tests: [Pair] = [
    Pair { i: &integer::zero(), s: "132" }, Pair { i: &int8::zero(), s: "8" },
    Pair { i: &int16::zero(), s: "16" }, Pair { i: &int32::zero(), s: "32" },
    Pair { i: &int64::zero(), s: "64" }, Pair { i: &uint::zero(), s: "132" },
    Pair { i: &uint8::zero(), s: "8" }, Pair { i: &uint16::zero(), s: "16" },
    Pair { i: &uint32::zero(), s: "32" }, Pair { i: &uint64::zero(), s: "64" },
    Pair { i: &float32::zero(), s: "256.25" }, Pair { i: &float::zero(), s: "512.125" },
    Pair { i: &complex32::zero(), s: "532.125+10i" },
    Pair { i: &complex64::zero(), s: "564.25+1i" },
    Pair { i: &string::zero(), s: "stringy cheese" }, Pair { i: &boolean::zero(), s: "true" },
    Pair { i: &(&int8)::zero(), s: "*int8(0)" }, Pair { i: &(&&int8)::zero(), s: "**int8(0)" },
    Pair { i: &([int32; 5])::zero(), s: "[5]int32{0, 0, 0, 0, 0}" },
    Pair { i: &(&&IntegerValue)::zero(), s: "**reflectlite_test.integer(0)" },
    Pair { i: &({string: int32})::zero(), s: "map[string]int32{<can't iterate on maps>}" },
    Pair { i: &Channel<string>::zero(), s: "chan<- string" },
    Pair { i: &((int8, int32) -> unit)::zero(), s: "func(int8, int32)(arg)" },
    Pair { i: &struct { c: Channel<&int32>, d: float32 } {}, s: "struct { c chan *int32; d float32 }{chan *int32, 0}" },
    Pair { i: &struct { c: (Channel<&IntegerValue>, &int8) -> unit } {}, s: "struct { c func(chan *reflectlite_test.integer, *int8) }{func(chan *reflectlite_test.integer, *int8)(arg)}" },
    Pair { i: &struct { a: int8, b: int32 } {}, s: "struct { a int8; b int32 }{0, 0}" },
    Pair { i: &struct { a: int8, b: int8, c: int32 } {}, s: "struct { a int8; b int8; c int32 }{0, 0, 0}" }
]

//go:linkname test_type internal/reflectlite.testType
function test_type(mutable t: &testing::T, i: integer, typ: Type, want: string) {
    let s = type_string(typ)
    if s != want {
        t.errorf("#%d: have %#q, want %#q", i, s, want)
    }
}

//go:linkname test_reflect_type internal/reflectlite.testReflectType
function test_reflect_type(mutable t: &testing::T, i: integer, typ: Type, want: string) {
    let s = type_string(typ)
    if s != want {
        t.errorf("#%d: have %#q, want %#q", i, s, want)
    }
}

//go:linkname test_types internal/reflectlite.TestTypes
export function test_types(t: &testing::T) {
    for (i, tt) in type_tests {
        test_reflect_type(t, i, field(value_of(tt.i), 0).type(), tt.s)
    }
}

//go:linkname test_set_value internal/reflectlite.TestSetValue
export function test_set_value(mutable t: &testing::T) {
    for (i, tt) in value_tests {
        let v = value_of(tt.i).elem()
        when v.kind() is {
            abi::INT => {
                v.set(value_of(132 as integer))
            }
            abi::INT8 => {
                v.set(value_of(8 as int8))
            }
            abi::INT16 => {
                v.set(value_of(16 as int16))
            }
            abi::INT32 => {
                v.set(value_of(32 as int32))
            }
            abi::INT64 => {
                v.set(value_of(64 as int64))
            }
            abi::UINT => {
                v.set(value_of(132 as uint))
            }
            abi::UINT8 => {
                v.set(value_of(8 as uint8))
            }
            abi::UINT16 => {
                v.set(value_of(16 as uint16))
            }
            abi::UINT32 => {
                v.set(value_of(32 as uint32))
            }
            abi::UINT64 => {
                v.set(value_of(64 as uint64))
            }
            abi::FLOAT32 => {
                v.set(value_of(256.25 as float32))
            }
            abi::FLOAT64 => {
                v.set(value_of(512.125))
            }
            abi::COMPLEX64 => {
                v.set(value_of((532.125 + 10i) as complex32))
            }
            abi::COMPLEX128 => {
                v.set(value_of((564.25 + 1i) as complex64))
            }
            abi::STRING => {
                v.set(value_of("stringy cheese"))
            }
            abi::BOOL => {
                v.set(value_of(true))
            }
        }
        let s = value_to_string(v)
        if s != tt.s {
            t.errorf("#%d: have %#q, want %#q", i, s, tt.s)
        }
    }
}

//go:linkname test_can_set_field internal/reflectlite.TestCanSetField
export function test_can_set_field(mutable t: &testing::T) {
    struct Embed {
        x: integer,
        export x: integer,
    }
    struct Embed_1 {
        x: integer,
        export x: integer,
    }
    struct S1 {
        export embed: Embed,
        x: integer,
        export x: integer,
    }
    struct S2 {
        export embed: &Embed,
        x: integer,
        export x: integer,
    }
    struct S3 {
        export embed: Embed_1,
        x: integer,
        export x: integer,
    }
    struct S4 {
        export embed: &Embed_1,
        x: integer,
        export x: integer,
    }
    struct TestCase {
        index: [integer],
        can_set: boolean,
    }
    let tests: [struct { val: Value, cases: [TestCase] }] = [struct { val: reflectlite::Value, cases: [TestCase] } { val: value_of(&S1 {}), cases: [
        TestCase { index: [0], can_set: false }, TestCase { index: [0, 0], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }, struct { val: reflectlite::Value, cases: [TestCase] } { val: value_of(&S2 { embed: &Embed {} }), cases: [
        TestCase { index: [0], can_set: false }, TestCase { index: [0, 0], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }, struct { val: reflectlite::Value, cases: [TestCase] } { val: value_of(&S3 {}), cases: [
        TestCase { index: [0], can_set: true }, TestCase { index: [0, 0], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }, struct { val: reflectlite::Value, cases: [TestCase] } { val: value_of(&S4 { embed: &Embed_1 {} }), cases: [
        TestCase { index: [0], can_set: true }, TestCase { index: [0, 0], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }]
    for tt in tests {
        t.run(tt.val.type().name(), function(mutable t: &testing::T) {
            for tc in tt.cases {
                let mutable f = tt.val
                for i in tc.index {
                    if f.kind() == PTR {
                        f = f.elem()
                    }
                    f = field(f, i)
                }
                {
                    let got = f.can_set()
                    if got != tc.can_set {
                        t.errorf("CanSet() = %v, want %v", got, tc.can_set)
                    }
                }
            }
        })
    }
}

//go:linkname i internal/reflectlite._i
let mutable i = 7

//go:linkname value_to_string_tests internal/reflectlite.valueToStringTests
let value_to_string_tests: [Pair] = [
    Pair { i: 123, s: "123" }, Pair { i: 123.5, s: "123.5" },
    Pair { i: 123 as byte, s: "123" }, Pair { i: "abc", s: "abc" },
    Pair { i: T { a: 123, b: 456.75, c: "hello", d: &i }, s: "reflectlite_test.T{123, 456.75, hello, *int(&7)}" },
    Pair { i: &Channel<&T>::zero(), s: "*chan *reflectlite_test.T(&chan *reflectlite_test.T)" },
    Pair { i: ([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, s: "[10]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}" },
    Pair { i: &([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, s: "*[10]int(&[10]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10})" },
    Pair { i: ([integer]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, s: "[]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}" },
    Pair { i: &[1, 2, 3, 4, 5, 6, 7, 8, 9, 10], s: "*[]int(&[]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10})" }
]

//go:linkname test_value_to_string internal/reflectlite.TestValueToString
export function test_value_to_string(mutable t: &testing::T) {
    for (i, test) in value_to_string_tests {
        let s = value_to_string(value_of(test.i))
        if s != test.s {
            t.errorf("#%d: have %#q, want %#q", i, s, test.s)
        }
    }
}

//go:linkname test_ptr_set_nil internal/reflectlite.TestPtrSetNil
export function test_ptr_set_nil(mutable t: &testing::T) {
    let mutable i: int32 = 1234
    let mutable ip = &i
    let vip = value_of(&ip)
    vip.elem().set(zero(vip.elem().type()))
    if ip != nil {
        t.errorf("got non-nil (%d), want nil", *ip)
    }
}

//go:linkname test_map_set_nil internal/reflectlite.TestMapSetNil
export function test_map_set_nil(mutable t: &testing::T) {
    let mutable m = ({string: integer})::new()
    let vm = value_of(&m)
    vm.elem().set(zero(vm.elem().type()))
    if m != nil {
        t.errorf("got non-nil (%p), want nil", m)
    }
}

//go:linkname test_all internal/reflectlite.TestAll
export function test_all(t: &testing::T) {
    test_type(t, 1, type_of(0 as int8), "int8")
    test_type(t, 2, type_of(nil as &int8).elem(), "int8")
    let typ = type_of(nil as &struct { c: Channel<&int32>, d: float32 })
    test_type(t, 3, typ, "*struct { c chan *int32; d float32 }")
    let etyp = typ.elem()
    test_type(t, 4, etyp, "struct { c chan *int32; d float32 }")
}

//go:linkname test_interface_value internal/reflectlite.TestInterfaceValue
export function test_interface_value(mutable t: &testing::T) {
    let mutable inter = struct { export e: any } {}
    inter.e = 123.456
    let v1 = value_of(&inter)
    let v2 = field(v1.elem(), 0)
    let v3 = v2.elem()
    assert(t, type_string(v3.type()), "float64")
    let i3 = to_interface(v2)
    {
        let (_, ok) = try_as<float>(i3)
        if not ok {
            t.error("v2.Interface() did not return float64, got ", type_of(i3))
        }
    }
}

//go:linkname test_function_value internal/reflectlite.TestFunctionValue
export function test_function_value(mutable t: &testing::T) {
    let x: any = function() {
    }
    let v = value_of(x)
    if fmt::sprint(to_interface(v)) != fmt::sprint(x) {
        t.fatalf("TestFunction returned wrong pointer")
    }
    assert(t, type_string(v.type()), "func()")
}

//go:linkname append_tests internal/reflectlite.appendTests
let append_tests: [struct { orig: [integer], extra: [integer] }] = [struct { orig: [integer], extra: [integer] } { orig: ([integer])::with_length_and_capacity(2, 4), extra: [22] }, struct { orig: [integer], extra: [integer] } { orig: ([integer])::with_length_and_capacity(2, 4), extra: [22, 33, 44] }]

//go:linkname same_ints internal/reflectlite.sameInts
function same_ints(x: [integer], y: [integer]) -> boolean {
    if x.length() != y.length() {
        return false
    }
    for (i, xx) in x {
        if xx != y[i] {
            return false
        }
    }
    return true
}

//go:linkname test_big_unnamed_struct internal/reflectlite.TestBigUnnamedStruct
export function test_big_unnamed_struct(mutable t: &testing::T) {
    let b = struct { a: int64, b: int64, c: int64, d: int64 } { a: 1, b: 2, c: 3, d: 4 }
    let v = value_of(b)
    let b1 = assert_as<struct { a: int64, b: int64, c: int64, d: int64 }>(to_interface(v))
    if b1.a != b.a or b1.b != b.b or b1.c != b.c or b1.d != b.d {
        t.errorf("ValueOf(%v).Interface().(*Big) = %v", b, b1)
    }
}

struct Big {
    a: int64,
    b: int64,
    c: int64,
    d: int64,
    e: int64,
}

//go:linkname test_big_struct internal/reflectlite.TestBigStruct
export function test_big_struct(mutable t: &testing::T) {
    let b = Big { a: 1, b: 2, c: 3, d: 4, e: 5 }
    let v = value_of(b)
    let b1 = assert_as<Big>(to_interface(v))
    if b1.a != b.a or b1.b != b.b or b1.c != b.c or b1.d != b.d or b1.e != b.e {
        t.errorf("ValueOf(%v).Interface().(big) = %v", b, b1)
    }
}

export struct Basic {
    x: integer,
    y: float32,
}

export type NotBasic = Basic

export struct DeepEqualTest {
    a: any,
    b: any,
    eq: boolean,
}

let mutable fn1: () -> unit

let mutable fn2: () -> unit

let fn3 = function() {
    fn1()
}

struct Self {}

export type Loop = &Loop

export type Loopy = any

let mutable loop1: Loop

let mutable loop2: Loop

let mutable loopy1: Loopy

let mutable loopy2: Loopy

function init() {
    loop1 = &loop2
    loop2 = &loop1
    loopy1 = &loopy2
    loopy2 = &loopy1
}

//go:linkname type_of_tests internal/reflectlite.typeOfTests
let type_of_tests: [DeepEqualTest] = [
    DeepEqualTest { a: nil, b: nil, eq: true }, DeepEqualTest { a: 1, b: 1, eq: true },
    DeepEqualTest { a: 1 as int32, b: 1 as int32, eq: true },
    DeepEqualTest { a: 0.5, b: 0.5, eq: true },
    DeepEqualTest { a: 0.5 as float32, b: 0.5 as float32, eq: true },
    DeepEqualTest { a: "hello", b: "hello", eq: true },
    DeepEqualTest { a: ([integer])::with_length(10), b: ([integer])::with_length(10), eq: true },
    DeepEqualTest { a: &([integer; 3]) { 1, 2, 3 }, b: &([integer; 3]) { 1, 2, 3 }, eq: true },
    DeepEqualTest { a: Basic { x: 1, y: 0.5 }, b: Basic { x: 1, y: 0.5 }, eq: true },
    DeepEqualTest { a: nil as Error, b: nil as Error, eq: true },
    DeepEqualTest { a: { 1: "one", 2: "two" }, b: { 2: "two", 1: "one" }, eq: true },
    DeepEqualTest { a: fn1, b: fn2, eq: true }, DeepEqualTest { a: 1, b: 2, eq: false },
    DeepEqualTest { a: 1 as int32, b: 2 as int32, eq: false },
    DeepEqualTest { a: 0.5, b: 0.6, eq: false },
    DeepEqualTest { a: 0.5 as float32, b: 0.6 as float32, eq: false },
    DeepEqualTest { a: "hello", b: "hey", eq: false },
    DeepEqualTest { a: ([integer])::with_length(10), b: ([integer])::with_length(11), eq: false },
    DeepEqualTest { a: &([integer; 3]) { 1, 2, 3 }, b: &([integer; 3]) { 1, 2, 4 }, eq: false },
    DeepEqualTest { a: Basic { x: 1, y: 0.5 }, b: Basic { x: 1, y: 0.6 }, eq: false },
    DeepEqualTest { a: Basic { x: 1, y: 0 }, b: Basic { x: 2, y: 0 }, eq: false },
    DeepEqualTest { a: { 1: "one", 3: "two" }, b: { 2: "two", 1: "one" }, eq: false },
    DeepEqualTest { a: { 1: "one", 2: "txo" }, b: { 2: "two", 1: "one" }, eq: false },
    DeepEqualTest { a: { 1: "one" }, b: { 2: "two", 1: "one" }, eq: false },
    DeepEqualTest { a: { 2: "two", 1: "one" }, b: { 1: "one" }, eq: false },
    DeepEqualTest { a: nil, b: 1, eq: false }, DeepEqualTest { a: 1, b: nil, eq: false },
    DeepEqualTest { a: fn1, b: fn3, eq: false }, DeepEqualTest { a: fn3, b: fn3, eq: false },
    DeepEqualTest { a: ([[integer]]) { [1] }, b: ([[integer]]) { [2] }, eq: false },
    DeepEqualTest { a: math::nan(), b: math::nan(), eq: false },
    DeepEqualTest { a: &([float; 1]) { math::nan() }, b: &([float; 1]) { math::nan() }, eq: false },
    DeepEqualTest { a: &([float; 1]) { math::nan() }, b: Self {}, eq: true },
    DeepEqualTest { a: ([float]) { math::nan() }, b: ([float]) { math::nan() }, eq: false },
    DeepEqualTest { a: ([float]) { math::nan() }, b: Self {}, eq: true },
    DeepEqualTest { a: { math::nan(): 1 }, b: { 1: 2 }, eq: false },
    DeepEqualTest { a: { math::nan(): 1 }, b: Self {}, eq: true },
    DeepEqualTest { a: nil as [integer], b: nil as [integer], eq: false },
    DeepEqualTest { a: nil as [integer], b: nil as [integer], eq: true },
    DeepEqualTest { a: nil as [integer], b: nil as [integer], eq: true },
    DeepEqualTest { a: ({integer: integer})::new(), b: nil as {integer: integer}, eq: false },
    DeepEqualTest { a: ({integer: integer})::new(), b: ({integer: integer})::new(), eq: true },
    DeepEqualTest { a: nil as {integer: integer}, b: nil as {integer: integer}, eq: true },
    DeepEqualTest { a: 1, b: 1.0, eq: false },
    DeepEqualTest { a: 1 as int32, b: 1 as int64, eq: false },
    DeepEqualTest { a: 0.5, b: "hello", eq: false },
    DeepEqualTest { a: ([integer]) { 1, 2, 3 }, b: ([integer; 3]) { 1, 2, 3 }, eq: false },
    DeepEqualTest { a: &([any; 3]) { 1, 2, 4 }, b: &([any; 3]) { 1, 2, "s" }, eq: false },
    DeepEqualTest { a: Basic { x: 1, y: 0.5 }, b: NotBasic { x: 1, y: 0.5 }, eq: false },
    DeepEqualTest { a: { 1: "one", 2: "two" }, b: { 2: "two", 1: "one" }, eq: false },
    DeepEqualTest { a: &loop1, b: &loop1, eq: true },
    DeepEqualTest { a: &loop1, b: &loop2, eq: true },
    DeepEqualTest { a: &loopy1, b: &loopy1, eq: true },
    DeepEqualTest { a: &loopy1, b: &loopy2, eq: true }
]

//go:linkname test_type_of internal/reflectlite.TestTypeOf
export function test_type_of(mutable t: &testing::T) {
    {
        let typ = type_of(nil)
        if typ != nil {
            t.errorf("expected nil type for nil value; got %v", typ)
        }
    }
    for test in type_of_tests {
        let v = value_of(test.a)
        if not v.is_valid() {
            continue
        }
        let typ = type_of(test.a)
        if typ != v.type() {
            t.errorf("TypeOf(%v) = %v, but ValueOf(%v).Type() = %v", test.a, typ, test.a, v.type())
        }
    }
}

//go:linkname nil_val internal/reflectlite.Nil
export function nil_val(a: any, mutable t: &testing::T) {
    let n = field(value_of(a), 0)
    if not n.is_nil() {
        t.errorf("%v should be nil", a)
    }
}

//go:linkname not_nil internal/reflectlite.NotNil
export function not_nil(a: any, mutable t: &testing::T) {
    let n = field(value_of(a), 0)
    if n.is_nil() {
        t.errorf("value of type %v should not be nil", type_string(value_of(a).type()))
    }
}

//go:linkname test_is_nil internal/reflectlite.TestIsNil
export function test_is_nil(t: &testing::T) {
    let do_nil: [any] = [
        struct { x: &integer } {}, struct { x: any } {}, struct { x: {string: integer} } {},
        struct { x: () -> boolean } {}, struct { x: Channel<integer> } {},
        struct { x: [string] } {}, struct { x: unsafe::Pointer } {}
    ]
    for ts in do_nil {
        let ty = t_field(type_of(ts), 0)
        let v = zero(ty)
        v.is_nil()
    }
    let mutable pi = struct { x: &integer } {}
    nil_val(pi, t)
    pi.x = &integer::zero()
    not_nil(pi, t)
    let mutable si = struct { x: [integer] } {}
    nil_val(si, t)
    si.x = ([integer])::with_length(10)
    not_nil(si, t)
    let mutable ci = struct { x: Channel<integer> } {}
    nil_val(ci, t)
    ci.x = Channel<integer>::new()
    not_nil(ci, t)
    let mutable mi = struct { x: {integer: integer} } {}
    nil_val(mi, t)
    mi.x = ({integer: integer})::new()
    not_nil(mi, t)
    let mutable ii = struct { x: any } {}
    nil_val(ii, t)
    ii.x = 2
    not_nil(ii, t)
    let mutable fi = struct { x: (&testing::T) -> unit } {}
    nil_val(fi, t)
    fi.x = test_is_nil
    not_nil(fi, t)
}

//go:linkname indirect internal/reflectlite.Indirect
// indirect returns the value that v points to.
// If v is a nil pointer, Indirect returns a zero Value.
// If v is not a pointer, Indirect returns v.
export function indirect(v: Value) -> Value {
    if v.kind() != PTR {
        return v
    }
    return v.elem()
}

//go:linkname test_nil_ptr_value_sub internal/reflectlite.TestNilPtrValueSub
export function test_nil_ptr_value_sub(mutable t: &testing::T) {
    let pi: &integer = nil
    {
        let pv = value_of(pi)
        if pv.elem().is_valid() {
            t.error("ValueOf((*int)(nil)).Elem().IsValid()")
        }
    }
}

export struct Point {
    x: integer,
    y: integer,
}

// This will be index 0.
export function (p: Point).another_method(scale: integer) -> integer {
    return -1
}

// This will be index 1.
export function (p: Point).dist(scale: integer) -> integer {
    return p.x * p.x * scale + p.y * p.y * scale
}

// This will be index 2.
export function (p: Point).gc_method(k: integer) -> integer {
    runtime::gc()
    return k + p.x
}

// This will be index 3.
export function (p: Point).no_args() {
}

// This will be index 4.
export function (p: Point).total_dist(points: [Point]...) -> integer {
    let mutable tot = 0
    for q in points {
        let dx = q.x - p.x
        let dy = q.y - p.y
        tot += dx * dx + dy * dy
    }
    return tot
}

export struct D1 {
    d: integer,
}

export struct D2 {
    d: integer,
}

//go:linkname test_import_path internal/reflectlite.TestImportPath
export function test_import_path(mutable t: &testing::T) {
    let tests: [struct { t: Type, path: string }] = [
        struct { t: reflectlite::Type, path: string } { t: type_of(&base64::Encoding {}).elem(), path: "encoding/base64" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as integer), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as int8), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as int16), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as int32), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as int64), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as uint), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as uint8), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as uint16), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as uint32), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as uint64), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as uintptr), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as float32), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as float), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as complex32), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as complex64), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as byte), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(0 as character), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as [byte]), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as [character]), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of("" as string), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &any).elem(), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &byte), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &character), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &int64), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(({string: integer})::new()), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &Error).elem(), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &Point), path: "" },
        struct { t: reflectlite::Type, path: string } { t: type_of(nil as &Point).elem(), path: "internal/reflectlite_test" }
    ]
    for test in tests {
        {
            let path = test.t.pkg_path()
            if path != test.path {
                t.errorf("%v.PkgPath() = %q, want %q", test.t, path, test.path)
            }
        }
    }
}

//go:linkname no_alloc internal/reflectlite.noAlloc
function no_alloc(mutable t: &testing::T, n: integer, f: (integer) -> unit) {
    if testing::short() {
        t.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.skip("skipping; GOMAXPROCS>1")
    }
    let mutable i = -1
    let allocs = testing::allocs_per_run(n, function() {
        f(i)
        i += 1
    })
    if allocs > 0 {
        t.errorf("%d iterations: got %v mallocs, want 0", n, allocs)
    }
}

//go:linkname test_allocations internal/reflectlite.TestAllocations
export function test_allocations(t: &testing::T) {
    no_alloc(t, 100, function(j: integer) {
        let mutable i: any = nil
        let mutable v: Value = reflectlite::Value {}
        i = ([integer]) { j, j, j }
        v = value_of(i)
        if v.len() != 3 {
            panic("wrong length")
        }
    })
    no_alloc(t, 100, function(j: integer) {
        let mutable i: any = nil
        let mutable v: Value = reflectlite::Value {}
        i = function(j: integer) -> integer {
            return j
        }
        v = value_of(i)
        if (assert_as<(integer) -> integer>(to_interface(v)))(j) != j {
            panic("wrong result")
        }
    })
}

//go:linkname test_set_panic internal/reflectlite.TestSetPanic
export function test_set_panic(t: &testing::T) {
    let ok = function(f: () -> unit) {
        f()
    }
    let bad = should_panic
    let clear = function(v: Value) {
        v.set(zero(v.type()))
    }
    struct T0 {
        export w: integer,
    }
    struct T1 {
        export y: integer,
        export t0: T0,
    }
    struct T2 {
        export z: integer,
        named_t0: T0,
    }
    struct T {
        export x: integer,
        export t1: T1,
        export t2: T2,
        export named_t1: T1,
        export named_t2: T2,
        named_t1: T1,
        named_t2: T2,
    }
    let mutable v = value_of(T {})
    bad(function() {
        clear(field(v, 0))
    })
    bad(function() {
        clear(field(v, 1))
    })
    bad(function() {
        clear(field(field(v, 1), 0))
    })
    bad(function() {
        clear(field(field(v, 1), 1))
    })
    bad(function() {
        clear(field(field(field(v, 1), 1), 0))
    })
    bad(function() {
        clear(field(v, 2))
    })
    bad(function() {
        clear(field(field(v, 2), 0))
    })
    bad(function() {
        clear(field(field(v, 2), 1))
    })
    bad(function() {
        clear(field(field(field(v, 2), 1), 0))
    })
    bad(function() {
        clear(field(v, 3))
    })
    bad(function() {
        clear(field(field(v, 3), 0))
    })
    bad(function() {
        clear(field(field(v, 3), 1))
    })
    bad(function() {
        clear(field(field(field(v, 3), 1), 0))
    })
    bad(function() {
        clear(field(v, 4))
    })
    bad(function() {
        clear(field(field(v, 4), 0))
    })
    bad(function() {
        clear(field(field(v, 4), 1))
    })
    bad(function() {
        clear(field(field(field(v, 4), 1), 0))
    })
    bad(function() {
        clear(field(v, 5))
    })
    bad(function() {
        clear(field(field(v, 5), 0))
    })
    bad(function() {
        clear(field(field(v, 5), 1))
    })
    bad(function() {
        clear(field(field(field(v, 5), 1), 0))
    })
    bad(function() {
        clear(field(v, 6))
    })
    bad(function() {
        clear(field(field(v, 6), 0))
    })
    bad(function() {
        clear(field(field(v, 6), 1))
    })
    bad(function() {
        clear(field(field(field(v, 6), 1), 0))
    })
    v = value_of(&T {}).elem()
    ok(function() {
        clear(field(v, 0))
    })
    bad(function() {
        clear(field(v, 1))
    })
    ok(function() {
        clear(field(field(v, 1), 0))
    })
    bad(function() {
        clear(field(field(v, 1), 1))
    })
    ok(function() {
        clear(field(field(field(v, 1), 1), 0))
    })
    ok(function() {
        clear(field(v, 2))
    })
    ok(function() {
        clear(field(field(v, 2), 0))
    })
    bad(function() {
        clear(field(field(v, 2), 1))
    })
    bad(function() {
        clear(field(field(field(v, 2), 1), 0))
    })
    ok(function() {
        clear(field(v, 3))
    })
    ok(function() {
        clear(field(field(v, 3), 0))
    })
    bad(function() {
        clear(field(field(v, 3), 1))
    })
    ok(function() {
        clear(field(field(field(v, 3), 1), 0))
    })
    ok(function() {
        clear(field(v, 4))
    })
    ok(function() {
        clear(field(field(v, 4), 0))
    })
    bad(function() {
        clear(field(field(v, 4), 1))
    })
    bad(function() {
        clear(field(field(field(v, 4), 1), 0))
    })
    bad(function() {
        clear(field(v, 5))
    })
    bad(function() {
        clear(field(field(v, 5), 0))
    })
    bad(function() {
        clear(field(field(v, 5), 1))
    })
    bad(function() {
        clear(field(field(field(v, 5), 1), 0))
    })
    bad(function() {
        clear(field(v, 6))
    })
    bad(function() {
        clear(field(field(v, 6), 0))
    })
    bad(function() {
        clear(field(field(v, 6), 1))
    })
    bad(function() {
        clear(field(field(field(v, 6), 1), 0))
    })
}

//go:linkname should_panic internal/reflectlite.shouldPanic
function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
    }()
    f()
}

export struct S {
    i1: int64,
    i2: int64,
}

//go:linkname test_big_zero internal/reflectlite.TestBigZero
export function test_big_zero(mutable t: &testing::T) {
    const SIZE = 1 << 10
    let v: [byte; SIZE] = ([byte; 1024])::zero()
    let z = assert_as<[byte; size]>(to_interface(zero(value_of(v).type())))
    {
        let mutable i = 0
        while i < SIZE {
            if z[i] != 0 {
                t.fatalf("Zero object not all zero, index %d", i)
            }
            i += 1
        }
    }
}

//go:linkname test_invalid internal/reflectlite.TestInvalid
export function test_invalid(mutable t: &testing::T) {
    // Used to have inconsistency between IsValid() and Kind() != Invalid.
    struct T {
        v: any,
    }
    let mutable v = field(value_of(T {}), 0)
    if v.is_valid() != true or v.kind() != INTERFACE {
        t.errorf("field: IsValid=%v, Kind=%v, want true, Interface", v.is_valid(), v.kind())
    }
    v = v.elem()
    if v.is_valid() != false or v.kind() != abi::INVALID {
        t.errorf("field elem: IsValid=%v, Kind=%v, want false, Invalid", v.is_valid(), v.kind())
    }
}

export type TheNameOfThisTypeIsExactly255BytesLongSoWhenTheCompilerPrependsTheReflectTestPackageNameAndExtraStarTheLinkerRuntimeAndReflectPackagesWillHaveToCorrectlyDecodeTheSecondLengthByte0123456789_0123456789_0123456789_0123456789_0123456789_012345678 = integer

struct NameTest {
    v: any,
    want: string,
}

export struct A {}

export struct B<T> {}

//go:linkname name_tests internal/reflectlite.nameTests
let name_tests: [NameTest] = [
    NameTest { v: nil as &int32, want: "int32" }, NameTest { v: nil as &D1, want: "D1" },
    NameTest { v: nil as &[D1], want: "" }, NameTest { v: nil as &Channel<D1>, want: "" },
    NameTest { v: nil as &() -> D1, want: "" }, NameTest { v: nil as &Channel<D1>, want: "" },
    NameTest { v: nil as &Channel<D1>, want: "" }, NameTest { v: nil as &any, want: "" },
    NameTest { v: nil as &interface { function f() }, want: "" },
    NameTest { v: nil as &TheNameOfThisTypeIsExactly255BytesLongSoWhenTheCompilerPrependsTheReflectTestPackageNameAndExtraStarTheLinkerRuntimeAndReflectPackagesWillHaveToCorrectlyDecodeTheSecondLengthByte0123456789_0123456789_0123456789_0123456789_0123456789_012345678, want: "TheNameOfThisTypeIsExactly255BytesLongSoWhenTheCompilerPrependsTheReflectTestPackageNameAndExtraStarTheLinkerRuntimeAndReflectPackagesWillHaveToCorrectlyDecodeTheSecondLengthByte0123456789_0123456789_0123456789_0123456789_0123456789_012345678" },
    NameTest { v: nil as &B<A>, want: "B[internal/reflectlite_test.A]" },
    NameTest { v: nil as &B<B<A>>, want: "B[internal/reflectlite_test.B[internal/reflectlite_test.A]]" }
]

//go:linkname test_names internal/reflectlite.TestNames
export function test_names(mutable t: &testing::T) {
    for test in name_tests {
        let typ = type_of(test.v).elem()
        {
            let got = typ.name()
            if got != test.want {
                t.errorf("%v Name()=%q, want %q", typ, got, test.want)
            }
        }
    }
}

//go:linkname test_unaddressable_field internal/reflectlite.TestUnaddressableField
// test_unaddressable_field tests that the reflect package will not allow
// a type from another package to be used as a named type with an
// unexported field.
// This ensures that unexported fields cannot be modified by other packages.
export function test_unaddressable_field(t: &testing::T) {
    let b: Buffer = any::zero()
    let mutable local_buffer = struct { buf: [byte] } {}
    let lv = value_of(&local_buffer).elem()
    let rv = value_of(b)
    should_panic(function() {
        lv.set(rv)
    })
}

export type Tint = integer

export alias Tint2 = Tint

export struct Talias1 {
    byte: byte,
    uint8: uint8,
    int: integer,
    int32: int32,
    rune: character,
}

export struct Talias2 {
    export tint: Tint,
    export tint2: Tint2,
}

//go:linkname test_alias_names internal/reflectlite.TestAliasNames
export function test_alias_names(mutable t: &testing::T) {
    let t1 = Talias1 { byte: 1, uint8: 2, int: 3, int32: 4, rune: 5 }
    let mutable out = fmt::sprintf("%#v", t1)
    let mutable want = "reflectlite_test.Talias1{byte:0x1, uint8:0x2, int:3, int32:4, rune:5}"
    if out != want {
        t.errorf("Talias1 print:\nhave: %s\nwant: %s", out, want)
    }
    let t2 = Talias2 { tint: 1, tint2: 2 }
    out = fmt::sprintf("%#v", t2)
    want = "reflectlite_test.Talias2{Tint:1, Tint2:2}"
    if out != want {
        t.errorf("Talias2 print:\nhave: %s\nwant: %s", out, want)
    }
}

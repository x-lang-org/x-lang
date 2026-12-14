// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/all_test.go
module reflect_test

import bytes
import encoding.base64
import flag
import fmt
import go.token
import internal.asan
import internal.goarch
import internal.msan
import internal.race
import internal.testenv
import io
import math
import math.rand
import net
import os
import reflect as .
import reflect.internal.example1
import reflect.internal.example2
import runtime
import runtime.debug
import slices
import strconv
import strings
import sync
import sync.atomic
import testing
import time
import unsafe
import iter

let mutable sink: any

//go:linkname test_bool reflect.TestBool
export function test_bool(mutable t: &testing::T) {
    let v = value_of(true)
    if v.bool() != true {
        t.fatal("ValueOf(true).Bool() = false")
    }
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
    if s != want {
        t.errorf("have %#q want %#q", s, want)
    }
}

//go:linkname type_tests reflect.typeTests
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
    Pair { i: struct { x: &&IntegerValue } {}, s: "**reflect_test.integer" },
    Pair { i: struct { x: [int32; 32] } {}, s: "[32]int32" },
    Pair { i: struct { x: [int8] } {}, s: "[]int8" },
    Pair { i: struct { x: {string: int32} } {}, s: "map[string]int32" },
    Pair { i: struct { x: Channel<string> } {}, s: "chan<- string" },
    Pair { i: struct { x: Channel<Channel<string>> } {}, s: "chan<- chan string" },
    Pair { i: struct { x: Channel<Channel<string>> } {}, s: "chan<- <-chan string" },
    Pair { i: struct { x: Channel<Channel<string>> } {}, s: "<-chan <-chan string" },
    Pair { i: struct { x: Channel<Channel<string>> } {}, s: "chan (<-chan string)" },
    Pair { i: struct { x: struct { c: Channel<&int32>, d: float32 } } {}, s: "struct { c chan *int32; d float32 }" },
    Pair { i: struct { x: (int8, int32) -> unit } {}, s: "func(int8, int32)" },
    Pair { i: struct { x: struct { c: (Channel<&IntegerValue>, &int8) -> unit } } {}, s: "struct { c func(chan *reflect_test.integer, *int8) }" },
    Pair { i: struct { x: struct { a: int8, b: int32 } } {}, s: "struct { a int8; b int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int32 } } {}, s: "struct { a int8; b int8; c int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int8, d: int32 } } {}, s: "struct { a int8; b int8; c int8; d int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int8, d: int8, e: int32 } } {}, s: "struct { a int8; b int8; c int8; d int8; e int32 }" },
    Pair { i: struct { x: struct { a: int8, b: int8, c: int8, d: int8, e: int8, f: int32 } } {}, s: "struct { a int8; b int8; c int8; d int8; e int8; f int32 }" },
    Pair { i: struct { x: struct { a: int8 } } {}, s: "struct { a int8 \"reflect:\\\"hi there\\\"\" }" },
    Pair { i: struct { x: struct { a: int8 } } {}, s: "struct { a int8 \"reflect:\\\"hi \\\\x00there\\\\t\\\\n\\\\\\\"\\\\\\\\\\\"\" }" },
    Pair { i: struct { x: struct { f: ([integer]) -> unit } } {}, s: "struct { f func(...int) }" },
    Pair { i: struct { x: interface { private function a(_: ((integer) -> integer) -> ((integer) -> unit) -> integer); private function b() } } {}, s: "interface { reflect_test.a(func(func(int) int) func(func(int)) int); reflect_test.b() }" },
    Pair { i: struct { x: struct { int32: int32, int64: int64 } } {}, s: "struct { int32; int64 }" }
]

//go:linkname value_tests reflect.valueTests
let mutable value_tests: [Pair] = [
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
    Pair { i: &(&&IntegerValue)::zero(), s: "**reflect_test.integer(0)" },
    Pair { i: &({string: int32})::zero(), s: "map[string]int32{<can't iterate on maps>}" },
    Pair { i: &Channel<string>::zero(), s: "chan<- string" },
    Pair { i: &((int8, int32) -> unit)::zero(), s: "func(int8, int32)(0)" },
    Pair { i: &struct { c: Channel<&int32>, d: float32 } {}, s: "struct { c chan *int32; d float32 }{chan *int32, 0}" },
    Pair { i: &struct { c: (Channel<&IntegerValue>, &int8) -> unit } {}, s: "struct { c func(chan *reflect_test.integer, *int8) }{func(chan *reflect_test.integer, *int8)(0)}" },
    Pair { i: &struct { a: int8, b: int32 } {}, s: "struct { a int8; b int32 }{0, 0}" },
    Pair { i: &struct { a: int8, b: int8, c: int32 } {}, s: "struct { a int8; b int8; c int32 }{0, 0, 0}" }
]

//go:linkname test_type reflect.testType
function test_type(mutable t: &testing::T, i: integer, typ: Type, want: string) {
    let s = typ.string()
    if s != want {
        t.errorf("#%d: have %#q, want %#q", i, s, want)
    }
}

//go:linkname test_types reflect.TestTypes
export function test_types(t: &testing::T) {
    for (i, tt) in type_tests {
        test_type(t, i, value_of(tt.i).field(0).type(), tt.s)
    }
}

//go:linkname test_set reflect.TestSet
export function test_set(mutable t: &testing::T) {
    for (i, tt) in value_tests {
        let mutable v = value_of(tt.i)
        v = v.elem()
        when v.kind() is {
            INT => {
                v.set_int(132)
            }
            INT8 => {
                v.set_int(8)
            }
            INT16 => {
                v.set_int(16)
            }
            INT32 => {
                v.set_int(32)
            }
            INT64 => {
                v.set_int(64)
            }
            UINT => {
                v.set_uint(132)
            }
            UINT8 => {
                v.set_uint(8)
            }
            UINT16 => {
                v.set_uint(16)
            }
            UINT32 => {
                v.set_uint(32)
            }
            UINT64 => {
                v.set_uint(64)
            }
            FLOAT32 => {
                v.set_float(256.25)
            }
            FLOAT64 => {
                v.set_float(512.125)
            }
            COMPLEX64 => {
                v.set_complex(532.125 + 10i)
            }
            COMPLEX128 => {
                v.set_complex(564.25 + 1i)
            }
            STRING => {
                v.set_string("stringy cheese")
            }
            BOOL => {
                v.set_bool(true)
            }
        }
        let s = value_to_string(v)
        if s != tt.s {
            t.errorf("#%d: have %#q, want %#q", i, s, tt.s)
        }
    }
}

//go:linkname test_set_value reflect.TestSetValue
export function test_set_value(mutable t: &testing::T) {
    for (i, tt) in value_tests {
        let v = value_of(tt.i).elem()
        when v.kind() is {
            INT => {
                v.set(value_of(132 as integer))
            }
            INT8 => {
                v.set(value_of(8 as int8))
            }
            INT16 => {
                v.set(value_of(16 as int16))
            }
            INT32 => {
                v.set(value_of(32 as int32))
            }
            INT64 => {
                v.set(value_of(64 as int64))
            }
            UINT => {
                v.set(value_of(132 as uint))
            }
            UINT8 => {
                v.set(value_of(8 as uint8))
            }
            UINT16 => {
                v.set(value_of(16 as uint16))
            }
            UINT32 => {
                v.set(value_of(32 as uint32))
            }
            UINT64 => {
                v.set(value_of(64 as uint64))
            }
            FLOAT32 => {
                v.set(value_of(256.25 as float32))
            }
            FLOAT64 => {
                v.set(value_of(512.125))
            }
            COMPLEX64 => {
                v.set(value_of((532.125 + 10i) as complex32))
            }
            COMPLEX128 => {
                v.set(value_of((564.25 + 1i) as complex64))
            }
            STRING => {
                v.set(value_of("stringy cheese"))
            }
            BOOL => {
                v.set(value_of(true))
            }
        }
        let s = value_to_string(v)
        if s != tt.s {
            t.errorf("#%d: have %#q, want %#q", i, s, tt.s)
        }
    }
}

//go:linkname test_map_iter_set reflect.TestMapIterSet
export function test_map_iter_set(mutable t: &testing::T) {
    let mutable m = ({string: any})::with_capacity(value_tests.length())
    for tt in value_tests {
        m[tt.s] = tt.i
    }
    let v = value_of(m)
    let k = new(v.type().key()).elem()
    let e = new(v.type().elem()).elem()
    let mutable iter = v.map_range()
    while iter.next() {
        k.set_iter_key(iter)
        e.set_iter_value(iter)
        let want = m[k.string()]
        let got = e.interface()
        if got != want {
            t.errorf("%q: want (%T) %v, got (%T) %v", k.string(), want, want, got, got)
        }
        {
            let setkey = value_to_string(k)
            let key = value_to_string(iter.key())
            if setkey != key {
                t.errorf("MapIter.Key() = %q, MapIter.SetKey() = %q", key, setkey)
            }
        }
        {
            let setval = value_to_string(e)
            let val = value_to_string(iter.value())
            if setval != val {
                t.errorf("MapIter.Value() = %q, MapIter.SetValue() = %q", val, setval)
            }
        }
    }
    if testenv::optimization_off() {
        return
    }
    let got = testing::allocs_per_run(10, function() {
        let mutable iter = v.map_range()
        while iter.next() {
            k.set_iter_key(iter)
            e.set_iter_value(iter)
        }
    }) as integer
    let want = 0
    if got != want {
        t.errorf("wanted %d alloc, got %d", want, got)
    }
}

//go:linkname test_can_int_uint_float_complex reflect.TestCanIntUintFloatComplex
export function test_can_int_uint_float_complex(mutable t: &testing::T) {
    type IntegerValue = integer
    type Uinteger = uint
    type FloatValue = float
    type Complex = complex64
    let ops = ([string; 4]) { "CanInt", "CanUint", "CanFloat", "CanComplex" }
    let test_cases: [struct { i: any, want: [boolean; 4] }] = [
        struct { i: any, want: [boolean; 4] } { i: 132, want: ([boolean; 4]) { true, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 8 as int8, want: ([boolean; 4]) { true, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 16 as int16, want: ([boolean; 4]) { true, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 32 as int32, want: ([boolean; 4]) { true, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 64 as int64, want: ([boolean; 4]) { true, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 132 as uint, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 8 as uint8, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 16 as uint16, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 32 as uint32, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 64 as uint64, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 0xABCD as uintptr, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 256.25 as float32, want: ([boolean; 4]) { false, false, true, false } },
        struct { i: any, want: [boolean; 4] } { i: 512.125 as float, want: ([boolean; 4]) { false, false, true, false } },
        struct { i: any, want: [boolean; 4] } { i: (532.125 + 10i) as complex32, want: ([boolean; 4]) { false, false, false, true } },
        struct { i: any, want: [boolean; 4] } { i: (564.25 + 1i) as complex64, want: ([boolean; 4]) { false, false, false, true } },
        struct { i: any, want: [boolean; 4] } { i: (-132) as IntegerValue, want: ([boolean; 4]) { true, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 132 as Uinteger, want: ([boolean; 4]) { false, true, false, false } },
        struct { i: any, want: [boolean; 4] } { i: 256.25 as FloatValue, want: ([boolean; 4]) { false, false, true, false } },
        struct { i: any, want: [boolean; 4] } { i: (532.125 + 10i) as Complex, want: ([boolean; 4]) { false, false, false, true } },
        struct { i: any, want: [boolean; 4] } { i: "hello world", want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &integer::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &uint::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &float::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &complex32::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &([integer; 5])::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &IntegerValue::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &({integer: integer})::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &Channel<integer>::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &((int8) -> unit)::zero(), want: ([boolean; 4]) { false, false, false, false } },
        struct { i: any, want: [boolean; 4] } { i: &struct { i: integer } {}, want: ([boolean; 4]) { false, false, false, false } }
    ]
    for (i, tc) in test_cases {
        let v = value_of(tc.i)
        let got = ([boolean; 4]) { v.can_int(), v.can_uint(), v.can_float(), v.can_complex() }
        for j in 0..<tc.want.length() {
            if got[j] != tc.want[j] {
                t.errorf("#%d: v.%s() returned %t for type %T, want %t", i, ops[j], got[j], tc.i, tc.want[j])
            }
        }
    }
}

//go:linkname test_can_set_field reflect.TestCanSetField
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
    let tests: [struct { val: Value, cases: [TestCase] }] = [struct { val: reflect::Value, cases: [TestCase] } { val: value_of(&S1 {}), cases: [
        TestCase { index: [0], can_set: false }, TestCase { index: [0, -1], can_set: false },
        TestCase { index: [0, 0], can_set: false }, TestCase { index: [0, 0, -1], can_set: false },
        TestCase { index: [0, -1, 0], can_set: false },
        TestCase { index: [0, -1, 0, -1], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [0, 1, -1], can_set: true },
        TestCase { index: [0, -1, 1], can_set: true },
        TestCase { index: [0, -1, 1, -1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [1, -1], can_set: false }, TestCase { index: [2], can_set: true },
        TestCase { index: [2, -1], can_set: true }
    ] }, struct { val: reflect::Value, cases: [TestCase] } { val: value_of(&S2 { embed: &Embed {} }), cases: [
        TestCase { index: [0], can_set: false }, TestCase { index: [0, -1], can_set: false },
        TestCase { index: [0, 0], can_set: false }, TestCase { index: [0, 0, -1], can_set: false },
        TestCase { index: [0, -1, 0], can_set: false },
        TestCase { index: [0, -1, 0, -1], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [0, 1, -1], can_set: true },
        TestCase { index: [0, -1, 1], can_set: true },
        TestCase { index: [0, -1, 1, -1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }, struct { val: reflect::Value, cases: [TestCase] } { val: value_of(&S3 {}), cases: [
        TestCase { index: [0], can_set: true }, TestCase { index: [0, -1], can_set: true },
        TestCase { index: [0, 0], can_set: false }, TestCase { index: [0, 0, -1], can_set: false },
        TestCase { index: [0, -1, 0], can_set: false },
        TestCase { index: [0, -1, 0, -1], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [0, 1, -1], can_set: true },
        TestCase { index: [0, -1, 1], can_set: true },
        TestCase { index: [0, -1, 1, -1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }, struct { val: reflect::Value, cases: [TestCase] } { val: value_of(&S4 { embed: &Embed_1 {} }), cases: [
        TestCase { index: [0], can_set: true }, TestCase { index: [0, -1], can_set: true },
        TestCase { index: [0, 0], can_set: false }, TestCase { index: [0, 0, -1], can_set: false },
        TestCase { index: [0, -1, 0], can_set: false },
        TestCase { index: [0, -1, 0, -1], can_set: false },
        TestCase { index: [0, 1], can_set: true }, TestCase { index: [0, 1, -1], can_set: true },
        TestCase { index: [0, -1, 1], can_set: true },
        TestCase { index: [0, -1, 1, -1], can_set: true }, TestCase { index: [1], can_set: false },
        TestCase { index: [2], can_set: true }
    ] }]
    for tt in tests {
        t.run(tt.val.type().name(), function(mutable t: &testing::T) {
            for tc in tt.cases {
                let mutable f = tt.val
                for i in tc.index {
                    if f.kind() == POINTER {
                        f = f.elem()
                    }
                    if i == -1 {
                        f = f.addr().elem()
                    } else {
                        f = f.field(i)
                    }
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

//go:linkname i reflect._i
let mutable i = 7

//go:linkname value_to_string_tests reflect.valueToStringTests
let value_to_string_tests: [Pair] = [
    Pair { i: 123, s: "123" }, Pair { i: 123.5, s: "123.5" },
    Pair { i: 123 as byte, s: "123" }, Pair { i: "abc", s: "abc" },
    Pair { i: T { a: 123, b: 456.75, c: "hello", d: &i }, s: "reflect_test.T{123, 456.75, hello, *int(&7)}" },
    Pair { i: &Channel<&T>::zero(), s: "*chan *reflect_test.T(&chan *reflect_test.T)" },
    Pair { i: ([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, s: "[10]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}" },
    Pair { i: &([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, s: "*[10]int(&[10]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10})" },
    Pair { i: ([integer]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, s: "[]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10}" },
    Pair { i: &[1, 2, 3, 4, 5, 6, 7, 8, 9, 10], s: "*[]int(&[]int{1, 2, 3, 4, 5, 6, 7, 8, 9, 10})" }
]

//go:linkname test_value_to_string reflect.TestValueToString
export function test_value_to_string(mutable t: &testing::T) {
    for (i, test) in value_to_string_tests {
        let s = value_to_string(value_of(test.i))
        if s != test.s {
            t.errorf("#%d: have %#q, want %#q", i, s, test.s)
        }
    }
}

//go:linkname test_array_elem_set reflect.TestArrayElemSet
export function test_array_elem_set(mutable t: &testing::T) {
    let mutable v = value_of(&([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }).elem()
    v.index(4).set_int(123)
    let mutable s = value_to_string(v)
    const WANT = "[10]int{1, 2, 3, 4, 123, 6, 7, 8, 9, 10}"
    if s != WANT {
        t.errorf("[10]int: have %#q want %#q", s, WANT)
    }
    v = value_of(([integer]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
    v.index(4).set_int(123)
    s = value_to_string(v)
    const WANT1 = "[]int{1, 2, 3, 4, 123, 6, 7, 8, 9, 10}"
    if s != WANT1 {
        t.errorf("[]int: have %#q want %#q", s, WANT1)
    }
}

//go:linkname test_ptr_point_to reflect.TestPtrPointTo
export function test_ptr_point_to(mutable t: &testing::T) {
    let mutable ip: &int32 = nil
    let mutable i: int32 = 1234
    let vip = value_of(&ip)
    let vi = value_of(&i).elem()
    vip.elem().set(vi.addr())
    if *ip != 1234 {
        t.errorf("got %d, want 1234", *ip)
    }
    ip = nil
    let vp = value_of(&ip).elem()
    vp.set(zero(vp.type()))
    if ip != nil {
        t.errorf("got non-nil (%p), want nil", ip)
    }
}

//go:linkname test_ptr_set_nil reflect.TestPtrSetNil
export function test_ptr_set_nil(mutable t: &testing::T) {
    let mutable i: int32 = 1234
    let mutable ip = &i
    let vip = value_of(&ip)
    vip.elem().set(zero(vip.elem().type()))
    if ip != nil {
        t.errorf("got non-nil (%d), want nil", *ip)
    }
}

//go:linkname test_map_set_nil reflect.TestMapSetNil
export function test_map_set_nil(mutable t: &testing::T) {
    let mutable m = ({string: integer})::new()
    let vm = value_of(&m)
    vm.elem().set(zero(vm.elem().type()))
    if m != nil {
        t.errorf("got non-nil (%p), want nil", m)
    }
}

//go:linkname test_all reflect.TestAll
export function test_all(mutable t: &testing::T) {
    test_type(t, 1, type_of(0 as int8), "int8")
    test_type(t, 2, type_of(nil as &int8).elem(), "int8")
    let mutable typ = type_of(nil as &struct { c: Channel<&int32>, d: float32 })
    test_type(t, 3, typ, "*struct { c chan *int32; d float32 }")
    let etyp = typ.elem()
    test_type(t, 4, etyp, "struct { c chan *int32; d float32 }")
    let styp = etyp
    let mutable f = styp.field(0)
    test_type(t, 5, f.type, "chan *int32")
    let mutable present: boolean = false
    (f, present) = styp.field_by_name("d")
    if not present {
        t.errorf("FieldByName says present field is absent")
    }
    test_type(t, 6, f.type, "float32")
    (f, present) = styp.field_by_name("absent")
    if present {
        t.errorf("FieldByName says absent field is present")
    }
    typ = type_of(([int32; 32])::zero())
    test_type(t, 7, typ, "[32]int32")
    test_type(t, 8, typ.elem(), "int32")
    typ = type_of(nil as {string: &int32})
    test_type(t, 9, typ, "map[string]*int32")
    let mtyp = typ
    test_type(t, 10, mtyp.key(), "string")
    test_type(t, 11, mtyp.elem(), "*int32")
    typ = type_of(nil as Channel<string>)
    test_type(t, 12, typ, "chan<- string")
    test_type(t, 13, typ.elem(), "string")
    typ = type_of(struct { d: [uint32] } {}).field(0).type
    test_type(t, 14, typ, "[]uint32")
}

//go:linkname test_interface_get reflect.TestInterfaceGet
export function test_interface_get(t: &testing::T) {
    let mutable inter = struct { export e: any } {}
    inter.e = 123.456
    let v1 = value_of(&inter)
    let v2 = v1.elem().field(0)
    assert(t, v2.type().string(), "interface {}")
    let i2 = v2.interface()
    let v3 = value_of(i2)
    assert(t, v3.type().string(), "float64")
}

//go:linkname test_interface_value reflect.TestInterfaceValue
export function test_interface_value(mutable t: &testing::T) {
    let mutable inter = struct { export e: any } {}
    inter.e = 123.456
    let v1 = value_of(&inter)
    let v2 = v1.elem().field(0)
    assert(t, v2.type().string(), "interface {}")
    let v3 = v2.elem()
    assert(t, v3.type().string(), "float64")
    let i3 = v2.interface()
    {
        let (_, ok) = try_as<float>(i3)
        if not ok {
            t.error("v2.Interface() did not return float64, got ", type_of(i3))
        }
    }
}

//go:linkname test_function_value reflect.TestFunctionValue
export function test_function_value(mutable t: &testing::T) {
    let x: any = function() {
    }
    let v = value_of(x)
    if fmt::sprint(v.interface()) != fmt::sprint(x) {
        t.fatalf("TestFunction returned wrong pointer")
    }
    assert(t, v.type().string(), "func()")
}

//go:linkname test_grow reflect.TestGrow
export function test_grow(mutable t: &testing::T) {
    let mutable v = value_of(nil as [integer])
    should_panic("reflect.Value.Grow using unaddressable value", function() {
        v.grow(0)
    })
    v = value_of(&([integer])::zero()).elem()
    v.grow(0)
    if not v.is_nil() {
        t.errorf("v.Grow(0) should still be nil")
    }
    v.grow(1)
    if v.cap() == 0 {
        t.errorf("v.Cap = %v, want non-zero", v.cap())
    }
    let want = v.unsafe_pointer()
    v.grow(1)
    let got = v.unsafe_pointer()
    if got != want {
        t.errorf("noop v.Grow should not change pointers")
    }
    t.run("Append", function(mutable t: &testing::T) {
        let mutable got: [T] = nil
        let mutable want: [T] = nil
        let v = value_of(&got).elem()
        let append_value = function(vt: T) {
            v.grow(1)
            v.set_len(v.len() + 1)
            v.index(v.len() - 1).set(value_of(vt))
        }
        {
            let mutable i = 0
            while i < 10 {
                let vt = T { a: i, b: i as float, c: strconv::itoa(i), d: &i }
                append_value(vt)
                want = want.appending(vt)
                i += 1
            }
        }
        if not deep_equal(got, want) {
            t.errorf("value mismatch:\ngot  %v\nwant %v", got, want)
        }
    })
    t.run("Rate", function(mutable t: &testing::T) {
        let mutable b: [byte] = nil
        let v = value_of(&([byte])::zero()).elem()
        {
            let mutable i = 0
            while i < 10 {
                b = b[..<b.capacity()].extend(([byte])::with_length(1))
                v.set_len(v.cap())
                v.grow(1)
                if v.cap() != b.capacity() {
                    t.errorf("v.Cap = %v, want %v", v.cap(), b.capacity())
                }
                i += 1
            }
        }
    })
    t.run("ZeroCapacity", function(mutable t: &testing::T) {
        {
            let mutable i = 0
            while i < 10 {
                let v = value_of(&([byte])::zero()).elem()
                v.grow(61)
                let mutable b = v.bytes()
                b = b[..<b.capacity()]
                for (i, c) in b {
                    if c != 0 {
                        t.fatalf("Value.Bytes[%d] = 0x%02x, want 0x00", i, c)
                    }
                    b[i] = 0xff
                }
                runtime::gc()
                i += 1
            }
        }
    })
}

//go:linkname append_tests reflect.appendTests
let append_tests: [struct { orig: [integer], extra: [integer] }] = [
    struct { orig: [integer], extra: [integer] } { orig: nil, extra: nil },
    struct { orig: [integer], extra: [integer] } { orig: [], extra: nil },
    struct { orig: [integer], extra: [integer] } { orig: nil, extra: [] },
    struct { orig: [integer], extra: [integer] } { orig: [], extra: [] },
    struct { orig: [integer], extra: [integer] } { orig: nil, extra: [22] },
    struct { orig: [integer], extra: [integer] } { orig: [], extra: [22] },
    struct { orig: [integer], extra: [integer] } { orig: ([integer])::with_length_and_capacity(2, 4), extra: nil },
    struct { orig: [integer], extra: [integer] } { orig: ([integer])::with_length_and_capacity(2, 4), extra: [] },
    struct { orig: [integer], extra: [integer] } { orig: ([integer])::with_length_and_capacity(2, 4), extra: [22] },
    struct { orig: [integer], extra: [integer] } { orig: ([integer])::with_length_and_capacity(2, 4), extra: [22, 33, 44] }
]

//go:linkname test_append reflect.TestAppend
export function test_append(mutable t: &testing::T) {
    for (i, test) in append_tests {
        let orig_len = test.orig.length()
        let extra_len = test.extra.length()
        let want = test.orig.extend(test.extra)
        let mutable e0 = ([Value])::with_length(test.extra.length())
        for (j, e) in test.extra {
            e0[j] = value_of(e)
        }
        let e1 = value_of(test.extra)
        let a0 = value_of(&test.orig).elem()
        let have0 = append(a0, e0...)
        if have0.can_addr() {
            t.errorf("Append #%d: have slice should not be addressable", i)
        }
        if not deep_equal(have0.interface(), want) {
            t.errorf("Append #%d: have %v, want %v (%p %p)", i, have0, want, test.orig, have0.interface())
        }
        if a0.len() != test.orig.length() {
            t.errorf("Append #%d: a0.Len: have %d, want %d", i, a0.len(), orig_len)
        }
        if test.orig.length() != orig_len {
            t.errorf("Append #%d origLen: have %v, want %v", i, test.orig.length(), orig_len)
        }
        if test.extra.length() != extra_len {
            t.errorf("Append #%d extraLen: have %v, want %v", i, test.extra.length(), extra_len)
        }
        let a1 = value_of(&test.orig).elem()
        let have1 = append_slice(a1, e1)
        if have1.can_addr() {
            t.errorf("AppendSlice #%d: have slice should not be addressable", i)
        }
        if not deep_equal(have1.interface(), want) {
            t.errorf("AppendSlice #%d: have %v, want %v", i, have1, want)
        }
        if a1.len() != test.orig.length() {
            t.errorf("AppendSlice #%d: a1.Len: have %d, want %d", i, a0.len(), orig_len)
        }
        if test.orig.length() != orig_len {
            t.errorf("AppendSlice #%d origLen: have %v, want %v", i, test.orig.length(), orig_len)
        }
        if test.extra.length() != extra_len {
            t.errorf("AppendSlice #%d extraLen: have %v, want %v", i, test.extra.length(), extra_len)
        }
        let ax = value_of(struct { x: [integer] } { x: test.orig }).field(0)
        should_panic("using unexported field", function() {
            append(ax, e0...)
        })
        should_panic("using unexported field", function() {
            append_slice(ax, e1)
        })
    }
}

//go:linkname test_copy reflect.TestCopy
export function test_copy(mutable t: &testing::T) {
    let a = [1, 2, 3, 4, 10, 9, 8, 7]
    let b = [11, 22, 33, 44, 1010, 99, 88, 77, 66, 55, 44]
    let c = [11, 22, 33, 44, 1010, 99, 88, 77, 66, 55, 44]
    {
        let mutable i = 0
        while i < b.length() {
            if b[i] != c[i] {
                t.fatalf("b != c before test")
            }
            i += 1
        }
    }
    let mutable a1 = a
    let mutable b1 = b
    let aa = value_of(&a1).elem()
    let ab = value_of(&b1).elem()
    {
        let mutable tocopy = 1
        while tocopy <= 7 {
            aa.set_len(tocopy)
            copy(ab, aa)
            aa.set_len(8)
            {
                let mutable i = 0
                while i < tocopy {
                    if a[i] != b[i] {
                        t.errorf("(i) tocopy=%d a[%d]=%d, b[%d]=%d", tocopy, i, a[i], i, b[i])
                    }
                    i += 1
                }
            }
            {
                let mutable i = tocopy
                while i < b.length() {
                    if b[i] != c[i] {
                        if i < a.length() {
                            t.errorf("(ii) tocopy=%d a[%d]=%d, b[%d]=%d, c[%d]=%d", tocopy, i, a[i], i, b[i], i, c[i])
                        } else {
                            t.errorf("(iii) tocopy=%d b[%d]=%d, c[%d]=%d", tocopy, i, b[i], i, c[i])
                        }
                    } else {
                        t.logf("tocopy=%d elem %d is okay\n", tocopy, i)
                    }
                    i += 1
                }
            }
            tocopy += 1
        }
    }
}

//go:linkname test_copy_string reflect.TestCopyString
export function test_copy_string(mutable t: &testing::T) {
    t.run("Slice", function(mutable t: &testing::T) {
        let s = bytes::repeat(['_'], 8)
        let val = value_of(s)
        let mutable n = copy(val, value_of(""))
        {
            let expecting = "________" as [byte]
            if n != 0 or not bytes::equal(s, expecting) {
                t.errorf("got n = %d, s = %s, expecting n = 0, s = %s", n, s, expecting)
            }
        }
        n = copy(val, value_of("hello"))
        {
            let expecting = "hello___" as [byte]
            if n != 5 or not bytes::equal(s, expecting) {
                t.errorf("got n = %d, s = %s, expecting n = 5, s = %s", n, s, expecting)
            }
        }
        n = copy(val, value_of("helloworld"))
        {
            let expecting = "hellowor" as [byte]
            if n != 8 or not bytes::equal(s, expecting) {
                t.errorf("got n = %d, s = %s, expecting n = 8, s = %s", n, s, expecting)
            }
        }
    })
    t.run("Array", function(mutable t: &testing::T) {
        let mutable s = ([byte; 8]) { '_', '_', '_', '_', '_', '_', '_', '_' }
        let val = value_of(&s).elem()
        let mutable n = copy(val, value_of(""))
        {
            let expecting = "________" as [byte]
            if n != 0 or not bytes::equal(s[..], expecting) {
                t.errorf("got n = %d, s = %s, expecting n = 0, s = %s", n, s[..], expecting)
            }
        }
        n = copy(val, value_of("hello"))
        {
            let expecting = "hello___" as [byte]
            if n != 5 or not bytes::equal(s[..], expecting) {
                t.errorf("got n = %d, s = %s, expecting n = 5, s = %s", n, s[..], expecting)
            }
        }
        n = copy(val, value_of("helloworld"))
        {
            let expecting = "hellowor" as [byte]
            if n != 8 or not bytes::equal(s[..], expecting) {
                t.errorf("got n = %d, s = %s, expecting n = 8, s = %s", n, s[..], expecting)
            }
        }
    })
}

//go:linkname test_copy_array reflect.TestCopyArray
export function test_copy_array(mutable t: &testing::T) {
    let mutable a = ([integer; 8]) { 1, 2, 3, 4, 10, 9, 8, 7 }
    let mutable b = ([integer; 11]) { 11, 22, 33, 44, 1010, 99, 88, 77, 66, 55, 44 }
    let c = b
    let aa = value_of(&a).elem()
    let ab = value_of(&b).elem()
    copy(ab, aa)
    {
        let mutable i = 0
        while i < a.length() {
            if a[i] != b[i] {
                t.errorf("(i) a[%d]=%d, b[%d]=%d", i, a[i], i, b[i])
            }
            i += 1
        }
    }
    {
        let mutable i = a.length()
        while i < b.length() {
            if b[i] != c[i] {
                t.errorf("(ii) b[%d]=%d, c[%d]=%d", i, b[i], i, c[i])
            } else {
                t.logf("elem %d is okay\n", i)
            }
            i += 1
        }
    }
}

//go:linkname test_big_unnamed_struct reflect.TestBigUnnamedStruct
export function test_big_unnamed_struct(mutable t: &testing::T) {
    let b = struct { a: int64, b: int64, c: int64, d: int64 } { a: 1, b: 2, c: 3, d: 4 }
    let v = value_of(b)
    let b1 = assert_as<struct { a: int64, b: int64, c: int64, d: int64 }>(v.interface())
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

//go:linkname test_big_struct reflect.TestBigStruct
export function test_big_struct(mutable t: &testing::T) {
    let b = Big { a: 1, b: 2, c: 3, d: 4, e: 5 }
    let v = value_of(b)
    let b1 = assert_as<Big>(v.interface())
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

//go:linkname cycle_map1 reflect.cycleMap1
let mutable cycle_map1: {string: any}

//go:linkname cycle_map2 reflect.cycleMap2
let mutable cycle_map2: {string: any}

//go:linkname cycle_map3 reflect.cycleMap3
let mutable cycle_map3: {string: any}

struct StructWithSelfPtr {
    p: &StructWithSelfPtr,
    s: string,
}

function init() {
    loop1 = &loop2
    loop2 = &loop1
    loopy1 = &loopy2
    loopy2 = &loopy1
    cycle_map1 = ({string: any})::new()
    cycle_map1["cycle"] = cycle_map1
    cycle_map2 = ({string: any})::new()
    cycle_map2["cycle"] = cycle_map2
    cycle_map3 = ({string: any})::new()
    cycle_map3["different"] = cycle_map3
}

//go:linkname deep_equal_tests reflect.deepEqualTests
let deep_equal_tests: [DeepEqualTest] = [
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
    DeepEqualTest { a: fn1, b: fn2, eq: true },
    DeepEqualTest { a: ([byte]) { 1, 2, 3 }, b: ([byte]) { 1, 2, 3 }, eq: true },
    DeepEqualTest { a: ([MyByte]) { 1, 2, 3 }, b: ([MyByte]) { 1, 2, 3 }, eq: true },
    DeepEqualTest { a: MyBytes { 1, 2, 3 }, b: MyBytes { 1, 2, 3 }, eq: true },
    DeepEqualTest { a: 1, b: 2, eq: false },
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
    DeepEqualTest { a: &StructWithSelfPtr { p: &StructWithSelfPtr { s: "a" } }, b: &StructWithSelfPtr { p: &StructWithSelfPtr { s: "b" } }, eq: false },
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
    DeepEqualTest { a: ([byte]) { 1, 2, 3 }, b: ([MyByte]) { 1, 2, 3 }, eq: false },
    DeepEqualTest { a: ([MyByte]) { 1, 2, 3 }, b: MyBytes { 1, 2, 3 }, eq: false },
    DeepEqualTest { a: ([byte]) { 1, 2, 3 }, b: MyBytes { 1, 2, 3 }, eq: false },
    DeepEqualTest { a: &loop1, b: &loop1, eq: true },
    DeepEqualTest { a: &loop1, b: &loop2, eq: true },
    DeepEqualTest { a: &loopy1, b: &loopy1, eq: true },
    DeepEqualTest { a: &loopy1, b: &loopy2, eq: true },
    DeepEqualTest { a: &cycle_map1, b: &cycle_map2, eq: true },
    DeepEqualTest { a: &cycle_map1, b: &cycle_map3, eq: false }
]

//go:linkname test_deep_equal reflect.TestDeepEqual
export function test_deep_equal(mutable t: &testing::T) {
    for (i, test) in deep_equal_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            if test.b == Self {} {
                test.b = test.a
            }
            {
                let r = deep_equal(test.a, test.b)
                if r != test.eq {
                    t.errorf("DeepEqual(%#v, %#v) = %v, want %v", test.a, test.b, r, test.eq)
                }
            }
        })
    }
}

//go:linkname test_type_of reflect.TestTypeOf
export function test_type_of(mutable t: &testing::T) {
    {
        let typ = type_of(nil)
        if typ != nil {
            t.errorf("expected nil type for nil value; got %v", typ)
        }
    }
    for test in deep_equal_tests {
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

export struct Recursive {
    x: integer,
    r: &Recursive,
}

//go:linkname test_deep_equal_recursive_struct reflect.TestDeepEqualRecursiveStruct
export function test_deep_equal_recursive_struct(mutable t: &testing::T) {
    let mutable a = &Recursive {}
    let mutable b = &Recursive {}
    *a = Recursive { x: 12, r: a }
    *b = Recursive { x: 12, r: b }
    if not deep_equal(a, b) {
        t.error("DeepEqual(recursive same) = false, want true")
    }
}

struct Complex {
    a: integer,
    b: [&Complex; 3],
    c: &string,
    d: {float: float},
}

//go:linkname test_deep_equal_complex_struct reflect.TestDeepEqualComplexStruct
export function test_deep_equal_complex_struct(mutable t: &testing::T) {
    let m = ({float: float})::new()
    let mutable stra = "hello"
    let mutable strb = "hello"
    let mutable a = &Complex {}
    let mutable b = &Complex {}
    *a = Complex { a: 5, b: ([&Complex; 3]) { a, b, a }, c: &stra, d: m }
    *b = Complex { a: 5, b: ([&Complex; 3]) { b, a, a }, c: &strb, d: m }
    if not deep_equal(a, b) {
        t.error("DeepEqual(complex same) = false, want true")
    }
}

//go:linkname test_deep_equal_complex_struct_inequality reflect.TestDeepEqualComplexStructInequality
export function test_deep_equal_complex_struct_inequality(mutable t: &testing::T) {
    let m = ({float: float})::new()
    let mutable stra = "hello"
    let mutable strb = "helloo"
    let mutable a = &Complex {}
    let mutable b = &Complex {}
    *a = Complex { a: 5, b: ([&Complex; 3]) { a, b, a }, c: &stra, d: m }
    *b = Complex { a: 5, b: ([&Complex; 3]) { b, a, a }, c: &strb, d: m }
    if deep_equal(a, b) {
        t.error("DeepEqual(complex different) = true, want false")
    }
}

export struct UnexpT {
    m: {integer: integer},
}

//go:linkname test_deep_equal_unexported_map reflect.TestDeepEqualUnexportedMap
export function test_deep_equal_unexported_map(mutable t: &testing::T) {
    let mutable x1 = UnexpT { m: { 1: 2 } }
    let mutable x2 = UnexpT { m: { 1: 2 } }
    if not deep_equal(&x1, &x2) {
        t.error("DeepEqual(x1, x2) = false, want true")
    }
    let mutable y1 = UnexpT { m: { 2: 3 } }
    if deep_equal(&x1, &y1) {
        t.error("DeepEqual(x1, y1) = true, want false")
    }
}

//go:linkname deep_equal_perf_tests reflect.deepEqualPerfTests
let deep_equal_perf_tests: [struct { x: any, y: any }] = [
    struct { x: any, y: any } { x: 99 as int8, y: 99 as int8 },
    struct { x: any, y: any } { x: ([int8]) { 99 }, y: ([int8]) { 99 } },
    struct { x: any, y: any } { x: 99 as int16, y: 99 as int16 },
    struct { x: any, y: any } { x: ([int16]) { 99 }, y: ([int16]) { 99 } },
    struct { x: any, y: any } { x: 99 as int32, y: 99 as int32 },
    struct { x: any, y: any } { x: ([int32]) { 99 }, y: ([int32]) { 99 } },
    struct { x: any, y: any } { x: 99 as int64, y: 99 as int64 },
    struct { x: any, y: any } { x: ([int64]) { 99 }, y: ([int64]) { 99 } },
    struct { x: any, y: any } { x: 999999 as integer, y: 999999 as integer },
    struct { x: any, y: any } { x: ([integer]) { 999999 }, y: ([integer]) { 999999 } },
    struct { x: any, y: any } { x: 99 as uint8, y: 99 as uint8 },
    struct { x: any, y: any } { x: ([uint8]) { 99 }, y: ([uint8]) { 99 } },
    struct { x: any, y: any } { x: 99 as uint16, y: 99 as uint16 },
    struct { x: any, y: any } { x: ([uint16]) { 99 }, y: ([uint16]) { 99 } },
    struct { x: any, y: any } { x: 99 as uint32, y: 99 as uint32 },
    struct { x: any, y: any } { x: ([uint32]) { 99 }, y: ([uint32]) { 99 } },
    struct { x: any, y: any } { x: 99 as uint64, y: 99 as uint64 },
    struct { x: any, y: any } { x: ([uint64]) { 99 }, y: ([uint64]) { 99 } },
    struct { x: any, y: any } { x: 999999 as uint, y: 999999 as uint },
    struct { x: any, y: any } { x: ([uint]) { 999999 }, y: ([uint]) { 999999 } },
    struct { x: any, y: any } { x: 999999 as uintptr, y: 999999 as uintptr },
    struct { x: any, y: any } { x: ([uintptr]) { 999999 }, y: ([uintptr]) { 999999 } },
    struct { x: any, y: any } { x: 1.414 as float32, y: 1.414 as float32 },
    struct { x: any, y: any } { x: ([float32]) { 1.414 }, y: ([float32]) { 1.414 } },
    struct { x: any, y: any } { x: 1.414 as float, y: 1.414 as float },
    struct { x: any, y: any } { x: ([float]) { 1.414 }, y: ([float]) { 1.414 } },
    struct { x: any, y: any } { x: 1.414 as complex32, y: 1.414 as complex32 },
    struct { x: any, y: any } { x: ([complex32]) { 1.414 }, y: ([complex32]) { 1.414 } },
    struct { x: any, y: any } { x: 1.414 as complex64, y: 1.414 as complex64 },
    struct { x: any, y: any } { x: ([complex64]) { 1.414 }, y: ([complex64]) { 1.414 } },
    struct { x: any, y: any } { x: true, y: true },
    struct { x: any, y: any } { x: ([boolean]) { true }, y: ([boolean]) { true } },
    struct { x: any, y: any } { x: "abcdef", y: "abcdef" },
    struct { x: any, y: any } { x: ([string]) { "abcdef" }, y: ([string]) { "abcdef" } },
    struct { x: any, y: any } { x: "abcdef" as [byte], y: "abcdef" as [byte] },
    struct { x: any, y: any } { x: ([[byte]]) { "abcdef" as [byte] }, y: ([[byte]]) { "abcdef" as [byte] } },
    struct { x: any, y: any } { x: ([byte; 6]) { 'a', 'b', 'c', 'a', 'b', 'c' }, y: ([byte; 6]) { 'a', 'b', 'c', 'a', 'b', 'c' } },
    struct { x: any, y: any } { x: ([[byte; 6]]) { ([byte; 6]) { 'a', 'b', 'c', 'a', 'b', 'c' } }, y: ([[byte; 6]]) { ([byte; 6]) { 'a', 'b', 'c', 'a', 'b', 'c' } } }
]

//go:linkname test_deep_equal_allocs reflect.TestDeepEqualAllocs
export function test_deep_equal_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    for tt in deep_equal_perf_tests {
        t.run(value_of(tt.x).type().string(), function(mutable t: &testing::T) {
            let got = testing::allocs_per_run(100, function() {
                if not deep_equal(tt.x, tt.y) {
                    t.errorf("DeepEqual(%v, %v)=false", tt.x, tt.y)
                }
            })
            if got as integer != 0 {
                t.errorf("DeepEqual(%v, %v) allocated %d times", tt.x, tt.y, got as integer)
            }
        })
    }
}

//go:linkname check2nd_field reflect.check2ndField
function check2nd_field(x: any, offs: uintptr, mutable t: &testing::T) {
    let s = value_of(x)
    let f = s.type().field(1)
    if f.offset != offs {
        t.error("mismatched offsets in structure alignment:", f.offset, offs)
    }
}

//go:linkname test_alignment reflect.TestAlignment
// Check that structure alignment & offsets viewed through reflect agree with those
// from the compiler itself.
export function test_alignment(t: &testing::T) {
    struct T1inner {
        a: integer,
    }
    struct T1 {
        export t1inner: T1inner,
        f: integer,
    }
    struct T2inner {
        a: integer,
        b: integer,
    }
    struct T2 {
        export t2inner: T2inner,
        f: integer,
    }
    let mutable x = T1 { t1inner: T1inner { a: 2 }, f: 17 }
    check2nd_field(x, ((&x.f) as unsafe::Pointer as uintptr) - ((&x) as unsafe::Pointer as uintptr), t)
    let mutable x1 = T2 { t2inner: T2inner { a: 2, b: 3 }, f: 17 }
    check2nd_field(x1, ((&x1.f) as unsafe::Pointer as uintptr) - ((&x1) as unsafe::Pointer as uintptr), t)
}

//go:linkname nil_val reflect.Nil
export function nil_val(a: any, mutable t: &testing::T) {
    let n = value_of(a).field(0)
    if not n.is_nil() {
        t.errorf("%v should be nil", a)
    }
}

//go:linkname not_nil reflect.NotNil
export function not_nil(a: any, mutable t: &testing::T) {
    let n = value_of(a).field(0)
    if n.is_nil() {
        t.errorf("value of type %v should not be nil", value_of(a).type().string())
    }
}

//go:linkname test_is_nil reflect.TestIsNil
export function test_is_nil(t: &testing::T) {
    let do_nil: [any] = [
        struct { x: &integer } {}, struct { x: any } {}, struct { x: {string: integer} } {},
        struct { x: () -> boolean } {}, struct { x: Channel<integer> } {},
        struct { x: [string] } {}, struct { x: unsafe::Pointer } {}
    ]
    for ts in do_nil {
        let ty = type_of(ts).field(0).type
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

function set_field<S, V>(mutable in: S, offset: uintptr, value: V) -> S {
    *(unsafe::add((&in) as unsafe::Pointer, offset) as &V) = value
    return in
}

//go:linkname test_is_zero reflect.TestIsZero
export function test_is_zero(mutable t: &testing::T) {
    for (i_1, tt) in [struct { x: any, want: boolean } { x: true, want: false }, struct { x: any, want: boolean } { x: false, want: true }, struct { x: any, want: boolean } { x: 0 as integer, want: true }, struct { x: any, want: boolean } { x: 1 as integer, want: false }, struct { x: any, want: boolean } { x: 0 as int8, want: true }, struct { x: any, want: boolean } { x: 1 as int8, want: false }, struct { x: any, want: boolean } { x: 0 as int16, want: true }, struct { x: any, want: boolean } { x: 1 as int16, want: false }, struct { x: any, want: boolean } { x: 0 as int32, want: true }, struct { x: any, want: boolean } { x: 1 as int32, want: false }, struct { x: any, want: boolean } { x: 0 as int64, want: true }, struct { x: any, want: boolean } { x: 1 as int64, want: false }, struct { x: any, want: boolean } { x: 0 as uint, want: true }, struct { x: any, want: boolean } { x: 1 as uint, want: false }, struct { x: any, want: boolean } { x: 0 as uint8, want: true }, struct { x: any, want: boolean } { x: 1 as uint8, want: false }, struct { x: any, want: boolean } { x: 0 as uint16, want: true }, struct { x: any, want: boolean } { x: 1 as uint16, want: false }, struct { x: any, want: boolean } { x: 0 as uint32, want: true }, struct { x: any, want: boolean } { x: 1 as uint32, want: false }, struct { x: any, want: boolean } { x: 0 as uint64, want: true }, struct { x: any, want: boolean } { x: 1 as uint64, want: false }, struct { x: any, want: boolean } { x: 0 as float32, want: true }, struct { x: any, want: boolean } { x: 1.2 as float32, want: false }, struct { x: any, want: boolean } { x: 0 as float, want: true }, struct { x: any, want: boolean } { x: 1.2 as float, want: false }, struct { x: any, want: boolean } { x: math::copysign(0, -1), want: true }, struct { x: any, want: boolean } { x: 0 as complex32, want: true }, struct { x: any, want: boolean } { x: 1.2 as complex32, want: false }, struct { x: any, want: boolean } { x: 0 as complex64, want: true }, struct { x: any, want: boolean } { x: 1.2 as complex64, want: false }, struct { x: any, want: boolean } { x: complex(math::copysign(0, -1), 0), want: true }, struct { x: any, want: boolean } { x: complex(0, math::copysign(0, -1)), want: true }, struct { x: any, want: boolean } { x: complex(math::copysign(0, -1), math::copysign(0, -1)), want: true }, struct { x: any, want: boolean } { x: 0 as uintptr, want: true }, struct { x: any, want: boolean } { x: 128 as uintptr, want: false }, struct { x: any, want: boolean } { x: zero(type_of(([string; 5])::zero())).interface(), want: true }, struct { x: any, want: boolean } { x: ([string; 5])::zero(), want: true }, struct { x: any, want: boolean } { x: ([string; 5]) { "", "", "", "a", "" }, want: false }, struct { x: any, want: boolean } { x: ([&integer; 1])::zero(), want: true }, struct { x: any, want: boolean } { x: ([&integer; 1]) { &integer::zero() }, want: false }, struct { x: any, want: boolean } { x: ([[integer]; 3])::zero(), want: true }, struct { x: any, want: boolean } { x: ([[integer]; 3]) { [1] }, want: false }, struct { x: any, want: boolean } { x: ([byte; 1 << 12])::zero(), want: true }, struct { x: any, want: boolean } { x: ([byte; 1 << 12]) { 1 }, want: false }, struct { x: any, want: boolean } { x: ([struct { p: &integer }; 1])::zero(), want: true }, struct { x: any, want: boolean } { x: ([struct { p: &integer }; 1]) { struct { p: &integer } { p: &integer::zero() } }, want: false }, struct { x: any, want: boolean } { x: ([Value; 3])::zero(), want: true }, struct { x: any, want: boolean } { x: ([Value; 3]) { reflect::Value {}, value_of(0), reflect::Value {} }, want: false }, struct { x: any, want: boolean } { x: nil as Channel<string>, want: true }, struct { x: any, want: boolean } { x: Channel<string>::new(), want: false }, struct { x: any, want: boolean } { x: time::after(1), want: false }, struct { x: any, want: boolean } { x: nil as () -> unit, want: true }, struct { x: any, want: boolean } { x: new, want: false }, struct { x: any, want: boolean } { x: new(type_of(&Error::zero()).elem()).elem(), want: true }, struct { x: any, want: boolean } { x: strings::new_reader("") as io::Reader, want: false }, struct { x: any, want: boolean } { x: nil as {string: string}, want: true }, struct { x: any, want: boolean } { x: ({string: string})::new(), want: false }, struct { x: any, want: boolean } { x: ({string: string})::new(), want: false }, struct { x: any, want: boolean } { x: nil as &() -> unit, want: true }, struct { x: any, want: boolean } { x: nil as &integer, want: true }, struct { x: any, want: boolean } { x: &integer::zero(), want: false }, struct { x: any, want: boolean } { x: nil as [string], want: false }, struct { x: any, want: boolean } { x: nil as [string], want: true }, struct { x: any, want: boolean } { x: ([string])::with_length(0), want: false }, struct { x: any, want: boolean } { x: "", want: true }, struct { x: any, want: boolean } { x: "not-zero", want: false }, struct { x: any, want: boolean } { x: T {}, want: true }, struct { x: any, want: boolean } { x: T { a: 123, b: 456.75, c: "hello", d: &i }, want: false }, struct { x: any, want: boolean } { x: struct { p: &integer } {}, want: true }, struct { x: any, want: boolean } { x: struct { p: &integer } { p: &integer::zero() }, want: false }, struct { x: any, want: boolean } { x: struct { s: [integer] } {}, want: true }, struct { x: any, want: boolean } { x: struct { s: [integer] } { s: [1] }, want: false }, struct { x: any, want: boolean } { x: Anon_all_test_0 {}, want: true }, struct { x: any, want: boolean } { x: Anon_all_test_1 { value: value_of(0) }, want: false }, struct { x: any, want: boolean } { x: struct { _uintptr: uintptr, a: uintptr, _uintptr_1: uintptr } {}, want: true }, struct { x: any, want: boolean } { x: set_field(struct { _uintptr: uintptr, a: uintptr, _uintptr_1: uintptr } {}, 0 * unsafe::sizeof(0 as uintptr), 1), want: true }, struct { x: any, want: boolean } { x: set_field(struct { _uintptr: uintptr, a: uintptr, _uintptr_1: uintptr } {}, 1 * unsafe::sizeof(0 as uintptr), 1), want: false }, struct { x: any, want: boolean } { x: set_field(struct { _uintptr: uintptr, a: uintptr, _uintptr_1: uintptr } {}, 2 * unsafe::sizeof(0 as uintptr), 1), want: true }, struct { x: any, want: boolean } { x: struct { _pad0: () -> unit, a: () -> unit, _pad1: () -> unit } {}, want: true }, struct { x: any, want: boolean } { x: set_field(struct { _pad0: () -> unit, a: () -> unit, _pad1: () -> unit } {}, 0 * unsafe::sizeof(nil as () -> unit), function() {
    }), want: true }, struct { x: any, want: boolean } { x: set_field(struct { _pad0: () -> unit, a: () -> unit, _pad1: () -> unit } {}, 1 * unsafe::sizeof(nil as () -> unit), function() {
    }), want: false }, struct { x: any, want: boolean } { x: set_field(struct { _pad0: () -> unit, a: () -> unit, _pad1: () -> unit } {}, 2 * unsafe::sizeof(nil as () -> unit), function() {
    }), want: true }, struct { x: any, want: boolean } { x: struct { a: [S; 256] } {}, want: true }, struct { x: any, want: boolean } { x: struct { a: [S; 256] } { a: ([S; 256]) { S {}, S {}, S { i1: 1 }, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {}, S {} } }, want: false }, struct { x: any, want: boolean } { x: struct { a: [float32; 256] } {}, want: true }, struct { x: any, want: boolean } { x: struct { a: [float32; 256] } { a: ([float32; 256]) { 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0 } }, want: false }, struct { x: any, want: boolean } { x: struct { _pad0: [S; 256], a: [S; 256] } {}, want: true }, struct { x: any, want: boolean } { x: set_field(struct { _pad0: [S; 256], a: [S; 256] } {}, 0 * unsafe::sizeof(0 as int64), 1 as int64), want: true }, struct { x: any, want: boolean } { x: nil as unsafe::Pointer, want: true }, struct { x: any, want: boolean } { x: (&integer::zero()) as unsafe::Pointer, want: false }] {
        let mutable x: Value = reflect::Value {}
        {
            let (v, ok) = try_as<Value>(tt.x)
            if ok {
                x = v
            } else {
                x = value_of(tt.x)
            }
        }
        let b = x.is_zero()
        if b != tt.want {
            t.errorf("%d: IsZero((%s)(%+v)) = %t, want %t", i_1, x.kind(), tt.x, b, tt.want)
        }
        if not zero(type_of(tt.x)).is_zero() {
            t.errorf("%d: IsZero(Zero(TypeOf((%s)(%+v)))) is false", i_1, x.kind(), tt.x)
        }
        let p = new(x.type()).elem()
        p.set(x)
        p.set_zero()
        if not p.is_zero() {
            t.errorf("%d: IsZero((%s)(%+v)) is true after SetZero", i_1, p.kind(), tt.x)
        }
    }
    function() {
        defer function() {
            {
                let r = recover()
                if r == nil {
                    t.error("should panic for invalid value")
                }
            }
        }()
        Value {}.is_zero()
    }()
}

//go:linkname test_internal_is_zero reflect.TestInternalIsZero
export function test_internal_is_zero(t: &testing::T) {
    let b = ([byte])::with_length(512)
    {
        let mutable a = 0
        while a < 8 {
            {
                let mutable i = 1
                while i <= 512 - a {
                    internal_is_zero(b[a..<a + i])
                    i += 1
                }
            }
            a += 1
        }
    }
}

//go:linkname test_interface_extraction reflect.TestInterfaceExtraction
export function test_interface_extraction(mutable t: &testing::T) {
    let mutable s = struct { export w: io::Writer } {}
    s.w = os::stdout
    let v = indirect(value_of(&s)).field(0).interface()
    if v != assert_as<any>(s.w) {
        t.error("Interface() on interface: ", v, s.w)
    }
}

//go:linkname test_nil_ptr_value_sub reflect.TestNilPtrValueSub
export function test_nil_ptr_value_sub(mutable t: &testing::T) {
    let pi: &integer = nil
    {
        let pv = value_of(pi)
        if pv.elem().is_valid() {
            t.error("ValueOf((*int)(nil)).Elem().IsValid()")
        }
    }
}

//go:linkname test_map reflect.TestMap
export function test_map(mutable t: &testing::T) {
    let mutable m = { "a": 1, "b": 2 }
    let mutable mv = value_of(m)
    {
        let n = mv.len()
        if n != m.length() {
            t.errorf("Len = %d, want %d", n, m.length())
        }
    }
    let keys = mv.map_keys()
    let newmap = make_map(mv.type())
    for (k, v) in m {
        let mutable seen = false
        for kv in keys {
            if kv.string() == k {
                seen = true
                break
            }
        }
        if not seen {
            t.errorf("Missing key %q", k)
        }
        let vv = mv.map_index(value_of(k))
        {
            let vi = vv.int()
            if vi != v as int64 {
                t.errorf("Key %q: have value %d, want %d", k, vi, v)
            }
        }
        newmap.set_map_index(value_of(k), value_of(v))
    }
    let vv = mv.map_index(value_of("not-present"))
    if vv.is_valid() {
        t.errorf("Invalid key: got non-nil value %s", value_to_string(vv))
    }
    let newm = assert_as<{string: integer}>(newmap.interface())
    if newm.length() != m.length() {
        t.errorf("length after copy: newm=%d, m=%d", newm.length(), m.length())
    }
    for (k, v) in newm {
        let (mv, ok) = m[k]
        if mv != v {
            t.errorf("newm[%q] = %d, but m[%q] = %d, %v", k, v, k, mv, ok)
        }
    }
    newmap.set_map_index(value_of("a"), Value {})
    let (v, ok) = newm["a"]
    if ok {
        t.errorf("newm[\"a\"] = %d after delete", v)
    }
    mv = value_of(&m).elem()
    mv.set(zero(mv.type()))
    if m != nil {
        t.errorf("mv.Set(nil) failed")
    }
    type S = string
    should_panic("not assignable", function() {
        mv.map_index(value_of("key" as S))
    })
    should_panic("not assignable", function() {
        mv.set_map_index(value_of("key" as S), value_of(0))
    })
}

//go:linkname test_nil_map reflect.TestNilMap
export function test_nil_map(mutable t: &testing::T) {
    let m: {string: integer} = nil
    let mv = value_of(m)
    let keys = mv.map_keys()
    if keys.length() != 0 {
        t.errorf(">0 keys for nil map: %v", keys)
    }
    let mutable x = mv.map_index(value_of("hello"))
    if x.kind() != INVALID {
        t.errorf("m.MapIndex(\"hello\") for nil map = %v, want Invalid Value", x)
    }
    let mbig: {string: [byte; 10 << 20]} = nil
    x = value_of(mbig).map_index(value_of("hello"))
    if x.kind() != INVALID {
        t.errorf("mbig.MapIndex(\"hello\") for nil map = %v, want Invalid Value", x)
    }
    mv.set_map_index(value_of("hi"), Value {})
}

//go:linkname test_chan reflect.TestChan
export function test_chan(mutable t: &testing::T) {
    {
        let mutable loop_count = 0
        while loop_count < 2 {
            let mutable c: Channel<integer> = nil
            let mutable cv: Value = reflect::Value {}
            when loop_count is {
                1 => {
                    c = Channel<integer>::new(1)
                    cv = value_of(c)
                }
                0 => {
                    cv = make_chan(type_of(c), 1)
                    c = assert_as<Channel<integer>>(cv.interface())
                }
            }
            cv.send(value_of(2))
            {
                let i = c.receive()
                if i != 2 {
                    t.errorf("reflect Send 2, native recv %d", i)
                }
            }
            c.send(3)
            {
                let (i, ok) = cv.recv()
                if i.int() != 3 or not ok {
                    t.errorf("native send 3, reflect Recv %d, %t", i.int(), ok)
                }
            }
            let (mutable val, mutable ok) = cv.try_recv()
            if val.is_valid() or ok {
                t.errorf("TryRecv on empty chan: %s, %t", value_to_string(val), ok)
            }
            c.send(4)
            (val, ok) = cv.try_recv()
            if not val.is_valid() {
                t.errorf("TryRecv on ready chan got nil")
            } else {
                {
                    let i = val.int()
                    if i != 4 or not ok {
                        t.errorf("native send 4, TryRecv %d, %t", i, ok)
                    }
                }
            }
            c.send(100)
            ok = cv.try_send(value_of(5))
            let mutable i = c.receive()
            if ok {
                t.errorf("TrySend on full chan succeeded: value %d", i)
            }
            ok = cv.try_send(value_of(6))
            if not ok {
                t.errorf("TrySend on empty chan failed")
                wait race {
                    let x = c.receive() => {
                        t.errorf("TrySend failed but it did send %d", x)
                    }
                    _ => {
                    }
                }
            } else {
                {
                    i = c.receive()
                    if i != 6 {
                        t.errorf("TrySend 6, recv %d", i)
                    }
                }
            }
            c.send(123)
            cv.close()
            {
                let (i, ok) = cv.recv()
                if i.int() != 123 or not ok {
                    t.errorf("send 123 then close; Recv %d, %t", i.int(), ok)
                }
            }
            {
                let (i, ok) = cv.recv()
                if i.int() != 0 or ok {
                    t.errorf("after close Recv %d, %t", i.int(), ok)
                }
            }
            should_panic("", function() {
                let c = Channel<integer>::new(1)
                let cv = value_of(c)
                cv.close()
            })
            loop_count += 1
        }
    }
    let mutable c: Channel<integer> = nil
    let mutable cv = make_chan(type_of(c), 0)
    c = assert_as<Channel<integer>>(cv.interface())
    if cv.try_send(value_of(7)) {
        t.errorf("TrySend on sync chan succeeded")
    }
    {
        let (v, ok) = cv.try_recv()
        if v.is_valid() or ok {
            t.errorf("TryRecv on sync chan succeeded: isvalid=%v ok=%v", v.is_valid(), ok)
        }
    }
    cv = make_chan(type_of(c), 10)
    c = assert_as<Channel<integer>>(cv.interface())
    {
        let mutable i = 0
        while i < 3 {
            c.send(i)
            i += 1
        }
    }
    {
        let l = cv.len()
        let m = cv.cap()
        if l != c.length() or m != c.capacity() {
            t.errorf("Len/Cap = %d/%d want %d/%d", l, m, c.length(), c.capacity())
        }
    }
}

// CaseInfo describes a single case in a select test.
struct CaseInfo {
    desc: string,
    can_select: boolean,
    recv: Value,
    closed: boolean,
    helper: () -> unit,
    panic: boolean,
}

let allselect = flag::bool_val("allselect", false, "exhaustive select test")

//go:linkname test_select reflect.TestSelect
export function test_select(mutable t: &testing::T) {
    select_watch.once.do(function() {
        concurrently { select_watcher() }
    })
    let mutable x = Exhaustive {}
    let mutable nch = 0
    let newop = function(n: integer, cap: integer) -> (Value, Value) {
        let mutable ch: Value = reflect::Value {}
        let mutable val: Value = reflect::Value {}
        nch += 1
        if nch % 101 % 2 == 1 {
            let c = Channel<integer>::new(cap)
            ch = value_of(c)
            val = value_of(n)
        } else {
            let c = Channel<string>::new(cap)
            ch = value_of(c)
            val = value_of(fmt::sprint(n))
        }
        return (ch, val)
    }
    {
        let mutable n = 0
        while x.next() {
            if testing::short() and n >= 1000 {
                break
            }
            if n >= 100000 and not (*allselect) {
                break
            }
            if n % 100000 == 0 and testing::verbose() {
                println("TestSelect", n)
            }
            let mutable cases: [SelectCase] = nil
            let mutable info: [CaseInfo] = nil
            if x.maybe() {
                let (ch, val) = newop(cases.length(), 1)
                cases = cases.appending(SelectCase { dir: SELECT_SEND, chan: ch, send: val })
                info = info.appending(CaseInfo { desc: "ready send", can_select: true })
            }
            if x.maybe() {
                let (ch, val) = newop(cases.length(), 1)
                ch.send(val)
                cases = cases.appending(SelectCase { dir: SELECT_RECV, chan: ch })
                info = info.appending(CaseInfo { desc: "ready recv", can_select: true, recv: val })
            }
            if x.maybe() {
                let (ch, val) = newop(cases.length(), 0)
                cases = cases.appending(SelectCase { dir: SELECT_SEND, chan: ch, send: val })
                if x.maybe() {
                    let f = function() {
                        ch.recv()
                    }
                    info = info.appending(CaseInfo { desc: "blocking send", helper: f })
                } else {
                    info = info.appending(CaseInfo { desc: "blocking send" })
                }
            }
            if x.maybe() {
                let (ch, val) = newop(cases.length(), 0)
                cases = cases.appending(SelectCase { dir: SELECT_RECV, chan: ch })
                if x.maybe() {
                    let f = function() {
                        ch.send(val)
                    }
                    info = info.appending(CaseInfo { desc: "blocking recv", recv: val, helper: f })
                } else {
                    info = info.appending(CaseInfo { desc: "blocking recv" })
                }
            }
            if x.maybe() {
                let mutable val: Value = reflect::Value {}
                if x.maybe() {
                    val = value_of(100)
                }
                cases = cases.appending(SelectCase { dir: SELECT_SEND, send: val })
                info = info.appending(CaseInfo { desc: "zero Chan send" })
            }
            if x.maybe() {
                cases = cases.appending(SelectCase { dir: SELECT_RECV })
                info = info.appending(CaseInfo { desc: "zero Chan recv" })
            }
            if x.maybe() {
                cases = cases.appending(SelectCase { dir: SELECT_SEND, chan: value_of(nil as Channel<integer>), send: value_of(101) })
                info = info.appending(CaseInfo { desc: "nil Chan send" })
            }
            if x.maybe() {
                cases = cases.appending(SelectCase { dir: SELECT_RECV, chan: value_of(nil as Channel<integer>) })
                info = info.appending(CaseInfo { desc: "nil Chan recv" })
            }
            if x.maybe() {
                let ch = Channel<integer>::new()
                ch.close()
                cases = cases.appending(SelectCase { dir: SELECT_SEND, chan: value_of(ch), send: value_of(101) })
                info = info.appending(CaseInfo { desc: "closed Chan send", can_select: true, panic: true })
            }
            if x.maybe() {
                let (ch, mutable val) = newop(cases.length(), 0)
                ch.close()
                val = zero(val.type())
                cases = cases.appending(SelectCase { dir: SELECT_RECV, chan: ch })
                info = info.appending(CaseInfo { desc: "closed Chan recv", can_select: true, closed: true, recv: val })
            }
            let mutable helper: () -> unit = nil
            let mutable num_can_select = 0
            let mutable can_proceed = false
            let mutable can_block = true
            let mutable can_panic = false
            let mutable helpers: [integer] = []
            for (i, c) in info {
                if c.can_select {
                    can_proceed = true
                    can_block = false
                    num_can_select += 1
                    if c.panic {
                        can_panic = true
                    }
                } else if c.helper != nil {
                    can_proceed = true
                    helpers = helpers.appending(i)
                }
            }
            if not can_proceed or x.maybe() {
                cases = cases.appending(SelectCase { dir: SELECT_DEFAULT })
                info = info.appending(CaseInfo { desc: "default", can_select: can_block })
                num_can_select += 1
            } else if can_block {
                let mutable cas = &info[helpers[x.choose(helpers.length())]]
                helper = cas.helper
                cas.can_select = true
                num_can_select += 1
            }
            {
                let mutable loop_count = 0
                while loop_count < 2 {
                    let i = x.choose(cases.length())
                    let j = x.choose(cases.length())
                    (cases[i], cases[j]) = (cases[j], cases[i])
                    (info[i], info[j]) = (info[j], info[i])
                    loop_count += 1
                }
            }
            if helper != nil {
                let mutable pause = 10 * time::MICROSECOND
                if testing::short() {
                    pause = 100 * time::MICROSECOND
                }
                time::after_func(pause, helper)
            }
            let (i, recv, recv_ok, panic_err) = run_select(cases, info)
            if panic_err != nil and not can_panic {
                t.fatalf("%s\npanicked unexpectedly: %v", fmt_select(info), panic_err)
            }
            if panic_err == nil and can_panic and num_can_select == 1 {
                t.fatalf("%s\nselected #%d incorrectly (should panic)", fmt_select(info), i)
            }
            if panic_err != nil {
                n += 1
                continue
            }
            let cas = info[i]
            if not cas.can_select {
                let mutable recv_str = ""
                if recv.is_valid() {
                    recv_str = fmt::sprintf(", received %v, %v", recv.interface(), recv_ok)
                }
                t.fatalf("%s\nselected #%d incorrectly%s", fmt_select(info), i, recv_str)
            }
            if cas.panic {
                t.fatalf("%s\nselected #%d incorrectly (case should panic)", fmt_select(info), i)
            }
            if cases[i].dir == SELECT_RECV {
                if not recv.is_valid() {
                    t.fatalf("%s\nselected #%d but got %v, %v, want %v, %v", fmt_select(info), i, recv, recv_ok, cas.recv.interface(), not cas.closed)
                }
                if not cas.recv.is_valid() {
                    t.fatalf("%s\nselected #%d but internal error: missing recv value", fmt_select(info), i)
                }
                if recv.interface() != cas.recv.interface() or recv_ok != not cas.closed {
                    if recv.interface() == cas.recv.interface() and recv_ok == not cas.closed {
                        t.fatalf("%s\nselected #%d, got %#v, %v, and DeepEqual is broken on %T", fmt_select(info), i, recv.interface(), recv_ok, recv.interface())
                    }
                    t.fatalf("%s\nselected #%d but got %#v, %v, want %#v, %v", fmt_select(info), i, recv.interface(), recv_ok, cas.recv.interface(), not cas.closed)
                }
            } else {
                if recv.is_valid() or recv_ok {
                    t.fatalf("%s\nselected #%d but got %v, %v, want %v, %v", fmt_select(info), i, recv, recv_ok, Value {}, false)
                }
            }
            n += 1
        }
    }
}

//go:linkname test_select_max_cases reflect.TestSelectMaxCases
export function test_select_max_cases(mutable t: &testing::T) {
    let mutable s_cases: [SelectCase] = nil
    let channel = Channel<integer>::new()
    channel.close()
    {
        let mutable i = 0
        while i < 65536 {
            s_cases = s_cases.appending(SelectCase { dir: SELECT_RECV, chan: value_of(channel) })
            i += 1
        }
    }
    (_, _, _) = select(s_cases)
    s_cases = s_cases.appending(SelectCase { dir: SELECT_RECV, chan: value_of(channel) })
    defer function() {
        {
            let err = recover()
            if err != nil {
                if assert_as<string>(err) != "reflect.Select: too many cases (max 65536)" {
                    t.fatalf("unexpected error from select call with greater than max supported cases")
                }
            } else {
                t.fatalf("expected select call to panic with greater than max supported cases")
            }
        }
    }()
    (_, _, _) = select(s_cases)
}

//go:linkname test_select_nop reflect.TestSelectNop
export function test_select_nop(mutable t: &testing::T) {
    let (chosen, _, _) = select([reflect::SelectCase { dir: SELECT_DEFAULT }])
    if chosen != 0 {
        t.fatalf("expected Select to return 0, but got %#v", chosen)
    }
}

//go:linkname select_watch reflect.selectWatch
// select_watch and the selectWatcher are a watchdog mechanism for running Select.
// If the selectWatcher notices that the select has been blocked for >1 second, it prints
// an error describing the select and panics the entire test binary.
let mutable select_watch: struct { export mutex: sync::Mutex, once: sync::Once, now: time::Time, info: [CaseInfo] }

//go:linkname select_watcher reflect.selectWatcher
function select_watcher() {
    loop {
        time::sleep(1 * time::SECOND)
        select_watch.mutex.lock()
        if select_watch.info != nil and time::since(select_watch.now) > 10 * time::SECOND {
            fmt::fprintf(os::stderr, "TestSelect:\n%s blocked indefinitely\n", fmt_select(select_watch.info))
            panic("select stuck")
        }
        select_watch.mutex.unlock()
    }
}

//go:linkname run_select reflect.runSelect
// run_select runs a single select test.
// It returns the values returned by Select but also returns
// a panic value if the Select panics.
function run_select(cases: [SelectCase], info: [CaseInfo]) -> (integer, Value, boolean, any) {
    let mutable chosen: integer = 0
    let mutable recv: Value = reflect::Value {}
    let mutable recv_ok: boolean = false
    let mutable panic_err: any = nil
    defer function() {
        panic_err = recover()
        select_watch.mutex.lock()
        select_watch.info = nil
        select_watch.mutex.unlock()
    }()
    select_watch.mutex.lock()
    select_watch.now = time::now()
    select_watch.info = info
    select_watch.mutex.unlock()
    (chosen, recv, recv_ok) = select(cases)
    return (chosen, recv, recv_ok, panic_err)
}

//go:linkname fmt_select reflect.fmtSelect
// fmt_select formats the information about a single select test.
function fmt_select(info: [CaseInfo]) -> string {
    let mutable buf = strings::Builder {}
    fmt::fprintf(&buf, "\nselect {\n")
    for (i, cas) in info {
        fmt::fprintf(&buf, "%d: %s", i, cas.desc)
        if cas.recv.is_valid() {
            fmt::fprintf(&buf, " val=%#v", cas.recv.interface())
        }
        if cas.can_select {
            fmt::fprintf(&buf, " canselect")
        }
        if cas.panic {
            fmt::fprintf(&buf, " panic")
        }
        fmt::fprintf(&buf, "\n")
    }
    fmt::fprintf(&buf, "}")
    return buf.string()
}

type Two = [uintptr; 2]

// Difficult test for function call because of
// implicit padding between arguments.
function dummy(b: byte, c: integer, d: byte, e: Two, f: byte, g: float32, h: byte) -> (byte, integer, byte, Two, byte, float32, byte) {
    return (b, c, d, e, f, g, h)
}

//go:linkname test_func reflect.TestFunc
export function test_func(mutable t: &testing::T) {
    let ret = value_of(dummy).call([
        value_of(10 as byte), value_of(20), value_of(30 as byte), value_of(Two { 40, 50 }),
        value_of(60 as byte), value_of(70 as float32), value_of(80 as byte)
    ])
    if ret.length() != 7 {
        t.fatalf("Call returned %d values, want 7", ret.length())
    }
    let i = ret[0].uint() as byte
    let j = ret[1].int() as integer
    let k = ret[2].uint() as byte
    let l = assert_as<Two>(ret[3].interface())
    let m = ret[4].uint() as byte
    let n = ret[5].float() as float32
    let o = ret[6].uint() as byte
    if i != 10 or j != 20 or k != 30 or l != Two { 40, 50 } or m != 60 or n != 70 or o != 80 {
        t.errorf("Call returned %d, %d, %d, %v, %d, %g, %d; want 10, 20, 30, [40, 50], 60, 70, 80", i, j, k, l, m, n, o)
    }
    for (i, v) in ret {
        if v.can_addr() {
            t.errorf("result %d is addressable", i)
        }
    }
}

//go:linkname test_call_convert reflect.TestCallConvert
export function test_call_convert(mutable t: &testing::T) {
    let v = value_of(&io::ReadWriter::zero()).elem()
    let f = value_of(function(r: io::Reader) -> io::Reader {
        return r
    })
    let out = f.call([v])
    if out.length() != 1 or out[0].type() != type_of(&io::Reader::zero()).elem() or not out[0].is_nil() {
        t.errorf("expected [nil], got %v", out)
    }
}

struct EmptyStruct {}

struct NonEmptyStruct {
    member: integer,
}

//go:linkname return_empty reflect.returnEmpty
function return_empty() -> EmptyStruct {
    return EmptyStruct {}
}

//go:linkname takes_empty reflect.takesEmpty
function takes_empty(e: EmptyStruct) {
}

//go:linkname return_non_empty reflect.returnNonEmpty
function return_non_empty(i: integer) -> NonEmptyStruct {
    return NonEmptyStruct { member: i }
}

//go:linkname takes_non_empty reflect.takesNonEmpty
function takes_non_empty(n: NonEmptyStruct) -> integer {
    return n.member
}

//go:linkname test_call_with_struct reflect.TestCallWithStruct
export function test_call_with_struct(mutable t: &testing::T) {
    let mutable r = value_of(return_empty).call(nil)
    if r.length() != 1 or r[0].type() != type_of(EmptyStruct {}) {
        t.errorf("returning empty struct returned %#v instead", r)
    }
    r = value_of(takes_empty).call([value_of(EmptyStruct {})])
    if r.length() != 0 {
        t.errorf("takesEmpty returned values: %#v", r)
    }
    r = value_of(return_non_empty).call([value_of(42)])
    if r.length() != 1 or r[0].type() != type_of(NonEmptyStruct {}) or r[0].field(0).int() != 42 {
        t.errorf("returnNonEmpty returned %#v", r)
    }
    r = value_of(takes_non_empty).call([value_of(NonEmptyStruct { member: 42 })])
    if r.length() != 1 or r[0].type() != type_of(1) or r[0].int() != 42 {
        t.errorf("takesNonEmpty returned %#v", r)
    }
}

//go:linkname test_call_returns_empty reflect.TestCallReturnsEmpty
export function test_call_returns_empty(mutable t: &testing::T) {
    runtime::gc()
    let mutable cleaned_up = atomic::Uint32 {}
    let f = function() -> (EmptyStruct, &[int64; 2]) {
        let i = &([int64; 2])::zero()
        runtime::add_cleanup(i, function(mutable cu: &atomic::Uint32) {
            cu.store(1 as uint32)
        }, &cleaned_up)
        return (EmptyStruct {}, i)
    }
    let v = value_of(f).call(nil)[0]
    let timeout = time::after(5 * time::SECOND)
    while cleaned_up.load() == 0 {
        wait race {
            timeout.receive() => {
                t.fatal("cleanup did not run")
            }
            _ => {
            }
        }
        runtime::gosched()
        runtime::gc()
    }
    runtime::keep_alive(v)
}

//go:linkname test_make_func reflect.TestMakeFunc
export function test_make_func(mutable t: &testing::T) {
    let mutable f = dummy
    let fv = make_func(type_of(f), function(in: [Value]) -> [Value] {
        return in
    })
    value_of(&f).elem().set(fv)
    let g = dummy
    g(1, 2, 3, Two { 4, 5 }, 6, 7, 8)
    let (i, j, k, l, m, n, o) = f(10, 20, 30, Two { 40, 50 }, 60, 70, 80)
    if i != 10 or j != 20 or k != 30 or l != Two { 40, 50 } or m != 60 or n != 70 or o != 80 {
        t.errorf("Call returned %d, %d, %d, %v, %d, %g, %d; want 10, 20, 30, [40, 50], 60, 70, 80", i, j, k, l, m, n, o)
    }
}

//go:linkname test_make_func_interface reflect.TestMakeFuncInterface
export function test_make_func_interface(mutable t: &testing::T) {
    let mutable fn = function(i: integer) -> integer {
        return i
    }
    let incr = function(in: [Value]) -> [Value] {
        return [value_of((in[0].int() + 1) as integer)]
    }
    let fv = make_func(type_of(fn), incr)
    value_of(&fn).elem().set(fv)
    {
        let r = fn(2)
        if r != 3 {
            t.errorf("Call returned %d, want 3", r)
        }
    }
    {
        let r = fv.call([value_of(14)])[0].int()
        if r != 15 {
            t.errorf("Call returned %d, want 15", r)
        }
    }
    {
        let r = (assert_as<(integer) -> integer>(fv.interface()))(26)
        if r != 27 {
            t.errorf("Call returned %d, want 27", r)
        }
    }
}

//go:linkname test_make_func_variadic reflect.TestMakeFuncVariadic
export function test_make_func_variadic(mutable t: &testing::T) {
    let mutable fn = function(_: integer, is: [integer]...) -> [integer] {
        return nil
    }
    let fv = make_func(type_of(fn), function(in: [Value]) -> [Value] {
        return in[1..<2]
    })
    value_of(&fn).elem().set(fv)
    let mutable r = fn(1, 2, 3)
    if r[0] != 2 or r[1] != 3 {
        t.errorf("Call returned [%v, %v]; want 2, 3", r[0], r[1])
    }
    r = fn(1, [2, 3]...)
    if r[0] != 2 or r[1] != 3 {
        t.errorf("Call returned [%v, %v]; want 2, 3", r[0], r[1])
    }
    r = assert_as<[integer]>(fv.call([value_of(1), value_of(2), value_of(3)])[0].interface())
    if r[0] != 2 or r[1] != 3 {
        t.errorf("Call returned [%v, %v]; want 2, 3", r[0], r[1])
    }
    r = assert_as<[integer]>(fv.call_slice([value_of(1), value_of(([integer]) { 2, 3 })])[0].interface())
    if r[0] != 2 or r[1] != 3 {
        t.errorf("Call returned [%v, %v]; want 2, 3", r[0], r[1])
    }
    let f = assert_as<(integer, [integer]) -> [integer]>(fv.interface())
    r = f(1, 2, 3)
    if r[0] != 2 or r[1] != 3 {
        t.errorf("Call returned [%v, %v]; want 2, 3", r[0], r[1])
    }
    r = f(1, [2, 3]...)
    if r[0] != 2 or r[1] != 3 {
        t.errorf("Call returned [%v, %v]; want 2, 3", r[0], r[1])
    }
}

// Dummy type that implements io.WriteCloser
export struct WC {}

export function (w: &WC).write(p: [byte]) -> (integer, Error) {
    return (0, nil)
}

export function (w: &WC).close() -> Error {
    return nil
}

//go:linkname test_make_func_valid_return_assignments reflect.TestMakeFuncValidReturnAssignments
export function test_make_func_valid_return_assignments(t: &testing::T) {
    let mutable f: () -> Error = nil
    f = assert_as<() -> Error>(make_func(type_of(f), function(_: [Value]) -> [Value] {
        return [value_of(io::eof)]
    }).interface())
    f()
    let mutable g: () -> io::Writer = nil
    g = assert_as<() -> io::Writer>(make_func(type_of(g), function(_: [Value]) -> [Value] {
        let mutable w: io::WriteCloser = &WC {}
        return [value_of(&w).elem()]
    }).interface())
    g()
    let mutable h: () -> Channel<integer> = nil
    h = assert_as<() -> Channel<integer>>(make_func(type_of(h), function(_: [Value]) -> [Value] {
        return [value_of(Channel<integer>::new())]
    }).interface())
    h()
    // Unnamed types should be promotable to named types.
    struct T {
        a: integer,
        b: integer,
        c: integer,
    }
    let mutable i: () -> T = nil
    i = assert_as<() -> T>(make_func(type_of(i), function(_: [Value]) -> [Value] {
        return [value_of(struct { a: integer, b: integer, c: integer } { a: 1, b: 2, c: 3 })]
    }).interface())
    i()
}

//go:linkname test_make_func_invalid_return_assignments reflect.TestMakeFuncInvalidReturnAssignments
export function test_make_func_invalid_return_assignments(t: &testing::T) {
    should_panic("", function() {
        let mutable f: () -> Error = nil
        f = assert_as<() -> Error>(make_func(type_of(f), function(_: [Value]) -> [Value] {
            return [value_of(7 as integer)]
        }).interface())
        f()
    })
    should_panic("", function() {
        let mutable f: () -> io::ReadWriteCloser = nil
        f = assert_as<() -> io::ReadWriteCloser>(make_func(type_of(f), function(_: [Value]) -> [Value] {
            let mutable w: io::WriteCloser = &WC {}
            return [value_of(&w).elem()]
        }).interface())
        f()
    })
    should_panic("", function() {
        let mutable f: () -> Channel<integer> = nil
        f = assert_as<() -> Channel<integer>>(make_func(type_of(f), function(_: [Value]) -> [Value] {
            let c: Channel<integer> = Channel<integer>::new()
            return [value_of(c)]
        }).interface())
        f()
    })
    should_panic("", function() {
        struct T {
            a: integer,
            b: integer,
            c: integer,
        }
        struct U {
            a: integer,
            b: integer,
            c: integer,
        }
        let mutable f: () -> T = nil
        f = assert_as<() -> T>(make_func(type_of(f), function(_: [Value]) -> [Value] {
            return [value_of(U { a: 1, b: 2, c: 3 })]
        }).interface())
        f()
    })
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

// This will be index 5.
export function (p: &Point).int64_method(x: int64) -> int64 {
    return x
}

// This will be index 6.
export function (p: &Point).int32_method(x: int32) -> int32 {
    return x
}

//go:linkname test_method reflect.TestMethod
export function test_method(mutable t: &testing::T) {
    let mutable p = Point { x: 3, y: 4 }
    let mutable i = type_of(p).method(1).func.call([value_of(p), value_of(10)])[0].int()
    if i != 250 {
        t.errorf("Type Method returned %d; want 250", i)
    }
    let (mutable m, mutable ok) = type_of(p).method_by_name("Dist")
    if not ok {
        t.fatalf("method by name failed")
    }
    i = m.func.call([value_of(p), value_of(11)])[0].int()
    if i != 275 {
        t.errorf("Type MethodByName returned %d; want 275", i)
    }
    (m, ok) = type_of(p).method_by_name("NoArgs")
    if not ok {
        t.fatalf("method by name failed")
    }
    let mutable n = m.func.call([value_of(p)]).length()
    if n != 0 {
        t.errorf("NoArgs returned %d values; want 0", n)
    }
    i = type_of(&p).method(1).func.call([value_of(&p), value_of(12)])[0].int()
    if i != 300 {
        t.errorf("Pointer Type Method returned %d; want 300", i)
    }
    (m, ok) = type_of(&p).method_by_name("Dist")
    if not ok {
        t.fatalf("ptr method by name failed")
    }
    i = m.func.call([value_of(&p), value_of(13)])[0].int()
    if i != 325 {
        t.errorf("Pointer Type MethodByName returned %d; want 325", i)
    }
    (m, ok) = type_of(&p).method_by_name("NoArgs")
    if not ok {
        t.fatalf("method by name failed")
    }
    n = m.func.call([value_of(&p)]).length()
    if n != 0 {
        t.errorf("NoArgs returned %d values; want 0", n)
    }
    (_, ok) = type_of(&p).method_by_name("AA")
    if ok {
        t.errorf("MethodByName(\"AA\") should have failed")
    }
    (_, ok) = type_of(&p).method_by_name("ZZ")
    if ok {
        t.errorf("MethodByName(\"ZZ\") should have failed")
    }
    let tfunc = type_of(nil as (integer) -> integer)
    let mutable v = value_of(p).method(1)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Value Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = v.call([value_of(14)])[0].int()
    if i != 350 {
        t.errorf("Value Method returned %d; want 350", i)
    }
    v = value_of(p).method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Value MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = v.call([value_of(15)])[0].int()
    if i != 375 {
        t.errorf("Value MethodByName returned %d; want 375", i)
    }
    v = value_of(p).method_by_name("NoArgs")
    v.call(nil)
    v = value_of(&p).method(1)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Pointer Value Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = v.call([value_of(16)])[0].int()
    if i != 400 {
        t.errorf("Pointer Value Method returned %d; want 400", i)
    }
    v = value_of(&p).method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Pointer Value MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = v.call([value_of(17)])[0].int()
    if i != 425 {
        t.errorf("Pointer Value MethodByName returned %d; want 425", i)
    }
    v = value_of(&p).method_by_name("NoArgs")
    v.call(nil)
    let mutable x: interface { function dist(_: integer) -> integer } = p
    let pv = value_of(&x).elem()
    v = pv.method(0)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Interface Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = v.call([value_of(18)])[0].int()
    if i != 450 {
        t.errorf("Interface Method returned %d; want 450", i)
    }
    v = pv.method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Interface MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = v.call([value_of(19)])[0].int()
    if i != 475 {
        t.errorf("Interface MethodByName returned %d; want 475", i)
    }
}

//go:linkname test_method_value reflect.TestMethodValue
export function test_method_value(mutable t: &testing::T) {
    let mutable p = Point { x: 3, y: 4 }
    let mutable i: int64 = 0
    {
        let p1 = value_of(Point { x: 1, y: 1 }).method(1)
        let p2 = value_of(Point { x: 2, y: 2 }).method(1)
        if p1.pointer() != p2.pointer() {
            t.errorf("methodValueCall mismatched: %v - %v", p1, p2)
        }
    }
    let tfunc = type_of(nil as (integer) -> integer)
    let mutable v = value_of(p).method(1)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Value Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(10)])[0].int()
    if i != 250 {
        t.errorf("Value Method returned %d; want 250", i)
    }
    v = value_of(p).method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Value MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(11)])[0].int()
    if i != 275 {
        t.errorf("Value MethodByName returned %d; want 275", i)
    }
    v = value_of(p).method_by_name("NoArgs")
    value_of(v.interface()).call(nil)
    (assert_as<() -> unit>(v.interface()))()
    v = value_of(&p).method(1)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Pointer Value Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(12)])[0].int()
    if i != 300 {
        t.errorf("Pointer Value Method returned %d; want 300", i)
    }
    v = value_of(&p).method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Pointer Value MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(13)])[0].int()
    if i != 325 {
        t.errorf("Pointer Value MethodByName returned %d; want 325", i)
    }
    v = value_of(&p).method_by_name("NoArgs")
    value_of(v.interface()).call(nil)
    (assert_as<() -> unit>(v.interface()))()
    let mutable pp = &p
    v = value_of(&pp).elem().method(1)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Pointer Pointer Value Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(14)])[0].int()
    if i != 350 {
        t.errorf("Pointer Pointer Value Method returned %d; want 350", i)
    }
    v = value_of(&pp).elem().method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Pointer Pointer Value MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(15)])[0].int()
    if i != 375 {
        t.errorf("Pointer Pointer Value MethodByName returned %d; want 375", i)
    }
    let s = struct { export x: interface { function dist(_: integer) -> integer } } { x: p }
    let pv = value_of(s).field(0)
    v = pv.method(0)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Interface Method Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(16)])[0].int()
    if i != 400 {
        t.errorf("Interface Method returned %d; want 400", i)
    }
    v = pv.method_by_name("Dist")
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Interface MethodByName Type is %s; want %s", tt, tfunc)
        }
    }
    i = value_of(v.interface()).call([value_of(17)])[0].int()
    if i != 425 {
        t.errorf("Interface MethodByName returned %d; want 425", i)
    }
    let m64 = assert_as<(int64) -> int64>(value_of(&p).method_by_name("Int64Method").interface())
    {
        let x = m64(123)
        if x != 123 {
            t.errorf("Int64Method returned %d; want 123", x)
        }
    }
    let m32 = assert_as<(int32) -> int32>(value_of(&p).method_by_name("Int32Method").interface())
    {
        let x = m32(456)
        if x != 456 {
            t.errorf("Int32Method returned %d; want 456", x)
        }
    }
}

//go:linkname test_variadic_method_value reflect.TestVariadicMethodValue
export function test_variadic_method_value(mutable t: &testing::T) {
    let p = Point { x: 3, y: 4 }
    let points: [Point] = [Point { x: 20, y: 21 }, Point { x: 22, y: 23 }, Point { x: 24, y: 25 }]
    let want = p.total_dist(points[0], points[1], points[2]) as int64
    let mutable tfunc = type_of(nil as (Point, [Point]) -> integer)
    {
        let tt = type_of(p).method(4).type
        if tt != tfunc {
            t.errorf("Variadic Method Type from TypeOf is %s; want %s", tt, tfunc)
        }
    }
    tfunc = type_of(nil as ([Point]) -> integer)
    let v = value_of(p).method(4)
    {
        let tt = v.type()
        if tt != tfunc {
            t.errorf("Variadic Method Type is %s; want %s", tt, tfunc)
        }
    }
    let mutable i = value_of(v.interface()).call([value_of(points[0]), value_of(points[1]), value_of(points[2])])[0].int()
    if i != want {
        t.errorf("Variadic Method returned %d; want %d", i, want)
    }
    i = value_of(v.interface()).call_slice([value_of(points)])[0].int()
    if i != want {
        t.errorf("Variadic Method CallSlice returned %d; want %d", i, want)
    }
    let f = assert_as<([Point]) -> integer>(v.interface())
    i = f(points[0], points[1], points[2]) as int64
    if i != want {
        t.errorf("Variadic Method Interface returned %d; want %d", i, want)
    }
    i = f(points...) as int64
    if i != want {
        t.errorf("Variadic Method Interface Slice returned %d; want %d", i, want)
    }
}

export struct DirectIfaceT {
    p: &integer,
}

export function (d: DirectIfaceT).m() -> integer {
    return *d.p
}

//go:linkname test_direct_iface_method reflect.TestDirectIfaceMethod
export function test_direct_iface_method(mutable t: &testing::T) {
    let mutable x = 42
    let mutable v = DirectIfaceT { p: &x }
    let mutable typ = type_of(v)
    let (mutable m, mutable ok) = typ.method_by_name("M")
    if not ok {
        t.fatalf("cannot find method M")
    }
    let mutable in: [Value] = [value_of(v)]
    let mutable out = m.func.call(in)
    {
        let got = out[0].int()
        if got != 42 {
            t.errorf("Call with value receiver got %d, want 42", got)
        }
    }
    let pv = &v
    typ = type_of(pv)
    (m, ok) = typ.method_by_name("M")
    if not ok {
        t.fatalf("cannot find method M")
    }
    in = [value_of(pv)]
    out = m.func.call(in)
    {
        let got = out[0].int()
        if got != 42 {
            t.errorf("Call with pointer receiver got %d, want 42", got)
        }
    }
}

export interface Tinter {
    function m(_: integer, _: byte) -> (byte, integer)
}

export type Tsmallv = byte

export function (v: Tsmallv).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v as integer))
}

export type Tsmallp = byte

export function (p: &Tsmallp).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + ((*p) as integer))
}

export type Twordv = uintptr

export function (v: Twordv).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v as integer))
}

export type Twordp = uintptr

export function (p: &Twordp).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + ((*p) as integer))
}

export type Tbigv = [uintptr; 2]

export function (v: Tbigv).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (v[0] as integer) + (v[1] as integer))
}

export type Tbigp = [uintptr; 2]

export function (p: &Tbigp).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + (p[0] as integer) + (p[1] as integer))
}

interface Tinter_inner {
    private function m(_: integer, _: byte) -> (byte, integer)
}

export struct Tm1 {
    export tm2: Tm2,
}

export function (self_recv: Tm1).m(x: integer, b: byte) -> (byte, integer) {
    return self_recv.tm2.tm3.tm4.m(x, b)
}

export struct Tm2 {
    export tm3: &Tm3,
}

export function (self_recv: Tm2).m(x: integer, b: byte) -> (byte, integer) {
    return self_recv.tm3.tm4.m(x, b)
}

export struct Tm3 {
    export tm4: &Tm4,
}

export function (self_recv: Tm3).m(x: integer, b: byte) -> (byte, integer) {
    return self_recv.tm4.m(x, b)
}

export struct Tm4 {}

export function (t4: Tm4).m(x: integer, b: byte) -> (byte, integer) {
    return (b, x + 40)
}

//go:linkname test_method5 reflect.TestMethod5
export function test_method5(mutable t: &testing::T) {
    let check_f = function(name: string, f: (integer, byte) -> (byte, integer), inc: integer) {
        let (b, x) = f(1000, 99)
        if b != 99 or x != 1000 + inc {
            t.errorf("%s(1000, 99) = %v, %v, want 99, %v", name, b, x, 1000 + inc)
        }
    }
    let check_v = function(name: string, i: Value, inc: integer) {
        let bx = i.method(0).call([value_of(1000), value_of(99 as byte)])
        let b = bx[0].interface()
        let x = bx[1].interface()
        if b != 99 as byte or x != 1000 + inc {
            t.errorf("direct %s.M(1000, 99) = %v, %v, want 99, %v", name, b, x, 1000 + inc)
        }
        check_f(name + ".M", assert_as<(integer, byte) -> (byte, integer)>(i.method(0).interface()), inc)
    }
    let tinter_type = type_of(&Tinter::zero()).elem()
    let check_i = function(name: string, i: any, inc: integer) {
        let v = value_of(i)
        check_v(name, v, inc)
        check_v("(i=" + name + ")", v.convert(tinter_type), inc)
    }
    let mutable sv = 1 as Tsmallv
    check_i("sv", sv, 1)
    check_i("&sv", &sv, 1)
    let mutable sp = 2 as Tsmallp
    check_i("&sp", &sp, 2)
    let mutable wv = 3 as Twordv
    check_i("wv", wv, 3)
    check_i("&wv", &wv, 3)
    let mutable wp = 4 as Twordp
    check_i("&wp", &wp, 4)
    let mutable bv = ([uintptr; 2]) { 5, 6 } as Tbigv
    check_i("bv", bv, 11)
    check_i("&bv", &bv, 11)
    let mutable bp = ([uintptr; 2]) { 7, 8 } as Tbigp
    check_i("&bp", &bp, 15)
    let mutable t4 = Tm4 {}
    let mutable t3 = Tm3 { tm4: &t4 }
    let mutable t2 = Tm2 { tm3: &t3 }
    let mutable t1 = Tm1 { tm2: t2 }
    check_i("t4", t4, 40)
    check_i("&t4", &t4, 40)
    check_i("t3", t3, 40)
    check_i("&t3", &t3, 40)
    check_i("t2", t2, 40)
    check_i("&t2", &t2, 40)
    check_i("t1", t1, 40)
    check_i("&t1", &t1, 40)
    let mutable tnil: Tinter = nil
    let vnil = value_of(&tnil).elem()
    should_panic("Method", function() {
        vnil.method(0)
    })
}

//go:linkname test_interface_set reflect.TestInterfaceSet
export function test_interface_set(mutable t: &testing::T) {
    let p = &Point { x: 3, y: 4 }
    let mutable s = struct { export i: any, export p: interface { function dist(_: integer) -> integer } } {}
    let sv = value_of(&s).elem()
    sv.field(0).set(value_of(p))
    {
        let q = assert_as<&Point>(s.i)
        if q != p {
            t.errorf("i: have %p want %p", q, p)
        }
    }
    let pv = sv.field(1)
    pv.set(value_of(p))
    {
        let q = assert_as<&Point>(s.p)
        if q != p {
            t.errorf("i: have %p want %p", q, p)
        }
    }
    let i = pv.method(0).call([value_of(10)])[0].int()
    if i != 250 {
        t.errorf("Interface Method returned %d; want 250", i)
    }
}

export struct T1 {
    a: string,
    int: integer,
}

//go:linkname test_anonymous_fields reflect.TestAnonymousFields
export function test_anonymous_fields(mutable t: &testing::T) {
    let mutable field: StructField = reflect::StructField {}
    let mutable ok: boolean = false
    let t1 = T1 {}
    let type1 = type_of(t1)
    {
        (field, ok) = type1.field_by_name("int")
        if not ok {
            t.fatal("no field 'int'")
        }
    }
    if field.index[0] != 1 {
        t.error("field index should be 1; is", field.index)
    }
}

export struct FTest {
    s: any,
    name: string,
    index: [integer],
    value: integer,
}

export struct D1 {
    d: integer,
}

export struct D2 {
    d: integer,
}

export struct S0 {
    export a: integer,
    export b: integer,
    export c: integer,
    export d1: D1,
    export d2: D2,
}

export struct S1 {
    export b: integer,
    export s0: S0,
}

export struct S2 {
    export a: integer,
    export s1: &S1,
}

export struct S1x {
    export s1: S1,
}

export struct S1y {
    export s1: S1,
}

export struct S3 {
    export s1x: S1x,
    export s2: S2,
    export d: integer,
    export e: integer,
    export s1y: &S1y,
}

export struct S4 {
    export s4: &S4,
    export a: integer,
}

// The X in S6 and S7 annihilate, but they also block the X in S8.S9.
export struct S5 {
    export s6: S6,
    export s7: S7,
    export s8: S8,
}

export struct S6 {
    export x: integer,
}

export type S7 = S6

export struct S8 {
    export s9: S9,
}

export struct S9 {
    export x: integer,
    export y: integer,
}

// The X in S11.S6 and S12.S6 annihilate, but they also block the X in S13.S8.S9.
export struct S10 {
    export s11: S11,
    export s12: S12,
    export s13: S13,
}

export struct S11 {
    export s6: S6,
}

export struct S12 {
    export s6: S6,
}

export struct S13 {
    export s8: S8,
}

// The X in S15.S11.S1 and S16.S11.S1 annihilate.
export struct S14 {
    export s15: S15,
    export s16: S16,
}

export struct S15 {
    export s11: S11,
}

export struct S16 {
    export s11: S11,
}

//go:linkname field_tests reflect.fieldTests
let field_tests: [FTest] = [
    FTest { s: struct {}, name: "", index: nil, value: 0 },
    FTest { s: struct {}, name: "Foo", index: nil, value: 0 },
    FTest { s: S0 { a: 'a' }, name: "A", index: [0], value: 'a' },
    FTest { s: S0 {}, name: "D", index: nil, value: 0 },
    FTest { s: S1 { s0: S0 { a: 'a' } }, name: "A", index: [1, 0], value: 'a' },
    FTest { s: S1 { b: 'b' }, name: "B", index: [0], value: 'b' },
    FTest { s: S1 {}, name: "S0", index: [1], value: 0 },
    FTest { s: S1 { s0: S0 { c: 'c' } }, name: "C", index: [1, 2], value: 'c' },
    FTest { s: S2 { a: 'a' }, name: "A", index: [0], value: 'a' },
    FTest { s: S2 {}, name: "S1", index: [1], value: 0 },
    FTest { s: S2 { s1: &S1 { b: 'b' } }, name: "B", index: [1, 0], value: 'b' },
    FTest { s: S2 { s1: &S1 { s0: S0 { c: 'c' } } }, name: "C", index: [1, 1, 2], value: 'c' },
    FTest { s: S2 {}, name: "D", index: nil, value: 0 },
    FTest { s: S3 {}, name: "S1", index: nil, value: 0 },
    FTest { s: S3 { s2: S2 { a: 'a' } }, name: "A", index: [1, 0], value: 'a' },
    FTest { s: S3 {}, name: "B", index: nil, value: 0 },
    FTest { s: S3 { d: 'd' }, name: "D", index: [2], value: 0 },
    FTest { s: S3 { e: 'e' }, name: "E", index: [3], value: 'e' },
    FTest { s: S4 { a: 'a' }, name: "A", index: [1], value: 'a' },
    FTest { s: S4 {}, name: "B", index: nil, value: 0 },
    FTest { s: S5 {}, name: "X", index: nil, value: 0 },
    FTest { s: S5 {}, name: "Y", index: [2, 0, 1], value: 0 },
    FTest { s: S10 {}, name: "X", index: nil, value: 0 },
    FTest { s: S10 {}, name: "Y", index: [2, 0, 0, 1], value: 0 },
    FTest { s: S14 {}, name: "X", index: nil, value: 0 }
]

//go:linkname test_field_by_index reflect.TestFieldByIndex
export function test_field_by_index(mutable t: &testing::T) {
    for test in field_tests {
        let s = type_of(test.s)
        let f = s.field_by_index(test.index)
        if f.name != "" {
            if test.index != nil {
                if f.name != test.name {
                    t.errorf("%s.%s found; want %s", s.name(), f.name, test.name)
                }
            } else {
                t.errorf("%s.%s found", s.name(), f.name)
            }
        } else if test.index.length() > 0 {
            t.errorf("%s.%s not found", s.name(), test.name)
        }
        if test.value != 0 {
            let v = value_of(test.s).field_by_index(test.index)
            if v.is_valid() {
                {
                    let (x, ok) = try_as<integer>(v.interface())
                    if ok {
                        if x != test.value {
                            t.errorf("%s%v is %d; want %d", s.name(), test.index, x, test.value)
                        }
                    } else {
                        t.errorf("%s%v value not an int", s.name(), test.index)
                    }
                }
            } else {
                t.errorf("%s%v value not found", s.name(), test.index)
            }
        }
    }
}

//go:linkname test_field_by_name reflect.TestFieldByName
export function test_field_by_name(mutable t: &testing::T) {
    for test in field_tests {
        let s = type_of(test.s)
        let (f, found) = s.field_by_name(test.name)
        if found {
            if test.index != nil {
                if f.index.length() != test.index.length() {
                    t.errorf("%s.%s depth %d; want %d: %v vs %v", s.name(), test.name, f.index.length(), test.index.length(), f.index, test.index)
                } else {
                    for (i, x) in f.index {
                        if x != test.index[i] {
                            t.errorf("%s.%s.Index[%d] is %d; want %d", s.name(), test.name, i, x, test.index[i])
                        }
                    }
                }
            } else {
                t.errorf("%s.%s found", s.name(), f.name)
            }
        } else if test.index.length() > 0 {
            t.errorf("%s.%s not found", s.name(), test.name)
        }
        if test.value != 0 {
            let v = value_of(test.s).field_by_name(test.name)
            if v.is_valid() {
                {
                    let (x, ok) = try_as<integer>(v.interface())
                    if ok {
                        if x != test.value {
                            t.errorf("%s.%s is %d; want %d", s.name(), test.name, x, test.value)
                        }
                    } else {
                        t.errorf("%s.%s value not an int", s.name(), test.name)
                    }
                }
            } else {
                t.errorf("%s.%s value not found", s.name(), test.name)
            }
        }
    }
}

//go:linkname test_import_path reflect.TestImportPath
export function test_import_path(mutable t: &testing::T) {
    let tests: [struct { t: Type, path: string }] = [
        struct { t: reflect::Type, path: string } { t: type_of(&base64::Encoding {}).elem(), path: "encoding/base64" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as integer), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as int8), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as int16), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as int32), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as int64), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as uint), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as uint8), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as uint16), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as uint32), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as uint64), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as uintptr), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as float32), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as float), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as complex32), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as complex64), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as byte), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(0 as character), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as [byte]), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as [character]), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of("" as string), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &any).elem(), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &byte), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &character), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &int64), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(({string: integer})::new()), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &Error).elem(), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &Point), path: "" },
        struct { t: reflect::Type, path: string } { t: type_of(nil as &Point).elem(), path: "reflect_test" }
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

//go:linkname test_field_pkg_path reflect.TestFieldPkgPath
export function test_field_pkg_path(mutable t: &testing::T) {
    type X = integer
    let mutable typ = type_of(struct { export exported: string, unexported: string, export other_pkg_fields: OtherPkgFields, int: integer, x: &X } {})
    struct PkgpathTest {
        index: [integer],
        pkg_path: string,
        embedded: boolean,
        exported: boolean,
    }
    let check_pkg_path = function(name: string, s: [PkgpathTest]) {
        for test in s {
            let f = typ.field_by_index(test.index)
            {
                let got = f.pkg_path
                let want = test.pkg_path
                if got != want {
                    t.errorf("%s: Field(%d).PkgPath = %q, want %q", name, test.index, got, want)
                }
            }
            {
                let got = f.anonymous
                let want = test.embedded
                if got != want {
                    t.errorf("%s: Field(%d).Anonymous = %v, want %v", name, test.index, got, want)
                }
            }
            {
                let got = f.is_exported()
                let want = test.exported
                if got != want {
                    t.errorf("%s: Field(%d).IsExported = %v, want %v", name, test.index, got, want)
                }
            }
        }
    }
    check_pkg_path("testStruct", [
        PkgpathTest { index: [0], pkg_path: "", embedded: false, exported: true },
        PkgpathTest { index: [1], pkg_path: "reflect_test", embedded: false, exported: false },
        PkgpathTest { index: [2], pkg_path: "", embedded: true, exported: true },
        PkgpathTest { index: [2, 0], pkg_path: "", embedded: false, exported: true },
        PkgpathTest { index: [2, 1], pkg_path: "reflect", embedded: false, exported: false },
        PkgpathTest { index: [3], pkg_path: "reflect_test", embedded: true, exported: false },
        PkgpathTest { index: [4], pkg_path: "reflect_test", embedded: true, exported: false }
    ])
    type LocalOtherPkgFields = OtherPkgFields
    typ = type_of(LocalOtherPkgFields {})
    check_pkg_path("localOtherPkgFields", [PkgpathTest { index: [0], pkg_path: "", embedded: false, exported: true }, PkgpathTest { index: [1], pkg_path: "reflect", embedded: false, exported: false }])
}

//go:linkname test_method_pkg_path reflect.TestMethodPkgPath
export function test_method_pkg_path(mutable t: &testing::T) {
    interface I {
        private function x()
        function x()
    }
    let typ = type_of(nil as &interface { I; private function y(); function y() }).elem()
    let tests: [struct { name: string, pkg_path: string, exported: boolean }] = [struct { name: string, pkg_path: string, exported: boolean } { name: "X", pkg_path: "", exported: true }, struct { name: string, pkg_path: string, exported: boolean } { name: "Y", pkg_path: "", exported: true }, struct { name: string, pkg_path: string, exported: boolean } { name: "x", pkg_path: "reflect_test", exported: false }, struct { name: string, pkg_path: string, exported: boolean } { name: "y", pkg_path: "reflect_test", exported: false }]
    for test in tests {
        let (m, _) = typ.method_by_name(test.name)
        {
            let got = m.pkg_path
            let want = test.pkg_path
            if got != want {
                t.errorf("MethodByName(%q).PkgPath = %q, want %q", test.name, got, want)
            }
        }
        {
            let got = m.is_exported()
            let want = test.exported
            if got != want {
                t.errorf("MethodByName(%q).IsExported = %v, want %v", test.name, got, want)
            }
        }
    }
}

//go:linkname test_variadic_type reflect.TestVariadicType
export function test_variadic_type(mutable t: &testing::T) {
    let f: (integer, [float]) -> unit = nil
    let typ = type_of(f)
    if typ.num_in() == 2 and typ.in(0) == type_of(0 as integer) {
        let sl = typ.in(1)
        if sl.kind() == SLICE {
            if sl.elem() == type_of(0.0) {
                return
            }
        }
    }
    t.errorf("want NumIn() = 2, In(0) = int, In(1) = []float64")
    let mutable s = fmt::sprintf("have NumIn() = %d", typ.num_in())
    {
        let mutable i = 0
        while i < typ.num_in() {
            s += fmt::sprintf(", In(%d) = %s", i, typ.in(i))
            i += 1
        }
    }
    t.error(s)
}

struct Inner_inner {
    x: integer,
}

struct Outer_inner {
    y: integer,
    inner: Inner_inner,
}

export function (&Inner_inner).m() {
}

export function (&Outer_inner).m() {
}

//go:linkname test_nested_methods reflect.TestNestedMethods
export function test_nested_methods(mutable t: &testing::T) {
    let typ = type_of(nil as &Outer_inner)
    if typ.num_method() != 1 or typ.method(0).func.unsafe_pointer() != value_of((&Outer_inner)::m).unsafe_pointer() {
        t.errorf("Wrong method table for outer: (M=%p)", (&Outer_inner)::m)
        {
            let mutable i = 0
            while i < typ.num_method() {
                let m = typ.method(i)
                t.errorf("\t%d: %s %p\n", i, m.name, m.func.unsafe_pointer())
                i += 1
            }
        }
    }
}

struct Unexp {}

function (&Unexp).f() -> (int32, int8) {
    return (7, 7)
}

function (&Unexp).g() -> (int64, int8) {
    return (8, 8)
}

interface UnexpI {
    private function f() -> (int32, int8)
}

//go:linkname test_unexported_methods reflect.TestUnexportedMethods
export function test_unexported_methods(mutable t: &testing::T) {
    let mutable typ = type_of(&Unexp {})
    {
        let got = typ.num_method()
        if got != 0 {
            t.errorf("NumMethod=%d, want 0 satisfied methods", got)
        }
    }
    typ = type_of(nil as &UnexpI)
    {
        let got = typ.elem().num_method()
        if got != 1 {
            t.errorf("NumMethod=%d, want 1 satisfied methods", got)
        }
    }
}

export struct InnerInt {
    export x: integer,
}

export struct OuterInt {
    export y: integer,
    export inner_int: InnerInt,
}

export function (self_recv: &OuterInt).m() -> integer {
    return self_recv.inner_int.m()
}

export function (i: &InnerInt).m() -> integer {
    return i.x
}

//go:linkname test_embedded_methods reflect.TestEmbeddedMethods
export function test_embedded_methods(mutable t: &testing::T) {
    let typ = type_of(nil as &OuterInt)
    if typ.num_method() != 1 or typ.method(0).func.unsafe_pointer() != value_of((&OuterInt)::m).unsafe_pointer() {
        t.errorf("Wrong method table for OuterInt: (m=%p)", (&OuterInt)::m)
        {
            let mutable i = 0
            while i < typ.num_method() {
                let m = typ.method(i)
                t.errorf("\t%d: %s %p\n", i, m.name, m.func.unsafe_pointer())
                i += 1
            }
        }
    }
    let i = &InnerInt { x: 3 }
    {
        let v = value_of(i).method(0).call(nil)[0].int()
        if v != 3 {
            t.errorf("i.M() = %d, want 3", v)
        }
    }
    let o = &OuterInt { y: 1, inner_int: InnerInt { x: 2 } }
    {
        let v = value_of(o).method(0).call(nil)[0].int()
        if v != 2 {
            t.errorf("i.M() = %d, want 2", v)
        }
    }
    let f = (&OuterInt)::m
    {
        let v = f(o)
        if v != 2 {
            t.errorf("f(o) = %d, want 2", v)
        }
    }
}

export type FuncDDD = ([any]) -> Error

export function (f: FuncDDD).m() {
}

//go:linkname test_num_method_on_ddd reflect.TestNumMethodOnDDD
export function test_num_method_on_ddd(mutable t: &testing::T) {
    let rv = value_of(nil as FuncDDD)
    {
        let n = rv.num_method()
        if n != 1 {
            t.fatalf("NumMethod()=%d, want 1", n)
        }
    }
}

//go:linkname test_ptr_to reflect.TestPtrTo
export function test_ptr_to(mutable t: &testing::T) {
    let mutable x: unsafe::Pointer = nil
    let mutable y = &x
    let z = &y
    let mutable i: integer = 0
    let mutable typ = type_of(z)
    {
        i = 0
        while i < 100 {
            typ = pointer_to(typ)
            i += 1
        }
    }
    {
        i = 0
        while i < 100 {
            typ = typ.elem()
            i += 1
        }
    }
    if typ != type_of(z) {
        t.errorf("after 100 PointerTo and Elem, have %s, want %s", typ, type_of(z))
    }
}

//go:linkname test_ptr_to_gc reflect.TestPtrToGC
export function test_ptr_to_gc(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    let pt = pointer_to(tt)
    const N = 100
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = new(pt)
            let mutable p = &(&uintptr)::zero()
            *p = &uintptr::zero()
            **p = i as uintptr
            v.elem().set(value_of(p).convert(pt))
            x = x.appending(v.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let k = assert_as<uintptr>(value_of(xi).elem().elem().elem().interface())
        if k != i as uintptr {
            t.errorf("lost x[%d] = %d, want %d", i, k, i)
        }
    }
}

//go:linkname test_addr reflect.TestAddr
export function test_addr(mutable t: &testing::T) {
    let mutable p = struct { export x: integer, export y: integer } {}
    let mutable v = value_of(&p)
    v = v.elem()
    v = v.addr()
    v = v.elem()
    v = v.field(0)
    v.set_int(2)
    if p.x != 2 {
        t.errorf("Addr.Elem.Set failed to set value")
    }
    let mutable q = &p
    v = value_of(&q).elem()
    v = v.addr()
    v = v.elem()
    v = v.elem()
    v = v.addr()
    v = v.elem()
    v = v.field(0)
    v.set_int(3)
    if p.x != 3 {
        t.errorf("Addr.Elem.Set failed to set value")
    }
    let mutable qq = p
    v = value_of(&qq).elem()
    let v0 = v
    v = v.addr()
    v = v.elem()
    v = v.field(0)
    v.set_int(4)
    if p.x != 3 {
        t.errorf("somehow value Set changed original p")
    }
    p = assert_as<struct { export x: integer, export y: integer }>(v0.interface())
    if p.x != 4 {
        t.errorf("Addr.Elem.Set valued to set value in top value")
    }
    let mutable s = struct { export b: &boolean } {}
    let ps = value_of(&s).elem().field(0).addr().interface()
    *assert_as<&&boolean>(ps) = &boolean::zero()
    if s.b == nil {
        t.errorf("Addr.Interface direct assignment failed")
    }
}

//go:linkname no_alloc reflect.noAlloc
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

//go:linkname test_allocations reflect.TestAllocations
export function test_allocations(t: &testing::T) {
    no_alloc(t, 100, function(j: integer) {
        let mutable i: any = nil
        let mutable v: Value = reflect::Value {}
        i = 42 + j
        v = value_of(i)
        if v.int() as integer != 42 + j {
            panic("wrong int")
        }
    })
    no_alloc(t, 100, function(j: integer) {
        let mutable i: any = nil
        let mutable v: Value = reflect::Value {}
        i = ([integer; 3]) { j, j, j }
        v = value_of(i)
        if v.len() != 3 {
            panic("wrong length")
        }
    })
    no_alloc(t, 100, function(j: integer) {
        let mutable i: any = nil
        let mutable v: Value = reflect::Value {}
        i = function(j: integer) -> integer {
            return j
        }
        v = value_of(i)
        if (assert_as<(integer) -> integer>(v.interface()))(j) != j {
            panic("wrong result")
        }
    })
    if runtime::GOOS != "js" and runtime::GOOS != "wasip1" {
        let typ = type_for<struct { f: integer }>()
        no_alloc(t, 100, function(_: integer) {
            if typ.field(0).index[0] != 0 {
                panic("wrong field index")
            }
        })
    }
}

//go:linkname test_small_negative_int reflect.TestSmallNegativeInt
export function test_small_negative_int(mutable t: &testing::T) {
    let i = (-1) as int16
    let v = value_of(i)
    if v.int() != -1 {
        t.errorf("int16(-1).Int() returned %v", v.int())
    }
}

//go:linkname test_index reflect.TestIndex
export function test_index(mutable t: &testing::T) {
    let xs: [byte] = [1, 2, 3, 4, 5, 6, 7, 8]
    let mutable v = assert_as<byte>(value_of(xs).index(3).interface())
    if v != xs[3] {
        t.errorf("xs.Index(3) = %v; expected %v", v, xs[3])
    }
    let xa = ([byte; 8]) { 10, 20, 30, 40, 50, 60, 70, 80 }
    v = assert_as<byte>(value_of(xa).index(2).interface())
    if v != xa[2] {
        t.errorf("xa.Index(2) = %v; expected %v", v, xa[2])
    }
    let s = "0123456789"
    v = assert_as<byte>(value_of(s).index(3).interface())
    if v != s[3] {
        t.errorf("s.Index(3) = %v; expected %v", v, s[3])
    }
}

//go:linkname test_slice reflect.TestSlice
export function test_slice(mutable t: &testing::T) {
    let mutable xs = [1, 2, 3, 4, 5, 6, 7, 8]
    let mutable v = assert_as<[integer]>(value_of(xs).slice(3, 5).interface())
    if v.length() != 2 {
        t.errorf("len(xs.Slice(3, 5)) = %d", v.length())
    }
    if v.capacity() != 5 {
        t.errorf("cap(xs.Slice(3, 5)) = %d", v.capacity())
    }
    if not deep_equal(v[0..<5], xs[3..]) {
        t.errorf("xs.Slice(3, 5)[0:5] = %v", v[0..<5])
    }
    let mutable xa = ([integer; 8]) { 10, 20, 30, 40, 50, 60, 70, 80 }
    v = assert_as<[integer]>(value_of(&xa).elem().slice(2, 5).interface())
    if v.length() != 3 {
        t.errorf("len(xa.Slice(2, 5)) = %d", v.length())
    }
    if v.capacity() != 6 {
        t.errorf("cap(xa.Slice(2, 5)) = %d", v.capacity())
    }
    if not deep_equal(v[0..<6], xa[2..]) {
        t.errorf("xs.Slice(2, 5)[0:6] = %v", v[0..<6])
    }
    let s = "0123456789"
    let vs = assert_as<string>(value_of(s).slice(3, 5).interface())
    if vs != s[3..<5] {
        t.errorf("s.Slice(3, 5) = %q; expected %q", vs, s[3..<5])
    }
    let mutable rv = value_of(&xs).elem()
    rv = rv.slice(3, 4)
    let ptr2 = rv.unsafe_pointer()
    rv = rv.slice(5, 5)
    let ptr3 = rv.unsafe_pointer()
    if ptr3 != ptr2 {
        t.errorf("xs.Slice(3,4).Slice3(5,5).UnsafePointer() = %p, want %p", ptr3, ptr2)
    }
}

//go:linkname test_slice3 reflect.TestSlice3
export function test_slice3(mutable t: &testing::T) {
    let mutable xs = [1, 2, 3, 4, 5, 6, 7, 8]
    let mutable v = assert_as<[integer]>(value_of(xs).slice3(3, 5, 7).interface())
    if v.length() != 2 {
        t.errorf("len(xs.Slice3(3, 5, 7)) = %d", v.length())
    }
    if v.capacity() != 4 {
        t.errorf("cap(xs.Slice3(3, 5, 7)) = %d", v.capacity())
    }
    if not deep_equal(v[0..<4], xs[3..<7].clip()) {
        t.errorf("xs.Slice3(3, 5, 7)[0:4] = %v", v[0..<4])
    }
    let mutable rv = value_of(&xs).elem()
    should_panic("Slice3", function() {
        rv.slice3(1, 2, 1)
    })
    should_panic("Slice3", function() {
        rv.slice3(1, 1, 11)
    })
    should_panic("Slice3", function() {
        rv.slice3(2, 2, 1)
    })
    let mutable xa = ([integer; 8]) { 10, 20, 30, 40, 50, 60, 70, 80 }
    v = assert_as<[integer]>(value_of(&xa).elem().slice3(2, 5, 6).interface())
    if v.length() != 3 {
        t.errorf("len(xa.Slice(2, 5, 6)) = %d", v.length())
    }
    if v.capacity() != 4 {
        t.errorf("cap(xa.Slice(2, 5, 6)) = %d", v.capacity())
    }
    if not deep_equal(v[0..<4], xa[2..<6].clip()) {
        t.errorf("xs.Slice(2, 5, 6)[0:4] = %v", v[0..<4])
    }
    rv = value_of(&xa).elem()
    should_panic("Slice3", function() {
        rv.slice3(1, 2, 1)
    })
    should_panic("Slice3", function() {
        rv.slice3(1, 1, 11)
    })
    should_panic("Slice3", function() {
        rv.slice3(2, 2, 1)
    })
    let mutable s = "hello world"
    rv = value_of(&s).elem()
    should_panic("Slice3", function() {
        rv.slice3(1, 2, 3)
    })
    rv = value_of(&xs).elem()
    rv = rv.slice3(3, 5, 7)
    let ptr2 = rv.unsafe_pointer()
    rv = rv.slice3(4, 4, 4)
    let ptr3 = rv.unsafe_pointer()
    if ptr3 != ptr2 {
        t.errorf("xs.Slice3(3,5,7).Slice3(4,4,4).UnsafePointer() = %p, want %p", ptr3, ptr2)
    }
}

//go:linkname test_set_len_cap reflect.TestSetLenCap
export function test_set_len_cap(mutable t: &testing::T) {
    let mutable xs = [1, 2, 3, 4, 5, 6, 7, 8]
    let mutable xa = ([integer; 8]) { 10, 20, 30, 40, 50, 60, 70, 80 }
    let vs = value_of(&xs).elem()
    should_panic("SetLen", function() {
        vs.set_len(10)
    })
    should_panic("SetCap", function() {
        vs.set_cap(10)
    })
    should_panic("SetLen", function() {
        vs.set_len(-1)
    })
    should_panic("SetCap", function() {
        vs.set_cap(-1)
    })
    should_panic("SetCap", function() {
        vs.set_cap(6)
    })
    vs.set_len(5)
    if xs.length() != 5 or xs.capacity() != 8 {
        t.errorf("after SetLen(5), len, cap = %d, %d, want 5, 8", xs.length(), xs.capacity())
    }
    vs.set_cap(6)
    if xs.length() != 5 or xs.capacity() != 6 {
        t.errorf("after SetCap(6), len, cap = %d, %d, want 5, 6", xs.length(), xs.capacity())
    }
    vs.set_cap(5)
    if xs.length() != 5 or xs.capacity() != 5 {
        t.errorf("after SetCap(5), len, cap = %d, %d, want 5, 5", xs.length(), xs.capacity())
    }
    should_panic("SetCap", function() {
        vs.set_cap(4)
    })
    should_panic("SetLen", function() {
        vs.set_len(6)
    })
    let va = value_of(&xa).elem()
    should_panic("SetLen", function() {
        va.set_len(8)
    })
    should_panic("SetCap", function() {
        va.set_cap(8)
    })
}

//go:linkname test_variadic reflect.TestVariadic
export function test_variadic(mutable t: &testing::T) {
    let mutable b = strings::Builder {}
    let v = value_of
    b.reset()
    v(fmt::fprintf).call([v(&b), v("%s, %d world"), v("hello"), v(42)])
    if b.string() != "hello, 42 world" {
        t.errorf("after Fprintf Call: %q != %q", b.string(), "hello 42 world")
    }
    b.reset()
    v(fmt::fprintf).call_slice([v(&b), v("%s, %d world"), v(([any]) { "hello", 42 })])
    if b.string() != "hello, 42 world" {
        t.errorf("after Fprintf CallSlice: %q != %q", b.string(), "hello 42 world")
    }
}

//go:linkname test_func_arg reflect.TestFuncArg
export function test_func_arg(mutable t: &testing::T) {
    let f1 = function(i: integer, f: (integer) -> integer) -> integer {
        return f(i)
    }
    let f2 = function(i: integer) -> integer {
        return i + 1
    }
    let r = value_of(f1).call([value_of(100), value_of(f2)])
    if r[0].int() != 101 {
        t.errorf("function returned %d, want 101", r[0].int())
    }
}

//go:linkname test_struct_arg reflect.TestStructArg
export function test_struct_arg(mutable t: &testing::T) {
    struct Padded {
        export b: string,
        export c: int32,
    }
    let mutable got_a = Padded {}
    let mutable got_b: uint32 = 0
    let want_a = Padded { b: "3", c: 4 }
    let want_b = 5 as uint32
    let f = function(a: Padded, b: uint32) {
        (got_a, got_b) = (a, b)
    }
    value_of(f).call([value_of(want_a), value_of(want_b)])
    if got_a != want_a or got_b != want_b {
        t.errorf("function called with (%v, %v), want (%v, %v)", got_a, got_b, want_a, want_b)
    }
}

//go:linkname tag_get_tests reflect.tagGetTests
let tag_get_tests: [struct { export tag: StructTag, export key: string, export value: string }] = [
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "protobuf:\"PB(1,2)\"", key: "protobuf", value: "PB(1,2)" },
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "protobuf:\"PB(1,2)\"", key: "foo", value: "" },
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "protobuf:\"PB(1,2)\"", key: "rotobuf", value: "" },
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "protobuf:\"PB(1,2)\" json:\"name\"", key: "json", value: "name" },
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "protobuf:\"PB(1,2)\" json:\"name\"", key: "protobuf", value: "PB(1,2)" },
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "k0:\"values contain spaces\" k1:\"and\\ttabs\"", key: "k0", value: "values contain spaces" },
    struct { export tag: reflect::StructTag, export key: string, export value: string } { tag: "k0:\"values contain spaces\" k1:\"and\\ttabs\"", key: "k1", value: "and\ttabs" }
]

//go:linkname test_tag_get reflect.TestTagGet
export function test_tag_get(mutable t: &testing::T) {
    for tt in tag_get_tests {
        {
            let v = tt.tag.get(tt.key)
            if v != tt.value {
                t.errorf("StructTag(%#q).Get(%#q) = %#q, want %#q", tt.tag, tt.key, v, tt.value)
            }
        }
    }
}

//go:linkname test_bytes reflect.TestBytes
export function test_bytes(mutable t: &testing::T) {
    should_panic("on int Value", function() {
        value_of(0).bytes()
    })
    should_panic("of non-byte slice", function() {
        value_of(nil as [string]).bytes()
    })
    type S = [byte]
    let mutable x: S = [1, 2, 3, 4]
    let mutable y = value_of(x).bytes()
    if not bytes::equal(x, y) {
        t.fatalf("ValueOf(%v).Bytes() = %v", x, y)
    }
    if &x[0] != &y[0] {
        t.errorf("ValueOf(%p).Bytes() = %p", &x[0], &y[0])
    }
    type A = [byte; 4]
    let mutable a = A { 1, 2, 3, 4 }
    should_panic("unaddressable", function() {
        value_of(a).bytes()
    })
    should_panic("on ptr Value", function() {
        value_of(&a).bytes()
    })
    let mutable b = value_of(&a).elem().bytes()
    if not bytes::equal(a[..], y) {
        t.fatalf("ValueOf(%v).Bytes() = %v", a, b)
    }
    if &a[0] != &b[0] {
        t.errorf("ValueOf(%p).Bytes() = %p", &a[0], &b[0])
    }
    // Per issue #24746, it was decided that Bytes can be called on byte slices
    // that normally cannot be converted from per Go language semantics.
    type B = byte
    type SB = [B]
    type AB = [B; 4]
    value_of(([B]) { 1, 2, 3, 4 }).bytes()
    value_of(&([B; 4])::zero()).elem().bytes()
    value_of(SB { 1, 2, 3, 4 }).bytes()
    value_of(&AB::zero()).elem().bytes()
}

//go:linkname test_set_bytes reflect.TestSetBytes
export function test_set_bytes(mutable t: &testing::T) {
    type B = [byte]
    let mutable x: B = nil
    let mutable y: [byte] = [1, 2, 3, 4]
    value_of(&x).elem().set_bytes(y)
    if not bytes::equal(x, y) {
        t.fatalf("ValueOf(%v).Bytes() = %v", x, y)
    }
    if &x[0] != &y[0] {
        t.errorf("ValueOf(%p).Bytes() = %p", &x[0], &y[0])
    }
}

export struct Private {
    x: integer,
    y: &&integer,
    export z: integer,
}

function (p: &Private).m() {
}

struct Private_inner {
    export z: integer,
    z: integer,
    export s: string,
    export a: [Private; 1],
    export t: [Private],
}

export function (p: &Private_inner).p() {
}

export struct Public {
    export x: integer,
    export y: &&integer,
    export private: Private_inner,
}

export function (self_recv: &Public).p() {
    self_recv.private.p()
}

export function (p: &Public).m() {
}

//go:linkname test_unexported reflect.TestUnexported
export function test_unexported(t: &testing::T) {
    let mutable pub = Public {}
    pub.private.s = "S"
    pub.private.t = pub.private.a[..]
    let mutable v = value_of(&pub)
    is_valid(v.elem().field(0))
    is_valid(v.elem().field(1))
    is_valid(v.elem().field(2))
    is_valid(v.elem().field_by_name("X"))
    is_valid(v.elem().field_by_name("Y"))
    is_valid(v.elem().field_by_name("Z"))
    is_valid(v.type().method(0).func)
    let (mutable m, _) = v.type().method_by_name("M")
    is_valid(m.func)
    (m, _) = v.type().method_by_name("P")
    is_valid(m.func)
    is_non_nil(v.elem().field(0).interface())
    is_non_nil(v.elem().field(1).interface())
    is_non_nil(v.elem().field(2).field(2).index(0))
    is_non_nil(v.elem().field_by_name("X").interface())
    is_non_nil(v.elem().field_by_name("Y").interface())
    is_non_nil(v.elem().field_by_name("Z").interface())
    is_non_nil(v.elem().field_by_name("S").index(0).interface())
    is_non_nil(v.type().method(0).func.interface())
    (m, _) = v.type().method_by_name("P")
    is_non_nil(m.func.interface())
    let mutable priv = Private {}
    v = value_of(&priv)
    is_valid(v.elem().field(0))
    is_valid(v.elem().field(1))
    is_valid(v.elem().field_by_name("x"))
    is_valid(v.elem().field_by_name("y"))
    should_panic("Interface", function() {
        v.elem().field(0).interface()
    })
    should_panic("Interface", function() {
        v.elem().field(1).interface()
    })
    should_panic("Interface", function() {
        v.elem().field_by_name("x").interface()
    })
    should_panic("Interface", function() {
        v.elem().field_by_name("y").interface()
    })
    should_panic("Method", function() {
        v.type().method(0)
    })
}

//go:linkname test_set_panic reflect.TestSetPanic
export function test_set_panic(t: &testing::T) {
    let ok = function(f: () -> unit) {
        f()
    }
    let bad = function(f: () -> unit) {
        should_panic("Set", f)
    }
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
        clear(v.field(0))
    })
    bad(function() {
        clear(v.field(1))
    })
    bad(function() {
        clear(v.field(1).field(0))
    })
    bad(function() {
        clear(v.field(1).field(1))
    })
    bad(function() {
        clear(v.field(1).field(1).field(0))
    })
    bad(function() {
        clear(v.field(2))
    })
    bad(function() {
        clear(v.field(2).field(0))
    })
    bad(function() {
        clear(v.field(2).field(1))
    })
    bad(function() {
        clear(v.field(2).field(1).field(0))
    })
    bad(function() {
        clear(v.field(3))
    })
    bad(function() {
        clear(v.field(3).field(0))
    })
    bad(function() {
        clear(v.field(3).field(1))
    })
    bad(function() {
        clear(v.field(3).field(1).field(0))
    })
    bad(function() {
        clear(v.field(4))
    })
    bad(function() {
        clear(v.field(4).field(0))
    })
    bad(function() {
        clear(v.field(4).field(1))
    })
    bad(function() {
        clear(v.field(4).field(1).field(0))
    })
    bad(function() {
        clear(v.field(5))
    })
    bad(function() {
        clear(v.field(5).field(0))
    })
    bad(function() {
        clear(v.field(5).field(1))
    })
    bad(function() {
        clear(v.field(5).field(1).field(0))
    })
    bad(function() {
        clear(v.field(6))
    })
    bad(function() {
        clear(v.field(6).field(0))
    })
    bad(function() {
        clear(v.field(6).field(1))
    })
    bad(function() {
        clear(v.field(6).field(1).field(0))
    })
    v = value_of(&T {}).elem()
    ok(function() {
        clear(v.field(0))
    })
    bad(function() {
        clear(v.field(1))
    })
    ok(function() {
        clear(v.field(1).field(0))
    })
    bad(function() {
        clear(v.field(1).field(1))
    })
    ok(function() {
        clear(v.field(1).field(1).field(0))
    })
    ok(function() {
        clear(v.field(2))
    })
    ok(function() {
        clear(v.field(2).field(0))
    })
    bad(function() {
        clear(v.field(2).field(1))
    })
    bad(function() {
        clear(v.field(2).field(1).field(0))
    })
    ok(function() {
        clear(v.field(3))
    })
    ok(function() {
        clear(v.field(3).field(0))
    })
    bad(function() {
        clear(v.field(3).field(1))
    })
    ok(function() {
        clear(v.field(3).field(1).field(0))
    })
    ok(function() {
        clear(v.field(4))
    })
    ok(function() {
        clear(v.field(4).field(0))
    })
    bad(function() {
        clear(v.field(4).field(1))
    })
    bad(function() {
        clear(v.field(4).field(1).field(0))
    })
    bad(function() {
        clear(v.field(5))
    })
    bad(function() {
        clear(v.field(5).field(0))
    })
    bad(function() {
        clear(v.field(5).field(1))
    })
    bad(function() {
        clear(v.field(5).field(1).field(0))
    })
    bad(function() {
        clear(v.field(6))
    })
    bad(function() {
        clear(v.field(6).field(0))
    })
    bad(function() {
        clear(v.field(6).field(1))
    })
    bad(function() {
        clear(v.field(6).field(1).field(0))
    })
}

type Timp = integer

export function (t: Timp).w() {
}

export function (t: Timp).y() {
}

function (t: Timp).w_inner() {
}

function (t: Timp).y_inner() {
}

//go:linkname test_call_panic reflect.TestCallPanic
export function test_call_panic(t: &testing::T) {
    interface T0 {
        function w()
        private function w()
    }
    interface T1 {
        function y()
        private function y()
    }
    struct T2 {
        export t1: T1,
        t0: T0,
    }
    struct T {
        t0: T0,
        export t1: T1,
        export named_t0: T0,
        export named_t1: T1,
        export named_t2: T2,
        named_t0: T0,
        named_t1: T1,
        named_t2: T2,
    }
    let ok = function(f: () -> unit) {
        f()
    }
    let bad_call = function(f: () -> unit) {
        should_panic("Call", f)
    }
    let bad_method = function(f: () -> unit) {
        should_panic("Method", f)
    }
    let call = function(v: Value) {
        v.call(nil)
    }
    let i = 0 as Timp
    let v = value_of(T {
        t0: i,
        t1: i,
        named_t0: i,
        named_t1: i,
        named_t2: T2 { t1: i, t0: i },
        named_t0: i,
        named_t1: i,
        named_t2: T2 { t1: i, t0: i },
    })
    bad_call(function() {
        call(v.field(0).method(0))
    })
    bad_call(function() {
        call(v.field(0).elem().method(0))
    })
    bad_call(function() {
        call(v.field(0).method(1))
    })
    bad_method(function() {
        call(v.field(0).elem().method(2))
    })
    ok(function() {
        call(v.field(1).method(0))
    })
    ok(function() {
        call(v.field(1).elem().method(0))
    })
    bad_call(function() {
        call(v.field(1).method(1))
    })
    bad_method(function() {
        call(v.field(1).elem().method(2))
    })
    ok(function() {
        call(v.field(2).method(0))
    })
    ok(function() {
        call(v.field(2).elem().method(0))
    })
    bad_call(function() {
        call(v.field(2).method(1))
    })
    bad_method(function() {
        call(v.field(2).elem().method(2))
    })
    ok(function() {
        call(v.field(3).method(0))
    })
    ok(function() {
        call(v.field(3).elem().method(0))
    })
    bad_call(function() {
        call(v.field(3).method(1))
    })
    bad_method(function() {
        call(v.field(3).elem().method(3))
    })
    ok(function() {
        call(v.field(4).field(0).method(0))
    })
    ok(function() {
        call(v.field(4).field(0).elem().method(0))
    })
    bad_call(function() {
        call(v.field(4).field(1).method(0))
    })
    bad_call(function() {
        call(v.field(4).field(1).elem().method(0))
    })
    bad_call(function() {
        call(v.field(5).method(0))
    })
    bad_call(function() {
        call(v.field(5).elem().method(0))
    })
    bad_call(function() {
        call(v.field(5).method(1))
    })
    bad_method(function() {
        call(v.field(5).elem().method(2))
    })
    bad_call(function() {
        call(v.field(6).method(0))
    })
    bad_call(function() {
        call(v.field(6).elem().method(0))
    })
    bad_call(function() {
        call(v.field(6).method(0))
    })
    bad_call(function() {
        call(v.field(6).elem().method(0))
    })
    bad_call(function() {
        call(v.field(7).field(0).method(0))
    })
    bad_call(function() {
        call(v.field(7).field(0).elem().method(0))
    })
    bad_call(function() {
        call(v.field(7).field(1).method(0))
    })
    bad_call(function() {
        call(v.field(7).field(1).elem().method(0))
    })
}

//go:linkname test_value_panic reflect.TestValuePanic
export function test_value_panic(t: &testing::T) {
    let vo = value_of
    should_panic("reflect.Value.Addr of unaddressable value", function() {
        vo(0).addr()
    })
    should_panic("call of reflect.Value.Bool on float64 Value", function() {
        vo(0.0).bool()
    })
    should_panic("call of reflect.Value.Bytes on string Value", function() {
        vo("").bytes()
    })
    should_panic("call of reflect.Value.Call on bool Value", function() {
        vo(true).call(nil)
    })
    should_panic("call of reflect.Value.CallSlice on int Value", function() {
        vo(0).call_slice(nil)
    })
    should_panic("call of reflect.Value.Close on string Value", function() {
        vo("").close()
    })
    should_panic("call of reflect.Value.Complex on float64 Value", function() {
        vo(0.0).complex()
    })
    should_panic("call of reflect.Value.Elem on bool Value", function() {
        vo(false).elem()
    })
    should_panic("call of reflect.Value.Field on int Value", function() {
        vo(0).field(0)
    })
    should_panic("call of reflect.Value.Float on string Value", function() {
        vo("").float()
    })
    should_panic("call of reflect.Value.Index on float64 Value", function() {
        vo(0.0).index(0)
    })
    should_panic("call of reflect.Value.Int on bool Value", function() {
        vo(false).int()
    })
    should_panic("call of reflect.Value.IsNil on int Value", function() {
        vo(0).is_nil()
    })
    should_panic("call of reflect.Value.Len on bool Value", function() {
        vo(false).len()
    })
    should_panic("call of reflect.Value.MapIndex on float64 Value", function() {
        vo(0.0).map_index(vo(0.0))
    })
    should_panic("call of reflect.Value.MapKeys on string Value", function() {
        vo("").map_keys()
    })
    should_panic("call of reflect.Value.MapRange on int Value", function() {
        vo(0).map_range()
    })
    should_panic("call of reflect.Value.Method on zero Value", function() {
        vo(nil).method(0)
    })
    should_panic("call of reflect.Value.NumField on string Value", function() {
        vo("").num_field()
    })
    should_panic("call of reflect.Value.NumMethod on zero Value", function() {
        vo(nil).num_method()
    })
    should_panic("call of reflect.Value.OverflowComplex on float64 Value", function() {
        vo(0 as float).overflow_complex(0)
    })
    should_panic("call of reflect.Value.OverflowFloat on int64 Value", function() {
        vo(0 as int64).overflow_float(0)
    })
    should_panic("call of reflect.Value.OverflowInt on uint64 Value", function() {
        vo(0 as uint64).overflow_int(0)
    })
    should_panic("call of reflect.Value.OverflowUint on complex64 Value", function() {
        vo(0 as complex32).overflow_uint(0)
    })
    should_panic("call of reflect.Value.Recv on string Value", function() {
        vo("").recv()
    })
    should_panic("call of reflect.Value.Send on bool Value", function() {
        vo(true).send(vo(true))
    })
    should_panic("value of type string is not assignable to type bool", function() {
        vo(&boolean::zero()).elem().set(vo(""))
    })
    should_panic("call of reflect.Value.SetBool on string Value", function() {
        vo(&string::zero()).elem().set_bool(false)
    })
    should_panic("reflect.Value.SetBytes using unaddressable value", function() {
        vo("").set_bytes(nil)
    })
    should_panic("call of reflect.Value.SetCap on string Value", function() {
        vo(&string::zero()).elem().set_cap(0)
    })
    should_panic("call of reflect.Value.SetComplex on string Value", function() {
        vo(&string::zero()).elem().set_complex(0)
    })
    should_panic("call of reflect.Value.SetFloat on string Value", function() {
        vo(&string::zero()).elem().set_float(0)
    })
    should_panic("call of reflect.Value.SetInt on string Value", function() {
        vo(&string::zero()).elem().set_int(0)
    })
    should_panic("call of reflect.Value.SetLen on string Value", function() {
        vo(&string::zero()).elem().set_len(0)
    })
    should_panic("call of reflect.Value.SetString on int Value", function() {
        vo(&integer::zero()).elem().set_string("")
    })
    should_panic("reflect.Value.SetUint using unaddressable value", function() {
        vo(0.0).set_uint(0)
    })
    should_panic("call of reflect.Value.Slice on bool Value", function() {
        vo(true).slice(1, 2)
    })
    should_panic("call of reflect.Value.Slice3 on int Value", function() {
        vo(0).slice3(1, 2, 3)
    })
    should_panic("call of reflect.Value.TryRecv on bool Value", function() {
        vo(true).try_recv()
    })
    should_panic("call of reflect.Value.TrySend on string Value", function() {
        vo("").try_send(vo(""))
    })
    should_panic("call of reflect.Value.Uint on float64 Value", function() {
        vo(0.0).uint()
    })
}

//go:linkname should_panic reflect.shouldPanic
function should_panic(expect: string, f: () -> unit) {
    defer function() {
        let r = recover()
        if r == nil {
            panic("did not panic")
        }
        if expect != "" {
            let mutable s: string = ""
            {
                let r = r
                when r is {
                    string as r => {
                        s = r
                    }
                    &ValueError as r => {
                        s = r.error()
                    }
                    _ => {
                        panic(fmt::sprintf("panicked with unexpected type %T", r))
                    }
                }
            }
            if not strings::has_prefix(s, "reflect") {
                panic("panic string does not start with \"reflect\": " + s)
            }
            if not strings::contains(s, expect) {
                panic("panic string does not contain \"" + expect + "\": " + s)
            }
        }
    }()
    f()
}

//go:linkname is_non_nil reflect.isNonNil
function is_non_nil(x: any) {
    if x == nil {
        panic("nil interface")
    }
}

//go:linkname is_valid reflect.isValid
function is_valid(v: Value) {
    if not v.is_valid() {
        panic("zero Value")
    }
}

//go:linkname test_alias reflect.TestAlias
export function test_alias(mutable t: &testing::T) {
    let mutable x = "hello" as string
    let v = value_of(&x).elem()
    let oldvalue = v.interface()
    v.set_string("world")
    let newvalue = v.interface()
    if oldvalue != "hello" or newvalue != "world" {
        t.errorf("aliasing: old=%q new=%q, want hello, world", oldvalue, newvalue)
    }
}

//go:linkname v reflect.V
export let v = value_of

//go:linkname empty_interface_v reflect.EmptyInterfaceV
export function empty_interface_v(mutable x: any) -> Value {
    return value_of(&x).elem()
}

//go:linkname reader_v reflect.ReaderV
export function reader_v(mutable x: io::Reader) -> Value {
    return value_of(&x).elem()
}

//go:linkname read_writer_v reflect.ReadWriterV
export function read_writer_v(mutable x: io::ReadWriter) -> Value {
    return value_of(&x).elem()
}

export struct Empty {}

export struct MyStruct {
    x: integer,
}

export struct MyStruct1 {
    x: struct { int: integer },
}

export struct MyStruct2 {
    x: struct { int: integer },
}

export type MyString = string

export type MyBytes = [byte]

export type MyBytesArrayPtr0 = &[byte; 0]

export type MyBytesArrayPtr = &[byte; 4]

export type MyBytesArray0 = [byte; 0]

export type MyBytesArray = [byte; 4]

export type MyRunes = [int32]

export type MyFunc = () -> unit

export type MyByte = byte

export type MyRune = character

export type MyBytes2 = [MyByte]

export type MyRunes2 = [MyRune]

export type IntChan = Channel<integer>

export type IntChanRecv = Channel<integer>

export type IntChanSend = Channel<integer>

export type BytesChan = Channel<[byte]>

export type BytesChanRecv = Channel<[byte]>

export type BytesChanSend = Channel<[byte]>

//go:linkname convert_tests reflect.convertTests
let convert_tests: [struct { in: Value, out: Value }] = [
    struct { in: reflect::Value, out: reflect::Value } { in: v(1 as int8), out: v(1 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(2 as int8), out: v(2 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(3 as uint8), out: v(3 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(4 as int8), out: v(4 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(5 as int16), out: v(5 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(6 as int8), out: v(6 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(7 as uint16), out: v(7 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(8 as int8), out: v(8 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(9 as int32), out: v(9 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(10 as int8), out: v(10 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(11 as uint32), out: v(11 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(12 as int8), out: v(12 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(13 as int64), out: v(13 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(14 as int8), out: v(14 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(15 as uint64), out: v(15 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(16 as int8), out: v(16 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(17 as integer), out: v(17 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(18 as int8), out: v(18 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(19 as uint), out: v(19 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(20 as int8), out: v(20 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(21 as uintptr), out: v(21 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(22 as int8), out: v(22 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(23 as float32), out: v(23 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(24 as int8), out: v(24 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(25 as float), out: v(25 as int8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(26 as uint8), out: v(26 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(27 as uint8), out: v(27 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(28 as int16), out: v(28 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(29 as uint8), out: v(29 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(30 as uint16), out: v(30 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(31 as uint8), out: v(31 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(32 as int32), out: v(32 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(33 as uint8), out: v(33 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(34 as uint32), out: v(34 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(35 as uint8), out: v(35 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(36 as int64), out: v(36 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(37 as uint8), out: v(37 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(38 as uint64), out: v(38 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(39 as uint8), out: v(39 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(40 as integer), out: v(40 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(41 as uint8), out: v(41 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(42 as uint), out: v(42 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(43 as uint8), out: v(43 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(44 as uintptr), out: v(44 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(45 as uint8), out: v(45 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(46 as float32), out: v(46 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(47 as uint8), out: v(47 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(48 as float), out: v(48 as uint8) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(49 as int16), out: v(49 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(50 as int16), out: v(50 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(51 as uint16), out: v(51 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(52 as int16), out: v(52 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(53 as int32), out: v(53 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(54 as int16), out: v(54 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(55 as uint32), out: v(55 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(56 as int16), out: v(56 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(57 as int64), out: v(57 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(58 as int16), out: v(58 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(59 as uint64), out: v(59 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(60 as int16), out: v(60 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(61 as integer), out: v(61 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(62 as int16), out: v(62 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(63 as uint), out: v(63 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(64 as int16), out: v(64 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(65 as uintptr), out: v(65 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(66 as int16), out: v(66 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(67 as float32), out: v(67 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(68 as int16), out: v(68 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(69 as float), out: v(69 as int16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(70 as uint16), out: v(70 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(71 as uint16), out: v(71 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(72 as int32), out: v(72 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(73 as uint16), out: v(73 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(74 as uint32), out: v(74 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(75 as uint16), out: v(75 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(76 as int64), out: v(76 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(77 as uint16), out: v(77 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(78 as uint64), out: v(78 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(79 as uint16), out: v(79 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(80 as integer), out: v(80 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(81 as uint16), out: v(81 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(82 as uint), out: v(82 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(83 as uint16), out: v(83 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(84 as uintptr), out: v(84 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(85 as uint16), out: v(85 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(86 as float32), out: v(86 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(87 as uint16), out: v(87 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(88 as float), out: v(88 as uint16) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(89 as int32), out: v(89 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(90 as int32), out: v(90 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(91 as uint32), out: v(91 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(92 as int32), out: v(92 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(93 as int64), out: v(93 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(94 as int32), out: v(94 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(95 as uint64), out: v(95 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(96 as int32), out: v(96 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(97 as integer), out: v(97 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(98 as int32), out: v(98 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(99 as uint), out: v(99 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(100 as int32), out: v(100 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(101 as uintptr), out: v(101 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(102 as int32), out: v(102 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(103 as float32), out: v(103 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(104 as int32), out: v(104 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(105 as float), out: v(105 as int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(106 as uint32), out: v(106 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(107 as uint32), out: v(107 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(108 as int64), out: v(108 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(109 as uint32), out: v(109 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(110 as uint64), out: v(110 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(111 as uint32), out: v(111 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(112 as integer), out: v(112 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(113 as uint32), out: v(113 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(114 as uint), out: v(114 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(115 as uint32), out: v(115 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(116 as uintptr), out: v(116 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(117 as uint32), out: v(117 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(118 as float32), out: v(118 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(119 as uint32), out: v(119 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(120 as float), out: v(120 as uint32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(121 as int64), out: v(121 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(122 as int64), out: v(122 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(123 as uint64), out: v(123 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(124 as int64), out: v(124 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(125 as integer), out: v(125 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(126 as int64), out: v(126 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(127 as uint), out: v(127 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(128 as int64), out: v(128 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(129 as uintptr), out: v(129 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(130 as int64), out: v(130 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(131 as float32), out: v(131 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(132 as int64), out: v(132 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(133 as float), out: v(133 as int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(134 as uint64), out: v(134 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(135 as uint64), out: v(135 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(136 as integer), out: v(136 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(137 as uint64), out: v(137 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(138 as uint), out: v(138 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(139 as uint64), out: v(139 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(140 as uintptr), out: v(140 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(141 as uint64), out: v(141 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(142 as float32), out: v(142 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(143 as uint64), out: v(143 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(144 as float), out: v(144 as uint64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(145 as integer), out: v(145 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(146 as integer), out: v(146 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(147 as uint), out: v(147 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(148 as integer), out: v(148 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(149 as uintptr), out: v(149 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(150 as integer), out: v(150 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(151 as float32), out: v(151 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(152 as integer), out: v(152 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(153 as float), out: v(153 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(154 as uint), out: v(154 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(155 as uint), out: v(155 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(156 as uintptr), out: v(156 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(157 as uint), out: v(157 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(158 as float32), out: v(158 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(159 as uint), out: v(159 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(160 as float), out: v(160 as uint) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(161 as uintptr), out: v(161 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(162 as uintptr), out: v(162 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(163 as float32), out: v(163 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(164 as uintptr), out: v(164 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(165 as float), out: v(165 as uintptr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(166 as float32), out: v(166 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(167 as float32), out: v(167 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(168 as float), out: v(168 as float32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(169 as float), out: v(169 as float) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(1.5 as float), out: v(1 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(1i as complex32), out: v(1i as complex32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(2i as complex32), out: v(2i as complex64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(3i as complex64), out: v(3i as complex32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(4i as complex64), out: v(4i as complex64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("hello" as string), out: v("hello" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes1" as string), out: v("bytes1" as [byte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes2" as [byte]), out: v("bytes2" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes3" as [byte]), out: v("bytes3" as [byte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♝" as string), out: v("runes♝" as [character]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♕" as [character]), out: v("runes♕" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes🙈🙉🙊" as [character]), out: v("runes🙈🙉🙊" as [character]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as integer), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int8), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int16), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int32), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int64), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint8), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint16), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint32), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint64), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uintptr), out: v("a" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-1) as integer), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-2) as int8), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-3) as int16), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-4) as int32), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-5) as int64), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-1 << 32) as int64), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((1 << 32) as int64), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110001 as uint), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110002 as uint32), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110003 as uint64), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((1 << 32) as uint64), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110004 as uintptr), out: v("\uFFFD" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("hello" as MyString), out: v("hello" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("hello" as string), out: v("hello" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("hello" as string), out: v("hello" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("hello" as MyString), out: v("hello" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes1" as MyString), out: v("bytes1" as [byte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes2" as [byte]), out: v("bytes2" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes3" as [byte]), out: v("bytes3" as [byte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♝" as MyString), out: v("runes♝" as [character]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♕" as [character]), out: v("runes♕" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes🙈🙉🙊" as [character]), out: v("runes🙈🙉🙊" as [character]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes🙈🙉🙊" as [character]), out: v("runes🙈🙉🙊" as MyRunes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes🙈🙉🙊" as MyRunes), out: v("runes🙈🙉🙊" as [character]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as integer), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int8), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int16), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int32), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as int64), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint8), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint16), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint32), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uint64), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v('a' as uintptr), out: v("a" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-1) as integer), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-2) as int8), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-3) as int16), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-4) as int32), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v((-5) as int64), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110001 as uint), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110002 as uint32), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110003 as uint64), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(0x110004 as uintptr), out: v("\uFFFD" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes1" as string), out: v("bytes1" as MyBytes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes2" as MyBytes), out: v("bytes2" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes3" as MyBytes), out: v("bytes3" as MyBytes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes1" as MyString), out: v("bytes1" as MyBytes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("bytes2" as MyBytes), out: v("bytes2" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♝" as string), out: v("runes♝" as MyRunes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♕" as MyRunes), out: v("runes♕" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes🙈🙉🙊" as MyRunes), out: v("runes🙈🙉🙊" as MyRunes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♝" as MyString), out: v("runes♝" as MyRunes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("runes♕" as MyRunes), out: v("runes♕" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte1" as string), out: v("namedByte1" as [MyByte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte2" as MyString), out: v("namedByte2" as [MyByte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte3" as [MyByte]), out: v("namedByte3" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte4" as [MyByte]), out: v("namedByte4" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune1" as string), out: v("namedRune1" as [MyRune]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune2" as MyString), out: v("namedRune2" as [MyRune]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune3" as [MyRune]), out: v("namedRune3" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune4" as [MyRune]), out: v("namedRune4" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte5" as string), out: v("namedByte5" as MyBytes2) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte6" as MyString), out: v("namedByte6" as MyBytes2) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte7" as MyBytes2), out: v("namedByte7" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedByte8" as MyBytes2), out: v("namedByte8" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune5" as string), out: v("namedRune5" as MyRunes2) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune6" as MyString), out: v("namedRune6" as MyRunes2) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune7" as MyRunes2), out: v("namedRune7" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRune8" as MyRunes2), out: v("namedRune8" as MyString) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("" as MyBytes2), out: v(([MyByte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("AA" as MyBytes2), out: v(([MyByte; 2]) { 65, 65 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("" as MyBytes2), out: v(nil as [MyByte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [MyByte]), out: v("" as MyBytes2) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRuneA" as [MyRune]), out: v("namedRuneA" as MyRunes2) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("namedRuneB" as MyRunes2), out: v("namedRuneB" as [MyRune]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 1 }), out: v(([byte; 1]) { 1 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 1, 2 }), out: v(([byte; 2]) { 1, 2 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 1, 2, 3 }), out: v(([byte; 3]) { 1, 2, 3 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte] as MyBytes), out: v(([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as MyBytes), out: v(([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyBytes { 1 }), out: v(([byte; 1]) { 1 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyBytes { 1, 2 }), out: v(([byte; 2]) { 1, 2 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyBytes { 1, 2, 3 }), out: v(([byte; 3]) { 1, 2, 3 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(MyBytesArray0::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(([byte; 0])::zero() as MyBytesArray0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 1, 2, 3, 4 }), out: v(([byte; 4]) { 1, 2, 3, 4 } as MyBytesArray) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as MyBytes), out: v(([byte; 0])::zero() as MyBytesArray0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyBytes { 5, 6, 7, 8 }), out: v(([byte; 4]) { 5, 6, 7, 8 } as MyBytesArray) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [MyByte]), out: v(([MyByte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([MyByte]) { 1, 2 }), out: v(([MyByte; 2]) { 1, 2 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(nil as &[byte; 0]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(&([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 7 }), out: v(&([byte; 1]) { 7 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte] as MyBytes), out: v(nil as &[byte; 0]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte] as MyBytes), out: v(&([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v([9] as MyBytes), out: v(&([byte; 1]) { 9 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(nil as MyBytesArrayPtr0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v((&([byte; 0])::zero()) as MyBytesArrayPtr0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 1, 2, 3, 4 }), out: v((&([byte; 4]) { 1, 2, 3, 4 }) as MyBytesArrayPtr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte] as MyBytes), out: v((&([byte; 0])::zero()) as MyBytesArrayPtr0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v([5, 6, 7, 8] as MyBytes), out: v((&([byte; 4]) { 5, 6, 7, 8 }) as MyBytesArrayPtr) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(nil as &MyBytesArray0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v((&([byte; 0])::zero()) as &MyBytesArray0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte]) { 1, 2, 3, 4 }), out: v(&MyBytesArray { 1, 2, 3, 4 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte] as MyBytes), out: v(nil as &MyBytesArray0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte] as MyBytes), out: v((&([byte; 0])::zero()) as &MyBytesArray0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v([5, 6, 7, 8] as MyBytes), out: v(&MyBytesArray { 5, 6, 7, 8 }) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&([byte; 0])::zero()), out: v(&MyBytesArray0::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&MyBytesArray0::zero()), out: v(&([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as MyBytesArrayPtr0), out: v(nil as &[byte; 0]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &[byte; 0]), out: v(nil as MyBytesArrayPtr0) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&integer::zero()), out: v(&IntegerValue::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&IntegerValue::zero()), out: v(&integer::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(Empty {}), out: v(struct {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&Empty {}), out: v(&struct {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(struct {}), out: v(Empty {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&struct {}), out: v(&Empty {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(Empty {}), out: v(Empty {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as MyBytes), out: v(nil as [byte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(nil as MyBytes) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as () -> unit), out: v(nil as MyFunc) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as MyFunc), out: v(nil as () -> unit) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(struct { x: integer } {}), out: v(struct { x: integer } {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(struct { x: integer } {}), out: v(struct { x: integer } {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyStruct {}), out: v(struct { x: integer } {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(struct { x: integer } {}), out: v(MyStruct {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyStruct {}), out: v(struct { x: integer } {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(struct { x: integer } {}), out: v(MyStruct {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyStruct1 {}), out: v(MyStruct2 {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyStruct2 {}), out: v(MyStruct1 {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &byte), out: v(nil as &MyByte) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &MyByte), out: v(nil as &byte) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte; 2])::zero()), out: v(([byte; 2])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte; 3])::zero()), out: v(([byte; 3])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(MyBytesArray0::zero()), out: v(([byte; 0])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte; 0])::zero()), out: v(MyBytesArray0::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &&byte), out: v(nil as &&byte) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &&MyByte), out: v(nil as &&MyByte) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<byte>), out: v(nil as Channel<byte>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<MyByte>), out: v(nil as Channel<MyByte>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [byte]), out: v(nil as [byte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [MyByte]), out: v(nil as [MyByte]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {integer: byte}), out: v(nil as {integer: byte}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {integer: MyByte}), out: v(nil as {integer: MyByte}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {byte: integer}), out: v(nil as {byte: integer}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {MyByte: integer}), out: v(nil as {MyByte: integer}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([byte; 2])::zero()), out: v(([byte; 2])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(([MyByte; 2])::zero()), out: v(([MyByte; 2])::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &&&integer), out: v(nil as &&&integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &&&byte), out: v(nil as &&&byte) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &&&int32), out: v(nil as &&&int32) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as &&&int64), out: v(nil as &&&int64) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<byte>), out: v(nil as Channel<byte>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<MyByte>), out: v(nil as Channel<MyByte>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {integer: boolean}), out: v(nil as {integer: boolean}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {integer: byte}), out: v(nil as {integer: byte}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as {uint: boolean}), out: v(nil as {uint: boolean}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [uint]), out: v(nil as [uint]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as [integer]), out: v(nil as [integer]) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&any::zero()), out: v(&any::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&io::Reader::zero()), out: v(&io::Reader::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&io::Writer::zero()), out: v(&io::Writer::zero()) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChan), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChan), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as IntChanRecv) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as IntChanSend) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChanRecv), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as IntChanRecv) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChanSend), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as IntChanSend) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChan), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as IntChan) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<integer>), out: v(nil as Channel<integer>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChan), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChan), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as BytesChanRecv) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as BytesChanSend) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChanRecv), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as BytesChanRecv) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChanSend), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as BytesChanSend) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChan), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as BytesChan) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as Channel<[byte]>), out: v(nil as Channel<[byte]>) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChan), out: v(nil as IntChan) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChanRecv), out: v(nil as IntChanRecv) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as IntChanSend), out: v(nil as IntChanSend) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChan), out: v(nil as BytesChan) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChanRecv), out: v(nil as BytesChanRecv) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(nil as BytesChanSend), out: v(nil as BytesChanSend) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(1 as integer), out: empty_interface_v(1 as integer) },
    struct { in: reflect::Value, out: reflect::Value } { in: v("hello" as string), out: empty_interface_v("hello" as string) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&bytes::Buffer {}), out: reader_v(&bytes::Buffer {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: read_writer_v(&bytes::Buffer {}), out: reader_v(&bytes::Buffer {}) },
    struct { in: reflect::Value, out: reflect::Value } { in: v(&bytes::Buffer {}), out: read_writer_v(&bytes::Buffer {}) }
]

//go:linkname test_convert reflect.TestConvert
export function test_convert(mutable t: &testing::T) {
    let mutable can_convert = ({[Type; 2]: boolean})::new()
    let mutable all = ({Type: boolean})::new()
    for tt in convert_tests {
        let t1 = tt.in.type()
        if not t1.convertible_to(t1) {
            t.errorf("(%s).ConvertibleTo(%s) = false, want true", t1, t1)
            continue
        }
        let t2 = tt.out.type()
        if not t1.convertible_to(t2) {
            t.errorf("(%s).ConvertibleTo(%s) = false, want true", t1, t2)
            continue
        }
        all[t1] = true
        all[t2] = true
        can_convert[([Type; 2]) { t1, t2 }] = true
        let v1 = tt.in
        if not v1.can_convert(t1) {
            t.errorf("ValueOf(%T(%[1]v)).CanConvert(%s) = false, want true", tt.in.interface(), t1)
        }
        let vout1 = v1.convert(t1)
        let out1 = vout1.interface()
        if vout1.type() != tt.in.type() or not deep_equal(out1, tt.in.interface()) {
            t.errorf("ValueOf(%T(%[1]v)).Convert(%s) = %T(%[3]v), want %T(%[4]v)", tt.in.interface(), t1, out1, tt.in.interface())
        }
        if not v1.can_convert(t2) {
            t.errorf("ValueOf(%T(%[1]v)).CanConvert(%s) = false, want true", tt.in.interface(), t2)
        }
        let vout2 = v1.convert(t2)
        let out2 = vout2.interface()
        if vout2.type() != tt.out.type() or not deep_equal(out2, tt.out.interface()) {
            t.errorf("ValueOf(%T(%[1]v)).Convert(%s) = %T(%[3]v), want %T(%[4]v)", tt.in.interface(), t2, out2, tt.out.interface())
        }
        {
            let got = vout2.kind()
            let want = vout2.type().kind()
            if got != want {
                t.errorf("ValueOf(%T(%[1]v)).Convert(%s) has internal kind %v want %v", tt.in.interface(), t1, got, want)
            }
        }
        let vout3 = new(t2).elem()
        vout3.set(vout2)
        let out3 = vout3.interface()
        if vout3.type() != tt.out.type() or not deep_equal(out3, tt.out.interface()) {
            t.errorf("Set(ValueOf(%T(%[1]v)).Convert(%s)) = %T(%[3]v), want %T(%[4]v)", tt.in.interface(), t2, out3, tt.out.interface())
        }
        if is_ro(v1) {
            t.errorf("table entry %v is RO, should not be", v1)
        }
        if is_ro(vout1) {
            t.errorf("self-conversion output %v is RO, should not be", vout1)
        }
        if is_ro(vout2) {
            t.errorf("conversion output %v is RO, should not be", vout2)
        }
        if is_ro(vout3) {
            t.errorf("set(conversion output) %v is RO, should not be", vout3)
        }
        if not is_ro(make_ro(v1).convert(t1)) {
            t.errorf("RO self-conversion output %v is not RO, should be", v1)
        }
        if not is_ro(make_ro(v1).convert(t2)) {
            t.errorf("RO conversion output %v is not RO, should be", v1)
        }
    }
    for t1 in all.keys() {
        for t2 in all.keys() {
            let expect_ok = t1 == t2 or can_convert[([Type; 2]) { t1, t2 }] or (t2.kind() == INTERFACE and t2.num_method() == 0)
            {
                let ok = t1.convertible_to(t2)
                if ok != expect_ok {
                    t.errorf("(%s).ConvertibleTo(%s) = %v, want %v", t1, t2, ok, expect_ok)
                }
            }
        }
    }
}

//go:linkname test_convert_panic reflect.TestConvertPanic
export function test_convert_panic(mutable t: &testing::T) {
    let s = ([byte])::with_length(4)
    let p = &([byte; 8])::zero()
    let v = value_of(s)
    let pt = type_of(p)
    if not v.type().convertible_to(pt) {
        t.errorf("[]byte should be convertible to *[8]byte")
    }
    if v.can_convert(pt) {
        t.errorf("slice with length 4 should not be convertible to *[8]byte")
    }
    should_panic("reflect: cannot convert slice with length 4 to pointer to array with length 8", function() {
        _ = v.convert(pt)
    })
    if v.can_convert(pt.elem()) {
        t.errorf("slice with length 4 should not be convertible to [8]byte")
    }
    should_panic("reflect: cannot convert slice with length 4 to array with length 8", function() {
        _ = v.convert(pt.elem())
    })
}

struct Issue80332ZeroLen {
    export type: Type,
}

export function (self_recv: Issue80332ZeroLen).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Issue80332ZeroLen).assignable_to(u: reflect::Type) -> boolean {
    return self_recv.type.assignable_to(u)
}

export function (self_recv: Issue80332ZeroLen).bits() -> integer {
    return self_recv.type.bits()
}

export function (self_recv: Issue80332ZeroLen).can_seq() -> boolean {
    return self_recv.type.can_seq()
}

export function (self_recv: Issue80332ZeroLen).can_seq2() -> boolean {
    return self_recv.type.can_seq2()
}

export function (self_recv: Issue80332ZeroLen).chan_dir() -> reflect::ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: Issue80332ZeroLen).comparable() -> boolean {
    return self_recv.type.comparable()
}

export function (self_recv: Issue80332ZeroLen).convertible_to(u: reflect::Type) -> boolean {
    return self_recv.type.convertible_to(u)
}

export function (self_recv: Issue80332ZeroLen).elem() -> reflect::Type {
    return self_recv.type.elem()
}

export function (self_recv: Issue80332ZeroLen).field(i: integer) -> reflect::StructField {
    return self_recv.type.field(i)
}

export function (self_recv: Issue80332ZeroLen).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Issue80332ZeroLen).field_by_index(index: [integer]) -> reflect::StructField {
    return self_recv.type.field_by_index(index)
}

export function (self_recv: Issue80332ZeroLen).field_by_name(name: string) -> (reflect::StructField, boolean) {
    return self_recv.type.field_by_name(name)
}

export function (self_recv: Issue80332ZeroLen).field_by_name_func(match: (string) -> boolean) -> (reflect::StructField, boolean) {
    return self_recv.type.field_by_name_func(match)
}

export function (self_recv: Issue80332ZeroLen).fields() -> iter::Seq<reflect::StructField> {
    return self_recv.type.fields()
}

export function (self_recv: Issue80332ZeroLen).implements(u: reflect::Type) -> boolean {
    return self_recv.type.implements(u)
}

export function (self_recv: Issue80332ZeroLen).in(i: integer) -> reflect::Type {
    return self_recv.type.in(i)
}

export function (self_recv: Issue80332ZeroLen).ins() -> iter::Seq<reflect::Type> {
    return self_recv.type.ins()
}

export function (self_recv: Issue80332ZeroLen).is_variadic() -> boolean {
    return self_recv.type.is_variadic()
}

export function (self_recv: Issue80332ZeroLen).key() -> reflect::Type {
    return self_recv.type.key()
}

export function (self_recv: Issue80332ZeroLen).kind() -> reflect::Kind {
    return self_recv.type.kind()
}

export function (self_recv: Issue80332ZeroLen).method(p_0: integer) -> reflect::Method {
    return self_recv.type.method(p_0)
}

export function (self_recv: Issue80332ZeroLen).method_by_name(p_0: string) -> (reflect::Method, boolean) {
    return self_recv.type.method_by_name(p_0)
}

export function (self_recv: Issue80332ZeroLen).methods() -> iter::Seq<reflect::Method> {
    return self_recv.type.methods()
}

export function (self_recv: Issue80332ZeroLen).name() -> string {
    return self_recv.type.name()
}

export function (self_recv: Issue80332ZeroLen).num_field() -> integer {
    return self_recv.type.num_field()
}

export function (self_recv: Issue80332ZeroLen).num_in() -> integer {
    return self_recv.type.num_in()
}

export function (self_recv: Issue80332ZeroLen).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Issue80332ZeroLen).num_out() -> integer {
    return self_recv.type.num_out()
}

export function (self_recv: Issue80332ZeroLen).out(i: integer) -> reflect::Type {
    return self_recv.type.out(i)
}

export function (self_recv: Issue80332ZeroLen).outs() -> iter::Seq<reflect::Type> {
    return self_recv.type.outs()
}

export function (self_recv: Issue80332ZeroLen).overflow_complex(x: complex64) -> boolean {
    return self_recv.type.overflow_complex(x)
}

export function (self_recv: Issue80332ZeroLen).overflow_float(x: float) -> boolean {
    return self_recv.type.overflow_float(x)
}

export function (self_recv: Issue80332ZeroLen).overflow_int(x: int64) -> boolean {
    return self_recv.type.overflow_int(x)
}

export function (self_recv: Issue80332ZeroLen).overflow_uint(x: uint64) -> boolean {
    return self_recv.type.overflow_uint(x)
}

export function (self_recv: Issue80332ZeroLen).pkg_path() -> string {
    return self_recv.type.pkg_path()
}

export function (self_recv: Issue80332ZeroLen).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Issue80332ZeroLen).string() -> string {
    return self_recv.type.string()
}

export function (z: Issue80332ZeroLen).len() -> integer {
    return 0
}

//go:linkname test_issue80332 reflect.TestIssue80332
export function test_issue80332(t: &testing::T) {
    struct Helper {
        x: [integer; 1],
        y: uintptr,
    }
    let e = Helper {}
    let value = value_of(e.x[..])
    let fake_type = Issue80332ZeroLen { type: type_of(([integer; 2])::zero()) }
    should_panic("reflect: cannot convert slice with length 1 to array with length 2", function() {
        _ = value.convert(fake_type)
    })
}

struct Issue80332FakeChan {
    export type: Type,
}

export function (self_recv: Issue80332FakeChan).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Issue80332FakeChan).assignable_to(u: reflect::Type) -> boolean {
    return self_recv.type.assignable_to(u)
}

export function (self_recv: Issue80332FakeChan).bits() -> integer {
    return self_recv.type.bits()
}

export function (self_recv: Issue80332FakeChan).can_seq() -> boolean {
    return self_recv.type.can_seq()
}

export function (self_recv: Issue80332FakeChan).can_seq2() -> boolean {
    return self_recv.type.can_seq2()
}

export function (self_recv: Issue80332FakeChan).comparable() -> boolean {
    return self_recv.type.comparable()
}

export function (self_recv: Issue80332FakeChan).convertible_to(u: reflect::Type) -> boolean {
    return self_recv.type.convertible_to(u)
}

export function (self_recv: Issue80332FakeChan).elem() -> reflect::Type {
    return self_recv.type.elem()
}

export function (self_recv: Issue80332FakeChan).field(i: integer) -> reflect::StructField {
    return self_recv.type.field(i)
}

export function (self_recv: Issue80332FakeChan).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Issue80332FakeChan).field_by_index(index: [integer]) -> reflect::StructField {
    return self_recv.type.field_by_index(index)
}

export function (self_recv: Issue80332FakeChan).field_by_name(name: string) -> (reflect::StructField, boolean) {
    return self_recv.type.field_by_name(name)
}

export function (self_recv: Issue80332FakeChan).field_by_name_func(match: (string) -> boolean) -> (reflect::StructField, boolean) {
    return self_recv.type.field_by_name_func(match)
}

export function (self_recv: Issue80332FakeChan).fields() -> iter::Seq<reflect::StructField> {
    return self_recv.type.fields()
}

export function (self_recv: Issue80332FakeChan).implements(u: reflect::Type) -> boolean {
    return self_recv.type.implements(u)
}

export function (self_recv: Issue80332FakeChan).in(i: integer) -> reflect::Type {
    return self_recv.type.in(i)
}

export function (self_recv: Issue80332FakeChan).ins() -> iter::Seq<reflect::Type> {
    return self_recv.type.ins()
}

export function (self_recv: Issue80332FakeChan).is_variadic() -> boolean {
    return self_recv.type.is_variadic()
}

export function (self_recv: Issue80332FakeChan).key() -> reflect::Type {
    return self_recv.type.key()
}

export function (self_recv: Issue80332FakeChan).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: Issue80332FakeChan).method(p_0: integer) -> reflect::Method {
    return self_recv.type.method(p_0)
}

export function (self_recv: Issue80332FakeChan).method_by_name(p_0: string) -> (reflect::Method, boolean) {
    return self_recv.type.method_by_name(p_0)
}

export function (self_recv: Issue80332FakeChan).methods() -> iter::Seq<reflect::Method> {
    return self_recv.type.methods()
}

export function (self_recv: Issue80332FakeChan).name() -> string {
    return self_recv.type.name()
}

export function (self_recv: Issue80332FakeChan).num_field() -> integer {
    return self_recv.type.num_field()
}

export function (self_recv: Issue80332FakeChan).num_in() -> integer {
    return self_recv.type.num_in()
}

export function (self_recv: Issue80332FakeChan).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Issue80332FakeChan).num_out() -> integer {
    return self_recv.type.num_out()
}

export function (self_recv: Issue80332FakeChan).out(i: integer) -> reflect::Type {
    return self_recv.type.out(i)
}

export function (self_recv: Issue80332FakeChan).outs() -> iter::Seq<reflect::Type> {
    return self_recv.type.outs()
}

export function (self_recv: Issue80332FakeChan).overflow_complex(x: complex64) -> boolean {
    return self_recv.type.overflow_complex(x)
}

export function (self_recv: Issue80332FakeChan).overflow_float(x: float) -> boolean {
    return self_recv.type.overflow_float(x)
}

export function (self_recv: Issue80332FakeChan).overflow_int(x: int64) -> boolean {
    return self_recv.type.overflow_int(x)
}

export function (self_recv: Issue80332FakeChan).overflow_uint(x: uint64) -> boolean {
    return self_recv.type.overflow_uint(x)
}

export function (self_recv: Issue80332FakeChan).pkg_path() -> string {
    return self_recv.type.pkg_path()
}

export function (self_recv: Issue80332FakeChan).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Issue80332FakeChan).string() -> string {
    return self_recv.type.string()
}

export function (c: Issue80332FakeChan).kind() -> Kind {
    return CHAN
}

export function (c: Issue80332FakeChan).chan_dir() -> ChanDir {
    return BOTH_DIR
}

struct Issue80332FakeMap {
    export type: Type,
}

export function (self_recv: Issue80332FakeMap).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Issue80332FakeMap).assignable_to(u: reflect::Type) -> boolean {
    return self_recv.type.assignable_to(u)
}

export function (self_recv: Issue80332FakeMap).bits() -> integer {
    return self_recv.type.bits()
}

export function (self_recv: Issue80332FakeMap).can_seq() -> boolean {
    return self_recv.type.can_seq()
}

export function (self_recv: Issue80332FakeMap).can_seq2() -> boolean {
    return self_recv.type.can_seq2()
}

export function (self_recv: Issue80332FakeMap).chan_dir() -> reflect::ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: Issue80332FakeMap).comparable() -> boolean {
    return self_recv.type.comparable()
}

export function (self_recv: Issue80332FakeMap).convertible_to(u: reflect::Type) -> boolean {
    return self_recv.type.convertible_to(u)
}

export function (self_recv: Issue80332FakeMap).elem() -> reflect::Type {
    return self_recv.type.elem()
}

export function (self_recv: Issue80332FakeMap).field(i: integer) -> reflect::StructField {
    return self_recv.type.field(i)
}

export function (self_recv: Issue80332FakeMap).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Issue80332FakeMap).field_by_index(index: [integer]) -> reflect::StructField {
    return self_recv.type.field_by_index(index)
}

export function (self_recv: Issue80332FakeMap).field_by_name(name: string) -> (reflect::StructField, boolean) {
    return self_recv.type.field_by_name(name)
}

export function (self_recv: Issue80332FakeMap).field_by_name_func(match: (string) -> boolean) -> (reflect::StructField, boolean) {
    return self_recv.type.field_by_name_func(match)
}

export function (self_recv: Issue80332FakeMap).fields() -> iter::Seq<reflect::StructField> {
    return self_recv.type.fields()
}

export function (self_recv: Issue80332FakeMap).implements(u: reflect::Type) -> boolean {
    return self_recv.type.implements(u)
}

export function (self_recv: Issue80332FakeMap).in(i: integer) -> reflect::Type {
    return self_recv.type.in(i)
}

export function (self_recv: Issue80332FakeMap).ins() -> iter::Seq<reflect::Type> {
    return self_recv.type.ins()
}

export function (self_recv: Issue80332FakeMap).is_variadic() -> boolean {
    return self_recv.type.is_variadic()
}

export function (self_recv: Issue80332FakeMap).key() -> reflect::Type {
    return self_recv.type.key()
}

export function (self_recv: Issue80332FakeMap).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: Issue80332FakeMap).method(p_0: integer) -> reflect::Method {
    return self_recv.type.method(p_0)
}

export function (self_recv: Issue80332FakeMap).method_by_name(p_0: string) -> (reflect::Method, boolean) {
    return self_recv.type.method_by_name(p_0)
}

export function (self_recv: Issue80332FakeMap).methods() -> iter::Seq<reflect::Method> {
    return self_recv.type.methods()
}

export function (self_recv: Issue80332FakeMap).name() -> string {
    return self_recv.type.name()
}

export function (self_recv: Issue80332FakeMap).num_field() -> integer {
    return self_recv.type.num_field()
}

export function (self_recv: Issue80332FakeMap).num_in() -> integer {
    return self_recv.type.num_in()
}

export function (self_recv: Issue80332FakeMap).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Issue80332FakeMap).num_out() -> integer {
    return self_recv.type.num_out()
}

export function (self_recv: Issue80332FakeMap).out(i: integer) -> reflect::Type {
    return self_recv.type.out(i)
}

export function (self_recv: Issue80332FakeMap).outs() -> iter::Seq<reflect::Type> {
    return self_recv.type.outs()
}

export function (self_recv: Issue80332FakeMap).overflow_complex(x: complex64) -> boolean {
    return self_recv.type.overflow_complex(x)
}

export function (self_recv: Issue80332FakeMap).overflow_float(x: float) -> boolean {
    return self_recv.type.overflow_float(x)
}

export function (self_recv: Issue80332FakeMap).overflow_int(x: int64) -> boolean {
    return self_recv.type.overflow_int(x)
}

export function (self_recv: Issue80332FakeMap).overflow_uint(x: uint64) -> boolean {
    return self_recv.type.overflow_uint(x)
}

export function (self_recv: Issue80332FakeMap).pkg_path() -> string {
    return self_recv.type.pkg_path()
}

export function (self_recv: Issue80332FakeMap).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Issue80332FakeMap).string() -> string {
    return self_recv.type.string()
}

export function (m: Issue80332FakeMap).kind() -> Kind {
    return MAP
}

//go:linkname test_issue80332_others reflect.TestIssue80332Others
export function test_issue80332_others(t: &testing::T) {
    let fake_chan = Issue80332FakeChan { type: type_of(0) }
    should_panic("reflect.MakeChan of non-chan type", function() {
        _ = make_chan(fake_chan, 0)
    })
    let fake_map = Issue80332FakeMap { type: type_of(0) }
    should_panic("reflect.MakeMapWithSize of non-map type", function() {
        _ = make_map_with_size(fake_map, 0)
    })
}

//go:linkname test_convert_slice2_array reflect.TestConvertSlice2Array
export function test_convert_slice2_array(mutable t: &testing::T) {
    let s = ([integer])::with_length(4)
    let p = ([integer; 4])::zero()
    let pt = type_of(p)
    let ov = value_of(s)
    let v = ov.convert(pt)
    if v.can_addr() {
        t.fatalf("convert slice to non-empty array returns an addressable copy array")
    }
    for i in 0..<s.length() {
        ov.index(i).set(value_of(i + 1))
    }
    for i in 0..<s.length() {
        if v.index(i).int() != 0 {
            t.fatalf("slice (%v) mutation visible in converted result (%v)", ov, v)
        }
    }
}

//go:linkname g_float32 reflect.gFloat32
let mutable g_float32: float32

const SNAN: uint32 = 0x7f800001

//go:linkname test_convert_na_ns reflect.TestConvertNaNs
export function test_convert_na_ns(mutable t: &testing::T) {
    g_float32 = math::float32frombits(SNAN)
    runtime::gosched()
    {
        let got = math::float32bits(g_float32)
        if got != SNAN {
            t.errorf("store/load of sNaN not faithful, got %x want %x", got, SNAN)
        }
    }
    // Test reflect's conversion between float32s. See issue 36400.
    type MyFloat32 = float32
    let x = v(math::float32frombits(SNAN) as MyFloat32)
    let y = x.convert(type_of(0 as float32))
    let z = assert_as<float32>(y.interface())
    {
        let got = math::float32bits(z)
        if got != SNAN {
            t.errorf("signaling nan conversion got %x, want %x", got, SNAN)
        }
    }
}

export struct ComparableStruct {
    export x: integer,
}

export struct NonComparableStruct {
    export x: integer,
    export y: {string: integer},
}

//go:linkname comparable_tests reflect.comparableTests
let comparable_tests: [struct { typ: Type, ok: boolean }] = [
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(1), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of("hello"), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(&byte::zero()), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(nil as () -> unit), ok: false },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(nil as [byte]), ok: false },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(({string: integer})::new()), ok: false },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(Channel<integer>::new()), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(1.5), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(false), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(1i), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(ComparableStruct {}), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(NonComparableStruct {}), ok: false },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(([{string: integer}; 10])::zero()), ok: false },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(([string; 10])::zero()), ok: true },
    struct { typ: reflect::Type, ok: boolean } { typ: type_of(&any::zero()).elem(), ok: true }
]

//go:linkname test_comparable reflect.TestComparable
export function test_comparable(mutable t: &testing::T) {
    for tt in comparable_tests {
        {
            let ok = tt.typ.comparable()
            if ok != tt.ok {
                t.errorf("TypeOf(%v).Comparable() = %v, want %v", tt.typ, ok, tt.ok)
            }
        }
    }
}

//go:linkname test_value_overflow reflect.TestValueOverflow
export function test_value_overflow(mutable t: &testing::T) {
    {
        let ovf = v(0 as float).overflow_float(1e300)
        if ovf {
            t.errorf("%v wrongly overflows float64", 1e300)
        }
    }
    let max_float32 = (((1 << 24) - 1) << (127 - 23)) as float
    {
        let ovf = v(0 as float32).overflow_float(max_float32)
        if ovf {
            t.errorf("%v wrongly overflows float32", max_float32)
        }
    }
    let ovf_float32 = ((((1 << 24) - 1) << (127 - 23)) + (1 << (127 - 52))) as float
    {
        let ovf = v(0 as float32).overflow_float(ovf_float32)
        if not ovf {
            t.errorf("%v should overflow float32", ovf_float32)
        }
    }
    {
        let ovf = v(0 as float32).overflow_float(-ovf_float32)
        if not ovf {
            t.errorf("%v should overflow float32", -ovf_float32)
        }
    }
    let max_int32 = 0x7fffffff as int64
    {
        let ovf = v(0 as int32).overflow_int(max_int32)
        if ovf {
            t.errorf("%v wrongly overflows int32", max_int32)
        }
    }
    {
        let ovf = v(0 as int32).overflow_int(-1 << 31)
        if ovf {
            t.errorf("%v wrongly overflows int32", -(1 as int64) << 31)
        }
    }
    let ovf_int32 = (1 << 31) as int64
    {
        let ovf = v(0 as int32).overflow_int(ovf_int32)
        if not ovf {
            t.errorf("%v should overflow int32", ovf_int32)
        }
    }
    let max_uint32 = 0xffffffff as uint64
    {
        let ovf = v(0 as uint32).overflow_uint(max_uint32)
        if ovf {
            t.errorf("%v wrongly overflows uint32", max_uint32)
        }
    }
    let ovf_uint32 = (1 << 32) as uint64
    {
        let ovf = v(0 as uint32).overflow_uint(ovf_uint32)
        if not ovf {
            t.errorf("%v should overflow uint32", ovf_uint32)
        }
    }
}

//go:linkname test_type_overflow reflect.TestTypeOverflow
export function test_type_overflow(mutable t: &testing::T) {
    {
        let ovf = type_for<float>().overflow_float(1e300)
        if ovf {
            t.errorf("%v wrongly overflows float64", 1e300)
        }
    }
    let max_float32 = (((1 << 24) - 1) << (127 - 23)) as float
    {
        let ovf = type_for<float32>().overflow_float(max_float32)
        if ovf {
            t.errorf("%v wrongly overflows float32", max_float32)
        }
    }
    let ovf_float32 = ((((1 << 24) - 1) << (127 - 23)) + (1 << (127 - 52))) as float
    {
        let ovf = type_for<float32>().overflow_float(ovf_float32)
        if not ovf {
            t.errorf("%v should overflow float32", ovf_float32)
        }
    }
    {
        let ovf = type_for<float32>().overflow_float(-ovf_float32)
        if not ovf {
            t.errorf("%v should overflow float32", -ovf_float32)
        }
    }
    let max_int32 = 0x7fffffff as int64
    {
        let ovf = type_for<int32>().overflow_int(max_int32)
        if ovf {
            t.errorf("%v wrongly overflows int32", max_int32)
        }
    }
    {
        let ovf = type_for<int32>().overflow_int(-1 << 31)
        if ovf {
            t.errorf("%v wrongly overflows int32", -(1 as int64) << 31)
        }
    }
    let ovf_int32 = (1 << 31) as int64
    {
        let ovf = type_for<int32>().overflow_int(ovf_int32)
        if not ovf {
            t.errorf("%v should overflow int32", ovf_int32)
        }
    }
    let max_uint32 = 0xffffffff as uint64
    {
        let ovf = type_for<uint32>().overflow_uint(max_uint32)
        if ovf {
            t.errorf("%v wrongly overflows uint32", max_uint32)
        }
    }
    let ovf_uint32 = (1 << 32) as uint64
    {
        let ovf = type_for<uint32>().overflow_uint(ovf_uint32)
        if not ovf {
            t.errorf("%v should overflow uint32", ovf_uint32)
        }
    }
}

//go:linkname check_same_type reflect.checkSameType
function check_same_type(mutable t: &testing::T, x: Type, y: any) {
    if x != type_of(y) or type_of(zero(x).interface()) != type_of(y) {
        t.errorf("did not find preexisting type for %s (vs %s)", type_of(x), type_of(y))
    }
}

//go:linkname test_array_of reflect.TestArrayOf
export function test_array_of(mutable t: &testing::T) {
    let tests: [struct { n: integer, value: (integer) -> any, comparable: boolean, want: string }] = [struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 0,
        value: function(i: integer) -> any {
            type Tint = integer
            return i as Tint
        },
        comparable: true,
        want: "[]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            type Tint = integer
            return i as Tint
        },
        comparable: true,
        want: "[0 1 2 3 4 5 6 7 8 9]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            type Tfloat = float
            return i as Tfloat
        },
        comparable: true,
        want: "[0 1 2 3 4 5 6 7 8 9]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            type Tstring = string
            return strconv::itoa(i) as Tstring
        },
        comparable: true,
        want: "[0 1 2 3 4 5 6 7 8 9]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            struct Tstruct {
                export v: integer,
            }
            return Tstruct { v: i }
        },
        comparable: true,
        want: "[{0} {1} {2} {3} {4} {5} {6} {7} {8} {9}]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            type Tint = integer
            return ([Tint]) { i as Tint }
        },
        comparable: false,
        want: "[[0] [1] [2] [3] [4] [5] [6] [7] [8] [9]]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            type Tint = integer
            return ([Tint; 1]) { i as Tint }
        },
        comparable: true,
        want: "[[0] [1] [2] [3] [4] [5] [6] [7] [8] [9]]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            struct Tstruct {
                export v: [integer; 1],
            }
            return Tstruct { v: ([integer; 1]) { i } }
        },
        comparable: true,
        want: "[{[0]} {[1]} {[2]} {[3]} {[4]} {[5]} {[6]} {[7]} {[8]} {[9]}]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            struct Tstruct {
                export v: [integer],
            }
            return Tstruct { v: [i] }
        },
        comparable: false,
        want: "[{[0]} {[1]} {[2]} {[3]} {[4]} {[5]} {[6]} {[7]} {[8]} {[9]}]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            struct TstructUV {
                export u: integer,
                export v: integer,
            }
            return TstructUV { u: i, v: i }
        },
        comparable: true,
        want: "[{0 0} {1 1} {2 2} {3 3} {4 4} {5 5} {6 6} {7 7} {8 8} {9 9}]",
    }, struct { n: integer, value: (integer) -> any, comparable: boolean, want: string } {
        n: 10,
        value: function(i: integer) -> any {
            struct TstructUV {
                export u: integer,
                export v: float,
            }
            return TstructUV { u: i, v: i as float }
        },
        comparable: true,
        want: "[{0 0} {1 1} {2 2} {3 3} {4 4} {5 5} {6 6} {7 7} {8 8} {9 9}]",
    }]
    for table in tests {
        let at = array_of(table.n, type_of(table.value(0)))
        let v = new(at).elem()
        let vok = new(at).elem()
        let vnot = new(at).elem()
        {
            let mutable i = 0
            while i < v.len() {
                v.index(i).set(value_of(table.value(i)))
                vok.index(i).set(value_of(table.value(i)))
                let mutable j = i
                if i + 1 == v.len() {
                    j = i + 1
                }
                vnot.index(i).set(value_of(table.value(j)))
                i += 1
            }
        }
        let s = fmt::sprint(v.interface())
        if s != table.want {
            t.errorf("constructed array = %s, want %s", s, table.want)
        }
        if table.comparable != at.comparable() {
            t.errorf("constructed array (%#v) is comparable=%v, want=%v", v.interface(), at.comparable(), table.comparable)
        }
        if table.comparable {
            if table.n > 0 {
                if deep_equal(vnot.interface(), v.interface()) {
                    t.errorf("arrays (%#v) compare ok (but should not)", v.interface())
                }
            }
            if not deep_equal(vok.interface(), v.interface()) {
                t.errorf("arrays (%#v) compare NOT-ok (but should)", v.interface())
            }
        }
    }
    // check that type already in binary is found
    type T = integer
    check_same_type(t, array_of(5, type_of(1 as T)), ([T; 5])::zero())
}

//go:linkname test_array_of_gc reflect.TestArrayOfGC
export function test_array_of_gc(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    const N = 100
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = new(array_of(N, tt)).elem()
            {
                let mutable j = 0
                while j < v.len() {
                    let mutable p = &uintptr::zero()
                    *p = (i * N + j) as uintptr
                    v.index(j).set(value_of(p).convert(tt))
                    j += 1
                }
            }
            x = x.appending(v.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let v = value_of(xi)
        {
            let mutable j = 0
            while j < v.len() {
                let k = v.index(j).elem().interface()
                if k != (i * N + j) as uintptr {
                    t.errorf("lost x[%d][%d] = %d, want %d", i, j, k, i * N + j)
                }
                j += 1
            }
        }
    }
}

//go:linkname test_array_of_alg reflect.TestArrayOfAlg
export function test_array_of_alg(mutable t: &testing::T) {
    let mutable at = array_of(6, type_of(0 as byte))
    let mutable v1 = new(at).elem()
    let v2 = new(at).elem()
    if v1.interface() != v1.interface() {
        t.errorf("constructed array %v not equal to itself", v1.interface())
    }
    v1.index(5).set(value_of(1 as byte))
    {
        let i1 = v1.interface()
        let i2 = v2.interface()
        if i1 == i2 {
            t.errorf("constructed arrays %v and %v should not be equal", i1, i2)
        }
    }
    at = array_of(6, type_of(nil as [integer]))
    v1 = new(at).elem()
    should_panic("", function() {
        _ = v1.interface() == v1.interface()
    })
}

//go:linkname test_array_of_generic_alg reflect.TestArrayOfGenericAlg
export function test_array_of_generic_alg(mutable t: &testing::T) {
    let at1 = array_of(5, type_of("" as string))
    let at = array_of(6, at1)
    let v1 = new(at).elem()
    let v2 = new(at).elem()
    if v1.interface() != v1.interface() {
        t.errorf("constructed array %v not equal to itself", v1.interface())
    }
    v1.index(0).index(0).set(value_of("abc"))
    v2.index(0).index(0).set(value_of("efg"))
    {
        let i1 = v1.interface()
        let i2 = v2.interface()
        if i1 == i2 {
            t.errorf("constructed arrays %v and %v should not be equal", i1, i2)
        }
    }
    v1.index(0).index(0).set(value_of("abc"))
    v2.index(0).index(0).set(value_of((v1.index(0).index(0).string() + " ")[..<3]))
    {
        let i1 = v1.interface()
        let i2 = v2.interface()
        if i1 != i2 {
            t.errorf("constructed arrays %v and %v should be equal", i1, i2)
        }
    }
    let m = make_map(map_of(at, type_of(0 as integer)))
    m.set_map_index(v1, value_of(1))
    {
        let i1 = v1.interface()
        let i2 = v2.interface()
        if not m.map_index(v2).is_valid() {
            t.errorf("constructed arrays %v and %v have different hashes", i1, i2)
        }
    }
}

//go:linkname test_array_of_direct_iface reflect.TestArrayOfDirectIface
export function test_array_of_direct_iface(mutable t: &testing::T) {
    {
        type T = [&byte; 1]
        let mutable i1 = zero(type_of(T::zero())).interface()
        let v1 = value_of(&i1).elem()
        let p1 = v1.interface_data()[1]
        let mutable i2 = zero(array_of(1, pointer_to(type_of(0 as int8)))).interface()
        let v2 = value_of(&i2).elem()
        let p2 = v2.interface_data()[1]
        if p1 != 0 {
            t.errorf("got p1=%v. want=%v", p1, nil)
        }
        if p2 != 0 {
            t.errorf("got p2=%v. want=%v", p2, nil)
        }
    }
    {
        type T = [&byte; 0]
        let mutable i1 = zero(type_of(T::zero())).interface()
        let v1 = value_of(&i1).elem()
        let p1 = v1.interface_data()[1]
        let mutable i2 = zero(array_of(0, pointer_to(type_of(0 as int8)))).interface()
        let v2 = value_of(&i2).elem()
        let p2 = v2.interface_data()[1]
        if p1 == 0 {
            t.errorf("got p1=%v. want=not-%v", p1, nil)
        }
        if p2 == 0 {
            t.errorf("got p2=%v. want=not-%v", p2, nil)
        }
    }
}

//go:linkname test_array_of_panic_on_negative_length reflect.TestArrayOfPanicOnNegativeLength
// Ensure passing in negative lengths panics.
// See https://golang.org/issue/43603
export function test_array_of_panic_on_negative_length(t: &testing::T) {
    should_panic("reflect: negative length passed to ArrayOf", function() {
        array_of(-1, type_of(0 as byte))
    })
}

//go:linkname test_slice_of reflect.TestSliceOf
export function test_slice_of(mutable t: &testing::T) {
    // check construction and use of type not in binary
    type T = integer
    let st = slice_of(type_of(1 as T))
    {
        let got = st.string()
        let want = "[]reflect_test.T"
        if got != want {
            t.errorf("SliceOf(T(1)).String()=%q, want %q", got, want)
        }
    }
    let v = make_slice(st, 10, 10)
    runtime::gc()
    {
        let mutable i = 0
        while i < v.len() {
            v.index(i).set(value_of(i as T))
            runtime::gc()
            i += 1
        }
    }
    let s = fmt::sprint(v.interface())
    let want = "[0 1 2 3 4 5 6 7 8 9]"
    if s != want {
        t.errorf("constructed slice = %s, want %s", s, want)
    }
    // check that type already in binary is found
    type T1 = integer
    check_same_type(t, slice_of(type_of(1 as T1)), nil as [T1])
}

//go:linkname test_slice_overflow reflect.TestSliceOverflow
export function test_slice_overflow(mutable t: &testing::T) {
    // check that MakeSlice panics when size of slice overflows uint
    const S = 1e6
    let s = S as uint
    let l = ((1 << (unsafe::sizeof(nil as &byte) * 8)) - 1) / s + 1
    if l * s >= s {
        t.fatal("slice size does not overflow")
    }
    let x: [byte; S] = ([byte; 1000000])::zero()
    let st = slice_of(type_of(x))
    defer function() {
        let err = recover()
        if err == nil {
            t.fatal("slice overflow does not panic")
        }
    }()
    make_slice(st, l as integer, l as integer)
}

//go:linkname test_slice_of_gc reflect.TestSliceOfGC
export function test_slice_of_gc(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    let st = slice_of(tt)
    const N = 100
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = make_slice(st, N, N)
            {
                let mutable j = 0
                while j < v.len() {
                    let mutable p = &uintptr::zero()
                    *p = (i * N + j) as uintptr
                    v.index(j).set(value_of(p).convert(tt))
                    j += 1
                }
            }
            x = x.appending(v.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let v = value_of(xi)
        {
            let mutable j = 0
            while j < v.len() {
                let k = v.index(j).elem().interface()
                if k != (i * N + j) as uintptr {
                    t.errorf("lost x[%d][%d] = %d, want %d", i, j, k, i * N + j)
                }
                j += 1
            }
        }
    }
}

//go:linkname test_struct_of_field_name reflect.TestStructOfFieldName
export function test_struct_of_field_name(mutable t: &testing::T) {
    should_panic("has invalid name", function() {
        struct_of([reflect::StructField { name: "Valid", type: type_of("") }, reflect::StructField { name: "1nvalid", type: type_of("") }])
    })
    should_panic("has invalid name", function() {
        struct_of([reflect::StructField { name: "Val1d", type: type_of("") }, reflect::StructField { name: "+", type: type_of("") }])
    })
    should_panic("has no name", function() {
        struct_of([reflect::StructField { name: "", type: type_of("") }])
    })
    let valid_fields: [StructField] = [reflect::StructField { name: "φ", type: type_of("") }, reflect::StructField { name: "ValidName", type: type_of("") }, reflect::StructField { name: "Val1dNam5", type: type_of("") }]
    let valid_struct = struct_of(valid_fields)
    const STRUCT_STR = "struct { φ string; ValidName string; Val1dNam5 string }"
    {
        let got = valid_struct.string()
        let want = STRUCT_STR
        if got != want {
            t.errorf("StructOf(validFields).String()=%q, want %q", got, want)
        }
    }
}

//go:linkname test_struct_of reflect.TestStructOf
export function test_struct_of(mutable t: &testing::T) {
    let fields: [StructField] = [reflect::StructField { name: "S", tag: "s", type: type_of("") }, reflect::StructField { name: "X", tag: "x", type: type_of(0 as byte) }, reflect::StructField { name: "Y", type: type_of(0 as uint64) }, reflect::StructField { name: "Z", type: type_of(([uint16; 3])::zero()) }]
    let mutable st = struct_of(fields)
    let v = new(st).elem()
    runtime::gc()
    v.field_by_name("X").set(value_of(2 as byte))
    v.field_by_index([1]).set(value_of(1 as byte))
    runtime::gc()
    let s = fmt::sprint(v.interface())
    let want = "{ 1 0 [0 0 0]}"
    if s != want {
        t.errorf("constructed struct = %s, want %s", s, want)
    }
    const ST_STR = "struct { S string \"s\"; X uint8 \"x\"; Y uint64; Z [3]uint16 }"
    {
        let got = st.string()
        let want = ST_STR
        if got != want {
            t.errorf("StructOf(fields).String()=%q, want %q", got, want)
        }
    }
    let mutable stt = type_of(struct { export string: string, export x: byte, export y: uint64, export z: [uint16; 3] } {})
    if st.size() != stt.size() {
        t.errorf("constructed struct size = %v, want %v", st.size(), stt.size())
    }
    if st.align() != stt.align() {
        t.errorf("constructed struct align = %v, want %v", st.align(), stt.align())
    }
    if st.field_align() != stt.field_align() {
        t.errorf("constructed struct field align = %v, want %v", st.field_align(), stt.field_align())
    }
    {
        let mutable i = 0
        while i < st.num_field() {
            let o1 = st.field(i).offset
            let o2 = stt.field(i).offset
            if o1 != o2 {
                t.errorf("constructed struct field %v offset = %v, want %v", i, o1, o2)
            }
            i += 1
        }
    }
    st = struct_of([reflect::StructField { name: "F1", type: type_of(0 as byte) }, reflect::StructField { name: "F2", type: type_of(([&byte; 0])::zero()) }])
    stt = type_of(struct { export g1: byte, export g2: [&byte; 0] } {})
    if st.size() != stt.size() {
        t.errorf("constructed zero-padded struct size = %v, want %v", st.size(), stt.size())
    }
    if st.align() != stt.align() {
        t.errorf("constructed zero-padded struct align = %v, want %v", st.align(), stt.align())
    }
    if st.field_align() != stt.field_align() {
        t.errorf("constructed zero-padded struct field align = %v, want %v", st.field_align(), stt.field_align())
    }
    {
        let mutable i = 0
        while i < st.num_field() {
            let o1 = st.field(i).offset
            let o2 = stt.field(i).offset
            if o1 != o2 {
                t.errorf("constructed zero-padded struct field %v offset = %v, want %v", i, o1, o2)
            }
            i += 1
        }
    }
    should_panic("duplicate field", function() {
        struct_of([reflect::StructField { name: "string", pkg_path: "p", type: type_of("") }, reflect::StructField { name: "string", pkg_path: "p", type: type_of("") }])
    })
    should_panic("has no name", function() {
        struct_of([reflect::StructField { type: type_of("") }, reflect::StructField { name: "string", pkg_path: "p", type: type_of("") }])
    })
    should_panic("has no name", function() {
        struct_of([reflect::StructField { type: type_of("") }, reflect::StructField { type: type_of("") }])
    })
    check_same_type(t, struct_of(fields[2..<3]), struct { export y: uint64 } {})
    // gccgo used to fail this test.
    type StructFieldType = any
    check_same_type(t, struct_of([reflect::StructField { name: "F", type: type_of(nil as &StructFieldType).elem() }]), struct { export f: StructFieldType } {})
}

//go:linkname test_struct_of_export_rules reflect.TestStructOfExportRules
export function test_struct_of_export_rules(mutable t: &testing::T) {
    struct S1 {}
    struct S2 {}
    struct ΦType {}
    struct ΦType_1 {}
    let test_panic = function(i: integer, must_panic: boolean, f: () -> unit) {
        defer function() {
            let err = recover()
            if err == nil and must_panic {
                t.errorf("test-%d did not panic", i)
            }
            if err != nil and not must_panic {
                t.errorf("test-%d panicked: %v\n", i, err)
            }
        }()
        f()
    }
    let tests: [struct { field: StructField, must_panic: boolean, exported: boolean }] = [
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S1", anonymous: true, type: type_of(S1 {}) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S1", anonymous: true, type: type_of(nil as &S1) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s2", anonymous: true, type: type_of(S2 {}) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s2", anonymous: true, type: type_of(nil as &S2) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "Name", type: nil, pkg_path: "" }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "", type: type_of(S1 {}), pkg_path: "" }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S1", anonymous: true, type: type_of(S1 {}), pkg_path: "other/pkg" }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S1", anonymous: true, type: type_of(nil as &S1), pkg_path: "other/pkg" }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s2", anonymous: true, type: type_of(S2 {}), pkg_path: "other/pkg" }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s2", anonymous: true, type: type_of(nil as &S2), pkg_path: "other/pkg" }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s2", type: type_of(0 as integer), pkg_path: "other/pkg" } },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s2", type: type_of(0 as integer), pkg_path: "other/pkg" } },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S", type: type_of(S1 {}) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S", type: type_of(nil as &S1) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S", type: type_of(S2 {}) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "S", type: type_of(nil as &S2) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(S1 {}) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(nil as &S1) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(S2 {}) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(nil as &S2) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(S1 {}), pkg_path: "other/pkg" } },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(nil as &S1), pkg_path: "other/pkg" } },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(S2 {}), pkg_path: "other/pkg" } },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "s", type: type_of(nil as &S2), pkg_path: "other/pkg" } },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "", type: type_of(ΦType {}) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "", type: type_of(ΦType_1 {}) }, must_panic: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "Φ", type: type_of(0) }, exported: true },
        struct { field: reflect::StructField, must_panic: boolean, exported: boolean } { field: StructField { name: "φ", type: type_of(0) }, exported: false }
    ]
    for (i, test) in tests {
        test_panic(i, test.must_panic, function() {
            let typ = struct_of([test.field])
            if typ == nil {
                t.errorf("test-%d: error creating struct type", i)
                return
            }
            let field = typ.field(0)
            let n = field.name
            if n == "" {
                panic("field.Name must not be empty")
            }
            let exported = token::is_exported(n)
            if exported != test.exported {
                t.errorf("test-%d: got exported=%v want exported=%v", i, exported, test.exported)
            }
            if field.pkg_path != test.field.pkg_path {
                t.errorf("test-%d: got PkgPath=%q want pkgPath=%q", i, field.pkg_path, test.field.pkg_path)
            }
        })
    }
}

//go:linkname test_struct_of_gc reflect.TestStructOfGC
export function test_struct_of_gc(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    let fields: [StructField] = [reflect::StructField { name: "X", type: tt }, reflect::StructField { name: "Y", type: tt }]
    let st = struct_of(fields)
    const N = 10000
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = new(st).elem()
            {
                let mutable j = 0
                while j < v.num_field() {
                    let mutable p = &uintptr::zero()
                    *p = (i * N + j) as uintptr
                    v.field(j).set(value_of(p).convert(tt))
                    j += 1
                }
            }
            x = x.appending(v.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let v = value_of(xi)
        {
            let mutable j = 0
            while j < v.num_field() {
                let k = v.field(j).elem().interface()
                if k != (i * N + j) as uintptr {
                    t.errorf("lost x[%d].%c = %d, want %d", i, "XY"[j], k, i * N + j)
                }
                j += 1
            }
        }
    }
}

//go:linkname test_struct_of_alg reflect.TestStructOfAlg
export function test_struct_of_alg(mutable t: &testing::T) {
    let mutable st = struct_of([reflect::StructField { name: "X", tag: "x", type: type_of(0 as integer) }])
    let mutable v1 = new(st).elem()
    let v2 = new(st).elem()
    if not deep_equal(v1.interface(), v1.interface()) {
        t.errorf("constructed struct %v not equal to itself", v1.interface())
    }
    v1.field_by_name("X").set(value_of(1 as integer))
    {
        let i1 = v1.interface()
        let i2 = v2.interface()
        if deep_equal(i1, i2) {
            t.errorf("constructed structs %v and %v should not be equal", i1, i2)
        }
    }
    st = struct_of([reflect::StructField { name: "X", tag: "x", type: type_of(nil as [integer]) }])
    v1 = new(st).elem()
    should_panic("", function() {
        _ = v1.interface() == v1.interface()
    })
}

//go:linkname test_struct_of_generic_alg reflect.TestStructOfGenericAlg
export function test_struct_of_generic_alg(mutable t: &testing::T) {
    let st1 = struct_of([reflect::StructField { name: "X", tag: "x", type: type_of(0 as int64) }, reflect::StructField { name: "Y", type: type_of("" as string) }])
    let st = struct_of([reflect::StructField { name: "S0", type: st1 }, reflect::StructField { name: "S1", type: st1 }])
    let tests: [struct { rt: Type, idx: [integer] }] = [
        struct { rt: reflect::Type, idx: [integer] } { rt: st, idx: [0, 1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: st1, idx: [1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(([integer; 0])::zero()) }, reflect::StructField { name: "YY", type: type_of("") }]), idx: [1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(([integer; 0])::zero()) }, reflect::StructField { name: "YY", type: type_of("") }, reflect::StructField { name: "ZZ", type: type_of(([integer; 2])::zero()) }]), idx: [1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(([integer; 1])::zero()) }, reflect::StructField { name: "YY", type: type_of("") }]), idx: [1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(([integer; 1])::zero()) }, reflect::StructField { name: "YY", type: type_of("") }, reflect::StructField { name: "ZZ", type: type_of(([integer; 1])::zero()) }]), idx: [1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(([integer; 2])::zero()) }, reflect::StructField { name: "YY", type: type_of("") }, reflect::StructField { name: "ZZ", type: type_of(([integer; 2])::zero()) }]), idx: [1] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(0 as int64) }, reflect::StructField { name: "YY", type: type_of(0 as byte) }, reflect::StructField { name: "ZZ", type: type_of("") }]), idx: [2] },
        struct { rt: reflect::Type, idx: [integer] } { rt: struct_of([reflect::StructField { name: "XX", type: type_of(0 as int64) }, reflect::StructField { name: "YY", type: type_of(0 as int64) }, reflect::StructField { name: "ZZ", type: type_of("") }, reflect::StructField { name: "AA", type: type_of(([int64; 1])::zero()) }]), idx: [2] }
    ]
    for table in tests {
        let v1 = new(table.rt).elem()
        let v2 = new(table.rt).elem()
        if not deep_equal(v1.interface(), v1.interface()) {
            t.errorf("constructed struct %v not equal to itself", v1.interface())
        }
        v1.field_by_index(table.idx).set(value_of("abc"))
        v2.field_by_index(table.idx).set(value_of("def"))
        {
            let i1 = v1.interface()
            let i2 = v2.interface()
            if deep_equal(i1, i2) {
                t.errorf("constructed structs %v and %v should not be equal", i1, i2)
            }
        }
        let abc = "abc"
        v1.field_by_index(table.idx).set(value_of(abc))
        let val = "+" + abc + "-"
        v2.field_by_index(table.idx).set(value_of(val[1..<4]))
        {
            let i1 = v1.interface()
            let i2 = v2.interface()
            if not deep_equal(i1, i2) {
                t.errorf("constructed structs %v and %v should be equal", i1, i2)
            }
        }
        let m = make_map(map_of(table.rt, type_of(0 as integer)))
        m.set_map_index(v1, value_of(1))
        {
            let i1 = v1.interface()
            let i2 = v2.interface()
            if not m.map_index(v2).is_valid() {
                t.errorf("constructed structs %#v and %#v have different hashes", i1, i2)
            }
        }
        v2.field_by_index(table.idx).set(value_of("abc"))
        {
            let i1 = v1.interface()
            let i2 = v2.interface()
            if not deep_equal(i1, i2) {
                t.errorf("constructed structs %v and %v should be equal", i1, i2)
            }
        }
        {
            let i1 = v1.interface()
            let i2 = v2.interface()
            if not m.map_index(v2).is_valid() {
                t.errorf("constructed structs %v and %v have different hashes", i1, i2)
            }
        }
    }
}

//go:linkname test_struct_of_direct_iface reflect.TestStructOfDirectIface
export function test_struct_of_direct_iface(mutable t: &testing::T) {
    {
        struct T {
            export x: [&byte; 1],
        }
        let mutable i1 = zero(type_of(T {})).interface()
        let v1 = value_of(&i1).elem()
        let p1 = v1.interface_data()[1]
        let mutable i2 = zero(struct_of([reflect::StructField { name: "X", type: array_of(1, type_of(nil as &int8)) }])).interface()
        let v2 = value_of(&i2).elem()
        let p2 = v2.interface_data()[1]
        if p1 != 0 {
            t.errorf("got p1=%v. want=%v", p1, nil)
        }
        if p2 != 0 {
            t.errorf("got p2=%v. want=%v", p2, nil)
        }
    }
    {
        struct T {
            export x: [&byte; 0],
        }
        let mutable i1 = zero(type_of(T {})).interface()
        let v1 = value_of(&i1).elem()
        let p1 = v1.interface_data()[1]
        let mutable i2 = zero(struct_of([reflect::StructField { name: "X", type: array_of(0, type_of(nil as &int8)) }])).interface()
        let v2 = value_of(&i2).elem()
        let p2 = v2.interface_data()[1]
        if p1 == 0 {
            t.errorf("got p1=%v. want=not-%v", p1, nil)
        }
        if p2 == 0 {
            t.errorf("got p2=%v. want=not-%v", p2, nil)
        }
    }
}

export type StructI = integer

export function (i: StructI).get() -> integer {
    return i as integer
}

export type StructIPtr = integer

export function (i: &StructIPtr).get() -> integer {
    return (*i) as integer
}

export function (i: &StructIPtr).set(v: integer) {
    *(i as &integer) = v
}

export struct SettableStruct {
    export settable_field: integer,
}

export function (mutable p: &SettableStruct).set(v: integer) {
    p.settable_field = v
}

export struct SettablePointer {
    export settable_field: &integer,
}

export function (mutable p: &SettablePointer).set(v: integer) {
    *p.settable_field = v
}

//go:linkname test_struct_of_with_interface reflect.TestStructOfWithInterface
export function test_struct_of_with_interface(mutable t: &testing::T) {
    const WANT = 42
    interface Iface {
        function get() -> integer
    }
    interface IfaceSet {
        function set(_: integer)
    }
    let tests: [struct { name: string, typ: Type, val: Value, impl: boolean }] = [struct { name: string, typ: reflect::Type, val: reflect::Value, impl: boolean } {
        name: "StructI",
        typ: type_of(WANT as StructI),
        val: value_of(WANT as StructI),
        impl: true,
    }, struct { name: string, typ: reflect::Type, val: reflect::Value, impl: boolean } {
        name: "StructI",
        typ: pointer_to(type_of(WANT as StructI)),
        val: value_of(function() -> any {
            let mutable v = WANT as StructI
            return &v
        }()),
        impl: true,
    }, struct { name: string, typ: reflect::Type, val: reflect::Value, impl: boolean } {
        name: "StructIPtr",
        typ: pointer_to(type_of(WANT as StructIPtr)),
        val: value_of(function() -> any {
            let mutable v = WANT as StructIPtr
            return &v
        }()),
        impl: true,
    }, struct { name: string, typ: reflect::Type, val: reflect::Value, impl: boolean } {
        name: "StructIPtr",
        typ: type_of(WANT as StructIPtr),
        val: value_of(WANT as StructIPtr),
        impl: false,
    }]
    for (i, table) in tests {
        {
            let mutable j = 0
            while j < 2 {
                let mutable fields: [StructField] = nil
                if j == 1 {
                    fields = fields.appending(StructField { name: "Dummy", pkg_path: "", type: type_of(0 as integer) })
                }
                fields = fields.appending(StructField { name: table.name, anonymous: true, pkg_path: "", type: table.typ })
                if j == 1 and table.impl {
                    function() {
                        defer function() {
                            {
                                let err = recover()
                                if err == nil {
                                    t.errorf("test-%d-%d did not panic", i, j)
                                }
                            }
                        }()
                        _ = struct_of(fields)
                    }()
                    j += 1
                    continue
                }
                let rt = struct_of(fields)
                let rv = new(rt).elem()
                rv.field(j).set(table.val)
                {
                    let (_, ok) = try_as<Iface>(rv.interface())
                    if ok != table.impl {
                        if table.impl {
                            t.errorf("test-%d-%d: type=%v fails to implement Iface.\n", i, j, table.typ)
                        } else {
                            t.errorf("test-%d-%d: type=%v should NOT implement Iface\n", i, j, table.typ)
                        }
                        j += 1
                        continue
                    }
                }
                if not table.impl {
                    j += 1
                    continue
                }
                let v = (assert_as<Iface>(rv.interface())).get()
                if v != WANT {
                    t.errorf("test-%d-%d: x.Get()=%v. want=%v\n", i, j, v, WANT)
                }
                let fct = rv.method_by_name("Get")
                let out = fct.call(nil)
                if not deep_equal(out[0].interface(), WANT) {
                    t.errorf("test-%d-%d: x.Get()=%v. want=%v\n", i, j, out[0].interface(), WANT)
                }
                j += 1
            }
        }
    }
    let mutable fields: [StructField] = [reflect::StructField { name: "StructIPtr", anonymous: true, type: pointer_to(type_of(WANT as StructIPtr)) }]
    let mutable rt = struct_of(fields)
    let mutable rv = new(rt).elem()
    should_panic("", function() {
        (assert_as<IfaceSet>(rv.interface())).set(WANT)
    })
    fields = [reflect::StructField { name: "SettableStruct", anonymous: true, type: pointer_to(type_of(SettableStruct {})) }]
    rt = struct_of(fields)
    rv = new(rt).elem()
    should_panic("", function() {
        (assert_as<IfaceSet>(rv.interface())).set(WANT)
    })
    fields = [reflect::StructField { name: "SettableStruct", anonymous: true, type: pointer_to(type_of(SettableStruct {})) }, reflect::StructField { name: "EmptyStruct", anonymous: true, type: struct_of(nil) }]
    should_panic("", function() {
        struct_of(fields)
    })
    fields = [reflect::StructField { name: "SettablePointer", anonymous: true, type: type_of(SettablePointer {}) }, reflect::StructField { name: "EmptyStruct", anonymous: true, type: struct_of(nil) }]
    should_panic("", function() {
        struct_of(fields)
    })
}

//go:linkname test_struct_of_too_many_fields reflect.TestStructOfTooManyFields
export function test_struct_of_too_many_fields(mutable t: &testing::T) {
    let tt = struct_of([reflect::StructField { name: "Time", type: type_of(time::Time {}), anonymous: true }])
    {
        let (_, present) = tt.method_by_name("After")
        if not present {
            t.errorf("Expected method `After` to be found")
        }
    }
}

//go:linkname test_struct_of_different_pkg_path reflect.TestStructOfDifferentPkgPath
export function test_struct_of_different_pkg_path(t: &testing::T) {
    let fields: [StructField] = [reflect::StructField { name: "f1", pkg_path: "p1", type: type_of(0 as integer) }, reflect::StructField { name: "f2", pkg_path: "p2", type: type_of(0 as integer) }]
    should_panic("different PkgPath", function() {
        struct_of(fields)
    })
}

//go:linkname test_struct_of_too_large reflect.TestStructOfTooLarge
export function test_struct_of_too_large(mutable t: &testing::T) {
    let t1 = type_of(0 as byte)
    let t2 = type_of(0 as int16)
    let t4 = type_of(0 as int32)
    let t0 = array_of(0, t1)
    let big_type = struct_of([reflect::StructField { name: "F1", type: array_of((~(0 as uintptr) >> 1) as integer, t1) }, reflect::StructField { name: "F2", type: array_of(((~(0 as uintptr) >> 1) - 1) as integer, t1) }])
    struct Test {
        should_panic: boolean,
        fields: [StructField],
    }
    let tests = ([Test; 5]) { Test { should_panic: false, fields: [reflect::StructField { name: "F1", type: big_type }, reflect::StructField { name: "F2", type: array_of(2, t1) }] }, Test { should_panic: true, fields: [reflect::StructField { name: "F1", type: big_type }, reflect::StructField { name: "F2", type: array_of(3, t1) }] }, Test { should_panic: true, fields: [reflect::StructField { name: "F1", type: big_type }, reflect::StructField { name: "F2", type: t4 }] }, Test { should_panic: true, fields: [reflect::StructField { name: "F1", type: big_type }, reflect::StructField { name: "F2", type: array_of(2, t1) }, reflect::StructField { name: "F3", type: t0 }] }, Test { should_panic: true, fields: [reflect::StructField { name: "F1", type: t2 }, reflect::StructField { name: "F2", type: big_type }] } }
    for (i, tt) in tests {
        function() {
            defer function() {
                let err = recover()
                if not tt.should_panic {
                    if err != nil {
                        t.errorf("test %d should not panic, got %s", i, err)
                    }
                    return
                }
                if err == nil {
                    t.errorf("test %d expected to panic", i)
                    return
                }
                let s = fmt::sprintf("%s", err)
                if s != "reflect.StructOf: struct size would exceed virtual address space" {
                    t.errorf("test %d wrong panic message: %s", i, s)
                    return
                }
            }()
            _ = struct_of(tt.fields)
        }()
    }
}

//go:linkname test_struct_of_anonymous reflect.TestStructOfAnonymous
export function test_struct_of_anonymous(mutable t: &testing::T) {
    let s: any = struct { export d1: D1 } {}
    let f = type_of(s).field(0)
    let ds = struct_of([f])
    let st = type_of(s)
    let dt = new(ds).elem()
    if st != dt.type() {
        t.errorf("StructOf returned %s, want %s", dt.type(), st)
    }
    _ = assert_as<struct { export d1: D1 }>(dt.interface())
}

//go:linkname test_chan_of reflect.TestChanOf
export function test_chan_of(mutable t: &testing::T) {
    // check construction and use of type not in binary
    type T = string
    let ct = chan_of(BOTH_DIR, type_of("" as T))
    let v = make_chan(ct, 2)
    runtime::gc()
    v.send(value_of("hello" as T))
    runtime::gc()
    v.send(value_of("world" as T))
    runtime::gc()
    let (sv1, _) = v.recv()
    let (sv2, _) = v.recv()
    let s1 = sv1.string()
    let s2 = sv2.string()
    if s1 != "hello" or s2 != "world" {
        t.errorf("constructed chan: have %q, %q, want %q, %q", s1, s2, "hello", "world")
    }
    // check that type already in binary is found
    type T1 = integer
    check_same_type(t, chan_of(BOTH_DIR, type_of(1 as T1)), nil as Channel<T1>)
    let left: Channel<Channel<T>> = nil
    let right: Channel<Channel<T>> = nil
    let t_left = chan_of(SEND_DIR, chan_of(BOTH_DIR, type_of("" as T)))
    let t_right = chan_of(BOTH_DIR, chan_of(RECV_DIR, type_of("" as T)))
    if t_left != type_of(left) {
        t.errorf("chan<-chan: have %s, want %T", t_left, left)
    }
    if t_right != type_of(right) {
        t.errorf("chan<-chan: have %s, want %T", t_right, right)
    }
}

//go:linkname test_chan_of_dir reflect.TestChanOfDir
export function test_chan_of_dir(mutable t: &testing::T) {
    // check construction and use of type not in binary
    type T = string
    let crt = chan_of(RECV_DIR, type_of("" as T))
    let cst = chan_of(SEND_DIR, type_of("" as T))
    // check that type already in binary is found
    type T1 = integer
    check_same_type(t, chan_of(RECV_DIR, type_of(1 as T1)), nil as Channel<T1>)
    check_same_type(t, chan_of(SEND_DIR, type_of(1 as T1)), nil as Channel<T1>)
    if crt.chan_dir().string() != "<-chan" {
        t.errorf("chan dir: have %q, want %q", crt.chan_dir().string(), "<-chan")
    }
    if cst.chan_dir().string() != "chan<-" {
        t.errorf("chan dir: have %q, want %q", cst.chan_dir().string(), "chan<-")
    }
}

//go:linkname test_chan_of_gc reflect.TestChanOfGC
export function test_chan_of_gc(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    let ct = chan_of(BOTH_DIR, tt)
    // NOTE: The garbage collector handles allocated channels specially,
    // so we have to save pointers to channels in x; the pointer code will
    // use the gc info in the newly constructed chan type.
    const N = 100
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = make_chan(ct, N)
            {
                let mutable j = 0
                while j < N {
                    let mutable p = &uintptr::zero()
                    *p = (i * N + j) as uintptr
                    v.send(value_of(p).convert(tt))
                    j += 1
                }
            }
            let pv = new(ct)
            pv.elem().set(v)
            x = x.appending(pv.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let v = value_of(xi).elem()
        {
            let mutable j = 0
            while j < N {
                let (pv, _) = v.recv()
                let k = pv.elem().interface()
                if k != (i * N + j) as uintptr {
                    t.errorf("lost x[%d][%d] = %d, want %d", i, j, k, i * N + j)
                }
                j += 1
            }
        }
    }
}

//go:linkname test_map_of reflect.TestMapOf
export function test_map_of(mutable t: &testing::T) {
    // check construction and use of type not in binary
    type K = string
    type V = float
    let v = make_map(map_of(type_of("" as K), type_of(0 as V)))
    runtime::gc()
    v.set_map_index(value_of("a" as K), value_of(1 as V))
    runtime::gc()
    let s = fmt::sprint(v.interface())
    let want = "map[a:1]"
    if s != want {
        t.errorf("constructed map = %s, want %s", s, want)
    }
    check_same_type(t, map_of(type_of(0 as V), type_of("" as K)), nil as {V: K})
    should_panic("invalid key type", function() {
        map_of(type_of(nil as () -> unit), type_of(false))
    })
}

//go:linkname test_map_of_gc_keys reflect.TestMapOfGCKeys
export function test_map_of_gc_keys(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    let mt = map_of(tt, type_of(false))
    // NOTE: The garbage collector handles allocated maps specially,
    // so we have to save pointers to maps in x; the pointer code will
    // use the gc info in the newly constructed map type.
    const N = 100
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = make_map(mt)
            {
                let mutable j = 0
                while j < N {
                    let mutable p = &uintptr::zero()
                    *p = (i * N + j) as uintptr
                    v.set_map_index(value_of(p).convert(tt), value_of(true))
                    j += 1
                }
            }
            let pv = new(mt)
            pv.elem().set(v)
            x = x.appending(pv.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let v = value_of(xi).elem()
        let mutable out: [integer] = nil
        for kv in v.map_keys() {
            out = out.appending(assert_as<uintptr>(kv.elem().interface()) as integer)
        }
        slices::sort(out)
        for (j, k) in out {
            if k != i * N + j {
                t.errorf("lost x[%d][%d] = %d, want %d", i, j, k, i * N + j)
            }
        }
    }
}

//go:linkname test_map_of_gc_big_key reflect.TestMapOfGCBigKey
// Test assignment and access to a map with keys larger than word size.
export function test_map_of_gc_big_key(mutable t: &testing::T) {
    struct KV {
        i: int64,
        j: int64,
    }
    let kv_typ = type_for<KV>()
    let mt = map_of(kv_typ, kv_typ)
    const N = 100
    let m = make_map(mt)
    {
        let mutable i = 0
        while i < N {
            let kv = KV { i: i as int64, j: (i + 1) as int64 }
            m.set_map_index(value_of(kv), value_of(kv))
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            let kv = KV { i: i as int64, j: (i + 1) as int64 }
            let elem = assert_as<KV>(m.map_index(value_of(kv)).interface())
            if elem != kv {
                t.errorf("lost m[%v] = %v, want %v", kv, elem, kv)
            }
            i += 1
        }
    }
}

//go:linkname test_map_of_gc_values reflect.TestMapOfGCValues
export function test_map_of_gc_values(mutable t: &testing::T) {
    type T = &uintptr
    let tt = type_of(nil as T)
    let mt = map_of(type_of(1), tt)
    // NOTE: The garbage collector handles allocated maps specially,
    // so we have to save pointers to maps in x; the pointer code will
    // use the gc info in the newly constructed map type.
    const N = 100
    let mutable x: [any] = nil
    {
        let mutable i = 0
        while i < N {
            let v = make_map(mt)
            {
                let mutable j = 0
                while j < N {
                    let mutable p = &uintptr::zero()
                    *p = (i * N + j) as uintptr
                    v.set_map_index(value_of(j), value_of(p).convert(tt))
                    j += 1
                }
            }
            let pv = new(mt)
            pv.elem().set(v)
            x = x.appending(pv.interface())
            i += 1
        }
    }
    runtime::gc()
    for (i, xi) in x {
        let v = value_of(xi).elem()
        {
            let mutable j = 0
            while j < N {
                let k = assert_as<uintptr>(v.map_index(value_of(j)).elem().interface())
                if k != (i * N + j) as uintptr {
                    t.errorf("lost x[%d][%d] = %d, want %d", i, j, k, i * N + j)
                }
                j += 1
            }
        }
    }
}

//go:linkname test_typelinks_sorted reflect.TestTypelinksSorted
export function test_typelinks_sorted(mutable t: &testing::T) {
    let mutable last: string = ""
    for (i, n) in type_links() {
        if n < last {
            t.errorf("typelinks not sorted: %q [%d] > %q [%d]", last, i - 1, n, i)
        }
        last = n
    }
}

//go:linkname test_func_of reflect.TestFuncOf
export function test_func_of(mutable t: &testing::T) {
    // check construction and use of type not in binary
    type K = string
    type V = float
    let fn = function(args: [Value]) -> [Value] {
        if args.length() != 1 {
            t.errorf("args == %v, want exactly one arg", args)
        } else if args[0].type() != type_of("" as K) {
            t.errorf("args[0] is type %v, want %v", args[0].type(), type_of("" as K))
        } else if args[0].string() != "gopher" {
            t.errorf("args[0] = %q, want %q", args[0].string(), "gopher")
        }
        return [value_of(3.14 as V)]
    }
    let v = make_func(func_of([type_of("" as K)], [type_of(0 as V)], false), fn)
    let outs = v.call([value_of("gopher" as K)])
    if outs.length() != 1 {
        t.fatalf("v.Call returned %v, want exactly one result", outs)
    } else if outs[0].type() != type_of(0 as V) {
        t.fatalf("c.Call[0] is type %v, want %v", outs[0].type(), type_of(0 as V))
    }
    let f = outs[0].float()
    if f != 3.14 {
        t.errorf("constructed func returned %f, want %f", f, 3.14)
    }
    // check that types already in binary are found
    type T1 = integer
    let test_cases: [struct { in: [Type], out: [Type], variadic: boolean, want: any }] = [
        struct { in: [reflect::Type], out: [reflect::Type], variadic: boolean, want: any } { in: [type_of(0 as T1)], want: nil as (T1) -> unit },
        struct { in: [reflect::Type], out: [reflect::Type], variadic: boolean, want: any } { in: [type_of(0 as integer)], want: nil as (integer) -> unit },
        struct { in: [reflect::Type], out: [reflect::Type], variadic: boolean, want: any } { in: [slice_of(type_of(0 as integer))], variadic: true, want: nil as ([integer]) -> unit },
        struct { in: [reflect::Type], out: [reflect::Type], variadic: boolean, want: any } { in: [type_of(0 as integer)], out: [type_of(false)], want: nil as (integer) -> boolean },
        struct { in: [reflect::Type], out: [reflect::Type], variadic: boolean, want: any } { in: [type_of(0 as integer)], out: [type_of(false), type_of("")], want: nil as (integer) -> (boolean, string) }
    ]
    for tt in test_cases {
        check_same_type(t, func_of(tt.in, tt.out, tt.variadic), tt.want)
    }
    func_of([type_of(1), type_of(""), slice_of(type_of(false))], nil, true)
    should_panic("must be slice", function() {
        func_of([type_of(0), type_of(""), type_of(false)], nil, true)
    })
    should_panic("must be slice", function() {
        func_of(nil, nil, true)
    })
    let mutable in: [Type] = nil
    {
        let mutable i = 0
        while i < 51 {
            in = in.appending(type_of(1))
            i += 1
        }
    }
    func_of(in, nil, false)
}

export struct R0 {
    export r1: &R1,
    export r2: &R2,
    export r3: &R3,
    export r4: &R4,
}

export struct R1 {
    export r5: &R5,
    export r6: &R6,
    export r7: &R7,
    export r8: &R8,
}

export type R2 = R1

export type R3 = R1

export type R4 = R1

export struct R5 {
    export r9: &R9,
    export r10: &R10,
    export r11: &R11,
    export r12: &R12,
}

export type R6 = R5

export type R7 = R5

export type R8 = R5

export struct R9 {
    export r13: &R13,
    export r14: &R14,
    export r15: &R15,
    export r16: &R16,
}

export type R10 = R9

export type R11 = R9

export type R12 = R9

export struct R13 {
    export r17: &R17,
    export r18: &R18,
    export r19: &R19,
    export r20: &R20,
}

export type R14 = R13

export type R15 = R13

export type R16 = R13

export struct R17 {
    export r21: &R21,
    export r22: &R22,
    export r23: &R23,
    export r24: &R24,
}

export type R18 = R17

export type R19 = R17

export type R20 = R17

export struct R21 {
    export x: integer,
}

export type R22 = R21

export type R23 = R21

export type R24 = R21

//go:linkname test_embed reflect.TestEmbed
export function test_embed(mutable t: &testing::T) {
    let typ = type_of(R0 {})
    let (f, ok) = typ.field_by_name("X")
    if ok {
        t.fatalf("FieldByName(\"X\") should fail, returned %v", f.index)
    }
}

//go:linkname test_allocs_interface_big reflect.TestAllocsInterfaceBig
export function test_allocs_interface_big(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping malloc count in short mode")
    }
    let v = value_of(S {})
    {
        let allocs = testing::allocs_per_run(100, function() {
            v.interface()
        })
        if allocs > 0 {
            t.error("allocs:", allocs)
        }
    }
}

//go:linkname test_allocs_interface_small reflect.TestAllocsInterfaceSmall
export function test_allocs_interface_small(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping malloc count in short mode")
    }
    let v = value_of(0 as int64)
    {
        let allocs = testing::allocs_per_run(100, function() {
            v.interface()
        })
        if allocs > 0 {
            t.error("allocs:", allocs)
        }
    }
}

// An exhaustive is a mechanism for writing exhaustive or stochastic tests.
// The basic usage is:
// for x.Next() {
// ... code using x.Maybe() or x.Choice(n) to create test cases ...
// }
// Each iteration of the loop returns a different set of results, until all
// possible result sets have been explored. It is okay for different code paths
// to make different method call sequences on x, but there must be no
// other source of non-determinism in the call sequences.
// When faced with a new decision, x chooses randomly. Future explorations
// of that path will choose successive values for the result. Thus, stopping
// the loop after a fixed number of iterations gives somewhat stochastic
// testing.
// Example:
// for x.Next() {
// v := make([]bool, x.Choose(4))
// for i := range v {
// v[i] = x.Maybe()
// }
// fmt.Println(v)
// }
// prints (in some order):
// []
// [false]
// [true]
// [false false]
// [false true]
// ...
// [true true]
// [false false false]
// ...
// [true true true]
// [false false false false]
// ...
// [true true true true]
struct Exhaustive {
    r: &rand::Rand,
    pos: integer,
    last: [Choice],
}

struct Choice {
    off: integer,
    n: integer,
    max: integer,
}

export function (mutable x: &Exhaustive).next() -> boolean {
    if x.r == nil {
        x.r = rand::new(rand::new_source(time::now().unix_nano()))
    }
    x.pos = 0
    if x.last == nil {
        x.last = []
        return true
    }
    {
        let mutable i = x.last.length() - 1
        while i >= 0 {
            let mutable c = &x.last[i]
            if c.n + 1 < c.max {
                c.n += 1
                x.last = x.last[..<i + 1]
                return true
            }
            i -= 1
        }
    }
    return false
}

export function (mutable x: &Exhaustive).choose(max: integer) -> integer {
    if x.pos >= x.last.length() {
        x.last = x.last.appending(Choice { off: x.r.intn(max), n: 0, max: max })
    }
    let c = &x.last[x.pos]
    x.pos += 1
    if c.max != max {
        panic("inconsistent use of exhaustive tester")
    }
    return (c.n + c.off) % max
}

export function (mutable x: &Exhaustive).maybe() -> boolean {
    return x.choose(2) == 1
}

//go:linkname gc_func reflect.GCFunc
export function gc_func(args: [Value]) -> [Value] {
    runtime::gc()
    return []
}

//go:linkname test_reflect_func_traceback reflect.TestReflectFuncTraceback
export function test_reflect_func_traceback(t: &testing::T) {
    let f = make_func(type_of(function() {
    }), gc_func)
    f.call([])
}

//go:linkname test_reflect_method_traceback reflect.TestReflectMethodTraceback
export function test_reflect_method_traceback(mutable t: &testing::T) {
    let p = Point { x: 3, y: 4 }
    let m = value_of(p).method_by_name("GCMethod")
    let i = value_of(m.interface()).call([value_of(5)])[0].int()
    if i != 8 {
        t.errorf("Call returned %d; want 8", i)
    }
}

//go:linkname test_small_zero reflect.TestSmallZero
export function test_small_zero(mutable t: &testing::T) {
    type T = [byte; 10]
    let typ = type_of(T::zero())
    {
        let allocs = testing::allocs_per_run(100, function() {
            zero(typ)
        })
        if allocs > 0 {
            t.errorf("Creating small zero values caused %f allocs, want 0", allocs)
        }
    }
}

//go:linkname test_big_zero reflect.TestBigZero
export function test_big_zero(mutable t: &testing::T) {
    const SIZE = 1 << 10
    let v: [byte; SIZE] = ([byte; 1024])::zero()
    let z = assert_as<[byte; SIZE]>(zero(value_of(v).type()).interface())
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

//go:linkname test_zero_set reflect.TestZeroSet
export function test_zero_set(mutable t: &testing::T) {
    type T = [byte; 16]
    struct S {
        a: uint64,
        export t: T,
        b: uint64,
    }
    let mutable v = S { a: 0xaaaaaaaaaaaaaaaa, t: T { 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9 }, b: 0xbbbbbbbbbbbbbbbb }
    value_of(&v).elem().field(1).set(zero(type_of(T::zero())))
    if v != S { a: 0xaaaaaaaaaaaaaaaa, b: 0xbbbbbbbbbbbbbbbb } {
        t.fatalf("Setting a field to a Zero value didn't work")
    }
}

//go:linkname test_field_by_index_nil reflect.TestFieldByIndexNil
export function test_field_by_index_nil(mutable t: &testing::T) {
    struct P {
        export f: integer,
    }
    struct T {
        export p: &P,
    }
    let v = value_of(T {})
    v.field_by_name("P")
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.fatalf("no error")
            } else if not strings::contains(fmt::sprint(err), "nil pointer to embedded struct") {
                t.fatalf("err=%q, wanted error containing \"nil pointer to embedded struct\"", err)
            }
        }
    }()
    v.field_by_name("F")
    t.fatalf("did not panic")
}

export struct Outer {
    export inner: &Inner,
    export r: io::Reader,
}

export function (self_recv: Outer).m() {
    self_recv.inner.m()
}

export struct Inner {
    export x: &Outer,
    export p1: uintptr,
    export p2: uintptr,
}

export function (mutable pi: &Inner).m() {
    pi.x.inner = nil
    pi.p1 = 1
    pi.p2 = pi as unsafe::Pointer as uintptr
}

//go:linkname test_call_method_jump reflect.TestCallMethodJump
export function test_call_method_jump(t: &testing::T) {
    *call_gc = true
    let mutable p = &Outer { inner: &Inner {} }
    p.inner.x = p
    value_of(p).method(0).call(nil)
    *call_gc = false
}

//go:linkname test_call_arg_live reflect.TestCallArgLive
export function test_call_arg_live(mutable t: &testing::T) {
    struct T {
        export x: &string,
        export y: &string,
    }
    let f = function(mutable t: T) {
        *t.x = "ok"
    }
    *call_gc = true
    let x = &string::zero()
    runtime::set_finalizer(x, function(p: &string) {
        if *p != "ok" {
            t.errorf("x dead prematurely")
        }
    })
    let v = T { x: x, y: nil }
    value_of(f).call([value_of(v)])
    *call_gc = false
}

//go:linkname test_make_func_stack_copy reflect.TestMakeFuncStackCopy
export function test_make_func_stack_copy(mutable t: &testing::T) {
    let target = function(in: [Value]) -> [Value] {
        runtime::gc()
        use_stack(16)
        return [value_of(9)]
    }
    let mutable concrete: (&integer, integer) -> integer = nil
    let fn = make_func(value_of(concrete).type(), target)
    value_of(&concrete).elem().set(fn)
    let x = concrete(nil, 7)
    if x != 9 {
        t.errorf("have %d want 9", x)
    }
}

//go:linkname use_stack reflect.useStack
// use about n KB of stack
function use_stack(n: integer) {
    if n == 0 {
        return
    }
    let b: [byte; 1024] = ([byte; 1024])::zero()
    use_stack(n - 1 + (b[99] as integer))
}

export struct Impl {}

export function (Impl).f() {
}

//go:linkname test_value_string reflect.TestValueString
export function test_value_string(mutable t: &testing::T) {
    let rv = value_of(Impl {})
    if rv.string() != "<reflect_test.Impl Value>" {
        t.errorf("ValueOf(Impl{}).String() = %q, want %q", rv.string(), "<reflect_test.Impl Value>")
    }
    let method = rv.method(0)
    if method.string() != "<func() Value>" {
        t.errorf("ValueOf(Impl{}).Method(0).String() = %q, want %q", method.string(), "<func() Value>")
    }
}

//go:linkname test_invalid reflect.TestInvalid
export function test_invalid(mutable t: &testing::T) {
    // Used to have inconsistency between IsValid() and Kind() != Invalid.
    struct T {
        v: any,
    }
    let mutable v = value_of(T {}).field(0)
    if v.is_valid() != true or v.kind() != INTERFACE {
        t.errorf("field: IsValid=%v, Kind=%v, want true, Interface", v.is_valid(), v.kind())
    }
    v = v.elem()
    if v.is_valid() != false or v.kind() != INVALID {
        t.errorf("field elem: IsValid=%v, Kind=%v, want false, Invalid", v.is_valid(), v.kind())
    }
}

//go:linkname test_large reflect.TestLarge
// Issue 8917.
export function test_large(t: &testing::T) {
    let fv = value_of(function(_: [&byte; 256]) {
    })
    fv.call([value_of(([&byte; 256])::zero())])
}

//go:linkname field_index_recover reflect.fieldIndexRecover
function field_index_recover(t: Type, i: integer) -> any {
    let mutable recovered: any = nil
    defer function() {
        recovered = recover()
    }()
    t.field(i)
    return recovered
}

//go:linkname test_type_field_out_of_range_panic reflect.TestTypeFieldOutOfRangePanic
// Issue 15046.
export function test_type_field_out_of_range_panic(mutable t: &testing::T) {
    let typ = type_of(struct { export x: integer } { x: 10 })
    let test_indices = ([struct { i: integer, must_panic: boolean }; 4]) { struct { i: integer, must_panic: boolean } { i: -2, must_panic: true }, struct { i: integer, must_panic: boolean } { i: 0, must_panic: false }, struct { i: integer, must_panic: boolean } { i: 1, must_panic: true }, struct { i: integer, must_panic: boolean } { i: 1 << 10, must_panic: true } }
    for (i, tt) in test_indices {
        let recovered_err = field_index_recover(typ, tt.i)
        if tt.must_panic {
            if recovered_err == nil {
                t.errorf("#%d: fieldIndex %d expected to panic", i, tt.i)
            }
        } else {
            if recovered_err != nil {
                t.errorf("#%d: got err=%v, expected no panic", i, recovered_err)
            }
        }
    }
}

//go:linkname test_type_field_read_only reflect.TestTypeFieldReadOnly
export function test_type_field_read_only(mutable t: &testing::T) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.skip("test does not fault on GOOS=js")
    }
    let typ = type_for<struct { f: integer }>()
    let mutable f = typ.field(0)
    defer debug::set_panic_on_fault(debug::set_panic_on_fault(true))
    should_panic("", function() {
        f.index[0] = 1
    })
}

//go:linkname test_call_gc reflect.TestCallGC
// Issue 9179.
export function test_call_gc(t: &testing::T) {
    let f = function(a: string, b: string, c: string, d: string, e: string) {
    }
    let g = function(in: [Value]) -> [Value] {
        runtime::gc()
        return nil
    }
    let typ = value_of(f).type()
    let f2 = assert_as<(string, string, string, string, string) -> unit>(make_func(typ, g).interface())
    f2("four", "five5", "six666", "seven77", "eight888")
}

//go:linkname test_keep_func_live reflect.TestKeepFuncLive
// Issue 18635 (function version).
export function test_keep_func_live(t: &testing::T) {
    let typ = type_of(function(i: integer) {
    })
    let mutable f: ([Value]) -> [Value] = nil
    let mutable g: ([Value]) -> [Value] = nil
    f = function(in: [Value]) -> [Value] {
        clobber()
        let i = in[0].int() as integer
        if i > 0 {
            (assert_as<(integer) -> unit>(make_func(typ, g).interface()))(i - 1)
        }
        return nil
    }
    g = function(in: [Value]) -> [Value] {
        clobber()
        let i = in[0].int() as integer
        (assert_as<(integer) -> unit>(make_func(typ, f).interface()))(i)
        return nil
    }
    make_func(typ, f).call([value_of(10)])
}

export type UnExportedFirst = integer

export function (i: UnExportedFirst).φ_exported() {
}

function (i: UnExportedFirst).unexported() {
}

//go:linkname test_method_by_name_un_exported_first reflect.TestMethodByNameUnExportedFirst
// Issue 21177
export function test_method_by_name_un_exported_first(mutable t: &testing::T) {
    defer function() {
        if recover() != nil {
            t.errorf("should not panic")
        }
    }()
    let typ = type_of(0 as UnExportedFirst)
    let (m, _) = typ.method_by_name("ΦExported")
    if m.name != "ΦExported" {
        t.errorf("got %s, expected ΦExported", m.name)
    }
}

// Issue 18635 (method version).
export struct KeepMethodLive {}

export function (k: KeepMethodLive).method1(i: integer) {
    clobber()
    if i > 0 {
        (assert_as<(integer) -> unit>(value_of(k).method_by_name("Method2").interface()))(i - 1)
    }
}

export function (k: KeepMethodLive).method2(i: integer) {
    clobber()
    (assert_as<(integer) -> unit>(value_of(k).method_by_name("Method1").interface()))(i)
}

//go:linkname test_keep_method_live reflect.TestKeepMethodLive
export function test_keep_method_live(t: &testing::T) {
    KeepMethodLive {}.method1(10)
}

// clobber tries to clobber unreachable memory.
function clobber() {
    runtime::gc()
    {
        let mutable i = 1
        while i < 32 {
            {
                let mutable j = 0
                while j < 10 {
                    let obj = ([&byte])::with_length(i)
                    sink = obj
                    j += 1
                }
            }
            i += 1
        }
    }
    runtime::gc()
}

//go:linkname test_func_layout reflect.TestFuncLayout
export function test_func_layout(mutable t: &testing::T) {
    let align = function(x: uintptr) -> uintptr {
        return (x + goarch::PTR_SIZE - 1) & ~((goarch::PTR_SIZE - 1) as uintptr)
    }
    let mutable r: [byte] = nil
    if goarch::PTR_SIZE == 4 {
        r = [0, 0, 0, 1]
    } else {
        r = [0, 0, 1]
    }
    struct S {
        a: uintptr,
        b: uintptr,
        c: &byte,
        d: &byte,
    }
    struct Test {
        rcvr: Type,
        typ: Type,
        size: uintptr,
        argsize: uintptr,
        ret_offset: uintptr,
        stack: [byte],
        gc: [byte],
        in_regs: [byte],
        out_regs: [byte],
        int_regs: integer,
        float_regs: integer,
        float_reg_size: uintptr,
    }
    let tests: [Test] = [Test {
        typ: value_of(function(a: string, b: string) -> string {
            return ""
        }).type(),
        size: 6 * goarch::PTR_SIZE,
        argsize: 4 * goarch::PTR_SIZE,
        ret_offset: 4 * goarch::PTR_SIZE,
        stack: [1, 0, 1, 0, 1],
        gc: [1, 0, 1, 0, 1],
    }, Test {
        typ: value_of(function(a: uint32, b: uint32, c: uint32, p: &byte, d: uint16) {
        }).type(),
        size: align(align(3 * 4) + goarch::PTR_SIZE + 2),
        argsize: align(3 * 4) + goarch::PTR_SIZE + 2,
        ret_offset: align(align(3 * 4) + goarch::PTR_SIZE + 2),
        stack: r,
        gc: r,
    }, Test {
        typ: value_of(function(a: {integer: integer}, b: uintptr, c: any) {
        }).type(),
        size: 4 * goarch::PTR_SIZE,
        argsize: 4 * goarch::PTR_SIZE,
        ret_offset: 4 * goarch::PTR_SIZE,
        stack: [1, 0, 1, 1],
        gc: [1, 0, 1, 1],
    }, Test {
        typ: value_of(function(a: S) {
        }).type(),
        size: 4 * goarch::PTR_SIZE,
        argsize: 4 * goarch::PTR_SIZE,
        ret_offset: 4 * goarch::PTR_SIZE,
        stack: [0, 0, 1, 1],
        gc: [0, 0, 1, 1],
    }, Test {
        rcvr: value_of(nil as &byte).type(),
        typ: value_of(function(a: uintptr, b: &integer) {
        }).type(),
        size: 3 * goarch::PTR_SIZE,
        argsize: 3 * goarch::PTR_SIZE,
        ret_offset: 3 * goarch::PTR_SIZE,
        stack: [1, 0, 1],
        gc: [1, 0, 1],
    }, Test {
        typ: value_of(function(a: uintptr) {
        }).type(),
        size: goarch::PTR_SIZE,
        argsize: goarch::PTR_SIZE,
        ret_offset: goarch::PTR_SIZE,
        stack: [],
        gc: [],
    }, Test {
        typ: value_of(function() -> uintptr {
            return 0
        }).type(),
        size: goarch::PTR_SIZE,
        argsize: 0,
        ret_offset: 0,
        stack: [],
        gc: [],
    }, Test {
        rcvr: value_of(0 as uintptr).type(),
        typ: value_of(function(a: uintptr) {
        }).type(),
        size: 2 * goarch::PTR_SIZE,
        argsize: 2 * goarch::PTR_SIZE,
        ret_offset: 2 * goarch::PTR_SIZE,
        stack: [1],
        gc: [1],
    }]
    for lt in tests {
        let mutable name = lt.typ.string()
        if lt.rcvr != nil {
            name = lt.rcvr.string() + "." + name
        }
        t.run(name, function(mutable t: &testing::T) {
            defer set_arg_regs(set_arg_regs(lt.int_regs, lt.float_regs, lt.float_reg_size))
            let (typ, argsize, ret_offset, stack, gc, in_regs, out_regs, ptrs) = func_layout(lt.typ, lt.rcvr)
            if typ.size() != lt.size {
                t.errorf("funcLayout(%v, %v).size=%d, want %d", lt.typ, lt.rcvr, typ.size(), lt.size)
            }
            if argsize != lt.argsize {
                t.errorf("funcLayout(%v, %v).argsize=%d, want %d", lt.typ, lt.rcvr, argsize, lt.argsize)
            }
            if ret_offset != lt.ret_offset {
                t.errorf("funcLayout(%v, %v).retOffset=%d, want %d", lt.typ, lt.rcvr, ret_offset, lt.ret_offset)
            }
            if not bytes::equal(stack, lt.stack) {
                t.errorf("funcLayout(%v, %v).stack=%v, want %v", lt.typ, lt.rcvr, stack, lt.stack)
            }
            if not bytes::equal(gc, lt.gc) {
                t.errorf("funcLayout(%v, %v).gc=%v, want %v", lt.typ, lt.rcvr, gc, lt.gc)
            }
            if not bytes::equal(in_regs, lt.in_regs) {
                t.errorf("funcLayout(%v, %v).inRegs=%v, want %v", lt.typ, lt.rcvr, in_regs, lt.in_regs)
            }
            if not bytes::equal(out_regs, lt.out_regs) {
                t.errorf("funcLayout(%v, %v).outRegs=%v, want %v", lt.typ, lt.rcvr, out_regs, lt.out_regs)
            }
            if (ptrs and stack.length() == 0) or (not ptrs and stack.length() > 0) {
                t.errorf("funcLayout(%v, %v) pointers flag=%v, want %v", lt.typ, lt.rcvr, ptrs, not ptrs)
            }
        })
    }
}

//go:linkname trim_bitmap reflect.trimBitmap
// trim_bitmap removes trailing 0 elements from b and returns the result.
function trim_bitmap(mutable b: [byte]) -> [byte] {
    while b.length() > 0 and b[b.length() - 1] == 0 {
        b = b[..<b.length() - 1]
    }
    return b
}

//go:linkname verify_gc_bits reflect.verifyGCBits
function verify_gc_bits(mutable t: &testing::T, typ: Type, mutable bits: [byte]) {
    let heap_bits = gc_bits(new(typ).interface())
    bits = trim_bitmap(bits)
    if bytes::has_prefix(heap_bits, bits) {
        return
    }
    let (_, _, line, _) = runtime::caller(1)
    t.errorf("line %d: heapBits incorrect for %v\nhave %v\nwant %v", line, typ, heap_bits, bits)
}

//go:linkname verify_gc_bits_slice reflect.verifyGCBitsSlice
function verify_gc_bits_slice(mutable t: &testing::T, typ: Type, cap: integer, mutable bits: [byte]) {
    let val = make_slice(typ, 0, cap)
    let data = new_at(typ.elem(), val.unsafe_pointer())
    let heap_bits = gc_bits(data.interface())
    bits = trim_bitmap(rep(cap, bits))
    if bytes::equal(heap_bits, bits) {
        return
    }
    if heap_bits.length() > bits.length() and bytes::equal(heap_bits[..<bits.length()], bits) {
        return
    }
    let (_, _, line, _) = runtime::caller(1)
    t.errorf("line %d: heapBits incorrect for make(%v, 0, %v)\nhave %v\nwant %v", line, typ, cap, heap_bits, bits)
}

// Building blocks for types seen by the compiler (like [2]Xscalar).
// The compiler will create the type structures for the derived types,
// including their GC metadata.
export struct Xscalar {
    x: uintptr,
}

export struct Xptr {
    x: &byte,
}

export struct Xptrscalar {
    byte: &byte,
    uintptr: uintptr,
}

export struct Xscalarptr {
    uintptr: uintptr,
    byte: &byte,
}

export struct Xbigptrscalar {
    _pad0: [&byte; 100],
    _pad1: [uintptr; 100],
}

//go:linkname tscalar reflect.Tscalar
export let mutable tscalar: Type

//go:linkname tint64 reflect.Tint64
export let mutable tint64: Type

//go:linkname tptr reflect.Tptr
export let mutable tptr: Type

//go:linkname tscalarptr reflect.Tscalarptr
export let mutable tscalarptr: Type

//go:linkname tptrscalar reflect.Tptrscalar
export let mutable tptrscalar: Type

//go:linkname tbigptrscalar reflect.Tbigptrscalar
export let mutable tbigptrscalar: Type

function init() {
    // Building blocks for types constructed by reflect.
    // This code is in a separate block so that code below
    // cannot accidentally refer to these.
    // The compiler must NOT see types derived from these
    // (for example, [2]Scalar must NOT appear in the program),
    // or else reflect will use it instead of having to construct one.
    // The goal is to test the construction.
    struct Scalar {
        x: uintptr,
    }
    struct Ptr {
        x: &byte,
    }
    struct Ptrscalar {
        byte: &byte,
        uintptr: uintptr,
    }
    struct Scalarptr {
        uintptr: uintptr,
        byte: &byte,
    }
    struct Bigptrscalar {
        _pad0: [&byte; 100],
        _pad1: [uintptr; 100],
    }
    type Int64 = int64
    tscalar = type_of(Scalar {})
    tint64 = type_of(0 as Int64)
    tptr = type_of(Ptr {})
    tscalarptr = type_of(Scalarptr {})
    tptrscalar = type_of(Ptrscalar {})
    tbigptrscalar = type_of(Bigptrscalar {})
}

let empty: [byte] = []

//go:linkname test_gc_bits reflect.TestGCBits
export function test_gc_bits(t: &testing::T) {
    verify_gc_bits(t, type_of(nil as &byte), [1])
    verify_gc_bits(t, type_of(Xscalar {}), empty)
    verify_gc_bits(t, tscalar, empty)
    verify_gc_bits(t, type_of(Xptr {}), lit(1))
    verify_gc_bits(t, tptr, lit(1))
    verify_gc_bits(t, type_of(Xscalarptr {}), lit(0, 1))
    verify_gc_bits(t, tscalarptr, lit(0, 1))
    verify_gc_bits(t, type_of(Xptrscalar {}), lit(1))
    verify_gc_bits(t, tptrscalar, lit(1))
    verify_gc_bits(t, type_of(([Xptr; 0])::zero()), empty)
    verify_gc_bits(t, array_of(0, tptr), empty)
    verify_gc_bits(t, type_of(([Xptrscalar; 1])::zero()), lit(1))
    verify_gc_bits(t, array_of(1, tptrscalar), lit(1))
    verify_gc_bits(t, type_of(([Xscalar; 2])::zero()), empty)
    verify_gc_bits(t, array_of(2, tscalar), empty)
    verify_gc_bits(t, type_of(([Xscalar; 10000])::zero()), empty)
    verify_gc_bits(t, array_of(10000, tscalar), empty)
    verify_gc_bits(t, type_of(([Xptr; 2])::zero()), lit(1, 1))
    verify_gc_bits(t, array_of(2, tptr), lit(1, 1))
    verify_gc_bits(t, type_of(([Xptr; 10000])::zero()), rep(10000, lit(1)))
    verify_gc_bits(t, array_of(10000, tptr), rep(10000, lit(1)))
    verify_gc_bits(t, type_of(([Xscalarptr; 2])::zero()), lit(0, 1, 0, 1))
    verify_gc_bits(t, array_of(2, tscalarptr), lit(0, 1, 0, 1))
    verify_gc_bits(t, type_of(([Xscalarptr; 10000])::zero()), rep(10000, lit(0, 1)))
    verify_gc_bits(t, array_of(10000, tscalarptr), rep(10000, lit(0, 1)))
    verify_gc_bits(t, type_of(([Xptrscalar; 2])::zero()), lit(1, 0, 1))
    verify_gc_bits(t, array_of(2, tptrscalar), lit(1, 0, 1))
    verify_gc_bits(t, type_of(([Xptrscalar; 10000])::zero()), rep(10000, lit(1, 0)))
    verify_gc_bits(t, array_of(10000, tptrscalar), rep(10000, lit(1, 0)))
    verify_gc_bits(t, type_of(([[Xptrscalar; 10000]; 1])::zero()), rep(10000, lit(1, 0)))
    verify_gc_bits(t, array_of(1, array_of(10000, tptrscalar)), rep(10000, lit(1, 0)))
    verify_gc_bits(t, type_of(([[Xptrscalar; 10000]; 2])::zero()), rep(2 * 10000, lit(1, 0)))
    verify_gc_bits(t, array_of(2, array_of(10000, tptrscalar)), rep(2 * 10000, lit(1, 0)))
    verify_gc_bits(t, type_of(([Xbigptrscalar; 4])::zero()), join(rep(3, join(rep(100, lit(1)), rep(100, lit(0)))), rep(100, lit(1))))
    verify_gc_bits(t, array_of(4, tbigptrscalar), join(rep(3, join(rep(100, lit(1)), rep(100, lit(0)))), rep(100, lit(1))))
    verify_gc_bits_slice(t, type_of(nil as [Xptr]), 0, empty)
    verify_gc_bits_slice(t, slice_of(tptr), 0, empty)
    verify_gc_bits_slice(t, type_of(nil as [Xptrscalar]), 1, lit(1))
    verify_gc_bits_slice(t, slice_of(tptrscalar), 1, lit(1))
    verify_gc_bits_slice(t, type_of(nil as [Xscalar]), 2, lit(0))
    verify_gc_bits_slice(t, slice_of(tscalar), 2, lit(0))
    verify_gc_bits_slice(t, type_of(nil as [Xscalar]), 10000, lit(0))
    verify_gc_bits_slice(t, slice_of(tscalar), 10000, lit(0))
    verify_gc_bits_slice(t, type_of(nil as [Xptr]), 2, lit(1))
    verify_gc_bits_slice(t, slice_of(tptr), 2, lit(1))
    verify_gc_bits_slice(t, type_of(nil as [Xptr]), 10000, lit(1))
    verify_gc_bits_slice(t, slice_of(tptr), 10000, lit(1))
    verify_gc_bits_slice(t, type_of(nil as [Xscalarptr]), 2, lit(0, 1))
    verify_gc_bits_slice(t, slice_of(tscalarptr), 2, lit(0, 1))
    verify_gc_bits_slice(t, type_of(nil as [Xscalarptr]), 10000, lit(0, 1))
    verify_gc_bits_slice(t, slice_of(tscalarptr), 10000, lit(0, 1))
    verify_gc_bits_slice(t, type_of(nil as [Xptrscalar]), 2, lit(1, 0))
    verify_gc_bits_slice(t, slice_of(tptrscalar), 2, lit(1, 0))
    verify_gc_bits_slice(t, type_of(nil as [Xptrscalar]), 10000, lit(1, 0))
    verify_gc_bits_slice(t, slice_of(tptrscalar), 10000, lit(1, 0))
    verify_gc_bits_slice(t, type_of(nil as [[Xptrscalar; 10000]]), 1, rep(10000, lit(1, 0)))
    verify_gc_bits_slice(t, slice_of(array_of(10000, tptrscalar)), 1, rep(10000, lit(1, 0)))
    verify_gc_bits_slice(t, type_of(nil as [[Xptrscalar; 10000]]), 2, rep(10000, lit(1, 0)))
    verify_gc_bits_slice(t, slice_of(array_of(10000, tptrscalar)), 2, rep(10000, lit(1, 0)))
    verify_gc_bits_slice(t, type_of(nil as [Xbigptrscalar]), 4, join(rep(100, lit(1)), rep(100, lit(0))))
    verify_gc_bits_slice(t, slice_of(tbigptrscalar), 4, join(rep(100, lit(1)), rep(100, lit(0))))
    verify_gc_bits(t, type_of(nil as Channel<[Xscalar; 100]>), lit(1))
    verify_gc_bits(t, chan_of(BOTH_DIR, array_of(100, tscalar)), lit(1))
    verify_gc_bits(t, type_of(nil as ([Xscalarptr; 10000]) -> unit), lit(1))
    verify_gc_bits(t, func_of([array_of(10000, tscalarptr)], nil, false), lit(1))
    verify_gc_bits(t, type_of(nil as {[Xscalarptr; 10000]: Xscalar}), lit(1))
    verify_gc_bits(t, map_of(array_of(10000, tscalarptr), tscalar), lit(1))
    verify_gc_bits(t, type_of(nil as &[Xscalar; 10000]), lit(1))
    verify_gc_bits(t, pointer_to(array_of(10000, tscalar)), lit(1))
    verify_gc_bits(t, type_of(nil as [[Xscalar; 10000]]), lit(1))
    verify_gc_bits(t, slice_of(array_of(10000, tscalar)), lit(1))
}

function rep(n: integer, b: [byte]) -> [byte] {
    return bytes::repeat(b, n)
}

function join(b: [[byte]]...) -> [byte] {
    return bytes::join(b, nil)
}

function lit(x: [byte]...) -> [byte] {
    return x
}

//go:linkname test_type_of_type_of reflect.TestTypeOfTypeOf
export function test_type_of_type_of(mutable t: &testing::T) {
    let check = function(name: string, typ: Type) {
        {
            let underlying = type_of(typ).string()
            if underlying != "*reflect.rtype" {
                t.errorf("%v returned %v, not *reflect.rtype", name, underlying)
            }
        }
    }
    struct T {
        int: integer,
    }
    check("TypeOf", type_of(T {}))
    check("ArrayOf", array_of(10, type_of(T {})))
    check("ChanOf", chan_of(BOTH_DIR, type_of(T {})))
    check("FuncOf", func_of([type_of(T {})], nil, false))
    check("MapOf", map_of(type_of(T {}), type_of(T {})))
    check("PtrTo", pointer_to(type_of(T {})))
    check("SliceOf", slice_of(type_of(T {})))
}

export struct XM {
    _boolean: boolean,
}

export function (&XM).string() -> string {
    return ""
}

//go:linkname test_ptr_to_methods reflect.TestPtrToMethods
export function test_ptr_to_methods(mutable t: &testing::T) {
    let y = struct { export xm: XM } {}
    let yp = new(type_of(y)).interface()
    let (_, ok) = try_as<fmt::Stringer>(yp)
    if not ok {
        t.fatal("does not implement Stringer, but should")
    }
}

//go:linkname test_map_alloc reflect.TestMapAlloc
export function test_map_alloc(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    let m = value_of(({integer: integer})::with_capacity(10))
    let k = value_of(5)
    let v = value_of(7)
    let mutable allocs = testing::allocs_per_run(100, function() {
        m.set_map_index(k, v)
    })
    if allocs > 0.5 {
        t.errorf("allocs per map assignment: want 0 got %f", allocs)
    }
    const SIZE = 1000
    let mutable tmp = 0
    let val = value_of(&tmp).elem()
    allocs = testing::allocs_per_run(100, function() {
        let mv = make_map_with_size(type_of(({integer: integer})::new()), SIZE)
        {
            let mutable i = 0
            while i < SIZE / 2 {
                val.set_int(i as int64)
                mv.set_map_index(val, val)
                i += 1
            }
        }
    })
    if allocs > 10 {
        t.errorf("allocs per map assignment: want at most 10 got %f", allocs)
    }
}

//go:linkname test_chan_alloc reflect.TestChanAlloc
export function test_chan_alloc(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    let c = value_of(Channel<&integer>::new(1))
    let v = value_of(&integer::zero())
    let allocs = testing::allocs_per_run(100, function() {
        c.send(v)
        (_, _) = c.recv()
    })
    if allocs < 0.5 or allocs > 1.5 {
        t.errorf("allocs per chan send/recv: want 1 got %f", allocs)
    }
}

export type TheNameOfThisTypeIsExactly255BytesLongSoWhenTheCompilerPrependsTheReflectTestPackageNameAndExtraStarTheLinkerRuntimeAndReflectPackagesWillHaveToCorrectlyDecodeTheSecondLengthByte0123456789_0123456789_0123456789_0123456789_0123456789_012345678 = integer

struct NameTest {
    v: any,
    want: string,
}

//go:linkname name_tests reflect.nameTests
let name_tests: [NameTest] = [
    NameTest { v: nil as &int32, want: "int32" }, NameTest { v: nil as &D1, want: "D1" },
    NameTest { v: nil as &[D1], want: "" }, NameTest { v: nil as &Channel<D1>, want: "" },
    NameTest { v: nil as &() -> D1, want: "" }, NameTest { v: nil as &Channel<D1>, want: "" },
    NameTest { v: nil as &Channel<D1>, want: "" }, NameTest { v: nil as &any, want: "" },
    NameTest { v: nil as &interface { function f() }, want: "" },
    NameTest { v: nil as &TheNameOfThisTypeIsExactly255BytesLongSoWhenTheCompilerPrependsTheReflectTestPackageNameAndExtraStarTheLinkerRuntimeAndReflectPackagesWillHaveToCorrectlyDecodeTheSecondLengthByte0123456789_0123456789_0123456789_0123456789_0123456789_012345678, want: "TheNameOfThisTypeIsExactly255BytesLongSoWhenTheCompilerPrependsTheReflectTestPackageNameAndExtraStarTheLinkerRuntimeAndReflectPackagesWillHaveToCorrectlyDecodeTheSecondLengthByte0123456789_0123456789_0123456789_0123456789_0123456789_012345678" }
]

//go:linkname test_names reflect.TestNames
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

//go:linkname test_exported reflect.TestExported
export function test_exported(mutable t: &testing::T) {
    struct ΦExported {}
    struct ΦUnexported {}
    type BigP = &Big
    type P_1 = integer
    type P = &P_1
    type P2 = P
    type P3 = P
    struct ExportTest {
        v: any,
        want: boolean,
    }
    let export_tests: [ExportTest] = [
        ExportTest { v: D1 {}, want: true }, ExportTest { v: nil as &D1, want: true },
        ExportTest { v: Big {}, want: false }, ExportTest { v: nil as &Big, want: false },
        ExportTest { v: nil as BigP, want: true }, ExportTest { v: nil as &BigP, want: true },
        ExportTest { v: ΦExported {}, want: true },
        ExportTest { v: ΦUnexported {}, want: false }, ExportTest { v: 0 as P_1, want: true },
        ExportTest { v: nil as P, want: false }, ExportTest { v: nil as P2, want: true },
        ExportTest { v: nil as P3, want: false }
    ]
    for (i, test) in export_tests {
        let typ = type_of(test.v)
        {
            let got = is_exported(typ)
            if got != test.want {
                t.errorf("%d: %s exported=%v, want %v", i, typ.name(), got, test.want)
            }
        }
    }
}

//go:linkname test_type_strings reflect.TestTypeStrings
export function test_type_strings(mutable t: &testing::T) {
    struct StringTest {
        typ: Type,
        want: string,
    }
    let string_tests: [StringTest] = [StringTest { typ: type_of(function(_: integer) {
    }), want: "func(int)" }, StringTest { typ: func_of([type_of(0 as integer)], nil, false), want: "func(int)" }, StringTest { typ: type_of(XM {}), want: "reflect_test.XM" }, StringTest { typ: type_of(&XM {}), want: "*reflect_test.XM" }, StringTest { typ: type_of((&XM {}).string), want: "func() string" }, StringTest { typ: type_of(&XM {}).method(0).type, want: "func(*reflect_test.XM) string" }, StringTest { typ: chan_of(3, type_of(XM {})), want: "chan reflect_test.XM" }, StringTest { typ: map_of(type_of(0 as integer), type_of(XM {})), want: "map[int]reflect_test.XM" }, StringTest { typ: array_of(3, type_of(XM {})), want: "[3]reflect_test.XM" }, StringTest { typ: array_of(3, type_of(struct {})), want: "[3]struct {}" }]
    for (i, test) in string_tests {
        {
            let got = test.typ.string()
            let want = test.want
            if got != want {
                t.errorf("type %d String()=%q, want %q", i, got, want)
            }
        }
    }
}

//go:linkname test_offset_lock reflect.TestOffsetLock
export function test_offset_lock(t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 4 {
            wg.add(1)
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < 50 {
                        resolve_reflect_name(fmt::sprintf("OffsetLockName:%d:%d", i, j))
                        j += 1
                    }
                }
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname test_swapper reflect.TestSwapper
export function test_swapper(mutable t: &testing::T) {
    type I = integer
    let mutable a: I = 0
    let mutable b: I = 0
    let mutable c: I = 0
    struct Pair {
        x: integer,
        y: integer,
    }
    struct PairPtr {
        x: integer,
        y: integer,
        p: &I,
    }
    type S = string
    let tests: [struct { in: any, i: integer, j: integer, want: any }] = [struct { in: any, i: integer, j: integer, want: any } {
        in: ([integer]) { 1, 20, 300 },
        i: 0,
        j: 2,
        want: ([integer]) { 300, 20, 1 },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([uintptr]) { 1, 20, 300 },
        i: 0,
        j: 2,
        want: ([uintptr]) { 300, 20, 1 },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([int16]) { 1, 20, 300 },
        i: 0,
        j: 2,
        want: ([int16]) { 300, 20, 1 },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([int8]) { 1, 20, 100 },
        i: 0,
        j: 2,
        want: ([int8]) { 100, 20, 1 },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([&I]) { &a, &b, &c },
        i: 0,
        j: 2,
        want: ([&I]) { &c, &b, &a },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([string]) { "eric", "sergey", "larry" },
        i: 0,
        j: 2,
        want: ([string]) { "larry", "sergey", "eric" },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([S]) { "eric", "sergey", "larry" },
        i: 0,
        j: 2,
        want: ([S]) { "larry", "sergey", "eric" },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([Pair]) { Pair { x: 1, y: 2 }, Pair { x: 3, y: 4 }, Pair { x: 5, y: 6 } },
        i: 0,
        j: 2,
        want: ([Pair]) { Pair { x: 5, y: 6 }, Pair { x: 3, y: 4 }, Pair { x: 1, y: 2 } },
    }, struct { in: any, i: integer, j: integer, want: any } {
        in: ([PairPtr]) { PairPtr { x: 1, y: 2, p: &a }, PairPtr { x: 3, y: 4, p: &b }, PairPtr { x: 5, y: 6, p: &c } },
        i: 0,
        j: 2,
        want: ([PairPtr]) { PairPtr { x: 5, y: 6, p: &c }, PairPtr { x: 3, y: 4, p: &b }, PairPtr { x: 1, y: 2, p: &a } },
    }]
    for (i, tt) in tests {
        let in_str = fmt::sprint(tt.in)
        swapper(tt.in)(tt.i, tt.j)
        if not deep_equal(tt.in, tt.want) {
            t.errorf("%d. swapping %v and %v of %v = %v; want %v", i, tt.i, tt.j, in_str, tt.in, tt.want)
        }
    }
}

//go:linkname test_unaddressable_field reflect.TestUnaddressableField
// test_unaddressable_field tests that the reflect package will not allow
// a type from another package to be used as a named type with an
// unexported field.
// This ensures that unexported fields cannot be modified by other packages.
export function test_unaddressable_field(t: &testing::T) {
    let b: Buffer = any::zero()
    let mutable local_buffer = struct { buf: [byte] } {}
    let lv = value_of(&local_buffer).elem()
    let rv = value_of(b)
    should_panic("Set", function() {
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

//go:linkname test_alias_names reflect.TestAliasNames
export function test_alias_names(mutable t: &testing::T) {
    let t1 = Talias1 { byte: 1, uint8: 2, int: 3, int32: 4, rune: 5 }
    let mutable out = fmt::sprintf("%#v", t1)
    let mutable want = "reflect_test.Talias1{byte:0x1, uint8:0x2, int:3, int32:4, rune:5}"
    if out != want {
        t.errorf("Talias1 print:\nhave: %s\nwant: %s", out, want)
    }
    let t2 = Talias2 { tint: 1, tint2: 2 }
    out = fmt::sprintf("%#v", t2)
    want = "reflect_test.Talias2{Tint:1, Tint2:2}"
    if out != want {
        t.errorf("Talias2 print:\nhave: %s\nwant: %s", out, want)
    }
}

//go:linkname test_issue22031 reflect.TestIssue22031
export function test_issue22031(mutable t: &testing::T) {
    type S = [struct { export c: integer }]
    struct T1 {
        s: S,
    }
    struct T2 {
        f: S,
    }
    let tests: [Value] = [value_of(T1 { s: [struct { export c: integer } {}] }).field(0).index(0).field(0), value_of(T2 { f: [struct { export c: integer } {}] }).field(0).index(0).field(0)]
    for (i, test) in tests {
        if test.can_set() {
            t.errorf("%d: CanSet: got true, want false", i)
        }
    }
}

export type NonExportedFirst = integer

export function (i: NonExportedFirst).φ_exported() {
}

function (i: NonExportedFirst).nonexported() -> integer {
    panic("wrong")
}

//go:linkname test_issue22073 reflect.TestIssue22073
export function test_issue22073(mutable t: &testing::T) {
    let m = value_of(0 as NonExportedFirst).method(0)
    {
        let got = m.type().num_out()
        if got != 0 {
            t.errorf("NumOut: got %v, want 0", got)
        }
    }
    m.call(nil)
}

//go:linkname test_map_iter_non_empty_map reflect.TestMapIterNonEmptyMap
export function test_map_iter_non_empty_map(mutable t: &testing::T) {
    let m = { "one": 1, "two": 2, "three": 3 }
    let iter = value_of(m).map_range()
    {
        let got = iterate_to_string(iter)
        let want = "[one: 1, three: 3, two: 2]"
        if got != want {
            t.errorf("iterator returned %s (after sorting), want %s", got, want)
        }
    }
}

//go:linkname test_map_iter_nil_map reflect.TestMapIterNilMap
export function test_map_iter_nil_map(mutable t: &testing::T) {
    let m: {string: integer} = nil
    let iter = value_of(m).map_range()
    {
        let got = iterate_to_string(iter)
        let want = "[]"
        if got != want {
            t.errorf("non-empty result iteratoring nil map: %s", got)
        }
    }
}

//go:linkname test_map_iter_reset reflect.TestMapIterReset
export function test_map_iter_reset(mutable t: &testing::T) {
    let mutable iter = &MapIter {}
    function() {
        defer function() {
            recover()
        }()
        iter.next()
        t.error("Next did not panic")
    }()
    let m = { "one": 1, "two": 2, "three": 3 }
    iter.reset(value_of(m))
    {
        let got = iterate_to_string(iter)
        let want = "[one: 1, three: 3, two: 2]"
        if got != want {
            t.errorf("iterator returned %s (after sorting), want %s", got, want)
        }
    }
    iter.reset(Value {})
    function() {
        defer function() {
            recover()
        }()
        iter.next()
        t.error("Next did not panic")
    }()
    let m2 = { 1: "one", 2: "two", 3: "three" }
    iter.reset(value_of(m2))
    {
        let got = iterate_to_string(iter)
        let want = "[1: one, 2: two, 3: three]"
        if got != want {
            t.errorf("iterator returned %s (after sorting), want %s", got, want)
        }
    }
    let m3 = { 1 << 0: 1 << 1, 1 << 1: 1 << 2, 1 << 2: 1 << 3 }
    let kv = new(type_of(0 as uint64)).elem()
    {
        let mutable i = 0
        while i < 5 {
            let mutable seenk: uint64 = 0
            let mutable seenv: uint64 = 0
            iter.reset(value_of(m3))
            while iter.next() {
                kv.set_iter_key(iter)
                seenk ^= kv.uint()
                kv.set_iter_value(iter)
                seenv ^= kv.uint()
            }
            if seenk != 0b111 {
                t.errorf("iteration yielded keys %b, want %b", seenk, 0b111)
            }
            if seenv != 0b1110 {
                t.errorf("iteration yielded values %b, want %b", seenv, 0b1110)
            }
            i += 1
        }
    }
    let n = testing::allocs_per_run(10, function() {
        iter.reset(value_of(m2))
        iter.reset(Value {})
    }) as integer
    if not asan::ENABLED and n > 0 {
        t.errorf("MapIter.Reset allocated %d times", n)
    }
}

//go:linkname test_map_iter_safety reflect.TestMapIterSafety
export function test_map_iter_safety(mutable t: &testing::T) {
    function() {
        defer function() {
            recover()
        }()
        (&MapIter {}).key()
        t.fatal("Key did not panic")
    }()
    function() {
        defer function() {
            recover()
        }()
        (&MapIter {}).value()
        t.fatal("Value did not panic")
    }()
    function() {
        defer function() {
            recover()
        }()
        (&MapIter {}).next()
        t.fatal("Next did not panic")
    }()
    let m: {string: integer} = nil
    let mutable iter = value_of(m).map_range()
    function() {
        defer function() {
            recover()
        }()
        iter.key()
        t.fatal("Key did not panic")
    }()
    function() {
        defer function() {
            recover()
        }()
        iter.value()
        t.fatal("Value did not panic")
    }()
    iter.next()
    function() {
        defer function() {
            recover()
        }()
        iter.key()
        t.fatal("Key did not panic")
    }()
    function() {
        defer function() {
            recover()
        }()
        iter.value()
        t.fatal("Value did not panic")
    }()
    function() {
        defer function() {
            recover()
        }()
        iter.next()
        t.fatal("Next did not panic")
    }()
}

//go:linkname test_map_iter_next reflect.TestMapIterNext
export function test_map_iter_next(mutable t: &testing::T) {
    let mutable m = ({string: integer})::new()
    let iter = value_of(m).map_range()
    m["one"] = 1
    {
        let got = iterate_to_string(iter)
        let want = "[one: 1]"
        if got != want {
            t.errorf("iterator returned deleted elements: got %s, want %s", got, want)
        }
    }
}

//go:linkname test_map_iter_delete0 reflect.TestMapIterDelete0
export function test_map_iter_delete0(mutable t: &testing::T) {
    let m = { "one": 1, "two": 2, "three": 3 }
    let iter = value_of(m).map_range()
    m.remove("one")
    m.remove("two")
    m.remove("three")
    {
        let got = iterate_to_string(iter)
        let want = "[]"
        if got != want {
            t.errorf("iterator returned deleted elements: got %s, want %s", got, want)
        }
    }
}

//go:linkname test_map_iter_delete1 reflect.TestMapIterDelete1
export function test_map_iter_delete1(mutable t: &testing::T) {
    let m = { "one": 1, "two": 2, "three": 3 }
    let mutable iter = value_of(m).map_range()
    let mutable got: [string] = nil
    while iter.next() {
        got = got.appending(fmt::sprint(iter.key(), iter.value()))
        m.remove("one")
        m.remove("two")
        m.remove("three")
    }
    if got.length() != 1 {
        t.errorf("iterator returned wrong number of elements: got %d, want 1", got.length())
    }
}

//go:linkname iterate_to_string reflect.iterateToString
// iterate_to_string returns the set of elements
// returned by an iterator in readable form.
function iterate_to_string(mutable it: &MapIter) -> string {
    let mutable got: [string] = nil
    while it.next() {
        let line = fmt::sprintf("%v: %v", it.key(), it.value())
        got = got.appending(line)
    }
    slices::sort(got)
    return "[" + strings::join(got, ", ") + "]"
}

//go:linkname test_convertible_to reflect.TestConvertibleTo
export function test_convertible_to(mutable t: &testing::T) {
    let t1 = value_of(example1::MyStruct {}).type()
    let t2 = value_of(example2::MyStruct {}).type()
    if t1.convertible_to(t2) {
        t.fatalf("(%s).ConvertibleTo(%s) = true, want false", t1, t2)
    }
    let t3 = value_of(nil as [example1::MyStruct]).type()
    let t4 = value_of(nil as [example2::MyStruct]).type()
    if t3.convertible_to(t4) {
        t.fatalf("(%s).ConvertibleTo(%s) = true, want false", t3, t4)
    }
}

//go:linkname test_set_iter reflect.TestSetIter
export function test_set_iter(mutable t: &testing::T) {
    let data = { "foo": 1, "bar": 2, "baz": 3 }
    let mutable m = value_of(data)
    let mutable i = m.map_range()
    let k = new(type_of("")).elem()
    let v = new(type_of(0)).elem()
    should_panic("Value.SetIterKey called before Next", function() {
        k.set_iter_key(i)
    })
    should_panic("Value.SetIterValue called before Next", function() {
        v.set_iter_value(i)
    })
    let mutable data2 = ({string: integer})::new()
    while i.next() {
        k.set_iter_key(i)
        v.set_iter_value(i)
        data2[assert_as<string>(k.interface())] = assert_as<integer>(v.interface())
    }
    if not deep_equal(data, data2) {
        t.errorf("maps not equal, got %v want %v", data2, data)
    }
    should_panic("Value.SetIterKey called on exhausted iterator", function() {
        k.set_iter_key(i)
    })
    should_panic("Value.SetIterValue called on exhausted iterator", function() {
        v.set_iter_value(i)
    })
    i.reset(m)
    i.next()
    should_panic("Value.SetIterKey using unaddressable value", function() {
        value_of("").set_iter_key(i)
    })
    should_panic("Value.SetIterValue using unaddressable value", function() {
        value_of(0).set_iter_value(i)
    })
    should_panic("value of type string is not assignable to type int", function() {
        new(type_of(0)).elem().set_iter_key(i)
    })
    should_panic("value of type int is not assignable to type string", function() {
        new(type_of("")).elem().set_iter_value(i)
    })
    let mutable x: any = nil
    let y = value_of(&x).elem()
    y.set_iter_key(i)
    {
        let (_, ok) = data[assert_as<string>(x)]
        if not ok {
            t.errorf("got key %s which is not in map", x)
        }
    }
    y.set_iter_value(i)
    if assert_as<integer>(x) < 1 or assert_as<integer>(x) > 3 {
        t.errorf("got value %d which is not in map", x)
    }
    let mutable a = 88
    let mutable b = 99
    let pp = { &a: &b }
    i = value_of(pp).map_range()
    i.next()
    y.set_iter_key(i)
    {
        let got = *assert_as<&integer>(y.interface())
        if got != a {
            t.errorf("pointer incorrect: got %d want %d", got, a)
        }
    }
    y.set_iter_value(i)
    {
        let got = *assert_as<&integer>(y.interface())
        if got != b {
            t.errorf("pointer incorrect: got %d want %d", got, b)
        }
    }
    m = value_of(struct { m: {string: integer} } { m: data }).field(0)
    {
        let mutable iter = m.map_range()
        while iter.next() {
            should_panic("using value obtained using unexported field", function() {
                k.set_iter_key(iter)
            })
            should_panic("using value obtained using unexported field", function() {
                v.set_iter_value(iter)
            })
        }
    }
}

//go:linkname test_method_call_value_code_ptr reflect.TestMethodCallValueCodePtr
export function test_method_call_value_code_ptr(mutable t: &testing::T) {
    let m = value_of(Point {}).method(1)
    let want = method_value_call_code_ptr()
    {
        let got = m.unsafe_pointer() as uintptr
        if got != want {
            t.errorf("methodValueCall code pointer mismatched, want: %v, got: %v", want, got)
        }
    }
    {
        let got = m.pointer()
        if got != want {
            t.errorf("methodValueCall code pointer mismatched, want: %v, got: %v", want, got)
        }
    }
}

export struct A {}

export struct B<T> {}

//go:linkname test_issue50208 reflect.TestIssue50208
export function test_issue50208(mutable t: &testing::T) {
    let want1 = "B[reflect_test.A]"
    {
        let got = type_of(&B<A> {}).elem().name()
        if got != want1 {
            t.errorf("name of type parameter mismatched, want:%s, got:%s", want1, got)
        }
    }
    let want2 = "B[reflect_test.B[reflect_test.A]]"
    {
        let got = type_of(&B<B<A>> {}).elem().name()
        if got != want2 {
            t.errorf("name of type parameter mismatched, want:%s, got:%s", want2, got)
        }
    }
}

//go:linkname test_negative_kind_string reflect.TestNegativeKindString
export function test_negative_kind_string(mutable t: &testing::T) {
    let x = -1
    let s = (x as Kind).string()
    let want = "kind-1"
    if s != want {
        t.fatalf("Kind(-1).String() = %q, want %q", s, want)
    }
}

type NamedBool = boolean

type NamedBytes = [byte]

//go:linkname test_value_cap reflect.TestValue_Cap
export function test_value_cap(mutable t: &testing::T) {
    let mutable a = &([integer; 3]) { 1, 2, 3 }
    let mutable v = value_of(a)
    if v.cap() != a.capacity() {
        t.errorf("Cap = %d want %d", v.cap(), a.capacity())
    }
    a = nil
    v = value_of(a)
    if v.cap() != a.capacity() {
        t.errorf("Cap = %d want %d", v.cap(), a.capacity())
    }
    let get_error = function(f: () -> unit) -> string {
        let mutable error_str: string = ""
        defer function() {
            let e = recover()
            {
                let (str, ok) = try_as<string>(e)
                if ok {
                    error_str = str
                }
            }
        }()
        f()
        return error_str
    }
    let e = get_error(function() {
        let ptr: &integer = nil
        value_of(ptr).cap()
    })
    let want_str = "reflect: call of reflect.Value.Cap on ptr to non-array Value"
    if e != want_str {
        t.errorf("error is %q, want %q", e, want_str)
    }
}

//go:linkname test_value_len reflect.TestValue_Len
export function test_value_len(mutable t: &testing::T) {
    let mutable a = &([integer; 3]) { 1, 2, 3 }
    let mutable v = value_of(a)
    if v.len() != a.length() {
        t.errorf("Len = %d want %d", v.len(), a.length())
    }
    a = nil
    v = value_of(a)
    if v.len() != a.length() {
        t.errorf("Len = %d want %d", v.len(), a.length())
    }
    let get_error = function(f: () -> unit) -> string {
        let mutable error_str: string = ""
        defer function() {
            let e = recover()
            {
                let (str, ok) = try_as<string>(e)
                if ok {
                    error_str = str
                }
            }
        }()
        f()
        return error_str
    }
    let e = get_error(function() {
        let ptr: &integer = nil
        value_of(ptr).len()
    })
    let want_str = "reflect: call of reflect.Value.Len on ptr to non-array Value"
    if e != want_str {
        t.errorf("error is %q, want %q", e, want_str)
    }
}

//go:linkname test_value_comparable reflect.TestValue_Comparable
export function test_value_comparable(mutable t: &testing::T) {
    let mutable a: integer = 0
    let mutable s: [integer] = nil
    let mutable i: any = a
    let mutable i_nil: any = nil
    let mutable i_slice: any = s
    let mutable i_array_false: any = ([any; 2]) { 1, ({integer: integer})::new() }
    let mutable i_array_true: any = ([any; 2]) { 1, struct { export i: any } { i: 1 } }
    let testcases: [struct { value: Value, comparable: boolean, deref: boolean }] = [
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&i_nil), comparable: true, deref: true },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(32), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as int8), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as int16), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as int32), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as int64), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as uint8), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as uint16), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as uint32), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as uint64), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as float32), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(1 as float), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(complex(1 as float32, 1 as float32)), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(complex(1 as float, 1 as float)), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of("abc"), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(true), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(({integer: integer})::new()), comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(nil as [integer]), comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: Value {}, comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&a), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&s), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&i), comparable: true, deref: true },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&i_slice), comparable: false, deref: true },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([integer; 2])::zero()), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([{integer: integer}; 2])::zero()), comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([() -> unit; 0])::zero()), comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([struct { export i: any }; 2]) { struct { export i: any } { i: 1 }, struct { export i: any } { i: 1 } }), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([struct { export i: any }; 2]) { struct { export i: any } { i: nil as [integer] }, struct { export i: any } { i: 1 } }), comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([any; 2]) { 1, struct { export i: integer } { i: 1 } }), comparable: true, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(([any; 2]) { ([any; 1]) { ({integer: integer})::new() }, struct { export i: integer } { i: 1 } }), comparable: false, deref: false },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&i_array_false), comparable: false, deref: true },
        struct { value: reflect::Value, comparable: boolean, deref: boolean } { value: value_of(&i_array_true), comparable: true, deref: true }
    ]
    for cas in testcases {
        let mutable v = cas.value
        if cas.deref {
            v = v.elem()
        }
        let got = v.comparable()
        if got != cas.comparable {
            t.errorf("%T.Comparable = %t, want %t", v, got, cas.comparable)
        }
    }
}

export struct ValueEqualTest {
    v: any,
    u: any,
    eq: boolean,
    v_deref: boolean,
    u_deref: boolean,
}

//go:linkname equal_i reflect.equalI
let mutable equal_i: any = 1

//go:linkname equal_slice reflect.equalSlice
let equal_slice: any = ([integer]) { 1 }

//go:linkname nil_interface reflect.nilInterface
let mutable nil_interface: any

//go:linkname map_interface reflect.mapInterface
let map_interface: any = ({integer: integer})::new()

//go:linkname value_equal_tests reflect.valueEqualTests
let value_equal_tests: [ValueEqualTest] = [ValueEqualTest { v: Value {}, u: Value {}, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: true, u: true, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1, u: 1, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as int8, u: 1 as int8, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as int16, u: 1 as int16, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as int32, u: 1 as int32, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as int64, u: 1 as int64, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as uint, u: 1 as uint, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as uint8, u: 1 as uint8, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as uint16, u: 1 as uint16, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as uint32, u: 1 as uint32, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as uint64, u: 1 as uint64, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as float32, u: 1 as float32, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: 1 as float, u: 1 as float, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: complex(1, 1), u: complex(1, 1), eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: (1 + 1i) as complex64, u: (1 + 1i) as complex64, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: function() {
}, u: nil, eq: false, v_deref: false, u_deref: false }, ValueEqualTest { v: &equal_i, u: 1, eq: true, v_deref: true, u_deref: false }, ValueEqualTest { v: nil as Channel<integer>, u: nil, eq: false, v_deref: false, u_deref: false }, ValueEqualTest { v: nil as Channel<integer>, u: nil as Channel<integer>, eq: true, v_deref: false, u_deref: false }, ValueEqualTest { v: &equal_i, u: &equal_i, eq: true, v_deref: false, u_deref: false }, ValueEqualTest {
    v: struct { i: integer } { i: 1 },
    u: struct { i: integer } { i: 1 },
    eq: true,
    v_deref: false,
    u_deref: false,
}, ValueEqualTest {
    v: struct { i: integer } { i: 1 },
    u: struct { i: integer } { i: 2 },
    eq: false,
    v_deref: false,
    u_deref: false,
}, ValueEqualTest { v: &nil_interface, u: &nil_interface, eq: true, v_deref: true, u_deref: true }, ValueEqualTest { v: 1, u: value_of(struct { i: integer } { i: 1 }).field(0), eq: true, v_deref: false, u_deref: false }]

//go:linkname test_value_equal reflect.TestValue_Equal
export function test_value_equal(mutable t: &testing::T) {
    for test in value_equal_tests {
        let mutable v: Value = reflect::Value {}
        let mutable u: Value = reflect::Value {}
        {
            let (vv, ok) = try_as<Value>(test.v)
            if ok {
                v = vv
            } else {
                v = value_of(test.v)
            }
        }
        {
            let (uu, ok) = try_as<Value>(test.u)
            if ok {
                u = uu
            } else {
                u = value_of(test.u)
            }
        }
        if test.v_deref {
            v = v.elem()
        }
        if test.u_deref {
            u = u.elem()
        }
        {
            let r = v.equal(u)
            if r != test.eq {
                t.errorf("%s == %s got %t, want %t", v.type(), u.type(), r, test.eq)
            }
        }
    }
}

//go:linkname test_value_equal_non_comparable reflect.TestValue_EqualNonComparable
export function test_value_equal_non_comparable(mutable t: &testing::T) {
    let invalid = Value {}
    let values: [Value] = [value_of(nil as [integer]), value_of(nil as [integer]), value_of(nil as {integer: integer}), value_of(({integer: integer})::new()), value_of(nil as () -> unit), value_of(function() {
    }), value_of(NonComparableStruct {}), value_of(([{integer: integer}; 0])::zero()), value_of(([() -> unit; 0])::zero()), value_of(([struct { export i: any }; 1]) { struct { export i: any } { i: nil as [integer] } }), value_of(([any; 1]) { ([any; 1]) { ({integer: integer})::new() } })]
    for value in values {
        should_panic("are not comparable", function() {
            value.equal(value)
        })
        {
            let r = value.equal(invalid)
            if r != false {
                t.errorf("%s == invalid got %t, want false", value.type(), r)
            }
        }
    }
}

//go:linkname test_init_func_types reflect.TestInitFuncTypes
export function test_init_func_types(t: &testing::T) {
    let n = 100
    let mutable wg = sync::WaitGroup {}
    wg.add(n)
    {
        let mutable i = 0
        while i < n {
            concurrently { function() {
                defer wg.done()
                let ip_t = type_of(nil as net::IP)
                for _ in ip_t.methods() {
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname test_clear reflect.TestClear
export function test_clear(mutable t: &testing::T) {
    let mutable m = ({string: any})::with_capacity(value_tests.length())
    for tt in value_tests {
        m[tt.s] = tt.i
    }
    let map_test_fn = function(v: Value) -> boolean {
        v.clear()
        return v.len() == 0
    }
    let mutable s = ([&Pair])::with_length(value_tests.length())
    for i in 0..<s.length() {
        s[i] = &value_tests[i]
    }
    let slice_test_fn = function(v: Value) -> boolean {
        v.clear()
        {
            let mutable i = 0
            while i < v.len() {
                if not v.index(i).is_zero() {
                    return false
                }
                i += 1
            }
        }
        return true
    }
    let panic_test_fn = function(v: Value) -> boolean {
        should_panic("reflect.Value.Clear", function() {
            v.clear()
        })
        return true
    }
    let tests: [struct { name: string, value: Value, test_func: (Value) -> boolean }] = [struct { name: string, value: reflect::Value, test_func: (reflect::Value) -> boolean } { name: "map", value: value_of(m), test_func: map_test_fn }, struct { name: string, value: reflect::Value, test_func: (reflect::Value) -> boolean } { name: "slice no pointer", value: value_of(([integer]) { 1, 2, 3, 4, 5 }), test_func: slice_test_fn }, struct { name: string, value: reflect::Value, test_func: (reflect::Value) -> boolean } { name: "slice has pointer", value: value_of(s), test_func: slice_test_fn }, struct { name: string, value: reflect::Value, test_func: (reflect::Value) -> boolean } { name: "non-map/slice", value: value_of(1), test_func: panic_test_fn }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            if not tc.test_func(tc.value) {
                t.errorf("unexpected result for value.Clear(): %v", tc.value)
            }
        })
    }
}

//go:linkname test_value_pointer_and_unsafe_pointer reflect.TestValuePointerAndUnsafePointer
export function test_value_pointer_and_unsafe_pointer(mutable t: &testing::T) {
    let ptr = &integer::zero()
    let mutable ch = Channel<integer>::new()
    let mutable m = ({integer: integer})::new()
    let unsafe_ptr = ptr as unsafe::Pointer
    let slice = ([integer])::with_length(1)
    let mutable fn = function() {
    }
    let s = "foo"
    let tests: [struct { name: string, val: Value, want_unsafe_pointer: unsafe::Pointer }] = [
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "pointer", val: value_of(ptr), want_unsafe_pointer: ptr as unsafe::Pointer },
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "channel", val: value_of(ch), want_unsafe_pointer: *((&ch) as unsafe::Pointer as &unsafe::Pointer) },
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "map", val: value_of(m), want_unsafe_pointer: *((&m) as unsafe::Pointer as &unsafe::Pointer) },
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "unsafe.Pointer", val: value_of(unsafe_ptr), want_unsafe_pointer: unsafe_ptr },
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "function", val: value_of(fn), want_unsafe_pointer: **((&fn) as unsafe::Pointer as &&unsafe::Pointer) },
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "slice", val: value_of(slice), want_unsafe_pointer: unsafe::slice_data(slice) as unsafe::Pointer },
        struct { name: string, val: reflect::Value, want_unsafe_pointer: unsafe::Pointer } { name: "string", val: value_of(s), want_unsafe_pointer: unsafe::string_data(s) as unsafe::Pointer }
    ]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            {
                let got = tc.val.pointer()
                if got != tc.want_unsafe_pointer as uintptr {
                    t.errorf("unexpected uintptr result, got %#x, want %#x", got, tc.want_unsafe_pointer as uintptr)
                }
            }
            {
                let got = tc.val.unsafe_pointer()
                if got != tc.want_unsafe_pointer {
                    t.errorf("unexpected unsafe.Pointer result, got %#x, want %#x", got, tc.want_unsafe_pointer)
                }
            }
        })
    }
}

//go:linkname test_slice_at reflect.TestSliceAt
// Test cases copied from ../../test/unsafebuiltins.go
export function test_slice_at(mutable t: &testing::T) {
    const MAX_UINTPTR = 1 << (8 * unsafe::sizeof(0 as uintptr))
    let mutable p: [byte; 10] = ([byte; 10])::zero()
    let mutable typ = type_of(p[0])
    let s = slice_at(typ, (&p[0]) as unsafe::Pointer, p.length())
    if s.pointer() != (&p[0]) as unsafe::Pointer as uintptr {
        t.fatalf("unexpected underlying array: %d, want: %d", s.pointer(), (&p[0]) as unsafe::Pointer as uintptr)
    }
    if s.len() != p.length() or s.cap() != p.length() {
        t.fatalf("unexpected len or cap, len: %d, cap: %d, want: %d", s.len(), s.cap(), p.length())
    }
    typ = type_of(0)
    if not slice_at(typ, nil as &integer as unsafe::Pointer, 0).is_nil() {
        t.fatal("nil pointer with zero length must return nil")
    }
    should_panic("", function() {
        _ = slice_at(typ, nil as &integer as unsafe::Pointer, 1)
    })
    let neg: integer = -1
    should_panic("", function() {
        _ = slice_at(type_of(0 as byte), (&p[0]) as unsafe::Pointer, neg)
    })
    let mutable n = 0 as uint64
    should_panic("", function() {
        _ = slice_at(type_of(n), (&n) as unsafe::Pointer, MAX_UINTPTR / 8)
    })
    should_panic("", function() {
        _ = slice_at(type_of(n), (&n) as unsafe::Pointer, MAX_UINTPTR / 8 + 1)
    })
    let last = (~(0 as uintptr)) as unsafe::Pointer as &byte
    should_panic("", function() {
        _ = slice_at(typ, last as unsafe::Pointer, 2)
    })
}

//go:linkname test_map_of_key_update reflect.TestMapOfKeyUpdate
// Test that maps created with MapOf properly updates keys on overwrite as
// expected (i.e., it sets the key update flag in the map).
// This test is based on runtime.TestNegativeZero.
export function test_map_of_key_update(mutable t: &testing::T) {
    let m = make_map(map_of(type_for<float>(), type_for<boolean>()))
    let zero = 0.0 as float
    let neg_zero = math::copysign(zero, -1.0)
    m.set_map_index(value_of(zero), value_of(true))
    m.set_map_index(value_of(neg_zero), value_of(true))
    if m.len() != 1 {
        t.errorf("map length got %d want 1", m.len())
    }
    let mutable iter = m.map_range()
    while iter.next() {
        let k = iter.key().float()
        if math::copysign(1.0, k) > 0 {
            t.errorf("map key %f has positive sign", k)
        }
    }
}

//go:linkname test_map_of_key_panic reflect.TestMapOfKeyPanic
// Test that maps created with MapOf properly panic on unhashable keys, even if
// the map is empty. (i.e., it sets the hash might panic flag in the map).
// This test is a simplified version of runtime.TestEmptyMapWithInterfaceKey
// for reflect.
export function test_map_of_key_panic(mutable t: &testing::T) {
    defer function() {
        let r = recover()
        if r == nil {
            t.errorf("didn't panic")
        }
    }()
    let m = make_map(map_of(type_for<any>(), type_for<boolean>()))
    let slice: [integer] = nil
    m.map_index(value_of(slice))
}

//go:linkname test_type_assert reflect.TestTypeAssert
export function test_type_assert(t: &testing::T) {
    test_type_assert_inner(t, 123456789 as integer, 123456789 as integer, true)
    test_type_assert_inner(t, (-123456789) as integer, (-123456789) as integer, true)
    test_type_assert_inner(t, 123456789 as int32, 123456789 as int32, true)
    test_type_assert_inner(t, (-123) as int8, (-123) as int8, true)
    test_type_assert_inner(t, ([integer; 2]) { 1234, -5678 }, ([integer; 2]) { 1234, -5678 }, true)
    test_type_assert_inner(t, "test value", "test value", true)
    test_type_assert_inner(t, "test value" as any, "test value" as any, true)
    let mutable v = 123456789
    test_type_assert_inner(t, &v, &v, true)
    test_type_assert_inner(t, 123 as integer, 0 as uint, false)
    test_type_assert_inner<any>(t, 1, 1, true)
    test_type_assert_inner<fmt::Stringer>(t, 1, nil, false)
    let mutable vv = TestTypeWithMethod { val: "test" }
    test_type_assert_inner<any>(t, vv, vv, true)
    test_type_assert_inner<any>(t, &vv, &vv, true)
    test_type_assert_inner<fmt::Stringer>(t, vv, vv, true)
    test_type_assert_inner<fmt::Stringer>(t, &vv, &vv, true)
    test_type_assert_inner<interface { function a() }>(t, vv, nil, false)
    test_type_assert_inner<interface { function a() }>(t, &vv, nil, false)
    test_type_assert_inner(t, vv as any, vv as any, true)
    test_type_assert_inner(t, vv as fmt::Stringer, vv as fmt::Stringer, true)
    test_type_assert_inner(t, vv as fmt::Stringer, vv as any, true)
    test_type_assert_inner(t, vv as any, vv as fmt::Stringer, true)
    test_type_assert_inner(t, vv as fmt::Stringer, vv as interface { function m() }, true)
    test_type_assert_inner(t, vv as interface { function m() }, vv as fmt::Stringer, true)
    test_type_assert_inner(t, 1 as integer as any, 1 as integer, true)
    test_type_assert_inner(t, 1 as integer as any, 0 as byte, false)
    test_type_assert_inner(t, vv as fmt::Stringer, vv, true)
    test_type_assert_inner(t, nil as any, nil as any, false)
    test_type_assert_inner(t, nil as any, nil as Error, false)
    test_type_assert_inner(t, nil as Error, nil as any, false)
    test_type_assert_inner(t, nil as Error, nil as Error, false)
}

function test_type_assert_inner<T: Comparable, V>(mutable t: &testing::T, mutable val: V, want_val: T, want_ok: boolean) {
    t.helper()
    let (v, ok) = type_assert<T>(value_of(&val).elem())
    if v != want_val or ok != want_ok {
        t.errorf("TypeAssert[%v](%#v) = (%#v, %v); want = (%#v, %v)", type_for<T>(), val, v, ok, want_val, want_ok)
    }
    let (v2, ok2) = try_as<T>(value_of(&val).elem().interface())
    if v != v2 or ok != ok2 {
        t.errorf("reflect.ValueOf(%#v).Interface().(%v) = (%#v, %v); want = (%#v, %v)", val, type_for<T>(), v2, ok2, v, ok)
    }
}

struct TestTypeWithMethod {
    val: string,
}

export function (v: TestTypeWithMethod).string() -> string {
    return v.val
}

export function (v: TestTypeWithMethod).m() {
}

//go:linkname test_type_assert_method reflect.TestTypeAssertMethod
export function test_type_assert_method(mutable t: &testing::T) {
    let method = value_of(&TestTypeWithMethod { val: "test value" }).method_by_name("String")
    let (f, ok) = type_assert<() -> string>(method)
    if not ok {
        t.fatalf("TypeAssert[func() string](method) = (,false); want = (,true)")
    }
    let out = f()
    if out != "test value" {
        t.fatalf("TypeAssert[func() string](method)() = %q; want \"test value\"", out)
    }
}

//go:linkname test_type_assert_panic reflect.TestTypeAssertPanic
export function test_type_assert_panic(mutable t: &testing::T) {
    t.run("zero val", function(mutable t: &testing::T) {
        defer function() {
            recover()
        }()
        type_assert<integer>(Value {})
        t.fatalf("TypeAssert did not panic")
    })
    t.run("read only", function(mutable t: &testing::T) {
        defer function() {
            recover()
        }()
        type_assert<integer>(value_of(&TestTypeWithMethod {}).field_by_name("val"))
        t.fatalf("TypeAssert did not panic")
    })
}

//go:linkname test_type_assert_allocs reflect.TestTypeAssertAllocs
export function test_type_assert_allocs(mutable t: &testing::T) {
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("instrumentation breaks this optimization")
    }
    type_assert_allocs<[integer; 128]>(t, value_of(([integer; 128])::zero()), 0)
    type_assert_allocs<any>(t, value_of(([integer; 128])::zero()), 0)
    let mutable val = 123
    type_assert_allocs<any>(t, value_of(val), 0)
    type_assert_allocs<any>(t, value_of(&val).elem(), 1)
    type_assert_allocs<integer>(t, value_of(val), 0)
    type_assert_allocs<integer>(t, value_of(&val).elem(), 0)
    type_assert_allocs<time::Time>(t, value_of(&time::Time {}).elem(), 0)
    type_assert_allocs<time::Time>(t, value_of(*(&time::Time {})), 0)
    interface I {
        private function foo()
    }
    type_assert_allocs<I>(t, value_of(&string::zero()).elem(), 0)
}

function type_assert_allocs<T>(mutable t: &testing::T, val: Value, want_allocs: integer) {
    t.helper()
    let allocs = testing::allocs_per_run(10, function() {
        type_assert<T>(val)
    })
    if allocs != want_allocs as float {
        t.errorf("TypeAssert[%v](%v) unexpected amount of allocations = %v; want = %v", type_for<T>(), val.type(), allocs, want_allocs)
    }
}

//go:linkname benchmark_type_assert reflect.BenchmarkTypeAssert
export function benchmark_type_assert(b: &testing::B) {
    benchmark_type_assert_inner<integer>(b, value_of(1 as integer))
    benchmark_type_assert_inner<byte>(b, value_of(1 as integer))
    benchmark_type_assert_inner<fmt::Stringer>(b, value_of(TestTypeWithMethod {}))
    benchmark_type_assert_inner<fmt::Stringer>(b, value_of(&TestTypeWithMethod {}))
    benchmark_type_assert_inner<any>(b, value_of(1 as integer))
    benchmark_type_assert_inner<any>(b, value_of(TestTypeWithMethod {}))
    benchmark_type_assert_inner<time::Time>(b, value_of(*(&time::Time {})))
    benchmark_type_assert_inner<() -> string>(b, value_of(time::now()).method_by_name("String"))
}

function benchmark_type_assert_inner<T>(mutable b: &testing::B, val: Value) {
    b.run(fmt::sprintf("TypeAssert[%v](%v)", type_for<T>(), val.type()), function(mutable b: &testing::B) {
        while b.loop() {
            type_assert<T>(val)
        }
    })
}

struct Anon_all_test_0 {
    export value: Value,
}

export function (self_recv: Anon_all_test_0).addr() -> reflect::Value {
    return self_recv.value.addr()
}

export function (self_recv: Anon_all_test_0).bool() -> boolean {
    return self_recv.value.bool()
}

export function (self_recv: Anon_all_test_0).bytes() -> [byte] {
    return self_recv.value.bytes()
}

export function (self_recv: Anon_all_test_0).call(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call(in)
}

export function (self_recv: Anon_all_test_0).call_slice(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call_slice(in)
}

export function (self_recv: Anon_all_test_0).can_addr() -> boolean {
    return self_recv.value.can_addr()
}

export function (self_recv: Anon_all_test_0).can_complex() -> boolean {
    return self_recv.value.can_complex()
}

export function (self_recv: Anon_all_test_0).can_convert(t: reflect::Type) -> boolean {
    return self_recv.value.can_convert(t)
}

export function (self_recv: Anon_all_test_0).can_float() -> boolean {
    return self_recv.value.can_float()
}

export function (self_recv: Anon_all_test_0).can_int() -> boolean {
    return self_recv.value.can_int()
}

export function (self_recv: Anon_all_test_0).can_interface() -> boolean {
    return self_recv.value.can_interface()
}

export function (self_recv: Anon_all_test_0).can_set() -> boolean {
    return self_recv.value.can_set()
}

export function (self_recv: Anon_all_test_0).can_uint() -> boolean {
    return self_recv.value.can_uint()
}

export function (self_recv: Anon_all_test_0).cap() -> integer {
    return self_recv.value.cap()
}

export function (self_recv: Anon_all_test_0).clear() {
    self_recv.value.clear()
}

export function (self_recv: Anon_all_test_0).close() {
    self_recv.value.close()
}

export function (self_recv: Anon_all_test_0).comparable() -> boolean {
    return self_recv.value.comparable()
}

export function (self_recv: Anon_all_test_0).complex() -> complex64 {
    return self_recv.value.complex()
}

export function (self_recv: Anon_all_test_0).convert(t: reflect::Type) -> reflect::Value {
    return self_recv.value.convert(t)
}

export function (self_recv: Anon_all_test_0).elem() -> reflect::Value {
    return self_recv.value.elem()
}

export function (self_recv: Anon_all_test_0).equal(u: reflect::Value) -> boolean {
    return self_recv.value.equal(u)
}

export function (self_recv: Anon_all_test_0).field(i: integer) -> reflect::Value {
    return self_recv.value.field(i)
}

export function (self_recv: Anon_all_test_0).field_by_index(index: [integer]) -> reflect::Value {
    return self_recv.value.field_by_index(index)
}

export function (self_recv: Anon_all_test_0).field_by_index_err(index: [integer]) -> (reflect::Value, Error) {
    return self_recv.value.field_by_index_err(index)
}

export function (self_recv: Anon_all_test_0).field_by_name(name: string) -> reflect::Value {
    return self_recv.value.field_by_name(name)
}

export function (self_recv: Anon_all_test_0).field_by_name_func(match: (string) -> boolean) -> reflect::Value {
    return self_recv.value.field_by_name_func(match)
}

export function (self_recv: Anon_all_test_0).fields() -> iter::Seq2<reflect::StructField, reflect::Value> {
    return self_recv.value.fields()
}

export function (self_recv: Anon_all_test_0).float() -> float {
    return self_recv.value.float()
}

export function (self_recv: Anon_all_test_0).grow(n: integer) {
    self_recv.value.grow(n)
}

export function (self_recv: Anon_all_test_0).index(i: integer) -> reflect::Value {
    return self_recv.value.index(i)
}

export function (self_recv: Anon_all_test_0).int() -> int64 {
    return self_recv.value.int()
}

export function (self_recv: Anon_all_test_0).interface() -> any {
    return self_recv.value.interface()
}

export function (self_recv: Anon_all_test_0).interface_data() -> [uintptr; 2] {
    return self_recv.value.interface_data()
}

export function (self_recv: Anon_all_test_0).is_nil() -> boolean {
    return self_recv.value.is_nil()
}

export function (self_recv: Anon_all_test_0).is_valid() -> boolean {
    return self_recv.value.is_valid()
}

export function (self_recv: Anon_all_test_0).is_zero() -> boolean {
    return self_recv.value.is_zero()
}

export function (self_recv: Anon_all_test_0).kind() -> reflect::Kind {
    return self_recv.value.kind()
}

export function (self_recv: Anon_all_test_0).len() -> integer {
    return self_recv.value.len()
}

export function (self_recv: Anon_all_test_0).map_index(key: reflect::Value) -> reflect::Value {
    return self_recv.value.map_index(key)
}

export function (self_recv: Anon_all_test_0).map_keys() -> [reflect::Value] {
    return self_recv.value.map_keys()
}

export function (self_recv: Anon_all_test_0).map_range() -> &reflect::MapIter {
    return self_recv.value.map_range()
}

export function (self_recv: Anon_all_test_0).method(i: integer) -> reflect::Value {
    return self_recv.value.method(i)
}

export function (self_recv: Anon_all_test_0).method_by_name(name: string) -> reflect::Value {
    return self_recv.value.method_by_name(name)
}

export function (self_recv: Anon_all_test_0).methods() -> iter::Seq2<reflect::Method, reflect::Value> {
    return self_recv.value.methods()
}

export function (self_recv: Anon_all_test_0).num_field() -> integer {
    return self_recv.value.num_field()
}

export function (self_recv: Anon_all_test_0).num_method() -> integer {
    return self_recv.value.num_method()
}

export function (self_recv: Anon_all_test_0).overflow_complex(x: complex64) -> boolean {
    return self_recv.value.overflow_complex(x)
}

export function (self_recv: Anon_all_test_0).overflow_float(x: float) -> boolean {
    return self_recv.value.overflow_float(x)
}

export function (self_recv: Anon_all_test_0).overflow_int(x: int64) -> boolean {
    return self_recv.value.overflow_int(x)
}

export function (self_recv: Anon_all_test_0).overflow_uint(x: uint64) -> boolean {
    return self_recv.value.overflow_uint(x)
}

export function (self_recv: Anon_all_test_0).pointer() -> uintptr {
    return self_recv.value.pointer()
}

export function (self_recv: Anon_all_test_0).recv() -> (reflect::Value, boolean) {
    return self_recv.value.recv()
}

export function (self_recv: Anon_all_test_0).send(x: reflect::Value) {
    self_recv.value.send(x)
}

export function (self_recv: Anon_all_test_0).seq() -> iter::Seq<reflect::Value> {
    return self_recv.value.seq()
}

export function (self_recv: Anon_all_test_0).seq2() -> iter::Seq2<reflect::Value, reflect::Value> {
    return self_recv.value.seq2()
}

export function (self_recv: Anon_all_test_0).set(x: reflect::Value) {
    self_recv.value.set(x)
}

export function (self_recv: Anon_all_test_0).set_bool(x: boolean) {
    self_recv.value.set_bool(x)
}

export function (self_recv: Anon_all_test_0).set_bytes(x: [byte]) {
    self_recv.value.set_bytes(x)
}

export function (self_recv: Anon_all_test_0).set_cap(n: integer) {
    self_recv.value.set_cap(n)
}

export function (self_recv: Anon_all_test_0).set_complex(x: complex64) {
    self_recv.value.set_complex(x)
}

export function (self_recv: Anon_all_test_0).set_float(x: float) {
    self_recv.value.set_float(x)
}

export function (self_recv: Anon_all_test_0).set_int(x: int64) {
    self_recv.value.set_int(x)
}

export function (self_recv: Anon_all_test_0).set_iter_key(iter: &reflect::MapIter) {
    self_recv.value.set_iter_key(iter)
}

export function (self_recv: Anon_all_test_0).set_iter_value(iter: &reflect::MapIter) {
    self_recv.value.set_iter_value(iter)
}

export function (self_recv: Anon_all_test_0).set_len(n: integer) {
    self_recv.value.set_len(n)
}

export function (self_recv: Anon_all_test_0).set_map_index(key: reflect::Value, elem: reflect::Value) {
    self_recv.value.set_map_index(key, elem)
}

export function (self_recv: Anon_all_test_0).set_pointer(x: unsafe::Pointer) {
    self_recv.value.set_pointer(x)
}

export function (self_recv: Anon_all_test_0).set_string(x: string) {
    self_recv.value.set_string(x)
}

export function (self_recv: Anon_all_test_0).set_uint(x: uint64) {
    self_recv.value.set_uint(x)
}

export function (self_recv: Anon_all_test_0).set_zero() {
    self_recv.value.set_zero()
}

export function (self_recv: Anon_all_test_0).slice(i: integer, j: integer) -> reflect::Value {
    return self_recv.value.slice(i, j)
}

export function (self_recv: Anon_all_test_0).slice3(i: integer, j: integer, k: integer) -> reflect::Value {
    return self_recv.value.slice3(i, j, k)
}

export function (self_recv: Anon_all_test_0).string() -> string {
    return self_recv.value.string()
}

export function (self_recv: Anon_all_test_0).try_recv() -> (reflect::Value, boolean) {
    return self_recv.value.try_recv()
}

export function (self_recv: Anon_all_test_0).try_send(x: reflect::Value) -> boolean {
    return self_recv.value.try_send(x)
}

export function (self_recv: Anon_all_test_0).type() -> reflect::Type {
    return self_recv.value.type()
}

export function (self_recv: Anon_all_test_0).uint() -> uint64 {
    return self_recv.value.uint()
}

export function (self_recv: Anon_all_test_0).unsafe_addr() -> uintptr {
    return self_recv.value.unsafe_addr()
}

export function (self_recv: Anon_all_test_0).unsafe_pointer() -> unsafe::Pointer {
    return self_recv.value.unsafe_pointer()
}

struct Anon_all_test_1 {
    export value: Value,
}

export function (self_recv: Anon_all_test_1).addr() -> reflect::Value {
    return self_recv.value.addr()
}

export function (self_recv: Anon_all_test_1).bool() -> boolean {
    return self_recv.value.bool()
}

export function (self_recv: Anon_all_test_1).bytes() -> [byte] {
    return self_recv.value.bytes()
}

export function (self_recv: Anon_all_test_1).call(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call(in)
}

export function (self_recv: Anon_all_test_1).call_slice(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call_slice(in)
}

export function (self_recv: Anon_all_test_1).can_addr() -> boolean {
    return self_recv.value.can_addr()
}

export function (self_recv: Anon_all_test_1).can_complex() -> boolean {
    return self_recv.value.can_complex()
}

export function (self_recv: Anon_all_test_1).can_convert(t: reflect::Type) -> boolean {
    return self_recv.value.can_convert(t)
}

export function (self_recv: Anon_all_test_1).can_float() -> boolean {
    return self_recv.value.can_float()
}

export function (self_recv: Anon_all_test_1).can_int() -> boolean {
    return self_recv.value.can_int()
}

export function (self_recv: Anon_all_test_1).can_interface() -> boolean {
    return self_recv.value.can_interface()
}

export function (self_recv: Anon_all_test_1).can_set() -> boolean {
    return self_recv.value.can_set()
}

export function (self_recv: Anon_all_test_1).can_uint() -> boolean {
    return self_recv.value.can_uint()
}

export function (self_recv: Anon_all_test_1).cap() -> integer {
    return self_recv.value.cap()
}

export function (self_recv: Anon_all_test_1).clear() {
    self_recv.value.clear()
}

export function (self_recv: Anon_all_test_1).close() {
    self_recv.value.close()
}

export function (self_recv: Anon_all_test_1).comparable() -> boolean {
    return self_recv.value.comparable()
}

export function (self_recv: Anon_all_test_1).complex() -> complex64 {
    return self_recv.value.complex()
}

export function (self_recv: Anon_all_test_1).convert(t: reflect::Type) -> reflect::Value {
    return self_recv.value.convert(t)
}

export function (self_recv: Anon_all_test_1).elem() -> reflect::Value {
    return self_recv.value.elem()
}

export function (self_recv: Anon_all_test_1).equal(u: reflect::Value) -> boolean {
    return self_recv.value.equal(u)
}

export function (self_recv: Anon_all_test_1).field(i: integer) -> reflect::Value {
    return self_recv.value.field(i)
}

export function (self_recv: Anon_all_test_1).field_by_index(index: [integer]) -> reflect::Value {
    return self_recv.value.field_by_index(index)
}

export function (self_recv: Anon_all_test_1).field_by_index_err(index: [integer]) -> (reflect::Value, Error) {
    return self_recv.value.field_by_index_err(index)
}

export function (self_recv: Anon_all_test_1).field_by_name(name: string) -> reflect::Value {
    return self_recv.value.field_by_name(name)
}

export function (self_recv: Anon_all_test_1).field_by_name_func(match: (string) -> boolean) -> reflect::Value {
    return self_recv.value.field_by_name_func(match)
}

export function (self_recv: Anon_all_test_1).fields() -> iter::Seq2<reflect::StructField, reflect::Value> {
    return self_recv.value.fields()
}

export function (self_recv: Anon_all_test_1).float() -> float {
    return self_recv.value.float()
}

export function (self_recv: Anon_all_test_1).grow(n: integer) {
    self_recv.value.grow(n)
}

export function (self_recv: Anon_all_test_1).index(i: integer) -> reflect::Value {
    return self_recv.value.index(i)
}

export function (self_recv: Anon_all_test_1).int() -> int64 {
    return self_recv.value.int()
}

export function (self_recv: Anon_all_test_1).interface() -> any {
    return self_recv.value.interface()
}

export function (self_recv: Anon_all_test_1).interface_data() -> [uintptr; 2] {
    return self_recv.value.interface_data()
}

export function (self_recv: Anon_all_test_1).is_nil() -> boolean {
    return self_recv.value.is_nil()
}

export function (self_recv: Anon_all_test_1).is_valid() -> boolean {
    return self_recv.value.is_valid()
}

export function (self_recv: Anon_all_test_1).is_zero() -> boolean {
    return self_recv.value.is_zero()
}

export function (self_recv: Anon_all_test_1).kind() -> reflect::Kind {
    return self_recv.value.kind()
}

export function (self_recv: Anon_all_test_1).len() -> integer {
    return self_recv.value.len()
}

export function (self_recv: Anon_all_test_1).map_index(key: reflect::Value) -> reflect::Value {
    return self_recv.value.map_index(key)
}

export function (self_recv: Anon_all_test_1).map_keys() -> [reflect::Value] {
    return self_recv.value.map_keys()
}

export function (self_recv: Anon_all_test_1).map_range() -> &reflect::MapIter {
    return self_recv.value.map_range()
}

export function (self_recv: Anon_all_test_1).method(i: integer) -> reflect::Value {
    return self_recv.value.method(i)
}

export function (self_recv: Anon_all_test_1).method_by_name(name: string) -> reflect::Value {
    return self_recv.value.method_by_name(name)
}

export function (self_recv: Anon_all_test_1).methods() -> iter::Seq2<reflect::Method, reflect::Value> {
    return self_recv.value.methods()
}

export function (self_recv: Anon_all_test_1).num_field() -> integer {
    return self_recv.value.num_field()
}

export function (self_recv: Anon_all_test_1).num_method() -> integer {
    return self_recv.value.num_method()
}

export function (self_recv: Anon_all_test_1).overflow_complex(x: complex64) -> boolean {
    return self_recv.value.overflow_complex(x)
}

export function (self_recv: Anon_all_test_1).overflow_float(x: float) -> boolean {
    return self_recv.value.overflow_float(x)
}

export function (self_recv: Anon_all_test_1).overflow_int(x: int64) -> boolean {
    return self_recv.value.overflow_int(x)
}

export function (self_recv: Anon_all_test_1).overflow_uint(x: uint64) -> boolean {
    return self_recv.value.overflow_uint(x)
}

export function (self_recv: Anon_all_test_1).pointer() -> uintptr {
    return self_recv.value.pointer()
}

export function (self_recv: Anon_all_test_1).recv() -> (reflect::Value, boolean) {
    return self_recv.value.recv()
}

export function (self_recv: Anon_all_test_1).send(x: reflect::Value) {
    self_recv.value.send(x)
}

export function (self_recv: Anon_all_test_1).seq() -> iter::Seq<reflect::Value> {
    return self_recv.value.seq()
}

export function (self_recv: Anon_all_test_1).seq2() -> iter::Seq2<reflect::Value, reflect::Value> {
    return self_recv.value.seq2()
}

export function (self_recv: Anon_all_test_1).set(x: reflect::Value) {
    self_recv.value.set(x)
}

export function (self_recv: Anon_all_test_1).set_bool(x: boolean) {
    self_recv.value.set_bool(x)
}

export function (self_recv: Anon_all_test_1).set_bytes(x: [byte]) {
    self_recv.value.set_bytes(x)
}

export function (self_recv: Anon_all_test_1).set_cap(n: integer) {
    self_recv.value.set_cap(n)
}

export function (self_recv: Anon_all_test_1).set_complex(x: complex64) {
    self_recv.value.set_complex(x)
}

export function (self_recv: Anon_all_test_1).set_float(x: float) {
    self_recv.value.set_float(x)
}

export function (self_recv: Anon_all_test_1).set_int(x: int64) {
    self_recv.value.set_int(x)
}

export function (self_recv: Anon_all_test_1).set_iter_key(iter: &reflect::MapIter) {
    self_recv.value.set_iter_key(iter)
}

export function (self_recv: Anon_all_test_1).set_iter_value(iter: &reflect::MapIter) {
    self_recv.value.set_iter_value(iter)
}

export function (self_recv: Anon_all_test_1).set_len(n: integer) {
    self_recv.value.set_len(n)
}

export function (self_recv: Anon_all_test_1).set_map_index(key: reflect::Value, elem: reflect::Value) {
    self_recv.value.set_map_index(key, elem)
}

export function (self_recv: Anon_all_test_1).set_pointer(x: unsafe::Pointer) {
    self_recv.value.set_pointer(x)
}

export function (self_recv: Anon_all_test_1).set_string(x: string) {
    self_recv.value.set_string(x)
}

export function (self_recv: Anon_all_test_1).set_uint(x: uint64) {
    self_recv.value.set_uint(x)
}

export function (self_recv: Anon_all_test_1).set_zero() {
    self_recv.value.set_zero()
}

export function (self_recv: Anon_all_test_1).slice(i: integer, j: integer) -> reflect::Value {
    return self_recv.value.slice(i, j)
}

export function (self_recv: Anon_all_test_1).slice3(i: integer, j: integer, k: integer) -> reflect::Value {
    return self_recv.value.slice3(i, j, k)
}

export function (self_recv: Anon_all_test_1).string() -> string {
    return self_recv.value.string()
}

export function (self_recv: Anon_all_test_1).try_recv() -> (reflect::Value, boolean) {
    return self_recv.value.try_recv()
}

export function (self_recv: Anon_all_test_1).try_send(x: reflect::Value) -> boolean {
    return self_recv.value.try_send(x)
}

export function (self_recv: Anon_all_test_1).type() -> reflect::Type {
    return self_recv.value.type()
}

export function (self_recv: Anon_all_test_1).uint() -> uint64 {
    return self_recv.value.uint()
}

export function (self_recv: Anon_all_test_1).unsafe_addr() -> uintptr {
    return self_recv.value.unsafe_addr()
}

export function (self_recv: Anon_all_test_1).unsafe_pointer() -> unsafe::Pointer {
    return self_recv.value.unsafe_pointer()
}

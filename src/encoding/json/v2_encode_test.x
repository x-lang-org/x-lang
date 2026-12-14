// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_encode_test.go
module json

import bytes
import encoding
import fmt
import log
import math
import reflect
import regexp
import runtime.debug
import strconv
import sync
import testing
import testing.synctest
import time

export struct OptionalsEmpty {
    export sr: string,
    export so: string,
    export sw: string,
    export ir: integer,
    export io: integer,
    export slr: [string],
    export slo: [string],
    export mr: {string: any},
    export mo: {string: any},
    export fr: float,
    export fo: float,
    export br: boolean,
    export bo: boolean,
    export ur: uint,
    export uo: uint,
    export str: struct {},
    export sto: struct {},
}

export function test_omit_empty(mutable t: &testing::T) {
    const WANT = "{\n \"sr\": \"\",\n \"omitempty\": 0,\n \"slr\": null,\n \"mr\": {},\n \"fr\": 0,\n \"br\": false,\n \"ur\": 0,\n \"str\": {},\n \"sto\": {}\n}"
    let mutable o = OptionalsEmpty {}
    o.sw = "something"
    o.mr = ({string: any})::new()
    o.mo = ({string: any})::new()
    let (got, err) = marshal_indent(&o, "", " ")
    if err != nil {
        t.common.fatalf("MarshalIndent error: %v", err)
    }
    {
        let got = got as string
        if got != WANT {
            t.common.errorf("MarshalIndent:\n\tgot:  %s\n\twant: %s\n", indent_newlines(got), indent_newlines(WANT))
        }
    }
}

export struct NonZeroStruct {}

export function (nzs: NonZeroStruct).is_zero() -> boolean {
    return false
}

export struct NoPanicStruct {
    export int: integer,
}

export function (nps: &NoPanicStruct).is_zero() -> boolean {
    return nps.int != 0
}

interface IsZeroer {
    function is_zero() -> boolean
}

export struct OptionalsZero {
    export sr: string,
    export so: string,
    export sw: string,
    export ir: integer,
    export io: integer,
    export slr: [string],
    export slo: [string],
    export slo_non_nil: [string],
    export mr: {string: any},
    export mo: {string: any},
    export moo: {string: any},
    export fr: float,
    export fo: float,
    export foo: float,
    export foo2: [float; 2],
    export br: boolean,
    export bo: boolean,
    export ur: uint,
    export uo: uint,
    export str: struct {},
    export sto: struct {},
    export time: time::Time,
    export time_local: time::Time,
    export nzs: NonZeroStruct,
    export nil_is_zeroer: IsZeroer,
    export non_nil_is_zeroer: IsZeroer,
    export no_panic_struct0: IsZeroer,
    export no_panic_struct1: IsZeroer,
    export no_panic_struct2: &NoPanicStruct,
    export no_panic_struct3: &NoPanicStruct,
    export no_panic_struct4: NoPanicStruct,
}

export function test_omit_zero(mutable t: &testing::T) {
    const WANT = "{\n \"sr\": \"\",\n \"omitzero\": 0,\n \"slr\": null,\n \"slononnil\": [],\n \"mr\": {},\n \"Mo\": {},\n \"fr\": 0,\n \"br\": false,\n \"ur\": 0,\n \"str\": {},\n \"nzs\": {},\n \"nps1\": {},\n \"nps3\": {},\n \"nps4\": {}\n}"
    let mutable o = OptionalsZero {}
    o.sw = "something"
    o.slo_non_nil = ([string])::with_length(0)
    o.mr = ({string: any})::new()
    o.mo = ({string: any})::new()
    o.foo = -0
    o.foo2 = [+0, -0]
    o.time_local = time::Time {}.local()
    o.non_nil_is_zeroer = time::Time {}
    o.no_panic_struct0 = nil as &NoPanicStruct
    o.no_panic_struct1 = &NoPanicStruct {}
    o.no_panic_struct3 = &NoPanicStruct {}
    let (got, err) = marshal_indent(&o, "", " ")
    if err != nil {
        t.common.fatalf("MarshalIndent error: %v", err)
    }
    {
        let got = got as string
        if got != WANT {
            t.common.errorf("MarshalIndent:\n\tgot:  %s\n\twant: %s\n", indent_newlines(got), indent_newlines(WANT))
        }
    }
}

export function test_omit_zero_map(mutable t: &testing::T) {
    const WANT = "{\n \"foo\": {\n  \"sr\": \"\",\n  \"omitzero\": 0,\n  \"slr\": null,\n  \"mr\": null,\n  \"fr\": 0,\n  \"br\": false,\n  \"ur\": 0,\n  \"str\": {},\n  \"nzs\": {},\n  \"nps4\": {}\n }\n}"
    let m = { "foo": OptionalsZero {} }
    let (got, err) = marshal_indent(m, "", " ")
    if err != nil {
        t.common.fatalf("MarshalIndent error: %v", err)
    }
    {
        let got = got as string
        if got != WANT {
            fmt::println(got)
            t.common.errorf("MarshalIndent:\n\tgot:  %s\n\twant: %s\n", indent_newlines(got), indent_newlines(WANT))
        }
    }
}

export struct OptionalsEmptyZero {
    export sr: string,
    export so: string,
    export sw: string,
    export io: integer,
    export slr: [string],
    export slo: [string],
    export slo_non_nil: [string],
    export mr: {string: any},
    export mo: {string: any},
    export fr: float,
    export fo: float,
    export br: boolean,
    export bo: boolean,
    export ur: uint,
    export uo: uint,
    export str: struct {},
    export sto: struct {},
    export time: time::Time,
    export nzs: NonZeroStruct,
}

export function test_omit_empty_zero(mutable t: &testing::T) {
    const WANT = "{\n \"sr\": \"\",\n \"slr\": null,\n \"mr\": {},\n \"fr\": 0,\n \"br\": false,\n \"ur\": 0,\n \"str\": {},\n \"nzs\": {}\n}"
    let mutable o = OptionalsEmptyZero {}
    o.sw = "something"
    o.slo_non_nil = ([string])::with_length(0)
    o.mr = ({string: any})::new()
    o.mo = ({string: any})::new()
    let (got, err) = marshal_indent(&o, "", " ")
    if err != nil {
        t.common.fatalf("MarshalIndent error: %v", err)
    }
    {
        let got = got as string
        if got != WANT {
            t.common.errorf("MarshalIndent:\n\tgot:  %s\n\twant: %s\n", indent_newlines(got), indent_newlines(WANT))
        }
    }
}

export struct StringTag {
    export bool_str: boolean,
    export int_str: int64,
    export uintptr_str: uintptr,
    export str_str: string,
    export number_str: Number,
}

export function test_roundtrip_string_tag(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: StringTag, want: string }] = [struct { export case_name: CaseName, in: StringTag, want: string } { case_name: name("AllTypes"), in: StringTag { bool_str: true, int_str: 42, uintptr_str: 44, str_str: "xzbit", number_str: "46" }, want: "{\n\t\"BoolStr\": \"true\",\n\t\"IntStr\": \"42\",\n\t\"UintptrStr\": \"44\",\n\t\"StrStr\": \"\\\"xzbit\\\"\",\n\t\"NumberStr\": \"46\"\n}" }, struct { export case_name: CaseName, in: StringTag, want: string } { case_name: name("StringDoubleEscapes"), in: StringTag { str_str: "\b\f\n\r\t\"\\", number_str: "0" }, want: "{\n\t\"BoolStr\": \"false\",\n\t\"IntStr\": \"0\",\n\t\"UintptrStr\": \"0\",\n\t\"StrStr\": \"\\\"\\\\b\\\\f\\\\n\\\\r\\\\t\\\\\\\"\\\\\\\\\\\"\",\n\t\"NumberStr\": \"0\"\n}" }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (got, err) = marshal_indent(&tt.in, "", "\t")
            if err != nil {
                t.common.fatalf("%s: MarshalIndent error: %v", tt.case_name.where, err)
            }
            {
                let got = got as string
                if got != tt.want {
                    t.common.fatalf("%s: MarshalIndent:\n\tgot:  %s\n\twant: %s", tt.case_name.where, strip_whitespace(got), strip_whitespace(tt.want))
                }
            }
            let mutable s2 = StringTag {}
            {
                let err = unmarshal(got, &s2)
                if err != nil {
                    t.common.fatalf("%s: Decode error: %v", tt.case_name.where, err)
                }
            }
            if not reflect::deep_equal(s2, tt.in) {
                t.common.fatalf("%s: Decode:\n\tinput: %s\n\tgot:  %#v\n\twant: %#v", tt.case_name.where, indent_newlines(got as string), s2, tt.in)
            }
        })
    }
}

// byte slices are special even if they're renamed types.
type RenamedByte = byte

type RenamedByteSlice = [byte]

type RenamedRenamedByteSlice = [RenamedByte]

export function test_encode_renamed_byte_slice(mutable t: &testing::T) {
    let s = "abc" as RenamedByteSlice
    let (mutable got, mutable err) = marshal(s)
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    let want = "\"YWJj\""
    if got as string != want {
        t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
    let r = "abc" as RenamedRenamedByteSlice
    (got, err) = marshal(r)
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    if got as string != want {
        t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

export struct SamePointerNoCycle {
    export ptr1: &SamePointerNoCycle,
    export ptr2: &SamePointerNoCycle,
}

let mutable same_pointer_no_cycle = &SamePointerNoCycle {}

export struct PointerCycle {
    export ptr: &PointerCycle,
}

let mutable pointer_cycle = &PointerCycle {}

export struct PointerCycleIndirect {
    export ptrs: [any],
}

export type RecursiveSlice = [RecursiveSlice]

let mutable pointer_cycle_indirect = &PointerCycleIndirect {}

let mutable map_cycle = ({string: any})::new()

let mutable slice_cycle: [any] = [nil]

let mutable slice_no_cycle: [any] = [nil, nil]

let mutable recursive_slice_cycle: [RecursiveSlice] = [nil]

function init() {
    let ptr = &SamePointerNoCycle {}
    same_pointer_no_cycle.ptr1 = ptr
    same_pointer_no_cycle.ptr2 = ptr
    pointer_cycle.ptr = pointer_cycle
    pointer_cycle_indirect.ptrs = [pointer_cycle_indirect]
    map_cycle["x"] = map_cycle
    slice_cycle[0] = slice_cycle
    slice_no_cycle[1] = slice_no_cycle[..<1]
    const START_DETECTING_CYCLES_AFTER = 1e3
    {
        let mutable i = START_DETECTING_CYCLES_AFTER
        while i > 0 {
            slice_no_cycle = [slice_no_cycle]
            i -= 1
        }
    }
    recursive_slice_cycle[0] = recursive_slice_cycle
}

export function test_same_pointer_no_cycle(mutable t: &testing::T) {
    {
        let (_, err) = marshal(same_pointer_no_cycle)
        if err != nil {
            t.common.fatalf("Marshal error: %v", err)
        }
    }
}

export function test_slice_no_cycle(mutable t: &testing::T) {
    {
        let (_, err) = marshal(slice_no_cycle)
        if err != nil {
            t.common.fatalf("Marshal error: %v", err)
        }
    }
}

export function test_unsupported_values(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: any }] = [
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: math::nan() },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: math::inf(-1) },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: math::inf(1) },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: pointer_cycle },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: pointer_cycle_indirect },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: map_cycle },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: slice_cycle },
        struct { export case_name: CaseName, in: any } { case_name: name(""), in: recursive_slice_cycle }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            {
                let (_, err) = marshal(tt.in)
                if err != nil {
                    {
                        let (_, ok) = try_as<&UnsupportedValueError>(err)
                        if not ok {
                            t.common.errorf("%s: Marshal error:\n\tgot:  %T\n\twant: %T", tt.case_name.where, err, &UnsupportedValueError {})
                        }
                    }
                } else {
                    t.common.errorf("%s: Marshal error: got nil, want non-nil", tt.case_name.where)
                }
            }
        })
    }
}

// Issue 81176: UnsupportedValueError.Value should hold the NaN or ±Inf value.
export function test_unsupported_value_error_value(mutable t: &testing::T) {
    type NamedFloat = float
    let tests: [struct { export case_name: CaseName, in: any, want: any }] = [
        struct { export case_name: CaseName, in: any, want: any } { case_name: name(""), in: math::nan() as NamedFloat, want: math::nan() as NamedFloat },
        struct { export case_name: CaseName, in: any, want: any } { case_name: name(""), in: math::inf(-1), want: math::inf(-1) },
        struct { export case_name: CaseName, in: any, want: any } { case_name: name(""), in: math::inf(1) as NamedFloat, want: math::inf(1) as NamedFloat },
        struct { export case_name: CaseName, in: any, want: any } { case_name: name(""), in: { "x": math::inf(1) }, want: math::inf(1) },
        struct { export case_name: CaseName, in: any, want: any } { case_name: name(""), in: [math::nan() as NamedFloat], want: math::nan() as NamedFloat },
        struct { export case_name: CaseName, in: any, want: any } { case_name: name(""), in: struct { export f: float } { f: math::inf(-1) }, want: math::inf(-1) }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (_, err) = marshal(tt.in)
            let (uve, ok) = try_as<&UnsupportedValueError>(err)
            if not ok {
                t.common.fatalf("%s: Marshal error:\n\tgot:  %T\n\twant: %T", tt.case_name.where, err, &UnsupportedValueError {})
            }
            let got = uve.value
            let want = reflect::value_of(tt.want)
            if got.type() != want.type() {
                t.common.fatalf("%s: UnsupportedValueError.Value.Type = %v, want %v", tt.case_name.where, got.type(), want.type())
            }
            let equal_float = function(x: float, y: float) -> boolean {
                return x == y or math::is_nan(x) == math::is_nan(y)
            }
            if not equal_float(got.float(), want.float()) {
                t.common.fatalf("%s: UnsupportedValueError.Value.Float = %v, want %v", tt.case_name.where, got.float(), want.float())
            }
        })
    }
}

// Issue 82079: UnsupportedValueError.Value should hold the value with the cycle.
export function test_unsupported_value_error_value_cycle(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: any, want: reflect::Type }] = [
        struct { export case_name: CaseName, in: any, want: reflect::Type } { case_name: name(""), in: pointer_cycle, want: reflect::type_for<&PointerCycle>() },
        struct { export case_name: CaseName, in: any, want: reflect::Type } { case_name: name(""), in: pointer_cycle_indirect, want: reflect::type_for<&PointerCycleIndirect>() },
        struct { export case_name: CaseName, in: any, want: reflect::Type } { case_name: name(""), in: map_cycle, want: reflect::type_for<{string: any}>() },
        struct { export case_name: CaseName, in: any, want: reflect::Type } { case_name: name(""), in: slice_cycle, want: reflect::type_for<[any]>() },
        struct { export case_name: CaseName, in: any, want: reflect::Type } { case_name: name(""), in: recursive_slice_cycle, want: reflect::type_for<RecursiveSlice>() }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (_, err) = marshal(tt.in)
            let (uve, ok) = try_as<&UnsupportedValueError>(err)
            if not ok {
                t.common.fatalf("%s: Marshal error:\n\tgot:  %T\n\twant: %T", tt.case_name.where, err, &UnsupportedValueError {})
            }
            if not uve.value.is_valid() {
                t.common.fatalf("%s: UnsupportedValueError.Value is invalid", tt.case_name.where)
            }
            {
                let got = uve.value.type()
                if got != tt.want {
                    t.common.fatalf("%s: UnsupportedValueError.Value.Type = %v, want %v", tt.case_name.where, got, tt.want)
                }
            }
            {
                let got = uve.str
                let want = "encountered a cycle via " + tt.want.string()
                if got != want {
                    t.common.fatalf("%s: UnsupportedValueError.Str = %q, want %q", tt.case_name.where, got, want)
                }
            }
        })
    }
}

// Issue 43207
export function test_marshal_text_float_map(mutable t: &testing::T) {
    let m = { math::nan() as Textfloat: "1", math::nan() as Textfloat: "1" }
    let (got, err) = marshal(m)
    if err != nil {
        t.common.errorf("Marshal error: %v", err)
    }
    let want = "{\"TF:NaN\":\"1\",\"TF:NaN\":\"1\"}"
    if got as string != want {
        t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

// Ref has Marshaler and Unmarshaler methods with pointer receiver.
export type Ref = integer

export function (&Ref).marshal_json() -> ([byte], Error) {
    return ("\"ref\"" as [byte], nil)
}

export function (mutable r: &Ref).unmarshal_json(_: [byte]) -> Error {
    *r = 12
    return nil
}

// Val has Marshaler methods with value receiver.
export type Val = integer

export function (Val).marshal_json() -> ([byte], Error) {
    return ("\"val\"" as [byte], nil)
}

// RefText has Marshaler and Unmarshaler methods with pointer receiver.
export type RefText = integer

export function (&RefText).marshal_text() -> ([byte], Error) {
    return ("\"ref\"" as [byte], nil)
}

export function (mutable r: &RefText).unmarshal_text(_: [byte]) -> Error {
    *r = 13
    return nil
}

// ValText has Marshaler methods with value receiver.
export type ValText = integer

export function (ValText).marshal_text() -> ([byte], Error) {
    return ("\"val\"" as [byte], nil)
}

export function test_ref_val_marshal(mutable t: &testing::T) {
    let mutable s = struct { export r0: Ref, export r1: &Ref, export r2: RefText, export r3: &RefText, export v0: Val, export v1: &Val, export v2: ValText, export v3: &ValText } {
        r0: 12,
        r1: &Ref::zero(),
        r2: 14,
        r3: &RefText::zero(),
        v0: 13,
        v1: &Val::zero(),
        v2: 15,
        v3: &ValText::zero(),
    }
    const WANT = "{\"R0\":\"ref\",\"R1\":\"ref\",\"R2\":\"\\\"ref\\\"\",\"R3\":\"\\\"ref\\\"\",\"V0\":\"val\",\"V1\":\"val\",\"V2\":\"\\\"val\\\"\",\"V3\":\"\\\"val\\\"\"}"
    let (b, err) = marshal(&s)
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    {
        let got = b as string
        if got != WANT {
            t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, WANT)
        }
    }
}

// C implements Marshaler and returns unescaped JSON.
export type C = integer

export function (C).marshal_json() -> ([byte], Error) {
    return ("\"<&>\"" as [byte], nil)
}

// CText implements Marshaler and returns unescaped text.
export type CText = integer

export function (CText).marshal_text() -> ([byte], Error) {
    return ("\"<&>\"" as [byte], nil)
}

export function test_marshaler_escaping(mutable t: &testing::T) {
    let c: C = 0
    let mutable want = "\"\\u003c\\u0026\\u003e\""
    let (mutable b, mutable err) = marshal(c)
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    {
        let got = b as string
        if got != want {
            t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
        }
    }
    let ct: CText = 0
    want = "\"\\\"\\u003c\\u0026\\u003e\\\"\""
    (b, err) = marshal(ct)
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    {
        let got = b as string
        if got != want {
            t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
        }
    }
}

export function test_anonymous_fields(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, make_input: () -> any, want: string }] = [struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("AmbiguousField"), make_input: function() -> any {
        struct S1 {
            x: integer,
            export x: integer,
        }
        struct S2 {
            x: integer,
            export x: integer,
        }
        struct S {
            export s1: S1,
            export s2: S2,
        }
        return S { s1: S1 { x: 1, x: 2 }, s2: S2 { x: 3, x: 4 } }
    }, want: "{}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("DominantField"), make_input: function() -> any {
        struct S1 {
            x: integer,
            export x: integer,
        }
        struct S2 {
            x: integer,
            export x: integer,
        }
        struct S {
            export s1: S1,
            export s2: S2,
            x: integer,
            export x: integer,
        }
        return S { s1: S1 { x: 1, x: 2 }, s2: S2 { x: 3, x: 4 }, x: 5, x: 6 }
    }, want: "{\"X\":6}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("UnexportedEmbeddedInt"), make_input: function() -> any {
        type MyInt = integer
        struct S {
            my_int: MyInt,
        }
        return S { my_int: 5 }
    }, want: "{}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("ExportedEmbeddedInt"), make_input: function() -> any {
        type MyInt = integer
        struct S {
            export my_int: MyInt,
        }
        return S { my_int: 5 }
    }, want: "{\"MyInt\":5}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("UnexportedEmbeddedIntPointer"), make_input: function() -> any {
        type MyInt = integer
        struct S {
            my_int: &MyInt,
        }
        let mutable s = S { my_int: &MyInt::zero() }
        *s.my_int = 5
        return s
    }, want: "{}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("ExportedEmbeddedIntPointer"), make_input: function() -> any {
        type MyInt = integer
        struct S {
            export my_int: &MyInt,
        }
        let mutable s = S { my_int: &MyInt::zero() }
        *s.my_int = 5
        return s
    }, want: "{\"MyInt\":5}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("EmbeddedStruct"), make_input: function() -> any {
        struct S1 {
            x: integer,
            export x: integer,
        }
        struct S2 {
            y: integer,
            export y: integer,
        }
        struct S {
            s1: S1,
            export s2: S2,
        }
        return S { s1: S1 { x: 1, x: 2 }, s2: S2 { y: 3, y: 4 } }
    }, want: "{\"X\":2,\"Y\":4}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("EmbeddedStructPointer"), make_input: function() -> any {
        struct S1 {
            x: integer,
            export x: integer,
        }
        struct S2 {
            y: integer,
            export y: integer,
        }
        struct S {
            s1: &S1,
            export s2: &S2,
        }
        return S { s1: &S1 { x: 1, x: 2 }, s2: &S2 { y: 3, y: 4 } }
    }, want: "{\"X\":2,\"Y\":4}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("NestedStructAndInts"), make_input: function() -> any {
        type MyInt1 = integer
        type MyInt2 = integer
        type MyInt = integer
        struct S2 {
            export my_int2: MyInt2,
            my_int: MyInt,
        }
        struct S1 {
            export my_int1: MyInt1,
            my_int: MyInt,
            s2: S2,
        }
        struct S {
            s1: S1,
            my_int: MyInt,
        }
        return S { s1: S1 { my_int1: 1, my_int: 2, s2: S2 { my_int2: 3, my_int: 4 } }, my_int: 6 }
    }, want: "{\"MyInt1\":1,\"MyInt2\":3}" }, struct { export case_name: CaseName, make_input: () -> any, want: string } { case_name: name("EmbeddedFieldBehindNilPointer"), make_input: function() -> any {
        struct S2 {
            export field: string,
        }
        struct S {
            export s2: &S2,
        }
        return S {}
    }, want: "{}" }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (b, err) = marshal(tt.make_input())
            if err != nil {
                t.common.fatalf("%s: Marshal error: %v", tt.case_name.where, err)
            }
            if b as string != tt.want {
                t.common.fatalf("%s: Marshal:\n\tgot:  %s\n\twant: %s", tt.case_name.where, b, tt.want)
            }
        })
    }
}

export struct BugA {
    export s: string,
}

export struct BugB {
    export bug_a: BugA,
    export s: string,
}

export struct BugC {
    export s: string,
}

// Legal Go: We never use the repeated embedded field (S).
export struct BugX {
    export a: integer,
    export bug_a: BugA,
    export bug_b: BugB,
}

// golang.org/issue/16042.
// Even if a nil interface value is passed in, as long as
// it implements Marshaler, it should be marshaled.
type NilJSONMarshaler = string

export function (nm: &NilJSONMarshaler).marshal_json() -> ([byte], Error) {
    if nm == nil {
        return marshal("0zenil0")
    }
    return marshal("zenil:" + ((*nm) as string))
}

// golang.org/issue/34235.
// Even if a nil interface value is passed in, as long as
// it implements encoding.TextMarshaler, it should be marshaled.
type NilTextMarshaler = string

export function (nm: &NilTextMarshaler).marshal_text() -> ([byte], Error) {
    if nm == nil {
        return ("0zenil0" as [byte], nil)
    }
    return (("zenil:" + ((*nm) as string)) as [byte], nil)
}

// See golang.org/issue/16042 and golang.org/issue/34235.
export function test_nil_marshal(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: any, want: string }] = [
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: nil, want: "null" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: &float::zero(), want: "0" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: nil as [any], want: "null" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: nil as [string], want: "null" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: nil as {string: string}, want: "null" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: nil as [byte], want: "null" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: string } { m: "gopher" }, want: "{\"M\":\"gopher\"}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: Marshaler } {}, want: "{\"M\":null}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: Marshaler } { m: nil as &NilJSONMarshaler }, want: "{\"M\":\"0zenil0\"}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: any } { m: nil as &NilJSONMarshaler }, want: "{\"M\":null}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: encoding::TextMarshaler } {}, want: "{\"M\":null}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: encoding::TextMarshaler } { m: nil as &NilTextMarshaler }, want: "{\"M\":\"0zenil0\"}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: struct { export m: any } { m: nil as &NilTextMarshaler }, want: "{\"M\":null}" }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            {
                let (got, err) = marshal(tt.in)
                when {
                    err != nil => {
                        t.common.fatalf("%s: Marshal error: %v", tt.case_name.where, err)
                    }
                    got as string != tt.want => {
                        t.common.fatalf("%s: Marshal:\n\tgot:  %s\n\twant: %s", tt.case_name.where, got, tt.want)
                    }
                }
            }
        })
    }
}

// Issue 5245.
export function test_embedded_bug(mutable t: &testing::T) {
    let v = BugB { bug_a: BugA { s: "A" }, s: "B" }
    let (mutable b, mutable err) = marshal(v)
    if err != nil {
        t.common.fatal("Marshal error:", err)
    }
    let mutable want = "{\"S\":\"B\"}"
    let mutable got = b as string
    if got != want {
        t.common.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
    let x = BugX { a: 23 }
    (b, err) = marshal(x)
    if err != nil {
        t.common.fatal("Marshal error:", err)
    }
    want = "{\"A\":23}"
    got = b as string
    if got != want {
        t.common.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

export struct BugD {
    export xxx: string,
}

// BugD's tagged S field should dominate BugA's.
export struct BugY {
    export bug_a: BugA,
    export bug_d: BugD,
}

// Test that a field with a tag dominates untagged fields.
export function test_tagged_field_dominates(mutable t: &testing::T) {
    let v = BugY { bug_a: BugA { s: "BugA" }, bug_d: BugD { xxx: "BugD" } }
    let (b, err) = marshal(v)
    if err != nil {
        t.common.fatal("Marshal error:", err)
    }
    let want = "{\"S\":\"BugD\"}"
    let got = b as string
    if got != want {
        t.common.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

// There are no tags here, so S should not appear.
export struct BugZ {
    export bug_a: BugA,
    export bug_c: BugC,
    export bug_y: BugY,
}

export function test_duplicated_field_disappears(mutable t: &testing::T) {
    let v = BugZ { bug_a: BugA { s: "BugA" }, bug_c: BugC { s: "BugC" }, bug_y: BugY { bug_a: BugA { s: "nested BugA" }, bug_d: BugD { xxx: "nested BugD" } } }
    let (b, err) = marshal(v)
    if err != nil {
        t.common.fatal("Marshal error:", err)
    }
    let want = "{}"
    let got = b as string
    if got != want {
        t.common.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

export function test_issue10281(mutable t: &testing::T) {
    struct Foo {
        export n: Number,
    }
    let mutable x = Foo { n: "invalid" as Number }
    {
        let (_, err) = marshal(&x)
        if err == nil {
            t.common.fatalf("Marshal error: got nil, want non-nil")
        }
    }
}

export function test_marshal_error_and_reuse_encode_state(mutable t: &testing::T) {
    let percent = debug::set_gc_percent(-1)
    defer debug::set_gc_percent(percent)
    // Trigger an error in Marshal with cyclic data.
    struct Dummy {
        export name: string,
        export next: &Dummy,
    }
    let mutable dummy = Dummy { name: "Dummy" }
    dummy.next = &dummy
    {
        let (_, err) = marshal(dummy)
        if err == nil {
            t.common.errorf("Marshal error: got nil, want non-nil")
        }
    }
    struct Data {
        export a: string,
        export i: integer,
    }
    let want = Data { a: "a", i: 1 }
    let (b, err) = marshal(want)
    if err != nil {
        t.common.errorf("Marshal error: %v", err)
    }
    let mutable got = Data {}
    {
        let err = unmarshal(b, &got)
        if err != nil {
            t.common.errorf("Unmarshal error: %v", err)
        }
    }
    if got != want {
        t.common.errorf("Unmarshal:\n\tgot:  %v\n\twant: %v", got, want)
    }
}

export function test_html_escape(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let mutable want = bytes::Buffer {}
    let m = "{\"M\":\"<html>foo &" + "\xe2\x80\xa8 \xe2\x80\xa9" + "</html>\"}"
    want.write("{\"M\":\"\\u003chtml\\u003efoo \\u0026\\u2028 \\u2029\\u003c/html\\u003e\"}" as [byte])
    html_escape(&b, m as [byte])
    if not bytes::equal(b.bytes(), want.bytes()) {
        t.common.errorf("HTMLEscape:\n\tgot:  %s\n\twant: %s", b.bytes(), want.bytes())
    }
}

// golang.org/issue/8582
export function test_encode_pointer_string(mutable t: &testing::T) {
    struct StringPointer {
        export n: &int64,
    }
    let mutable n: int64 = 42
    let (b, mutable err) = marshal(StringPointer { n: &n })
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    {
        let got = b as string
        let want = "{\"n\":\"42\"}"
        if got != want {
            t.common.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
        }
    }
    let mutable back = StringPointer {}
    {
        err = unmarshal(b, &back)
        when {
            err != nil => {
                t.common.fatalf("Unmarshal error: %v", err)
            }
            back.n == nil => {
                t.common.fatalf("Unmarshal: back.N = nil, want non-nil")
            }
            *back.n != 42 => {
                t.common.fatalf("Unmarshal: *back.N = %d, want 42", *back.n)
            }
        }
    }
}

let encode_string_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "\x00", out: "\"\\u0000\"" },
    struct { in: string, out: string } { in: "\x01", out: "\"\\u0001\"" },
    struct { in: string, out: string } { in: "\x02", out: "\"\\u0002\"" },
    struct { in: string, out: string } { in: "\x03", out: "\"\\u0003\"" },
    struct { in: string, out: string } { in: "\x04", out: "\"\\u0004\"" },
    struct { in: string, out: string } { in: "\x05", out: "\"\\u0005\"" },
    struct { in: string, out: string } { in: "\x06", out: "\"\\u0006\"" },
    struct { in: string, out: string } { in: "\x07", out: "\"\\u0007\"" },
    struct { in: string, out: string } { in: "\x08", out: "\"\\b\"" },
    struct { in: string, out: string } { in: "\x09", out: "\"\\t\"" },
    struct { in: string, out: string } { in: "\x0a", out: "\"\\n\"" },
    struct { in: string, out: string } { in: "\x0b", out: "\"\\u000b\"" },
    struct { in: string, out: string } { in: "\x0c", out: "\"\\f\"" },
    struct { in: string, out: string } { in: "\x0d", out: "\"\\r\"" },
    struct { in: string, out: string } { in: "\x0e", out: "\"\\u000e\"" },
    struct { in: string, out: string } { in: "\x0f", out: "\"\\u000f\"" },
    struct { in: string, out: string } { in: "\x10", out: "\"\\u0010\"" },
    struct { in: string, out: string } { in: "\x11", out: "\"\\u0011\"" },
    struct { in: string, out: string } { in: "\x12", out: "\"\\u0012\"" },
    struct { in: string, out: string } { in: "\x13", out: "\"\\u0013\"" },
    struct { in: string, out: string } { in: "\x14", out: "\"\\u0014\"" },
    struct { in: string, out: string } { in: "\x15", out: "\"\\u0015\"" },
    struct { in: string, out: string } { in: "\x16", out: "\"\\u0016\"" },
    struct { in: string, out: string } { in: "\x17", out: "\"\\u0017\"" },
    struct { in: string, out: string } { in: "\x18", out: "\"\\u0018\"" },
    struct { in: string, out: string } { in: "\x19", out: "\"\\u0019\"" },
    struct { in: string, out: string } { in: "\x1a", out: "\"\\u001a\"" },
    struct { in: string, out: string } { in: "\x1b", out: "\"\\u001b\"" },
    struct { in: string, out: string } { in: "\x1c", out: "\"\\u001c\"" },
    struct { in: string, out: string } { in: "\x1d", out: "\"\\u001d\"" },
    struct { in: string, out: string } { in: "\x1e", out: "\"\\u001e\"" },
    struct { in: string, out: string } { in: "\x1f", out: "\"\\u001f\"" }
]

export function test_encode_string(mutable t: &testing::T) {
    for tt in encode_string_tests {
        let (b, err) = marshal(tt.in)
        if err != nil {
            t.common.errorf("Marshal(%q) error: %v", tt.in, err)
            continue
        }
        let out = b as string
        if out != tt.out {
            t.common.errorf("Marshal(%q) = %#q, want %#q", tt.in, out, tt.out)
        }
    }
}

type Jsonbyte = byte

export function (b: Jsonbyte).marshal_json() -> ([byte], Error) {
    return tenc("{\"JB\":%d}", b)
}

type Textbyte = byte

export function (b: Textbyte).marshal_text() -> ([byte], Error) {
    return tenc("TB:%d", b)
}

type Jsonint = integer

export function (i: Jsonint).marshal_json() -> ([byte], Error) {
    return tenc("{\"JI\":%d}", i)
}

type Textint = integer

export function (i: Textint).marshal_text() -> ([byte], Error) {
    return tenc("TI:%d", i)
}

function tenc(format: string, a: [any]...) -> ([byte], Error) {
    let mutable buf = bytes::Buffer {}
    fmt::fprintf(&buf, format, a...)
    return (buf.bytes(), nil)
}

type Textfloat = float

export function (f: Textfloat).marshal_text() -> ([byte], Error) {
    return tenc("TF:%0.2f", f)
}

// Issue 13783
export function test_encode_bytekind(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: any, want: string }] = [
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: 7 as byte, want: "7" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: 7 as Jsonbyte, want: "{\"JB\":7}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: 4 as Textbyte, want: "\"TB:4\"" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: 5 as Jsonint, want: "{\"JI\":5}" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: 1 as Textint, want: "\"TI:1\"" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [0, 1], want: "\"AAE=\"" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [0, 1], want: "[{\"JB\":0},{\"JB\":1}]" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [[0, 1], [3]], want: "[[{\"JB\":0},{\"JB\":1}],[{\"JB\":3}]]" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [2, 3], want: "[\"TB:2\",\"TB:3\"]" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [5, 4], want: "[{\"JI\":5},{\"JI\":4}]" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [9, 3], want: "[\"TI:9\",\"TI:3\"]" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [9, 3], want: "[9,3]" },
        struct { export case_name: CaseName, in: any, want: string } { case_name: name(""), in: [12, 3], want: "[\"TF:12.00\",\"TF:3.00\"]" }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (b, err) = marshal(tt.in)
            if err != nil {
                t.common.errorf("%s: Marshal error: %v", tt.case_name.where, err)
            }
            let got = b as string
            let want = tt.want
            if got != want {
                t.common.errorf("%s: Marshal:\n\tgot:  %s\n\twant: %s", tt.case_name.where, got, want)
            }
        })
    }
}

export function test_text_marshaler_map_keys_are_sorted(mutable t: &testing::T) {
    let (got, err) = marshal({
        UnmarshalerText { a: "x", b: "y" }: 1,
        UnmarshalerText { a: "y", b: "x" }: 2,
        UnmarshalerText { a: "a", b: "z" }: 3,
        UnmarshalerText { a: "z", b: "a" }: 4,
    })
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    const WANT = "{\"a:z\":3,\"x:y\":1,\"y:x\":2,\"z:a\":4}"
    if got as string != WANT {
        t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, WANT)
    }
}

// https://golang.org/issue/33675
export function test_nil_marshaler_text_map_key(mutable t: &testing::T) {
    let (got, err) = marshal({ nil as &UnmarshalerText: 1, &UnmarshalerText { "A", "B" }: 2 })
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    const WANT = "{\"\":1,\"A:B\":2}"
    if got as string != WANT {
        t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, WANT)
    }
}

// TextMarshalerString is a string kind that implements encoding.TextMarshaler.
type TextMarshalerString = string

export function (s: TextMarshalerString).marshal_text() -> ([byte], Error) {
    return (("X_" + (s as string)) as [byte], nil)
}

export function (s: TextMarshalerString).append_text(b: [byte]) -> ([byte], Error) {
    return (b.extend("X_" + (s as string)), nil)
}

// Issue 81355: string-kind map keys are used directly even if the key type
// implements encoding.TextMarshaler. MarshalText is still called for values.
export function test_string_kind_text_marshaler_map_key(mutable t: &testing::T) {
    let (got, err) = marshal({ "foo": "bar" })
    if err != nil {
        t.common.fatalf("Marshal error: %v", err)
    }
    const WANT = "{\"foo\":\"X_bar\"}"
    if got as string != WANT {
        t.common.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, WANT)
    }
}

let re = regexp::must_compile

// syntactic checks on form of marshaled floating point numbers.
let bad_float_r_es: [&regexp::Regexp] = [
    re("p"), re("^\\+"), re("^-?0[^.]"), re("^-?\\."), re("\\.(e|$)"), re("\\.[0-9]+0(e|$)"),
    re("^-?(0|[0-9]{2,})\\..*e"), re("e[0-9]"), re("e[+-]0"), re("e-[1-6]$"),
    re("e+(.|1.|20)$"), re("^-?0\\.0000000"), re("^-?[0-9]{22}"), re("[1-9][0-9]{16}[1-9]"),
    re("[1-9][0-9.]{17}[1-9]"), re("[1-9][0-9]{8}[1-9]"), re("[1-9][0-9.]{9}[1-9]")
]

export function test_marshal_float(mutable t: &testing::T) {
    t.parallel()
    let mutable nfail = 0
    let test = function(mutable f: float, bits: integer) {
        let mutable vf = f as any
        if bits == 32 {
            f = f as float32 as float
            vf = f as float32
        }
        let (bout, mutable err) = marshal(vf)
        if err != nil {
            t.common.errorf("Marshal(%T(%g)) error: %v", vf, vf, err)
            nfail += 1
            return
        }
        let out = bout as string
        let mutable g: float = 0.0
        (g, err) = strconv::parse_float(out, bits)
        if err != nil {
            t.common.errorf("ParseFloat(%q) error: %v", out, err)
            nfail += 1
            return
        }
        if f != g or fmt::sprint(f) != fmt::sprint(g) {
            t.common.errorf("ParseFloat(%q):\n\tgot:  %g\n\twant: %g", out, g as float32, vf)
            nfail += 1
            return
        }
        let mutable bad = bad_float_r_es
        if bits == 64 {
            bad = bad[..<bad.length() - 2]
        }
        for re in bad {
            if re.match_string(out) {
                t.common.errorf("Marshal(%T(%g)) = %q; must not match /%s/", vf, vf, out, re)
                nfail += 1
                return
            }
        }
    }
    let bigger = math::inf(+1)
    let smaller = math::inf(-1)
    let digits = "1.2345678901234567890123"
    {
        let mutable i = digits.length()
        while i >= 2 {
            if testing::short() and i < digits.length() - 4 {
                break
            }
            {
                let mutable exp = -30
                while exp <= 30 {
                    for sign in "+-" {
                        {
                            let mutable bits = 32
                            while bits <= 64 {
                                let s = fmt::sprintf("%c%se%d", sign, digits[..<i], exp)
                                let (f, err) = strconv::parse_float(s, bits)
                                if err != nil {
                                    log::fatal(err)
                                }
                                let mutable next = math::nextafter
                                if bits == 32 {
                                    next = function(g: float, h: float) -> float {
                                        return math::nextafter32(g as float32, h as float32) as float
                                    }
                                }
                                test(f, bits)
                                test(next(f, bigger), bits)
                                test(next(f, smaller), bits)
                                if nfail > 50 {
                                    t.common.fatalf("stopping test early")
                                }
                                bits += 32
                            }
                        }
                    }
                    exp += 1
                }
            }
            i -= 1
        }
    }
    test(0, 64)
    test(math::copysign(0, -1), 64)
    test(0, 32)
    test(math::copysign(0, -1), 32)
}

export function test_marshal_raw_message_value(mutable t: &testing::T) {
    struct T1 {
        export m: RawMessage,
    }
    struct T2 {
        export m: &RawMessage,
    }
    let mutable raw_nil = nil as RawMessage
    let mutable raw_empty = [] as RawMessage
    let mutable raw_text = "\"foo\"" as [byte] as RawMessage
    let tests: [struct { export case_name: CaseName, in: any, want: string, ok: boolean }] = [struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: raw_nil,
        want: "null",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &raw_nil,
        want: "null",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: [raw_nil],
        want: "[null]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &[raw_nil],
        want: "[null]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: [&raw_nil],
        want: "[null]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &[&raw_nil],
        want: "[null]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: struct { export m: RawMessage } { m: raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &struct { export m: RawMessage } { m: raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: struct { export m: &RawMessage } { m: &raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &struct { export m: &RawMessage } { m: &raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: { "M": raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &{ "M": raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: { "M": &raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &{ "M": &raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: T1 { m: raw_nil },
        want: "{}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: T2 { m: &raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &T1 { m: raw_nil },
        want: "{}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &T2 { m: &raw_nil },
        want: "{\"M\":null}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: raw_empty,
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &raw_empty,
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: [raw_empty],
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &[raw_empty],
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: [&raw_empty],
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &[&raw_empty],
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: struct { export x: RawMessage } { x: raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &struct { export x: RawMessage } { x: raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: struct { export x: &RawMessage } { x: &raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &struct { export x: &RawMessage } { x: &raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: { "nil": raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &{ "nil": raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: { "nil": &raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &{ "nil": &raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: T1 { m: raw_empty },
        want: "{}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: T2 { m: &raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &T1 { m: raw_empty },
        want: "{}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &T2 { m: &raw_empty },
        want: "",
        ok: false,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: raw_text,
        want: "\"foo\"",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &raw_text,
        want: "\"foo\"",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: [raw_text],
        want: "[\"foo\"]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &[raw_text],
        want: "[\"foo\"]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: [&raw_text],
        want: "[\"foo\"]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &[&raw_text],
        want: "[\"foo\"]",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: struct { export m: RawMessage } { m: raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &struct { export m: RawMessage } { m: raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: struct { export m: &RawMessage } { m: &raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &struct { export m: &RawMessage } { m: &raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: { "M": raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &{ "M": raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: { "M": &raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &{ "M": &raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: T1 { m: raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: T2 { m: &raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &T1 { m: raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }, struct { export case_name: CaseName, in: any, want: string, ok: boolean } {
        case_name: name(""),
        in: &T2 { m: &raw_text },
        want: "{\"M\":\"foo\"}",
        ok: true,
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (b, err) = marshal(tt.in)
            {
                let ok = err == nil
                if ok != tt.ok {
                    if err != nil {
                        t.common.errorf("%s: Marshal error: %v", tt.case_name.where, err)
                    } else {
                        t.common.errorf("%s: Marshal error: got nil, want non-nil", tt.case_name.where)
                    }
                }
            }
            {
                let got = b as string
                if got != tt.want {
                    t.common.errorf("%s: Marshal:\n\tinput: %#v\n\tgot:  %s\n\twant: %s", tt.case_name.where, tt.in, got, tt.want)
                }
            }
        })
    }
}

struct MarshalPanic {}

export function (MarshalPanic).marshal_json() -> ([byte], Error) {
    panic(0xdead)
}

export function test_marshal_panic(mutable t: &testing::T) {
    defer function() {
        {
            let got = recover()
            if not reflect::deep_equal(got, 0xdead) {
                t.common.errorf("panic() = (%T)(%v), want 0xdead", got, got)
            }
        }
    }()
    marshal(&MarshalPanic {})
    t.common.error("Marshal should have panicked")
}

export function test_marshal_uncommon_field_names(mutable t: &testing::T) {
    let v = struct { export a0: integer, export à: integer, export aβ: integer } {}
    let (b, err) = marshal(v)
    if err != nil {
        t.common.fatal("Marshal error:", err)
    }
    let want = "{\"A0\":0,\"À\":0,\"Aβ\":0}"
    let got = b as string
    if got != want {
        t.common.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

export function test_marshaler_error(mutable t: &testing::T) {
    let s = "test variable"
    let st = reflect::type_of(s)
    const ERR_TEXT = "json: test error"
    let tests: [struct { export case_name: CaseName, err: &MarshalerError, want: string }] = [struct { export case_name: CaseName, err: &MarshalerError, want: string } { case_name: name(""), err: &MarshalerError { type: st, err: fmt::errorf(ERR_TEXT), source_func: "" }, want: "json: error calling MarshalJSON for type " + st.string() + ": " + ERR_TEXT }, struct { export case_name: CaseName, err: &MarshalerError, want: string } { case_name: name(""), err: &MarshalerError { type: st, err: fmt::errorf(ERR_TEXT), source_func: "TestMarshalerError" }, want: "json: error calling TestMarshalerError for type " + st.string() + ": " + ERR_TEXT }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let got = tt.err.error()
            if got != tt.want {
                t.common.errorf("%s: Error:\n\tgot:  %s\n\twant: %s", tt.case_name.where, got, tt.want)
            }
        })
    }
}

type MarshaledValue = string

export function (v: MarshaledValue).marshal_json() -> ([byte], Error) {
    return (v as [byte], nil)
}

export function test_issue63379(mutable t: &testing::T) {
    for v in ["[]<", "[]>", "[]&", "[]\u2028", "[]\u2029", "{}<", "{}>", "{}&", "{}\u2028", "{}\u2029"] {
        let (_, err) = marshal(v as MarshaledValue)
        if err == nil {
            t.common.errorf("expected error for %q", v)
        }
    }
}

// Issue #73733: encoding/json used a WaitGroup to coordinate access to cache entries.
// Since WaitGroup.Wait is durably blocking, this caused apparent deadlocks when
// multiple bubbles called json.Marshal at the same time.
export function test_synctest_marshal(t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    for _ in 0..<5 {
        wg.go(function() {
            synctest::test(t, function(mutable t: &testing::T) {
                let (_, err) = marshal([])
                if err != nil {
                    t.common.errorf("Marshal: %v", err)
                }
            })
        })
    }
    wg.wait()
}

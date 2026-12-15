// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.1 — src/encoding/json/v2_decode_test.x
module json

import bytes
import errors
import fmt
import image
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import io
import maps
import math
import math.big
import net
import reflect
import runtime
import slices
import strconv
import strings
import testing
import time

function len64(s: string) -> int64 {
    return s.length() as int64
}

export struct T {
    export x: string `json:"X"`,
    export y: integer `json:"Y"`,
    export z: integer `json:"-"`,
}

export struct U {
    export alphabet: string `json:"alpha"`,
}

export struct V {
    export f1: any `json:"F1"`,
    export f2: int32 `json:"F2"`,
    export f3: Number `json:"F3"`,
    export f4: &VOuter `json:"F4"`,
}

export struct VOuter {
    export v: V `json:"V"`,
}

export struct W {
    export s: SS `json:"S"`,
}

export struct P {
    export pp: PP `json:"PP"`,
}

export struct PP {
    export t: T `json:"T"`,
    export ts: [T] `json:"Ts"`,
}

export type SS = string

export function (&SS).unmarshal_json(data: [byte]) -> Error {
    return &UnmarshalTypeError { value: "number", type: reflect::type_for<SS>() }
}

export type TAlias = T

export function (mutable tt: &TAlias).unmarshal_json(data: [byte]) -> Error {
    let mutable t = T {}
    {
        let err = unmarshal(data, &t)
        if err != nil {
            return err
        }
    }
    *tt = t as TAlias
    return nil
}

export struct TOuter {
    export t: TAlias `json:"T"`,
}

// ifaceNumAsFloat64/ifaceNumAsNumber are used to test unmarshaling with and
// without UseNumber
let iface_num_as_float64: {string: any} = {
    "k1": 1 as float,
    "k2": "s",
    "k3": ([any]) { 1 as float, 2.0 as float, 3e-3 as float },
    "k4": ({string: any}) { "kk1": "s", "kk2": 2 as float },
}

let iface_num_as_number: {string: any} = {
    "k1": "1" as Number,
    "k2": "s",
    "k3": ([any]) { "1" as Number, "2.0" as Number, "3e-3" as Number },
    "k4": ({string: any}) { "kk1": "s", "kk2": "2" as Number },
}

struct Tx {
    x: integer `json:"x"`,
}

type U8 = uint8

struct Unmarshaler_inner {
    export t: boolean `json:"T"`,
}

export function (mutable u: &Unmarshaler_inner).unmarshal_json(b: [byte]) -> Error {
    *u = Unmarshaler_inner { t: true }
    return nil
}

struct Ustruct {
    export m: Unmarshaler_inner `json:"M"`,
}

struct UnmarshalerText {
    export a: string `json:"A"`,
    export b: string `json:"B"`,
}

// needed for re-marshaling tests
export function (u: UnmarshalerText).marshal_text() -> ([byte], Error) {
    return ((u.a + ":" + u.b) as [byte], nil)
}

export function (mutable u: &UnmarshalerText).unmarshal_text(b: [byte]) -> Error {
    let pos = bytes::index_byte(b, ':')
    if pos == -1 {
        return errors::new("missing separator")
    }
    (u.a, u.b) = (b[..<pos] as string, b[pos + 1..] as string)
    return nil
}

struct UstructText {
    export m: UnmarshalerText `json:"M"`,
}

// U8marshal is an integer type that can marshal/unmarshal itself.
type U8marshal = uint8

export function (u8: U8marshal).marshal_text() -> ([byte], Error) {
    return (fmt::sprintf("u%d", u8) as [byte], nil)
}

let err_missing_u8_prefix = errors::new("missing 'u' prefix")

export function (mutable u8: &U8marshal).unmarshal_text(b: [byte]) -> Error {
    if not bytes::has_prefix(b, ['u']) {
        return err_missing_u8_prefix
    }
    let (n, err) = strconv::atoi(b[1..] as string)
    if err != nil {
        return err
    }
    *u8 = n as U8marshal
    return nil
}

let mutable umtrue = Unmarshaler_inner { t: true }

let mutable umslice: [Unmarshaler_inner] = [Unmarshaler_inner { t: true }]

let umstruct = Ustruct { m: Unmarshaler_inner { t: true } }

let mutable umtrue_xy = UnmarshalerText { a: "x", b: "y" }

let mutable umslice_xy: [UnmarshalerText] = [UnmarshalerText { a: "x", b: "y" }]

let umstruct_xy = UstructText { m: UnmarshalerText { a: "x", b: "y" } }

let ummap_xy: {UnmarshalerText: boolean} = { UnmarshalerText { a: "x", b: "y" }: true }

export struct Point {
    export z: integer `json:"Z"`,
}

export struct Top {
    export level0: integer `json:"Level0"`,
    export Embed0,
    export &Embed0a,
    export &Embed0b `json:"e,omitempty"`,
    export Embed0c `json:"-"`,
    export Loop,
    export Embed0p,
    export Embed0q,
    private Embed,
}

export function (self_recv: Top).add(q: image::Point) -> image::Point {
    return self_recv.Embed0p.ImagePoint.to_image_point().add(q)
}

export function (self_recv: Top).div(k: integer) -> image::Point {
    return self_recv.Embed0p.ImagePoint.to_image_point().div(k)
}

export function (self_recv: Top).eq(q: image::Point) -> boolean {
    return self_recv.Embed0p.ImagePoint.to_image_point().eq(q)
}

export function (self_recv: Top).in(r: image::Rectangle) -> boolean {
    return self_recv.Embed0p.ImagePoint.to_image_point().in(r)
}

export function (self_recv: Top).mod(r: image::Rectangle) -> image::Point {
    return self_recv.Embed0p.ImagePoint.to_image_point().mod(r)
}

export function (self_recv: Top).mul(k: integer) -> image::Point {
    return self_recv.Embed0p.ImagePoint.to_image_point().mul(k)
}

export function (self_recv: Top).string() -> string {
    return self_recv.Embed0p.ImagePoint.to_image_point().string()
}

export function (self_recv: Top).sub(q: image::Point) -> image::Point {
    return self_recv.Embed0p.ImagePoint.to_image_point().sub(q)
}

export struct Embed0 {
    export level1a: integer,
    export level1b: integer `json:"Level1b"`,
    export level1c: integer `json:"Level1c"`,
    export level1d: integer `json:"Level1d"`,
    export level1e: integer `json:"x"`,
}

export struct Embed0a {
    export level1a: integer `json:"level1a,omitempty"`,
    export level1b: integer `json:"LEVEL1B,omitempty"`,
    export level1c: integer `json:"-"`,
    export level1d: integer `json:"Level1d"`,
    export level1f: integer `json:"x"`,
}

export type Embed0b = Embed0

export type Embed0c = Embed0

export struct ImagePoint {
    export x: integer `json:"X"`,
    export y: integer `json:"Y"`,
}

function (p: ImagePoint).to_image_point() -> image::Point {
    return image::Point { x: p.x, y: p.y }
}

export struct Embed0p {
    export ImagePoint,
}

export function (self_recv: Embed0p).add(q: image::Point) -> image::Point {
    return self_recv.ImagePoint.to_image_point().add(q)
}

export function (self_recv: Embed0p).div(k: integer) -> image::Point {
    return self_recv.ImagePoint.to_image_point().div(k)
}

export function (self_recv: Embed0p).eq(q: image::Point) -> boolean {
    return self_recv.ImagePoint.to_image_point().eq(q)
}

export function (self_recv: Embed0p).in(r: image::Rectangle) -> boolean {
    return self_recv.ImagePoint.to_image_point().in(r)
}

export function (self_recv: Embed0p).mod(r: image::Rectangle) -> image::Point {
    return self_recv.ImagePoint.to_image_point().mod(r)
}

export function (self_recv: Embed0p).mul(k: integer) -> image::Point {
    return self_recv.ImagePoint.to_image_point().mul(k)
}

export function (self_recv: Embed0p).string() -> string {
    return self_recv.ImagePoint.to_image_point().string()
}

export function (self_recv: Embed0p).sub(q: image::Point) -> image::Point {
    return self_recv.ImagePoint.to_image_point().sub(q)
}

export struct Embed0q {
    export Point,
}

struct Embed {
    export q: integer `json:"Q"`,
}

export struct Loop {
    export loop1: integer `json:"Loop1,omitempty"`,
    export loop2: integer `json:"Loop2,omitempty"`,
    export &Loop,
}

// From reflect test:
// The X in S6 and S7 annihilate, but they also block the X in S8.S9.
export struct S5 {
    export S6,
    export S7,
    export S8,
}

export struct S6 {
    export x: integer `json:"X"`,
}

export type S7 = S6

export struct S8 {
    export S9,
}

export struct S9 {
    export x: integer `json:"X"`,
    export y: integer `json:"Y"`,
}

// From reflect test:
// The X in S11.S6 and S12.S6 annihilate, but they also block the X in S13.S8.S9.
export struct S10 {
    export S11,
    export S12,
    export S13,
}

export struct S11 {
    export S6,
}

export struct S12 {
    export S6,
}

export struct S13 {
    export S8,
}

export struct Ambig {
    export first: integer `json:"HELLO"`,
    export second: integer `json:"Hello"`,
}

export struct XYZ {
    export x: any `json:"X"`,
    export y: any `json:"Y"`,
    export z: any `json:"Z"`,
}

struct UnexportedWithMethods {}

export function (UnexportedWithMethods).f() {
}

type ByteWithMarshalJSON = byte

export function (b: ByteWithMarshalJSON).marshal_json() -> ([byte], Error) {
    return (fmt::sprintf("\"Z%.2x\"", b as byte) as [byte], nil)
}

export function (mutable b: &ByteWithMarshalJSON).unmarshal_json(data: [byte]) -> Error {
    if data.length() != 5 or data[0] != '"' or data[1] != 'Z' or data[4] != '"' {
        return fmt::errorf("bad quoted string")
    }
    let (i, err) = strconv::parse_int(data[2..<4] as string, 16, 8)
    if err != nil {
        return fmt::errorf("bad hex")
    }
    *b = i as ByteWithMarshalJSON
    return nil
}

type ByteWithPtrMarshalJSON = byte

export function (b: &ByteWithPtrMarshalJSON).marshal_json() -> ([byte], Error) {
    return ((*b) as ByteWithMarshalJSON).marshal_json()
}

export function (b: &ByteWithPtrMarshalJSON).unmarshal_json(data: [byte]) -> Error {
    return (b as &ByteWithMarshalJSON).unmarshal_json(data)
}

type ByteWithMarshalText = byte

export function (b: ByteWithMarshalText).marshal_text() -> ([byte], Error) {
    return (fmt::sprintf("Z%.2x", b as byte) as [byte], nil)
}

export function (mutable b: &ByteWithMarshalText).unmarshal_text(data: [byte]) -> Error {
    if data.length() != 3 or data[0] != 'Z' {
        return fmt::errorf("bad quoted string")
    }
    let (i, err) = strconv::parse_int(data[1..<3] as string, 16, 8)
    if err != nil {
        return fmt::errorf("bad hex")
    }
    *b = i as ByteWithMarshalText
    return nil
}

type ByteWithPtrMarshalText = byte

export function (b: &ByteWithPtrMarshalText).marshal_text() -> ([byte], Error) {
    return ((*b) as ByteWithMarshalText).marshal_text()
}

export function (b: &ByteWithPtrMarshalText).unmarshal_text(data: [byte]) -> Error {
    return (b as &ByteWithMarshalText).unmarshal_text(data)
}

type IntWithMarshalJSON = integer

export function (b: IntWithMarshalJSON).marshal_json() -> ([byte], Error) {
    return (fmt::sprintf("\"Z%.2x\"", b as integer) as [byte], nil)
}

export function (mutable b: &IntWithMarshalJSON).unmarshal_json(data: [byte]) -> Error {
    if data.length() != 5 or data[0] != '"' or data[1] != 'Z' or data[4] != '"' {
        return fmt::errorf("bad quoted string")
    }
    let (i, err) = strconv::parse_int(data[2..<4] as string, 16, 8)
    if err != nil {
        return fmt::errorf("bad hex")
    }
    *b = i as IntWithMarshalJSON
    return nil
}

type IntWithPtrMarshalJSON = integer

export function (b: &IntWithPtrMarshalJSON).marshal_json() -> ([byte], Error) {
    return ((*b) as IntWithMarshalJSON).marshal_json()
}

export function (b: &IntWithPtrMarshalJSON).unmarshal_json(data: [byte]) -> Error {
    return (b as &IntWithMarshalJSON).unmarshal_json(data)
}

type IntWithMarshalText = integer

export function (b: IntWithMarshalText).marshal_text() -> ([byte], Error) {
    return (fmt::sprintf("Z%.2x", b as integer) as [byte], nil)
}

export function (mutable b: &IntWithMarshalText).unmarshal_text(data: [byte]) -> Error {
    if data.length() != 3 or data[0] != 'Z' {
        return fmt::errorf("bad quoted string")
    }
    let (i, err) = strconv::parse_int(data[1..<3] as string, 16, 8)
    if err != nil {
        return fmt::errorf("bad hex")
    }
    *b = i as IntWithMarshalText
    return nil
}

type IntWithPtrMarshalText = integer

export function (b: &IntWithPtrMarshalText).marshal_text() -> ([byte], Error) {
    return ((*b) as IntWithMarshalText).marshal_text()
}

export function (b: &IntWithPtrMarshalText).unmarshal_text(data: [byte]) -> Error {
    return (b as &IntWithMarshalText).unmarshal_text(data)
}

struct MapStringToStringData {
    export data: {string: string} `json:"data"`,
}

export struct B {
    export b: boolean `json:"B,string"`,
}

export struct DoublePtr {
    export i: &&integer `json:"I"`,
    export j: &&integer `json:"J"`,
}

export struct NestedUnamed {
    export f: struct { export v: integer `json:"V"` } `json:"F"`,
}

let unmarshal_tests: [struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean }] = [struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "true",
    ptr: &boolean::zero(),
    out: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "1",
    ptr: &integer::zero(),
    out: 1,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "1.2",
    ptr: &float::zero(),
    out: 1.2,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "1e1000",
    ptr: &float::zero(),
    out: 0 as float,
    err: &UnmarshalTypeError { value: "number 1e1000", type: reflect::type_for<float>(), offset: len64("1e1000") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "-5",
    ptr: &int16::zero(),
    out: (-5) as int16,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "2",
    ptr: &Number::zero(),
    out: "2" as Number,
    use_number: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "2",
    ptr: &Number::zero(),
    out: "2" as Number,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "2",
    ptr: &any::zero(),
    out: 2.0 as float,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "2",
    ptr: &any::zero(),
    out: "2" as Number,
    use_number: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"a\\u1234\"",
    ptr: &string::zero(),
    out: "a\u1234",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"http:\\/\\/\"",
    ptr: &string::zero(),
    out: "http://",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"g-clef: \\uD834\\uDD1E\"",
    ptr: &string::zero(),
    out: "g-clef: \U0001D11E",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"invalid: \\uD834x\\uDD1E\"",
    ptr: &string::zero(),
    out: "invalid: \uFFFDx\uFFFD",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "null",
    ptr: &any::zero(),
    out: nil,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\": [1,2,3], \"Y\": 4}",
    ptr: &T {},
    out: T { y: 4 },
    err: &UnmarshalTypeError {
        value: "array",
        type: reflect::type_for<string>(),
        offset: len64("{\"X\": ["),
        struct: "T",
        field: "X",
        err: nil,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\": 23}",
    ptr: &T {},
    out: T {},
    err: &UnmarshalTypeError {
        value: "number",
        type: reflect::type_for<string>(),
        offset: len64("{\"X\": 23"),
        struct: "T",
        field: "X",
        err: nil,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"x\": 1}",
    ptr: &Tx {},
    out: Tx {},
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"x\": 1}",
    ptr: &Tx {},
    out: Tx {},
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"x\": 1}",
    ptr: &Tx {},
    err: fmt::errorf("json: unknown field \"x\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"S\": 23}",
    ptr: &W {},
    out: W {},
    err: &UnmarshalTypeError { value: "number", type: reflect::type_for<SS>(), offset: 0, struct: "", field: "", err: nil },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"T\": {\"X\": 23}}",
    ptr: &TOuter {},
    out: TOuter {},
    err: &UnmarshalTypeError {
        value: "number",
        type: reflect::type_for<string>(),
        offset: len64("{\"T\": {\""),
        struct: "T",
        field: "X",
        err: nil,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"F1\":1,\"F2\":2,\"F3\":3}",
    ptr: &V {},
    out: V { f1: 1 as float, f2: 2 as int32, f3: "3" as Number },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"F1\":1,\"F2\":2,\"F3\":3}",
    ptr: &V {},
    out: V { f1: "1" as Number, f2: 2 as int32, f3: "3" as Number },
    use_number: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"k1\":1,\"k2\":\"s\",\"k3\":[1,2.0,3e-3],\"k4\":{\"kk1\":\"s\",\"kk2\":2}}",
    ptr: &any::zero(),
    out: iface_num_as_float64,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"k1\":1,\"k2\":\"s\",\"k3\":[1,2.0,3e-3],\"k4\":{\"kk1\":\"s\",\"kk2\":2}}",
    ptr: &any::zero(),
    out: iface_num_as_number,
    use_number: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\n true ",
    ptr: &boolean::zero(),
    out: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\t 1 ",
    ptr: &integer::zero(),
    out: 1,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\r 1.2 ",
    ptr: &float::zero(),
    out: 1.2,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\t -5 \n",
    ptr: &int16::zero(),
    out: (-5) as int16,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\t \"a\\u1234\" \n",
    ptr: &string::zero(),
    out: "a\u1234",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"Y\": 1, \"Z\": 2}",
    ptr: &T {},
    out: T { y: 1 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"Y\": 1, \"Z\": 2}",
    ptr: &T {},
    out: T { y: 1 },
    err: fmt::errorf("json: unknown field \"Z\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"alpha\": \"abc\", \"alphabet\": \"xyz\"}",
    ptr: &U {},
    out: U { alphabet: "abc" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"alpha\": \"abc\", \"alphabet\": \"xyz\"}",
    ptr: &U {},
    out: U { alphabet: "abc" },
    err: fmt::errorf("json: unknown field \"alphabet\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"alpha\": \"abc\"}",
    ptr: &U {},
    out: U { alphabet: "abc" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"alphabet\": \"xyz\"}",
    ptr: &U {},
    out: U {},
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"alphabet\": \"xyz\"}",
    ptr: &U {},
    err: fmt::errorf("json: unknown field \"alphabet\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "",
    ptr: &any::zero(),
    err: &SyntaxError { msg: err_unexpected_end.error(), offset: 0 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: " \n\r\t",
    ptr: &any::zero(),
    err: &SyntaxError { msg: err_unexpected_end.error(), offset: len64(" \n\r\t") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[2, 3",
    ptr: &any::zero(),
    err: &SyntaxError { msg: err_unexpected_end.error(), offset: len64("[2, 3") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: "{\"X\": \"foo\", \"Y\"}", err: &SyntaxError { msg: "invalid character '}' after object key", offset: len64("{\"X\": \"foo\", \"Y\"}") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: "[1, 2, 3+]", err: &SyntaxError { msg: "invalid character '+' after array element", offset: len64("[1, 2, 3+") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\":12x}",
    err: &SyntaxError { msg: "invalid character 'x' after object key:value pair", offset: len64("{\"X\":12x") },
    use_number: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"F3\": -}",
    ptr: &V {},
    err: &SyntaxError { msg: "invalid character '}' in numeric literal", offset: len64("{\"F3\": -}") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: "\x01 42", err: &SyntaxError { msg: "invalid character '\\x01' looking for beginning of value", offset: len64("\x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: " 42 \x01", err: &SyntaxError { msg: "invalid character '\\x01' after top-level value", offset: len64(" 42 \x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: "\x01 true", err: &SyntaxError { msg: "invalid character '\\x01' looking for beginning of value", offset: len64("\x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: " false \x01", err: &SyntaxError { msg: "invalid character '\\x01' after top-level value", offset: len64(" false \x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: "\x01 1.2", err: &SyntaxError { msg: "invalid character '\\x01' looking for beginning of value", offset: len64("\x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: " 3.4 \x01", err: &SyntaxError { msg: "invalid character '\\x01' after top-level value", offset: len64(" 3.4 \x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: "\x01 \"string\"", err: &SyntaxError { msg: "invalid character '\\x01' looking for beginning of value", offset: len64("\x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } { case_name: name(""), in: " \"string\" \x01", err: &SyntaxError { msg: "invalid character '\\x01' after top-level value", offset: len64(" \"string\" \x01") } }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1, 2, 3]",
    ptr: &([integer; 3])::zero(),
    out: ([integer; 3]) { 1, 2, 3 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1, 2, 3]",
    ptr: &([integer; 1])::zero(),
    out: ([integer; 1]) { 1 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1, 2, 3]",
    ptr: &([integer; 5])::zero(),
    out: ([integer; 5]) { 1, 2, 3, 0, 0 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1, 2, 3]",
    ptr: &MustNotUnmarshalJSON {},
    err: errors::new("MustNotUnmarshalJSON was used"),
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[]",
    ptr: &([any])::zero(),
    out: ([any])::with_length(0),
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "null",
    ptr: &([any])::zero(),
    out: nil as [any],
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"T\":[]}",
    ptr: &({string: any})::zero(),
    out: ({string: any}) { "T": ([any])::with_length(0) },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"T\":null}",
    ptr: &({string: any})::zero(),
    out: ({string: any}) { "T": nil as any },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: all_value_indent,
    ptr: &All {},
    out: all_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: all_value_compact,
    ptr: &All {},
    out: all_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: all_value_indent,
    ptr: &(&All)::zero(),
    out: &all_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: all_value_compact,
    ptr: &(&All)::zero(),
    out: &all_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: pall_value_indent,
    ptr: &All {},
    out: pall_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: pall_value_compact,
    ptr: &All {},
    out: pall_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: pall_value_indent,
    ptr: &(&All)::zero(),
    out: &pall_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: pall_value_compact,
    ptr: &(&All)::zero(),
    out: &pall_value,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"T\":false}",
    ptr: &Unmarshaler_inner {},
    out: umtrue,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"T\":false}",
    ptr: &(&Unmarshaler_inner)::zero(),
    out: &umtrue,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[{\"T\":false}]",
    ptr: &([Unmarshaler_inner])::zero(),
    out: umslice,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[{\"T\":false}]",
    ptr: &(&[Unmarshaler_inner])::zero(),
    out: &umslice,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"M\":{\"T\":\"x:y\"}}",
    ptr: &Ustruct {},
    out: umstruct,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"x:y\"",
    ptr: &UnmarshalerText {},
    out: umtrue_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"x:y\"",
    ptr: &(&UnmarshalerText)::zero(),
    out: &umtrue_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"x:y\"]",
    ptr: &([UnmarshalerText])::zero(),
    out: umslice_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"x:y\"]",
    ptr: &(&[UnmarshalerText])::zero(),
    out: &umslice_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"M\":\"x:y\"}",
    ptr: &UstructText {},
    out: umstruct_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"-1\":\"a\",\"0\":\"b\",\"1\":\"c\"}",
    ptr: &({integer: string})::zero(),
    out: ({integer: string}) { -1: "a", 0: "b", 1: "c" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"0\":\"a\",\"10\":\"c\",\"9\":\"b\"}",
    ptr: &({U8: string})::zero(),
    out: ({U8: string}) { 0: "a", 9: "b", 10: "c" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"-9223372036854775808\":\"min\",\"9223372036854775807\":\"max\"}",
    ptr: &({int64: string})::zero(),
    out: ({int64: string}) { math::MIN_INT64: "min", math::MAX_INT64: "max" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"18446744073709551615\":\"max\"}",
    ptr: &({uint64: string})::zero(),
    out: ({uint64: string}) { math::MAX_UINT64: "max" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"0\":false,\"10\":true}",
    ptr: &({uintptr: boolean})::zero(),
    out: ({uintptr: boolean}) { 0: false, 10: true },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"u2\":4}",
    ptr: &({U8marshal: integer})::zero(),
    out: ({U8marshal: integer}) { 2: 4 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"2\":4}",
    ptr: &({U8marshal: integer})::zero(),
    out: ({U8marshal: integer})::new(),
    err: err_missing_u8_prefix,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"abc\":\"abc\"}",
    ptr: &({integer: string})::zero(),
    out: ({integer: string})::new(),
    err: &UnmarshalTypeError { value: "number abc", type: reflect::type_for<integer>(), field: "abc", offset: len64("{\"abc\"") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"256\":\"abc\"}",
    ptr: &({uint8: string})::zero(),
    out: ({uint8: string})::new(),
    err: &UnmarshalTypeError { value: "number 256", type: reflect::type_for<uint8>(), field: "256", offset: len64("{\"256\"") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"128\":\"abc\"}",
    ptr: &({int8: string})::zero(),
    out: ({int8: string})::new(),
    err: &UnmarshalTypeError { value: "number 128", type: reflect::type_for<int8>(), field: "128", offset: len64("{\"128\"") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"-1\":\"abc\"}",
    ptr: &({uint8: string})::zero(),
    out: ({uint8: string})::new(),
    err: &UnmarshalTypeError { value: "number -1", type: reflect::type_for<uint8>(), field: "-1", offset: len64("{\"-1\"") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"F\":{\"a\":2,\"3\":4}}",
    ptr: &({string: {integer: integer}})::zero(),
    out: ({string: {integer: integer}}) { "F": { 3: 4 } },
    err: &UnmarshalTypeError {
        value: "number a",
        type: reflect::type_for<integer>(),
        field: "F.a",
        offset: len64("{\"F\":{\"a\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"F\":{\"a\":2,\"3\":4}}",
    ptr: &({string: {uint: integer}})::zero(),
    out: ({string: {uint: integer}}) { "F": { 3: 4 } },
    err: &UnmarshalTypeError { value: "number a", type: reflect::type_for<uint>(), field: "F.a", offset: len64("{\"F\":{\"a\"") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"x:y\":true}",
    ptr: &({UnmarshalerText: boolean})::zero(),
    out: ummap_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"x:y\":false,\"x:y\":true}",
    ptr: &({UnmarshalerText: boolean})::zero(),
    out: ummap_xy,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\n\t\t\t\"Level0\": 1,\n\t\t\t\"Level1b\": 2,\n\t\t\t\"Level1c\": 3,\n\t\t\t\"x\": 4,\n\t\t\t\"level1a\": 5,\n\t\t\t\"LEVEL1B\": 6,\n\t\t\t\"e\": {\n\t\t\t\t\"level1a\": 8,\n\t\t\t\t\"Level1b\": 9,\n\t\t\t\t\"Level1c\": 10,\n\t\t\t\t\"Level1d\": 11,\n\t\t\t\t\"x\": 12\n\t\t\t},\n\t\t\t\"Loop1\": 13,\n\t\t\t\"Loop2\": 14,\n\t\t\t\"X\": 15,\n\t\t\t\"Y\": 16,\n\t\t\t\"Z\": 17,\n\t\t\t\"Q\": 18\n\t\t}",
    ptr: &Top {},
    out: Top {
        level0: 1,
        Embed0: Embed0 { level1b: 2, level1c: 3 },
        Embed0a: &Embed0a { level1a: 5, level1b: 6 },
        Embed0b: &Embed0b { level1a: 8, level1b: 9, level1c: 10, level1d: 11, level1e: 12 },
        Loop: Loop { loop1: 13, loop2: 14 },
        Embed0p: Embed0p { ImagePoint: ImagePoint { x: 15, y: 16 } },
        Embed0q: Embed0q { Point: Point { z: 17 } },
        Embed: Embed { q: 18 },
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"hello\": 1}",
    ptr: &Ambig {},
    out: Ambig { first: 1 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\": 1,\"Y\":2}",
    ptr: &S5 {},
    out: S5 { S8: S8 { S9: S9 { y: 2 } } },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\": 1,\"Y\":2}",
    ptr: &S5 {},
    out: S5 { S8: S8 { S9: S9 { y: 2 } } },
    err: fmt::errorf("json: unknown field \"X\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\": 1,\"Y\":2}",
    ptr: &S10 {},
    out: S10 { S13: S13 { S8: S8 { S9: S9 { y: 2 } } } },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"X\": 1,\"Y\":2}",
    ptr: &S10 {},
    out: S10 { S13: S13 { S8: S8 { S9: S9 { y: 2 } } } },
    err: fmt::errorf("json: unknown field \"X\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"I\": 0, \"I\": null, \"J\": null}",
    ptr: &DoublePtr {},
    out: DoublePtr { i: nil, j: nil },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\xffworld\"",
    ptr: &string::zero(),
    out: "hello\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\xc2\xc2world\"",
    ptr: &string::zero(),
    out: "hello\ufffd\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\xc2\xffworld\"",
    ptr: &string::zero(),
    out: "hello\ufffd\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\\ud800world\"",
    ptr: &string::zero(),
    out: "hello\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\\ud800\\ud800world\"",
    ptr: &string::zero(),
    out: "hello\ufffd\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\\ud800\\ud800world\"",
    ptr: &string::zero(),
    out: "hello\ufffd\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"hello\xed\xa0\x80\xed\xb0\x80world\"",
    ptr: &string::zero(),
    out: "hello\ufffd\ufffd\ufffd\ufffd\ufffd\ufffdworld",
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"2009-11-10T23:00:00Z\": \"hello world\"}",
    ptr: &({time::Time: string})::zero(),
    out: ({time::Time: string}) { time::date(2009, 11, 10, 23, 0, 0, 0, time::utc): "hello world" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"2009-11-10T23:00:00Z\": \"hello world\"}",
    ptr: &({Point: string})::zero(),
    out: ({Point: string})::new(),
    err: &UnmarshalTypeError {
        value: "string",
        type: reflect::type_for<Point>(),
        field: "2009-11-10T23:00:00Z",
        offset: len64("{\"2009-11-10T23:00:00Z\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"asdf\": \"hello world\"}",
    ptr: &({Unmarshaler_inner: string})::zero(),
    out: ({Unmarshaler_inner: string})::new(),
    err: &UnmarshalTypeError {
        value: "string",
        type: reflect::type_for<Unmarshaler_inner>(),
        field: "asdf",
        offset: len64("{\"asdf\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"AQID\"",
    ptr: &([ByteWithMarshalJSON])::zero(),
    out: ([ByteWithMarshalJSON]) { 1, 2, 3 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([ByteWithMarshalJSON])::zero(),
    out: ([ByteWithMarshalJSON]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"AQID\"",
    ptr: &([ByteWithMarshalText])::zero(),
    out: ([ByteWithMarshalText]) { 1, 2, 3 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([ByteWithMarshalText])::zero(),
    out: ([ByteWithMarshalText]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"AQID\"",
    ptr: &([ByteWithPtrMarshalJSON])::zero(),
    out: ([ByteWithPtrMarshalJSON]) { 1, 2, 3 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([ByteWithPtrMarshalJSON])::zero(),
    out: ([ByteWithPtrMarshalJSON]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"AQID\"",
    ptr: &([ByteWithPtrMarshalText])::zero(),
    out: ([ByteWithPtrMarshalText]) { 1, 2, 3 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([ByteWithPtrMarshalText])::zero(),
    out: ([ByteWithPtrMarshalText]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([IntWithMarshalJSON])::zero(),
    out: ([IntWithMarshalJSON]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([IntWithMarshalText])::zero(),
    out: ([IntWithMarshalText]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([IntWithPtrMarshalJSON])::zero(),
    out: ([IntWithPtrMarshalJSON]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[\"Z01\",\"Z02\",\"Z03\"]",
    ptr: &([IntWithPtrMarshalText])::zero(),
    out: ([IntWithPtrMarshalText]) { 1, 2, 3 },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "0.000001",
    ptr: &float::zero(),
    out: 0.000001,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "1e-7",
    ptr: &float::zero(),
    out: 1e-7,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "100000000000000000000",
    ptr: &float::zero(),
    out: 100000000000000000000.0,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "1e+21",
    ptr: &float::zero(),
    out: 1e21,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "-0.000001",
    ptr: &float::zero(),
    out: -0.000001,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "-1e-7",
    ptr: &float::zero(),
    out: -1e-7,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "-100000000000000000000",
    ptr: &float::zero(),
    out: -100000000000000000000.0,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "-1e+21",
    ptr: &float::zero(),
    out: -1e21,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "999999999999999900000",
    ptr: &float::zero(),
    out: 999999999999999900000.0,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "9007199254740992",
    ptr: &float::zero(),
    out: 9007199254740992.0,
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "9007199254740993",
    ptr: &float::zero(),
    out: 9007199254740992.0,
    golden: false,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"V\": {\"F2\": \"hello\"}}",
    ptr: &VOuter {},
    err: &UnmarshalTypeError {
        value: "string",
        struct: "VOuter",
        field: "V.F2",
        type: reflect::type_for<int32>(),
        offset: len64("{\"V\": {\"F2\": \"hello\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"V\": {\"F4\": {}, \"F2\": \"hello\"}}",
    ptr: &VOuter {},
    out: VOuter { v: V { f4: &VOuter {} } },
    err: &UnmarshalTypeError {
        value: "string",
        struct: "VOuter",
        field: "V.F2",
        type: reflect::type_for<int32>(),
        offset: len64("{\"V\": {\"F4\": {}, \"F2\": \"hello\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"level1a\": \"hello\"}",
    ptr: &Top {},
    out: Top { Embed0a: &Embed0a {} },
    err: &UnmarshalTypeError {
        value: "string",
        struct: "Top",
        field: "level1a",
        type: reflect::type_for<integer>(),
        offset: len64("{\"level1a\": \"hello\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\":\"true\"}",
    ptr: &B {},
    out: B { b: true },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\":\"false\"}",
    ptr: &B {},
    out: B { b: false },
    golden: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\": \"maybe\"}",
    ptr: &B {},
    err: &UnmarshalTypeError {
        value: "string \"maybe\"",
        type: reflect::type_for<boolean>(),
        struct: "B",
        field: "B",
        offset: len64("{\"B\": \"maybe\""),
        err: strconv::err_syntax,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\": \"tru\"}",
    ptr: &B {},
    err: &UnmarshalTypeError {
        value: "string \"tru\"",
        type: reflect::type_for<boolean>(),
        struct: "B",
        field: "B",
        offset: len64("{\"B\": \"tru\""),
        err: strconv::err_syntax,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\": \"False\"}",
    ptr: &B {},
    err: &UnmarshalTypeError {
        value: "string \"False\"",
        type: reflect::type_for<boolean>(),
        struct: "B",
        field: "B",
        offset: len64("{\"B\": \"False\""),
        err: strconv::err_syntax,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\": \"null\"}",
    ptr: &B {},
    out: B { b: false },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\": \"nul\"}",
    ptr: &B {},
    err: &UnmarshalTypeError {
        value: "string \"nul\"",
        type: reflect::type_for<boolean>(),
        struct: "B",
        field: "B",
        offset: len64("{\"B\": \"nul\""),
        err: strconv::err_syntax,
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"B\": [2, 3]}",
    ptr: &B {},
    err: &UnmarshalTypeError {
        value: "array",
        type: reflect::type_for<boolean>(),
        struct: "B",
        field: "B",
        offset: len64("{\"B\": ["),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\n\t\t\t\"Level0\": 1,\n\t\t\t\"Level1b\": 2,\n\t\t\t\"Level1c\": 3,\n\t\t\t\"x\": 4,\n\t\t\t\"level1a\": 5,\n\t\t\t\"LEVEL1B\": 6,\n\t\t\t\"e\": {\n\t\t\t\t\"level1a\": 8,\n\t\t\t\t\"Level1b\": 9,\n\t\t\t\t\"Level1c\": 10,\n\t\t\t\t\"Level1d\": 11,\n\t\t\t\t\"x\": 12\n\t\t\t},\n\t\t\t\"Loop1\": 13,\n\t\t\t\"Loop2\": 14,\n\t\t\t\"X\": 15,\n\t\t\t\"Y\": 16,\n\t\t\t\"Z\": 17,\n\t\t\t\"Q\": 18,\n\t\t\t\"extra\": true\n\t\t}",
    ptr: &Top {},
    out: Top {
        level0: 1,
        Embed0: Embed0 { level1b: 2, level1c: 3 },
        Embed0a: &Embed0a { level1a: 5, level1b: 6 },
        Embed0b: &Embed0b { level1a: 8, level1b: 9, level1c: 10, level1d: 11, level1e: 12 },
        Loop: Loop { loop1: 13, loop2: 14, Loop: nil },
        Embed0p: Embed0p { ImagePoint: ImagePoint { x: 15, y: 16 } },
        Embed0q: Embed0q { Point: Point { z: 17 } },
        Embed: Embed { q: 18 },
    },
    err: fmt::errorf("json: unknown field \"extra\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\n\t\t\t\"Level0\": 1,\n\t\t\t\"Level1b\": 2,\n\t\t\t\"Level1c\": 3,\n\t\t\t\"x\": 4,\n\t\t\t\"level1a\": 5,\n\t\t\t\"LEVEL1B\": 6,\n\t\t\t\"e\": {\n\t\t\t\t\"level1a\": 8,\n\t\t\t\t\"Level1b\": 9,\n\t\t\t\t\"Level1c\": 10,\n\t\t\t\t\"Level1d\": 11,\n\t\t\t\t\"x\": 12,\n\t\t\t\t\"extra\": null\n\t\t\t},\n\t\t\t\"Loop1\": 13,\n\t\t\t\"Loop2\": 14,\n\t\t\t\"X\": 15,\n\t\t\t\"Y\": 16,\n\t\t\t\"Z\": 17,\n\t\t\t\"Q\": 18\n\t\t}",
    ptr: &Top {},
    out: Top {
        level0: 1,
        Embed0: Embed0 { level1b: 2, level1c: 3 },
        Embed0a: &Embed0a { level1a: 5, level1b: 6 },
        Embed0b: &Embed0b { level1a: 8, level1b: 9, level1c: 10, level1d: 11, level1e: 12 },
        Loop: Loop { loop1: 13, loop2: 14, Loop: nil },
        Embed0p: Embed0p { ImagePoint: ImagePoint { x: 15, y: 16 } },
        Embed0q: Embed0q { Point: Point { z: 17 } },
        Embed: Embed { q: 18 },
    },
    err: fmt::errorf("json: unknown field \"extra\""),
    disallow_unknown_fields: true,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"data\":{\"test1\": \"bob\", \"test2\": 123}}",
    ptr: &MapStringToStringData {},
    out: MapStringToStringData { data: { "test1": "bob", "test2": "" } },
    err: &UnmarshalTypeError {
        value: "number",
        type: reflect::type_for<string>(),
        offset: len64("{\"data\":{\"test1\": \"bob\", \"test2\": 123"),
        struct: "MapStringToStringData",
        field: "data.test2",
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"data\":{\"test1\": 123, \"test2\": \"bob\"}}",
    ptr: &MapStringToStringData {},
    out: MapStringToStringData { data: { "test1": "", "test2": "bob" } },
    err: &UnmarshalTypeError {
        value: "number",
        type: reflect::type_for<string>(),
        offset: len64("{\"data\":{\"test1\": 123"),
        struct: "MapStringToStringData",
        field: "data.test1",
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1, 2, 3]",
    ptr: &MustNotUnmarshalText {},
    err: &UnmarshalTypeError {
        value: "array",
        type: reflect::type_for<MustNotUnmarshalText>(),
        offset: len64("["),
        err: errors::new("JSON value must be string type"),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"foo\": \"bar\"}",
    ptr: &MustNotUnmarshalText {},
    err: &UnmarshalTypeError {
        value: "object",
        type: reflect::type_for<MustNotUnmarshalText>(),
        offset: len64("{"),
        err: errors::new("JSON value must be string type"),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"PP\": {\"T\": {\"Y\": \"bad-type\"}}}",
    ptr: &P {},
    err: &UnmarshalTypeError {
        value: "string",
        struct: "P",
        field: "PP.T.Y",
        type: reflect::type_for<integer>(),
        offset: len64("{\"PP\": {\"T\": {\"Y\": \"bad-type\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"Ts\": [{\"Y\": 1}, {\"Y\": 2}, {\"Y\": \"bad-type\"}]}",
    ptr: &PP {},
    out: PP { ts: [T { y: 1 }, T { y: 2 }, T { y: 0 }] },
    err: &UnmarshalTypeError {
        value: "string",
        struct: "PP",
        field: "Ts.2.Y",
        type: reflect::type_for<integer>(),
        offset: len64("{\"Ts\": [{\"Y\": 1}, {\"Y\": 2}, {\"Y\": \"bad-type\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "invalid",
    ptr: &Number::zero(),
    err: &SyntaxError { msg: "invalid character 'i' looking for beginning of value", offset: len64("i") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"invalid\"",
    ptr: &Number::zero(),
    err: &UnmarshalTypeError { value: "string \"invalid\"", type: reflect::type_for<Number>(), err: strconv::err_syntax },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"A\":\"invalid\"}",
    ptr: &struct { export a: Number `json:"A"` } {},
    err: &UnmarshalTypeError { value: "string \"invalid\"", type: reflect::type_for<Number>(), err: strconv::err_syntax },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"A\":\"invalid\"}",
    ptr: &struct { export a: Number `json:"A,string"` } {},
    err: &UnmarshalTypeError { value: "string \"invalid\"", type: reflect::type_for<Number>(), err: strconv::err_syntax },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"A\":\"invalid\"}",
    ptr: &({string: Number})::zero(),
    out: ({string: Number}) { "A": "" },
    err: &UnmarshalTypeError { value: "string \"invalid\"", type: reflect::type_for<Number>(), err: strconv::err_syntax },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "5",
    ptr: &Number::zero(),
    out: "5" as Number,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "\"5\"",
    ptr: &Number::zero(),
    out: "5" as Number,
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"N\":5}",
    ptr: &struct { export n: Number `json:"N"` } {},
    out: struct { export n: Number `json:"N"` } { n: "5" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"N\":\"5\"}",
    ptr: &struct { export n: Number `json:"N"` } {},
    out: struct { export n: Number `json:"N"` } { n: "5" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"N\":5}",
    ptr: &struct { export n: Number `json:"N,string"` } {},
    err: &UnmarshalTypeError { value: "number", type: reflect::type_for<Number>() },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "{\"N\":\"5\"}",
    ptr: &struct { export n: Number `json:"N,string"` } {},
    out: struct { export n: Number `json:"N,string"` } { n: "5" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1,2,true,4,5}",
    ptr: &([integer])::zero(),
    err: &SyntaxError { msg: "invalid character '}' after array element", offset: len64("[1,2,true,4,5}") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name(""),
    in: "[1,2,true,4,5]",
    ptr: &([integer])::zero(),
    out: ([integer]) { 1, 2, 0, 4, 5 },
    err: &UnmarshalTypeError { value: "bool", type: reflect::type_for<integer>(), field: "2", offset: len64("[1,2,true") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("DashComma"),
    in: "{\"-\":\"hello\"}",
    ptr: &struct { export f: string `json:"-,"` } {},
    out: struct { export f: string `json:"-,"` } { f: "hello" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("DashCommaOmitEmpty"),
    in: "{\"-\":\"hello\"}",
    ptr: &struct { export f: string `json:"-,omitempty"` } {},
    out: struct { export f: string `json:"-,omitempty"` } { f: "hello" },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("ErrorForNestedUnamed"),
    in: "{\"F\":{\"V\":\"s\"}}",
    ptr: &NestedUnamed {},
    out: NestedUnamed {},
    err: &UnmarshalTypeError {
        value: "string",
        type: reflect::type_for<integer>(),
        offset: len64("{\"F\":{\"V\":\"s\""),
        struct: "NestedUnamed",
        field: "F.V",
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("ErrorInterface"),
    in: "1",
    ptr: &Error::zero(),
    out: nil as Error,
    err: &UnmarshalTypeError { value: "number", type: reflect::type_for<Error>(), offset: len64("") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("ErrorChan"),
    in: "1",
    ptr: &Channel<integer>::zero(),
    out: nil as Channel<integer>,
    err: &UnmarshalTypeError { value: "number", type: reflect::type_for<Channel<integer>>(), offset: len64("1") },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedInt/GoSyntax"),
    in: "{\"X\": \"-0000123\"}",
    ptr: &struct { export x: int64 `json:"X,string"` } {},
    out: struct { export x: int64 `json:"X,string"` } { x: -123 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedInt/Invalid"),
    in: "{\"X\": \"123 \"}",
    ptr: &struct { export x: int64 `json:"X,string"` } {},
    err: &UnmarshalTypeError {
        value: "number 123 ",
        type: reflect::type_for<int64>(),
        field: "X",
        offset: len64("{\"X\": \"123 \""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedUint/GoSyntax"),
    in: "{\"X\": \"0000123\"}",
    ptr: &struct { export x: uint64 `json:"X,string"` } {},
    out: struct { export x: uint64 `json:"X,string"` } { x: 123 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedUint/Invalid"),
    in: "{\"X\": \"0x123\"}",
    ptr: &struct { export x: uint64 `json:"X,string"` } {},
    err: &UnmarshalTypeError {
        value: "number 0x123",
        type: reflect::type_for<uint64>(),
        field: "X",
        offset: len64("{\"X\": \"0x123\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedFloat/GoSyntax"),
    in: "{\"X\": \"0x1_4p-2\"}",
    ptr: &struct { export x: float `json:"X,string"` } {},
    out: struct { export x: float `json:"X,string"` } { x: 0x1_4p-2 },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedFloat/Invalid"),
    in: "{\"X\": \"1.5e1_\"}",
    ptr: &struct { export x: float `json:"X,string"` } {},
    err: &UnmarshalTypeError {
        value: "number 1.5e1_",
        type: reflect::type_for<float>(),
        field: "X",
        offset: len64("{\"X\": \"1.5e1_\""),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("UnsupportedTypes"),
    in: "{\"A\":null,\"B\":[1,2,3],\"C\":321,\"D\":\"X\"}",
    ptr: &struct { export a: Channel<integer> `json:"A"`, export b: complex64 `json:"B"`, export c: integer `json:"C"`, export d: () -> unit `json:"D"` } {},
    out: struct { export a: Channel<integer> `json:"A"`, export b: complex64 `json:"B"`, export c: integer `json:"C"`, export d: () -> unit `json:"D"` } { c: 321 },
    err: &UnmarshalTypeError {
        value: "array",
        type: reflect::type_for<complex64>(),
        field: "B",
        offset: len64("{\"A\":null,\"B\":["),
    },
}, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error, use_number: boolean, golden: boolean, disallow_unknown_fields: boolean } {
    case_name: name("QuotedNull"),
    in: "{\"A\":\"null\", \"B\":\"null\", \"C\":\"null\", \"D\":\"null\"}",
    ptr: &struct { export a: string `json:"A,string"`, export b: integer `json:"B,string"`, export c: float `json:"C,string"`, export d: boolean `json:"D,string"` } {},
    out: struct { export a: string `json:"A,string"`, export b: integer `json:"B,string"`, export c: float `json:"C,string"`, export d: boolean `json:"D,string"` } {},
}]

export function test_marshal(mutable t: &testing::T) {
    let (mutable b, mutable err) = marshal(all_value)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    if b as string != all_value_compact {
        t.errorf("Marshal:")
        diff(t, b, all_value_compact as [byte])
        return
    }
    (b, err) = marshal(pall_value)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    if b as string != pall_value_compact {
        t.errorf("Marshal:")
        diff(t, b, pall_value_compact as [byte])
        return
    }
}

export function test_marshal_invalid_utf8(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, want: string }] = [
        struct { export case_name: CaseName, in: string, want: string } { case_name: name(""), in: "hello\xffworld", want: "\"hello\ufffdworld\"" },
        struct { export case_name: CaseName, in: string, want: string } { case_name: name(""), in: "", want: "\"\"" },
        struct { export case_name: CaseName, in: string, want: string } { case_name: name(""), in: "\xff", want: "\"\ufffd\"" },
        struct { export case_name: CaseName, in: string, want: string } { case_name: name(""), in: "\xff\xff", want: "\"\ufffd\ufffd\"" },
        struct { export case_name: CaseName, in: string, want: string } { case_name: name(""), in: "a\xffb", want: "\"a\ufffdb\"" },
        struct { export case_name: CaseName, in: string, want: string } { case_name: name(""), in: "\xe6\x97\xa5\xe6\x9c\xac\xff\xaa\x9e", want: "\"日本\ufffd\ufffd\ufffd\"" }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (got, err) = marshal(tt.in)
            if got as string != tt.want or err != nil {
                t.errorf("%s: Marshal(%q):\n\tgot:  (%q, %v)\n\twant: (%q, nil)", tt.case_name.where, tt.in, got, err, tt.want)
            }
        })
    }
}

export function test_marshal_number_zero_val(mutable t: &testing::T) {
    let n: Number = ""
    let (out, err) = marshal(n)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let got = out as string
    if got != "0" {
        t.fatalf("Marshal: got %s, want 0", got)
    }
}

export function test_marshal_embeds(mutable t: &testing::T) {
    let top = &Top {
        level0: 1,
        Embed0: Embed0 { level1b: 2, level1c: 3 },
        Embed0a: &Embed0a { level1a: 5, level1b: 6 },
        Embed0b: &Embed0b { level1a: 8, level1b: 9, level1c: 10, level1d: 11, level1e: 12 },
        Loop: Loop { loop1: 13, loop2: 14 },
        Embed0p: Embed0p { ImagePoint: ImagePoint { x: 15, y: 16 } },
        Embed0q: Embed0q { Point: Point { z: 17 } },
        Embed: Embed { q: 18 },
    }
    let (got, err) = marshal(top)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let want = "{\"Level0\":1,\"Level1b\":2,\"Level1c\":3,\"level1a\":5,\"LEVEL1B\":6,\"e\":{\"level1a\":8,\"Level1b\":9,\"Level1c\":10,\"Level1d\":11,\"x\":12},\"Loop1\":13,\"Loop2\":14,\"X\":15,\"Y\":16,\"Z\":17,\"Q\":18}"
    if got as string != want {
        t.errorf("Marshal:\n\tgot:  %s\n\twant: %s", got, want)
    }
}

function equal_error(a: Error, b: Error) -> boolean {
    let is_json_error = function(err: Error) -> boolean {
        when err is {
            &InvalidUTF8Error | &InvalidUnmarshalError | &MarshalerError | &SyntaxError | &UnmarshalFieldError | &UnmarshalTypeError | &UnsupportedTypeError | &UnsupportedValueError => {
                return true
            }
        }
        return false
    }
    if a == nil or b == nil {
        return a == nil and b == nil
    }
    if is_json_error(a) or is_json_error(b) {
        return reflect::deep_equal(a, b)
    }
    return a.error() == b.error()
}

export function test_unmarshal(mutable t: &testing::T) {
    for tt in unmarshal_tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let in = tt.in as [byte]
            {
                let err = check_valid(in)
                if err != nil {
                    if not equal_error(err, tt.err) {
                        t.fatalf("%s: checkValid error:\n\tgot  %#v\n\twant %#v", tt.case_name.where, err, tt.err)
                    }
                }
            }
            if tt.ptr == nil {
                return
            }
            let mutable typ = reflect::type_of(tt.ptr)
            if typ.kind() != reflect::POINTER {
                t.fatalf("%s: unmarshalTest.ptr %T is not a pointer type", tt.case_name.where, tt.ptr)
            }
            typ = typ.elem()
            let v = reflect::new(typ)
            if not reflect::deep_equal(tt.ptr, v.interface()) {
                t.fatalf("%s: unmarshalTest.ptr %#v is not a pointer to a zero value", tt.case_name.where, tt.ptr)
            }
            let mutable dec = new_decoder(bytes::new_reader(in))
            if tt.use_number {
                dec.use_number()
            }
            if tt.disallow_unknown_fields {
                dec.disallow_unknown_fields()
            }
            if tt.err != nil and strings::contains(tt.err.error(), err_unexpected_end.error()) {
                if strings::trim_space(tt.in) == "" {
                    tt.err = io::eof
                } else {
                    tt.err = io::err_unexpected_eof
                }
            }
            {
                let err = dec.decode(v.interface())
                if not equal_error(err, tt.err) {
                    t.fatalf("%s: Decode error:\n\tgot:  %v\n\twant: %v\n\n\tgot:  %#v\n\twant: %#v", tt.case_name.where, err, tt.err, err, tt.err)
                } else if err != nil and tt.out == nil {
                    tt.out = reflect::zero(v.elem().type()).interface()
                }
            }
            {
                let got = v.elem().interface()
                if not reflect::deep_equal(got, tt.out) {
                    let (got_json, _) = marshal(got)
                    let (want_json, _) = marshal(tt.out)
                    t.fatalf("%s: Decode:\n\tgot:  %#+v\n\twant: %#+v\n\n\tgotJSON:  %s\n\twantJSON: %s", tt.case_name.where, got, tt.out, got_json, want_json)
                }
            }
            if tt.err == nil {
                let (enc, err) = marshal(v.interface())
                if err != nil {
                    t.fatalf("%s: Marshal error after roundtrip: %v", tt.case_name.where, err)
                }
                if tt.golden and not bytes::equal(enc, in) {
                    t.errorf("%s: Marshal:\n\tgot:  %s\n\twant: %s", tt.case_name.where, enc, in)
                }
                let vv = reflect::new(reflect::type_of(tt.ptr).elem())
                dec = new_decoder(bytes::new_reader(enc))
                if tt.use_number {
                    dec.use_number()
                }
                {
                    let err = dec.decode(vv.interface())
                    if err != nil {
                        t.fatalf("%s: Decode(%#q) error after roundtrip: %v", tt.case_name.where, enc, err)
                    }
                }
                if not reflect::deep_equal(v.elem().interface(), vv.elem().interface()) {
                    t.fatalf("%s: Decode:\n\tgot:  %#+v\n\twant: %#+v\n\n\tgotJSON:  %s\n\twantJSON: %s", tt.case_name.where, v.elem().interface(), vv.elem().interface(), strip_whitespace(enc as string), strip_whitespace(in as string))
                }
            }
        })
    }
}

export function test_unmarshal_marshal(mutable t: &testing::T) {
    init_big()
    let mutable v: any = nil
    {
        let err = unmarshal(json_big, &v)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    let (b, err) = marshal(v)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    if not bytes::equal(json_big, b) {
        t.errorf("Marshal:")
        diff(t, b, json_big)
        return
    }
}

// Independent of Decode, basic coverage of the accessors in Number
export function test_number_accessors(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, i: int64, int_err: string, f: float, float_err: string }] = [struct { export case_name: CaseName, in: string, i: int64, int_err: string, f: float, float_err: string } {
        case_name: name(""),
        in: "-1.23e1",
        int_err: "strconv.ParseInt: parsing \"-1.23e1\": invalid syntax",
        f: -1.23e1,
    }, struct { export case_name: CaseName, in: string, i: int64, int_err: string, f: float, float_err: string } {
        case_name: name(""),
        in: "-12",
        i: -12,
        f: -12.0,
    }, struct { export case_name: CaseName, in: string, i: int64, int_err: string, f: float, float_err: string } {
        case_name: name(""),
        in: "1e1000",
        int_err: "strconv.ParseInt: parsing \"1e1000\": invalid syntax",
        float_err: "strconv.ParseFloat: parsing \"1e1000\": value out of range",
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let n = tt.in as Number
            {
                let got = n.string()
                if got != tt.in {
                    t.errorf("%s: Number(%q).String() = %s, want %s", tt.case_name.where, tt.in, got, tt.in)
                }
            }
            {
                let (i, err) = n.int64()
                if err == nil and tt.int_err == "" and i != tt.i {
                    t.errorf("%s: Number(%q).Int64() = %d, want %d", tt.case_name.where, tt.in, i, tt.i)
                } else if (err == nil and tt.int_err != "") or (err != nil and err.error() != tt.int_err) {
                    t.errorf("%s: Number(%q).Int64() error:\n\tgot:  %v\n\twant: %v", tt.case_name.where, tt.in, err, tt.int_err)
                }
            }
            {
                let (f, err) = n.float64()
                if err == nil and tt.float_err == "" and f != tt.f {
                    t.errorf("%s: Number(%q).Float64() = %g, want %g", tt.case_name.where, tt.in, f, tt.f)
                } else if (err == nil and tt.float_err != "") or (err != nil and err.error() != tt.float_err) {
                    t.errorf("%s: Number(%q).Float64() error:\n\tgot  %v\n\twant: %v", tt.case_name.where, tt.in, err, tt.float_err)
                }
            }
        })
    }
}

export function test_large_byte_slice(mutable t: &testing::T) {
    let mutable s0 = ([byte])::with_length(2000)
    for i in 0..<s0.length() {
        s0[i] = i as byte
    }
    let (b, err) = marshal(s0)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let mutable s1: [byte] = nil
    {
        let err = unmarshal(b, &s1)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    if not bytes::equal(s0, s1) {
        t.errorf("Marshal:")
        diff(t, s0, s1)
    }
}

export struct Xint {
    export x: integer `json:"X"`,
}

export function test_unmarshal_interface(mutable t: &testing::T) {
    let mutable xint = Xint {}
    let mutable i: any = &xint
    {
        let err = unmarshal("{\"X\":1}" as [byte], &i)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    if xint.x != 1 {
        t.fatalf("xint.X = %d, want 1", xint.x)
    }
}

export function test_unmarshal_ptr_ptr(mutable t: &testing::T) {
    let mutable xint = Xint {}
    let mutable pxint = &xint
    {
        let err = unmarshal("{\"X\":1}" as [byte], &pxint)
        if err != nil {
            t.fatalf("Unmarshal: %v", err)
        }
    }
    if xint.x != 1 {
        t.fatalf("xint.X = %d, want 1", xint.x)
    }
}

export function test_escape(mutable t: &testing::T) {
    const INPUT = "\"foobar\"<html>" + " [\u2028 \u2029]"
    const WANT = "\"\\\"foobar\\\"\\u003chtml\\u003e [\\u2028 \\u2029]\""
    let (got, err) = marshal(INPUT)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    if got as string != WANT {
        t.errorf("Marshal(%#q):\n\tgot:  %s\n\twant: %s", INPUT, got, WANT)
    }
}

// If people misuse the ,string modifier, the error message should be
// helpful, telling the user that they're doing it wrong.
export function test_error_message_from_misused_string(mutable t: &testing::T) {
    // WrongString is a struct that's misusing the ,string modifier.
    struct WrongString {
        export message: string `json:"result,string"`,
    }
    let tests: [struct { export case_name: CaseName, in: string, err: string }] = [
        struct { export case_name: CaseName, in: string, err: string } { case_name: name(""), in: "{\"result\":\"x\"}", err: "json: cannot unmarshal string into Go struct field WrongString.result of type string: invalid character 'x' looking for beginning of object key string" },
        struct { export case_name: CaseName, in: string, err: string } { case_name: name(""), in: "{\"result\":\"foo\"}", err: "json: cannot unmarshal string into Go struct field WrongString.result of type string: invalid character 'f' looking for beginning of object key string" },
        struct { export case_name: CaseName, in: string, err: string } { case_name: name(""), in: "{\"result\":\"123\"}", err: "json: cannot unmarshal string into Go struct field WrongString.result of type string: invalid character '1' looking for beginning of object key string" },
        struct { export case_name: CaseName, in: string, err: string } { case_name: name(""), in: "{\"result\":123}", err: "json: cannot unmarshal number into Go struct field WrongString.result of type string" },
        struct { export case_name: CaseName, in: string, err: string } { case_name: name(""), in: "{\"result\":\"\\\"\"}", err: "json: cannot unmarshal string into Go struct field WrongString.result of type string: unexpected end of JSON input" },
        struct { export case_name: CaseName, in: string, err: string } { case_name: name(""), in: "{\"result\":\"\\\"foo\"}", err: "json: cannot unmarshal string into Go struct field WrongString.result of type string: unexpected end of JSON input" }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let r = strings::new_reader(tt.in)
            let mutable s = WrongString {}
            let err = new_decoder(r).decode(&s)
            let got = fmt::sprintf("%v", err)
            if got != tt.err {
                t.errorf("%s: Decode error:\n\tgot:  %s\n\twant: %s", tt.case_name.where, got, tt.err)
            }
        })
    }
}

export struct All {
    export bool: boolean `json:"Bool"`,
    export int: integer `json:"Int"`,
    export int8: int8 `json:"Int8"`,
    export int16: int16 `json:"Int16"`,
    export int32: int32 `json:"Int32"`,
    export int64: int64 `json:"Int64"`,
    export uint: uint `json:"Uint"`,
    export uint8: uint8 `json:"Uint8"`,
    export uint16: uint16 `json:"Uint16"`,
    export uint32: uint32 `json:"Uint32"`,
    export uint64: uint64 `json:"Uint64"`,
    export uintptr: uintptr `json:"Uintptr"`,
    export float32: float32 `json:"Float32"`,
    export float64: float `json:"Float64"`,
    export foo: string `json:"bar"`,
    export foo2: string `json:"bar2,dummyopt"`,
    export int_str: int64 `json:"IntStr,string"`,
    export uintptr_str: uintptr `json:"UintptrStr,string"`,
    export p_bool: &boolean `json:"PBool"`,
    export p_int: &integer `json:"PInt"`,
    export p_int8: &int8 `json:"PInt8"`,
    export p_int16: &int16 `json:"PInt16"`,
    export p_int32: &int32 `json:"PInt32"`,
    export p_int64: &int64 `json:"PInt64"`,
    export p_uint: &uint `json:"PUint"`,
    export p_uint8: &uint8 `json:"PUint8"`,
    export p_uint16: &uint16 `json:"PUint16"`,
    export p_uint32: &uint32 `json:"PUint32"`,
    export p_uint64: &uint64 `json:"PUint64"`,
    export p_uintptr: &uintptr `json:"PUintptr"`,
    export p_float32: &float32 `json:"PFloat32"`,
    export p_float64: &float `json:"PFloat64"`,
    export string: string `json:"String"`,
    export p_string: &string `json:"PString"`,
    export map: {string: Small} `json:"Map"`,
    export map_p: {string: &Small} `json:"MapP"`,
    export p_map: &{string: Small} `json:"PMap"`,
    export p_map_p: &{string: &Small} `json:"PMapP"`,
    export empty_map: {string: Small} `json:"EmptyMap"`,
    export nil_map: {string: Small} `json:"NilMap"`,
    export slice: [Small] `json:"Slice"`,
    export slice_p: [&Small] `json:"SliceP"`,
    export p_slice: &[Small] `json:"PSlice"`,
    export p_slice_p: &[&Small] `json:"PSliceP"`,
    export empty_slice: [Small] `json:"EmptySlice"`,
    export nil_slice: [Small] `json:"NilSlice"`,
    export string_slice: [string] `json:"StringSlice"`,
    export byte_slice: [byte] `json:"ByteSlice"`,
    export small: Small `json:"Small"`,
    export p_small: &Small `json:"PSmall"`,
    export pp_small: &&Small `json:"PPSmall"`,
    export interface: any `json:"Interface"`,
    export p_interface: &any `json:"PInterface"`,
    export invalid_embed: integer `json:"InvalidEmbed,embed"`,
    unexported: integer `json:"unexported"`,
}

export struct Small {
    export tag: string `json:"Tag"`,
}

let mutable all_value = All {
    bool: true,
    int: 2,
    int8: 3,
    int16: 4,
    int32: 5,
    int64: 6,
    uint: 7,
    uint8: 8,
    uint16: 9,
    uint32: 10,
    uint64: 11,
    uintptr: 12,
    float32: 14.1,
    float64: 15.1,
    foo: "foo",
    foo2: "foo2",
    int_str: 42,
    uintptr_str: 44,
    string: "16",
    map: { "17": Small { tag: "tag17" }, "18": Small { tag: "tag18" } },
    map_p: { "19": &Small { tag: "tag19" }, "20": nil },
    empty_map: ({string: Small})::new(),
    slice: [Small { tag: "tag20" }, Small { tag: "tag21" }],
    slice_p: [&Small { tag: "tag22" }, nil, &Small { tag: "tag23" }],
    empty_slice: ([Small])::with_length(0),
    string_slice: ["str24", "str25", "str26"],
    byte_slice: [27, 28, 29],
    small: Small { tag: "tag30" },
    p_small: &Small { tag: "tag31" },
    interface: 5.2,
    invalid_embed: 123,
}

let mutable pall_value = All {
    p_bool: &all_value.bool,
    p_int: &all_value.int,
    p_int8: &all_value.int8,
    p_int16: &all_value.int16,
    p_int32: &all_value.int32,
    p_int64: &all_value.int64,
    p_uint: &all_value.uint,
    p_uint8: &all_value.uint8,
    p_uint16: &all_value.uint16,
    p_uint32: &all_value.uint32,
    p_uint64: &all_value.uint64,
    p_uintptr: &all_value.uintptr,
    p_float32: &all_value.float32,
    p_float64: &all_value.float64,
    p_string: &all_value.string,
    p_map: &all_value.map,
    p_map_p: &all_value.map_p,
    p_slice: &all_value.slice,
    p_slice_p: &all_value.slice_p,
    pp_small: &all_value.p_small,
    p_interface: &all_value.interface,
}

let all_value_indent = "{\n\t\"Bool\": true,\n\t\"Int\": 2,\n\t\"Int8\": 3,\n\t\"Int16\": 4,\n\t\"Int32\": 5,\n\t\"Int64\": 6,\n\t\"Uint\": 7,\n\t\"Uint8\": 8,\n\t\"Uint16\": 9,\n\t\"Uint32\": 10,\n\t\"Uint64\": 11,\n\t\"Uintptr\": 12,\n\t\"Float32\": 14.1,\n\t\"Float64\": 15.1,\n\t\"bar\": \"foo\",\n\t\"bar2\": \"foo2\",\n\t\"IntStr\": \"42\",\n\t\"UintptrStr\": \"44\",\n\t\"PBool\": null,\n\t\"PInt\": null,\n\t\"PInt8\": null,\n\t\"PInt16\": null,\n\t\"PInt32\": null,\n\t\"PInt64\": null,\n\t\"PUint\": null,\n\t\"PUint8\": null,\n\t\"PUint16\": null,\n\t\"PUint32\": null,\n\t\"PUint64\": null,\n\t\"PUintptr\": null,\n\t\"PFloat32\": null,\n\t\"PFloat64\": null,\n\t\"String\": \"16\",\n\t\"PString\": null,\n\t\"Map\": {\n\t\t\"17\": {\n\t\t\t\"Tag\": \"tag17\"\n\t\t},\n\t\t\"18\": {\n\t\t\t\"Tag\": \"tag18\"\n\t\t}\n\t},\n\t\"MapP\": {\n\t\t\"19\": {\n\t\t\t\"Tag\": \"tag19\"\n\t\t},\n\t\t\"20\": null\n\t},\n\t\"PMap\": null,\n\t\"PMapP\": null,\n\t\"EmptyMap\": {},\n\t\"NilMap\": null,\n\t\"Slice\": [\n\t\t{\n\t\t\t\"Tag\": \"tag20\"\n\t\t},\n\t\t{\n\t\t\t\"Tag\": \"tag21\"\n\t\t}\n\t],\n\t\"SliceP\": [\n\t\t{\n\t\t\t\"Tag\": \"tag22\"\n\t\t},\n\t\tnull,\n\t\t{\n\t\t\t\"Tag\": \"tag23\"\n\t\t}\n\t],\n\t\"PSlice\": null,\n\t\"PSliceP\": null,\n\t\"EmptySlice\": [],\n\t\"NilSlice\": null,\n\t\"StringSlice\": [\n\t\t\"str24\",\n\t\t\"str25\",\n\t\t\"str26\"\n\t],\n\t\"ByteSlice\": \"Gxwd\",\n\t\"Small\": {\n\t\t\"Tag\": \"tag30\"\n\t},\n\t\"PSmall\": {\n\t\t\"Tag\": \"tag31\"\n\t},\n\t\"PPSmall\": null,\n\t\"Interface\": 5.2,\n\t\"PInterface\": null,\n\t\"InvalidEmbed\": 123\n}"

let all_value_compact = strip_whitespace(all_value_indent)

let pall_value_indent = "{\n\t\"Bool\": false,\n\t\"Int\": 0,\n\t\"Int8\": 0,\n\t\"Int16\": 0,\n\t\"Int32\": 0,\n\t\"Int64\": 0,\n\t\"Uint\": 0,\n\t\"Uint8\": 0,\n\t\"Uint16\": 0,\n\t\"Uint32\": 0,\n\t\"Uint64\": 0,\n\t\"Uintptr\": 0,\n\t\"Float32\": 0,\n\t\"Float64\": 0,\n\t\"bar\": \"\",\n\t\"bar2\": \"\",\n        \"IntStr\": \"0\",\n\t\"UintptrStr\": \"0\",\n\t\"PBool\": true,\n\t\"PInt\": 2,\n\t\"PInt8\": 3,\n\t\"PInt16\": 4,\n\t\"PInt32\": 5,\n\t\"PInt64\": 6,\n\t\"PUint\": 7,\n\t\"PUint8\": 8,\n\t\"PUint16\": 9,\n\t\"PUint32\": 10,\n\t\"PUint64\": 11,\n\t\"PUintptr\": 12,\n\t\"PFloat32\": 14.1,\n\t\"PFloat64\": 15.1,\n\t\"String\": \"\",\n\t\"PString\": \"16\",\n\t\"Map\": null,\n\t\"MapP\": null,\n\t\"PMap\": {\n\t\t\"17\": {\n\t\t\t\"Tag\": \"tag17\"\n\t\t},\n\t\t\"18\": {\n\t\t\t\"Tag\": \"tag18\"\n\t\t}\n\t},\n\t\"PMapP\": {\n\t\t\"19\": {\n\t\t\t\"Tag\": \"tag19\"\n\t\t},\n\t\t\"20\": null\n\t},\n\t\"EmptyMap\": null,\n\t\"NilMap\": null,\n\t\"Slice\": null,\n\t\"SliceP\": null,\n\t\"PSlice\": [\n\t\t{\n\t\t\t\"Tag\": \"tag20\"\n\t\t},\n\t\t{\n\t\t\t\"Tag\": \"tag21\"\n\t\t}\n\t],\n\t\"PSliceP\": [\n\t\t{\n\t\t\t\"Tag\": \"tag22\"\n\t\t},\n\t\tnull,\n\t\t{\n\t\t\t\"Tag\": \"tag23\"\n\t\t}\n\t],\n\t\"EmptySlice\": null,\n\t\"NilSlice\": null,\n\t\"StringSlice\": null,\n\t\"ByteSlice\": null,\n\t\"Small\": {\n\t\t\"Tag\": \"\"\n\t},\n\t\"PSmall\": null,\n\t\"PPSmall\": {\n\t\t\"Tag\": \"tag31\"\n\t},\n\t\"Interface\": null,\n\t\"PInterface\": 5.2,\n\t\"InvalidEmbed\": 0\n}"

let pall_value_compact = strip_whitespace(pall_value_indent)

export function test_ref_unmarshal(mutable t: &testing::T) {
    struct S {
        export r0: Ref `json:"R0"`,
        export r1: &Ref `json:"R1"`,
        export r2: RefText `json:"R2"`,
        export r3: &RefText `json:"R3"`,
    }
    let mutable want = S { r0: 12, r1: &Ref::zero(), r2: 13, r3: &RefText::zero() }
    *want.r1 = 12
    *want.r3 = 13
    let mutable got = S {}
    {
        let err = unmarshal("{\"R0\":\"ref\",\"R1\":\"ref\",\"R2\":\"ref\",\"R3\":\"ref\"}" as [byte], &got)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    if not reflect::deep_equal(got, want) {
        t.errorf("Unmarsha:\n\tgot:  %+v\n\twant: %+v", got, want)
    }
}

// Test that the empty string doesn't panic decoding when ,string is specified
// Issue 3450
export function test_empty_string(mutable t: &testing::T) {
    struct T2 {
        export number1: integer `json:"Number1,string"`,
        export number2: integer `json:"Number2,string"`,
    }
    let data = "{\"Number1\":\"1\", \"Number2\":\"\"}"
    let mutable dec = new_decoder(strings::new_reader(data))
    let mutable got = T2 {}
    {
        let err = dec.decode(&got)
        when {
            err == nil => {
                t.fatalf("Decode error: got nil, want non-nil")
            }
            got.number1 != 1 => {
                t.fatalf("Decode: got.Number1 = %d, want 1", got.number1)
            }
        }
    }
}

// Test that a null for ,string is not replaced with the previous quoted string (issue 7046).
// It should also not be an error (issue 2540, issue 8587).
export function test_null_string(mutable t: &testing::T) {
    struct T {
        export a: integer `json:"A,string"`,
        export b: integer `json:"B,string"`,
        export c: &integer `json:"C,string"`,
    }
    let data = "{\"A\": \"1\", \"B\": null, \"C\": null}" as [byte]
    let mutable s = T {}
    s.b = 1
    s.c = &integer::zero()
    *s.c = 2
    {
        let err = unmarshal(data, &s)
        when {
            err != nil => {
                t.fatalf("Unmarshal error: %v", err)
            }
            s.b != 1 => {
                t.fatalf("Unmarshal: s.B = %d, want 1", s.b)
            }
            s.c != nil => {
                t.fatalf("Unmarshal: s.C = %d, want non-nil", s.c)
            }
        }
    }
}

function addr<T>(mutable v: T) -> &T {
    return &v
}

export function test_interface_set(mutable t: &testing::T) {
    let err_unmarshal = &UnmarshalTypeError { value: "object", offset: len64("{\"X\":{"), type: reflect::type_for<integer>(), field: "X" }
    let tests: [struct { export case_name: CaseName, pre: any, json: string, post: any }] = [struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: "foo",
        json: "\"bar\"",
        post: "bar",
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: "foo",
        json: "2",
        post: 2.0,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: "foo",
        json: "true",
        post: true,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: "foo",
        json: "null",
        post: nil,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: ({string: any})::new(),
        json: "true",
        post: true,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: ([string])::with_length(0),
        json: "true",
        post: true,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as any,
        json: "null",
        post: nil as any,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &integer,
        json: "null",
        post: nil as any,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(0) as &integer,
        json: "null",
        post: nil as any,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(1) as &integer,
        json: "null",
        post: nil as any,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &&integer,
        json: "null",
        post: nil as any,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr<&integer>(nil) as &&integer,
        json: "null",
        post: addr<&integer>(nil) as &&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr(1)) as &&integer,
        json: "null",
        post: addr<&integer>(nil) as &&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &&&integer,
        json: "null",
        post: nil as any,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr<&&integer>(nil) as &&&integer,
        json: "null",
        post: addr<&&integer>(nil) as &&&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr<&integer>(nil)) as &&&integer,
        json: "null",
        post: addr<&&integer>(nil) as &&&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr(addr(1))) as &&&integer,
        json: "null",
        post: addr<&&integer>(nil) as &&&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as any,
        json: "2",
        post: 2 as float,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: 1 as integer,
        json: "2",
        post: 2 as float,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &integer,
        json: "2",
        post: 2 as float,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(0) as &integer,
        json: "2",
        post: addr(2) as &integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(1) as &integer,
        json: "2",
        post: addr(2) as &integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &&integer,
        json: "2",
        post: 2 as float,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr<&integer>(nil) as &&integer,
        json: "2",
        post: addr(addr(2)) as &&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr(1)) as &&integer,
        json: "2",
        post: addr(addr(2)) as &&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &&&integer,
        json: "2",
        post: 2 as float,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr<&&integer>(nil) as &&&integer,
        json: "2",
        post: addr(addr(addr(2))) as &&&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr<&integer>(nil)) as &&&integer,
        json: "2",
        post: addr(addr(addr(2))) as &&&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr(addr(1))) as &&&integer,
        json: "2",
        post: addr(addr(addr(2))) as &&&integer,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as any,
        json: "{}",
        post: ({string: any})::new(),
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: 1 as integer,
        json: "{}",
        post: ({string: any})::new(),
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &integer,
        json: "{}",
        post: ({string: any})::new(),
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(0) as &integer,
        json: "{}",
        post: err_unmarshal,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(1) as &integer,
        json: "{}",
        post: err_unmarshal,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &&integer,
        json: "{}",
        post: ({string: any})::new(),
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr<&integer>(nil) as &&integer,
        json: "{}",
        post: err_unmarshal,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr(1)) as &&integer,
        json: "{}",
        post: err_unmarshal,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: nil as &&&integer,
        json: "{}",
        post: ({string: any})::new(),
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr<&&integer>(nil) as &&&integer,
        json: "{}",
        post: err_unmarshal,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr<&integer>(nil)) as &&&integer,
        json: "{}",
        post: err_unmarshal,
    }, struct { export case_name: CaseName, pre: any, json: string, post: any } {
        case_name: name(""),
        pre: addr(addr(addr(1))) as &&&integer,
        json: "{}",
        post: err_unmarshal,
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let mutable b = struct { export x: any `json:"X"` } { x: tt.pre }
            let blob = "{\"X\":" + tt.json + "}"
            {
                let err = unmarshal(blob as [byte], &b)
                if err != nil {
                    {
                        let (want_err, _) = try_as<Error>(tt.post)
                        if equal_error(err, want_err) {
                            return
                        }
                    }
                    t.fatalf("%s: Unmarshal(%#q) error: %v", tt.case_name.where, blob, err)
                }
            }
            if not reflect::deep_equal(b.x, tt.post) {
                t.errorf("%s: Unmarshal(%#q):\n\tpre.X:  %#v\n\tgot.X:  %#v\n\twant.X: %#v", tt.case_name.where, blob, tt.pre, b.x, tt.post)
            }
        })
    }
}

export struct NullTest {
    export bool: boolean `json:"Bool"`,
    export int: integer `json:"Int"`,
    export int8: int8 `json:"Int8"`,
    export int16: int16 `json:"Int16"`,
    export int32: int32 `json:"Int32"`,
    export int64: int64 `json:"Int64"`,
    export uint: uint `json:"Uint"`,
    export uint8: uint8 `json:"Uint8"`,
    export uint16: uint16 `json:"Uint16"`,
    export uint32: uint32 `json:"Uint32"`,
    export uint64: uint64 `json:"Uint64"`,
    export float32: float32 `json:"Float32"`,
    export float64: float `json:"Float64"`,
    export string: string `json:"String"`,
    export p_bool: &boolean `json:"PBool"`,
    export map: {string: string} `json:"Map"`,
    export slice: [string] `json:"Slice"`,
    export interface: any `json:"Interface"`,
    export p_raw: &RawMessage `json:"PRaw"`,
    export p_time: &time::Time `json:"PTime"`,
    export p_big_int: &big::Int `json:"PBigInt"`,
    export p_text: &MustNotUnmarshalText `json:"PText"`,
    export p_buffer: &bytes::Buffer `json:"PBuffer"`,
    export p_struct: &struct {} `json:"PStruct"`,
    export raw: RawMessage `json:"Raw"`,
    export time: time::Time `json:"Time"`,
    export big_int: big::Int `json:"BigInt"`,
    export text: MustNotUnmarshalText `json:"Text"`,
    export buffer: bytes::Buffer `json:"Buffer"`,
    export struct: struct {} `json:"Struct"`,
}

// JSON null values should be ignored for primitives and string values instead of resulting in an error.
// Issue 2540
export function test_unmarshal_nulls(mutable t: &testing::T) {
    let json_data = "{\n\t\t\t\t\"Bool\"    : null,\n\t\t\t\t\"Int\"     : null,\n\t\t\t\t\"Int8\"    : null,\n\t\t\t\t\"Int16\"   : null,\n\t\t\t\t\"Int32\"   : null,\n\t\t\t\t\"Int64\"   : null,\n\t\t\t\t\"Uint\"    : null,\n\t\t\t\t\"Uint8\"   : null,\n\t\t\t\t\"Uint16\"  : null,\n\t\t\t\t\"Uint32\"  : null,\n\t\t\t\t\"Uint64\"  : null,\n\t\t\t\t\"Float32\" : null,\n\t\t\t\t\"Float64\" : null,\n\t\t\t\t\"String\"  : null,\n\t\t\t\t\"PBool\": null,\n\t\t\t\t\"Map\": null,\n\t\t\t\t\"Slice\": null,\n\t\t\t\t\"Interface\": null,\n\t\t\t\t\"PRaw\": null,\n\t\t\t\t\"PTime\": null,\n\t\t\t\t\"PBigInt\": null,\n\t\t\t\t\"PText\": null,\n\t\t\t\t\"PBuffer\": null,\n\t\t\t\t\"PStruct\": null,\n\t\t\t\t\"Raw\": null,\n\t\t\t\t\"Time\": null,\n\t\t\t\t\"BigInt\": null,\n\t\t\t\t\"Text\": null,\n\t\t\t\t\"Buffer\": null,\n\t\t\t\t\"Struct\": null\n\t\t\t}" as [byte]
    let mutable nulls = NullTest {
        bool: true,
        int: 2,
        int8: 3,
        int16: 4,
        int32: 5,
        int64: 6,
        uint: 7,
        uint8: 8,
        uint16: 9,
        uint32: 10,
        uint64: 11,
        float32: 12.1,
        float64: 13.1,
        string: "14",
        p_bool: &boolean::zero(),
        map: ({string: string})::new(),
        slice: ([string])::with_length(0),
        interface: &MustNotUnmarshalJSON {},
        p_raw: &RawMessage::zero(),
        p_time: &time::Time {},
        p_big_int: &big::Int {},
        p_text: &MustNotUnmarshalText {},
        p_struct: &struct {},
        p_buffer: &bytes::Buffer {},
        raw: "123" as RawMessage,
        time: time::unix(123456789, 0),
        big_int: *big::new_int(123),
    }
    let before = nulls.time.string()
    let err = unmarshal(json_data, &nulls)
    if err != nil {
        t.errorf("Unmarshal of null values failed: %v", err)
    }
    if not nulls.bool or nulls.int != 2 or nulls.int8 != 3 or nulls.int16 != 4 or nulls.int32 != 5 or nulls.int64 != 6 or nulls.uint != 7 or nulls.uint8 != 8 or nulls.uint16 != 9 or nulls.uint32 != 10 or nulls.uint64 != 11 or nulls.float32 != 12.1 or nulls.float64 != 13.1 or nulls.string != "14" {
        t.errorf("Unmarshal of null values affected primitives")
    }
    if nulls.p_bool != nil {
        t.errorf("Unmarshal of null did not clear nulls.PBool")
    }
    if nulls.map != nil {
        t.errorf("Unmarshal of null did not clear nulls.Map")
    }
    if nulls.slice != nil {
        t.errorf("Unmarshal of null did not clear nulls.Slice")
    }
    if nulls.interface != nil {
        t.errorf("Unmarshal of null did not clear nulls.Interface")
    }
    if nulls.p_raw != nil {
        t.errorf("Unmarshal of null did not clear nulls.PRaw")
    }
    if nulls.p_time != nil {
        t.errorf("Unmarshal of null did not clear nulls.PTime")
    }
    if nulls.p_big_int != nil {
        t.errorf("Unmarshal of null did not clear nulls.PBigInt")
    }
    if nulls.p_text != nil {
        t.errorf("Unmarshal of null did not clear nulls.PText")
    }
    if nulls.p_buffer != nil {
        t.errorf("Unmarshal of null did not clear nulls.PBuffer")
    }
    if nulls.p_struct != nil {
        t.errorf("Unmarshal of null did not clear nulls.PStruct")
    }
    if nulls.raw as string != "null" {
        t.errorf("Unmarshal of RawMessage null did not record null: %v", nulls.raw as string)
    }
    if nulls.time.string() != before {
        t.errorf("Unmarshal of time.Time null set time to %v", nulls.time.string())
    }
    if nulls.big_int.string() != "123" {
        t.errorf("Unmarshal of big.Int null set int to %v", nulls.big_int.string())
    }
}

export struct MustNotUnmarshalJSON {}

export function (x: MustNotUnmarshalJSON).unmarshal_json(data: [byte]) -> Error {
    return errors::new("MustNotUnmarshalJSON was used")
}

export struct MustNotUnmarshalText {}

export function (x: MustNotUnmarshalText).unmarshal_text(text: [byte]) -> Error {
    return errors::new("MustNotUnmarshalText was used")
}

export function test_string_kind(mutable t: &testing::T) {
    type StringKind = string
    let want: {StringKind: integer} = { "foo": 42 }
    let (data, mutable err) = marshal(want)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let mutable got: {StringKind: integer} = nil
    err = unmarshal(data, &got)
    if err != nil {
        t.fatalf("Unmarshal error: %v", err)
    }
    if not maps::equal(got, want) {
        t.fatalf("Marshal/Unmarshal mismatch:\n\tgot:  %v\n\twant: %v", got, want)
    }
}

// Custom types with [byte] as underlying type could not be marshaled
// and then unmarshaled.
// Issue 8962.
export function test_byte_kind(mutable t: &testing::T) {
    type ByteKind = [byte]
    let want = "hello" as ByteKind
    let (data, mutable err) = marshal(want)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let mutable got: ByteKind = nil
    err = unmarshal(data, &got)
    if err != nil {
        t.fatalf("Unmarshal error: %v", err)
    }
    if not slices::equal(got, want) {
        t.fatalf("Marshal/Unmarshal mismatch:\n\tgot:  %v\n\twant: %v", got, want)
    }
}

// The fix for issue 8962 introduced a regression.
// Issue 12921.
export function test_slice_of_custom_byte(mutable t: &testing::T) {
    type Uint8 = uint8
    let want = "hello" as [Uint8]
    let (data, mutable err) = marshal(want)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let mutable got: [Uint8] = nil
    err = unmarshal(data, &got)
    if err != nil {
        t.fatalf("Unmarshal error: %v", err)
    }
    if not slices::equal(got, want) {
        t.fatalf("Marshal/Unmarshal mismatch:\n\tgot:  %v\n\twant: %v", got, want)
    }
}

export function test_unmarshal_type_error(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, dest: any, in: string }] = [
        struct { export case_name: CaseName, dest: any, in: string } { case_name: name(""), dest: &string::zero(), in: "{\"user\": \"name\"}" },
        struct { export case_name: CaseName, dest: any, in: string } { case_name: name(""), dest: &Error::zero(), in: "{}" },
        struct { export case_name: CaseName, dest: any, in: string } { case_name: name(""), dest: &Error::zero(), in: "[]" },
        struct { export case_name: CaseName, dest: any, in: string } { case_name: name(""), dest: &Error::zero(), in: "\"\"" },
        struct { export case_name: CaseName, dest: any, in: string } { case_name: name(""), dest: &Error::zero(), in: "123" },
        struct { export case_name: CaseName, dest: any, in: string } { case_name: name(""), dest: &Error::zero(), in: "true" }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let err = unmarshal(tt.in as [byte], tt.dest)
            {
                let (_, ok) = try_as<&UnmarshalTypeError>(err)
                if not ok {
                    t.errorf("%s: Unmarshal(%#q, %T):\n\tgot:  %T\n\twant: %T", tt.case_name.where, tt.in, tt.dest, err, &UnmarshalTypeError {})
                }
            }
        })
    }
}

export function test_unmarshal_type_error_message(mutable t: &testing::T) {
    let mutable err = &UnmarshalTypeError { value: "number 5", type: reflect::type_for<integer>(), offset: 1234, struct: "Root" }
    for tt in (([struct { field: string, want: string }]) { struct { field: string, want: string } { field: "", want: "json: cannot unmarshal number 5 into Go struct field Root. of type int" }, struct { field: string, want: string } { field: "1", want: "json: cannot unmarshal number 5 into Root.1 of type int" }, struct { field: string, want: string } { field: "foo", want: "json: cannot unmarshal number 5 into Go struct field Root.foo of type int" }, struct { field: string, want: string } { field: "foo.1", want: "json: cannot unmarshal number 5 into Root.foo.1 of type int" }, struct { field: string, want: string } { field: "foo.bar", want: "json: cannot unmarshal number 5 into Go struct field Root.foo.bar of type int" }, struct { field: string, want: string } { field: "foo.bar.1", want: "json: cannot unmarshal number 5 into Root.foo.bar.1 of type int" }, struct { field: string, want: string } { field: "foo.bar.baz", want: "json: cannot unmarshal number 5 into Go struct field Root.foo.bar.baz of type int" } }) {
        err.field = tt.field
        let got = err.error()
        if got != tt.want {
            t.errorf("Error:\n\tgot:  %v\n\twant: %v", got, tt.want)
        }
    }
}

export function test_unmarshal_syntax(mutable t: &testing::T) {
    let mutable x: any = nil
    let tests: [struct { export case_name: CaseName, in: string }] = [
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "tru" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "fals" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "nul" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "123e" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "\"hello" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "[1,2,3" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "{\"key\":1" },
        struct { export case_name: CaseName, in: string } { case_name: name(""), in: "{\"key\":1," }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let err = unmarshal(tt.in as [byte], &x)
            {
                let (_, ok) = try_as<&SyntaxError>(err)
                if not ok {
                    t.errorf("%s: Unmarshal(%#q, any):\n\tgot:  %T\n\twant: %T", tt.case_name.where, tt.in, err, &SyntaxError {})
                }
            }
        })
    }
}

// Test handling of unexported fields that should be ignored.
// Issue 4660
struct UnexportedFields {
    export name: string `json:"Name"`,
    m: {string: any} `json:"-"`,
    m2: {string: any} `json:"abcd"`,
    s: [integer] `json:"-"`,
}

export function test_unmarshal_unexported(mutable t: &testing::T) {
    let input = "{\"Name\": \"Bob\", \"m\": {\"x\": 123}, \"m2\": {\"y\": 456}, \"abcd\": {\"z\": 789}, \"s\": [2, 3]}"
    let want = &UnexportedFields { name: "Bob" }
    let out = &UnexportedFields {}
    let err = unmarshal(input as [byte], out)
    if err != nil {
        t.errorf("Unmarshal error: %v", err)
    }
    if not reflect::deep_equal(out, want) {
        t.errorf("Unmarshal:\n\tgot:  %+v\n\twant: %+v", out, want)
    }
}

// Time3339 is a time.Time which encodes to and from JSON
// as an RFC 3339 time in UTC.
export type Time3339 = time::Time

export function (mutable t: &Time3339).unmarshal_json(b: [byte]) -> Error {
    if b.length() < 2 or b[0] != '"' or b[b.length() - 1] != '"' {
        return fmt::errorf("types: failed to unmarshal non-string value %q as an RFC 3339 time", b)
    }
    let (tm, err) = time::parse(time::RFC3339, b[1..<b.length() - 1] as string)
    if err != nil {
        return err
    }
    *t = tm as Time3339
    return nil
}

export function test_unmarshal_json_literal_error(mutable t: &testing::T) {
    let mutable t3 = Time3339 {}
    {
        let err = unmarshal("\"0000-00-00T00:00:00Z\"" as [byte], &t3)
        when {
            err == nil => {
                t.fatalf("Unmarshal error: got nil, want non-nil")
            }
            not strings::contains(err.error(), "range") => {
                t.errorf("Unmarshal error:\n\tgot:  %v\n\twant: out of range", err)
            }
        }
    }
}

// Test that extra object elements in an array do not result in a
// "data changing underfoot" error.
// Issue 3717
export function test_skip_array_objects(mutable t: &testing::T) {
    let json = "[{}]"
    let mutable dest: [any; 0] = ([any; 0])::zero()
    let err = unmarshal(json as [byte], &dest)
    if err != nil {
        t.errorf("Unmarshal error: %v", err)
    }
}

// Test semantics of pre-filled data, such as struct fields, map elements,
// slices, and arrays.
// Issues 4900 and 8837, among others.
export function test_prefilled(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error }] = [struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "{\"X\": 1, \"Y\": 2}",
        ptr: &XYZ { x: 3 as float32, y: 4 as int16, z: 1.5 },
        out: &XYZ { x: 1 as float, y: 2 as float, z: 1.5 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "{\"X\": 1, \"Y\": 2}",
        ptr: &({string: any}) { "X": 3 as float32, "Y": 4 as int16, "Z": 1.5 },
        out: &({string: any}) { "X": 1 as float, "Y": 2 as float, "Z": 1.5 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "[2]",
        ptr: &([integer]) { 1 },
        out: &([integer]) { 2 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "[2, 3]",
        ptr: &([integer]) { 1 },
        out: &([integer]) { 2, 3 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "[2, 3]",
        ptr: &([integer; 1]) { 1 },
        out: &([integer; 1]) { 2 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "[3]",
        ptr: &([integer; 2]) { 1, 2 },
        out: &([integer; 2]) { 3, 0 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "1e1000",
        ptr: addr(math::PI as float),
        out: addr(math::PI as float),
        want_err: &UnmarshalTypeError { value: "number 1e1000", type: reflect::type_for<float>(), offset: len64("1e1000") },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, want_err: Error } {
        case_name: name(""),
        in: "1e1000",
        ptr: addr(0 as float as any),
        out: addr(0 as float as any),
        want_err: &UnmarshalTypeError { value: "number 1e1000", type: reflect::type_for<float>(), offset: len64("1e1000") },
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let ptrstr = fmt::sprintf("%v", tt.ptr)
            let err = unmarshal(tt.in as [byte], tt.ptr)
            if not reflect::deep_equal(tt.ptr, tt.out) {
                t.errorf("%s: Unmarshal(%#q, %T):\n\tgot:  %v\n\twant: %v", tt.case_name.where, tt.in, ptrstr, tt.ptr, tt.out)
            }
            if not reflect::deep_equal(err, tt.want_err) {
                t.errorf("%s: Unmarshal(%#q, %T) error:\n\tgot:  %v\n\twant: %v", tt.case_name.where, tt.in, ptrstr, err, tt.want_err)
            }
        })
    }
}

export function test_invalid_unmarshal(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, v: any, want_err: Error }] = [struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "{\"a\":\"1\"}",
        v: nil,
        want_err: &InvalidUnmarshalError {},
    }, struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "{\"a\":\"1\"}",
        v: struct {},
        want_err: &InvalidUnmarshalError { type: reflect::type_for<struct {}>() },
    }, struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "{\"a\":\"1\"}",
        v: nil as &integer,
        want_err: &InvalidUnmarshalError { type: reflect::type_for<&integer>() },
    }, struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "123",
        v: nil,
        want_err: &InvalidUnmarshalError {},
    }, struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "123",
        v: struct {},
        want_err: &InvalidUnmarshalError { type: reflect::type_for<struct {}>() },
    }, struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "123",
        v: nil as &integer,
        want_err: &InvalidUnmarshalError { type: reflect::type_for<&integer>() },
    }, struct { export case_name: CaseName, in: string, v: any, want_err: Error } {
        case_name: name(""),
        in: "123",
        v: &net::IP::zero(),
        want_err: &UnmarshalTypeError {
            value: "number",
            type: reflect::type_for<net::IP>(),
            offset: len64("123"),
            err: errors::new("JSON value must be string type"),
        },
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            {
                let got_err = unmarshal(tt.in as [byte], tt.v)
                when {
                    got_err == nil => {
                        t.fatalf("%s: Unmarshal error: got nil, want non-nil", tt.case_name.where)
                    }
                    not reflect::deep_equal(got_err, tt.want_err) => {
                        t.errorf("%s: Unmarshal error:\n\tgot:  %#v\n\twant: %#v", tt.case_name.where, got_err, tt.want_err)
                    }
                }
            }
        })
    }
}

// Test that string option is ignored for invalid types.
// Issue 9812.
export function test_invalid_string_option(mutable t: &testing::T) {
    let mutable num = 0
    let mutable item = struct { export t: time::Time `json:"T,string"`, export m: {string: string} `json:"M,string"`, export s: [string] `json:"S,string"`, export a: [string; 1] `json:"A,string"`, export i: any `json:"I,string"`, export p: &integer `json:"P,string"` } {
        m: ({string: string})::new(),
        s: ([string])::with_length(0),
        i: num,
        p: &num,
    }
    let (data, mutable err) = marshal(item)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    err = unmarshal(data, &item)
    if err != nil {
        t.fatalf("Unmarshal error: %v", err)
    }
}

// Test unmarshal behavior with regards to embedded unexported structs.
// (Issue 21357) If the embedded struct is a pointer and is unallocated,
// this returns an error because unmarshal cannot set the field.
// (Issue 24152) If the embedded struct is given an explicit name,
// ensure that the normal unmarshal logic does not panic in reflect.
// (Issue 28145) If the embedded struct is given an explicit name and has
// exported methods, don't cause a panic trying to get its value.
export function test_unmarshal_embedded_unexported(mutable t: &testing::T) {
    struct Embed1 {
        export q: integer `json:"Q"`,
    }
    struct Embed2 {
        export q: integer `json:"Q"`,
    }
    struct Embed3 {
        export q: int64 `json:"Q,string"`,
    }
    struct S1 {
        private &Embed1,
        export r: integer `json:"R"`,
    }
    struct S2 {
        private &Embed1,
        export q: integer `json:"Q"`,
    }
    struct S3 {
        private Embed1,
        export r: integer `json:"R"`,
    }
    struct S4 {
        private &Embed1,
        private Embed2,
    }
    struct S5 {
        private &Embed3,
        export r: integer `json:"R"`,
    }
    struct S6 {
        private Embed1 `json:"embed1"`,
    }
    struct S7 {
        private Embed1 `json:"embed1"`,
        private Embed2,
    }
    struct S8 {
        private Embed1 `json:"embed1"`,
        private Embed2 `json:"embed2"`,
        export q: integer `json:"Q"`,
    }
    let tests: [struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error }] = [struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"R\":2,\"Q\":1}",
        ptr: &S1 {},
        out: &S1 { r: 2 },
        err: &UnmarshalTypeError {
            value: "number",
            type: reflect::type_for<S1>(),
            offset: len64("{\"R\":2,\"Q\":"),
            struct: "S1",
            field: "Q",
            err: errors::new("cannot set embedded pointer to unexported struct type"),
        },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"Q\":1}",
        ptr: &S2 {},
        out: &S2 { q: 1 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"R\":2,\"Q\":1}",
        ptr: &S3 {},
        out: &S3 { Embed1: Embed1 { q: 1 }, r: 2 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"R\":2}",
        ptr: &S4 {},
        out: &S4 {},
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"R\":2,\"Q\":1}",
        ptr: &S5 {},
        out: &S5 { r: 2 },
        err: &UnmarshalTypeError {
            value: "number",
            type: reflect::type_for<S5>(),
            offset: len64("{\"R\":2,\"Q\":"),
            struct: "S5",
            field: "Q",
            err: errors::new("cannot set embedded pointer to unexported struct type"),
        },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"embed1\": {\"Q\": 1}}",
        ptr: &S6 {},
        out: &S6 { Embed1: Embed1 { q: 1 } },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"embed1\": {\"Q\": 1}, \"Q\": 2}",
        ptr: &S7 {},
        out: &S7 { Embed1: Embed1 { q: 1 }, Embed2: Embed2 { q: 2 } },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"embed1\": {\"Q\": 1}, \"embed2\": {\"Q\": 2}, \"Q\": 3}",
        ptr: &S8 {},
        out: &S8 { Embed1: Embed1 { q: 1 }, Embed2: Embed2 { q: 2 }, q: 3 },
    }, struct { export case_name: CaseName, in: string, ptr: any, out: any, err: Error } {
        case_name: name(""),
        in: "{\"embed\": {}}",
        ptr: &S9_v2_decode_test_0 {},
        out: &S9_v2_decode_test_0 {},
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let err = unmarshal(tt.in as [byte], tt.ptr)
            if not equal_error(err, tt.err) {
                t.errorf("%s: Unmarshal error:\n\tgot:  %v\n\twant: %v", tt.case_name.where, err, tt.err)
            }
            if not reflect::deep_equal(tt.ptr, tt.out) {
                t.errorf("%s: Unmarshal:\n\tgot:  %#+v\n\twant: %#+v", tt.case_name.where, tt.ptr, tt.out)
            }
        })
    }
}

export function test_unmarshal_error_after_multiple_json(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, err: Error }] = [
        struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "1 false null :", err: &SyntaxError { msg: "invalid character ':' looking for beginning of value", offset: len64("1 false null :") } },
        struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "1 [] [,]", err: &SyntaxError { msg: "invalid character ',' looking for beginning of value", offset: len64("1 [] [,") } },
        struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "1 [] [true:]", err: &SyntaxError { msg: "invalid character ':' after array element", offset: len64("1 [] [true:") } },
        struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "1  {}    {\"x\"=}", err: &SyntaxError { msg: "invalid character '=' after object key", offset: len64("1  {}    {\"x\"=") } },
        struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "falsetruenul#", err: &SyntaxError { msg: "invalid character '#' in literal null (expecting 'l')", offset: len64("falsetruenul#") } }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let mutable dec = new_decoder(strings::new_reader(tt.in))
            let mutable err: Error = nil
            while err == nil {
                let mutable v: any = nil
                err = dec.decode(&v)
            }
            if not reflect::deep_equal(err, tt.err) {
                t.errorf("%s: Decode error:\n\tgot:  %v\n\twant: %v", tt.case_name.where, err, tt.err)
            }
        })
    }
}

struct UnmarshalPanic {}

export function (UnmarshalPanic).unmarshal_json(_: [byte]) -> Error {
    panic(0xdead)
}

export function test_unmarshal_panic(mutable t: &testing::T) {
    defer function() {
        {
            let got = recover()
            if not reflect::deep_equal(got, 0xdead) {
                t.errorf("panic() = (%T)(%v), want 0xdead", got, got)
            }
        }
    }()
    unmarshal("{}" as [byte], &UnmarshalPanic {})
    t.fatalf("Unmarshal should have panicked")
}

type TextUnmarshalerString = string

export function (mutable m: &TextUnmarshalerString).unmarshal_text(text: [byte]) -> Error {
    *m = strings::to_lower(text as string) as TextUnmarshalerString
    return nil
}

// Test unmarshal to a map, where the map key is a user defined type.
// See golang.org/issues/34437.
export function test_unmarshal_map_with_text_unmarshaler_string_key(mutable t: &testing::T) {
    let mutable p: {TextUnmarshalerString: string} = nil
    {
        let err = unmarshal("{\"FOO\": \"1\"}" as [byte], &p)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    {
        let (_, ok) = p["foo"]
        if not ok {
            t.errorf("key \"foo\" missing in map: %v", p)
        }
    }
}

export function test_unmarshal_rescan_literal_mangled_unquote(mutable t: &testing::T) {
    let mutable p: {TextUnmarshalerString: string} = nil
    {
        let err = unmarshal("{\"开源\":\"12345开源\"}" as [byte], &p)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    {
        let (_, ok) = p["开源"]
        if not ok {
            t.errorf("key \"开源\" missing in map: %v", p)
        }
    }
    // See golang.org/issues/38126.
    struct T {
        export f1: string `json:"F1,string"`,
    }
    let want_t = T { f1: "aaa\tbbb" }
    let (b, mutable err) = marshal(want_t)
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let mutable got_t = T {}
    {
        let err = unmarshal(b, &got_t)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    if got_t != want_t {
        t.errorf("Marshal/Unmarshal roundtrip:\n\tgot:  %q\n\twant: %q", got_t, want_t)
    }
    let input: {TextUnmarshalerString: string} = { "FOO": "", "\"": "" }
    let (encoded, _re_1_1) = marshal(input)
    err = _re_1_1
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    let mutable got: {TextUnmarshalerString: string} = nil
    {
        let err = unmarshal(encoded, &got)
        if err != nil {
            t.fatalf("Unmarshal error: %v", err)
        }
    }
    let want: {TextUnmarshalerString: string} = { "foo": "", "\"": "" }
    if not maps::equal(got, want) {
        t.errorf("Marshal/Unmarshal roundtrip:\n\tgot:  %q\n\twant: %q", got_t, want_t)
    }
}

export function test_unmarshal_max_depth(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, data: string, err_max_depth: boolean }] = [
        struct { export case_name: CaseName, data: string, err_max_depth: boolean } { case_name: name("ArrayUnderMaxNestingDepth"), data: "{\"a\":" + strings::repeat("[", 10000 - 1) + strings::repeat("]", 10000 - 1) + "}", err_max_depth: false },
        struct { export case_name: CaseName, data: string, err_max_depth: boolean } { case_name: name("ArrayOverMaxNestingDepth"), data: "{\"a\":" + strings::repeat("[", 10000) + strings::repeat("]", 10000) + "}", err_max_depth: true },
        struct { export case_name: CaseName, data: string, err_max_depth: boolean } { case_name: name("ArrayOverStackDepth"), data: "{\"a\":" + strings::repeat("[", 3000000) + strings::repeat("]", 3000000) + "}", err_max_depth: true },
        struct { export case_name: CaseName, data: string, err_max_depth: boolean } { case_name: name("ObjectUnderMaxNestingDepth"), data: "{\"a\":" + strings::repeat("{\"a\":", 10000 - 1) + "0" + strings::repeat("}", 10000 - 1) + "}", err_max_depth: false },
        struct { export case_name: CaseName, data: string, err_max_depth: boolean } { case_name: name("ObjectOverMaxNestingDepth"), data: "{\"a\":" + strings::repeat("{\"a\":", 10000) + "0" + strings::repeat("}", 10000) + "}", err_max_depth: true },
        struct { export case_name: CaseName, data: string, err_max_depth: boolean } { case_name: name("ObjectOverStackDepth"), data: "{\"a\":" + strings::repeat("{\"a\":", 3000000) + "0" + strings::repeat("}", 3000000) + "}", err_max_depth: true }
    ]
    let targets: [struct { export case_name: CaseName, new_value: () -> any }] = [struct { export case_name: CaseName, new_value: () -> any } { case_name: name("unstructured"), new_value: function() -> any {
        let mutable v: any = nil
        return &v
    } }, struct { export case_name: CaseName, new_value: () -> any } { case_name: name("typed named field"), new_value: function() -> any {
        let mutable v = struct { export a: any `json:"a"` } {}
        return &v
    } }, struct { export case_name: CaseName, new_value: () -> any } { case_name: name("typed missing field"), new_value: function() -> any {
        let mutable v = struct { export b: any `json:"b"` } {}
        return &v
    } }, struct { export case_name: CaseName, new_value: () -> any } { case_name: name("custom unmarshaler"), new_value: function() -> any {
        let mutable v = Unmarshaler_inner {}
        return &v
    } }]
    for tt in tests {
        for target in targets {
            t.run(target.case_name.name + "-" + tt.case_name.name, function(mutable t: &testing::T) {
                let err = unmarshal(tt.data as [byte], target.new_value())
                if not tt.err_max_depth {
                    if err != nil {
                        t.errorf("%s: %s: Unmarshal error: %v", tt.case_name.where, target.case_name.where, err)
                    }
                } else {
                    if err == nil or not strings::contains(err.error(), "exceeded max depth") {
                        t.errorf("%s: %s: Unmarshal error:\n\tgot:  %v\n\twant: exceeded max depth", tt.case_name.where, target.case_name.where, err)
                    }
                }
            })
        }
    }
}

export function test_unmarshal_repeated_error_allocs(mutable t: &testing::T) {
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.skip("skipping test in race, asan, and msan modes")
    }
    testenv::skip_if_optimization_off(t)
    let mutable in: [byte] = nil
    in = in.extend("{\"")
    in = in.extend(bytes::repeat("a" as [byte], 32 << 10))
    in = in.extend("\":[")
    for i in 0..<5000 {
        if i > 0 {
            in = in.appending(',')
        }
        in = in.extend("1e999")
    }
    in = in.extend("]}")
    let mutable before = runtime::MemStats {}
    let mutable after = runtime::MemStats {}
    runtime::read_mem_stats(&before)
    let mutable v: any = nil
    {
        let err = unmarshal(in, &v)
        if err == nil {
            t.fatal("expected error, got nil")
        }
    }
    runtime::read_mem_stats(&after)
    let alloc_mb = ((after.total_alloc - before.total_alloc) as float) / (1 << 20)
    if alloc_mb > 1 {
        t.errorf("Unmarshal %v-byte input allocated %.1fMB; want <1MB", in.length(), alloc_mb)
    }
}

struct S9_v2_decode_test_0 {
    private UnexportedWithMethods `json:"embed"`,
}

export function (self_recv: S9_v2_decode_test_0).f() {
    self_recv.UnexportedWithMethods.f()
}

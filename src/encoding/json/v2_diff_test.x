// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/v2_diff_test.x
module json_test

import errors
import path
import reflect
import strings
import testing
import time
import encoding.json as jsonv1
import encoding.json.jsontext
import encoding.json.v2 as jsonv2

let json_packages: [struct { export version: string `json:"Version"`, export marshal: (any) -> ([byte], Error) `json:"Marshal"`, export unmarshal: ([byte], any) -> Error `json:"Unmarshal"` }] = [struct { export version: string `json:"Version"`, export marshal: (any) -> ([byte], Error) `json:"Marshal"`, export unmarshal: ([byte], any) -> Error `json:"Unmarshal"` } { version: "v1", marshal: jsonv1::marshal, unmarshal: jsonv1::unmarshal }, struct { export version: string `json:"Version"`, export marshal: (any) -> ([byte], Error) `json:"Marshal"`, export unmarshal: ([byte], any) -> Error `json:"Unmarshal"` } { version: "v2", marshal: function(in: any) -> ([byte], Error) {
    return jsonv2::marshal(in)
}, unmarshal: function(in: [byte], out: any) -> Error {
    return jsonv2::unmarshal(in, out)
} }]

// In v1, unmarshal matches struct fields using a case-insensitive match.
// In v2, unmarshal matches struct fields using a case-sensitive match.
// Case-insensitive matching is a surprising default and
// incurs significant performance cost when unmarshaling unknown fields.
// In v2, we can opt into v1-like behavior with the `case:ignore` tag option.
// The case-insensitive matching performed by v2 is looser than that of v1
// where it also ignores dashes and underscores.
// This allows v2 to match fields regardless of whether the name is in
// snake_case, camelCase, or kebab-case.
// Related issue:
// https://go.dev/issue/14750
export function test_case_sensitivity(mutable t: &testing::T) {
    struct Fields {
        export field_a: boolean `json:"FieldA"`,
        export field_b: boolean `json:"fooBar"`,
        export field_c: boolean `json:"fizzBuzz,case:ignore"`,
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            // This is a mapping from Go field names to JSON member names to
            // whether the JSON member name would match the Go field name.
            alias GoName = string
            alias JsonName = string
            let only_v1 = json.version == "v1"
            let only_v2 = json.version == "v2"
            let all_matches: {GoName: {JsonName: boolean}} = {
                "field_a": {
                    "FieldA": true,
                    "fielda": only_v1,
                    "fieldA": only_v1,
                    "FIELDA": only_v1,
                    "FieldB": false,
                    "FieldC": false,
                },
                "field_b": {
                    "fooBar": true,
                    "FooBar": only_v1,
                    "foobar": only_v1,
                    "FOOBAR": only_v1,
                    "fizzBuzz": false,
                    "FieldA": false,
                    "FieldB": false,
                    "FieldC": false,
                },
                "field_c": {
                    "fizzBuzz": true,
                    "fizzbuzz": true,
                    "FIZZBUZZ": true,
                    "fizz_buzz": only_v2,
                    "fizz-buzz": only_v2,
                    "fooBar": false,
                    "FieldA": false,
                    "FieldC": false,
                    "FieldB": false,
                },
            }
            for (go_field_name, matches) in all_matches {
                for (json_member_name, want_match) in matches {
                    let in = "{\"" + json_member_name + "\":true}"
                    let mutable s = Fields {}
                    {
                        let err = json.unmarshal(in as [byte], &s)
                        if err != nil {
                            t.fatalf("json.Unmarshal error: %v", err)
                        }
                    }
                    let got_match = reflect::value_of(s).field_by_name(go_field_name).bool()
                    if got_match != want_match {
                        t.fatalf("%T.%s = %v, want %v", s, go_field_name, got_match, want_match)
                    }
                }
            }
        })
    }
}

// In v1, the "omitempty" option specifies that a struct field is omitted
// when marshaling if it is an empty Go value, which is defined as
// false, 0, a nil pointer, a nil interface value, and
// any empty array, slice, map, or string.
// In v2, the "omitempty" option specifies that a struct field is omitted
// when marshaling if it is an empty JSON value, which is defined as
// a JSON null or empty JSON string, object, or array.
// In v2, we also provide the "omitzero" option which specifies that a field
// is omitted if it is the zero Go value or if it implements an "IsZero() bool"
// method that reports true. Together, "omitzero" and "omitempty" can cover
// all the prior use cases of the v1 definition of "omitempty".
// Note that "omitempty" is defined in terms of the Go type system in v1,
// but now defined in terms of the JSON type system in v2.
// Related issues:
// https://go.dev/issue/11939
// https://go.dev/issue/22480
// https://go.dev/issue/29310
// https://go.dev/issue/32675
// https://go.dev/issue/45669
// https://go.dev/issue/45787
// https://go.dev/issue/50480
// https://go.dev/issue/52803
export function test_omit_empty_option(mutable t: &testing::T) {
    struct Struct {
        export foo: string `json:"Foo,omitempty"`,
        export bar: [integer] `json:"Bar,omitempty"`,
        export baz: &Struct `json:"Baz,omitempty"`,
    }
    struct Types {
        export bool: boolean `json:"Bool,omitempty"`,
        export string_a: string `json:"StringA,omitempty"`,
        export string_b: string `json:"StringB,omitempty"`,
        export bytes_a: [byte] `json:"BytesA,omitempty"`,
        export bytes_b: [byte] `json:"BytesB,omitempty"`,
        export bytes_c: [byte] `json:"BytesC,omitempty"`,
        export int: integer `json:"Int,omitempty"`,
        export map_a: {string: string} `json:"MapA,omitempty"`,
        export map_b: {string: string} `json:"MapB,omitempty"`,
        export map_c: {string: string} `json:"MapC,omitempty"`,
        export struct_a: Struct `json:"StructA,omitempty"`,
        export struct_b: Struct `json:"StructB,omitempty"`,
        export struct_c: Struct `json:"StructC,omitempty"`,
        export slice_a: [string] `json:"SliceA,omitempty"`,
        export slice_b: [string] `json:"SliceB,omitempty"`,
        export slice_c: [string] `json:"SliceC,omitempty"`,
        export array: [string; 1] `json:"Array,omitempty"`,
        export pointer_a: &string `json:"PointerA,omitempty"`,
        export pointer_b: &string `json:"PointerB,omitempty"`,
        export pointer_c: &string `json:"PointerC,omitempty"`,
        export interface_a: any `json:"InterfaceA,omitempty"`,
        export interface_b: any `json:"InterfaceB,omitempty"`,
        export interface_c: any `json:"InterfaceC,omitempty"`,
        export interface_d: any `json:"InterfaceD,omitempty"`,
    }
    let mutable something = "something"
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let in = Types {
                bool: false,
                string_a: "",
                string_b: something,
                bytes_a: nil,
                bytes_b: ([byte])::with_length(0),
                bytes_c: something as [byte],
                int: 0,
                map_a: nil,
                map_b: ({string: string})::new(),
                map_c: { something: something },
                struct_a: Struct {},
                struct_b: Struct { bar: ([integer])::with_length(0), baz: &Struct {} },
                struct_c: Struct { foo: something },
                slice_a: nil,
                slice_b: ([string])::with_length(0),
                slice_c: [something],
                array: ([string; 1]) { something },
                pointer_a: nil,
                pointer_b: &string::zero(),
                pointer_c: &something,
                interface_a: nil,
                interface_b: nil as &string,
                interface_c: &string::zero(),
                interface_d: &something,
            }
            let (b, err) = json.marshal(in)
            if err != nil {
                t.fatalf("json.Marshal error: %v", err)
            }
            let mutable out: {string: any} = nil
            {
                let err = json.unmarshal(b, &out)
                if err != nil {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
            }
            let only_v1 = json.version == "v1"
            let only_v2 = json.version == "v2"
            let want_present: {string: boolean} = {
                "Bool": only_v2,
                "StringA": false,
                "StringB": true,
                "BytesA": false,
                "BytesB": false,
                "BytesC": true,
                "Int": only_v2,
                "MapA": false,
                "MapB": false,
                "MapC": true,
                "StructA": only_v1,
                "StructB": only_v1,
                "StructC": true,
                "SliceA": false,
                "SliceB": false,
                "SliceC": true,
                "Array": true,
                "PointerA": false,
                "PointerB": only_v1,
                "PointerC": true,
                "InterfaceA": false,
                "InterfaceB": only_v1,
                "InterfaceC": only_v1,
                "InterfaceD": true,
            }
            for (field, want) in want_present {
                let (_, got) = out[field]
                if got != want {
                    t.fatalf("%T.%s = %v, want %v", in, field, got, want)
                }
            }
        })
    }
}

function addr<T>(mutable v: T) -> &T {
    return &v
}

// In v1, the "string" option specifies that Go strings, bools, and numeric
// values are encoded within a JSON string when marshaling and
// are unmarshaled from its native representation escaped within a JSON string.
// The "string" option is not applied recursively, and so does not affect
// strings, bools, and numeric values within a Go slice or map, but
// does have special handling to affect the underlying value within a pointer.
// If the "string" option is present on an unsupported type, it is simply ignored.
// When unmarshaling, the "string" option permits decoding from a JSON null
// escaped within a JSON string in some inconsistent cases.
// In v2, the "string" option specifies that only numeric values are encoded as
// a JSON number within a JSON string when marshaling and are unmarshaled
// from either a JSON number or a JSON string containing a JSON number.
// The "string" option is still not applied recursively, and so does not affect
// within a Go slice or map, but it retains special handling to affect the
// underlying value within a pointer.
// If the "string" option is present on an unsupported type, a runtime error is
// reported.
// There is no support for escaped JSON nulls within a JSON string.
// The main utility for stringifying JSON numbers is because JSON parsers
// often represents numbers as IEEE 754 floating-point numbers.
// This results in a loss of precision representing 64-bit integer values.
// Consequently, many JSON-based APIs actually requires that such values
// be encoded within a JSON string. Since the main utility of stringification
// is for numeric values, v2 limits the effect of the "string" option
// to just numeric Go types. According to all code known by the Go module proxy,
// there are close to zero usages of the "string" option on a Go string or bool.
// The ability to decode from a JSON null wrapped within a JSON string
// is removed in v2 because this behavior was surprising and inconsistent in v1.
// Related issues:
// https://go.dev/issue/15624
// https://go.dev/issue/20651
// https://go.dev/issue/22177
// https://go.dev/issue/32055
// https://go.dev/issue/32117
// https://go.dev/issue/50997
// https://go.dev/issue/79065
export function test_string_option(mutable t: &testing::T) {
    struct AllTypes {
        export string: string `json:"String,string"`,
        export bool: boolean `json:"Bool,string"`,
        export int: integer `json:"Int,string"`,
        export float: float `json:"Float,string"`,
        export map: {string: integer} `json:"Map,string"`,
        export struct: struct { export field: integer `json:"Field"` } `json:"Struct,string"`,
        export slice: [integer] `json:"Slice,string"`,
        export array: [integer; 1] `json:"Array,string"`,
        export pointer_a: &integer `json:"PointerA,string"`,
        export pointer_b: &integer `json:"PointerB,string"`,
        export pointer_c: &&integer `json:"PointerC,string"`,
        export interface_a: any `json:"InterfaceA,string"`,
        export interface_b: any `json:"InterfaceB,string"`,
    }
    struct V2Types {
        export int: integer `json:"Int,string"`,
        export float: float `json:"Float,string"`,
        export pointer_a: &integer `json:"PointerA,string"`,
    }
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let in = AllTypes {
                string: "string",
                bool: true,
                int: 1,
                float: 1,
                map: { "Name": 1 },
                struct: struct { export field: integer `json:"Field"` } { field: 1 },
                slice: [1],
                array: ([integer; 1]) { 1 },
                pointer_a: nil,
                pointer_b: addr(1),
                pointer_c: addr(addr(1)),
                interface_a: nil,
                interface_b: 1,
            }
            let quote = function(s: string) -> string {
                let (b, _) = jsontext::append_quote(nil, s)
                return b as string
            }
            let quote_only_v1 = function(mutable s: string) -> string {
                if json.version == "v1" {
                    s = quote(s)
                }
                return s
            }
            let quote_only_v2 = function(mutable s: string) -> string {
                if json.version == "v2" {
                    s = quote(s)
                }
                return s
            }
            let want = strings::join([
                "{", "\"String\":" + quote_only_v1("\"string\"") + ",",
                "\"Bool\":" + quote_only_v1("true") + ",", "\"Int\":" + quote("1") + ",",
                "\"Float\":" + quote("1") + ",", "\"Map\":{\"Name\":1},", "\"Struct\":{\"Field\":1},",
                "\"Slice\":[1],", "\"Array\":[1],", "\"PointerA\":null,",
                "\"PointerB\":" + quote("1") + ",", "\"PointerC\":" + quote_only_v2("1") + ",",
                "\"InterfaceA\":null,", "\"InterfaceB\":" + quote_only_v2("1"), "}"
            ], "")
            let mutable got: [byte] = nil
            let mutable err: Error = nil
            if json.version == "v2" {
                (got, err) = jsonv2::marshal(in, jsonv1::report_errors_with_legacy_semantics(true))
            } else {
                (got, err) = json.marshal(in)
            }
            if err != nil {
                t.fatalf("json.Marshal error: %v", err)
            }
            if got as string != want {
                t.fatalf("json.Marshal = %s, want %s", got, want)
            }
        })
    }
    for json in json_packages {
        t.run(path::join("Unmarshal/Null", json.version), function(mutable t: &testing::T) {
            let mutable got = AllTypes {}
            let err = json.unmarshal("{\n\t\t\t\t\"Bool\":     \"null\",\n\t\t\t\t\"Int\":      \"null\",\n\t\t\t\t\"PointerA\": \"null\"\n\t\t\t}" as [byte], &got)
            when {
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Unmarshal error is nil, want non-nil")
                }
                not reflect::deep_equal(got, AllTypes {}) => {
                    t.fatalf("json.Unmarshal = %+v, want %+v", got, AllTypes {})
                }
            }
        })
        t.run(path::join("Unmarshal/Bool", json.version), function(mutable t: &testing::T) {
            let mutable got = AllTypes {}
            let want = ({string: AllTypes}) { "v1": AllTypes { bool: true }, "v2": AllTypes { bool: false } }[json.version]
            let err = json.unmarshal("{\"Bool\": \"true\"}" as [byte], &got)
            when {
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Unmarshal error is nil, want non-nil")
                }
                not reflect::deep_equal(got, want) => {
                    t.fatalf("json.Unmarshal = %v, want %v", got, want)
                }
            }
        })
        t.run(path::join("Unmarshal/Shallow", json.version), function(mutable t: &testing::T) {
            let mutable got = V2Types {}
            let want = V2Types { int: 1, pointer_a: addr(1) }
            let err = json.unmarshal("{\n\t\t\t\t\"Int\":      \"1\",\n\t\t\t\t\"PointerA\": \"1\"\n\t\t\t}" as [byte], &got)
            when {
                err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                not reflect::deep_equal(got, want) => {
                    t.fatalf("json.Unmarshal =\n%+v, want\n%+v", got, want)
                }
            }
        })
    }
}

// In v1, nil slices and maps are marshaled as a JSON null.
// In v2, nil slices and maps are marshaled as an empty JSON object or array.
// Users of v2 can opt into the v1 behavior by setting the
// `jsonv2::format_nil_slice_as_null` and `jsonv2::format_nil_map_as_null` options.
// JSON is a language-agnostic data interchange format.
// The fact that maps and slices are nil-able in Go is a semantic detail of the
// Go language. We should avoid leaking such details to the JSON representation.
// When JSON implementations leak language-specific details,
// it complicates transition to/from languages with different type systems.
// Furthermore, consider two related Go types: string and [byte].
// It's an asymmetric oddity of v1 that zero values of string and [byte] marshal
// as an empty JSON string for the former, while the latter as a JSON null.
// The non-zero values of those types always marshal as JSON strings.
// Related issues:
// https://go.dev/issue/27589
// https://go.dev/issue/37711
export function test_nil_slices_and_maps(mutable t: &testing::T) {
    struct Composites {
        export b: [byte] `json:"B"`,
        export s: [string] `json:"S"`,
        export m: {string: string} `json:"M"`,
    }
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let in: [Composites] = [Composites { b: nil as [byte], s: nil as [string], m: nil as {string: string} }, Composites { b: ([byte])::with_length(0), s: ([string])::with_length(0), m: ({string: string})::new() }]
            let want = ({string: string}) { "v1": "[{\"B\":null,\"S\":null,\"M\":null},{\"B\":\"\",\"S\":[],\"M\":{}}]", "v2": "[{\"B\":\"\",\"S\":[],\"M\":{}},{\"B\":\"\",\"S\":[],\"M\":{}}]" }[json.version]
            let (got, err) = json.marshal(in)
            if err != nil {
                t.fatalf("json.Marshal error: %v", err)
            }
            if got as string != want {
                t.fatalf("json.Marshal = %s, want %s", got, want)
            }
        })
    }
}

// In v1, unmarshaling into a Go array permits JSON arrays with any length.
// In v2, unmarshaling into a Go array requires that the JSON array
// have the exact same number of elements as the Go array.
// Go arrays are often used because the exact length has significant meaning.
// Ignoring this detail seems like a mistake. Also, the v1 behavior leads to
// silent data loss when excess JSON array elements are discarded.
export function test_arrays(mutable t: &testing::T) {
    for json in json_packages {
        t.run(path::join("Unmarshal/TooFew", json.version), function(mutable t: &testing::T) {
            let mutable got: [integer; 2] = ([integer; 2])::zero()
            let err = json.unmarshal("[1]" as [byte], &got)
            when {
                got != ([integer; 2]) { 1, 0 } => {
                    t.fatalf("json.Unmarshal = %v, want [1 0]", got)
                }
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Unmarshal error is nil, want non-nil")
                }
            }
        })
    }
    for json in json_packages {
        t.run(path::join("Unmarshal/TooMany", json.version), function(mutable t: &testing::T) {
            let mutable got: [integer; 2] = ([integer; 2])::zero()
            let err = json.unmarshal("[1,2,3]" as [byte], &got)
            when {
                got != ([integer; 2]) { 1, 2 } => {
                    t.fatalf("json.Unmarshal = %v, want [1 2]", got)
                }
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Unmarshal error is nil, want non-nil")
                }
            }
        })
    }
}

// In v1, byte arrays are treated as arrays of unsigned integers.
// In v2, byte arrays are treated as binary values (similar to [byte]).
// This is to make the behavior of [N]byte and [byte] more consistent.
// Users of v2 can opt into the v1 behavior by setting the
// `jsonv1::format_byte_array_as_array` option.
export function test_byte_arrays(mutable t: &testing::T) {
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let in = ([byte; 4]) { 1, 2, 3, 4 }
            let (got, err) = json.marshal(in)
            if err != nil {
                t.fatalf("json.Marshal error: %v", err)
            }
            let want = ({string: string}) { "v1": "[1,2,3,4]", "v2": "\"AQIDBA==\"" }[json.version]
            if got as string != want {
                t.fatalf("json.Marshal = %s, want %s", got, want)
            }
        })
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            let in = ({string: string}) { "v1": "[1,2,3,4]", "v2": "\"AQIDBA==\"" }[json.version]
            let mutable got: [byte; 4] = ([byte; 4])::zero()
            let err = json.unmarshal(in as [byte], &got)
            when {
                err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                got != ([byte; 4]) { 1, 2, 3, 4 } => {
                    t.fatalf("json.Unmarshal = %v, want [1 2 3 4]", got)
                }
            }
        })
    }
}

// CallCheck implements json.{Marshaler,Unmarshaler} on a pointer receiver.
export type CallCheck = string

// CallCheck.marshal_json always returns a JSON string with the literal "CALLED".
export function (&CallCheck).marshal_json() -> ([byte], Error) {
    return ("\"CALLED\"" as [byte], nil)
}

// CallCheck.unmarshal_json always stores a string with the literal "CALLED".
export function (mutable v: &CallCheck).unmarshal_json(_: [byte]) -> Error {
    *v = "CALLED"
    return nil
}

// In v1, the implementation is inconsistent about whether it calls
// MarshalJSON and UnmarshalJSON methods declared on pointer receivers
// when it has an unaddressable value (per reflect.Value.CanAddr) on hand.
// When marshaling, it never boxes the value on the heap to make it addressable,
// while it sometimes boxes values (e.g., for map entries) when unmarshaling.
// In v2, the implementation always calls MarshalJSON and UnmarshalJSON methods
// by boxing the value on the heap if necessary.
// The v1 behavior is surprising at best and buggy at worst.
// Unfortunately, it cannot be changed without breaking existing usages.
// Related issues:
// https://go.dev/issue/27722
// https://go.dev/issue/33993
// https://go.dev/issue/42508
export function test_pointer_receiver(mutable t: &testing::T) {
    struct Values {
        export s: [CallCheck] `json:"S"`,
        export a: [CallCheck; 1] `json:"A"`,
        export m: {string: CallCheck} `json:"M"`,
        export v: CallCheck `json:"V"`,
        export i: any `json:"I"`,
    }
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let cc: CallCheck = ""
            let in = Values { s: [cc], a: ([CallCheck; 1]) { cc }, m: { "": cc }, v: cc, i: cc }
            let want = ({string: string}) { "v1": "{\"S\":[\"CALLED\"],\"A\":[\"\"],\"M\":{\"\":\"\"},\"V\":\"\",\"I\":\"\"}", "v2": "{\"S\":[\"CALLED\"],\"A\":[\"CALLED\"],\"M\":{\"\":\"CALLED\"},\"V\":\"CALLED\",\"I\":\"CALLED\"}" }[json.version]
            let (got, err) = json.marshal(in)
            if err != nil {
                t.fatalf("json.Marshal error: %v", err)
            }
            if got as string != want {
                t.fatalf("json.Marshal = %s, want %s", got, want)
            }
        })
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            let in = "{\"S\":[\"\"],\"A\":[\"\"],\"M\":{\"\":\"\"},\"V\":\"\",\"I\":\"\"}"
            let called = "CALLED" as CallCheck
            let want = ({string: Values}) { "v1": Values { s: [called], a: ([CallCheck; 1]) { called }, m: { "": called }, v: called, i: "" }, "v2": Values { s: [called], a: ([CallCheck; 1]) { called }, m: { "": called }, v: called, i: called } }[json.version]
            let mutable got = Values {
                a: ([CallCheck; 1]) { "" as CallCheck },
                s: ["" as CallCheck],
                m: { "": "" as CallCheck },
                v: "" as CallCheck,
                i: "" as CallCheck,
            }
            {
                let err = json.unmarshal(in as [byte], &got)
                if err != nil {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
            }
            if not reflect::deep_equal(got, want) {
                t.fatalf("json.Unmarshal = %v, want %v", got, want)
            }
        })
    }
}

// In v1, maps are marshaled in a deterministic order.
// In v2, maps are marshaled in a non-deterministic order.
// The reason for the change is that v2 prioritizes performance and
// the guarantee that marshaling operates primarily in a streaming manner.
// The v2 API provides jsontext.Value.Canonicalize if stability is needed:
// (*jsontext.Value)(&b).Canonicalize()
// Related issue:
// https://go.dev/issue/7872
// https://go.dev/issue/33714
export function test_map_determinism(mutable t: &testing::T) {
    const ITERATIONS = 10
    let in: {integer: integer} = { 0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9 }
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let mutable outs = ({string: boolean})::new()
            for _ in 0..<ITERATIONS {
                let (b, err) = json.marshal(in)
                if err != nil {
                    t.fatalf("json.Marshal error: %v", err)
                }
                outs[b as string] = true
            }
            when {
                json.version == "v1" and outs.length() != 1 => {
                    t.fatalf("json.Marshal encoded to %d unique forms, expected 1", outs.length())
                }
                json.version == "v2" and outs.length() == 1 => {
                    t.logf("json.Marshal encoded to 1 unique form by chance; are you feeling lucky?")
                }
            }
        })
    }
}

// In v1, JSON string encoding escapes special characters related to HTML.
// In v2, JSON string encoding uses a normalized representation (per RFC 8785).
// Users of v2 can opt into the v1 behavior by setting EscapeForHTML and EscapeForJS.
// Escaping HTML-specific characters in a JSON library is a layering violation.
// It presumes that JSON is always used with HTML and ignores other
// similar classes of injection attacks (e.g., SQL injection).
// Users of JSON with HTML should either manually ensure that embedded JSON is
// properly escaped or be relying on a module like "github.com/google/safehtml"
// to handle safe interoperability of JSON and HTML.
export function test_escape_html(mutable t: &testing::T) {
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            const IN = "<script> console.log(\"Hello, world!\"); </script>"
            let (got, err) = json.marshal(IN)
            if err != nil {
                t.fatalf("json.Marshal error: %v", err)
            }
            let want = ({string: string}) { "v1": "\"\\u003cscript\\u003e console.log(\\\"Hello, world!\\\"); \\u003c/script\\u003e\"", "v2": "\"<script> console.log(\\\"Hello, world!\\\"); </script>\"" }[json.version]
            if got as string != want {
                t.fatalf("json.Marshal = %s, want %s", got, want)
            }
        })
    }
}

// In v1, JSON serialization silently ignored invalid UTF-8 by
// replacing such bytes with the Unicode replacement character.
// In v2, JSON serialization reports an error if invalid UTF-8 is encountered.
// Users of v2 can opt into the v1 behavior by setting [AllowInvalidUTF8].
// Silently allowing invalid UTF-8 causes data corruption that can be difficult
// to detect until it is too late. Once it has been discovered, strict UTF-8
// behavior sometimes cannot be enabled since other logic may be depending
// on the current behavior due to Hyrum's Law.
// Tim Bray, the author of RFC 8259 recommends that implementations should
// go beyond RFC 8259 and instead target compliance with RFC 7493,
// which makes strict decisions about behavior left undefined in RFC 8259.
// In particular, RFC 7493 rejects the presence of invalid UTF-8.
// See https://www.tbray.org/ongoing/When/201x/2017/12/14/RFC-8259-STD-90
export function test_invalid_utf8(mutable t: &testing::T) {
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let (got, err) = json.marshal("\xff")
            when {
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Marshal error: %v", err)
                }
                json.version == "v1" and (got as string) != "\"\ufffd\"" => {
                    t.fatalf("json.Marshal = %s, want %q", got, "\ufffd")
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Marshal error is nil, want non-nil")
                }
            }
        })
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            const IN = "\"\xff\""
            let mutable got: string = ""
            let err = json.unmarshal(IN as [byte], &got)
            when {
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                json.version == "v1" and got != "\ufffd" => {
                    t.fatalf("json.Unmarshal = %q, want \"\\ufffd\"", got)
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Unmarshal error is nil, want non-nil")
                }
            }
        })
    }
}

// In v1, duplicate JSON object names are permitted by default where
// they follow the inconsistent and difficult-to-explain merge semantics of v1.
// In v2, duplicate JSON object names are rejected by default where
// they follow the merge semantics of v2 based on RFC 7396.
// Users of v2 can opt into the v1 behavior by setting [AllowDuplicateNames].
// Per RFC 8259, the handling of duplicate names is left as undefined behavior.
// Rejecting such inputs is within the realm of valid behavior.
// Tim Bray, the author of RFC 8259 recommends that implementations should
// go beyond RFC 8259 and instead target compliance with RFC 7493,
// which makes strict decisions about behavior left undefined in RFC 8259.
// In particular, RFC 7493 rejects the presence of duplicate object names.
// See https://www.tbray.org/ongoing/When/201x/2017/12/14/RFC-8259-STD-90
// The lack of duplicate name rejection has correctness implications where
// roundtrip unmarshal/marshal do not result in semantically equivalent JSON.
// This is surprising behavior for users when they accidentally
// send JSON objects with duplicate names.
// The lack of duplicate name rejection may have security implications since it
// becomes difficult for a security tool to validate the semantic meaning of a
// JSON object since meaning is undefined in the presence of duplicate names.
// See https://labs.bishopfox.com/tech-blog/an-exploration-of-json-interoperability-vulnerabilities
// Related issue:
// https://go.dev/issue/48298
export function test_duplicate_names(mutable t: &testing::T) {
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            const IN = "{\"Name\":1,\"Name\":2}"
            let mutable got = struct { export name: integer `json:"Name"` } {}
            let err = json.unmarshal(IN as [byte], &got)
            when {
                json.version == "v1" and err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                json.version == "v1" and got != struct { export name: integer `json:"Name"` } { name: 2 } => {
                    t.fatalf("json.Unmarshal = %v, want {2}", got)
                }
                json.version == "v2" and err == nil => {
                    t.fatal("json.Unmarshal error is nil, want non-nil")
                }
            }
        })
    }
}

// In v1, unmarshaling a JSON null into a non-empty value was inconsistent
// in that sometimes it would be ignored and other times clear the value.
// In v2, unmarshaling a JSON null into a non-empty value would consistently
// always clear the value regardless of the value's type.
// The purpose of this change is to have consistent behavior with how JSON nulls
// are handled during Unmarshal. This semantic detail has no effect
// when Unmarshaling into a empty value.
// Related issues:
// https://go.dev/issue/22177
// https://go.dev/issue/33835
export function test_merge_null(mutable t: &testing::T) {
    struct Types {
        export bool: boolean `json:"Bool"`,
        export string: string `json:"String"`,
        export bytes: [byte] `json:"Bytes"`,
        export int: integer `json:"Int"`,
        export map: {string: string} `json:"Map"`,
        export struct: struct { export field: string `json:"Field"` } `json:"Struct"`,
        export slice: [string] `json:"Slice"`,
        export array: [string; 1] `json:"Array"`,
        export pointer: &string `json:"Pointer"`,
        export interface: any `json:"Interface"`,
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            let mutable in = Types {
                bool: true,
                string: "old",
                bytes: "old" as [byte],
                int: 1234,
                map: { "old": "old" },
                struct: struct { export field: string `json:"Field"` } { field: "old" },
                slice: ["old"],
                array: ([string; 1]) { "old" },
                pointer: &string::zero(),
                interface: "old",
            }
            {
                let err = json.unmarshal("{\n\t\t\t\t\"Bool\":      null,\n\t\t\t\t\"String\":    null,\n\t\t\t\t\"Bytes\":     null,\n\t\t\t\t\"Int\":       null,\n\t\t\t\t\"Map\":       null,\n\t\t\t\t\"Struct\":    null,\n\t\t\t\t\"Slice\":     null,\n\t\t\t\t\"Array\":     null,\n\t\t\t\t\"Pointer\":   null,\n\t\t\t\t\"Interface\": null\n\t\t\t}" as [byte], &in)
                if err != nil {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
            }
            let want = ({string: Types}) { "v1": Types {
                bool: true,
                string: "old",
                int: 1234,
                struct: struct { export field: string `json:"Field"` } { field: "old" },
                array: ([string; 1]) { "old" },
            }, "v2": Types {} }[json.version]
            if not reflect::deep_equal(in, want) {
                t.fatalf("json.Unmarshal = %+v, want %+v", in, want)
            }
        })
    }
}

// In v1, merge semantics are inconsistent and difficult to explain.
// In v2, merge semantics replaces the destination value for anything
// other than a JSON object, and recursively merges JSON objects.
// Merge semantics in v1 are inconsistent and difficult to explain
// largely because the behavior came about organically, rather than
// having a principled approach to how the semantics should operate.
// In v2, merging follows behavior based on RFC 7396.
// Related issues:
// https://go.dev/issue/21092
// https://go.dev/issue/26946
// https://go.dev/issue/27172
// https://go.dev/issue/30701
// https://go.dev/issue/31924
// https://go.dev/issue/43664
export function test_merge_composite(mutable t: &testing::T) {
    struct Tuple {
        export old: boolean `json:"Old"`,
        export new: boolean `json:"New"`,
    }
    struct Composites {
        export slice: [Tuple] `json:"Slice"`,
        export array: [Tuple; 1] `json:"Array"`,
        export map: {string: Tuple} `json:"Map"`,
        export map_pointer: {string: &Tuple} `json:"MapPointer"`,
        export struct: struct { export tuple: Tuple `json:"Tuple"` } `json:"Struct"`,
        export struct_pointer: &struct { export tuple: Tuple `json:"Tuple"` } `json:"StructPointer"`,
        export interface: any `json:"Interface"`,
        export interface_pointer: any `json:"InterfacePointer"`,
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            let mutable in = Composites {
                slice: ([Tuple]) { Tuple { old: true }, Tuple { old: true } }[..<1],
                array: ([Tuple; 1]) { Tuple { old: true } },
                map: { "Tuple": Tuple { old: true } },
                map_pointer: { "Tuple": &Tuple { old: true } },
                struct: struct { export tuple: Tuple `json:"Tuple"` } { tuple: Tuple { old: true } },
                struct_pointer: &struct { export tuple: Tuple `json:"Tuple"` } { tuple: Tuple { old: true } },
                interface: Tuple { old: true },
                interface_pointer: &Tuple { old: true },
            }
            {
                let err = json.unmarshal("{\n\t\t\t\t\"Slice\":            [{\"New\":true}, {\"New\":true}],\n\t\t\t\t\"Array\":            [{\"New\":true}],\n\t\t\t\t\"Map\":              {\"Tuple\": {\"New\":true}},\n\t\t\t\t\"MapPointer\":       {\"Tuple\": {\"New\":true}},\n\t\t\t\t\"Struct\":           {\"Tuple\": {\"New\":true}},\n\t\t\t\t\"StructPointer\":    {\"Tuple\": {\"New\":true}},\n\t\t\t\t\"Interface\":        {\"New\":true},\n\t\t\t\t\"InterfacePointer\": {\"New\":true}\n\t\t\t}" as [byte], &in)
                if err != nil {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
            }
            let mutable merged = Tuple { old: true, new: true }
            let mutable replaced = Tuple { old: false, new: true }
            let want = ({string: Composites}) { "v1": Composites {
                slice: [merged, merged],
                array: ([Tuple; 1]) { merged },
                map: { "Tuple": replaced },
                map_pointer: { "Tuple": &replaced },
                struct: struct { export tuple: Tuple `json:"Tuple"` } { tuple: merged },
                struct_pointer: &struct { export tuple: Tuple `json:"Tuple"` } { tuple: merged },
                interface: ({string: any}) { "New": true },
                interface_pointer: &merged,
            }, "v2": Composites {
                slice: [replaced, replaced],
                array: ([Tuple; 1]) { replaced },
                map: { "Tuple": merged },
                map_pointer: { "Tuple": &merged },
                struct: struct { export tuple: Tuple `json:"Tuple"` } { tuple: merged },
                struct_pointer: &struct { export tuple: Tuple `json:"Tuple"` } { tuple: merged },
                interface: merged,
                interface_pointer: &merged,
            } }[json.version]
            if not reflect::deep_equal(in, want) {
                t.fatalf("json.Unmarshal = %+v, want %+v", in, want)
            }
        })
    }
}

// In v1, there was no special support for time.Duration,
// which resulted in that type simply being treated as a signed integer.
// In v2, there is now first-class support for time.Duration, where the type is
// formatted and parsed using time.Duration.String and time.ParseDuration.
// Users of v2 can opt into the v1 behavior by setting the
// `jsonv1::format_duration_as_nano` option.
// Related issue:
// https://go.dev/issue/10275
export function test_time_durations(mutable t: &testing::T) {
    t.skip_now()
    for json in json_packages {
        t.run(path::join("Marshal", json.version), function(mutable t: &testing::T) {
            let (got, err) = json.marshal(time::MINUTE)
            when {
                err != nil => {
                    t.fatalf("json.Marshal error: %v", err)
                }
                json.version == "v1" and (got as string) != "60000000000" => {
                    t.fatalf("json.Marshal = %s, want 60000000000", got)
                }
                json.version == "v2" and (got as string) != "\"1m0s\"" => {
                    t.fatalf("json.Marshal = %s, want \"1m0s\"", got)
                }
            }
        })
    }
    for json in json_packages {
        t.run(path::join("Unmarshal", json.version), function(mutable t: &testing::T) {
            let in = ({string: string}) { "v1": "60000000000", "v2": "\"1m0s\"" }[json.version]
            let mutable got: time::Duration = 0
            let err = json.unmarshal(in as [byte], &got)
            when {
                err != nil => {
                    t.fatalf("json.Unmarshal error: %v", err)
                }
                got != time::MINUTE => {
                    t.fatalf("json.Unmarshal = %v, want 1m0s", got)
                }
            }
        })
    }
}

// In v1, non-empty structs without any JSON serializable fields are permitted.
// In v2, non-empty structs without any JSON serializable fields are rejected.
// The purpose of this change is to avoid a common pitfall for new users
// where they expect JSON serialization to handle unexported fields.
// However, this does not work since Go reflection does not
// provide the package the ability to mutate such fields.
// Rejecting unserializable structs in v2 is intended to be a clear signal
// that the type is not supposed to be serialized.
export function test_empty_structs(mutable t: &testing::T) {
    let never_val = function(_: string) -> boolean {
        return false
    }
    let only_v2 = function(v: string) -> boolean {
        return v == "v2"
    }
    let values: [struct { in: any, want_error: (string) -> boolean }] = [struct { in: any, want_error: (string) -> boolean } { in: addr(struct {}), want_error: never_val }, struct { in: any, want_error: (string) -> boolean } { in: errors::new("error"), want_error: only_v2 }, struct { in: any, want_error: (string) -> boolean } { in: addr(struct { export exported: integer `json:"Exported"`, unexported: integer } {}), want_error: never_val }]
    for json in json_packages {
        t.run("Marshal", function(mutable t: &testing::T) {
            for value in values {
                let want_error = value.want_error(json.version)
                let (_, err) = json.marshal(value.in)
                when {
                    err == nil and want_error => {
                        t.fatalf("json.Marshal error is nil, want non-nil")
                    }
                    err != nil and not want_error => {
                        t.fatalf("json.Marshal error: %v", err)
                    }
                }
            }
        })
    }
    for json in json_packages {
        t.run("Unmarshal", function(mutable t: &testing::T) {
            for value in values {
                let want_error = value.want_error(json.version)
                let out = reflect::new(reflect::type_of(value.in).elem()).interface()
                let err = json.unmarshal("{}" as [byte], out)
                when {
                    err == nil and want_error => {
                        t.fatalf("json.Unmarshal error is nil, want non-nil")
                    }
                    err != nil and not want_error => {
                        t.fatalf("json.Unmarshal error: %v", err)
                    }
                }
            }
        })
    }
}

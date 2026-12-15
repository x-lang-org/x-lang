// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.1 — src/encoding/json/v2/fields_test.x
module json

import encoding
import errors
import reflect
import testing
import encoding.json.internal.jsontest
import encoding.json.jsontext

struct Unexported {}

export function test_make_struct_fields(mutable t_1: &testing::T) {
    struct Embed {
        export foo: string,
    }
    struct Recursive {
        export a: string,
        export recursive: &Recursive `json:",embed"`,
        export b: string,
    }
    type MapStringAny = {string: any}
    let tests: [struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error }] = [struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("Names"), in: struct { export f1: string, export f2: string `json:"-"`, export f3: string `json:"json_name"`, f3_2: string, export f5: string `json:"json_name_nocase,case:ignore"` } {}, want: StructFields { flattened: [StructField { id: 0, index: [0], typ: string_type, field_options: FieldOptions { name: "F1", quoted_name: "\"F1\"" } }, StructField {
        id: 1,
        index: [2],
        typ: string_type,
        field_options: FieldOptions { name: "json_name", quoted_name: "\"json_name\"", has_name: true },
    }, StructField {
        id: 2,
        index: [4],
        typ: string_type,
        field_options: FieldOptions { name: "json_name_nocase", quoted_name: "\"json_name_nocase\"", has_name: true, casing: CASE_IGNORE },
    }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("BreadthFirstSearch"), in: struct { export l1_a: string, export l1_b: struct { export l2_a: string, export l2_b: struct { export l3_a: string } `json:",embed"`, export l2_c: string } `json:",embed"`, export l1_c: string, export l1_d: struct { export l2_d: string, export l2_e: struct { export l3_b: string } `json:",embed"`, export l2_f: string } `json:",embed"`, export l1_e: string } {}, want: StructFields { flattened: [StructField { id: 0, index: [0], typ: string_type, field_options: FieldOptions { name: "L1A", quoted_name: "\"L1A\"" } }, StructField {
        id: 3,
        index: [1, 0],
        typ: string_type,
        field_options: FieldOptions { name: "L2A", quoted_name: "\"L2A\"" },
    }, StructField {
        id: 7,
        index: [1, 1, 0],
        typ: string_type,
        field_options: FieldOptions { name: "L3A", quoted_name: "\"L3A\"" },
    }, StructField {
        id: 4,
        index: [1, 2],
        typ: string_type,
        field_options: FieldOptions { name: "L2C", quoted_name: "\"L2C\"" },
    }, StructField { id: 1, index: [2], typ: string_type, field_options: FieldOptions { name: "L1C", quoted_name: "\"L1C\"" } }, StructField {
        id: 5,
        index: [3, 0],
        typ: string_type,
        field_options: FieldOptions { name: "L2D", quoted_name: "\"L2D\"" },
    }, StructField {
        id: 8,
        index: [3, 1, 0],
        typ: string_type,
        field_options: FieldOptions { name: "L3B", quoted_name: "\"L3B\"" },
    }, StructField {
        id: 6,
        index: [3, 2],
        typ: string_type,
        field_options: FieldOptions { name: "L2F", quoted_name: "\"L2F\"" },
    }, StructField { id: 2, index: [4], typ: string_type, field_options: FieldOptions { name: "L1E", quoted_name: "\"L1E\"" } }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("NameResolution"), in: struct { export x1: struct { export x: struct { export a: string, export b: string, export d: string } `json:",embed"` } `json:",embed"`, export x2: struct { export x: struct { export b: string, export c: string, export d: string } `json:",embed"` } `json:",embed"`, export a: string, export d: string } {}, want: StructFields { flattened: [StructField {
        id: 2,
        index: [1, 0, 1],
        typ: string_type,
        field_options: FieldOptions { name: "C", quoted_name: "\"C\"" },
    }, StructField { id: 0, index: [2], typ: string_type, field_options: FieldOptions { name: "A", quoted_name: "\"A\"" } }, StructField { id: 1, index: [3], typ: string_type, field_options: FieldOptions { name: "D", quoted_name: "\"D\"" } }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("NameResolution/ExplicitNameUniquePrecedence"), in: struct { export x1: struct { export a: string } `json:",embed"`, export x2: struct { export a: string `json:"A"` } `json:",embed"`, export x3: struct { export a: string } `json:",embed"` } {}, want: StructFields { flattened: [StructField {
        id: 0,
        index: [1, 0],
        typ: string_type,
        field_options: FieldOptions { has_name: true, name: "A", quoted_name: "\"A\"" },
    }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("NameResolution/ExplicitNameCancelsOut"), in: struct { export x1: struct { export a: string } `json:",embed"`, export x2: struct { export a: string `json:"A"` } `json:",embed"`, export x3: struct { export a: string `json:"A"` } `json:",embed"` } {}, want: StructFields { flattened: ([StructField])::with_length(0) } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("Embed/Implicit"), in: struct { export embed: Embed } {}, want: StructFields { flattened: [StructField {
        id: 0,
        index: [0, 0],
        typ: string_type,
        field_options: FieldOptions { name: "Foo", quoted_name: "\"Foo\"" },
    }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("Embed/Explicit"), in: struct { export embed: Embed `json:",embed"` } {}, want: StructFields { flattened: [StructField {
        id: 0,
        index: [0, 0],
        typ: string_type,
        field_options: FieldOptions { name: "Foo", quoted_name: "\"Foo\"" },
    }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("Recursive"), in: struct { export a: string, export recursive: Recursive `json:",embed"`, export c: string } {}, want: StructFields { flattened: [StructField { id: 0, index: [0], typ: string_type, field_options: FieldOptions { name: "A", quoted_name: "\"A\"" } }, StructField { id: 2, index: [1, 2], typ: string_type, field_options: FieldOptions { name: "B", quoted_name: "\"B\"" } }, StructField { id: 1, index: [2], typ: string_type, field_options: FieldOptions { name: "C", quoted_name: "\"C\"" } }] } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("EmbeddedFallback/Cancelation"), in: struct { export x1: struct { export x: jsontext::Value `json:",embed"` } `json:",embed"`, export x2: struct { export x: {string: any} `json:",embed"` } `json:",embed"` } {}, want: StructFields {} }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("EmbeddedFallback/Precedence"), in: struct { export x1: struct { export x: jsontext::Value `json:",embed"` } `json:",embed"`, export x2: struct { export x: {string: any} `json:",embed"` } `json:",embed"`, export x: {string: jsontext::Value} `json:",embed"` } {}, want: StructFields { embedded_fallback: &StructField {
        id: 0,
        index: [2],
        typ: t<{string: jsontext::Value}>(),
        field_options: FieldOptions { name: "X", quoted_name: "\"X\"", embed: true },
    } } }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbeddedFallback/InvalidImplicit"),
        in: struct { export map_string_any: MapStringAny } {},
        want: StructFields { flattened: [StructField {
            id: 0,
            index: [0],
            typ: reflect::type_of(nil as MapStringAny),
            field_options: FieldOptions { name: "MapStringAny", quoted_name: "\"MapStringAny\"" },
        }] },
        want_err: errors::new("embedded Go struct field MapStringAny of non-struct type must be explicitly given a JSON name"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("DuplicateName"),
        in: struct { export a: string `json:"same"`, export b: string `json:"same"` } {},
        want: StructFields { flattened: ([StructField])::with_length(0) },
        want_err: errors::new("Go struct fields A and B conflict over JSON object name \"same\""),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("EmbedWithOptions"), in: struct { export a: struct {} `json:",embed,omitempty"` } {}, want_err: errors::new("Go struct field A cannot have any options other than `embed` specified") }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("UnknownWithOptions"),
        in: struct { export a: {string: any} `json:",embed,omitempty"` } {},
        want: StructFields { embedded_fallback: &StructField { index: [0], typ: reflect::type_for<{string: any}>(), field_options: FieldOptions { name: "A", quoted_name: "\"A\"", embed: true } } },
        want_err: errors::new("Go struct field A cannot have any options other than `embed` specified"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedTextMarshaler"),
        in: struct { export a: struct { export text_marshaler: encoding::TextMarshaler } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<encoding::TextMarshaler>(), field_options: FieldOptions { name: "TextMarshaler", quoted_name: "\"TextMarshaler\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { encoding.TextMarshaler } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedTextAppender"),
        in: struct { export a: struct { export text_appender: encoding::TextAppender } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<encoding::TextAppender>(), field_options: FieldOptions { name: "TextAppender", quoted_name: "\"TextAppender\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { encoding.TextAppender } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedJSONMarshaler"),
        in: struct { export a: struct { export marshaler: Marshaler } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<Marshaler>(), field_options: FieldOptions { name: "Marshaler", quoted_name: "\"Marshaler\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { json.Marshaler } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedJSONMarshalerTo"),
        in: struct { export a: struct { export marshaler_to: MarshalerTo } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<MarshalerTo>(), field_options: FieldOptions { name: "MarshalerTo", quoted_name: "\"MarshalerTo\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { json.MarshalerTo } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedTextUnmarshaler"),
        in: struct { export a: &struct { export text_unmarshaler: encoding::TextUnmarshaler } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<encoding::TextUnmarshaler>(), field_options: FieldOptions { name: "TextUnmarshaler", quoted_name: "\"TextUnmarshaler\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { encoding.TextUnmarshaler } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedJSONUnmarshaler"),
        in: struct { export a: &struct { export unmarshaler: Unmarshaler } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<Unmarshaler>(), field_options: FieldOptions { name: "Unmarshaler", quoted_name: "\"Unmarshaler\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { json.Unmarshaler } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedJSONUnmarshalerFrom"),
        in: struct { export a: struct { export unmarshaler_from: UnmarshalerFrom } `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0, 0], typ: reflect::type_for<UnmarshalerFrom>(), field_options: FieldOptions { name: "UnmarshalerFrom", quoted_name: "\"UnmarshalerFrom\"" } }] },
        want_err: errors::new("embedded Go struct field A of type struct { json.UnmarshalerFrom } must not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedUnsupported/MapIntKey"),
        in: struct { export a: {integer: any} `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0], typ: reflect::type_for<{integer: any}>(), field_options: FieldOptions { name: "A", quoted_name: "\"A\"", embed: true } }] },
        want_err: errors::new("embedded Go struct field A of type map[int]interface {} must be a Go struct, Go map of string key, or jsontext.Value"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedUnsupported/MapTextMarshalerStringKey"),
        in: struct { export a: {NocaseString: any} `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0], typ: reflect::type_for<{NocaseString: any}>(), field_options: FieldOptions { name: "A", quoted_name: "\"A\"", embed: true } }] },
        want_err: errors::new("embedded map field A of type map[json.nocaseString]interface {} must have a string key that does not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedUnsupported/MapMarshalerStringKey"),
        in: struct { export a: {StringMarshalEmpty: any} `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0], typ: reflect::type_for<{StringMarshalEmpty: any}>(), field_options: FieldOptions { name: "A", quoted_name: "\"A\"", embed: true } }] },
        want_err: errors::new("embedded map field A of type map[json.stringMarshalEmpty]interface {} must have a string key that does not implement marshal or unmarshal methods"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } {
        name: jsontest::name("EmbedUnsupported/DoublePointer"),
        in: struct { export a: &&struct {} `json:",embed"` } {},
        want: StructFields { flattened: [StructField { index: [0], typ: reflect::type_for<&&struct {}>(), field_options: FieldOptions { name: "A", quoted_name: "\"A\"", embed: true } }] },
        want_err: errors::new("embedded Go struct field A of type *struct {} must be a Go struct, Go map of string key, or jsontext.Value"),
    }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("DuplicateEmbed"), in: struct { export a: {string: any} `json:",embed"`, export b: jsontext::Value `json:",embed"` } {}, want_err: errors::new("embedded Go struct fields A and B cannot both be a Go map or jsontext.Value") }, struct { name: jsontest::CaseName, in: any, want: StructFields, want_err: Error } { name: jsontest::name("DuplicateEmbedEmbed"), in: struct { export a: MapStringAny `json:",embed"`, export b: jsontext::Value `json:",embed"` } {}, want_err: errors::new("embedded Go struct fields A and B cannot both be a Go map or jsontext.Value") }]
    for tt in tests {
        t_1.run(tt.name.name, function(mutable t_1: &testing::T) {
            let (mutable got, err) = make_struct_fields(reflect::type_of(tt.in))
            let mutable pointers = ({&StructField: boolean})::new()
            for i in 0..<got.flattened.length() {
                pointers[&got.flattened[i]] = true
            }
            for f in got.by_actual_name.values() {
                if not pointers[f] {
                    t_1.errorf("%s: byActualName pointer not in flattened", tt.name.where)
                }
            }
            for fs in got.by_folded_name.values() {
                for f in fs {
                    if not pointers[f] {
                        t_1.errorf("%s: byFoldedName pointer not in flattened", tt.name.where)
                    }
                }
            }
            for i in 0..<got.flattened.length() {
                got.flattened[i].fncs = nil
                got.flattened[i].is_empty = nil
            }
            if got.embedded_fallback != nil {
                got.embedded_fallback.fncs = nil
                got.embedded_fallback.is_empty = nil
            }
            tt.want.by_actual_name = ({string: &StructField})::new()
            for i in 0..<tt.want.flattened.length() {
                let f = &tt.want.flattened[i]
                tt.want.by_actual_name[f.field_options.name] = f
            }
            tt.want.by_folded_name = ({string: [&StructField]})::new()
            for (i, f) in tt.want.flattened {
                let folded_name = fold_name(f.field_options.name as [byte]) as string
                tt.want.by_folded_name[folded_name] = tt.want.by_folded_name[folded_name].appending(&tt.want.flattened[i])
            }
            let mutable got_err: Error = nil
            if err != nil {
                got_err = err.err
            }
            tt.want.reindex()
            if not reflect::deep_equal(got, tt.want) or not reflect::deep_equal(got_err, tt.want_err) {
                t_1.errorf("%s: makeStructFields(%T):\n\tgot  (%v, %v)\n\twant (%v, %v)", tt.name.where, tt.in, got, got_err, tt.want, tt.want_err)
            }
        })
    }
}

export function test_parse_tag_options(mutable t: &testing::T) {
    let tests: [struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error }] = [struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("GoName"), in: struct { export field_name: integer } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("GoNameWithOptions"), in: struct { export field_name: integer `json:",embed"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", embed: true } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("Empty"), in: struct { export v: integer `json:""` } {}, want_opts: FieldOptions { name: "V", quoted_name: "\"V\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("Unexported"),
        in: struct { v: integer `json:"Hello"` } {},
        want_ignored: true,
        want_err: errors::new("unexported Go struct field v cannot have non-ignored `json:\"Hello\"` tag"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("UnexportedEmpty"),
        in: struct { v: integer `json:""` } {},
        want_ignored: true,
        want_err: errors::new("unexported Go struct field v cannot have non-ignored `json:\"\"` tag"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("EmbedUnexported"), in: struct { unexported: Unexported } {}, want_opts: FieldOptions { name: "unexported", quoted_name: "\"unexported\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("Ignored"), in: struct { export v: integer `json:"-"` } {}, want_ignored: true }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("IgnoredEmbedUnexported"), in: struct { unexported: Unexported `json:"-"` } {}, want_ignored: true }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("DashComma"),
        in: struct { export v: integer `json:"-,"` } {},
        want_opts: FieldOptions { has_name: true, name: "-", quoted_name: "\"-\"" },
        want_err: errors::new("Go struct field V has malformed `json` tag: invalid trailing ',' character"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("LatinPunctuationName"), in: struct { export v: integer `json:"$%-/"` } {}, want_opts: FieldOptions { has_name: true, name: "$%-/", quoted_name: "\"$%-/\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("LatinDigitsName"), in: struct { export v: integer `json:"0123456789"` } {}, want_opts: FieldOptions { has_name: true, name: "0123456789", quoted_name: "\"0123456789\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("LatinUppercaseName"), in: struct { export v: integer `json:"ABCDEFGHIJKLMOPQRSTUVWXYZ"` } {}, want_opts: FieldOptions { has_name: true, name: "ABCDEFGHIJKLMOPQRSTUVWXYZ", quoted_name: "\"ABCDEFGHIJKLMOPQRSTUVWXYZ\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("LatinLowercaseName"), in: struct { export v: integer `json:"abcdefghijklmnopqrstuvwxyz_"` } {}, want_opts: FieldOptions { has_name: true, name: "abcdefghijklmnopqrstuvwxyz_", quoted_name: "\"abcdefghijklmnopqrstuvwxyz_\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("GreekName"), in: struct { export v: string `json:"Ελλάδα"` } {}, want_opts: FieldOptions { has_name: true, name: "Ελλάδα", quoted_name: "\"Ελλάδα\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("ChineseName"), in: struct { export v: string `json:"世界"` } {}, want_opts: FieldOptions { has_name: true, name: "世界", quoted_name: "\"世界\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("PercentSlashName"), in: struct { export v: integer `json:"text/html%"` } {}, want_opts: FieldOptions { has_name: true, name: "text/html%", quoted_name: "\"text/html%\"" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("PunctuationName"), in: struct { export v: string `json:"!#$%&()*+-./:;<=>?@[]^_{|}~ "` } {}, want_opts: FieldOptions {
        has_name: true,
        name: "!#$%&()*+-./:;<=>?@[]^_{|}~ ",
        quoted_name: "\"!#$%&()*+-./:;<=>?@[]^_{|}~ \"",
        name_need_escape: true,
    } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("SingleComma"),
        in: struct { export v: integer `json:","` } {},
        want_opts: FieldOptions { name: "V", quoted_name: "\"V\"" },
        want_err: errors::new("Go struct field V has malformed `json` tag: invalid trailing ',' character"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("SuperfluousCommas"),
        in: struct { export v: integer `json:",,,,\"\",,embed,,,,,"` } {},
        want_opts: FieldOptions { name: "V", quoted_name: "\"V\"", embed: true },
        want_err: errors::new("Go struct field V has malformed `json` tag: invalid character ',' at start of option (expecting Unicode letter)"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("CaseAloneOption"),
        in: struct { export field_name: integer `json:",case"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName is missing value for `case` tag option; specify `case:ignore` or `case:strict` instead"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("CaseIgnoreOption"), in: struct { export field_name: integer `json:",case:ignore"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", casing: CASE_IGNORE } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("CaseStrictOption"), in: struct { export field_name: integer `json:",case:strict"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", casing: CASE_STRICT } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("CaseUnknownOption"),
        in: struct { export field_name: integer `json:",case:unknown"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName has unknown `case:unknown` tag value"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("CaseQuotedOption"),
        in: struct { export field_name: integer `json:",case:'ignore'"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName has malformed value for `case` tag option: invalid character '\\'' at start of option (expecting Unicode letter)"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("BothCaseOptions"),
        in: struct { export field_name: integer `json:",case:ignore,case:strict"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", casing: CASE_IGNORE | CASE_STRICT },
        want_err: errors::new("Go struct field FieldName cannot have both `case:ignore` and `case:strict` tag options"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("EmbedOption"), in: struct { export field_name: integer `json:",embed"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", embed: true } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("OmitZeroOption"), in: struct { export field_name: integer `json:",omitzero"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", omitzero: true } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("OmitEmptyOption"), in: struct { export field_name: integer `json:",omitempty"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", omitempty: true } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("StringOption"), in: struct { export field_name: integer `json:",string"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", string: true } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("FormatOptionEqual"),
        in: struct { export field_name: integer `json:",format=fizzbuzz"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName is missing value for `format` tag option"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("FormatOptionColon"), in: struct { export field_name: integer `json:",format:fizzbuzz"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", format: "fizzbuzz" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("FormatOptionQuoted"), in: struct { export field_name: integer `json:",format:'2006-01-02'"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", format: "2006-01-02" } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("FormatOptionInvalid"),
        in: struct { export field_name: integer `json:",format:'2006-01-02"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName has malformed value for `format` tag option: single-quoted string not terminated: '2006-01-0..."),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("FormatOptionNotLast"),
        in: struct { export field_name: integer `json:",format:alpha,ordered"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", format: "alpha" },
        want_err: errors::new("Go struct field FieldName has `format` tag option that was not specified last"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("AllOptions"), in: struct { export field_name: integer `json:",case:ignore,embed,omitzero,omitempty,string,format:format"` } {}, want_opts: FieldOptions {
        name: "FieldName",
        quoted_name: "\"FieldName\"",
        casing: CASE_IGNORE,
        embed: true,
        omitzero: true,
        omitempty: true,
        string: true,
        format: "format",
    } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("AllOptionsCaseSensitive"),
        in: struct { export field_name: integer `json:",CASE:IGNORE,INLINE,UNKNOWN,OMITZERO,OMITEMPTY,STRING,FORMAT:FORMAT"` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName has invalid appearance of `CASE` tag option; specify `case` instead"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } {
        name: jsontest::name("AllOptionsSpaceSensitive"),
        in: struct { export field_name: integer `json:", case:ignore , embed , omitzero , omitempty , string , format:format "` } {},
        want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"" },
        want_err: errors::new("Go struct field FieldName has malformed `json` tag: invalid character ' ' at start of option (expecting Unicode letter)"),
    }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("UnknownTagOption"), in: struct { export field_name: integer `json:",embed,whoknows,string"` } {}, want_opts: FieldOptions { name: "FieldName", quoted_name: "\"FieldName\"", embed: true, string: true } }, struct { name: jsontest::CaseName, in: any, want_opts: FieldOptions, want_ignored: boolean, want_err: Error } { name: jsontest::name("MisnamedTag"), in: struct { export v: integer `jsom:"Misnamed"` } {}, want_opts: FieldOptions { name: "V", quoted_name: "\"V\"" } }]
    for tt in tests {
        t.run(tt.name.name, function(mutable t: &testing::T) {
            let fs = reflect::type_of(tt.in).field(0)
            let (got_opts, got_ignored, got_err) = parse_field_options(fs)
            if not reflect::deep_equal(got_opts, tt.want_opts) or got_ignored != tt.want_ignored or not reflect::deep_equal(got_err, tt.want_err) {
                t.errorf("%s: parseFieldOptions(%T) = (\n\t%v,\n\t%v,\n\t%v\n), want (\n\t%v,\n\t%v,\n\t%v\n)", tt.name.where, tt.in, got_opts, got_ignored, got_err, tt.want_opts, tt.want_ignored, tt.want_err)
            }
        })
    }
}

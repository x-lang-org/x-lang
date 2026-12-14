// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/value_test.go
module jsontext

import io
import strings
import testing
import encoding.json.internal.jsontest
import encoding.json.internal.jsonwire

struct ValueTestdataEntry {
    name: jsontest::CaseName,
    in: string,
    want_valid: boolean,
    want_compacted: string,
    want_compact_err: Error,
    want_indented: string,
    want_indent_err: Error,
    want_canonicalized: string,
    want_canonicalize_err: Error,
}

let value_testdata = function() -> [ValueTestdataEntry] {
    let mutable out: [ValueTestdataEntry] = nil
    for td in coder_testdata {
        if td.name.name == "ComplicatedString" {
            td.out_compacted = strings::trim_space(td.in)
        }
        out = out.appending(ValueTestdataEntry {
            name: td.name,
            in: td.in,
            want_valid: true,
            want_compacted: td.out_compacted,
            want_indented: td.out_indented,
            want_canonicalized: td.out_canonicalized,
        })
    }
    return out
}().extend([ValueTestdataEntry {
    name: jsontest::name("RFC8785/Primitives"),
    in: "{\n\t\t\"numbers\": [333333333.33333329, 1E30, 4.50,\n\t\t\t\t\t2e-3, 0.000000000000000000000000001, -0],\n\t\t\"string\": \"\\u20ac$\\u000F\\u000aA'\\u0042\\u0022\\u005c\\\\\\\"\\/\",\n\t\t\"literals\": [null, true, false]\n\t}",
    want_valid: true,
    want_compacted: "{\"numbers\":[333333333.33333329,1E30,4.50,2e-3,0.000000000000000000000000001,-0],\"string\":\"\\u20ac$\\u000F\\u000aA'\\u0042\\u0022\\u005c\\\\\\\"\\/\",\"literals\":[null,true,false]}",
    want_indented: "{\n\t    \"numbers\": [\n\t        333333333.33333329,\n\t        1E30,\n\t        4.50,\n\t        2e-3,\n\t        0.000000000000000000000000001,\n\t        -0\n\t    ],\n\t    \"string\": \"\\u20ac$\\u000F\\u000aA'\\u0042\\u0022\\u005c\\\\\\\"\\/\",\n\t    \"literals\": [\n\t        null,\n\t        true,\n\t        false\n\t    ]\n\t}",
    want_canonicalized: "{\"literals\":[null,true,false],\"numbers\":[333333333.3333333,1e+30,4.5,0.002,1e-27,0],\"string\":\"€$\\u000f\\nA'B\\\"\\\\\\\\\\\"/\"}",
}, ValueTestdataEntry {
    name: jsontest::name("RFC8785/ObjectOrdering"),
    in: "{\n\t\t\"\\u20ac\": \"Euro Sign\",\n\t\t\"\\r\": \"Carriage Return\",\n\t\t\"\\ufb33\": \"Hebrew Letter Dalet With Dagesh\",\n\t\t\"1\": \"One\",\n\t\t\"\\ud83d\\ude00\": \"Emoji: Grinning Face\",\n\t\t\"\\u0080\": \"Control\",\n\t\t\"\\u00f6\": \"Latin Small Letter O With Diaeresis\"\n\t}",
    want_valid: true,
    want_compacted: "{\"\\u20ac\":\"Euro Sign\",\"\\r\":\"Carriage Return\",\"\\ufb33\":\"Hebrew Letter Dalet With Dagesh\",\"1\":\"One\",\"\\ud83d\\ude00\":\"Emoji: Grinning Face\",\"\\u0080\":\"Control\",\"\\u00f6\":\"Latin Small Letter O With Diaeresis\"}",
    want_indented: "{\n\t    \"\\u20ac\": \"Euro Sign\",\n\t    \"\\r\": \"Carriage Return\",\n\t    \"\\ufb33\": \"Hebrew Letter Dalet With Dagesh\",\n\t    \"1\": \"One\",\n\t    \"\\ud83d\\ude00\": \"Emoji: Grinning Face\",\n\t    \"\\u0080\": \"Control\",\n\t    \"\\u00f6\": \"Latin Small Letter O With Diaeresis\"\n\t}",
    want_canonicalized: "{\"\\r\":\"Carriage Return\",\"1\":\"One\",\"\u0080\":\"Control\",\"ö\":\"Latin Small Letter O With Diaeresis\",\"€\":\"Euro Sign\",\"😀\":\"Emoji: Grinning Face\",\"דּ\":\"Hebrew Letter Dalet With Dagesh\"}",
}, ValueTestdataEntry {
    name: jsontest::name("LargeIntegers"),
    in: " [ -9223372036854775808 , 9223372036854775807 ] ",
    want_valid: true,
    want_compacted: "[-9223372036854775808,9223372036854775807]",
    want_indented: "[\n\t    -9223372036854775808,\n\t    9223372036854775807\n\t]",
    want_canonicalized: "[-9223372036854776000,9223372036854776000]",
}, ValueTestdataEntry {
    name: jsontest::name("InvalidUTF8"),
    in: "  \"living" + "\xde\xad\xbe\xef" + "\\ufffd�\"  ",
    want_valid: false,
    want_compacted: "\"living" + "\xde\xad\xbe\xef" + "\\ufffd�\"",
    want_canonicalize_err: e(jsonwire::err_invalid_utf8).with_pos("  \"living" + "\xde\xad", ""),
}, ValueTestdataEntry {
    name: jsontest::name("InvalidUTF8/SurrogateHalf"),
    in: "\"\\ud800\"",
    want_valid: false,
    want_compacted: "\"\\ud800\"",
    want_canonicalize_err: new_invalid_escape_sequence_error("\\ud800\"").with_pos("\"", ""),
}, ValueTestdataEntry {
    name: jsontest::name("UppercaseEscaped"),
    in: "\"\\u000B\"",
    want_valid: true,
    want_compacted: "\"\\u000B\"",
    want_canonicalized: "\"\\u000b\"",
}, ValueTestdataEntry {
    name: jsontest::name("DuplicateNames"),
    in: " { \"0\" : 0 , \"1\" : 1 , \"0\" : 0 }",
    want_valid: false,
    want_compacted: "{\"0\":0,\"1\":1,\"0\":0}",
    want_indented: "{\n\t    \"0\": 0,\n\t    \"1\": 1,\n\t    \"0\": 0\n\t}",
    want_canonicalize_err: e(err_duplicate_name).with_pos(" { \"0\" : 0 , \"1\" : 1 , ", "/0"),
}, ValueTestdataEntry {
    name: jsontest::name("Whitespace"),
    in: " \n\r\t",
    want_valid: false,
    want_compacted: " \n\r\t",
    want_compact_err: e(io::err_unexpected_eof).with_pos(" \n\r\t", ""),
    want_indent_err: e(io::err_unexpected_eof).with_pos(" \n\r\t", ""),
    want_canonicalize_err: e(io::err_unexpected_eof).with_pos(" \n\r\t", ""),
}])

export function test_value_methods(mutable t: &testing::T) {
    for td in value_testdata {
        t.run(td.name.name, function(mutable t: &testing::T) {
            if td.want_indented == "" {
                td.want_indented = td.want_compacted
            }
            if td.want_canonicalized == "" {
                td.want_canonicalized = td.want_compacted
            }
            if td.want_compact_err != nil {
                td.want_compacted = td.in
            }
            if td.want_indent_err != nil {
                td.want_indented = td.in
            }
            if td.want_canonicalize_err != nil {
                td.want_canonicalized = td.in
            }
            let v = td.in as Value
            let got_valid = v.is_valid()
            if got_valid != td.want_valid {
                t.common.errorf("%s: Value.IsValid = %v, want %v", td.name.where, got_valid, td.want_valid)
            }
            let mutable got_compacted = td.in as Value
            let got_compact_err = got_compacted.compact()
            if got_compacted as string != td.want_compacted {
                t.common.errorf("%s: Value.Compact = %s, want %s", td.name.where, got_compacted, td.want_compacted)
            }
            if not equal_error(got_compact_err, td.want_compact_err) {
                t.common.errorf("%s: Value.Compact error mismatch:\ngot  %v\nwant %v", td.name.where, got_compact_err, td.want_compact_err)
            }
            let mutable got_indented = td.in as Value
            let got_indent_err = got_indented.indent(with_indent_prefix("\t"), with_indent("    "))
            if got_indented as string != td.want_indented {
                t.common.errorf("%s: Value.Indent = %s, want %s", td.name.where, got_indented, td.want_indented)
            }
            if not equal_error(got_indent_err, td.want_indent_err) {
                t.common.errorf("%s: Value.Indent error mismatch:\ngot  %v\nwant %v", td.name.where, got_indent_err, td.want_indent_err)
            }
            let mutable got_canonicalized = td.in as Value
            let got_canonicalize_err = got_canonicalized.canonicalize()
            if got_canonicalized as string != td.want_canonicalized {
                t.common.errorf("%s: Value.Canonicalize = %s, want %s", td.name.where, got_canonicalized, td.want_canonicalized)
            }
            if not equal_error(got_canonicalize_err, td.want_canonicalize_err) {
                t.common.errorf("%s: Value.Canonicalize error mismatch:\ngot  %v\nwant %v", td.name.where, got_canonicalize_err, td.want_canonicalize_err)
            }
        })
    }
}

export function benchmark_append_format(mutable b: &testing::B) {
    let input_string = "[ null , false , true , \"fizzbuzz\" , 3.14159 , { \"fizz\" : \"buzz\" } ]"
    let input_bytes = input_string as [byte]
    let output_want = "[null,false,true,\"fizzbuzz\",3.14159,{\"fizz\":\"buzz\"}]"
    let mutable output = ([byte])::with_capacity(input_string.length())
    let mutable err: Error = nil
    b.run("FromString", function(mutable b: &testing::B) {
        b.report_allocs()
        while b.loop() {
            {
                (output, err) = append_format(output[..<0], input_string)
                if err != nil {
                    b.common.fatalf("AppendFormat error: %v", err)
                }
            }
        }
        if output as string != output_want {
            b.common.fatalf("AppendFormat mismatch:\n\tgot:  %s\n\twant: %s", output, output_want)
        }
    })
    b.run("FromBytes", function(mutable b: &testing::B) {
        b.report_allocs()
        while b.loop() {
            {
                (output, err) = append_format(output[..<0], input_bytes)
                if err != nil {
                    b.common.fatalf("AppendFormat error: %v", err)
                }
            }
        }
        if output as string != output_want {
            b.common.fatalf("AppendFormat mismatch:\n\tgot:  %s\n\twant: %s", output, output_want)
        }
    })
}

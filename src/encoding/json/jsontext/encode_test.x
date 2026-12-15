// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/jsontext/encode_test.x
module jsontext

import bytes
import errors
import io
import path
import slices
import testing
import encoding.json.internal.jsonflags
import encoding.json.internal.jsontest
import encoding.json.internal.jsonwire

// test_encoder tests whether we can produce JSON with either tokens or raw values.
export function test_encoder(mutable t: &testing::T) {
    for td in coder_testdata {
        for format_name in (([string]) { "Compact", "Indented" }) {
            for type_name in (([string]) { "Token", "Value", "TokenDelims" }) {
                t.run(path::join(td.name.name, type_name, format_name), function(t: &testing::T) {
                    test_encoder_inner(t, td.name.where, format_name, type_name, td)
                })
            }
        }
    }
}

function test_encoder_inner(mutable t: &testing::T, where: jsontest::CasePos, format_name: string, type_name: string, td: CoderTestdataEntry) {
    let mutable want: string = ""
    let mutable opts: [Options] = nil
    let mutable dst = &bytes::Buffer {}
    opts = opts.appending(jsonflags::OMIT_TOP_LEVEL_NEWLINE | 1)
    want = td.out_compacted
    when format_name is {
        "Indented" => {
            opts = opts.appending(multiline(true))
            opts = opts.appending(with_indent_prefix("\t"))
            opts = opts.appending(with_indent("    "))
            if td.out_indented != "" {
                want = td.out_indented
            }
        }
    }
    let mutable enc = new_encoder(dst, opts...)
    when type_name is {
        "Token" => {
            let mutable pointers: [Pointer] = nil
            for tok in td.tokens {
                {
                    let err = enc.write_token(tok)
                    if err != nil {
                        t.fatalf("%s: Encoder.WriteToken error: %v", where, err)
                    }
                }
                if td.pointers != nil {
                    pointers = pointers.appending(enc.stack_pointer())
                }
            }
            if not slices::equal(pointers, td.pointers) {
                t.fatalf("%s: pointers mismatch:\ngot  %q\nwant %q", where, pointers, td.pointers)
            }
        }
        "Value" => {
            {
                let err = enc.write_value(td.in as Value)
                if err != nil {
                    t.fatalf("%s: Encoder.WriteValue error: %v", where, err)
                }
            }
        }
        "TokenDelims" => {
            for tok in td.tokens {
                when tok.kind() is {
                    '{' | '}' | '[' | ']' => {
                        {
                            let err = enc.write_token(tok)
                            if err != nil {
                                t.fatalf("%s: Encoder.WriteToken error: %v", where, err)
                            }
                        }
                    }
                    _ => {
                        let mutable val = tok.string() as Value
                        if tok.kind() == '"' {
                            (val, _) = jsonwire::append_quote(nil, tok.string() as [byte], &jsonflags::Flags {})
                        }
                        {
                            let err = enc.write_value(val)
                            if err != nil {
                                t.fatalf("%s: Encoder.WriteValue error: %v", where, err)
                            }
                        }
                    }
                }
            }
        }
    }
    let got = dst.string()
    if got != want {
        t.errorf("%s: output mismatch:\ngot  %q\nwant %q", where, got, want)
    }
}

// test_faulty_encoder tests that temporary I/O errors are not fatal.
export function test_faulty_encoder(mutable t: &testing::T) {
    for td in coder_testdata {
        for type_name in (([string]) { "Token", "Value" }) {
            t.run(path::join(td.name.name, type_name), function(t: &testing::T) {
                test_faulty_encoder_inner(t, td.name.where, type_name, td)
            })
        }
    }
}

function test_faulty_encoder_inner(mutable t: &testing::T, where: jsontest::CasePos, type_name: string, td: CoderTestdataEntry) {
    let b = &FaultyBuffer { max_bytes: 1, may_error: io::err_short_write }
    let mutable enc = new_encoder(b)
    when type_name is {
        "Token" => {
            for (i, tok) in td.tokens {
                let err = enc.write_token(tok)
                if err != nil and not errors::is(err, io::err_short_write) {
                    t.fatalf("%s: %d: Encoder.WriteToken error: %v", where, i, err)
                }
            }
        }
        "Value" => {
            let err = enc.write_value(td.in as Value)
            if err != nil and not errors::is(err, io::err_short_write) {
                t.fatalf("%s: Encoder.WriteValue error: %v", where, err)
            }
        }
    }
    let got_output = b.b.extend(enc.s.encode_buffer.unflushed_buffer()) as string
    let want_output = td.out_compacted + "\n"
    if got_output != want_output {
        t.fatalf("%s: output mismatch:\ngot  %s\nwant %s", where, got_output, want_output)
    }
}

struct EncoderMethodCall {
    in: TokOrVal,
    want_err: Error,
    want_pointer: Pointer,
}

let encoder_error_testdata: [struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string }] = [struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidToken"), calls: [EncoderMethodCall { in: zero_token, want_err: e(err_invalid_token), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidValue"), calls: [EncoderMethodCall { in: "#" as Value, want_err: new_invalid_character_error("#", "at start of value"), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidValue/DoubleZero"), calls: [EncoderMethodCall { in: "00" as Value, want_err: new_invalid_character_error("0", "after top-level value").with_pos("0", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedValue"), calls: [EncoderMethodCall { in: zero_value, want_err: e(io::err_unexpected_eof).with_pos("", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedNull"), calls: [EncoderMethodCall { in: "nul" as Value, want_err: e(io::err_unexpected_eof).with_pos("nul", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidNull"), calls: [EncoderMethodCall { in: "nulL" as Value, want_err: new_invalid_character_error("L", "in literal null (expecting 'l')").with_pos("nul", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedFalse"), calls: [EncoderMethodCall { in: "fals" as Value, want_err: e(io::err_unexpected_eof).with_pos("fals", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidFalse"), calls: [EncoderMethodCall { in: "falsE" as Value, want_err: new_invalid_character_error("E", "in literal false (expecting 'e')").with_pos("fals", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedTrue"), calls: [EncoderMethodCall { in: "tru" as Value, want_err: e(io::err_unexpected_eof).with_pos("tru", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidTrue"), calls: [EncoderMethodCall { in: "truE" as Value, want_err: new_invalid_character_error("E", "in literal true (expecting 'e')").with_pos("tru", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedString"), calls: [EncoderMethodCall { in: "\"star" as Value, want_err: e(io::err_unexpected_eof).with_pos("\"star", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidString"), calls: [EncoderMethodCall { in: ("\"ok" + "\x00") as Value, want_err: new_invalid_character_error("\x00", "in string (expecting non-control character)").with_pos("\"ok", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("ValidString/AllowInvalidUTF8/Token"),
    opts: [allow_invalid_utf8(true)],
    calls: [EncoderMethodCall { in: string_val("living\xde\xad\xbe\xef"), want_err: nil, want_pointer: "" }],
    want_out: "\"living\xde\xad\ufffd\ufffd\"\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("ValidString/AllowInvalidUTF8/Value"),
    opts: [allow_invalid_utf8(true)],
    calls: [EncoderMethodCall { in: "\"living\xde\xad\xbe\xef\"" as Value, want_err: nil, want_pointer: "" }],
    want_out: "\"living\xde\xad\ufffd\ufffd\"\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("InvalidString/RejectInvalidUTF8"),
    opts: [allow_invalid_utf8(false)],
    calls: [
        EncoderMethodCall { in: string_val("living\xde\xad\xbe\xef"), want_err: e(jsonwire::err_invalid_utf8), want_pointer: "" },
        EncoderMethodCall { in: "\"living\xde\xad\xbe\xef\"" as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("\"living\xde\xad", ""), want_pointer: "" },
        EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: string_val("name"), want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: string_val("living\xde\xad\xbe\xef"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"name\":[", "/name/0"), want_pointer: "" },
        EncoderMethodCall { in: "\"living\xde\xad\xbe\xef\"" as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"name\":[\"living\xde\xad", "/name/0"), want_pointer: "" }
    ],
    want_out: "{\"name\":[",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedNumber"), calls: [EncoderMethodCall { in: "0." as Value, want_err: e(io::err_unexpected_eof).with_pos("0", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidNumber"), calls: [EncoderMethodCall { in: "0.e" as Value, want_err: new_invalid_character_error("e", "in number (expecting digit)").with_pos("0.", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedObject/AfterStart"), calls: [EncoderMethodCall { in: "{" as Value, want_err: e(io::err_unexpected_eof).with_pos("{", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedObject/AfterName"), calls: [EncoderMethodCall { in: "{\"X\"" as Value, want_err: e(io::err_unexpected_eof).with_pos("{\"X\"", "/X"), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedObject/AfterColon"), calls: [EncoderMethodCall { in: "{\"X\":" as Value, want_err: e(io::err_unexpected_eof).with_pos("{\"X\":", "/X"), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedObject/AfterValue"), calls: [EncoderMethodCall { in: "{\"0\":0" as Value, want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedObject/AfterComma"), calls: [EncoderMethodCall { in: "{\"0\":0," as Value, want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0,", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/MissingColon"), calls: [EncoderMethodCall { in: " { \"fizz\" \"buzz\" } " as Value, want_err: new_invalid_character_error("\"", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"), want_pointer: "" }, EncoderMethodCall { in: " { \"fizz\" , \"buzz\" } " as Value, want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/MissingComma"), calls: [EncoderMethodCall { in: " { \"fizz\" : \"buzz\" \"gazz\" } " as Value, want_err: new_invalid_character_error("\"", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""), want_pointer: "" }, EncoderMethodCall { in: " { \"fizz\" : \"buzz\" : \"gazz\" } " as Value, want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/ExtraComma"), calls: [EncoderMethodCall { in: " { , } " as Value, want_err: new_invalid_character_error(",", "at start of string (expecting '\"')").with_pos(" { ", ""), want_pointer: "" }, EncoderMethodCall { in: " { \"fizz\" : \"buzz\" , } " as Value, want_err: new_invalid_character_error("}", "at start of string (expecting '\"')").with_pos(" { \"fizz\" : \"buzz\" , ", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/InvalidName"), calls: [
    EncoderMethodCall { in: "{ null }" as Value, want_err: new_invalid_character_error("n", "at start of string (expecting '\"')").with_pos("{ ", ""), want_pointer: "" },
    EncoderMethodCall { in: "{ false }" as Value, want_err: new_invalid_character_error("f", "at start of string (expecting '\"')").with_pos("{ ", ""), want_pointer: "" },
    EncoderMethodCall { in: "{ true }" as Value, want_err: new_invalid_character_error("t", "at start of string (expecting '\"')").with_pos("{ ", ""), want_pointer: "" },
    EncoderMethodCall { in: "{ 0 }" as Value, want_err: new_invalid_character_error("0", "at start of string (expecting '\"')").with_pos("{ ", ""), want_pointer: "" },
    EncoderMethodCall { in: "{ {} }" as Value, want_err: new_invalid_character_error("{", "at start of string (expecting '\"')").with_pos("{ ", ""), want_pointer: "" },
    EncoderMethodCall { in: "{ [] }" as Value, want_err: new_invalid_character_error("[", "at start of string (expecting '\"')").with_pos("{ ", ""), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: null, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "null" as Value, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: false_val, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "false" as Value, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: true_val, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "true" as Value, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: uint_val(0), want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "0" as Value, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "{}" as Value, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "[]" as Value, want_err: e(err_non_string_name).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" }
], want_out: "{}\n" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/InvalidValue"), calls: [EncoderMethodCall { in: "{ \"0\": x }" as Value, want_err: new_invalid_character_error("x", "at start of value").with_pos("{ \"0\": ", "/0"), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/MismatchingDelim"), calls: [
    EncoderMethodCall { in: " { ] " as Value, want_err: new_invalid_character_error("]", "at start of string (expecting '\"')").with_pos(" { ", ""), want_pointer: "" },
    EncoderMethodCall { in: " { \"0\":0 ] " as Value, want_err: new_invalid_character_error("]", "after object value (expecting ',' or '}')").with_pos(" { \"0\":0 ", ""), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: end_array, want_err: e(err_mismatch_delim).with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: "]" as Value, want_err: new_invalid_character_error("]", "at start of value").with_pos("{", ""), want_pointer: "" },
    EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" }
], want_out: "{}\n" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ValidObject/UniqueNames"), calls: [
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("0"), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: uint_val(0), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("1"), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: uint_val(1), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: " { \"0\" : 0 , \"1\" : 1 } " as Value, want_err: nil, want_pointer: "" }
], want_out: "{\"0\":0,\"1\":1}" + "\n" + "{\"0\":0,\"1\":1}" + "\n" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("ValidObject/DuplicateNames"),
    opts: [allow_duplicate_names(true)],
    calls: [
        EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: string_val("0"), want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: uint_val(0), want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: string_val("0"), want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: uint_val(0), want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: " { \"0\" : 0 , \"0\" : 0 } " as Value, want_err: nil, want_pointer: "" }
    ],
    want_out: "{\"0\":0,\"0\":0}" + "\n" + "{\"0\":0,\"0\":0}" + "\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidObject/DuplicateNames"), calls: [
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("X"), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("X"), want_err: e(err_duplicate_name).with_pos("{\"X\":{},", "/X"), want_pointer: "/X" },
    EncoderMethodCall { in: "\"X\"" as Value, want_err: e(err_duplicate_name).with_pos("{\"X\":{},", "/X"), want_pointer: "/X" },
    EncoderMethodCall { in: string_val("Y"), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("X"), want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{},", "/X"), want_pointer: "/Y" },
    EncoderMethodCall { in: "\"X\"" as Value, want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{},", "/X"), want_pointer: "/Y" },
    EncoderMethodCall { in: string_val("Y"), want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{},", "/Y"), want_pointer: "/Y" },
    EncoderMethodCall { in: "\"Y\"" as Value, want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{},", "/Y"), want_pointer: "/Y" },
    EncoderMethodCall { in: end_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: " { \"X\" : 0 , \"Y\" : 1 , \"X\" : 0 } " as Value, want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{}}" + "\n" + " { \"X\" : 0 , \"Y\" : 1 , ", "/X"), want_pointer: "" }
], want_out: "{\"X\":{},\"Y\":{}}" + "\n" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedArray/AfterStart"), calls: [EncoderMethodCall { in: "[" as Value, want_err: e(io::err_unexpected_eof).with_pos("[", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedArray/AfterValue"), calls: [EncoderMethodCall { in: "[0" as Value, want_err: e(io::err_unexpected_eof).with_pos("[0", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedArray/AfterComma"), calls: [EncoderMethodCall { in: "[0," as Value, want_err: e(io::err_unexpected_eof).with_pos("[0,", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("TruncatedArray/MissingComma"), calls: [EncoderMethodCall { in: " [ \"fizz\" \"buzz\" ] " as Value, want_err: new_invalid_character_error("\"", "after array value (expecting ',' or ']')").with_pos(" [ \"fizz\" ", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("InvalidArray/MismatchingDelim"), calls: [
    EncoderMethodCall { in: " [ } " as Value, want_err: new_invalid_character_error("}", "at start of value").with_pos(" [ ", "/0"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: end_object, want_err: e(err_mismatch_delim).with_pos("[", "/0"), want_pointer: "" },
    EncoderMethodCall { in: "}" as Value, want_err: new_invalid_character_error("}", "at start of value").with_pos("[", "/0"), want_pointer: "" },
    EncoderMethodCall { in: end_array, want_err: nil, want_pointer: "" }
], want_out: "[]\n" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/Object/SpaceAfterColon"),
    opts: [space_after_colon(true)],
    calls: [EncoderMethodCall { in: "{\"fizz\":\"buzz\",\"wizz\":\"wuzz\"}" as Value, want_err: nil, want_pointer: "" }],
    want_out: "{\"fizz\": \"buzz\",\"wizz\": \"wuzz\"}\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/Object/SpaceAfterComma"),
    opts: [space_after_comma(true)],
    calls: [EncoderMethodCall { in: "{\"fizz\":\"buzz\",\"wizz\":\"wuzz\"}" as Value, want_err: nil, want_pointer: "" }],
    want_out: "{\"fizz\":\"buzz\", \"wizz\":\"wuzz\"}\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/Object/SpaceAfterColonAndComma"),
    opts: [space_after_colon(true), space_after_comma(true)],
    calls: [EncoderMethodCall { in: "{\"fizz\":\"buzz\",\"wizz\":\"wuzz\"}" as Value, want_err: nil, want_pointer: "" }],
    want_out: "{\"fizz\": \"buzz\", \"wizz\": \"wuzz\"}\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/Object/NoSpaceAfterColon+SpaceAfterComma+Multiline"),
    opts: [space_after_colon(false), space_after_comma(true), multiline(true)],
    calls: [EncoderMethodCall { in: "{\"fizz\":\"buzz\",\"wizz\":\"wuzz\"}" as Value, want_err: nil, want_pointer: "" }],
    want_out: "{\n\t\"fizz\":\"buzz\", \n\t\"wizz\":\"wuzz\"\n}\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/Array/SpaceAfterComma"),
    opts: [space_after_comma(true)],
    calls: [EncoderMethodCall { in: "[\"fizz\",\"buzz\"]" as Value, want_err: nil, want_pointer: "" }],
    want_out: "[\"fizz\", \"buzz\"]\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/Array/NoSpaceAfterComma+Multiline"),
    opts: [space_after_comma(false), multiline(true)],
    calls: [EncoderMethodCall { in: "[\"fizz\",\"buzz\"]" as Value, want_err: nil, want_pointer: "" }],
    want_out: "[\n\t\"fizz\",\n\t\"buzz\"\n]\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/ReorderWithWhitespace"),
    opts: [
        allow_duplicate_names(true), allow_invalid_utf8(true), reorder_raw_objects(true),
        space_after_comma(true), space_after_colon(false), multiline(true),
        with_indent_prefix("    "), with_indent("\t"), preserve_raw_strings(true)
    ],
    calls: [
        EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: (" { \"fizz\" : \"buzz\" ,\n\t\t\t\"zip\" : {\n\t\t\t\t\"x" + "\xfd" + "x\" : 123 , \"x" + "\xff" + "x\" : 123, \"x" + "\xfe" + "x\" : 123\n\t\t\t},\n\t\t\t\"zap\" : {\n\t\t\t\t\"xxx\" : 333, \"xxx\": 1, \"xxx\": 22\n\t\t\t},\n\t\t\t\"alpha\" : \"bravo\" } ") as Value, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: end_array, want_err: nil, want_pointer: "" },
        EncoderMethodCall { in: end_array, want_err: nil, want_pointer: "" }
    ],
    want_out: "[\n    \t[\n    \t\t{\n    \t\t\t\"alpha\":\"bravo\", \n    \t\t\t\"fizz\":\"buzz\", \n    \t\t\t\"zap\":{\n    \t\t\t\t\"xxx\":1, \n    \t\t\t\t\"xxx\":22, \n    \t\t\t\t\"xxx\":333\n    \t\t\t}, \n    \t\t\t\"zip\":{\n    \t\t\t\t\"x\xfdx\":123, \n    \t\t\t\t\"x\xfex\":123, \n    \t\t\t\t\"x\xffx\":123\n    \t\t\t}\n    \t\t}\n    \t]\n    ]\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/CanonicalizeRawInts"),
    opts: [canonicalize_raw_ints(true), space_after_comma(true)],
    calls: [EncoderMethodCall { in: "[0.100,5.0,1E6,-9223372036854775808,-10,-1,-0,0,1,10,9223372036854775807]" as Value, want_err: nil, want_pointer: "" }],
    want_out: "[0.100, 5.0, 1E6, -9223372036854776000, -10, -1, 0, 0, 1, 10, 9223372036854776000]\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } {
    name: jsontest::name("Format/CanonicalizeRawFloats"),
    opts: [canonicalize_raw_floats(true), space_after_comma(true)],
    calls: [EncoderMethodCall { in: "[0.100,5.0,1E6,-9223372036854775808,-10,-1,-0,0,1,10,9223372036854775807]" as Value, want_err: nil, want_pointer: "" }],
    want_out: "[0.1, 5, 1000000, -9223372036854775808, -10, -1, 0, 0, 1, 10, 9223372036854775807]\n",
}, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition"), calls: [EncoderMethodCall { in: (" \"a" + "\xff" + "0\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" \"a", ""), want_pointer: "" }, EncoderMethodCall { in: string_val("a" + "\xff" + "0"), want_err: e(jsonwire::err_invalid_utf8).with_pos("", ""), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/0"), calls: [EncoderMethodCall { in: (" [ \"a" + "\xff" + "1\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a", "/0"), want_pointer: "" }, EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" }, EncoderMethodCall { in: (" \"a" + "\xff" + "1\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[ \"a", "/0"), want_pointer: "" }, EncoderMethodCall { in: string_val("a" + "\xff" + "1"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[", "/0"), want_pointer: "" }], want_out: "[" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/1"), calls: [
    EncoderMethodCall { in: (" [ \"a1\" , \"b" + "\xff" + "1\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , \"b", "/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "1\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\", \"b", "/1"), want_pointer: "" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "1"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",", "/1"), want_pointer: "" }
], want_out: "[\"a1\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/0/0"), calls: [
    EncoderMethodCall { in: (" [ [ \"a" + "\xff" + "2\" ] ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a", "/0/0"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: (" [ \"a" + "\xff" + "2\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[ [ \"a", "/0/0"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "/0" },
    EncoderMethodCall { in: (" \"a" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[[ \"a", "/0/0"), want_pointer: "/0" },
    EncoderMethodCall { in: string_val("a" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[[", "/0/0"), want_pointer: "/0" }
], want_out: "[[" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/1/0"), calls: [
    EncoderMethodCall { in: (" [ \"a1\" , [ \"a" + "\xff" + "2\" ] ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a", "/1/0"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/0" },
    EncoderMethodCall { in: (" [ \"a" + "\xff" + "2\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\", [ \"a", "/1/0"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "/1" },
    EncoderMethodCall { in: (" \"a" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",[ \"a", "/1/0"), want_pointer: "/1" },
    EncoderMethodCall { in: string_val("a" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",[", "/1/0"), want_pointer: "/1" }
], want_out: "[\"a1\",[" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/0/1"), calls: [
    EncoderMethodCall { in: (" [ [ \"a2\" , \"b" + "\xff" + "2\" ] ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a2\" , \"b", "/0/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: (" [ \"a2\" , \"b" + "\xff" + "2\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[ [ \"a2\" , \"b", "/0/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "/0" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/0/0" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[[\"a2\", \"b", "/0/1"), want_pointer: "/0/0" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[[\"a2\",", "/0/1"), want_pointer: "/0/0" }
], want_out: "[[\"a2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/1/1"), calls: [
    EncoderMethodCall { in: (" [ \"a1\" , [ \"a2\" , \"b" + "\xff" + "2\" ] ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a2\" , \"b", "/1/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/0" },
    EncoderMethodCall { in: (" [ \"a2\" , \"b" + "\xff" + "2\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\", [ \"a2\" , \"b", "/1/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "/1" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/1/0" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",[\"a2\", \"b", "/1/1"), want_pointer: "/1/0" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",[\"a2\",", "/1/1"), want_pointer: "/1/0" }
], want_out: "[\"a1\",[\"a2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/a1-"), calls: [EncoderMethodCall { in: (" { \"a" + "\xff" + "1\" : \"b1\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a", ""), want_pointer: "" }, EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" }, EncoderMethodCall { in: (" \"a" + "\xff" + "1\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{ \"a", ""), want_pointer: "" }, EncoderMethodCall { in: string_val("a" + "\xff" + "1"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{", ""), want_pointer: "" }], want_out: "{" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/a1"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : \"b" + "\xff" + "1\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b", "/a1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "1\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\": \"b", "/a1"), want_pointer: "" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "1"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":", "/a1"), want_pointer: "" }
], want_out: "{\"a1\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/c1-"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : \"b1\" , \"c" + "\xff" + "1\" : \"d1\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c", ""), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("b1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: (" \"c" + "\xff" + "1\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\": \"c", ""), want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("c" + "\xff" + "1"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\":", ""), want_pointer: "/a1" }
], want_out: "{\"a1\":\"b1\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/c1"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : \"b1\" , \"c1\" : \"d" + "\xff" + "1\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : \"d", "/c1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("b1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("c1"), want_err: nil, want_pointer: "/c1" },
    EncoderMethodCall { in: (" \"d" + "\xff" + "1\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\":\"c1\": \"d", "/c1"), want_pointer: "/c1" },
    EncoderMethodCall { in: string_val("d" + "\xff" + "1"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\":\"c1\":", "/c1"), want_pointer: "/c1" }
], want_out: "{\"a1\":\"b1\",\"c1\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/a1/a2-"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : { \"a" + "\xff" + "2\" : \"b2\" } } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a", "/a1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: (" { \"a" + "\xff" + "2\" : \"b2\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\": { \"a", "/a1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: (" \"a" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{ \"a", "/a1"), want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("a" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{", "/a1"), want_pointer: "/a1" }
], want_out: "{\"a1\":{" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/a1/a2"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : { \"a2\" : \"b" + "\xff" + "2\" } } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b", "/a1/a2"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: (" { \"a2\" : \"b" + "\xff" + "2\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\": { \"a2\" : \"b", "/a1/a2"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/a1/a2" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{\"a2\": \"b", "/a1/a2"), want_pointer: "/a1/a2" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{\"a2\":", "/a1/a2"), want_pointer: "/a1/a2" }
], want_out: "{\"a1\":{\"a2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/a1/c2-"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : { \"a2\" : \"b2\" , \"c" + "\xff" + "2\" : \"d2\" } } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c", "/a1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/a1/a2" },
    EncoderMethodCall { in: string_val("b2"), want_err: nil, want_pointer: "/a1/a2" },
    EncoderMethodCall { in: (" \"c" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{\"a2\":\"b2\", \"c", "/a1"), want_pointer: "/a1/a2" },
    EncoderMethodCall { in: string_val("c" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{\"a2\":\"b2\",", "/a1"), want_pointer: "/a1/a2" }
], want_out: "{\"a1\":{\"a2\":\"b2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/a1/c2"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d" + "\xff" + "2\" } } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d", "/a1/c2"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: (" { \"a2\" : \"b2\" , \"c2\" : \"d" + "\xff" + "2\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\": { \"a2\" : \"b2\" , \"c2\" : \"d", "/a1/c2"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/a1/a2" },
    EncoderMethodCall { in: string_val("b2"), want_err: nil, want_pointer: "/a1/a2" },
    EncoderMethodCall { in: string_val("c2"), want_err: nil, want_pointer: "/a1/c2" },
    EncoderMethodCall { in: (" \"d" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{\"a2\":\"b2\",\"c2\": \"d", "/a1/c2"), want_pointer: "/a1/c2" },
    EncoderMethodCall { in: string_val("d" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":{\"a2\":\"b2\",\"c2\":", "/a1/c2"), want_pointer: "/a1/c2" }
], want_out: "{\"a1\":{\"a2\":\"b2\",\"c2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/1/a2"), calls: [
    EncoderMethodCall { in: (" [ \"a1\" , { \"a2\" : \"b" + "\xff" + "2\" } ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , { \"a2\" : \"b", "/1/a2"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/0" },
    EncoderMethodCall { in: (" { \"a2\" : \"b" + "\xff" + "2\" } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\", { \"a2\" : \"b", "/1/a2"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "/1" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/1/a2" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",{\"a2\": \"b", "/1/a2"), want_pointer: "/1/a2" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[\"a1\",{\"a2\":", "/1/a2"), want_pointer: "/1/a2" }
], want_out: "[\"a1\",{\"a2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/c1/1"), calls: [
    EncoderMethodCall { in: (" { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b" + "\xff" + "2\" ] } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b", "/c1/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("b1"), want_err: nil, want_pointer: "/a1" },
    EncoderMethodCall { in: string_val("c1"), want_err: nil, want_pointer: "/c1" },
    EncoderMethodCall { in: (" [ \"a2\" , \"b" + "\xff" + "2\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\",\"c1\": [ \"a2\" , \"b", "/c1/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "/c1" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/c1/0" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "2\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\",\"c1\":[\"a2\", \"b", "/c1/1"), want_pointer: "/c1/0" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "2"), want_err: e(jsonwire::err_invalid_utf8).with_pos("{\"a1\":\"b1\",\"c1\":[\"a2\",", "/c1/1"), want_pointer: "/c1/0" }
], want_out: "{\"a1\":\"b1\",\"c1\":[\"a2\"" }, struct { name: jsontest::CaseName, opts: [Options], calls: [EncoderMethodCall], want_out: string } { name: jsontest::name("ErrorPosition/0/a1/1/c3/1"), calls: [
    EncoderMethodCall { in: (" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b" + "\xff" + "4\" ] } ] } ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: (" { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b" + "\xff" + "4\" ] } ] } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "/0" },
    EncoderMethodCall { in: string_val("a1"), want_err: nil, want_pointer: "/0/a1" },
    EncoderMethodCall { in: (" [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b" + "\xff" + "4\" ] } ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[{\"a1\": [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "" },
    EncoderMethodCall { in: string_val("a2"), want_err: nil, want_pointer: "/0/a1/0" },
    EncoderMethodCall { in: (" { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b" + "\xff" + "4\" ] } ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[{\"a1\":[\"a2\", { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_object, want_err: nil, want_pointer: "/0/a1/1" },
    EncoderMethodCall { in: string_val("a3"), want_err: nil, want_pointer: "/0/a1/1/a3" },
    EncoderMethodCall { in: string_val("b3"), want_err: nil, want_pointer: "/0/a1/1/a3" },
    EncoderMethodCall { in: string_val("c3"), want_err: nil, want_pointer: "/0/a1/1/c3" },
    EncoderMethodCall { in: (" [ \"a4\" , \"b" + "\xff" + "4\" ] ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[{\"a1\":[\"a2\",{\"a3\":\"b3\",\"c3\": [ \"a4\" , \"b", "/0/a1/1/c3/1"), want_pointer: "" },
    EncoderMethodCall { in: begin_array, want_err: nil, want_pointer: "/0/a1/1/c3" },
    EncoderMethodCall { in: string_val("a4"), want_err: nil, want_pointer: "/0/a1/1/c3/0" },
    EncoderMethodCall { in: (" \"b" + "\xff" + "4\" ") as Value, want_err: e(jsonwire::err_invalid_utf8).with_pos("[{\"a1\":[\"a2\",{\"a3\":\"b3\",\"c3\":[\"a4\", \"b", "/0/a1/1/c3/1"), want_pointer: "/0/a1/1/c3/0" },
    EncoderMethodCall { in: string_val("b" + "\xff" + "4"), want_err: e(jsonwire::err_invalid_utf8).with_pos("[{\"a1\":[\"a2\",{\"a3\":\"b3\",\"c3\":[\"a4\",", "/0/a1/1/c3/1"), want_pointer: "/0/a1/1/c3/0" }
], want_out: "[{\"a1\":[\"a2\",{\"a3\":\"b3\",\"c3\":[\"a4\"" }]

// test_encoder_errors test that Encoder errors occur when we expect and
// leaves the Encoder in a consistent state.
export function test_encoder_errors(mutable t: &testing::T) {
    for td in encoder_error_testdata {
        t.run(path::join(td.name.name), function(t: &testing::T) {
            test_encoder_errors_inner(t, td.name.where, td.opts, td.calls, td.want_out)
        })
    }
}

function test_encoder_errors_inner(mutable t: &testing::T, where: jsontest::CasePos, opts: [Options], calls: [EncoderMethodCall], want_out: string) {
    let mutable dst = &bytes::Buffer {}
    let mutable enc = new_encoder(dst, opts...)
    for (i, call) in calls {
        let mutable got_err: Error = nil
        when call.in is {
            Token as tok_val => {
                got_err = enc.write_token(tok_val)
            }
            Value as tok_val => {
                got_err = enc.write_value(tok_val)
            }
        }
        if not equal_error(got_err, call.want_err) {
            t.fatalf("%s: %d: error mismatch:\ngot  %v\nwant %v", where, i, got_err, call.want_err)
        }
        if call.want_pointer != "" {
            let got_pointer = enc.stack_pointer()
            if got_pointer != call.want_pointer {
                t.fatalf("%s: %d: Encoder.StackPointer = %s, want %s", where, i, got_pointer, call.want_pointer)
            }
        }
    }
    let got_out = dst.string() + (enc.s.encode_buffer.unflushed_buffer() as string)
    if got_out != want_out {
        t.fatalf("%s: output mismatch:\ngot  %q\nwant %q", where, got_out, want_out)
    }
    let got_offset = enc.output_offset() as integer
    let want_offset = want_out.length()
    if got_offset != want_offset {
        t.fatalf("%s: Encoder.OutputOffset = %v, want %v", where, got_offset, want_offset)
    }
}

// test_encoder_reset tests that the encoder preserves its internal
// buffer between Reset calls to avoid frequent allocations when reusing the encoder.
// It ensures that the buffer capacity is maintained while avoiding aliasing
// issues with `bytes::Buffer`.
export function test_encoder_reset(mutable t: &testing::T) {
    let large_json = "{\"key1\":\"value1\",\"key2\":\"value2\",\"key3\":\"value3\",\"key4\":\"value4\",\"key5\":\"value5\"}" + "\n"
    let mutable bb = &bytes::Buffer {}
    let mutable enc = new_encoder(Anon_encode_test_0 { writer: bb })
    t.run("Test capacity preservation", function(mutable t: &testing::T) {
        let mutable err = enc.write_value(enc.available_buffer().extend(large_json))
        if err != nil {
            t.fatalf("first WriteValue failed: %v", err)
        }
        if bb.string() != large_json {
            t.fatalf("first WriteValue = %q, want %q", bb.string(), large_json)
        }
        let initial_capacity = enc.s.encode_buffer.buf.capacity()
        let initial_cache_capacity = enc.s.encode_buffer.avail_buffer.capacity()
        if initial_capacity == 0 {
            t.fatalf("expected non-zero buffer capacity after first use")
        }
        if initial_cache_capacity == 0 {
            t.fatalf("expected non-zero cache capacity after first use")
        }
        bb.reset()
        enc.reset(Anon_encode_test_1 { writer: bb })
        let preserved_capacity = enc.s.encode_buffer.buf.capacity()
        if preserved_capacity < initial_capacity {
            t.fatalf("buffer capacity reduced after Reset: got %d, want at least %d", preserved_capacity, initial_capacity)
        }
        let preserved_cache_capacity = enc.s.encode_buffer.avail_buffer.capacity()
        if preserved_cache_capacity < initial_cache_capacity {
            t.fatalf("cache capacity reduced after Reset: got %d, want at least %d", preserved_capacity, initial_capacity)
        }
        err = enc.write_value(enc.available_buffer().extend(large_json))
        if err != nil {
            t.fatalf("second WriteValue failed: %v", err)
        }
        if bb.string() != large_json {
            t.fatalf("second WriteValue = %q, want %q", bb.string(), large_json)
        }
    })
    t.run("Test aliasing with bytes.Buffer", function(mutable t: &testing::T) {
        bb.reset()
        enc.reset(bb)
        let err = enc.write_value(large_json as [byte])
        if err != nil {
            t.fatalf("fourth WriteValue failed: %v", err)
        }
        if bb.string() != large_json {
            t.fatalf("fourth WriteValue = %q, want %q", bb.string(), large_json)
        }
        if enc.s.encode_buffer.buf.capacity() == 0 or bb.available_buffer().capacity() == 0 or &enc.s.encode_buffer.buf[..<1][0] != &bb.available_buffer()[..<1][0] {
            t.fatalf("encoder buffer does not alias bytes.Buffer")
        }
    })
    t.run("Test aliasing removed after Reset", function(mutable t: &testing::T) {
        bb.reset()
        enc.reset(Anon_encode_test_2 { writer: bb })
        let err = enc.write_value(large_json as [byte])
        if err != nil {
            t.fatalf("fifth WriteValue failed: %v", err)
        }
        if bb.string() != large_json {
            t.fatalf("fourth WriteValue = %q, want %q", bb.string(), large_json)
        }
        if enc.s.encode_buffer.buf.capacity() == 0 or bb.available_buffer().capacity() == 0 or &enc.s.encode_buffer.buf[..<1][0] == &bb.available_buffer()[..<1][0] {
            t.fatalf("encoder buffer aliases bytes.Buffer")
        }
    })
}

struct Anon_encode_test_0 {
    export writer: io::Writer,
}

export function (self_recv: Anon_encode_test_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

struct Anon_encode_test_1 {
    export writer: io::Writer,
}

export function (self_recv: Anon_encode_test_1).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

struct Anon_encode_test_2 {
    export writer: io::Writer,
}

export function (self_recv: Anon_encode_test_2).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

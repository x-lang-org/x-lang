// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/jsontext/decode_test.x
module jsontext

import bytes
import errors
import fmt
import io
import net
import path
import reflect
import slices
import strings
import testing
import testing.iotest
import encoding.json.internal.jsonflags
import encoding.json.internal.jsontest
import encoding.json.internal.jsonwire

// equal_tokens reports whether to sequences of tokens formats the same way.
function equal_tokens(xs: [Token], ys: [Token]) -> boolean {
    if xs.length() != ys.length() {
        return false
    }
    for i in 0..<xs.length() {
        if not (reflect::deep_equal(xs[i], ys[i]) or xs[i].string() == ys[i].string()) {
            return false
        }
    }
    return true
}

// test_decoder tests whether we can parse JSON with either tokens or raw values.
export function test_decoder(mutable t: &testing::T) {
    for td in coder_testdata {
        for type_name in (([string]) { "Token", "Value", "TokenDelims" }) {
            t.run(path::join(td.name.name, type_name), function(t: &testing::T) {
                test_decoder_inner(t, td.name.where, type_name, td)
            })
        }
    }
}

function test_decoder_inner(mutable t: &testing::T, where: jsontest::CasePos, type_name: string, td: CoderTestdataEntry) {
    let mutable dec = new_decoder(bytes::new_buffer_string(td.in))
    when type_name is {
        "Token" => {
            let mutable tokens: [Token] = nil
            let mutable pointers: [Pointer] = nil
            loop {
                let (tok, err) = dec.read_token()
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    t.fatalf("%s: Decoder.ReadToken error: %v", where, err)
                }
                tokens = tokens.appending(tok.clone())
                if td.pointers != nil {
                    pointers = pointers.appending(dec.stack_pointer())
                }
            }
            if not equal_tokens(tokens, td.tokens) {
                t.fatalf("%s: tokens mismatch:\ngot  %v\nwant %v", where, tokens, td.tokens)
            }
            if not slices::equal(pointers, td.pointers) {
                t.fatalf("%s: pointers mismatch:\ngot  %q\nwant %q", where, pointers, td.pointers)
            }
        }
        "Value" => {
            let (val, err) = dec.read_value()
            if err != nil {
                t.fatalf("%s: Decoder.ReadValue error: %v", where, err)
            }
            let got = val as string
            let want = strings::trim_space(td.in)
            if got != want {
                t.fatalf("%s: Decoder.ReadValue = %s, want %s", where, got, want)
            }
        }
        "TokenDelims" => {
            let mutable tokens: [Token] = nil
            label 'loop:
            loop {
                when dec.peek_kind() is {
                    '{' | '}' | '[' | ']' => {
                        let (tok, err) = dec.read_token()
                        if err != nil {
                            if err == io::eof {
                                break 'loop
                            }
                            t.fatalf("%s: Decoder.ReadToken error: %v", where, err)
                        }
                        tokens = tokens.appending(tok.clone())
                    }
                    _ => {
                        let (val, err) = dec.read_value()
                        if err != nil {
                            if err == io::eof {
                                break 'loop
                            }
                            t.fatalf("%s: Decoder.ReadValue error: %v", where, err)
                        }
                        tokens = tokens.appending(raw_token(val as string))
                    }
                }
            }
            if not equal_tokens(tokens, td.tokens) {
                t.fatalf("%s: tokens mismatch:\ngot  %v\nwant %v", where, tokens, td.tokens)
            }
        }
    }
}

// test_faulty_decoder tests that temporary I/O errors are not fatal.
export function test_faulty_decoder(mutable t: &testing::T) {
    for td in coder_testdata {
        for type_name in (([string]) { "Token", "Value" }) {
            t.run(path::join(td.name.name, type_name), function(t: &testing::T) {
                test_faulty_decoder_inner(t, td.name.where, type_name, td)
            })
        }
    }
}

function test_faulty_decoder_inner(mutable t: &testing::T, where: jsontest::CasePos, type_name: string, td: CoderTestdataEntry) {
    let b = &FaultyBuffer { b: td.in as [byte], max_bytes: 1, may_error: io::err_no_progress }
    let mutable dec = new_decoder(b)
    when type_name is {
        "Token" => {
            let mutable tokens: [Token] = nil
            loop {
                let (tok, err) = dec.read_token()
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    if not errors::is(err, io::err_no_progress) {
                        t.fatalf("%s: %d: Decoder.ReadToken error: %v", where, tokens.length(), err)
                    }
                    continue
                }
                tokens = tokens.appending(tok.clone())
            }
            if not equal_tokens(tokens, td.tokens) {
                t.fatalf("%s: tokens mismatch:\ngot  %s\nwant %s", where, tokens, td.tokens)
            }
        }
        "Value" => {
            loop {
                let (val, err) = dec.read_value()
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    if not errors::is(err, io::err_no_progress) {
                        t.fatalf("%s: Decoder.ReadValue error: %v", where, err)
                    }
                    continue
                }
                let got = val as string
                let want = strings::trim_space(td.in)
                if got != want {
                    t.fatalf("%s: Decoder.ReadValue = %s, want %s", where, got, want)
                }
            }
        }
    }
}

struct DecoderMethodCall {
    want_kind: Kind,
    want_out: TokOrVal,
    want_err: Error,
    want_pointer: Pointer,
}

let decoder_error_testdata: [struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer }] = [struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("InvalidStart"), in: " #", calls: [DecoderMethodCall {
    want_kind: 0,
    want_out: zero_token,
    want_err: new_invalid_character_error("#", "at start of value").with_pos(" ", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 0,
    want_out: zero_value,
    want_err: new_invalid_character_error("#", "at start of value").with_pos(" ", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("StreamN0"), in: " ", calls: [DecoderMethodCall { want_kind: 0, want_out: zero_token, want_err: io::eof, want_pointer: "" }, DecoderMethodCall { want_kind: 0, want_out: zero_value, want_err: io::eof, want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("StreamN1"),
    in: " null ",
    calls: [DecoderMethodCall { want_kind: 'n', want_out: null, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: 0, want_out: zero_token, want_err: io::eof, want_pointer: "" }, DecoderMethodCall { want_kind: 0, want_out: zero_value, want_err: io::eof, want_pointer: "" }],
    want_offset: " null".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("StreamN2"),
    in: " nullnull ",
    calls: [DecoderMethodCall { want_kind: 'n', want_out: null, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: 'n', want_out: null, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: 0, want_out: zero_token, want_err: io::eof, want_pointer: "" }, DecoderMethodCall { want_kind: 0, want_out: zero_value, want_err: io::eof, want_pointer: "" }],
    want_offset: " nullnull".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("StreamN2/ExtraComma"),
    in: " null , null ",
    calls: [DecoderMethodCall { want_kind: 'n', want_out: null, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "at start of value").with_pos(" null ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of value").with_pos(" null ", ""),
        want_pointer: "",
    }],
    want_offset: " null".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("TruncatedNull"), in: "nul", calls: [DecoderMethodCall {
    want_kind: 'n',
    want_out: zero_token,
    want_err: e(io::err_unexpected_eof).with_pos("nul", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 'n',
    want_out: zero_value,
    want_err: e(io::err_unexpected_eof).with_pos("nul", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("InvalidNull"), in: "nulL", calls: [DecoderMethodCall {
    want_kind: 'n',
    want_out: zero_token,
    want_err: new_invalid_character_error("L", "in literal null (expecting 'l')").with_pos("nul", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 'n',
    want_out: zero_value,
    want_err: new_invalid_character_error("L", "in literal null (expecting 'l')").with_pos("nul", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("TruncatedFalse"), in: "fals", calls: [DecoderMethodCall {
    want_kind: 'f',
    want_out: zero_token,
    want_err: e(io::err_unexpected_eof).with_pos("fals", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 'f',
    want_out: zero_value,
    want_err: e(io::err_unexpected_eof).with_pos("fals", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("InvalidFalse"), in: "falsE", calls: [DecoderMethodCall {
    want_kind: 'f',
    want_out: zero_token,
    want_err: new_invalid_character_error("E", "in literal false (expecting 'e')").with_pos("fals", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 'f',
    want_out: zero_value,
    want_err: new_invalid_character_error("E", "in literal false (expecting 'e')").with_pos("fals", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("TruncatedTrue"), in: "tru", calls: [DecoderMethodCall {
    want_kind: 't',
    want_out: zero_token,
    want_err: e(io::err_unexpected_eof).with_pos("tru", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 't',
    want_out: zero_value,
    want_err: e(io::err_unexpected_eof).with_pos("tru", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("InvalidTrue"), in: "truE", calls: [DecoderMethodCall {
    want_kind: 't',
    want_out: zero_token,
    want_err: new_invalid_character_error("E", "in literal true (expecting 'e')").with_pos("tru", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: 't',
    want_out: zero_value,
    want_err: new_invalid_character_error("E", "in literal true (expecting 'e')").with_pos("tru", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("TruncatedString"), in: "\"start", calls: [DecoderMethodCall {
    want_kind: '"',
    want_out: zero_token,
    want_err: e(io::err_unexpected_eof).with_pos("\"start", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: '"',
    want_out: zero_value,
    want_err: e(io::err_unexpected_eof).with_pos("\"start", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("InvalidString"), in: "\"ok" + "\x00", calls: [DecoderMethodCall {
    want_kind: '"',
    want_out: zero_token,
    want_err: new_invalid_character_error("\x00", "in string (expecting non-control character)").with_pos("\"ok", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: '"',
    want_out: zero_value,
    want_err: new_invalid_character_error("\x00", "in string (expecting non-control character)").with_pos("\"ok", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidString/AllowInvalidUTF8/Token"),
    opts: [allow_invalid_utf8(true)],
    in: "\"living\xde\xad\xbe\xef\"",
    calls: [DecoderMethodCall { want_kind: '"', want_out: raw_token("\"living\xde\xad\xbe\xef\""), want_err: nil, want_pointer: "" }],
    want_offset: "\"living\xde\xad\xbe\xef\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidString/AllowInvalidUTF8/Value"),
    opts: [allow_invalid_utf8(true)],
    in: "\"living\xde\xad\xbe\xef\"",
    calls: [DecoderMethodCall { want_kind: '"', want_out: "\"living\xde\xad\xbe\xef\"" as Value, want_err: nil, want_pointer: "" }],
    want_offset: "\"living\xde\xad\xbe\xef\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidString/RejectInvalidUTF8"),
    opts: [allow_invalid_utf8(false)],
    in: "\"living\xde\xad\xbe\xef\"",
    calls: [DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos("\"living\xde\xad", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos("\"living\xde\xad", ""),
        want_pointer: "",
    }],
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("TruncatedNumber"), in: "0.", calls: [DecoderMethodCall { want_kind: '0', want_out: zero_token, want_err: e(io::err_unexpected_eof), want_pointer: "" }, DecoderMethodCall { want_kind: '0', want_out: zero_value, want_err: e(io::err_unexpected_eof), want_pointer: "" }] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("InvalidNumber"), in: "0.e", calls: [DecoderMethodCall {
    want_kind: '0',
    want_out: zero_token,
    want_err: new_invalid_character_error("e", "in number (expecting digit)").with_pos("0.", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: '0',
    want_out: zero_value,
    want_err: new_invalid_character_error("e", "in number (expecting digit)").with_pos("0.", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedObject/AfterStart"),
    in: "{",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{", ""),
        want_pointer: "",
    }],
    want_offset: "{".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedObject/AfterName"),
    in: "{\"0\"",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\"", "/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\"", "/0"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\"", "/0"),
        want_pointer: "",
    }],
    want_offset: "{\"0\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedObject/AfterColon"),
    in: "{\"0\":",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":", "/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":", "/0"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":", "/0"),
        want_pointer: "",
    }],
    want_offset: "{\"0\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedObject/AfterValue"),
    in: "{\"0\":0",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0", ""),
        want_pointer: "",
    }],
    want_offset: "{\"0\":0".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedObject/AfterComma"),
    in: "{\"0\":0,",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0,", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0,", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"0\":0,", ""),
        want_pointer: "",
    }],
    want_offset: "{\"0\":0".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MissingColon"),
    in: " { \"fizz\" \"buzz\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("\"", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error("\"", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error("\"", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MissingColon/GotComma"),
    in: " { \"fizz\" , \"buzz\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MissingColon/GotHash"),
    in: " { \"fizz\" # \"buzz\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("#", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error("#", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error("#", "after object name (expecting ':')").with_pos(" { \"fizz\" ", "/fizz"),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MissingComma"),
    in: " { \"fizz\" : \"buzz\" \"gazz\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("\"", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("buzz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error("\"", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error("\"", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\" : \"buzz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MissingComma/GotColon"),
    in: " { \"fizz\" : \"buzz\" : \"gazz\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("buzz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\" : \"buzz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MissingComma/GotHash"),
    in: " { \"fizz\" : \"buzz\" # \"gazz\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("#", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("buzz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error("#", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error("#", "after object value (expecting ',' or '}')").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\" : \"buzz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/ExtraComma/AfterStart"),
    in: " { , } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "at start of value").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of value").with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/ExtraComma/AfterValue"),
    in: " { \"fizz\" : \"buzz\" , } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("}", "at start of string (expecting '\"')").with_pos(" { \"fizz\" : \"buzz\" , ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("buzz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "at start of value").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of value").with_pos(" { \"fizz\" : \"buzz\" ", ""),
        want_pointer: "",
    }],
    want_offset: " { \"fizz\" : \"buzz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/InvalidName/GotNull"),
    in: " { null : null } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("n", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 'n',
        want_out: zero_token,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 'n',
        want_out: zero_value,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/InvalidName/GotFalse"),
    in: " { false : false } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("f", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 'f',
        want_out: zero_token,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 'f',
        want_out: zero_value,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/InvalidName/GotTrue"),
    in: " { true : true } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("t", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 't',
        want_out: zero_token,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 't',
        want_out: zero_value,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/InvalidName/GotNumber"),
    in: " { 0 : 0 } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("0", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '0',
        want_out: zero_token,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '0',
        want_out: zero_value,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/InvalidName/GotObject"),
    in: " { {} : {} } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("{", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_token,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/InvalidName/GotArray"),
    in: " { [] : [] } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("[", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_token,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(err_non_string_name).with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/MismatchingDelim"),
    in: " { ] ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error("]", "at start of string (expecting '\"')").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: ']',
        want_out: zero_token,
        want_err: new_invalid_character_error("]", "at start of value").with_pos(" { ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: ']',
        want_out: zero_value,
        want_err: new_invalid_character_error("]", "at start of value").with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidObject/InvalidValue"),
    in: " { } ",
    calls: [DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '}',
        want_out: zero_value,
        want_err: new_invalid_character_error("}", "at start of value").with_pos(" { ", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidObject/UniqueNames"),
    in: "{\"0\":0,\"1\":1} ",
    calls: [
        DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '"', want_out: string_val("1"), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '0', want_out: uint_val(1), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '}', want_out: end_object, want_err: nil, want_pointer: "" }
    ],
    want_offset: "{\"0\":0,\"1\":1}".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidObject/DuplicateNames"),
    opts: [allow_duplicate_names(true)],
    in: "{\"0\":0,\"0\":0} ",
    calls: [
        DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '"', want_out: string_val("0"), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" },
        DecoderMethodCall { want_kind: '}', want_out: end_object, want_err: nil, want_pointer: "" }
    ],
    want_offset: "{\"0\":0,\"0\":0}".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidObject/DuplicateNames"),
    in: "{\"X\":{},\"Y\":{},\"X\":{}} ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{},", "/X"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("X"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '}', want_out: end_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("Y"), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '}', want_out: end_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(err_duplicate_name).with_pos("{\"X\":{},\"Y\":{},", "/X"),
        want_pointer: "/Y",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(err_duplicate_name).with_pos("{\"0\":{},\"Y\":{},", "/X"),
        want_pointer: "/Y",
    }],
    want_offset: "{\"0\":{},\"1\":{}".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedArray/AfterStart"),
    in: "[",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("[", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[", ""),
        want_pointer: "",
    }],
    want_offset: "[".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedArray/AfterValue"),
    in: "[0",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[0", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("[0", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[0", ""),
        want_pointer: "",
    }],
    want_offset: "[0".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("TruncatedArray/AfterComma"),
    in: "[0,",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[0,", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '0', want_out: uint_val(0), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("[0,", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[0,", ""),
        want_pointer: "",
    }],
    want_offset: "[0".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidArray/MissingComma"),
    in: " [ \"fizz\" \"buzz\" ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: new_invalid_character_error("\"", "after array element (expecting ',' or ']')").with_pos(" [ \"fizz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("fizz"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error("\"", "after array element (expecting ',' or ']')").with_pos(" [ \"fizz\" ", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error("\"", "after array element (expecting ',' or ']')").with_pos(" [ \"fizz\" ", ""),
        want_pointer: "",
    }],
    want_offset: " [ \"fizz\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidArray/MismatchingDelim"),
    in: " [ } ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: new_invalid_character_error("}", "at start of value").with_pos(" [ ", "/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '}',
        want_out: zero_token,
        want_err: new_invalid_character_error("}", "at start of value").with_pos(" [ ", "/0"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '}',
        want_out: zero_value,
        want_err: new_invalid_character_error("}", "at start of value").with_pos(" [ ", "/0"),
        want_pointer: "",
    }],
    want_offset: " [".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidArray/InvalidValue"),
    in: " [ ] ",
    calls: [DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: ']',
        want_out: zero_value,
        want_err: new_invalid_character_error("]", "at start of value").with_pos(" [ ", "/0"),
        want_pointer: "",
    }],
    want_offset: " [".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidDelim/AfterTopLevel"),
    in: "\"\",",
    calls: [DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "at start of value").with_pos("\"\"", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of value").with_pos("\"\"", ""),
        want_pointer: "",
    }],
    want_offset: "\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidDelim/AfterBeginObject"),
    in: "{:",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "at start of string (expecting '\"')").with_pos("{", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(":", "at start of value").with_pos("{", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "at start of value").with_pos("{", ""),
        want_pointer: "",
    }],
    want_offset: "{".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidDelim/AfterObjectName"),
    in: "{\"\",",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos("{\"\"", "/"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos("{\"\"", "/"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "after object name (expecting ':')").with_pos("{\"\"", "/"),
        want_pointer: "",
    }],
    want_offset: "{\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidDelim/AfterObjectName"),
    in: "{\"\":",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"\":", "/"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{\"\":", "/"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"\":", "/"),
        want_pointer: "",
    }],
    want_offset: "{\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidDelim/AfterObjectValue"),
    in: "{\"\":\"\":",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos("{\"\":\"\"", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos("{\"\":\"\"", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "after object value (expecting ',' or '}')").with_pos("{\"\":\"\"", ""),
        want_pointer: "",
    }],
    want_offset: "{\"\":\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidDelim/AfterObjectValue"),
    in: "{\"\":\"\",",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"\":\"\",", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("{\"\":\"\",", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("{\"\":\"\",", ""),
        want_pointer: "",
    }],
    want_offset: "{\"\":\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidDelim/AfterBeginArray"),
    in: "[,",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of value").with_pos("[", "/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(",", "at start of value").with_pos("[", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(",", "at start of value").with_pos("[", ""),
        want_pointer: "",
    }],
    want_offset: "[".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("InvalidDelim/AfterArrayValue"),
    in: "[\"\":",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "after array element (expecting ',' or ']')").with_pos("[\"\"", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: new_invalid_character_error(":", "after array element (expecting ',' or ']')").with_pos("[\"\"", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: new_invalid_character_error(":", "after array element (expecting ',' or ']')").with_pos("[\"\"", ""),
        want_pointer: "",
    }],
    want_offset: "[\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ValidDelim/AfterArrayValue"),
    in: "[\"\",",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[\"\",", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val(""), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_token,
        want_err: e(io::err_unexpected_eof).with_pos("[\"\",", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: 0,
        want_out: zero_value,
        want_err: e(io::err_unexpected_eof).with_pos("[\"\",", ""),
        want_pointer: "",
    }],
    want_offset: "[\"\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } { name: jsontest::name("ErrorPosition"), in: " \"a" + "\xff" + "0\" ", calls: [DecoderMethodCall {
    want_kind: '"',
    want_out: zero_value,
    want_err: e(jsonwire::err_invalid_utf8).with_pos(" \"a", ""),
    want_pointer: "",
}, DecoderMethodCall {
    want_kind: '"',
    want_out: zero_token,
    want_err: e(jsonwire::err_invalid_utf8).with_pos(" \"a", ""),
    want_pointer: "",
}] }, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/0"),
    in: " [ \"a" + "\xff" + "1\" ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a", "/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a", "/0"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a", "/0"),
        want_pointer: "",
    }],
    want_offset: " [".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/1"),
    in: " [ \"a1\" , \"b" + "\xff" + "1\" ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , \"b", "/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , \"b", "/1"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , \"b", "/1"),
        want_pointer: "",
    }],
    want_offset: " [ \"a1\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/0/0"),
    in: " [ [ \"a" + "\xff" + "2\" ] ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a", "/0/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a", "/0/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "/0" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a", "/0/0"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a", "/0/0"),
        want_pointer: "",
    }],
    want_offset: " [ [".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/1/0"),
    in: " [ \"a1\" , [ \"a" + "\xff" + "2\" ] ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a", "/1/0"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/0" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a", "/1/0"),
        want_pointer: "/0",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "/1" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a", "/1/0"),
        want_pointer: "/1",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a", "/1/0"),
        want_pointer: "/1",
    }],
    want_offset: " [ \"a1\" , [".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/0/1"),
    in: " [ [ \"a2\" , \"b" + "\xff" + "2\" ] ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a2\" , \"b", "/0/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a2\" , \"b", "/0/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "/0" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/0/0" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a2\" , \"b", "/0/1"),
        want_pointer: "/0/0",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ [ \"a2\" , \"b", "/0/1"),
        want_pointer: "/0/0",
    }],
    want_offset: " [ [ \"a2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/1/1"),
    in: " [ \"a1\" , [ \"a2\" , \"b" + "\xff" + "2\" ] ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a2\" , \"b", "/1/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/0" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a2\" , \"b", "/1/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "/1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/1/0" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a2\" , \"b", "/1/1"),
        want_pointer: "/1/0",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , [ \"a2\" , \"b", "/1/1"),
        want_pointer: "/1/0",
    }],
    want_offset: " [ \"a1\" , [ \"a2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/a1-"),
    in: " { \"a" + "\xff" + "1\" : \"b1\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a", ""),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a", ""),
        want_pointer: "",
    }],
    want_offset: " {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/a1"),
    in: " { \"a1\" : \"b" + "\xff" + "1\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b", "/a1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b", "/a1"),
        want_pointer: "",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b", "/a1"),
        want_pointer: "",
    }],
    want_offset: " { \"a1\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/c1-"),
    in: " { \"a1\" : \"b1\" , \"c" + "\xff" + "1\" : \"d1\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c", ""),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("b1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" : \"c", ""),
        want_pointer: "/a1",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" : \"c", ""),
        want_pointer: "/a1",
    }],
    want_offset: " { \"a1\" : \"b1\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/c1"),
    in: " { \"a1\" : \"b1\" , \"c1\" : \"d" + "\xff" + "1\" } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : \"d", "/c1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("b1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("c1"), want_err: nil, want_pointer: "/c1" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" : \"c1\" : \"d", "/c1"),
        want_pointer: "/c1",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" : \"c1\" : \"d", "/c1"),
        want_pointer: "/c1",
    }],
    want_offset: " { \"a1\" : \"b1\" , \"c1\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/a1/a2-"),
    in: " { \"a1\" : { \"a" + "\xff" + "2\" : \"b2\" } } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a", "/a1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a", "/a1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "/a1" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a", "/a1"),
        want_pointer: "/a1",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a", "/a1"),
        want_pointer: "/a1",
    }],
    want_offset: " { \"a1\" : {".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/a1/a2"),
    in: " { \"a1\" : { \"a2\" : \"b" + "\xff" + "2\" } } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b", "/a1/a2"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b", "/a1/a2"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/a1/a2" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b", "/a1/a2"),
        want_pointer: "/a1/a2",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b", "/a1/a2"),
        want_pointer: "/a1/a2",
    }],
    want_offset: " { \"a1\" : { \"a2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/a1/c2-"),
    in: " { \"a1\" : { \"a2\" : \"b2\" , \"c" + "\xff" + "2\" : \"d2\" } } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c", "/a1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/a1/a2" }, DecoderMethodCall { want_kind: '"', want_out: string_val("b2"), want_err: nil, want_pointer: "/a1/a2" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c", "/a1"),
        want_pointer: "/a1/a2",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c", "/a1"),
        want_pointer: "/a1/a2",
    }],
    want_offset: " { \"a1\" : { \"a2\" : \"b2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/a1/c2"),
    in: " { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d" + "\xff" + "2\" } } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d", "/a1/c2"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d", "/a1/c2"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/a1/a2" }, DecoderMethodCall { want_kind: '"', want_out: string_val("b2"), want_err: nil, want_pointer: "/a1/a2" }, DecoderMethodCall { want_kind: '"', want_out: string_val("c2"), want_err: nil, want_pointer: "/a1/c2" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d", "/a1/c2"),
        want_pointer: "/a1/c2",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : { \"a2\" : \"b2\" , \"c2\" : \"d", "/a1/c2"),
        want_pointer: "/a1/c2",
    }],
    want_offset: " { \"a1\" : { \"a2\" : \"b2\" , \"c2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/1/a2"),
    in: " [ \"a1\" , { \"a2\" : \"b" + "\xff" + "2\" } ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , { \"a2\" : \"b", "/1/a2"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/0" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , { \"a2\" : \"b", "/1/a2"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "/1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/1/a2" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , { \"a2\" : \"b", "/1/a2"),
        want_pointer: "/1/a2",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ \"a1\" , { \"a2\" : \"b", "/1/a2"),
        want_pointer: "/1/a2",
    }],
    want_offset: " [ \"a1\" , { \"a2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/c1/1"),
    in: " { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b" + "\xff" + "2\" ] } ",
    calls: [DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b", "/c1/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("b1"), want_err: nil, want_pointer: "/a1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("c1"), want_err: nil, want_pointer: "/c1" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b", "/c1/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "/c1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/c1/0" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b", "/c1/1"),
        want_pointer: "/c1/0",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" { \"a1\" : \"b1\" , \"c1\" : [ \"a2\" , \"b", "/c1/1"),
        want_pointer: "/c1/0",
    }],
    want_offset: " { \"a1\" : \"b1\" , \"c1\" : [ \"a2\"".length(),
}, struct { name: jsontest::CaseName, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer } {
    name: jsontest::name("ErrorPosition/0/a1/1/c3/1"),
    in: " [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b" + "\xff" + "4\" ] } ] } ] ",
    calls: [DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "/0" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a1"), want_err: nil, want_pointer: "/0/a1" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a2"), want_err: nil, want_pointer: "/0/a1/0" }, DecoderMethodCall {
        want_kind: '{',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '{', want_out: begin_object, want_err: nil, want_pointer: "/0/a1/1" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a3"), want_err: nil, want_pointer: "/0/a1/1/a3" }, DecoderMethodCall { want_kind: '"', want_out: string_val("b3"), want_err: nil, want_pointer: "/0/a1/1/a3" }, DecoderMethodCall { want_kind: '"', want_out: string_val("c3"), want_err: nil, want_pointer: "/0/a1/1/c3" }, DecoderMethodCall {
        want_kind: '[',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "",
    }, DecoderMethodCall { want_kind: '[', want_out: begin_array, want_err: nil, want_pointer: "/0/a1/1/c3" }, DecoderMethodCall { want_kind: '"', want_out: string_val("a4"), want_err: nil, want_pointer: "/0/a1/1/c3/0" }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_value,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "/0/a1/1/c3/0",
    }, DecoderMethodCall {
        want_kind: '"',
        want_out: zero_token,
        want_err: e(jsonwire::err_invalid_utf8).with_pos(" [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\" , \"b", "/0/a1/1/c3/1"),
        want_pointer: "/0/a1/1/c3/0",
    }],
    want_offset: " [ { \"a1\" : [ \"a2\" , { \"a3\" : \"b3\" , \"c3\" : [ \"a4\"".length(),
}]

// test_decoder_errors test that Decoder errors occur when we expect and
// leaves the Decoder in a consistent state.
export function test_decoder_errors(mutable t: &testing::T) {
    for td in decoder_error_testdata {
        t.run(path::join(td.name.name), function(t: &testing::T) {
            test_decoder_errors_inner(t, td.name.where, td.opts, td.in, td.calls, td.want_offset)
        })
    }
}

function test_decoder_errors_inner(mutable t: &testing::T, where: jsontest::CasePos, opts: [Options], in: string, calls: [DecoderMethodCall], want_offset: integer) {
    let src = bytes::new_buffer_string(in)
    let mutable dec = new_decoder(src, opts...)
    for (i, call) in calls {
        let got_kind = dec.peek_kind()
        if got_kind != call.want_kind {
            t.fatalf("%s: %d: Decoder.PeekKind = %v, want %v", where, i, got_kind, call.want_kind)
        }
        let mutable got_err: Error = nil
        when call.want_out is {
            Token as want_out => {
                let mutable got_out = Token {}
                (got_out, got_err) = dec.read_token()
                if got_out.string() != want_out.string() {
                    t.fatalf("%s: %d: Decoder.ReadToken = %v, want %v", where, i, got_out, want_out)
                }
            }
            Value as want_out => {
                let mutable got_out: Value = nil
                (got_out, got_err) = dec.read_value()
                if got_out as string != want_out as string {
                    t.fatalf("%s: %d: Decoder.ReadValue = %s, want %s", where, i, got_out, want_out)
                }
            }
        }
        if not equal_error(got_err, call.want_err) {
            t.fatalf("%s: %d: error mismatch:\ngot  %v\nwant %v", where, i, got_err, call.want_err)
        }
        if call.want_pointer != "" {
            let got_pointer = dec.stack_pointer()
            if got_pointer != call.want_pointer {
                t.fatalf("%s: %d: Decoder.StackPointer = %s, want %s", where, i, got_pointer, call.want_pointer)
            }
        }
    }
    let got_offset = dec.input_offset() as integer
    if got_offset != want_offset {
        t.fatalf("%s: Decoder.InputOffset = %v, want %v", where, got_offset, want_offset)
    }
    let got_unread = dec.s.decode_buffer.unread_buffer() as string
    let want_unread = in[want_offset..]
    if not strings::has_prefix(want_unread, got_unread) {
        t.fatalf("%s: Decoder.UnreadBuffer = %v, want %v", where, got_unread, want_unread)
    }
}

// test_buffer_decoder tests that we detect misuses of bytes.Buffer with Decoder.
export function test_buffer_decoder(mutable t: &testing::T) {
    let mutable bb = bytes::new_buffer_string("[null, false, true]")
    let mutable dec = new_decoder(bb)
    let mutable err: Error = nil
    loop {
        {
            (_, err) = dec.read_token()
            if err != nil {
                break
            }
        }
        bb.write_byte(' ')
    }
    let want = &IoError { action: "read", err: err_buffer_write_after_next }
    if not equal_error(err, want) {
        t.fatalf("error mismatch: got %v, want %v", err, want)
    }
}

let resumable_decoder_testdata = [
    "0", "123456789", "0.0", "0.123456789", "0e0", "0e+0", "0e123456789", "0e+123456789",
    "123456789.123456789e+123456789", "-0", "-123456789", "-0.0", "-0.123456789", "-0e0",
    "-0e-0", "-0e123456789", "-0e-123456789", "-123456789.123456789e-123456789", "\"\"",
    "\"a\"", "\"ab\"", "\"abc\"", "\"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz\"",
    "\"\\\"\\\\\\/\\b\\f\\n\\r\\t\"",
    "\"\\u0022\\u005c\\u002f\\u0008\\u000c\\u000a\\u000d\\u0009\"", "\"\\ud800\\udead\"",
    "\"\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602\"",
    "\"\\u0080\\u00f6\\u20ac\\ud799\\ue000\\ufb33\\ufffd\\ud83d\\ude02\""
]

// test_resumable_decoder tests that resume logic for parsing a
// JSON string and number properly works across every possible split point.
export function test_resumable_decoder(mutable t: &testing::T) {
    for want in resumable_decoder_testdata {
        t.run("", function(mutable t: &testing::T) {
            let mutable dec = new_decoder(iotest::one_byte_reader(strings::new_reader(want)))
            let (got, err) = dec.read_value()
            if err != nil {
                t.fatalf("Decoder.ReadValue error: %v", err)
            }
            if got as string != want {
                t.fatalf("Decoder.ReadValue = %s, want %s", got, want)
            }
        })
    }
}

// test_blocking_decoder verifies that JSON values except numbers can be
// synchronously sent and received on a blocking pipe without a deadlock.
// Numbers are the exception since termination cannot be determined until
// either the pipe ends or a non-numeric character is encountered.
export function test_blocking_decoder(mutable t: &testing::T) {
    let values = ["null", "false", "true", "\"\"", "{}", "[]"]
    let (r, w) = net::pipe()
    defer r.close()
    defer w.close()
    let mutable enc = new_encoder(w, jsonflags::OMIT_TOP_LEVEL_NEWLINE | 1)
    let mutable dec = new_decoder(r)
    let err_ch = Channel<Error>::new()
    for want in values {
        concurrently { function() {
            err_ch.send(enc.write_value(want as Value))
        }() }
        let (tok, err) = dec.read_token()
        if err != nil {
            t.fatalf("Decoder.ReadToken error: %v", err)
        }
        let mutable got = tok.string()
        when tok.kind() is {
            '"' => {
                got = "\"" + got + "\""
            }
            '{' | '[' => {
                let (tok, err) = dec.read_token()
                if err != nil {
                    t.fatalf("Decoder.ReadToken error: %v", err)
                }
                got += tok.string()
            }
        }
        if got != want {
            t.fatalf("ReadTokens = %s, want %s", got, want)
        }
        {
            let err = err_ch.receive()
            if err != nil {
                t.fatalf("Encoder.WriteValue error: %v", err)
            }
        }
    }
    for want in values {
        concurrently { function() {
            err_ch.send(enc.write_value(want as Value))
        }() }
        let (got, err) = dec.read_value()
        if err != nil {
            t.fatalf("Decoder.ReadValue error: %v", err)
        }
        if got as string != want {
            t.fatalf("ReadValue = %s, want %s", got, want)
        }
        {
            let err = err_ch.receive()
            if err != nil {
                t.fatalf("Encoder.WriteValue error: %v", err)
            }
        }
    }
}

export function test_peekable_decoder(mutable t: &testing::T) {
    type Operation = any
    struct PeekKind {
        want: Kind,
    }
    struct ReadToken {
        want_kind: Kind,
        want_err: Error,
    }
    struct ReadValue {
        want_kind: Kind,
        want_err: Error,
    }
    struct WriteString {
        in: string,
    }
    let ops: [Operation] = [
        PeekKind { want: 0 }, WriteString { in: "[ " },
        ReadToken { want_kind: 0, want_err: io::eof }, ReadToken { want_kind: '[', want_err: nil },
        PeekKind { want: 0 }, WriteString { in: "] " },
        ReadValue { want_kind: 0, want_err: e(io::err_unexpected_eof).with_pos("[ ", "") },
        ReadValue { want_kind: 0, want_err: new_invalid_character_error("]", "at start of value").with_pos("[ ", "/0") },
        ReadToken { want_kind: ']', want_err: nil }, WriteString { in: "[ " },
        ReadToken { want_kind: '[', want_err: nil }, WriteString { in: " null " },
        PeekKind { want: 'n' }, PeekKind { want: 'n' },
        ReadToken { want_kind: 'n', want_err: nil }, WriteString { in: ", " },
        PeekKind { want: 0 }, WriteString { in: "fal" }, PeekKind { want: 'f' },
        ReadValue { want_kind: 0, want_err: e(io::err_unexpected_eof).with_pos("[ ] [  null , fal", "/1") },
        WriteString { in: "se " }, ReadValue { want_kind: 'f', want_err: nil },
        PeekKind { want: 0 }, WriteString { in: " , " }, PeekKind { want: 0 },
        WriteString { in: " \"\" " },
        ReadValue { want_kind: 0, want_err: e(io::err_unexpected_eof).with_pos("[ ] [  null , false  , ", "") },
        ReadValue { want_kind: '"', want_err: nil }, WriteString { in: " , 0" },
        PeekKind { want: '0' }, ReadToken { want_kind: '0', want_err: nil },
        WriteString { in: " , {} , []" }, PeekKind { want: '{' },
        ReadValue { want_kind: '{', want_err: nil }, ReadValue { want_kind: '[', want_err: nil },
        WriteString { in: "]" }, ReadToken { want_kind: ']', want_err: nil }
    ]
    let mutable bb = Anon_decode_test_0 { buffer: &bytes::Buffer {} }
    let mutable d = new_decoder(bb)
    for (i, op) in ops {
        {
            let op = op
            when op is {
                PeekKind as op => {
                    {
                        let got = d.peek_kind()
                        if got != op.want {
                            t.fatalf("%d: Decoder.PeekKind() = %v, want %v", i, got, op.want)
                        }
                    }
                }
                ReadToken as op => {
                    let (got_tok, got_err) = d.read_token()
                    let got_kind = got_tok.kind()
                    if got_kind != op.want_kind or not equal_error(got_err, op.want_err) {
                        t.fatalf("%d: Decoder.ReadToken() = (%v, %v), want (%v, %v)", i, got_kind, got_err, op.want_kind, op.want_err)
                    }
                }
                ReadValue as op => {
                    let (got_val, got_err) = d.read_value()
                    let got_kind = got_val.kind()
                    if got_kind != op.want_kind or not equal_error(got_err, op.want_err) {
                        t.fatalf("%d: Decoder.ReadValue() = (%v, %v), want (%v, %v)", i, got_kind, got_err, op.want_kind, op.want_err)
                    }
                }
                WriteString as op => {
                    bb.buffer.write_string(op.in)
                }
                _ => {
                    panic(fmt::sprintf("unknown operation: %T", op))
                }
            }
        }
    }
}

// test_decoder_reset tests that the decoder preserves its internal
// buffer between Reset calls to avoid frequent allocations when reusing the decoder.
// It ensures that the buffer capacity is maintained while avoiding aliasing
// issues with `bytes::Buffer`.
export function test_decoder_reset(mutable t: &testing::T) {
    let large_json = "{\"key1\":\"value1\",\"key2\":\"value2\",\"key3\":\"value3\",\"key4\":\"value4\",\"key5\":\"value5\"}"
    let mutable dec = new_decoder(strings::new_reader(large_json))
    t.run("Test capacity preservation", function(mutable t: &testing::T) {
        let (val1, mutable err) = dec.read_value()
        if err != nil {
            t.fatalf("first ReadValue failed: %v", err)
        }
        if val1 as string != large_json {
            t.fatalf("first ReadValue = %q, want %q", val1, large_json)
        }
        let initial_capacity = dec.s.decode_buffer.buf.capacity()
        if initial_capacity == 0 {
            t.fatalf("expected non-zero buffer capacity after first use")
        }
        dec.reset(strings::new_reader(large_json))
        let preserved_capacity = dec.s.decode_buffer.buf.capacity()
        if preserved_capacity < initial_capacity {
            t.fatalf("buffer capacity reduced after Reset: got %d, want at least %d", preserved_capacity, initial_capacity)
        }
        let (val2, _re_1_1) = dec.read_value()
        err = _re_1_1
        if err != nil {
            t.fatalf("second ReadValue failed: %v", err)
        }
        if val2 as string != large_json {
            t.fatalf("second ReadValue = %q, want %q", val2, large_json)
        }
    })
    let mutable bb_buf: [byte] = nil
    t.run("Test aliasing with bytes.Buffer", function(mutable t: &testing::T) {
        let mutable bb = bytes::new_buffer_string(large_json)
        dec.reset(bb)
        bb_buf = bb.bytes()
        let (val3, err) = dec.read_value()
        if err != nil {
            t.fatalf("fourth ReadValue failed: %v", err)
        }
        if val3 as string != large_json {
            t.fatalf("fourth ReadValue = %q, want %q", val3, large_json)
        }
        if dec.s.decode_buffer.buf.length() == 0 or bb_buf.length() == 0 or &dec.s.decode_buffer.buf[0] != &bb_buf[0] {
            t.fatalf("decoder buffer does not alias bytes.Buffer")
        }
    })
    t.run("Test aliasing removed after Reset", function(mutable t: &testing::T) {
        dec.reset(strings::new_reader(large_json))
        let (val4, err) = dec.read_value()
        if err != nil {
            t.fatalf("fifth ReadValue failed: %v", err)
        }
        if val4 as string != large_json {
            t.fatalf("fourth ReadValue = %q, want %q", val4, large_json)
        }
        if dec.s.decode_buffer.buf.length() == 0 or bb_buf.length() == 0 or &dec.s.decode_buffer.buf[0] == &bb_buf[0] {
            t.fatalf("decoder buffer aliases bytes.Buffer")
        }
    })
}

struct Anon_decode_test_0 {
    export buffer: &bytes::Buffer,
}

export function (self_recv: Anon_decode_test_0).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: Anon_decode_test_0).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: Anon_decode_test_0).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: Anon_decode_test_0).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: Anon_decode_test_0).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: Anon_decode_test_0).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: Anon_decode_test_0).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: Anon_decode_test_0).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: Anon_decode_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: Anon_decode_test_0).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: Anon_decode_test_0).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: Anon_decode_test_0).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: Anon_decode_test_0).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: Anon_decode_test_0).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: Anon_decode_test_0).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: Anon_decode_test_0).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: Anon_decode_test_0).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: Anon_decode_test_0).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: Anon_decode_test_0).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: Anon_decode_test_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: Anon_decode_test_0).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: Anon_decode_test_0).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: Anon_decode_test_0).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: Anon_decode_test_0).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

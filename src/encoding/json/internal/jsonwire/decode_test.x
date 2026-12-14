// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonwire/decode_test.go
module jsonwire

import errors
import io
import math
import reflect
import strings
import testing

export function test_consume_whitespace(mutable t: &testing::T) {
    let tests: [struct { in: string, want: integer }] = [
        struct { in: string, want: integer } { in: "", want: 0 },
        struct { in: string, want: integer } { in: "a", want: 0 },
        struct { in: string, want: integer } { in: " a", want: 1 },
        struct { in: string, want: integer } { in: " a ", want: 1 },
        struct { in: string, want: integer } { in: " \n\r\ta", want: 4 },
        struct { in: string, want: integer } { in: " \n\r\t \n\r\t \n\r\t \n\r\t", want: 16 },
        struct { in: string, want: integer } { in: "\u00a0", want: 0 }
    ]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            {
                let got = consume_whitespace(tt.in as [byte])
                if got != tt.want {
                    t.common.errorf("ConsumeWhitespace(%q) = %v, want %v", tt.in, got, tt.want)
                }
            }
        })
    }
}

export function test_consume_literal(mutable t: &testing::T) {
    let tests: [struct { literal: string, in: string, want: integer, want_err: Error }] = [struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "",
        want: 0,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "n",
        want: 1,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "nu",
        want: 2,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "nul",
        want: 3,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "null",
        want: 4,
        want_err: nil,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "nullx",
        want: 4,
        want_err: nil,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "x",
        want: 0,
        want_err: new_invalid_character_error("x", "in literal null (expecting 'n')"),
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "null",
        in: "nuxx",
        want: 2,
        want_err: new_invalid_character_error("x", "in literal null (expecting 'l')"),
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "",
        want: 0,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "f",
        want: 1,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "fa",
        want: 2,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "fal",
        want: 3,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "fals",
        want: 4,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "false",
        want: 5,
        want_err: nil,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "falsex",
        want: 5,
        want_err: nil,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "x",
        want: 0,
        want_err: new_invalid_character_error("x", "in literal false (expecting 'f')"),
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "false",
        in: "falsx",
        want: 4,
        want_err: new_invalid_character_error("x", "in literal false (expecting 'e')"),
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "",
        want: 0,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "t",
        want: 1,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "tr",
        want: 2,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "tru",
        want: 3,
        want_err: io::err_unexpected_eof,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "true",
        want: 4,
        want_err: nil,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "truex",
        want: 4,
        want_err: nil,
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "x",
        want: 0,
        want_err: new_invalid_character_error("x", "in literal true (expecting 't')"),
    }, struct { literal: string, in: string, want: integer, want_err: Error } {
        literal: "true",
        in: "trux",
        want: 3,
        want_err: new_invalid_character_error("x", "in literal true (expecting 'e')"),
    }]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            let mutable got: integer = 0
            when tt.literal is {
                "null" => {
                    got = consume_null(tt.in as [byte])
                }
                "false" => {
                    got = consume_false(tt.in as [byte])
                }
                "true" => {
                    got = consume_true(tt.in as [byte])
                }
                _ => {
                    t.common.errorf("invalid literal: %v", tt.literal)
                }
            }
            when {
                tt.want_err == nil and got != tt.want => {
                    t.common.errorf("Consume%v(%q) = %v, want %v", strings::title(tt.literal), tt.in, got, tt.want)
                }
                tt.want_err != nil and got != 0 => {
                    t.common.errorf("Consume%v(%q) = %v, want %v", strings::title(tt.literal), tt.in, got, 0)
                }
            }
            let mutable got_err: Error = nil
            (got, got_err) = consume_literal(tt.in as [byte], tt.literal)
            if got != tt.want or not reflect::deep_equal(got_err, tt.want_err) {
                t.common.errorf("ConsumeLiteral(%q, %q) = (%v, %v), want (%v, %v)", tt.in, tt.literal, got, got_err, tt.want, tt.want_err)
            }
        })
    }
}

export function test_consume_string(mutable t: &testing::T) {
    let err_prev = errors::new("same as previous error")
    let tests: [struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error }] = [struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "",
        simple: false,
        want: 0,
        want_utf8: 0,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\"",
        simple: true,
        want: 2,
        want_utf8: 2,
        want_flags: 0,
        want_unquote: "",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\"x",
        simple: true,
        want: 2,
        want_utf8: 2,
        want_flags: 0,
        want_unquote: "",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: new_invalid_character_error("x", "after string value"),
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: " \"\"x",
        simple: false,
        want: 0,
        want_utf8: 0,
        want_flags: 0,
        want_unquote: "",
        want_err: new_invalid_character_error(" ", "at start of string (expecting '\"')"),
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"hello",
        simple: false,
        want: 6,
        want_utf8: 6,
        want_flags: 0,
        want_unquote: "hello",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"hello\"",
        simple: true,
        want: 7,
        want_utf8: 7,
        want_flags: 0,
        want_unquote: "hello",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\x00\"",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "",
        want_err: new_invalid_character_error("\x00", "in string (expecting non-control character)"),
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\u0000\"",
        simple: false,
        want: 8,
        want_utf8: 8,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "\x00",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\x1f\"",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "",
        want_err: new_invalid_character_error("\x1f", "in string (expecting non-control character)"),
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\u001f\"",
        simple: false,
        want: 8,
        want_utf8: 8,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "\x1f",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz\"",
        simple: true,
        want: 54,
        want_utf8: 54,
        want_flags: 0,
        want_unquote: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\" !#$%'()*+,-./0123456789:;=?@[]^_`{|}~\x7f\"",
        simple: true,
        want: 41,
        want_utf8: 41,
        want_flags: 0,
        want_unquote: " !#$%'()*+,-./0123456789:;=?@[]^_`{|}~\x7f",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"&\"",
        simple: false,
        want: 3,
        want_utf8: 3,
        want_flags: 0,
        want_unquote: "&",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"<\"",
        simple: false,
        want: 3,
        want_utf8: 3,
        want_flags: 0,
        want_unquote: "<",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\">\"",
        simple: false,
        want: 3,
        want_utf8: 3,
        want_flags: 0,
        want_unquote: ">",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\x80\"",
        simple: false,
        want: 4,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xff\"",
        simple: false,
        want: 4,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xc0",
        simple: false,
        want: 3,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xc0\x80\"",
        simple: false,
        want: 5,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xe0",
        simple: false,
        want: 2,
        want_utf8: 2,
        want_flags: 0,
        want_unquote: "x",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xe0\x80",
        simple: false,
        want: 4,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xe0\x80\x80\"",
        simple: false,
        want: 6,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd\ufffd",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xf0",
        simple: false,
        want: 2,
        want_utf8: 2,
        want_flags: 0,
        want_unquote: "x",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xf0\x80",
        simple: false,
        want: 4,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xf0\x80\x80",
        simple: false,
        want: 5,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xf0\x80\x80\x80\"",
        simple: false,
        want: 7,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd\ufffd\ufffd",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\xed\xba\xad\"",
        simple: false,
        want: 6,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x\ufffd\ufffd\ufffd",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602\"",
        simple: false,
        want: 25,
        want_utf8: 25,
        want_flags: 0,
        want_unquote: "\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"¢\""[..<2],
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"¢\""[..<3],
        simple: false,
        want: 3,
        want_utf8: 3,
        want_flags: 0,
        want_unquote: "¢",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"¢\""[..<4],
        simple: false,
        want: 4,
        want_utf8: 4,
        want_flags: 0,
        want_unquote: "¢",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"€\""[..<2],
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"€\""[..<3],
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"€\""[..<4],
        simple: false,
        want: 4,
        want_utf8: 4,
        want_flags: 0,
        want_unquote: "€",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"€\""[..<5],
        simple: false,
        want: 5,
        want_utf8: 5,
        want_flags: 0,
        want_unquote: "€",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"𐍈\""[..<2],
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"𐍈\""[..<3],
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"𐍈\""[..<4],
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: 0,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"𐍈\""[..<5],
        simple: false,
        want: 5,
        want_utf8: 5,
        want_flags: 0,
        want_unquote: "𐍈",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"𐍈\""[..<6],
        simple: false,
        want: 6,
        want_utf8: 6,
        want_flags: 0,
        want_unquote: "𐍈",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\\",
        simple: false,
        want: 2,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "x",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\\\"",
        simple: false,
        want: 4,
        want_utf8: 4,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "x\"",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"x\\x\"",
        simple: false,
        want: 2,
        want_utf8: 2,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "x",
        want_err: new_invalid_escape_sequence_error("\\x"),
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\\"\\\\\\b\\f\\n\\r\\t\"",
        simple: false,
        want: 16,
        want_utf8: 16,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "\"\\\b\f\n\r\t",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"/\"",
        simple: true,
        want: 3,
        want_utf8: 3,
        want_flags: 0,
        want_unquote: "/",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\/\"",
        simple: false,
        want: 4,
        want_utf8: 4,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "/",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\u002f\"",
        simple: false,
        want: 8,
        want_utf8: 8,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "/",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\u",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uf",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uff",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\ufff",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM,
        want_unquote: "",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\ufffd",
        simple: false,
        want: 7,
        want_utf8: 7,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\ufffd\"",
        simple: false,
        want: 8,
        want_utf8: 8,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uABCD\"",
        simple: false,
        want: 8,
        want_utf8: 8,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\uabcd",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uefX0\"",
        simple: false,
        want: 1,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "",
        want_err: new_invalid_escape_sequence_error("\\uefX0"),
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uDEAD",
        simple: false,
        want: 7,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uDEAD\"",
        simple: false,
        want: 8,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: nil,
        want_err_utf8: new_invalid_escape_sequence_error("\\uDEAD\""),
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uDEAD______\"",
        simple: false,
        want: 14,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd______",
        want_err: nil,
        want_err_utf8: new_invalid_escape_sequence_error("\\uDEAD______"),
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uDEAD\\uXXXX\"",
        simple: false,
        want: 7,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: new_invalid_escape_sequence_error("\\uXXXX"),
        want_err_utf8: new_invalid_escape_sequence_error("\\uDEAD\\uXXXX"),
        want_err_unquote: new_invalid_escape_sequence_error("\\uXXXX"),
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uDEAD\\uBEEF\"",
        simple: false,
        want: 14,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd\ubeef",
        want_err: nil,
        want_err_utf8: new_invalid_escape_sequence_error("\\uDEAD\\uBEEF"),
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uD800\\udea",
        simple: false,
        want: 7,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: err_prev,
        want_err_unquote: err_prev,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uD800\\udb",
        simple: false,
        want: 7,
        want_utf8: 1,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\ufffd",
        want_err: io::err_unexpected_eof,
        want_err_utf8: new_invalid_escape_sequence_error("\\uD800\\udb"),
        want_err_unquote: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\uD800\\udead\"",
        simple: false,
        want: 14,
        want_utf8: 14,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\U000102ad",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\u0022\\u005c\\u002f\\u0008\\u000c\\u000a\\u000d\\u0009\"",
        simple: false,
        want: 50,
        want_utf8: 50,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\"\\/\b\f\n\r\t",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }, struct { in: string, simple: boolean, want: integer, want_utf8: integer, want_flags: ValueFlags, want_unquote: string, want_err: Error, want_err_utf8: Error, want_err_unquote: Error } {
        in: "\"\\u0080\\u00f6\\u20ac\\ud799\\ue000\\ufb33\\ufffd\\ud83d\\ude02\"",
        simple: false,
        want: 56,
        want_utf8: 56,
        want_flags: STRING_NON_VERBATIM | STRING_NON_CANONICAL,
        want_unquote: "\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602",
        want_err: nil,
        want_err_utf8: nil,
        want_err_unquote: nil,
    }]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            if tt.want_err_utf8 == err_prev {
                tt.want_err_utf8 = tt.want_err
            }
            if tt.want_err_unquote == err_prev {
                tt.want_err_unquote = tt.want_err_utf8
            }
            {
                let got = consume_simple_string(tt.in as [byte])
                when {
                    tt.simple and got != tt.want => {
                        t.common.errorf("consumeSimpleString(%q) = %v, want %v", tt.in, got, tt.want)
                    }
                    not tt.simple and got != 0 => {
                        t.common.errorf("consumeSimpleString(%q) = %v, want %v", tt.in, got, 0)
                    }
                }
            }
            let mutable got_flags: ValueFlags = 0
            let (mutable got, mutable got_err) = consume_string(&got_flags, tt.in as [byte], false)
            if got_flags != tt.want_flags {
                t.common.errorf("consumeString(%q, false) flags = %v, want %v", tt.in, got_flags, tt.want_flags)
            }
            if got != tt.want or not reflect::deep_equal(got_err, tt.want_err) {
                t.common.errorf("consumeString(%q, false) = (%v, %v), want (%v, %v)", tt.in, got, got_err, tt.want, tt.want_err)
            }
            (got, got_err) = consume_string(&got_flags, tt.in as [byte], true)
            if got != tt.want_utf8 or not reflect::deep_equal(got_err, tt.want_err_utf8) {
                t.common.errorf("consumeString(%q, false) = (%v, %v), want (%v, %v)", tt.in, got, got_err, tt.want_utf8, tt.want_err_utf8)
            }
            let mutable got_unquote: [byte] = nil
            (got_unquote, got_err) = append_unquote(nil, tt.in as [byte])
            if got_unquote as string != tt.want_unquote or not reflect::deep_equal(got_err, tt.want_err_unquote) {
                t.common.errorf("AppendUnquote(nil, %q) = (%q, %v), want (%q, %v)", tt.in[..<got], got_unquote, got_err, tt.want_unquote, tt.want_err_unquote)
            }
        })
    }
}

export function test_consume_number(mutable t: &testing::T) {
    let tests: [struct { in: string, simple: boolean, want: integer, want_err: Error }] = [struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "",
        simple: false,
        want: 0,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "\"NaN\"",
        simple: false,
        want: 0,
        want_err: new_invalid_character_error("\"", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "\"Infinity\"",
        simple: false,
        want: 0,
        want_err: new_invalid_character_error("\"", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "\"-Infinity\"",
        simple: false,
        want: 0,
        want_err: new_invalid_character_error("\"", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: ".0",
        simple: false,
        want: 0,
        want_err: new_invalid_character_error(".", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } { in: "0", simple: true, want: 1, want_err: nil }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0",
        simple: false,
        want: 2,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "+0",
        simple: false,
        want: 0,
        want_err: new_invalid_character_error("+", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } { in: "1", simple: true, want: 1, want_err: nil }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1",
        simple: false,
        want: 2,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "00",
        simple: true,
        want: 1,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-00",
        simple: false,
        want: 2,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "01",
        simple: true,
        want: 1,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-01",
        simple: false,
        want: 2,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0i",
        simple: true,
        want: 1,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0i",
        simple: false,
        want: 2,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0f",
        simple: true,
        want: 1,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0f",
        simple: false,
        want: 2,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "9876543210",
        simple: true,
        want: 10,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-9876543210",
        simple: false,
        want: 11,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "9876543210x",
        simple: true,
        want: 10,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-9876543210x",
        simple: false,
        want: 11,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: " 9876543210",
        simple: true,
        want: 0,
        want_err: new_invalid_character_error(" ", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "- 9876543210",
        simple: false,
        want: 1,
        want_err: new_invalid_character_error(" ", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: strings::repeat("9876543210", 1000),
        simple: true,
        want: 10000,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-" + strings::repeat("9876543210", 1000),
        simple: false,
        want: 1 + 10000,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0.",
        simple: false,
        want: 1,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0.",
        simple: false,
        want: 2,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0e",
        simple: false,
        want: 1,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0e",
        simple: false,
        want: 2,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0E",
        simple: false,
        want: 1,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0E",
        simple: false,
        want: 2,
        want_err: io::err_unexpected_eof,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0.0",
        simple: false,
        want: 3,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0.0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0e0",
        simple: false,
        want: 3,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0e0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0E0",
        simple: false,
        want: 3,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0E0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0.0123456789",
        simple: false,
        want: 12,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-0.0123456789",
        simple: false,
        want: 13,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1.f",
        simple: false,
        want: 2,
        want_err: new_invalid_character_error("f", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1.f",
        simple: false,
        want: 3,
        want_err: new_invalid_character_error("f", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1.e",
        simple: false,
        want: 2,
        want_err: new_invalid_character_error("e", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1.e",
        simple: false,
        want: 3,
        want_err: new_invalid_character_error("e", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1e0",
        simple: false,
        want: 3,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1e0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1E0",
        simple: false,
        want: 3,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1E0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1Ex",
        simple: false,
        want: 2,
        want_err: new_invalid_character_error("x", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1Ex",
        simple: false,
        want: 3,
        want_err: new_invalid_character_error("x", "in number (expecting digit)"),
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1e-0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1e-0",
        simple: false,
        want: 5,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1e+0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1e+0",
        simple: false,
        want: 5,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1E-0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1E-0",
        simple: false,
        want: 5,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1E+0",
        simple: false,
        want: 4,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1E+0",
        simple: false,
        want: 5,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1E+00500",
        simple: false,
        want: 8,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1E+00500",
        simple: false,
        want: 9,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1E+00500x",
        simple: false,
        want: 8,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-1E+00500x",
        simple: false,
        want: 9,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "9876543210.0123456789e+01234589x",
        simple: false,
        want: 31,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "-9876543210.0123456789e+01234589x",
        simple: false,
        want: 32,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "1_000_000",
        simple: true,
        want: 1,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0x12ef",
        simple: true,
        want: 1,
        want_err: nil,
    }, struct { in: string, simple: boolean, want: integer, want_err: Error } {
        in: "0x1p-2",
        simple: true,
        want: 1,
        want_err: nil,
    }]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            {
                let got = consume_simple_number(tt.in as [byte])
                when {
                    tt.simple and got != tt.want => {
                        t.common.errorf("ConsumeSimpleNumber(%q) = %v, want %v", tt.in, got, tt.want)
                    }
                    not tt.simple and got != 0 => {
                        t.common.errorf("ConsumeSimpleNumber(%q) = %v, want %v", tt.in, got, 0)
                    }
                }
            }
            let (got, got_err) = consume_number(tt.in as [byte])
            if got != tt.want or not reflect::deep_equal(got_err, tt.want_err) {
                t.common.errorf("ConsumeNumber(%q) = (%v, %v), want (%v, %v)", tt.in, got, got_err, tt.want, tt.want_err)
            }
        })
    }
}

export function test_parse_hex_uint16(mutable t: &testing::T) {
    let tests: [struct { in: string, want: uint16, want_ok: boolean }] = [
        struct { in: string, want: uint16, want_ok: boolean } { in: "", want: 0, want_ok: false },
        struct { in: string, want: uint16, want_ok: boolean } { in: "a", want: 0, want_ok: false },
        struct { in: string, want: uint16, want_ok: boolean } { in: "ab", want: 0, want_ok: false },
        struct { in: string, want: uint16, want_ok: boolean } { in: "abc", want: 0, want_ok: false },
        struct { in: string, want: uint16, want_ok: boolean } { in: "abcd", want: 0xabcd, want_ok: true },
        struct { in: string, want: uint16, want_ok: boolean } { in: "abcde", want: 0, want_ok: false },
        struct { in: string, want: uint16, want_ok: boolean } { in: "9eA1", want: 0x9ea1, want_ok: true },
        struct { in: string, want: uint16, want_ok: boolean } { in: "gggg", want: 0, want_ok: false },
        struct { in: string, want: uint16, want_ok: boolean } { in: "0000", want: 0x0000, want_ok: true },
        struct { in: string, want: uint16, want_ok: boolean } { in: "1234", want: 0x1234, want_ok: true }
    ]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            let (got, got_ok) = parse_hex_uint16(tt.in as [byte])
            if got != tt.want or got_ok != tt.want_ok {
                t.common.errorf("parseHexUint16(%q) = (0x%04x, %v), want (0x%04x, %v)", tt.in, got, got_ok, tt.want, tt.want_ok)
            }
        })
    }
}

export function test_parse_uint(mutable t: &testing::T) {
    let tests: [struct { in: string, want: uint64, want_ok: boolean }] = [
        struct { in: string, want: uint64, want_ok: boolean } { in: "", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "0", want: 0, want_ok: true },
        struct { in: string, want: uint64, want_ok: boolean } { in: "1", want: 1, want_ok: true },
        struct { in: string, want: uint64, want_ok: boolean } { in: "-1", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "1f", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "00", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "01", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "10", want: 10, want_ok: true },
        struct { in: string, want: uint64, want_ok: boolean } { in: "10.9", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: " 10", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "10 ", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "123456789", want: 123456789, want_ok: true },
        struct { in: string, want: uint64, want_ok: boolean } { in: "123456789d", want: 0, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709551614", want: math::MAX_UINT64 - 1, want_ok: true },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709551615", want: math::MAX_UINT64, want_ok: true },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709551616", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709551620", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709551700", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709552000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709560000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073709600000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073710000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744073800000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744074000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744080000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446744100000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446745000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446750000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18446800000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18447000000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18450000000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "18500000000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "19000000000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "19999999999999999999", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "20000000000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "100000000000000000000", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "99999999999999999999999999999999", want: math::MAX_UINT64, want_ok: false },
        struct { in: string, want: uint64, want_ok: boolean } { in: "99999999999999999999999999999999f", want: 0, want_ok: false }
    ]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            let (got, got_ok) = parse_uint(tt.in as [byte])
            if got != tt.want or got_ok != tt.want_ok {
                t.common.errorf("ParseUint(%q) = (%v, %v), want (%v, %v)", tt.in, got, got_ok, tt.want, tt.want_ok)
            }
        })
    }
}

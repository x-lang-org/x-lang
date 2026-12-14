// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonwire/encode_test.go
module jsonwire

import bufio
import bytes
import compress.gzip
import crypto.sha256
import encoding.binary
import encoding.hex
import flag
import math
import net.http
import reflect
import strconv
import strings
import testing
import time
import encoding.json.internal.jsonflags

export function test_append_quote(mutable t: &testing::T) {
    let tests: [struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error }] = [struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "",
        flags: 0,
        want: "\"\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "hello",
        flags: 0,
        want: "\"hello\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\x00",
        flags: 0,
        want: "\"\\u0000\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\x1f",
        flags: 0,
        want: "\"\\u001f\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",
        flags: 0,
        want: "\"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: " !#$%&'()*+,-./0123456789:;<=>?@[]^_`{|}~\x7f",
        flags: 0,
        want: "\" !#$%&'()*+,-./0123456789:;<=>?@[]^_`{|}~\x7f\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: " !#$%&'()*+,-./0123456789:;<=>?@[]^_`{|}~\x7f",
        flags: jsonflags::ESCAPE_FOR_HTML,
        want: "\" !#$%\\u0026'()*+,-./0123456789:;\\u003c=\\u003e?@[]^_`{|}~\x7f\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: " !#$%&'()*+,-./0123456789:;<=>?@[]^_`{|}~\x7f",
        flags: jsonflags::ESCAPE_FOR_JS,
        want: "\" !#$%&'()*+,-./0123456789:;<=>?@[]^_`{|}~\x7f\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\u2027\u2028\u2029\u2030",
        flags: 0,
        want: "\"\u2027\u2028\u2029\u2030\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\u2027\u2028\u2029\u2030",
        flags: jsonflags::ESCAPE_FOR_HTML,
        want: "\"\u2027\u2028\u2029\u2030\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\u2027\u2028\u2029\u2030",
        flags: jsonflags::ESCAPE_FOR_JS,
        want: "\"\u2027\\u2028\\u2029\u2030\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\x80\ufffd",
        flags: 0,
        want: "\"x\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xff\ufffd",
        flags: 0,
        want: "\"x\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xc0",
        flags: 0,
        want: "\"x\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xc0\x80",
        flags: 0,
        want: "\"x\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xe0",
        flags: 0,
        want: "\"x\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xe0\x80",
        flags: 0,
        want: "\"x\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xe0\x80\x80",
        flags: 0,
        want: "\"x\ufffd\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xf0",
        flags: 0,
        want: "\"x\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xf0\x80",
        flags: 0,
        want: "\"x\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xf0\x80\x80",
        flags: 0,
        want: "\"x\ufffd\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xf0\x80\x80\x80",
        flags: 0,
        want: "\"x\ufffd\ufffd\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "x\xed\xba\xad",
        flags: 0,
        want: "\"x\ufffd\ufffd\ufffd\"",
        want_err: nil,
        want_err_utf8: err_invalid_utf8,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\"\\/\b\f\n\r\t",
        flags: 0,
        want: "\"\\\"\\\\/\\b\\f\\n\\r\\t\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "٩(-̮̮̃-̃)۶ ٩(●̮̮̃•̃)۶ ٩(͡๏̯͡๏)۶ ٩(-̮̮̃•̃).",
        flags: 0,
        want: "\"٩(-̮̮̃-̃)۶ ٩(●̮̮̃•̃)۶ ٩(͡๏̯͡๏)۶ ٩(-̮̮̃•̃).\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602",
        flags: 0,
        want: "\"\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602\"",
        want_err: nil,
        want_err_utf8: nil,
    }, struct { in: string, flags: jsonflags::Bools, want: string, want_err: Error, want_err_utf8: Error } {
        in: "\u0000\u001f\u0020\u0022\u0026\u003c\u003e\u005c\u007f\u0080\u2028\u2029\ufffd\U0001f602",
        flags: 0,
        want: "\"\\u0000\\u001f\u0020\\\"\u0026\u003c\u003e\\\\\u007f\u0080\u2028\u2029\ufffd\U0001f602\"",
        want_err: nil,
        want_err_utf8: nil,
    }]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            let mutable flags = jsonflags::Flags {}
            flags.set(tt.flags | 1)
            flags.set(jsonflags::ALLOW_INVALID_UTF8 | 1)
            let (got, got_err) = append_quote(nil, tt.in as [byte], &flags)
            if got as string != tt.want or not reflect::deep_equal(got_err, tt.want_err) {
                t.common.errorf("AppendQuote(nil, %q, ...) = (%s, %v), want (%s, %v)", tt.in, got, got_err, tt.want, tt.want_err)
            }
            flags.set(jsonflags::ALLOW_INVALID_UTF8 | 0)
            {
                let (got, got_err) = append_quote(nil, tt.in as [byte], &flags)
                when {
                    tt.want_err_utf8 == nil and (got as string != tt.want or not reflect::deep_equal(got_err, tt.want_err)) => {
                        t.common.errorf("AppendQuote(nil, %q, ...) = (%s, %v), want (%s, %v)", tt.in, got, got_err, tt.want, tt.want_err)
                    }
                    tt.want_err_utf8 != nil and (not strings::has_prefix(tt.want, got as string) or not reflect::deep_equal(got_err, tt.want_err_utf8)) => {
                        t.common.errorf("AppendQuote(nil, %q, ...) = (%s, %v), want (%s, %v)", tt.in, got, got_err, tt.want, tt.want_err_utf8)
                    }
                }
            }
        })
    }
}

export function test_append_number(mutable t: &testing::T) {
    let tests: [struct { in: float, want32: string, want64: string }] = [
        struct { in: float, want32: string, want64: string } { in: math::E, want32: "2.7182817", want64: "2.718281828459045" },
        struct { in: float, want32: string, want64: string } { in: math::PI, want32: "3.1415927", want64: "3.141592653589793" },
        struct { in: float, want32: string, want64: string } { in: math::SMALLEST_NONZERO_FLOAT32, want32: "1e-45", want64: "1.401298464324817e-45" },
        struct { in: float, want32: string, want64: string } { in: math::SMALLEST_NONZERO_FLOAT64, want32: "0", want64: "5e-324" },
        struct { in: float, want32: string, want64: string } { in: math::MAX_FLOAT32, want32: "3.4028235e+38", want64: "3.4028234663852886e+38" },
        struct { in: float, want32: string, want64: string } { in: math::MAX_FLOAT64, want32: "", want64: "1.7976931348623157e+308" },
        struct { in: float, want32: string, want64: string } { in: 0.1111111111111111, want32: "0.11111111", want64: "0.1111111111111111" },
        struct { in: float, want32: string, want64: string } { in: 0.2222222222222222, want32: "0.22222222", want64: "0.2222222222222222" },
        struct { in: float, want32: string, want64: string } { in: 0.3333333333333333, want32: "0.33333334", want64: "0.3333333333333333" },
        struct { in: float, want32: string, want64: string } { in: 0.4444444444444444, want32: "0.44444445", want64: "0.4444444444444444" },
        struct { in: float, want32: string, want64: string } { in: 0.5555555555555555, want32: "0.5555556", want64: "0.5555555555555555" },
        struct { in: float, want32: string, want64: string } { in: 0.6666666666666666, want32: "0.6666667", want64: "0.6666666666666666" },
        struct { in: float, want32: string, want64: string } { in: 0.7777777777777777, want32: "0.7777778", want64: "0.7777777777777777" },
        struct { in: float, want32: string, want64: string } { in: 0.8888888888888888, want32: "0.8888889", want64: "0.8888888888888888" },
        struct { in: float, want32: string, want64: string } { in: 0.9999999999999999, want32: "1", want64: "0.9999999999999999" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x0000000000000000), want32: "0", want64: "0" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x8000000000000000), want32: "-0", want64: "-0" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x0000000000000001), want32: "0", want64: "5e-324" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x8000000000000001), want32: "-0", want64: "-5e-324" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x7fefffffffffffff), want32: "", want64: "1.7976931348623157e+308" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0xffefffffffffffff), want32: "", want64: "-1.7976931348623157e+308" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x4340000000000000), want32: "9007199000000000", want64: "9007199254740992" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0xc340000000000000), want32: "-9007199000000000", want64: "-9007199254740992" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x4430000000000000), want32: "295147900000000000000", want64: "295147905179352830000" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x44b52d02c7e14af5), want32: "1e+23", want64: "9.999999999999997e+22" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x44b52d02c7e14af6), want32: "1e+23", want64: "1e+23" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x44b52d02c7e14af7), want32: "1e+23", want64: "1.0000000000000001e+23" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x444b1ae4d6e2ef4e), want32: "1e+21", want64: "999999999999999700000" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x444b1ae4d6e2ef4f), want32: "1e+21", want64: "999999999999999900000" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x444b1ae4d6e2ef50), want32: "1e+21", want64: "1e+21" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x3eb0c6f7a0b5ed8c), want32: "0.000001", want64: "9.999999999999997e-7" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x3eb0c6f7a0b5ed8d), want32: "0.000001", want64: "0.000001" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x41b3de4355555553), want32: "333333340", want64: "333333333.3333332" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x41b3de4355555554), want32: "333333340", want64: "333333333.33333325" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x41b3de4355555555), want32: "333333340", want64: "333333333.3333333" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x41b3de4355555556), want32: "333333340", want64: "333333333.3333334" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x41b3de4355555557), want32: "333333340", want64: "333333333.33333343" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0xbecbf647612f3696), want32: "-0.0000033333333", want64: "-0.0000033333333333333333" },
        struct { in: float, want32: string, want64: string } { in: math::float64frombits(0x43143ff3c1cb0959), want32: "1424953900000000", want64: "1424953923781206.2" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x65a96815) as float, want32: "9.999999e+22", want64: "9.999998877476383e+22" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x65a96816) as float, want32: "1e+23", want64: "9.999999778196308e+22" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x65a96817) as float, want32: "1.0000001e+23", want64: "1.0000000678916234e+23" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x6258d725) as float, want32: "999999900000000000000", want64: "999999879303389000000" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x6258d726) as float, want32: "999999950000000000000", want64: "999999949672133200000" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x6258d727) as float, want32: "1e+21", want64: "1.0000000200408773e+21" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x6258d728) as float, want32: "1.0000001e+21", want64: "1.0000000904096215e+21" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x358637bc) as float, want32: "9.999999e-7", want64: "9.99999883788405e-7" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x358637bd) as float, want32: "0.000001", want64: "9.999999974752427e-7" },
        struct { in: float, want32: string, want64: string } { in: math::float32frombits(0x358637be) as float, want32: "0.0000010000001", want64: "0.0000010000001111620804" }
    ]
    for tt in tests {
        t.run("", function(mutable t: &testing::T) {
            {
                let got32 = append_float(nil, tt.in, 32) as string
                if got32 != tt.want32 and tt.want32 != "" {
                    t.common.errorf("AppendFloat(nil, %v, 32) = %v, want %v", tt.in, got32, tt.want32)
                }
            }
            {
                let got64 = append_float(nil, tt.in, 64) as string
                if got64 != tt.want64 and tt.want64 != "" {
                    t.common.errorf("AppendFloat(nil, %v, 64) = %v, want %v", tt.in, got64, tt.want64)
                }
            }
        })
    }
}

// The default of 1e4 lines was chosen since it is sufficiently large to include
// test numbers from all three categories (i.e., static, series, and random).
// Yet, it is sufficiently low to execute quickly relative to other tests.
// Processing 1e8 lines takes a minute and processes about 4GiB worth of text.
let test_canonical_number_lines = flag::float64("canonical-number-lines", 1e4, "specify the number of lines to check from the canonical numbers testdata")

// test_canonical_number verifies that appendNumber complies with RFC 8785
// according to the testdata provided by the reference implementation.
// See https://github.com/cyberphone/json-canonicalization/tree/master/testdata#es6-numbers.
export function test_canonical_number(mutable t: &testing::T) {
    const TESTFILE_URL = "https://github.com/cyberphone/json-canonicalization/releases/download/es6testfile/es6testfile100m.txt.gz"
    let hashes = {
        1e3: "be18b62b6f69cdab33a7e0dae0d9cfa869fda80ddc712221570f9f40a5878687",
        1e4: "b9f7a8e75ef22a835685a52ccba7f7d6bdc99e34b010992cbc5864cd12be6892",
        1e5: "22776e6d4b49fa294a0d0f349268e5c28808fe7e0cb2bcbe28f63894e494d4c7",
        1e6: "49415fee2c56c77864931bd3624faad425c3c577d6d74e89a83bc725506dad16",
        1e7: "b9f8a44a91d46813b21b9602e72f112613c91408db0b8341fb94603d9db135e0",
        1e8: "0f7dda6b0837dde083c5d6b896f7d62340c8a2415b0c7121d83145e08a755272",
    }
    let want_hash = hashes[*test_canonical_number_lines]
    if want_hash == "" {
        t.common.fatalf("canonical-number-lines must be one of the following values: 1e3, 1e4, 1e5, 1e6, 1e7, 1e8")
    }
    let num_lines = (*test_canonical_number_lines) as integer
    let generator = function() -> () -> float {
        let static: [uint64; 168] = [
            0x0000000000000000, 0x8000000000000000, 0x0000000000000001, 0x8000000000000001,
            0xc46696695dbd1cc3, 0xc43211ede4974a35, 0xc3fce97ca0f21056, 0xc3c7213080c1a6ac,
            0xc39280f39a348556, 0xc35d9b1f5d20d557, 0xc327af4c4a80aaac, 0xc2f2f2a36ecd5556,
            0xc2be51057e155558, 0xc28840d131aaaaac, 0xc253670dc1555557, 0xc21f0b4935555557,
            0xc1e8d5d42aaaaaac, 0xc1b3de4355555556, 0xc17fca0555555556, 0xc1496e6aaaaaaaab,
            0xc114585555555555, 0xc0e046aaaaaaaaab, 0xc0aa0aaaaaaaaaaa, 0xc074d55555555555,
            0xc040aaaaaaaaaaab, 0xc00aaaaaaaaaaaab, 0xbfd5555555555555, 0xbfa1111111111111,
            0xbf6b4e81b4e81b4f, 0xbf35d867c3ece2a5, 0xbf0179ec9cbd821e, 0xbecbf647612f3696,
            0xbe965e9f80f29212, 0xbe61e54c672874db, 0xbe2ca213d840baf8, 0xbdf6e80fe033c8c6,
            0xbdc2533fe68fd3d2, 0xbd8d51ffd74c861c, 0xbd5774ccac3d3817, 0xbd22c3d6f030f9ac,
            0xbcee0624b3818f79, 0xbcb804ea293472c7, 0xbc833721ba905bd3, 0xbc4ebe9c5db3c61e,
            0xbc18987d17c304e5, 0xbbe3ad30dfcf371d, 0xbbaf7b816618582f, 0xbb792f9ab81379bf,
            0xbb442615600f9499, 0xbb101e77800c76e1, 0xbad9ca58cce0be35, 0xbaa4a1e0a3e6fe90,
            0xba708180831f320d, 0xba3a68cd9e985016, 0x446696695dbd1cc3, 0x443211ede4974a35,
            0x43fce97ca0f21056, 0x43c7213080c1a6ac, 0x439280f39a348556, 0x435d9b1f5d20d557,
            0x4327af4c4a80aaac, 0x42f2f2a36ecd5556, 0x42be51057e155558, 0x428840d131aaaaac,
            0x4253670dc1555557, 0x421f0b4935555557, 0x41e8d5d42aaaaaac, 0x41b3de4355555556,
            0x417fca0555555556, 0x41496e6aaaaaaaab, 0x4114585555555555, 0x40e046aaaaaaaaab,
            0x40aa0aaaaaaaaaaa, 0x4074d55555555555, 0x4040aaaaaaaaaaab, 0x400aaaaaaaaaaaab,
            0x3fd5555555555555, 0x3fa1111111111111, 0x3f6b4e81b4e81b4f, 0x3f35d867c3ece2a5,
            0x3f0179ec9cbd821e, 0x3ecbf647612f3696, 0x3e965e9f80f29212, 0x3e61e54c672874db,
            0x3e2ca213d840baf8, 0x3df6e80fe033c8c6, 0x3dc2533fe68fd3d2, 0x3d8d51ffd74c861c,
            0x3d5774ccac3d3817, 0x3d22c3d6f030f9ac, 0x3cee0624b3818f79, 0x3cb804ea293472c7,
            0x3c833721ba905bd3, 0x3c4ebe9c5db3c61e, 0x3c18987d17c304e5, 0x3be3ad30dfcf371d,
            0x3baf7b816618582f, 0x3b792f9ab81379bf, 0x3b442615600f9499, 0x3b101e77800c76e1,
            0x3ad9ca58cce0be35, 0x3aa4a1e0a3e6fe90, 0x3a708180831f320d, 0x3a3a68cd9e985016,
            0x4024000000000000, 0x4014000000000000, 0x3fe0000000000000, 0x3fa999999999999a,
            0x3f747ae147ae147b, 0x3f40624dd2f1a9fc, 0x3f0a36e2eb1c432d, 0x3ed4f8b588e368f1,
            0x3ea0c6f7a0b5ed8d, 0x3e6ad7f29abcaf48, 0x3e35798ee2308c3a, 0x3ed539223589fa95,
            0x3ed4ff26cd5a7781, 0x3ed4f95a762283ff, 0x3ed4f8c60703520c, 0x3ed4f8b72f19cd0d,
            0x3ed4f8b5b31c0c8d, 0x3ed4f8b58d1c461a, 0x3ed4f8b5894f7f0e, 0x3ed4f8b588ee37f3,
            0x3ed4f8b588e47da4, 0x3ed4f8b588e3849c, 0x3ed4f8b588e36bb5, 0x3ed4f8b588e36937,
            0x3ed4f8b588e368f8, 0x3ed4f8b588e368f1, 0x3ff0000000000000, 0xbff0000000000000,
            0xbfeffffffffffffa, 0xbfeffffffffffffb, 0x3feffffffffffffa, 0x3feffffffffffffb,
            0x3feffffffffffffc, 0x3feffffffffffffe, 0xbfefffffffffffff, 0xbfefffffffffffff,
            0x3fefffffffffffff, 0x3fefffffffffffff, 0x3fd3333333333332, 0x3fd3333333333333,
            0x3fd3333333333334, 0x0010000000000000, 0x000ffffffffffffd, 0x000fffffffffffff,
            0x7fefffffffffffff, 0xffefffffffffffff, 0x4340000000000000, 0xc340000000000000,
            0x4430000000000000, 0x44b52d02c7e14af5, 0x44b52d02c7e14af6, 0x44b52d02c7e14af7,
            0x444b1ae4d6e2ef4e, 0x444b1ae4d6e2ef4f, 0x444b1ae4d6e2ef50, 0x3eb0c6f7a0b5ed8c,
            0x3eb0c6f7a0b5ed8d, 0x41b3de4355555553, 0x41b3de4355555554, 0x41b3de4355555555,
            0x41b3de4355555556, 0x41b3de4355555557, 0xbecbf647612f3696, 0x43143ff3c1cb0959
        ]
        let mutable state = struct { idx: integer, data: [byte], block: [byte; 32] } {}
        return function() -> float {
            const NUM_SERIAL = 2000
            let mutable f: float = 0.0
            when {
                state.idx < static.length() => {
                    f = math::float64frombits(static[state.idx])
                }
                state.idx < static.length() + NUM_SERIAL => {
                    f = math::float64frombits(0x0010000000000000 + ((state.idx - static.length()) as uint64))
                }
                _ => {
                    while f == 0 or math::is_nan(f) or math::is_inf(f, 0) {
                        if state.data.length() == 0 {
                            state.block = sha256::sum256(state.block[..])
                            state.data = state.block[..]
                        }
                        f = math::float64frombits(binary::little_endian.uint64(state.data))
                        state.data = state.data[8..]
                    }
                }
            }
            state.idx += 1
            return f
        }
    }
    for check_golden in [false, true] {
        let mutable br: &bufio::Reader = nil
        if check_golden {
            let (resp, mutable err) = http::get(TESTFILE_URL)
            if err != nil {
                t.common.fatalf("http.Get error: %v", err)
            }
            defer resp.body.close()
            let mutable zr: &gzip::Reader = nil
            (zr, err) = gzip::new_reader(resp.body)
            if err != nil {
                t.common.fatalf("gzip.NewReader error: %v", err)
            }
            br = bufio::new_reader(zr)
        }
        let append_number_jcs = function(b: [byte], f: float) -> [byte] {
            if math::signbit(f) and f == 0 {
                return b.appending('0')
            }
            return append_float(b, f, 64)
        }
        let mutable got_line: [byte] = nil
        let next = generator()
        let hash = sha256::new()
        let start = time::now()
        let mutable last_print = start
        {
            let mutable n = 1
            while n <= num_lines {
                let f = next()
                got_line = got_line[..<0]
                got_line = strconv::append_uint(got_line, math::float64bits(f), 16)
                got_line = got_line.appending(',')
                got_line = append_number_jcs(got_line, f)
                got_line = got_line.appending('\n')
                hash.write(got_line)
                if check_golden {
                    let (want_line, err) = br.read_bytes('\n')
                    if err != nil {
                        t.common.fatalf("bufio.Reader.ReadBytes error: %v", err)
                    }
                    if not bytes::equal(got_line, want_line) {
                        t.common.errorf("mismatch on line %d:\n\tgot  %v\n\twant %v", n, strings::trim_space(got_line as string), strings::trim_space(want_line as string))
                    }
                }
                {
                    let now = time::now()
                    if now.sub(last_print) > time::SECOND or n == num_lines {
                        let remaining = (now.sub(start) as float) * ((num_lines - n) as float) / (n as float)
                        t.common.logf("%0.3f%% (%v remaining)", 100.0 * (n as float) / (num_lines as float), (remaining as time::Duration).round(time::SECOND))
                        last_print = now
                    }
                }
                n += 1
            }
        }
        let got_hash = hex::encode_to_string(hash.sum(nil))
        if got_hash == want_hash {
            return
        }
    }
}

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/encoding_test.go
module fuzz

import math
import strconv
import testing
import unicode

export function test_unmarshal_marshal(mutable t: &testing::T) {
    let tests: [struct { desc: string, in: string, reject: boolean, want: string }] = [struct { desc: string, in: string, reject: boolean, want: string } { desc: "missing version", in: "int(1234)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "malformed string", in: "go test fuzz v1\nstring(\"a\"bcad\")", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "empty value", in: "go test fuzz v1\nint()", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "negative uint", in: "go test fuzz v1\nuint(-32)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "int8 too large", in: "go test fuzz v1\nint8(1234456)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "multiplication in int value", in: "go test fuzz v1\nint(20*5)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "double negation", in: "go test fuzz v1\nint(--5)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "malformed bool", in: "go test fuzz v1\nbool(0)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "malformed byte", in: "go test fuzz v1\nbyte('aa)", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "byte out of range", in: "go test fuzz v1\nbyte('☃')", reject: true }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "extra newline", in: "go test fuzz v1\nstring(\"has extra newline\")\n", want: "go test fuzz v1\nstring(\"has extra newline\")" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "trailing spaces", in: "go test fuzz v1\nstring(\"extra\")\n[]byte(\"spacing\")  \n    ", want: "go test fuzz v1\nstring(\"extra\")\n[]byte(\"spacing\")" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "float types", in: "go test fuzz v1\nfloat64(0)\nfloat32(0)" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "various types", in: "go test fuzz v1\nint(-23)\nint8(-2)\nint64(2342425)\nuint(1)\nuint16(234)\nuint32(352342)\nuint64(123)\nrune('œ')\nbyte('K')\nbyte('ÿ')\n[]byte(\"hello¿\")\n[]byte(\"a\")\nbool(true)\nstring(\"hello\\\\xbd\\\\xb2=\\\\xbc ⌘\")\nfloat64(-12.5)\nfloat32(2.5)" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "float edge cases", in: "go test fuzz v1\nfloat32(-0)\nfloat64(-0)\nfloat32(+Inf)\nfloat32(-Inf)\nfloat32(NaN)\nfloat64(+Inf)\nfloat64(-Inf)\nfloat64(NaN)\nmath.Float64frombits(0x7ff8000000000002)\nmath.Float32frombits(0x7fc00001)" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "int variations", in: "go test fuzz v1\nint(0x0)\nint32(0x41)\nint64(0xfffffffff)\nuint32(0xcafef00d)\nuint64(0xffffffffffffffff)\nuint8(0b0000000)\nbyte(0x0)\nbyte('\\000')\nbyte('\\u0000')\nbyte('\\'')\nmath.Float64frombits(9221120237041090562)\nmath.Float32frombits(2143289345)", want: "go test fuzz v1\nint(0)\nrune('A')\nint64(68719476735)\nuint32(3405705229)\nuint64(18446744073709551615)\nbyte('\\x00')\nbyte('\\x00')\nbyte('\\x00')\nbyte('\\x00')\nbyte('\\'')\nmath.Float64frombits(0x7ff8000000000002)\nmath.Float32frombits(0x7fc00001)" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "rune validation", in: "go test fuzz v1\nrune(0)\nrune(0x41)\nrune(-1)\nrune(0xfffd)\nrune(0xd800)\nrune(0x10ffff)\nrune(0x110000)\n", want: "go test fuzz v1\nrune('\\x00')\nrune('A')\nint32(-1)\nrune('�')\nint32(55296)\nrune('\\U0010ffff')\nint32(1114112)" }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "int overflow", in: "go test fuzz v1\nint(0x7fffffffffffffff)\nuint(0xffffffffffffffff)", want: function() -> string {
        when strconv::INT_SIZE is {
            32 => {
                return "go test fuzz v1\nint(-1)\nuint(4294967295)"
            }
            64 => {
                return "go test fuzz v1\nint(9223372036854775807)\nuint(18446744073709551615)"
            }
            _ => {
                panic("unreachable")
            }
        }
    }() }, struct { desc: string, in: string, reject: boolean, want: string } { desc: "windows new line", in: "go test fuzz v1\r\nint(0)\r\n", want: "go test fuzz v1\nint(0)" }]
    for test in tests {
        t.run(test.desc, function(mutable t: &testing::T) {
            let (vals, err) = unmarshal_corpus_file(test.in as [byte])
            if test.reject {
                if err == nil {
                    t.common.fatalf("unmarshal unexpected success")
                }
                return
            }
            if err != nil {
                t.common.fatalf("unmarshal unexpected error: %v", err)
            }
            let new_b = marshal_corpus_file(vals...)
            if new_b[new_b.length() - 1] != '\n' {
                t.common.error("didn't write final newline to corpus file")
            }
            let mutable want = test.want
            if want == "" {
                want = test.in
            }
            want += "\n"
            let got = new_b as string
            if got != want {
                t.common.errorf("unexpected marshaled value\ngot:\n%s\nwant:\n%s", got, want)
            }
        })
    }
}

// benchmark_marshal_corpus_file measures the time it takes to serialize byte
// slices of various sizes to a corpus file. The slice contains a repeating
// sequence of bytes 0-255 to mix escaped and non-escaped characters.
export function benchmark_marshal_corpus_file(mutable b: &testing::B) {
    let mutable buf = ([byte])::with_length(1024 * 1024)
    {
        let mutable i = 0
        while i < buf.length() {
            buf[i] = i as byte
            i += 1
        }
    }
    {
        let mutable sz = 1
        while sz <= buf.length() {
            b.run(strconv::itoa(sz), function(mutable b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        b.set_bytes(sz as int64)
                        marshal_corpus_file(buf[..<sz])
                        i += 1
                    }
                }
            })
            sz <<= 1
        }
    }
}

// benchmark_unmarshal_corpus_file measures the time it takes to deserialize
// files encoding byte slices of various sizes. The slice contains a repeating
// sequence of bytes 0-255 to mix escaped and non-escaped characters.
export function benchmark_unmarshal_corpus_file(mutable b: &testing::B) {
    let mutable buf = ([byte])::with_length(1024 * 1024)
    {
        let mutable i = 0
        while i < buf.length() {
            buf[i] = i as byte
            i += 1
        }
    }
    {
        let mutable sz = 1
        while sz <= buf.length() {
            let data = marshal_corpus_file(buf[..<sz])
            b.run(strconv::itoa(sz), function(mutable b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        b.set_bytes(sz as int64)
                        unmarshal_corpus_file(data)
                        i += 1
                    }
                }
            })
            sz <<= 1
        }
    }
}

export function test_byte_round_trip(mutable t: &testing::T) {
    {
        let mutable x = 0
        while x < 256 {
            let b1 = x as byte
            let buf = marshal_corpus_file(b1)
            let (vs, err) = unmarshal_corpus_file(buf)
            if err != nil {
                t.common.fatal(err)
            }
            let b2 = assert_as<byte>(vs[0])
            if b2 != b1 {
                t.common.fatalf("unmarshaled %v, want %v:\n%s", b2, b1, buf)
            }
            x += 1
        }
    }
}

export function test_int8_round_trip(mutable t: &testing::T) {
    {
        let mutable x = -128
        while x < 128 {
            let i1 = x as int8
            let buf = marshal_corpus_file(i1)
            let (vs, err) = unmarshal_corpus_file(buf)
            if err != nil {
                t.common.fatal(err)
            }
            let i2 = assert_as<int8>(vs[0])
            if i2 != i1 {
                t.common.fatalf("unmarshaled %v, want %v:\n%s", i2, i1, buf)
            }
            x += 1
        }
    }
}

export function fuzz_float64_round_trip(mutable f: &testing::F) {
    f.add(math::float64bits(0))
    f.add(math::float64bits(math::copysign(0, -1)))
    f.add(math::float64bits(math::MAX_FLOAT64))
    f.add(math::float64bits(math::SMALLEST_NONZERO_FLOAT64))
    f.add(math::float64bits(math::nan()))
    f.add(0x7FF0000000000001 as uint64)
    f.add(math::float64bits(math::inf(1)))
    f.add(math::float64bits(math::inf(-1)))
    f.fuzz(function(mutable t: &testing::T, u1: uint64) {
        let x1 = math::float64frombits(u1)
        let b = marshal_corpus_file(x1)
        t.common.logf("marshaled math.Float64frombits(0x%x):\n%s", u1, b)
        let (xs, err) = unmarshal_corpus_file(b)
        if err != nil {
            t.common.fatal(err)
        }
        if xs.length() != 1 {
            t.common.fatalf("unmarshaled %d values", xs.length())
        }
        let x2 = assert_as<float>(xs[0])
        let u2 = math::float64bits(x2)
        if u2 != u1 {
            t.common.errorf("unmarshaled %v (bits 0x%x)", x2, u2)
        }
    })
}

export function fuzz_rune_round_trip(mutable f: &testing::F) {
    f.add((-1) as character)
    f.add(0xd800 as character)
    f.add(0xdfff as character)
    f.add(unicode::REPLACEMENT_CHAR as character)
    f.add(unicode::MAX_ASCII as character)
    f.add(unicode::MAX_LATIN1 as character)
    f.add(unicode::MAX_RUNE as character)
    f.add((unicode::MAX_RUNE + 1) as character)
    f.add((-0x80000000) as character)
    f.add(0x7fffffff as character)
    f.fuzz(function(mutable t: &testing::T, r1: character) {
        let b = marshal_corpus_file(r1)
        t.common.logf("marshaled rune(0x%x):\n%s", r1, b)
        let (rs, err) = unmarshal_corpus_file(b)
        if err != nil {
            t.common.fatal(err)
        }
        if rs.length() != 1 {
            t.common.fatalf("unmarshaled %d values", rs.length())
        }
        let r2 = assert_as<character>(rs[0])
        if r2 != r1 {
            t.common.errorf("unmarshaled rune(0x%x)", r2)
        }
    })
}

export function fuzz_string_round_trip(mutable f: &testing::F) {
    f.add("")
    f.add("\x00")
    f.add([unicode::REPLACEMENT_CHAR] as string)
    f.fuzz(function(mutable t: &testing::T, s1: string) {
        let b = marshal_corpus_file(s1)
        t.common.logf("marshaled %q:\n%s", s1, b)
        let (rs, err) = unmarshal_corpus_file(b)
        if err != nil {
            t.common.fatal(err)
        }
        if rs.length() != 1 {
            t.common.fatalf("unmarshaled %d values", rs.length())
        }
        let s2 = assert_as<string>(rs[0])
        if s2 != s1 {
            t.common.errorf("unmarshaled %q", s2)
        }
    })
}

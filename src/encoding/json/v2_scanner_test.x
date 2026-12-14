// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_scanner_test.go
module json

import bytes
import math
import math.rand
import reflect
import strings
import testing

function indent_newlines(s: string) -> string {
    return strings::join(strings::split(s, "\n"), "\n\t")
}

function strip_whitespace(s: string) -> string {
    return strings::map(function(r: character) -> character {
        if r == ' ' or r == '\n' or r == '\r' or r == '\t' {
            return -1
        }
        return r
    }, s)
}

export function test_valid(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, data: string, ok: boolean }] = [
        struct { export case_name: CaseName, data: string, ok: boolean } { case_name: name(""), data: "foo", ok: false },
        struct { export case_name: CaseName, data: string, ok: boolean } { case_name: name(""), data: "}{", ok: false },
        struct { export case_name: CaseName, data: string, ok: boolean } { case_name: name(""), data: "{]", ok: false },
        struct { export case_name: CaseName, data: string, ok: boolean } { case_name: name(""), data: "{}", ok: true },
        struct { export case_name: CaseName, data: string, ok: boolean } { case_name: name(""), data: "{\"foo\":\"bar\"}", ok: true },
        struct { export case_name: CaseName, data: string, ok: boolean } { case_name: name(""), data: "{\"foo\":\"bar\",\"bar\":{\"baz\":[\"qux\"]}}", ok: true }
    ]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            {
                let ok = valid(tt.data as [byte])
                if ok != tt.ok {
                    t.common.errorf("%s: Valid(`%s`) = %v, want %v", tt.case_name.where, tt.data, ok, tt.ok)
                }
            }
        })
    }
}

export function test_compact_and_indent(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, compact: string, indent: string }] = [
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "1", indent: "1" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "{}", indent: "{}" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "[]", indent: "[]" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "{\"\":2}", indent: "{\n\t\"\": 2\n}" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "[3]", indent: "[\n\t3\n]" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "[1,2,3]", indent: "[\n\t1,\n\t2,\n\t3\n]" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "{\"x\":1}", indent: "{\n\t\"x\": 1\n}" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "[true,false,null,\"x\",1,1.5,0,-5e+2]", indent: "[\n\ttrue,\n\tfalse,\n\tnull,\n\t\"x\",\n\t1,\n\t1.5,\n\t0,\n\t-5e+2\n]" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "{\"\":\"<>&\u2028\u2029\"}", indent: "{\n\t\"\": \"<>&\u2028\u2029\"\n}" },
        struct { export case_name: CaseName, compact: string, indent: string } { case_name: name(""), compact: "null", indent: "null \n\r\t" }
    ]
    let mutable buf = bytes::Buffer {}
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            buf.reset()
            {
                let err = compact(&buf, tt.compact as [byte])
                if err != nil {
                    t.common.errorf("%s: Compact error: %v", tt.case_name.where, err)
                } else {
                    {
                        let got = buf.string()
                        if got != tt.compact {
                            t.common.errorf("%s: Compact:\n\tgot:  %s\n\twant: %s", tt.case_name.where, indent_newlines(got), indent_newlines(tt.compact))
                        }
                    }
                }
            }
            buf.reset()
            {
                let err = compact(&buf, tt.indent as [byte])
                if err != nil {
                    t.common.errorf("%s: Compact error: %v", tt.case_name.where, err)
                } else {
                    {
                        let got = buf.string()
                        if got != tt.compact {
                            t.common.errorf("%s: Compact:\n\tgot:  %s\n\twant: %s", tt.case_name.where, indent_newlines(got), indent_newlines(tt.compact))
                        }
                    }
                }
            }
            buf.reset()
            {
                let err = indent(&buf, tt.indent as [byte], "", "\t")
                if err != nil {
                    t.common.errorf("%s: Indent error: %v", tt.case_name.where, err)
                } else {
                    {
                        let got = buf.string()
                        if got != tt.indent {
                            t.common.errorf("%s: Compact:\n\tgot:  %s\n\twant: %s", tt.case_name.where, indent_newlines(got), indent_newlines(tt.indent))
                        }
                    }
                }
            }
            buf.reset()
            {
                let err = indent(&buf, tt.compact as [byte], "", "\t")
                if err != nil {
                    t.common.errorf("%s: Indent error: %v", tt.case_name.where, err)
                } else {
                    {
                        let got = buf.string()
                        if got != strings::trim_right(tt.indent, " \n\r\t") {
                            t.common.errorf("%s: Compact:\n\tgot:  %s\n\twant: %s", tt.case_name.where, indent_newlines(got), indent_newlines(tt.indent))
                        }
                    }
                }
            }
        })
    }
}

export function test_indent_prefix(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, src: string, prefix: string, indent: string, want: string }] = [struct { export case_name: CaseName, src: string, prefix: string, indent: string, want: string } {
        case_name: name(""),
        src: "[1,[2]]",
        prefix: ">",
        indent: "--",
        want: "[\n>--1,\n>--[\n>----2\n>--]\n>]",
    }, struct { export case_name: CaseName, src: string, prefix: string, indent: string, want: string } {
        case_name: name(""),
        src: "[1,2]\n  ",
        prefix: ">",
        indent: "--",
        want: "[\n>--1,\n>--2\n>]\n  ",
    }, struct { export case_name: CaseName, src: string, prefix: string, indent: string, want: string } {
        case_name: name(""),
        src: "1\n  ",
        prefix: ">",
        indent: "",
        want: "1\n  ",
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            {
                let err = indent(&buf, tt.src as [byte], tt.prefix, tt.indent)
                if err != nil {
                    t.common.errorf("%s: Indent error: %v", tt.case_name.where, err)
                } else {
                    {
                        let got = buf.string()
                        if got != tt.want {
                            t.common.errorf("%s: Indent:\n\tgot:  %q\n\twant: %q", tt.case_name.where, got, tt.want)
                        }
                    }
                }
            }
        })
    }
}

export function test_compact_separators(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, compact: string }] = [struct { export case_name: CaseName, in: string, compact: string } { case_name: name(""), in: "{\"\u2028\": 1}", compact: "{\"\u2028\":1}" }, struct { export case_name: CaseName, in: string, compact: string } { case_name: name(""), in: "{\"\u2029\" :2}", compact: "{\"\u2029\":2}" }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            {
                let err = compact(&buf, tt.in as [byte])
                if err != nil {
                    t.common.errorf("%s: Compact error: %v", tt.case_name.where, err)
                } else {
                    {
                        let got = buf.string()
                        if got != tt.compact {
                            t.common.errorf("%s: Compact:\n\tgot:  %s\n\twant: %s", tt.case_name.where, indent_newlines(got), indent_newlines(tt.compact))
                        }
                    }
                }
            }
        })
    }
}

export function test_compact_big(mutable t: &testing::T) {
    init_big()
    let mutable buf = bytes::Buffer {}
    {
        let err = compact(&buf, json_big)
        if err != nil {
            t.common.fatalf("Compact error: %v", err)
        }
    }
    let b = buf.bytes()
    if not bytes::equal(b, json_big) {
        t.common.error("Compact:")
        diff(t, b, json_big)
        return
    }
}

export function test_indent_big(mutable t: &testing::T) {
    t.parallel()
    init_big()
    let mutable buf = bytes::Buffer {}
    {
        let err = indent(&buf, json_big, "", "\t")
        if err != nil {
            t.common.fatalf("Indent error: %v", err)
        }
    }
    let b = buf.bytes()
    if b.length() == json_big.length() {
        t.common.fatalf("Indent did not expand the input")
    }
    let mutable buf1 = bytes::Buffer {}
    {
        let err = indent(&buf1, b, "", "\t")
        if err != nil {
            t.common.fatalf("Indent error: %v", err)
        }
    }
    let mutable b1 = buf1.bytes()
    if not bytes::equal(b1, b) {
        t.common.error("Indent(Indent(jsonBig)) != Indent(jsonBig):")
        diff(t, b1, b)
        return
    }
    buf1.reset()
    {
        let err = compact(&buf1, b)
        if err != nil {
            t.common.fatalf("Compact error: %v", err)
        }
    }
    b1 = buf1.bytes()
    if not bytes::equal(b1, json_big) {
        t.common.error("Compact(Indent(jsonBig)) != jsonBig:")
        diff(t, b1, json_big)
        return
    }
}

export function test_indent_errors(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string, err: Error }] = [struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "{\"X\": \"foo\", \"Y\"}", err: &SyntaxError { msg: "invalid character '}' after object key", offset: len64("{\"X\": \"foo\", \"Y\"}") } }, struct { export case_name: CaseName, in: string, err: Error } { case_name: name(""), in: "{\"X\": \"foo\" \"Y\": \"bar\"}", err: &SyntaxError { msg: "invalid character '\"' after object key:value pair", offset: len64("{\"X\": \"foo\" \"") } }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let slice = ([uint8])::with_length(0)
            let buf = bytes::new_buffer(slice)
            {
                let err = indent(buf, tt.in as [uint8], "", "")
                if err != nil {
                    if not reflect::deep_equal(err, tt.err) {
                        t.common.fatalf("%s: Indent error:\n\tgot:  %#v\n\twant: %#v", tt.case_name.where, err, tt.err)
                    }
                }
            }
        })
    }
}

function diff(mutable t: &testing::T, a: [byte], b: [byte]) {
    t.common.helper()
    {
        let mutable i = 0
        loop {
            if i >= a.length() or i >= b.length() or a[i] != b[i] {
                let mutable j = i - 10
                if j < 0 {
                    j = 0
                }
                t.common.errorf("diverge at %d: «%s» vs «%s»", i, trim(a[j..]), trim(b[j..]))
                return
            }
            i += 1
        }
    }
}

function trim(b: [byte]) -> [byte] {
    return b[..<min(b.length(), 20)]
}

let mutable json_big: [byte] = nil

function init_big() {
    let mutable n = 10000
    if testing::short() {
        n = 100
    }
    let (b, err) = marshal(gen_value(n))
    if err != nil {
        panic(err)
    }
    json_big = b
}

function gen_value(n: integer) -> any {
    if n > 1 {
        when rand::intn(2) is {
            0 => {
                return gen_array(n)
            }
            1 => {
                return gen_map(n)
            }
        }
    }
    when rand::intn(3) is {
        0 => {
            return rand::intn(2) == 0
        }
        1 => {
            return rand::norm_float64()
        }
        2 => {
            return gen_string(30)
        }
    }
    panic("unreachable")
}

function gen_string(stddev: float) -> string {
    let n = math::abs(rand::norm_float64() * stddev + stddev / 2) as integer
    let mutable c = ([character])::with_length(n)
    for i in 0..<c.length() {
        let mutable f = math::abs(rand::norm_float64() * 64 + 32)
        if f > 0x10ffff {
            f = 0x10ffff
        }
        c[i] = f as character
    }
    return c as string
}

function gen_array(n: integer) -> [any] {
    let mutable f = (math::abs(rand::norm_float64()) * math::min(10, (n / 2) as float)) as integer
    if f > n {
        f = n
    }
    if f < 1 {
        f = 1
    }
    let mutable x = ([any])::with_length(f)
    for i in 0..<x.length() {
        x[i] = gen_value((i + 1) * n / f - i * n / f)
    }
    return x
}

function gen_map(n: integer) -> {string: any} {
    let mutable f = (math::abs(rand::norm_float64()) * math::min(10, (n / 2) as float)) as integer
    if f > n {
        f = n
    }
    if n > 0 and f == 0 {
        f = 1
    }
    let mutable x = ({string: any})::new()
    {
        let mutable i = 0
        while i < f {
            x[gen_string(10)] = gen_value((i + 1) * n / f - i * n / f)
            i += 1
        }
    }
    return x
}

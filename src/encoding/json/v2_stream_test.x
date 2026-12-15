// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/v2_stream_test.x
module json

import bytes
import errors
import fmt
import io
import log
import net
import net.http
import net.http.httptest
import reflect
import runtime.debug
import strings
import testing
import encoding.json.internal.jsontest

export alias CaseName = jsontest::CaseName

export alias CasePos = jsontest::CasePos

export let name = jsontest::name

// Test values for the stream test.
// One of each JSON kind.
let stream_test: [any] = [
    0.1, "hello", nil, true, false, ([any]) { "a", "b", "c" },
    ({string: any}) { "K": "Kelvin", "ß": "long s" }, 3.14
]

let stream_encoded = "0.1\n\"hello\"\nnull\ntrue\nfalse\n[\"a\",\"b\",\"c\"]\n{\"ß\":\"long s\",\"K\":\"Kelvin\"}\n3.14\n"

export function test_encoder(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= stream_test.length() {
            let mutable buf = strings::Builder {}
            let mutable enc = new_encoder(&buf)
            enc.set_indent(">", ".")
            enc.set_indent("", "")
            for (j, v) in stream_test[0..<i] {
                {
                    let err = enc.encode(v)
                    if err != nil {
                        t.fatalf("#%d.%d Encode error: %v", i, j, err)
                    }
                }
            }
            {
                let got = buf.string()
                let want = nlines(stream_encoded, i)
                if got != want {
                    t.errorf("encoding %d items: mismatch:", i)
                    diff(t, got as [byte], want as [byte])
                    break
                }
            }
            i += 1
        }
    }
}

export function test_encoder_error_and_reuse_encode_state(mutable t: &testing::T) {
    let percent = debug::set_gc_percent(-1)
    defer debug::set_gc_percent(percent)
    // Trigger an error in Marshal with cyclic data.
    struct Dummy {
        export name: string `json:"Name"`,
        export next: &Dummy `json:"Next"`,
    }
    let mutable dummy = Dummy { name: "Dummy" }
    dummy.next = &dummy
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    {
        let err = enc.encode(dummy)
        if err == nil {
            t.errorf("Encode(dummy) error: got nil, want non-nil")
        }
    }
    struct Data {
        export a: string `json:"A"`,
        export i: integer `json:"I"`,
    }
    let want = Data { a: "a", i: 1 }
    {
        let err = enc.encode(want)
        if err != nil {
            t.errorf("Marshal error: %v", err)
        }
    }
    let mutable got = Data {}
    {
        let err = unmarshal(buf.bytes(), &got)
        if err != nil {
            t.errorf("Unmarshal error: %v", err)
        }
    }
    if got != want {
        t.errorf("Marshal/Unmarshal roundtrip:\n\tgot:  %v\n\twant: %v", got, want)
    }
}

let stream_encoded_indent = "0.1\n\"hello\"\nnull\ntrue\nfalse\n[\n>.\"a\",\n>.\"b\",\n>.\"c\"\n>]\n{\n>.\"ß\": \"long s\",\n>.\"K\": \"Kelvin\"\n>}\n3.14\n"

export function test_encoder_indent(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable enc = new_encoder(&buf)
    enc.set_indent(">", ".")
    for v in stream_test {
        enc.encode(v)
    }
    {
        let got = buf.string()
        let want = stream_encoded_indent
        if got != want {
            t.errorf("Encode mismatch:\ngot:\n%s\n\nwant:\n%s", got, want)
            diff(t, got as [byte], want as [byte])
        }
    }
}

type StrMarshaler = string

export function (s: StrMarshaler).marshal_json() -> ([byte], Error) {
    return (s as [byte], nil)
}

type StrPtrMarshaler = string

export function (s: &StrPtrMarshaler).marshal_json() -> ([byte], Error) {
    return ((*s) as [byte], nil)
}

export function test_encoder_set_escape_html(mutable t: &testing::T) {
    let c: C = 0
    let ct: CText = 0
    let tag_struct: struct { export valid: integer `json:"<>&#! "`, export invalid: integer `json:"Invalid"` } = struct { export valid: integer `json:"<>&#! "`, export invalid: integer `json:"Invalid"` } {}
    let marshaler_struct = &struct { export non_ptr: StrMarshaler `json:"NonPtr"`, export ptr: StrPtrMarshaler `json:"Ptr"` } { non_ptr: "\"<str>\"", ptr: "\"<str>\"" }
    let string_option = struct { export bar: string `json:"bar,string"` } { bar: "<html>foobar</html>" }
    let tests: [struct { export case_name: CaseName, v: any, want_escape: string, want: string }] = [struct { export case_name: CaseName, v: any, want_escape: string, want: string } {
        case_name: name("c"),
        v: c,
        want_escape: "\"\\u003c\\u0026\\u003e\"",
        want: "\"<&>\"",
    }, struct { export case_name: CaseName, v: any, want_escape: string, want: string } {
        case_name: name("ct"),
        v: ct,
        want_escape: "\"\\\"\\u003c\\u0026\\u003e\\\"\"",
        want: "\"\\\"<&>\\\"\"",
    }, struct { export case_name: CaseName, v: any, want_escape: string, want: string } {
        case_name: name("\"<&>\""),
        v: "<&>",
        want_escape: "\"\\u003c\\u0026\\u003e\"",
        want: "\"<&>\"",
    }, struct { export case_name: CaseName, v: any, want_escape: string, want: string } {
        case_name: name("tagStruct"),
        v: tag_struct,
        want_escape: "{\"\\u003c\\u003e\\u0026#! \":0,\"Invalid\":0}",
        want: "{\"<>&#! \":0,\"Invalid\":0}",
    }, struct { export case_name: CaseName, v: any, want_escape: string, want: string } {
        case_name: name("\"<str>\""),
        v: marshaler_struct,
        want_escape: "{\"NonPtr\":\"\\u003cstr\\u003e\",\"Ptr\":\"\\u003cstr\\u003e\"}",
        want: "{\"NonPtr\":\"<str>\",\"Ptr\":\"<str>\"}",
    }, struct { export case_name: CaseName, v: any, want_escape: string, want: string } {
        case_name: name("stringOption"),
        v: string_option,
        want_escape: "{\"bar\":\"\\\"\\\\u003chtml\\\\u003efoobar\\\\u003c/html\\\\u003e\\\"\"}",
        want: "{\"bar\":\"\\\"<html>foobar</html>\\\"\"}",
    }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let mutable buf = strings::Builder {}
            let mutable enc = new_encoder(&buf)
            {
                let err = enc.encode(tt.v)
                if err != nil {
                    t.fatalf("%s: Encode(%s) error: %s", tt.case_name.where, tt.case_name.name, err)
                }
            }
            {
                let got = strings::trim_space(buf.string())
                if got != tt.want_escape {
                    t.errorf("%s: Encode(%s):\n\tgot:  %s\n\twant: %s", tt.case_name.where, tt.case_name.name, got, tt.want_escape)
                }
            }
            buf.reset()
            enc.set_escape_html(false)
            {
                let err = enc.encode(tt.v)
                if err != nil {
                    t.fatalf("%s: SetEscapeHTML(false) Encode(%s) error: %s", tt.case_name.where, tt.case_name.name, err)
                }
            }
            {
                let got = strings::trim_space(buf.string())
                if got != tt.want {
                    t.errorf("%s: SetEscapeHTML(false) Encode(%s):\n\tgot:  %s\n\twant: %s", tt.case_name.where, tt.case_name.name, got, tt.want)
                }
            }
        })
    }
}

export function test_decoder(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= stream_test.length() {
            let mutable buf = bytes::Buffer {}
            for c in nlines(stream_encoded, i) {
                if c != '\n' {
                    buf.write_rune(c)
                }
            }
            let mutable out = ([any])::with_length(i)
            let mutable dec = new_decoder(&buf)
            for j in 0..<out.length() {
                {
                    let err = dec.decode(&out[j])
                    if err != nil {
                        t.fatalf("decode #%d/%d error: %v", j, i, err)
                    }
                }
            }
            if not reflect::deep_equal(out, stream_test[0..<i]) {
                t.errorf("decoding %d items: mismatch:", i)
                for j in 0..<out.length() {
                    if not reflect::deep_equal(out[j], stream_test[j]) {
                        t.errorf("#%d:\n\tgot:  %v\n\twant: %v", j, out[j], stream_test[j])
                    }
                }
                break
            }
            i += 1
        }
    }
}

export function test_decoder_buffered(mutable t: &testing::T) {
    let r = strings::new_reader("{\"Name\": \"Gopher\"} extra ")
    let mutable m = struct { export name: string `json:"Name"` } {}
    let mutable d = new_decoder(r)
    let mutable err = d.decode(&m)
    if err != nil {
        t.fatal(err)
    }
    if m.name != "Gopher" {
        t.errorf("Name = %s, want Gopher", m.name)
    }
    let (rest, _re_0_1) = io::read_all(d.buffered())
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    {
        let got = rest as string
        let want = " extra "
        if got != want {
            t.errorf("Remaining = %s, want %s", got, want)
        }
    }
}

function nlines(s: string, mutable n: integer) -> string {
    if n <= 0 {
        return ""
    }
    for (i, c) in s {
        if c == '\n' {
            {
                n -= 1
                if n == 0 {
                    return s[0..<i + 1]
                }
            }
        }
    }
    return s
}

export function test_raw_message(mutable t: &testing::T) {
    let mutable data = struct { export x: float `json:"X"`, export id: RawMessage `json:"Id"`, export y: float32 `json:"Y"` } {}
    const RAW = "[\"\\u0056\",null]"
    const WANT = "{\"X\":0.1,\"Id\":[\"\\u0056\",null],\"Y\":0.2}"
    let mutable err = unmarshal(WANT as [byte], &data)
    if err != nil {
        t.fatalf("Unmarshal error: %v", err)
    }
    if data.id as [byte] as string != RAW {
        t.fatalf("Unmarshal:\n\tgot:  %s\n\twant: %s", data.id as [byte], RAW)
    }
    let (got, _re_1_1) = marshal(&data)
    err = _re_1_1
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    if got as string != WANT {
        t.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, WANT)
    }
}

export function test_null_raw_message(mutable t: &testing::T) {
    let mutable data = struct { export x: float `json:"X"`, export id: RawMessage `json:"Id"`, export id_ptr: &RawMessage `json:"IdPtr"`, export y: float32 `json:"Y"` } {}
    const WANT = "{\"X\":0.1,\"Id\":null,\"IdPtr\":null,\"Y\":0.2}"
    let mutable err = unmarshal(WANT as [byte], &data)
    if err != nil {
        t.fatalf("Unmarshal error: %v", err)
    }
    {
        let want = "null"
        let got = data.id as string
        if want != got {
            t.fatalf("Unmarshal:\n\tgot:  %s\n\twant: %s", got, want)
        }
    }
    if data.id_ptr != nil {
        t.fatalf("pointer mismatch: got non-nil, want nil")
    }
    let (got, _re_2_1) = marshal(&data)
    err = _re_2_1
    if err != nil {
        t.fatalf("Marshal error: %v", err)
    }
    if got as string != WANT {
        t.fatalf("Marshal:\n\tgot:  %s\n\twant: %s", got, WANT)
    }
}

export function test_blocking(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, in: string }] = [struct { export case_name: CaseName, in: string } { case_name: name(""), in: "{\"x\": 1}" }, struct { export case_name: CaseName, in: string } { case_name: name(""), in: "[1, 2, 3]" }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let (r, w) = net::pipe()
            concurrently { w.write(tt.in as [byte]) }
            let mutable val: any = nil
            {
                let err = new_decoder(r).decode(&val)
                if err != nil {
                    t.errorf("%s: NewDecoder(%s).Decode error: %v", tt.case_name.where, tt.in, err)
                }
            }
            r.close()
            w.close()
        })
    }
}

struct DecodeThis {
    v: any `json:"v"`,
}

export function test_decode_in_stream(mutable t: &testing::T) {
    let tests: [struct { export case_name: CaseName, json: string, exp_tokens: [any] }] = [struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "10", exp_tokens: [10 as float] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " [10] ", exp_tokens: ['[' as Delim, 10 as float, ']' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " [false,10,\"b\"] ", exp_tokens: ['[' as Delim, false, 10 as float, "b", ']' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{ \"a\": 1 }", exp_tokens: ['{' as Delim, "a", 1 as float, '}' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{\"a\": 1, \"b\":\"3\"}", exp_tokens: ['{' as Delim, "a", 1 as float, "b", "3", '}' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " [{\"a\": 1},{\"a\": 2}] ", exp_tokens: [
        '[' as Delim, '{' as Delim, "a", 1 as float, '}' as Delim, '{' as Delim, "a", 2 as float,
        '}' as Delim, ']' as Delim
    ] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{\"obj\": {\"a\": 1}}", exp_tokens: ['{' as Delim, "obj", '{' as Delim, "a", 1 as float, '}' as Delim, '}' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{\"obj\": [{\"a\": 1}]}", exp_tokens: [
        '{' as Delim, "obj", '[' as Delim, '{' as Delim, "a", 1 as float, '}' as Delim,
        ']' as Delim, '}' as Delim
    ] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{ \"a\": 1 }", exp_tokens: ['{' as Delim, "a", DecodeThis { v: 1 as float }, '}' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " [ { \"a\" : 1 } ] ", exp_tokens: ['[' as Delim, DecodeThis { v: ({string: any}) { "a": 1 as float } }, ']' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " [{\"a\": 1},{\"a\": 2}] ", exp_tokens: ['[' as Delim, DecodeThis { v: ({string: any}) { "a": 1 as float } }, DecodeThis { v: ({string: any}) { "a": 2 as float } }, ']' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{ \"obj\" : [ { \"a\" : 1 } ] }", exp_tokens: [
        '{' as Delim, "obj", '[' as Delim, DecodeThis { v: ({string: any}) { "a": 1 as float } },
        ']' as Delim, '}' as Delim
    ] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{\"obj\": {\"a\": 1}}", exp_tokens: ['{' as Delim, "obj", DecodeThis { v: ({string: any}) { "a": 1 as float } }, '}' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{\"obj\": [{\"a\": 1}]}", exp_tokens: ['{' as Delim, "obj", DecodeThis { v: ([any]) { ({string: any}) { "a": 1 as float } } }, '}' as Delim] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " [{\"a\": 1} {\"a\": 2}] ", exp_tokens: ['[' as Delim, DecodeThis { v: ({string: any}) { "a": 1 as float } }, DecodeThis { v: &SyntaxError { msg: "invalid character '{' after array element", offset: len64(" [{\"a\": 1} {") } }] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{ \"" + strings::repeat("a", 513) + "\" 1 }", exp_tokens: ['{' as Delim, strings::repeat("a", 513), DecodeThis { v: &SyntaxError { msg: "invalid character '1' after object key", offset: len64("{ \"") + 513 + len64("\" 1") } }] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: "{ \"\\a\" }", exp_tokens: ['{' as Delim, &SyntaxError { msg: "invalid escape sequence `\\a` in string", offset: len64("{ \"\\a") }] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: " \\a", exp_tokens: [&SyntaxError { msg: "invalid character '\\\\' looking for beginning of value", offset: len64(" \\") }] }, struct { export case_name: CaseName, json: string, exp_tokens: [any] } { case_name: name(""), json: ",", exp_tokens: [&SyntaxError { msg: "invalid character ',' looking for beginning of value", offset: len64(",") }] }]
    for tt in tests {
        t.run(tt.case_name.name, function(mutable t: &testing::T) {
            let mutable dec = new_decoder(strings::new_reader(tt.json))
            for (i, want) in tt.exp_tokens {
                let mutable got: any = nil
                let mutable err: Error = nil
                let mutable want_more = true
                when want is {
                    (']' as Delim) | ('}' as Delim) => {
                        want_more = false
                    }
                }
                {
                    let got = dec.more()
                    if got != want_more {
                        t.fatalf("%s:\n\tinput: %s\n\tdec.More() = %v, want %v (next token: %T(%v)) rem:%q", tt.case_name.where, tt.json, got, want_more, want, want, tt.json[dec.input_offset()..])
                    }
                }
                {
                    let (dt, ok) = try_as<DecodeThis>(want)
                    if ok {
                        want = dt.v
                        err = dec.decode(&got)
                    } else {
                        (got, err) = dec.token()
                    }
                }
                {
                    let (err_want, ok) = try_as<Error>(want)
                    if ok {
                        if err == nil or not reflect::deep_equal(err, err_want) {
                            t.fatalf("%s:\n\tinput: %s\n\tgot error:  %#v\n\twant error: %#v", tt.case_name.where, tt.json, err, err_want)
                        }
                        break
                    } else if err != nil {
                        t.fatalf("%s:\n\tinput: %s\n\tgot error:  %v\n\twant error: nil", tt.case_name.where, tt.json, err)
                    }
                }
                if not reflect::deep_equal(got, want) {
                    t.fatalf("%s: token %d:\n\tinput: %s\n\tgot:  %T(%v)\n\twant: %T(%v)", tt.case_name.where, i, tt.json, got, got, want, want)
                }
            }
        })
    }
}

// Test from golang.org/issue/11893
export function test_http_decoding(mutable t: &testing::T) {
    const RAW = "{ \"foo\": \"bar\" }"
    let mutable ts = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write(RAW as [byte])
    } as http::HandlerFunc)
    defer ts.close()
    let (res, mutable err) = http::get(ts.url)
    if err != nil {
        log::fatalf("http.Get error: %v", err)
    }
    defer res.body.close()
    let mutable foo = struct { export foo: string `json:"Foo"` } {}
    let mutable d = new_decoder(res.body)
    err = d.decode(&foo)
    if err != nil {
        t.fatalf("Decode error: %v", err)
    }
    if foo.foo != "bar" {
        t.errorf("Decode: got %q, want \"bar\"", foo.foo)
    }
    err = d.decode(&foo)
    if err != io::eof {
        t.errorf("Decode error:\n\tgot:  %v\n\twant: io.EOF", err)
    }
}

// TODO(https://golang.org/issue/25860): Use interface literal.
type ReaderFunc = ([byte]) -> (integer, Error)

export function (f: ReaderFunc).read(b: [byte]) -> (integer, Error) {
    return f(b)
}

export function test_token_error(mutable t: &testing::T) {
    let tests: [struct { in: string, in_err: Error, err: Error }] = [
        struct { in: string, in_err: Error, err: Error } { in: "", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "{", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "{\"", err: io::err_unexpected_eof },
        struct { in: string, in_err: Error, err: Error } { in: "{\"k\"", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "{\"k\":", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "{\"k\",", err: &SyntaxError { msg: "invalid character ',' after object key", offset: len64("{\"k\",") } },
        struct { in: string, in_err: Error, err: Error } { in: "{\"k\"}", err: &SyntaxError { msg: "invalid character '}' after object key", offset: len64("{\"k\"}") } },
        struct { in: string, in_err: Error, err: Error } { in: " [0", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "[0.", err: io::err_unexpected_eof },
        struct { in: string, in_err: Error, err: Error } { in: "[0. ", err: &SyntaxError { msg: "invalid character ' ' in numeric literal", offset: len64("[0. ") } },
        struct { in: string, in_err: Error, err: Error } { in: "[0,", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "[0:", err: &SyntaxError { msg: "invalid character ':' after array element", offset: len64("[0:") } },
        struct { in: string, in_err: Error, err: Error } { in: "n", err: io::err_unexpected_eof },
        struct { in: string, in_err: Error, err: Error } { in: "nul", err: io::err_unexpected_eof },
        struct { in: string, in_err: Error, err: Error } { in: "fal ", err: &SyntaxError { msg: "invalid character ' ' in literal false (expecting 's')", offset: len64("fal ") } },
        struct { in: string, in_err: Error, err: Error } { in: "false", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "  1e1000", err: &UnmarshalTypeError { value: "number 1e1000", type: reflect::type_for<float>(), offset: len64("  1e1000") } },
        struct { in: string, in_err: Error, err: Error } { in: "{\"foo\":1}{\"bar\":2}", err: io::eof },
        struct { in: string, in_err: Error, err: Error } { in: "{\"foo\":1}{\"bar\":2}", in_err: io::err_unexpected_eof, err: io::err_unexpected_eof },
        struct { in: string, in_err: Error, err: Error } { in: "{\"foo\":1}{\"bar\":2}", in_err: fmt::errorf("wrap: %w", io::err_unexpected_eof), err: fmt::errorf("wrap: %w", io::err_unexpected_eof) }
    ]
    for tt in tests {
        let mutable r = strings::new_reader(tt.in)
        let mutable d = new_decoder(function(b: [byte]) -> (integer, Error) {
            let (n, err) = r.read(b)
            if err == io::eof and tt.in_err != nil {
                return (n, tt.in_err)
            }
            return (n, err)
        } as ReaderFunc)
        {
            let mutable i = 0
            loop {
                {
                    let (_, err) = d.token()
                    if err != nil {
                        if not reflect::deep_equal(err, tt.err) {
                            t.errorf("`%s`: %d.Token error = %#v, want %#v", tt.in, i, err, tt.err)
                        }
                        break
                    }
                }
                i += 1
            }
        }
    }
}

export function test_decoder_input_offset(mutable t: &testing::T) {
    const INPUT = " [\n\t\t[ ] , [ \"one\" ] , [ \"one\" , \"two\" ] ,\n\t\t{ } , { \"alpha\" : \"bravo\" } , { \"alpha\" : \"bravo\" , \"fizz\" : \"buzz\" }\n\t] "
    let mutable want_offsets: [int64] = [
        0, 1, 2, 5, 6, 7, 8, 9, 12, 13, 18, 19, 20, 21, 24, 25, 30, 31, 38, 39, 40, 41, 46, 47, 48,
        49, 52, 53, 60, 61, 70, 71, 72, 73, 76, 77, 84, 85, 94, 95, 103, 104, 112, 113, 114, 116,
        117, 117, 117, 117
    ]
    let mutable want_mores = [
        true, true, false, true, true, false, true, true, true, false, true, false, true, true,
        true, false, true, true, true, true, true, false, false, false, false
    ]
    let mutable d = new_decoder(strings::new_reader(INPUT))
    let check_offset = function() {
        t.helper()
        let got = d.input_offset()
        if want_offsets.length() == 0 {
            t.fatalf("InputOffset = %d, want nil", got)
        }
        let want = want_offsets[0]
        if got != want {
            t.fatalf("InputOffset = %d, want %d", got, want)
        }
        want_offsets = want_offsets[1..]
    }
    let check_more = function() {
        t.helper()
        let got = d.more()
        if want_mores.length() == 0 {
            t.fatalf("More = %v, want nil", got)
        }
        let want = want_mores[0]
        if got != want {
            t.fatalf("More = %v, want %v", got, want)
        }
        want_mores = want_mores[1..]
    }
    check_offset()
    check_more()
    check_offset()
    loop {
        {
            let (_, err) = d.token()
            if err == io::eof {
                break
            } else if err != nil {
                t.fatalf("Token error: %v", err)
            }
        }
        check_offset()
        check_more()
        check_offset()
    }
    check_offset()
    check_more()
    check_offset()
    if want_offsets.length() + want_mores.length() > 0 {
        t.fatal("unconsumed testdata")
    }
    t.run("ArrayEOF", function(mutable t: &testing::T) {
        let mutable d = new_decoder(strings::new_reader(" [ \"fizz\" , "))
        loop {
            {
                let (_, err) = d.token()
                if err == io::eof {
                    break
                } else if err != nil {
                    t.fatalf("Token error: %v", err)
                }
            }
        }
        let got = d.input_offset()
        let want = len64(" [ \"fizz\" ,")
        if got != want {
            t.errorf("InputOffset = %v, want %v", got, want)
        }
    })
    t.run("ObjectEOF", function(mutable t: &testing::T) {
        let mutable d = new_decoder(strings::new_reader(" { \"fizz\" : "))
        loop {
            {
                let (_, err) = d.token()
                if err == io::eof {
                    break
                } else if err != nil {
                    t.fatalf("Token error: %v", err)
                }
            }
        }
        let got = d.input_offset()
        let want = len64(" { \"fizz\" :")
        if got != want {
            t.errorf("InputOffset = %v, want %v", got, want)
        }
    })
}

export function test_decoder_max_bytes_error(mutable t: &testing::T) {
    let oversized = strings::repeat("x", (1 << 20) + 1)
    let body = "{\"name\":\"" + oversized + "\"}"
    let mutable req = httptest::new_request(http::METHOD_POST, "/", strings::new_reader(body))
    let rec = httptest::new_recorder()
    req.body = http::max_bytes_reader(rec, req.body, 1 << 20)
    let mutable v: {string: any} = nil
    let err = new_decoder(req.body).decode(&v)
    if err == nil {
        t.fatal("expected error, got nil")
    }
    let mutable max_bytes_err: &http::MaxBytesError = nil
    if not errors::as(err, &max_bytes_err) {
        t.errorf("errors.As(err, *http.MaxBytesError) = false, want true\nerror type: %T\nerror: %v", err, err)
    }
}

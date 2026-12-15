// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/log/slog/json_handler_test.x
module slog

import bytes
import context
import encoding.json
import errors
import internal.goexperiment
import io
import log.slog.internal.buffer
import math
import os
import path.filepath
import strings
import testing
import time as time_pkg

export function test_json_handler(mutable t: &testing::T) {
    for test in (([struct { name: string, opts: HandlerOptions, want: string }]) { struct { name: string, opts: HandlerOptions, want: string } { name: "none", opts: HandlerOptions {}, want: "{\"time\":\"2000-01-02T03:04:05Z\",\"level\":\"INFO\",\"msg\":\"m\",\"a\":1,\"m\":{\"b\":2}}" }, struct { name: string, opts: HandlerOptions, want: string } { name: "replace", opts: HandlerOptions { replace_attr: upper_case_key }, want: "{\"TIME\":\"2000-01-02T03:04:05Z\",\"LEVEL\":\"INFO\",\"MSG\":\"m\",\"A\":1,\"M\":{\"b\":2}}" } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            let mutable h = new_json_handler(&buf, &test.opts)
            let mutable r = new_record(test_time, LEVEL_INFO, "m", 0)
            r.add_attrs(int_val("a", 1), any_val("m", ({string: integer}) { "b": 2 }))
            {
                let err = h.handle(context::background(), r)
                if err != nil {
                    t.fatal(err)
                }
            }
            let got = strings::trim_suffix(buf.string(), "\n")
            if got != test.want {
                t.errorf("\ngot  %s\nwant %s", got, test.want)
            }
        })
    }
}

export function test_json_handler_marshaler_escaping(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable h = new_json_handler(&buf, nil)
    let mutable r = new_record(test_time, LEVEL_INFO, "m", 0)
    r.add_attrs(any_val("m", JsonMarshaler { s: marshaler_ascii }))
    {
        let err = h.handle(t.context(), r)
        if err != nil {
            t.fatal(err)
        }
    }
    let got = bytes::trim_suffix(buf.bytes(), ['\n'])
    if not json::valid(got) {
        t.fatalf("output is not valid JSON: %q", got)
    }
    for escaped in (([string]) { "\\\"", "\\\\", "\\t", "\\n", "\\u0000" }) {
        if not bytes::contains(got, escaped as [byte]) {
            t.errorf("output %q does not contain JSON escape %q", got, escaped)
        }
    }
    {
        let mutable i = 0 as byte
        while i < 0x20 {
            if bytes::index_byte(got, i) >= 0 {
                t.errorf("output %q contains unescaped control character %#x", got, i)
            }
            i += 1
        }
    }
    let mutable record: struct { export m: [string] `json:"m"` } = struct { export m: [string] "json:\"m\"" } {}
    {
        let err = json::unmarshal(got, &record)
        if err != nil {
            t.fatal(err)
        }
    }
    if record.m.length() != 1 or record.m[0] != marshaler_ascii {
        t.errorf("marshaled value = %q, want %q", record.m, ([string]) { marshaler_ascii })
    }
}

// for testing json.Marshaler
struct JsonMarshaler {
    s: string,
}

export function (j: JsonMarshaler).string() -> string {
    return j.s
}

export function (j: JsonMarshaler).marshal_json() -> ([byte], Error) {
    if j.s == "" {
        return (nil, errors::new("json: empty string"))
    }
    return json::marshal(([string]) { j.s })
}

struct JsonMarshalerError {
    json_marshaler: JsonMarshaler,
}

export function (self_recv: JsonMarshalerError).marshal_json() -> ([byte], Error) {
    return self_recv.json_marshaler.marshal_json()
}

export function (self_recv: JsonMarshalerError).string() -> string {
    return self_recv.json_marshaler.string()
}

export function (JsonMarshalerError).error() -> string {
    return "oops"
}

export function test_append_json_value(mutable t: &testing::T) {
    for value in (([any]) { "hello\r\n\t\a", "\"[{escape}]\"", "<escapeHTML&>", "\u03B8\u2028\u2029\uFFFF\xF6", "-123", (-9_200_123_456_789_123_456) as int64, 9_200_123_456_789_123_456 as uint64, -12.75, 1.23e-9, false, time_pkg::MINUTE, test_time, JsonMarshaler { s: "xyz" }, JsonMarshalerError { json_marshaler: JsonMarshaler { s: "pqr" } }, LEVEL_WARN }) {
        let got = json_value_string(any_value(value))
        let (want, err) = marshal_json(value)
        if err != nil {
            t.fatal(err)
        }
        if got != want {
            t.errorf("%v: got %s, want %s", value, got, want)
            t.errorf("%v: got %x, want %x", value, got, want)
        }
    }
}

function marshal_json(x: any) -> (string, Error) {
    let mutable buf = bytes::Buffer {}
    let mutable enc = json::new_encoder(&buf)
    enc.set_escape_html(false)
    {
        let err = enc.encode(x)
        if err != nil {
            return ("", err)
        }
    }
    return (strings::trim_space(buf.string()), nil)
}

export function test_json_append_attr_value_special(mutable t: &testing::T) {
    for test in (([struct { value: any, want: string }]) { struct { value: any, want: string } { value: math::nan(), want: "\"!ERROR:json: unsupported value: NaN\"" }, struct { value: any, want: string } { value: math::inf(+1), want: "\"!ERROR:json: unsupported value: +Inf\"" }, struct { value: any, want: string } { value: math::inf(-1), want: "\"!ERROR:json: unsupported value: -Inf\"" }, struct { value: any, want: string } { value: io::eof, want: "\"EOF\"" } }) {
        let got = json_value_string(any_value(test.value))
        if got != test.want {
            t.errorf("%v: got %s, want %s", test.value, got, test.want)
        }
    }
}

function json_value_string(v: Value) -> string {
    let mutable buf: [byte] = nil
    let mutable s = &HandleState { h: &CommonHandler { json: true }, buf: (&buf) as &buffer::Buffer }
    {
        let err = append_json_value(s, v)
        if err != nil {
            s.append_error(err)
        }
    }
    return buf as string
}

export function test_json_allocs(mutable t: &testing::T) {
    let ctx = t.context()
    let mutable l = new(new_json_handler(io::discard, &HandlerOptions {}))
    let test_err = errors::new("an error occurred")
    let test_event = struct { export id: integer, export scope: string, export enabled: boolean } { id: 123456, scope: "abcdefgh", enabled: true }
    t.run("message", function(t: &testing::T) {
        want_allocs(t, 0, function() {
            l.log_attrs(ctx, LEVEL_INFO, "hello world")
        })
    })
    t.run("attrs", function(t: &testing::T) {
        want_allocs(t, 1 + goexperiment::JSO_NV2_INT, function() {
            l.log_attrs(ctx, LEVEL_INFO, "hello world", string_val("component", "subtest"), int_val("id", 67890), bool_val("flag", true), any_val("error", test_err), any_val("event", test_event))
        })
    })
}

export function benchmark_json_handler(mutable b: &testing::B) {
    for bench in (([struct { name: string, opts: HandlerOptions }]) { struct { name: string, opts: HandlerOptions } { name: "defaults", opts: HandlerOptions {} }, struct { name: string, opts: HandlerOptions } { name: "time format", opts: HandlerOptions { replace_attr: function(_: [string], a: Attr) -> Attr {
        let v = a.value
        if v.kind() == KIND_TIME {
            return string_val(a.key, v.time().format(RFC3339_MILLIS))
        }
        if a.key == "level" {
            return Attr { key: "severity", value: a.value }
        }
        return a
    } } }, struct { name: string, opts: HandlerOptions } { name: "time unix", opts: HandlerOptions { replace_attr: function(_: [string], a: Attr) -> Attr {
        let v = a.value
        if v.kind() == KIND_TIME {
            return int64_val(a.key, v.time().unix_nano())
        }
        if a.key == "level" {
            return Attr { key: "severity", value: a.value }
        }
        return a
    } } } }) {
        b.run(bench.name, function(mutable b: &testing::B) {
            let ctx = context::background()
            let mutable l = new(new_json_handler(io::discard, &bench.opts)).with(string_val("program", "my-test-program"), string_val("package", "log/slog"), string_val("traceID", "2039232309232309"), string_val("URL", "https://pkg.go.dev/golang.org/x/log/slog"))
            b.report_allocs()
            while b.loop() {
                l.log_attrs(ctx, LEVEL_INFO, "this is a typical log message", string_val("module", "github.com/google/go-cmp"), string_val("version", "v1.23.4"), int_val("count", 23), int_val("number", 123456))
            }
        })
    }
}

export function benchmark_preformatting(mutable b: &testing::B) {
    struct Req {
        export method: string,
        export url: string,
        export trace_id: string,
        export addr: string,
    }
    let struct_attrs: [any] = [string_val("program", "my-test-program"), string_val("package", "log/slog"), any_val("request", &Req {
        method: "GET",
        url: "https://pkg.go.dev/golang.org/x/log/slog",
        trace_id: "2039232309232309",
        addr: "127.0.0.1:8080",
    })]
    let (mutable out_file, err) = os::create(filepath::join(b.temp_dir(), "bench.log"))
    if err != nil {
        b.fatal(err)
    }
    defer function() {
        {
            let err = out_file.close()
            if err != nil {
                b.fatal(err)
            }
        }
    }()
    for bench in (([struct { name: string, wc: io::Writer, attrs: [any] }]) { struct { name: string, wc: io::Writer, attrs: [any] } { name: "separate", wc: io::discard, attrs: [
        string_val("program", "my-test-program"), string_val("package", "log/slog"),
        string_val("method", "GET"), string_val("URL", "https://pkg.go.dev/golang.org/x/log/slog"),
        string_val("traceID", "2039232309232309"), string_val("addr", "127.0.0.1:8080")
    ] }, struct { name: string, wc: io::Writer, attrs: [any] } { name: "struct", wc: io::discard, attrs: struct_attrs }, struct { name: string, wc: io::Writer, attrs: [any] } { name: "struct file", wc: out_file, attrs: struct_attrs } }) {
        let ctx = context::background()
        b.run(bench.name, function(mutable b: &testing::B) {
            let mutable l = new(new_json_handler(bench.wc, nil)).with(bench.attrs...)
            b.report_allocs()
            while b.loop() {
                l.log_attrs(ctx, LEVEL_INFO, "this is a typical log message", string_val("module", "github.com/google/go-cmp"), string_val("version", "v1.23.4"), int_val("count", 23), int_val("number", 123456))
            }
        })
    }
}

export function benchmark_json_encoding(mutable b: &testing::B) {
    let value = 3.14
    let mutable buf = buffer::new()
    defer buf.free()
    b.run("json.Marshal", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                let (by, err) = json::marshal(value)
                if err != nil {
                    b.fatal(err)
                }
                buf.write(by)
                *buf = (*buf)[..<0]
                i += 1
            }
        }
    })
    b.run("Encoder.Encode", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let err = json::new_encoder(buf).encode(value)
                    if err != nil {
                        b.fatal(err)
                    }
                }
                *buf = (*buf)[..<0]
                i += 1
            }
        }
    })
    _ = buf
}

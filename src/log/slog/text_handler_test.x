// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/log/slog/text_handler_test.x
module slog

import bytes
import context
import errors
import fmt
import internal.testenv
import io
import strconv
import strings
import testing
import time as time_pkg

let test_time = time_pkg::date(2000, 1, 2, 3, 4, 5, 0, time_pkg::utc)

let marshaler_ascii = function() -> string {
    let mutable b = ([byte])::with_length(128)
    for i in 0..<b.length() {
        b[i] = i as byte
    }
    return b as string
}()

export function test_text_handler(mutable t: &testing::T) {
    for test in (([struct { name: string, attr: Attr, want_key: string, want_val: string }]) { struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "unquoted",
        attr: int_val("a", 1),
        want_key: "a",
        want_val: "1",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "quoted",
        attr: string_val("x = y", "qu\"o"),
        want_key: "\"x = y\"",
        want_val: "\"qu\\\"o\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "String method",
        attr: any_val("name", Name { first: "Ren", last: "Hoek" }),
        want_key: "name",
        want_val: "\"Hoek, Ren\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "struct",
        attr: any_val("x", &struct { export a: integer, b: integer } { a: 1, b: 2 }),
        want_key: "x",
        want_val: "\"&{a:1 b:2}\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "TextMarshaler",
        attr: any_val("t", Text { s: "abc" }),
        want_key: "t",
        want_val: "\"text{\\\"abc\\\"}\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "TextMarshaler escapes",
        attr: any_val("t", Text { s: marshaler_ascii }),
        want_key: "t",
        want_val: strconv::quote(fmt::sprintf("text{%q}", marshaler_ascii)),
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "TextMarshaler error",
        attr: any_val("t", Text { s: "" }),
        want_key: "t",
        want_val: "\"!ERROR:text: empty string\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "TextAppender",
        attr: any_val("t", TextAppend { s: "abc" }),
        want_key: "t",
        want_val: "\"textAppend{\\\"abc\\\"}\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "TextAppender error",
        attr: any_val("t", TextAppend { s: "" }),
        want_key: "t",
        want_val: "\"!ERROR:textAppend: empty string\"",
    }, struct { name: string, attr: Attr, want_key: string, want_val: string } {
        name: "nil value",
        attr: any_val("a", nil),
        want_key: "a",
        want_val: "<nil>",
    } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            for opts in (([struct { name: string, opts: HandlerOptions, want_prefix: string, mod_key: (string) -> string }]) { struct { name: string, opts: HandlerOptions, want_prefix: string, mod_key: (string) -> string } {
                name: "none",
                opts: HandlerOptions {},
                want_prefix: "time=2000-01-02T03:04:05.000Z level=INFO msg=\"a message\"",
                mod_key: function(s: string) -> string {
                    return s
                },
            }, struct { name: string, opts: HandlerOptions, want_prefix: string, mod_key: (string) -> string } {
                name: "replace",
                opts: HandlerOptions { replace_attr: upper_case_key },
                want_prefix: "TIME=2000-01-02T03:04:05.000Z LEVEL=INFO MSG=\"a message\"",
                mod_key: strings::to_upper,
            } }) {
                t.run(opts.name, function(mutable t: &testing::T) {
                    let mutable buf = bytes::Buffer {}
                    let mutable h = new_text_handler(&buf, &opts.opts)
                    let mutable r = new_record(test_time, LEVEL_INFO, "a message", 0)
                    r.add_attrs(test.attr)
                    {
                        let err = h.handle(context::background(), r)
                        if err != nil {
                            t.fatal(err)
                        }
                    }
                    let mutable got = buf.string()
                    got = got[..<got.length() - 1]
                    let want = opts.want_prefix + " " + opts.mod_key(test.want_key) + "=" + test.want_val
                    if got != want {
                        t.errorf("\ngot  %s\nwant %s", got, want)
                    }
                })
            }
        })
    }
}

// for testing fmt.Sprint
struct Name {
    export first: string,
    export last: string,
}

export function (n: Name).string() -> string {
    return n.last + ", " + n.first
}

// for testing TextMarshaler
struct Text {
    s: string,
}

export function (t: Text).string() -> string {
    return t.s
}

export function (t: Text).marshal_text() -> ([byte], Error) {
    if t.s == "" {
        return (nil, errors::new("text: empty string"))
    }
    return (fmt::sprintf("text{%q}", t.s) as [byte], nil)
}

// for testing TextAppender
struct TextAppend {
    s: string,
}

export function (t: TextAppend).string() -> string {
    return t.s
}

export function (t: TextAppend).marshal_text() -> ([byte], Error) {
    return (t.s as [byte], nil)
}

export function (t: TextAppend).append_text(mutable b: [byte]) -> ([byte], Error) {
    if t.s == "" {
        return (nil, errors::new("textAppend: empty string"))
    }
    b = b.extend("textAppend{\"")
    b = b.extend(t.s)
    b = b.extend("\"}")
    return (b, nil)
}

export function test_text_handler_preformatted(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable h: Handler = new_text_handler(&buf, nil)
    h = h.with_attrs([duration("dur", time_pkg::MINUTE), bool_val("b", true)])
    let mutable r = new_record(time_pkg::Time {}, 0, "m", 0)
    r.add_attrs(int_val("a", 1))
    {
        let err = h.handle(context::background(), r)
        if err != nil {
            t.fatal(err)
        }
    }
    let got = strings::trim_suffix(buf.string(), "\n")
    let want = "level=INFO msg=m dur=1m0s b=true a=1"
    if got != want {
        t.errorf("got %s, want %s", got, want)
    }
}

export function test_text_handler_alloc(t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let mutable r = new_record(time_pkg::now(), LEVEL_INFO, "msg", 0)
    {
        let mutable i = 0
        while i < 10 {
            r.add_attrs(int_val("x = y", i))
            i += 1
        }
    }
    let mutable h: Handler = new_text_handler(io::discard, nil)
    want_allocs(t, 0, function() {
        h.handle(context::background(), r)
    })
    h = h.with_group("s")
    r.add_attrs(group("g", int_val("a", 1)))
    want_allocs(t, 0, function() {
        h.handle(context::background(), r)
    })
}

export function test_needs_quoting(mutable t: &testing::T) {
    for test in (([struct { in: string, want: boolean }]) { struct { in: string, want: boolean } { in: "", want: true }, struct { in: string, want: boolean } { in: "ab", want: false }, struct { in: string, want: boolean } { in: "a=b", want: true }, struct { in: string, want: boolean } { in: "\"ab\"", want: true }, struct { in: string, want: boolean } { in: "\a\b", want: true }, struct { in: string, want: boolean } { in: "a\tb", want: true }, struct { in: string, want: boolean } { in: "µåπ", want: false }, struct { in: string, want: boolean } { in: "a b", want: true }, struct { in: string, want: boolean } { in: "badutf8\xF6", want: true } }) {
        let got = needs_quoting(test.in)
        if got != test.want {
            t.errorf("%q: got %t, want %t", test.in, got, test.want)
        }
    }
}

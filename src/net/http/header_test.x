// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/header_test.go
module http

import bytes
import internal.race
import reflect
import runtime
import strings
import testing
import time

let header_write_tests: [struct { h: Header, exclude: {string: boolean}, expected: string }] = [struct { h: Header, exclude: {string: boolean}, expected: string } { h: Header::new(), exclude: nil, expected: "" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: { "Content-Type": ["text/html; charset=UTF-8"], "Content-Length": ["0"] }, exclude: nil, expected: "Content-Length: 0\r\nContent-Type: text/html; charset=UTF-8\r\n" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: { "Content-Length": ["0", "1", "2"] }, exclude: nil, expected: "Content-Length: 0\r\nContent-Length: 1\r\nContent-Length: 2\r\n" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: { "Expires": ["-1"], "Content-Length": ["0"], "Content-Encoding": ["gzip"] }, exclude: { "Content-Length": true }, expected: "Content-Encoding: gzip\r\nExpires: -1\r\n" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: { "Expires": ["-1"], "Content-Length": ["0", "1", "2"], "Content-Encoding": ["gzip"] }, exclude: { "Content-Length": true }, expected: "Content-Encoding: gzip\r\nExpires: -1\r\n" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: { "Expires": ["-1"], "Content-Length": ["0"], "Content-Encoding": ["gzip"] }, exclude: { "Content-Length": true, "Expires": true, "Content-Encoding": true }, expected: "" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: { "Nil": nil, "Empty": [], "Blank": [""], "Double-Blank": ["", ""] }, exclude: nil, expected: "Blank: \r\nDouble-Blank: \r\nDouble-Blank: \r\n" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: {
    "k1": ["1a", "1b"],
    "k2": ["2a", "2b"],
    "k3": ["3a", "3b"],
    "k4": ["4a", "4b"],
    "k5": ["5a", "5b"],
    "k6": ["6a", "6b"],
    "k7": ["7a", "7b"],
    "k8": ["8a", "8b"],
    "k9": ["9a", "9b"],
}, exclude: { "k5": true }, expected: "k1: 1a\r\nk1: 1b\r\nk2: 2a\r\nk2: 2b\r\nk3: 3a\r\nk3: 3b\r\n" + "k4: 4a\r\nk4: 4b\r\nk6: 6a\r\nk6: 6b\r\n" + "k7: 7a\r\nk7: 7b\r\nk8: 8a\r\nk8: 8b\r\nk9: 9a\r\nk9: 9b\r\n" }, struct { h: Header, exclude: {string: boolean}, expected: string } { h: {
    "Content-Type": ["text/html; charset=UTF-8"],
    "NewlineInValue": ["1\r\nBar: 2"],
    "NewlineInKey\r\n": ["1"],
    "Colon:InKey": ["1"],
    "Evil: 1\r\nSmuggledValue": ["1"],
}, exclude: nil, expected: "Content-Type: text/html; charset=UTF-8\r\n" + "NewlineInValue: 1  Bar: 2\r\n" }]

export function test_header_write(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    for (i, test) in header_write_tests {
        test.h.write_subset(&buf, test.exclude)
        if buf.string() != test.expected {
            t.common.errorf("#%d:\n got: %q\nwant: %q", i, buf.string(), test.expected)
        }
        buf.reset()
    }
}

let parse_time_tests: [struct { h: Header, err: boolean }] = [
    struct { h: Header, err: boolean } { h: { "Date": [""] }, err: true },
    struct { h: Header, err: boolean } { h: { "Date": ["invalid"] }, err: true },
    struct { h: Header, err: boolean } { h: { "Date": ["1994-11-06T08:49:37Z00:00"] }, err: true },
    struct { h: Header, err: boolean } { h: { "Date": ["Sun, 06 Nov 1994 08:49:37 GMT"] }, err: false },
    struct { h: Header, err: boolean } { h: { "Date": ["Sunday, 06-Nov-94 08:49:37 GMT"] }, err: false },
    struct { h: Header, err: boolean } { h: { "Date": ["Sun Nov  6 08:49:37 1994"] }, err: false }
]

export function test_parse_time(mutable t: &testing::T) {
    let expect = time::date(1994, 11, 6, 8, 49, 37, 0, time::utc)
    for (i, test) in parse_time_tests {
        let (d, err) = parse_time(test.h.get("Date"))
        if err != nil {
            if not test.err {
                t.common.errorf("#%d:\n got err: %v", i, err)
            }
            continue
        }
        if test.err {
            t.common.errorf("#%d:\n  should err", i)
            continue
        }
        if not expect.equal(d) {
            t.common.errorf("#%d:\n got: %v\nwant: %v", i, d, expect)
        }
    }
}

struct HasTokenTest {
    header: string,
    token: string,
    want: boolean,
}

let has_token_tests: [HasTokenTest] = [
    HasTokenTest { header: "", token: "", want: false },
    HasTokenTest { header: "", token: "foo", want: false },
    HasTokenTest { header: "foo", token: "foo", want: true },
    HasTokenTest { header: "foo ", token: "foo", want: true },
    HasTokenTest { header: " foo", token: "foo", want: true },
    HasTokenTest { header: " foo ", token: "foo", want: true },
    HasTokenTest { header: "foo,bar", token: "foo", want: true },
    HasTokenTest { header: "bar,foo", token: "foo", want: true },
    HasTokenTest { header: "bar, foo", token: "foo", want: true },
    HasTokenTest { header: "bar,foo, baz", token: "foo", want: true },
    HasTokenTest { header: "bar, foo,baz", token: "foo", want: true },
    HasTokenTest { header: "bar,foo, baz", token: "foo", want: true },
    HasTokenTest { header: "bar, foo, baz", token: "foo", want: true },
    HasTokenTest { header: "FOO", token: "foo", want: true },
    HasTokenTest { header: "FOO ", token: "foo", want: true },
    HasTokenTest { header: " FOO", token: "foo", want: true },
    HasTokenTest { header: " FOO ", token: "foo", want: true },
    HasTokenTest { header: "FOO,BAR", token: "foo", want: true },
    HasTokenTest { header: "BAR,FOO", token: "foo", want: true },
    HasTokenTest { header: "BAR, FOO", token: "foo", want: true },
    HasTokenTest { header: "BAR,FOO, baz", token: "foo", want: true },
    HasTokenTest { header: "BAR, FOO,BAZ", token: "foo", want: true },
    HasTokenTest { header: "BAR,FOO, BAZ", token: "foo", want: true },
    HasTokenTest { header: "BAR, FOO, BAZ", token: "foo", want: true },
    HasTokenTest { header: "foobar", token: "foo", want: false },
    HasTokenTest { header: "barfoo ", token: "foo", want: false }
]

export function test_has_token(mutable t: &testing::T) {
    for tt in has_token_tests {
        if has_token(tt.header, tt.token) != tt.want {
            t.common.errorf("hasToken(%q, %q) = %v; want %v", tt.header, tt.token, not tt.want, tt.want)
        }
    }
}

export function test_nil_header_clone(mutable t: &testing::T) {
    let t1 = nil as Header
    let t2 = t1.clone()
    if t2 != nil {
        t.common.errorf("cloned header does not match original: got: %+v; want: %+v", t2, nil)
    }
}

let test_header = {
    "Content-Length": ["123"],
    "Content-Type": ["text/plain"],
    "Date": ["some date at some time Z"],
    "Server": [default_user_agent],
}

let mutable buf = bytes::Buffer {}

export function benchmark_header_write_subset(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            buf.reset()
            test_header.write_subset(&buf, nil)
            i += 1
        }
    }
}

export function test_header_write_subset_allocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping alloc test in short mode")
    }
    if race::ENABLED {
        t.common.skip("skipping test under race detector")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.skip("skipping; GOMAXPROCS>1")
    }
    let n = testing::allocs_per_run(100, function() {
        buf.reset()
        test_header.write_subset(&buf, nil)
    })
    if n > 0 {
        t.common.errorf("allocs = %g; want 0", n)
    }
}

// Issue 34878: test that every call to
// cloneOrMakeHeader never returns a nil Header.
export function test_clone_or_make_header(mutable t: &testing::T) {
    let tests: [struct { name: string, in: Header, want: Header }] = [struct { name: string, in: Header, want: Header } { name: "nil", in: nil, want: Header::new() }, struct { name: string, in: Header, want: Header } { name: "empty", in: Header::new(), want: Header::new() }, struct { name: string, in: Header, want: Header } { name: "non-empty", in: { "foo": ["bar"] }, want: { "foo": ["bar"] } }, struct { name: string, in: Header, want: Header } { name: "nil value", in: { "foo": nil }, want: { "foo": nil } }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let got = clone_or_make_header(tt.in)
            if got == nil {
                t.common.fatal("unexpected nil Header")
            }
            if not reflect::deep_equal(got, tt.want) {
                t.common.fatalf("Got:  %#v\nWant: %#v", got, tt.want)
            }
            got.add("A", "B")
            got.get("A")
        })
    }
}

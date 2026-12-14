// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/pattern_test.go
module http

import slices
import strings
import testing

export function test_parse_pattern(mutable t: &testing::T) {
    let lit = function(name: string) -> Segment {
        return Segment { s: name }
    }
    let wild = function(name: string) -> Segment {
        return Segment { s: name, wild: true }
    }
    let multi = function(name: string) -> Segment {
        let mutable s = wild(name)
        s.multi = true
        return s
    }
    for test in [
        struct { in: string, want: Pattern } { in: "/", want: Pattern { segments: [multi("")] } },
        struct { in: string, want: Pattern } { in: "/a", want: Pattern { segments: [lit("a")] } },
        struct { in: string, want: Pattern } { in: "/a/", want: Pattern { segments: [lit("a"), multi("")] } },
        struct { in: string, want: Pattern } { in: "/path/to/something", want: Pattern { segments: [lit("path"), lit("to"), lit("something")] } },
        struct { in: string, want: Pattern } { in: "/{w1}/lit/{w2}", want: Pattern { segments: [wild("w1"), lit("lit"), wild("w2")] } },
        struct { in: string, want: Pattern } { in: "/{w1}/lit/{w2}/", want: Pattern { segments: [wild("w1"), lit("lit"), wild("w2"), multi("")] } },
        struct { in: string, want: Pattern } { in: "example.com/", want: Pattern { host: "example.com", segments: [multi("")] } },
        struct { in: string, want: Pattern } { in: "GET /", want: Pattern { method: "GET", segments: [multi("")] } },
        struct { in: string, want: Pattern } { in: "POST example.com/foo/{w}", want: Pattern { method: "POST", host: "example.com", segments: [lit("foo"), wild("w")] } },
        struct { in: string, want: Pattern } { in: "/{$}", want: Pattern { segments: [lit("/")] } },
        struct { in: string, want: Pattern } { in: "DELETE example.com/a/{foo12}/{$}", want: Pattern { method: "DELETE", host: "example.com", segments: [lit("a"), wild("foo12"), lit("/")] } },
        struct { in: string, want: Pattern } { in: "/foo/{$}", want: Pattern { segments: [lit("foo"), lit("/")] } },
        struct { in: string, want: Pattern } { in: "/{a}/foo/{rest...}", want: Pattern { segments: [wild("a"), lit("foo"), multi("rest")] } },
        struct { in: string, want: Pattern } { in: "//", want: Pattern { segments: [lit(""), multi("")] } },
        struct { in: string, want: Pattern } { in: "/foo///./../bar", want: Pattern { segments: [lit("foo"), lit(""), lit(""), lit("."), lit(".."), lit("bar")] } },
        struct { in: string, want: Pattern } { in: "a.com/foo//", want: Pattern { host: "a.com", segments: [lit("foo"), lit(""), multi("")] } },
        struct { in: string, want: Pattern } { in: "/%61%62/%7b/%", want: Pattern { segments: [lit("ab"), lit("{"), lit("%")] } },
        struct { in: string, want: Pattern } { in: "GET\t  /", want: Pattern { method: "GET", segments: [multi("")] } },
        struct { in: string, want: Pattern } { in: "POST \t  example.com/foo/{w}", want: Pattern { method: "POST", host: "example.com", segments: [lit("foo"), wild("w")] } },
        struct { in: string, want: Pattern } { in: "DELETE    \texample.com/a/{foo12}/{$}", want: Pattern { method: "DELETE", host: "example.com", segments: [lit("a"), wild("foo12"), lit("/")] } }
    ] {
        let mutable got = must_parse_pattern(t, test.in)
        if not got.equal(&test.want) {
            t.common.errorf("%q:\ngot  %#v\nwant %#v", test.in, got, &test.want)
        }
    }
}

export function test_parse_pattern_error(mutable t: &testing::T) {
    for test in [
        struct { in: string, contains: string } { in: "", contains: "empty pattern" },
        struct { in: string, contains: string } { in: "A=B /", contains: "at offset 0: invalid method" },
        struct { in: string, contains: string } { in: " ", contains: "at offset 1: host/path missing /" },
        struct { in: string, contains: string } { in: "/{w}x", contains: "at offset 1: bad wildcard segment" },
        struct { in: string, contains: string } { in: "/x{w}", contains: "at offset 1: bad wildcard segment" },
        struct { in: string, contains: string } { in: "/{wx", contains: "at offset 1: bad wildcard segment" },
        struct { in: string, contains: string } { in: "/a/{/}/c", contains: "at offset 3: bad wildcard segment" },
        struct { in: string, contains: string } { in: "/a/{%61}/c", contains: "at offset 3: bad wildcard name" },
        struct { in: string, contains: string } { in: "/{a$}", contains: "at offset 1: bad wildcard name" },
        struct { in: string, contains: string } { in: "/{}", contains: "at offset 1: empty wildcard" },
        struct { in: string, contains: string } { in: "POST a.com/x/{}/y", contains: "at offset 13: empty wildcard" },
        struct { in: string, contains: string } { in: "/{...}", contains: "at offset 1: empty wildcard" },
        struct { in: string, contains: string } { in: "/{$...}", contains: "at offset 1: bad wildcard" },
        struct { in: string, contains: string } { in: "/{$}/", contains: "at offset 1: {$} not at end" },
        struct { in: string, contains: string } { in: "/{$}/x", contains: "at offset 1: {$} not at end" },
        struct { in: string, contains: string } { in: "/abc/{$}/x", contains: "at offset 5: {$} not at end" },
        struct { in: string, contains: string } { in: "/{a...}/", contains: "at offset 1: {...} wildcard not at end" },
        struct { in: string, contains: string } { in: "/{a...}/x", contains: "at offset 1: {...} wildcard not at end" },
        struct { in: string, contains: string } { in: "{a}/b", contains: "at offset 0: host contains '{' (missing initial '/'?)" },
        struct { in: string, contains: string } { in: "/a/{x}/b/{x...}", contains: "at offset 9: duplicate wildcard name" },
        struct { in: string, contains: string } { in: "GET //", contains: "at offset 4: non-CONNECT pattern with unclean path" }
    ] {
        let (_, err) = parse_pattern(test.in)
        if err == nil or not strings::contains(err.error(), test.contains) {
            t.common.errorf("%q:\ngot %v, want error containing %q", test.in, err, test.contains)
        }
    }
}

function (p1: &Pattern).equal(p2: &Pattern) -> boolean {
    return p1.method == p2.method and p1.host == p2.host and slices::equal(p1.segments, p2.segments)
}

function must_parse_pattern(tb: testing::TB, s: string) -> &Pattern {
    tb.helper()
    let (p, err) = parse_pattern(s)
    if err != nil {
        tb.fatal(err)
    }
    return p
}

export function test_compare_methods(mutable t: &testing::T) {
    for test in [
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "GET /", p2: "GET /", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "HEAD /", p2: "HEAD /", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "POST /", p2: "POST /", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "GET /", p2: "POST /", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "GET /", p2: "/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "HEAD /", p2: "/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "GET /", p2: "HEAD /", want: MORE_GENERAL }
    ] {
        let mutable pat1 = must_parse_pattern(t, test.p1)
        let mutable pat2 = must_parse_pattern(t, test.p2)
        let got = pat1.compare_methods(pat2)
        if got != test.want {
            t.common.errorf("%s vs %s: got %s, want %s", test.p1, test.p2, got, test.want)
        }
        let got2 = pat2.compare_methods(pat1)
        let want2 = inverse_relationship(test.want)
        if got2 != want2 {
            t.common.errorf("%s vs %s: got %s, want %s", test.p2, test.p1, got2, want2)
        }
    }
}

export function test_compare_paths(mutable t: &testing::T) {
    for test in [
        struct { p1: string, p2: string, want: Relationship } { p1: "/a", p2: "/a", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a", p2: "/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a", p2: "/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a", p2: "/{$}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a", p2: "/{x}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a", p2: "/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/a", p2: "/b/a", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/a", p2: "/b/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/a", p2: "/b/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/a", p2: "/b/{$}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/a", p2: "/b/{x}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/a", p2: "/b/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/a", p2: "/{z}/a", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/a", p2: "/{z}/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/a", p2: "/{z}/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/a", p2: "/{z}/{$}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/a", p2: "/{z}/{x}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/a", p2: "/{z}/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}", p2: "/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}", p2: "/a/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}", p2: "/{$}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}", p2: "/{x}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}", p2: "/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}", p2: "/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{z}", p2: "/b/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{z}", p2: "/b/a/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{z}", p2: "/b/{$}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{z}", p2: "/b/{x}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{z}", p2: "/b/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{z}", p2: "/b/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/a/b", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/{$}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/{x}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/", p2: "/{x...}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/", p2: "/b/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/", p2: "/b/a/b", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/", p2: "/b/{$}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/", p2: "/b/{x}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/", p2: "/b/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/", p2: "/b/{x...}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/{z}/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/{z}/a/b", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/{z}/{$}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/{z}/{x}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/{z}/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/a/", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/{z}/{x...}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/", p2: "/a/{x...}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/", p2: "/{z}/a/", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/b/", p2: "/{x}/c/{y...}", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{m...}", p2: "/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{m...}", p2: "/a/b", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{m...}", p2: "/{$}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{m...}", p2: "/{x}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{m...}", p2: "/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{m...}", p2: "/{x...}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/b/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/b/a/b", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/b/{$}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/b/{x}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/b/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/b/{x...}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{m...}", p2: "/a/{x...}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/{z}/a", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/{z}/a/b", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/{z}/{$}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/{z}/{x}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/{w}/", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/a/", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/{z}/{x...}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{m...}", p2: "/a/{x...}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{m...}", p2: "/a/b/{y...}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{m...}", p2: "/a/{x}/{y...}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/{m...}", p2: "/a/b/{y...}", want: MORE_GENERAL },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/{m...}", p2: "/{z}/a/", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/{m...}", p2: "/{z}/b/{y...}", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/b/{m...}", p2: "/{x}/c/{y...}", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/a/{m...}", p2: "/{x}/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{$}", p2: "/a", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{$}", p2: "/a/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{$}", p2: "/{$}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{$}", p2: "/{x}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{$}", p2: "/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{$}", p2: "/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/a", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/a/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/{$}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/{x}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{$}", p2: "/b/c/{x...}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/b/{x}/a/{$}", p2: "/{x}/c/{y...}", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{x}/b/{$}", p2: "/a/{x}/{y}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{x}/b/{$}", p2: "/a/{x}/c", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/{z}/a", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/{z}/a/b", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/{z}/{$}", want: EQUIVALENT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/{z}/{x}", want: DISJOINT },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/{z}/", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/a/", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/a/{x...}", want: OVERLAPS },
        struct { p1: string, p2: string, want: Relationship } { p1: "/{z}/{$}", p2: "/{z}/{x...}", want: MORE_SPECIFIC },
        struct { p1: string, p2: string, want: Relationship } { p1: "/a/{z}/{$}", p2: "/{z}/a/", want: OVERLAPS }
    ] {
        let mutable pat1 = must_parse_pattern(t, test.p1)
        let mutable pat2 = must_parse_pattern(t, test.p2)
        {
            let g = pat1.compare_paths(pat1)
            if g != EQUIVALENT {
                t.common.errorf("%s does not match itself; got %s", pat1, g)
            }
        }
        {
            let g = pat2.compare_paths(pat2)
            if g != EQUIVALENT {
                t.common.errorf("%s does not match itself; got %s", pat2, g)
            }
        }
        let got = pat1.compare_paths(pat2)
        if got != test.want {
            t.common.errorf("%s vs %s: got %s, want %s", test.p1, test.p2, got, test.want)
            t.common.logf("pat1: %+v\n", pat1.segments)
            t.common.logf("pat2: %+v\n", pat2.segments)
        }
        let want2 = inverse_relationship(test.want)
        let got2 = pat2.compare_paths(pat1)
        if got2 != want2 {
            t.common.errorf("%s vs %s: got %s, want %s", test.p2, test.p1, got2, want2)
        }
    }
}

export function test_conflicts_with(mutable t: &testing::T) {
    for test in [
        struct { p1: string, p2: string, want: boolean } { p1: "/a", p2: "/a", want: true },
        struct { p1: string, p2: string, want: boolean } { p1: "/a", p2: "/ab", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/a/b/cd", p2: "/a/b/cd", want: true },
        struct { p1: string, p2: string, want: boolean } { p1: "/a/b/cd", p2: "/a/b/c", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/a/b/c", p2: "/a/c/c", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}", p2: "/{y}", want: true },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}", p2: "/a", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}/{y}", p2: "/{x}/a", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}/{y}", p2: "/{x}/a/b", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}", p2: "/a/{y}", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}/{y}", p2: "/{x}/a/", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}", p2: "/a/{y...}", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}/a/{y}", p2: "/{x}/a/{y...}", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}/{y}", p2: "/{x}/a/{$}", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/{x}/{y}/{$}", p2: "/{x}/a/{$}", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/a/{x}", p2: "/{x}/b", want: true },
        struct { p1: string, p2: string, want: boolean } { p1: "/", p2: "GET /", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "/", p2: "GET /foo", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "GET /", p2: "GET /foo", want: false },
        struct { p1: string, p2: string, want: boolean } { p1: "GET /", p2: "/foo", want: true },
        struct { p1: string, p2: string, want: boolean } { p1: "GET /foo", p2: "HEAD /", want: true }
    ] {
        let mutable pat1 = must_parse_pattern(t, test.p1)
        let mutable pat2 = must_parse_pattern(t, test.p2)
        let mutable got = pat1.conflicts_with(pat2)
        if got != test.want {
            t.common.errorf("%q.ConflictsWith(%q) = %t, want %t", test.p1, test.p2, got, test.want)
        }
        got = pat2.conflicts_with(pat1)
        if got != test.want {
            t.common.errorf("%q.ConflictsWith(%q) = %t, want %t", test.p2, test.p1, got, test.want)
        }
    }
}

export function test_register_conflict(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    let pat1 = "/a/{x}/"
    {
        let err = mux.register_err(pat1, not_found_handler())
        if err != nil {
            t.common.fatal(err)
        }
    }
    let pat2 = "/a/{y}/{z...}"
    let err = mux.register_err(pat2, not_found_handler())
    let mutable got: string = ""
    if err == nil {
        got = "<nil>"
    } else {
        got = err.error()
    }
    let want = "matches the same requests as"
    if not strings::contains(got, want) {
        t.common.errorf("got\n%s\nwant\n%s", got, want)
    }
}

export function test_describe_conflict(mutable t: &testing::T) {
    for test in [
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}", p2: "/a/{y}", want: "the same requests" },
        struct { p1: string, p2: string, want: string } { p1: "/", p2: "/{m...}", want: "the same requests" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}", p2: "/{y}/b", want: "both match some paths" },
        struct { p1: string, p2: string, want: string } { p1: "/a", p2: "GET /{x}", want: "matches more methods than GET /{x}, but has a more specific path pattern" },
        struct { p1: string, p2: string, want: string } { p1: "GET /a", p2: "HEAD /", want: "matches more methods than HEAD /, but has a more specific path pattern" },
        struct { p1: string, p2: string, want: string } { p1: "POST /", p2: "/a", want: "matches fewer methods than /a, but has a more general path pattern" }
    ] {
        let got = describe_conflict(must_parse_pattern(t, test.p1), must_parse_pattern(t, test.p2))
        if not strings::contains(got, test.want) {
            t.common.errorf("%s vs. %s:\ngot:\n%s\nwhich does not contain %q", test.p1, test.p2, got, test.want)
        }
    }
}

export function test_common_path(mutable t: &testing::T) {
    for test in [
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}", p2: "/{x}/a", want: "/a/a" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/", p2: "/{z}/a/", want: "/a/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/{m...}", p2: "/{z}/a/", want: "/a/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/{$}", p2: "/a/", want: "/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/{$}", p2: "/a/{x...}", want: "/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/{$}", p2: "/{z}/a/", want: "/a/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}/b/{y...}", p2: "/{x}/c/{y...}", want: "/a/c/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}/b/", p2: "/{x}/c/{y...}", want: "/a/c/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}/b/{$}", p2: "/{x}/c/{y...}", want: "/a/c/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/{x...}", p2: "/{z}/b/{y...}", want: "/a/b/" }
    ] {
        let mutable pat1 = must_parse_pattern(t, test.p1)
        let pat2 = must_parse_pattern(t, test.p2)
        if pat1.compare_paths(pat2) != OVERLAPS {
            t.common.fatalf("%s does not overlap %s", test.p1, test.p2)
        }
        let got = common_path(pat1, pat2)
        if got != test.want {
            t.common.errorf("%s vs. %s: got %q, want %q", test.p1, test.p2, got, test.want)
        }
    }
}

export function test_difference_path(mutable t: &testing::T) {
    for test in [
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}", p2: "/{x}/a", want: "/a/x" },
        struct { p1: string, p2: string, want: string } { p1: "/{x}/a", p2: "/a/{x}", want: "/x/a" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/", p2: "/{z}/a/", want: "/a/z/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/a/", p2: "/a/{z}/", want: "/z/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/{a}/a/", p2: "/a/{z}/", want: "/ax/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/{x...}", p2: "/{z}/b/{y...}", want: "/a/z/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/b/{y...}", p2: "/a/{z}/{x...}", want: "/z/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/b/", p2: "/a/b/c", want: "/a/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/b/{x...}", p2: "/a/b/c", want: "/a/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/b/{x...}", p2: "/a/b/c/d", want: "/a/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/b/{x...}", p2: "/a/b/c/d/", want: "/a/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/{m...}", p2: "/{z}/a/", want: "/a/z/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/a/", p2: "/a/{z}/{m...}", want: "/z/a/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/{$}", p2: "/a/", want: "/z/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/", p2: "/{z}/{$}", want: "/a/x" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/{$}", p2: "/a/{x...}", want: "/z/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{foo...}", p2: "/{z}/{$}", want: "/a/foo" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{z}/{$}", p2: "/{z}/a/", want: "/a/z/" },
        struct { p1: string, p2: string, want: string } { p1: "/{z}/a/", p2: "/a/{z}/{$}", want: "/z/a/x" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}/b/{y...}", p2: "/{x}/c/{y...}", want: "/a/x/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/{x}/c/{y...}", p2: "/a/{x}/b/{y...}", want: "/x/c/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{c}/b/", p2: "/{x}/c/{y...}", want: "/a/cx/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/{x}/c/{y...}", p2: "/a/{c}/b/", want: "/x/c/" },
        struct { p1: string, p2: string, want: string } { p1: "/a/{x}/b/{$}", p2: "/{x}/c/{y...}", want: "/a/x/b/" },
        struct { p1: string, p2: string, want: string } { p1: "/{x}/c/{y...}", p2: "/a/{x}/b/{$}", want: "/x/c/" }
    ] {
        let mutable pat1 = must_parse_pattern(t, test.p1)
        let pat2 = must_parse_pattern(t, test.p2)
        let rel = pat1.compare_paths(pat2)
        if rel != OVERLAPS and rel != MORE_GENERAL {
            t.common.fatalf("%s vs. %s are %s, need overlaps or moreGeneral", pat1, pat2, rel)
        }
        let got = difference_path(pat1, pat2)
        if got != test.want {
            t.common.errorf("%s vs. %s: got %q, want %q", test.p1, test.p2, got, test.want)
        }
    }
}

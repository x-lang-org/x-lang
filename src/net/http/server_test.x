// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Server unit tests

// Translated from go1.27.5 src/net/http/server_test.go
module http

import fmt
import net.url
import regexp
import testing
import time

export function test_server_tls_handshake_timeout(mutable t: &testing::T) {
    let tests: [struct { s: &Server, want: time::Duration }] = [
        struct { s: &Server, want: time::Duration } { s: &Server {}, want: 0 },
        struct { s: &Server, want: time::Duration } { s: &Server { read_timeout: -1 }, want: 0 },
        struct { s: &Server, want: time::Duration } { s: &Server { read_timeout: 5 * time::SECOND }, want: 5 * time::SECOND },
        struct { s: &Server, want: time::Duration } { s: &Server { read_timeout: 5 * time::SECOND, write_timeout: -1 }, want: 5 * time::SECOND },
        struct { s: &Server, want: time::Duration } { s: &Server { read_timeout: 5 * time::SECOND, write_timeout: 4 * time::SECOND }, want: 4 * time::SECOND },
        struct { s: &Server, want: time::Duration } { s: &Server { read_timeout: 5 * time::SECOND, read_header_timeout: 2 * time::SECOND, write_timeout: 4 * time::SECOND }, want: 2 * time::SECOND }
    ]
    for (i, tt) in tests {
        let got = tt.s.tls_handshake_timeout()
        if got != tt.want {
            t.common.errorf("%d. got %v; want %v", i, got, tt.want)
        }
    }
}

struct Handler_inner {
    i: integer,
}

export function (Handler_inner).serve_http(_: ResponseWriter, _: &Request) {
}

export function test_find_handler(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    for ph in [
        struct { pat: string, h: Handler } { pat: "/", h: &Handler_inner { i: 1 } },
        struct { pat: string, h: Handler } { pat: "/foo/", h: &Handler_inner { i: 2 } },
        struct { pat: string, h: Handler } { pat: "/foo", h: &Handler_inner { i: 3 } },
        struct { pat: string, h: Handler } { pat: "/bar/", h: &Handler_inner { i: 4 } },
        struct { pat: string, h: Handler } { pat: "//foo", h: &Handler_inner { i: 5 } }
    ] {
        mux.handle(ph.pat, ph.h)
    }
    for test in [
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "/", want_handler: "&http.handler{i:1}" },
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "//", want_handler: "&http.redirectHandler{url:\"/\", code:307}" },
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "/foo/../bar/./..//baz", want_handler: "&http.redirectHandler{url:\"/baz\", code:307}" },
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "/foo", want_handler: "&http.handler{i:3}" },
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "/foo/x", want_handler: "&http.handler{i:2}" },
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "/bar/x", want_handler: "&http.handler{i:4}" },
        struct { method: string, path: string, want_handler: string } { method: "GET", path: "/bar", want_handler: "&http.redirectHandler{url:\"/bar/\", code:307}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "", want_handler: "(http.HandlerFunc)(.*)" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "/", want_handler: "&http.handler{i:1}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "//", want_handler: "&http.handler{i:1}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "//foo", want_handler: "&http.handler{i:5}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "/foo/../bar/./..//baz", want_handler: "&http.handler{i:2}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "/foo", want_handler: "&http.handler{i:3}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "/foo/x", want_handler: "&http.handler{i:2}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "/bar/x", want_handler: "&http.handler{i:4}" },
        struct { method: string, path: string, want_handler: string } { method: "CONNECT", path: "/bar", want_handler: "&http.redirectHandler{url:\"/bar/\", code:307}" }
    ] {
        let mutable r = Request {}
        r.method = test.method
        r.host = "example.com"
        r.url = &url::URL { path: test.path }
        let (got_h, _, _, _) = mux.find_handler(&r)
        let got = fmt::sprintf("%#v", got_h)
        if not regexp::must_compile(test.want_handler).match_string(got) {
            t.common.errorf("%s %q: got %q, want %q", test.method, test.path, got, test.want_handler)
        }
    }
}

export function test_empty_serve_mux(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    let mutable r = Request {}
    r.method = "GET"
    r.host = "example.com"
    r.url = &url::URL { path: "/" }
    let (_, p) = mux.handler(&r)
    if p != "" {
        t.common.errorf("got %q, want \"\"", p)
    }
}

export function test_register_err(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    let h = &Handler_inner {}
    mux.handle("/a", h)
    for test in [
        struct { pattern: string, handler: Handler, want_regexp: string } { pattern: "", handler: h, want_regexp: "invalid pattern" },
        struct { pattern: string, handler: Handler, want_regexp: string } { pattern: "/", handler: nil, want_regexp: "nil handler" },
        struct { pattern: string, handler: Handler, want_regexp: string } { pattern: "/", handler: nil as HandlerFunc, want_regexp: "nil handler" },
        struct { pattern: string, handler: Handler, want_regexp: string } { pattern: "/{x", handler: h, want_regexp: "parsing \"/\\{x\": at offset 1: bad wildcard segment" },
        struct { pattern: string, handler: Handler, want_regexp: string } { pattern: "/a", handler: h, want_regexp: "conflicts with pattern.* \\(registered at .*/server_test.go:\\d+" }
    ] {
        t.run(fmt::sprintf("%s:%#v", test.pattern, test.handler), function(mutable t: &testing::T) {
            let err = mux.register_err(test.pattern, test.handler)
            if err == nil {
                t.common.fatal("got nil error")
            }
            let mutable re = regexp::must_compile(test.want_regexp)
            {
                let g = err.error()
                if not re.match_string(g) {
                    t.common.errorf("\ngot %q\nwant string matching %q", g, test.want_regexp)
                }
            }
        })
    }
}

export function test_exact_match(mutable t: &testing::T) {
    for test in [
        struct { pattern: string, path: string, want: boolean } { pattern: "", path: "/a", want: false },
        struct { pattern: string, path: string, want: boolean } { pattern: "/", path: "/a", want: false },
        struct { pattern: string, path: string, want: boolean } { pattern: "/a", path: "/a", want: true },
        struct { pattern: string, path: string, want: boolean } { pattern: "/a/{x...}", path: "/a/b", want: false },
        struct { pattern: string, path: string, want: boolean } { pattern: "/a/{x}", path: "/a/b", want: true },
        struct { pattern: string, path: string, want: boolean } { pattern: "/a/b/", path: "/a/b/", want: true },
        struct { pattern: string, path: string, want: boolean } { pattern: "/a/b/{$}", path: "/a/b/", want: true },
        struct { pattern: string, path: string, want: boolean } { pattern: "/a/", path: "/a/b/", want: false }
    ] {
        let mutable n: &RoutingNode = nil
        if test.pattern != "" {
            let pat = must_parse_pattern(t, test.pattern)
            n = &RoutingNode { pattern: pat }
        }
        let got = exact_match(n, test.path)
        if got != test.want {
            t.common.errorf("%q, %s: got %t, want %t", test.pattern, test.path, got, test.want)
        }
    }
}

export function test_escaped_paths_and_patterns(mutable t: &testing::T) {
    let matches: [struct { pattern: string, paths: [string], paths121: [string] }] = [struct { pattern: string, paths: [string], paths121: [string] } { pattern: "/a", paths: ["/a", "/%61"], paths121: ["/a", "/%61"] }, struct { pattern: string, paths: [string], paths121: [string] } { pattern: "/%62", paths: ["/b", "/%62"], paths121: ["/%2562"] }, struct { pattern: string, paths: [string], paths121: [string] } { pattern: "/%7B/%7D", paths: ["/{/}", "/%7b/}", "/{/%7d", "/%7B/%7D"], paths121: ["/%257B/%257D"] }, struct { pattern: string, paths: [string], paths121: [string] } { pattern: "/%x", paths: ["/%25x"], paths121: ["/%25x"] }]
    let run = function(mutable t: &testing::T, test121: boolean) {
        defer function(u: boolean) {
            use121 = u
        }(use121)
        use121 = test121
        let mutable mux = new_serve_mux()
        for m in matches {
            mux.handle_func(m.pattern, function(w: ResponseWriter, r: &Request) {
            })
        }
        for m in matches {
            let mutable paths = m.paths
            if use121 {
                paths = m.paths121
            }
            for p in paths {
                let (u, err) = url::parse_request_uri(p)
                if err != nil {
                    t.common.fatal(err)
                }
                let req = &Request { url: u }
                let (_, got_pattern) = mux.handler(req)
                {
                    let g = got_pattern
                    let w = m.pattern
                    if g != w {
                        t.common.errorf("%s: pattern: got %q, want %q", p, g, w)
                    }
                }
            }
        }
    }
    t.run("latest", function(t: &testing::T) {
        run(t, false)
    })
    t.run("1.21", function(t: &testing::T) {
        run(t, true)
    })
}

export function test_clean_path(mutable t: &testing::T) {
    for test in [
        struct { in: string, want: string } { in: "//", want: "/" },
        struct { in: string, want: string } { in: "/x", want: "/x" },
        struct { in: string, want: string } { in: "//x", want: "/x" },
        struct { in: string, want: string } { in: "x//", want: "/x/" },
        struct { in: string, want: string } { in: "a//b/////c", want: "/a/b/c" },
        struct { in: string, want: string } { in: "/foo/../bar/./..//baz", want: "/baz" }
    ] {
        let got = clean_path(test.in)
        if got != test.want {
            t.common.errorf("%s: got %q, want %q", test.in, got, test.want)
        }
    }
}

export function benchmark_server_match(mutable b: &testing::B) {
    let fn = function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "OK")
    }
    let mutable mux = new_serve_mux()
    mux.handle_func("/", fn)
    mux.handle_func("/index", fn)
    mux.handle_func("/home", fn)
    mux.handle_func("/about", fn)
    mux.handle_func("/contact", fn)
    mux.handle_func("/robots.txt", fn)
    mux.handle_func("/products/", fn)
    mux.handle_func("/products/1", fn)
    mux.handle_func("/products/2", fn)
    mux.handle_func("/products/3", fn)
    mux.handle_func("/products/3/image.jpg", fn)
    mux.handle_func("/admin", fn)
    mux.handle_func("/admin/products/", fn)
    mux.handle_func("/admin/products/create", fn)
    mux.handle_func("/admin/products/update", fn)
    mux.handle_func("/admin/products/delete", fn)
    let paths = [
        "/", "/notfound", "/admin/", "/admin/foo", "/contact", "/products", "/products/",
        "/products/3/image.jpg"
    ]
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (r, err) = new_request("GET", "http://example.com/" + paths[i % paths.length()], nil)
            if err != nil {
                b.common.fatal(err)
            }
            {
                let (h, p, _, _) = mux.find_handler(r)
                if h != nil and p == "" {
                    b.common.error("impossible")
                }
            }
            i += 1
        }
    }
    b.stop_timer()
}

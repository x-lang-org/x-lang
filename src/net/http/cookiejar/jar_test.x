// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/cookiejar/jar_test.go
module cookiejar

import fmt
import net.http
import net.url
import slices
import strings
import testing
import time

// t_now is the synthetic current time used as now during testing.
let t_now = time::date(2013, 1, 1, 12, 0, 0, 0, time::utc)

// TestPSL implements PublicSuffixList with just two rules: "co.uk"
// and the default rule "*".
// The implementation has two intentional bugs:
// PublicSuffix("www.buggy.psl") == "xy"
// PublicSuffix("www2.buggy.psl") == "com"
struct TestPSL {}

export function (TestPSL).string() -> string {
    return "testPSL"
}

export function (TestPSL).public_suffix(d: string) -> string {
    if d == "co.uk" or strings::has_suffix(d, ".co.uk") {
        return "co.uk"
    }
    if d == "www.buggy.psl" {
        return "xy"
    }
    if d == "www2.buggy.psl" {
        return "com"
    }
    return d[strings::last_index(d, ".") + 1..]
}

// new_test_jar creates an empty Jar with testPSL as the public suffix list.
function new_test_jar() -> &Jar {
    let (jar, err) = new(&Options { public_suffix_list: TestPSL {} })
    if err != nil {
        panic(err)
    }
    return jar
}

let has_dot_suffix_tests: [struct { s: string, suffix: string }; 59] = [
    struct { s: string, suffix: string } { s: "", suffix: "" },
    struct { s: string, suffix: string } { s: "", suffix: "." },
    struct { s: string, suffix: string } { s: "", suffix: "x" },
    struct { s: string, suffix: string } { s: ".", suffix: "" },
    struct { s: string, suffix: string } { s: ".", suffix: "." },
    struct { s: string, suffix: string } { s: ".", suffix: ".." },
    struct { s: string, suffix: string } { s: ".", suffix: "x" },
    struct { s: string, suffix: string } { s: ".", suffix: "x." },
    struct { s: string, suffix: string } { s: ".", suffix: ".x" },
    struct { s: string, suffix: string } { s: ".", suffix: ".x." },
    struct { s: string, suffix: string } { s: "x", suffix: "" },
    struct { s: string, suffix: string } { s: "x", suffix: "." },
    struct { s: string, suffix: string } { s: "x", suffix: ".." },
    struct { s: string, suffix: string } { s: "x", suffix: "x" },
    struct { s: string, suffix: string } { s: "x", suffix: "x." },
    struct { s: string, suffix: string } { s: "x", suffix: ".x" },
    struct { s: string, suffix: string } { s: "x", suffix: ".x." },
    struct { s: string, suffix: string } { s: ".x", suffix: "" },
    struct { s: string, suffix: string } { s: ".x", suffix: "." },
    struct { s: string, suffix: string } { s: ".x", suffix: ".." },
    struct { s: string, suffix: string } { s: ".x", suffix: "x" },
    struct { s: string, suffix: string } { s: ".x", suffix: "x." },
    struct { s: string, suffix: string } { s: ".x", suffix: ".x" },
    struct { s: string, suffix: string } { s: ".x", suffix: ".x." },
    struct { s: string, suffix: string } { s: "x.", suffix: "" },
    struct { s: string, suffix: string } { s: "x.", suffix: "." },
    struct { s: string, suffix: string } { s: "x.", suffix: ".." },
    struct { s: string, suffix: string } { s: "x.", suffix: "x" },
    struct { s: string, suffix: string } { s: "x.", suffix: "x." },
    struct { s: string, suffix: string } { s: "x.", suffix: ".x" },
    struct { s: string, suffix: string } { s: "x.", suffix: ".x." },
    struct { s: string, suffix: string } { s: "com", suffix: "" },
    struct { s: string, suffix: string } { s: "com", suffix: "m" },
    struct { s: string, suffix: string } { s: "com", suffix: "om" },
    struct { s: string, suffix: string } { s: "com", suffix: "com" },
    struct { s: string, suffix: string } { s: "com", suffix: ".com" },
    struct { s: string, suffix: string } { s: "com", suffix: "x.com" },
    struct { s: string, suffix: string } { s: "com", suffix: "xcom" },
    struct { s: string, suffix: string } { s: "com", suffix: "xorg" },
    struct { s: string, suffix: string } { s: "com", suffix: "org" },
    struct { s: string, suffix: string } { s: "com", suffix: "rg" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "m" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "om" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: ".com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "o.com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "oo.com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "foo.com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: ".foo.com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "x.foo.com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "xfoo.com" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "xfoo.org" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "foo.org" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "oo.org" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "o.org" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: ".org" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "org" },
    struct { s: string, suffix: string } { s: "foo.com", suffix: "rg" }
]

export function test_has_dot_suffix(mutable t: &testing::T) {
    for tc in has_dot_suffix_tests {
        let got = has_dot_suffix(tc.s, tc.suffix)
        let want = strings::has_suffix(tc.s, "." + tc.suffix)
        if got != want {
            t.common.errorf("s=%q, suffix=%q: got %v, want %v", tc.s, tc.suffix, got, want)
        }
    }
}

let canonical_host_tests = {
    "www.example.com": "www.example.com",
    "WWW.EXAMPLE.COM": "www.example.com",
    "wWw.eXAmple.CoM": "www.example.com",
    "www.example.com:80": "www.example.com",
    "192.168.0.10": "192.168.0.10",
    "192.168.0.5:8080": "192.168.0.5",
    "2001:4860:0:2001::68": "2001:4860:0:2001::68",
    "[2001:4860:0:::68]:8080": "2001:4860:0:::68",
    "www.bücher.de": "www.xn--bcher-kva.de",
    "www.example.com.": "www.example.com",
    ".": "",
    "..": ".",
    "...": "..",
    ".net": ".net",
    ".net.": ".net",
    "a..": "a.",
    "b.a..": "b.a.",
    "weird.stuff...": "weird.stuff..",
    "[bad.unmatched.bracket:": "error",
}

export function test_canonical_host(mutable t: &testing::T) {
    for (h, want) in canonical_host_tests {
        let (got, err) = canonical_host(h)
        if want == "error" {
            if err == nil {
                t.common.errorf("%q: got %q and nil error, want non-nil", h, got)
            }
            continue
        }
        if err != nil {
            t.common.errorf("%q: %v", h, err)
            continue
        }
        if got != want {
            t.common.errorf("%q: got %q, want %q", h, got, want)
            continue
        }
    }
}

let has_port_tests = {
    "www.example.com": false,
    "www.example.com:80": true,
    "127.0.0.1": false,
    "127.0.0.1:8080": true,
    "2001:4860:0:2001::68": false,
    "[2001::0:::68]:80": true,
}

export function test_has_port(mutable t: &testing::T) {
    for (host, want) in has_port_tests {
        {
            let got = has_port(host)
            if got != want {
                t.common.errorf("%q: got %t, want %t", host, got, want)
            }
        }
    }
}

let jar_key_tests = {
    "foo.www.example.com": "example.com",
    "www.example.com": "example.com",
    "example.com": "example.com",
    "com": "com",
    "foo.www.bbc.co.uk": "bbc.co.uk",
    "www.bbc.co.uk": "bbc.co.uk",
    "bbc.co.uk": "bbc.co.uk",
    "co.uk": "co.uk",
    "uk": "uk",
    "192.168.0.5": "192.168.0.5",
    "www.buggy.psl": "www.buggy.psl",
    "www2.buggy.psl": "buggy.psl",
    "": "",
    ".": ".",
    "..": ".",
    ".net": ".net",
    "a.": "a.",
    "b.a.": "a.",
    "weird.stuff..": ".",
}

export function test_jar_key(mutable t: &testing::T) {
    for (host, want) in jar_key_tests {
        {
            let got = jar_key(host, TestPSL {})
            if got != want {
                t.common.errorf("%q: got %q, want %q", host, got, want)
            }
        }
    }
}

let jar_key_nil_psl_tests = {
    "foo.www.example.com": "example.com",
    "www.example.com": "example.com",
    "example.com": "example.com",
    "com": "com",
    "foo.www.bbc.co.uk": "co.uk",
    "www.bbc.co.uk": "co.uk",
    "bbc.co.uk": "co.uk",
    "co.uk": "co.uk",
    "uk": "uk",
    "192.168.0.5": "192.168.0.5",
    "": "",
    ".": ".",
    "..": "..",
    ".net": ".net",
    "a.": "a.",
    "b.a.": "a.",
    "weird.stuff..": "stuff..",
}

export function test_jar_key_nil_psl(mutable t: &testing::T) {
    for (host, want) in jar_key_nil_psl_tests {
        {
            let got = jar_key(host, nil)
            if got != want {
                t.common.errorf("%q: got %q, want %q", host, got, want)
            }
        }
    }
}

let is_ip_tests = {
    "127.0.0.1": true,
    "1.2.3.4": true,
    "2001:4860:0:2001::68": true,
    "::1%zone": true,
    "example.com": false,
    "1.1.1.300": false,
    "www.foo.bar.net": false,
    "123.foo.bar.net": false,
}

export function test_is_ip(mutable t: &testing::T) {
    for (host, want) in is_ip_tests {
        {
            let got = is_ip(host)
            if got != want {
                t.common.errorf("%q: got %t, want %t", host, got, want)
            }
        }
    }
}

let default_path_tests = {
    "/": "/",
    "/abc": "/",
    "/abc/": "/abc",
    "/abc/xyz": "/abc",
    "/abc/xyz/": "/abc/xyz",
    "/a/b/c.html": "/a/b",
    "": "/",
    "strange": "/",
    "//": "/",
    "/a//b": "/a/",
    "/a/./b": "/a/.",
    "/a/../b": "/a/..",
}

export function test_default_path(mutable t: &testing::T) {
    for (path, want) in default_path_tests {
        {
            let got = default_path(path)
            if got != want {
                t.common.errorf("%q: got %q, want %q", path, got, want)
            }
        }
    }
}

let domain_and_type_tests: [struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error }; 25] = [struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: "",
    want_domain: "www.example.com",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "127.0.0.1",
    domain: "",
    want_domain: "127.0.0.1",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "2001:4860:0:2001::68",
    domain: "",
    want_domain: "2001:4860:0:2001::68",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: "example.com",
    want_domain: "example.com",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: ".example.com",
    want_domain: "example.com",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: "www.example.com",
    want_domain: "www.example.com",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: ".www.example.com",
    want_domain: "www.example.com",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "foo.sso.example.com",
    domain: "sso.example.com",
    want_domain: "sso.example.com",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "bar.co.uk",
    domain: "bar.co.uk",
    want_domain: "bar.co.uk",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "foo.bar.co.uk",
    domain: ".bar.co.uk",
    want_domain: "bar.co.uk",
    want_host_only: false,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "127.0.0.1",
    domain: "127.0.0.1",
    want_domain: "127.0.0.1",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "2001:4860:0:2001::68",
    domain: "2001:4860:0:2001::68",
    want_domain: "2001:4860:0:2001::68",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: ".",
    want_domain: "",
    want_host_only: false,
    want_err: err_malformed_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: "..",
    want_domain: "",
    want_host_only: false,
    want_err: err_malformed_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: "other.com",
    want_domain: "",
    want_host_only: false,
    want_err: err_illegal_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: "com",
    want_domain: "",
    want_host_only: false,
    want_err: err_illegal_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "www.example.com",
    domain: ".com",
    want_domain: "",
    want_host_only: false,
    want_err: err_illegal_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "foo.bar.co.uk",
    domain: ".co.uk",
    want_domain: "",
    want_host_only: false,
    want_err: err_illegal_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "127.www.0.0.1",
    domain: "127.0.0.1",
    want_domain: "",
    want_host_only: false,
    want_err: err_illegal_domain,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "com",
    domain: "",
    want_domain: "com",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "com",
    domain: "com",
    want_domain: "com",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "com",
    domain: ".com",
    want_domain: "com",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "co.uk",
    domain: "",
    want_domain: "co.uk",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "co.uk",
    domain: "co.uk",
    want_domain: "co.uk",
    want_host_only: true,
    want_err: nil,
}, struct { host: string, domain: string, want_domain: string, want_host_only: boolean, want_err: Error } {
    host: "co.uk",
    domain: ".co.uk",
    want_domain: "co.uk",
    want_host_only: true,
    want_err: nil,
}]

export function test_domain_and_type(mutable t: &testing::T) {
    let mutable jar = new_test_jar()
    for tc in domain_and_type_tests {
        let (domain, host_only, err) = jar.domain_and_type(tc.host, tc.domain)
        if err != tc.want_err {
            t.common.errorf("%q/%q: got %q error, want %v", tc.host, tc.domain, err, tc.want_err)
            continue
        }
        if err != nil {
            continue
        }
        if domain != tc.want_domain or host_only != tc.want_host_only {
            t.common.errorf("%q/%q: got %q/%t want %q/%t", tc.host, tc.domain, domain, host_only, tc.want_domain, tc.want_host_only)
        }
    }
}

// expires_in creates an expires attribute delta seconds from tNow.
function expires_in(delta: integer) -> string {
    let t = t_now.add((delta as time::Duration) * time::SECOND)
    return "expires=" + t.format(time::RFC1123)
}

// must_parse_url parses s to a URL and panics on error.
function must_parse_url(s: string) -> &url::URL {
    let (u, err) = url::parse(s)
    if err != nil or u.scheme == "" or u.host == "" {
        panic(fmt::sprintf("Unable to parse URL %s.", s))
    }
    return u
}

// JarTest encapsulates the following actions on a jar:
// 1. Perform SetCookies with fromURL and the cookies from setCookies.
// (Done at time tNow + 0 ms.)
// 2. Check that the entries in the jar matches content.
// (Done at time tNow + 1001 ms.)
// 3. For each query in tests: Check that Cookies with toURL yields the
// cookies in want.
// (Query n done at tNow + (n+2)*1001 ms.)
struct JarTest {
    description: string,
    from_url: string,
    set_cookies: [string],
    content: string,
    queries: [Query],
}

// Query contains one test of the cookies returned from Jar.Cookies.
struct Query {
    to_url: string,
    want: string,
}

// JarTest.run runs the jarTest.
function (test: JarTest).run(mutable t: &testing::T, mutable jar: &Jar) {
    let mutable now = t_now
    let mutable set_cookies = ([&http::Cookie])::with_length(test.set_cookies.length())
    for (i, cs) in test.set_cookies {
        let cookies = (&http::Response { header: { "Set-Cookie": [cs] } }).cookies()
        if cookies.length() != 1 {
            panic(fmt::sprintf("Wrong cookie line %q: %#v", cs, cookies))
        }
        set_cookies[i] = cookies[0]
    }
    jar.set_cookies_inner(must_parse_url(test.from_url), set_cookies, now)
    now = now.add(1001 * time::MILLISECOND)
    let mutable cs: [string] = nil
    for submap in jar.entries.values() {
        for cookie in submap.values() {
            if not cookie.expires.after(now) {
                continue
            }
            let mutable v = cookie.value
            if strings::contains_any(v, " ,") or cookie.quoted {
                v = "\"" + v + "\""
            }
            cs = cs.appending(cookie.name + "=" + v)
        }
    }
    slices::sort(cs)
    let got = strings::join(cs, " ")
    if got != test.content {
        t.common.errorf("Test %q Content\ngot  %q\nwant %q", test.description, got, test.content)
    }
    for (i, query) in test.queries {
        now = now.add(1001 * time::MILLISECOND)
        let mutable s: [string] = nil
        for c in jar.cookies_inner(must_parse_url(query.to_url), now) {
            s = s.appending(c.string())
        }
        {
            let got = strings::join(s, " ")
            if got != query.want {
                t.common.errorf("Test %q #%d\ngot  %q\nwant %q", test.description, i, got, query.want)
            }
        }
    }
}

// basics_tests contains fundamental tests. Each jarTest has to be performed on
// a fresh, empty Jar.
let basics_tests: [JarTest; 20] = [JarTest {
    description: "Retrieval of a plain host cookie.",
    from_url: "http://www.host.test/",
    set_cookies: ["A=a"],
    content: "A=a",
    queries: [
        Query { to_url: "http://www.host.test", want: "A=a" },
        Query { to_url: "http://www.host.test/", want: "A=a" },
        Query { to_url: "http://www.host.test/some/path", want: "A=a" },
        Query { to_url: "https://www.host.test", want: "A=a" },
        Query { to_url: "https://www.host.test/", want: "A=a" },
        Query { to_url: "https://www.host.test/some/path", want: "A=a" },
        Query { to_url: "ftp://www.host.test", want: "" },
        Query { to_url: "ftp://www.host.test/", want: "" },
        Query { to_url: "ftp://www.host.test/some/path", want: "" },
        Query { to_url: "http://www.other.org", want: "" },
        Query { to_url: "http://sibling.host.test", want: "" },
        Query { to_url: "http://deep.www.host.test", want: "" }
    ],
}, JarTest {
    description: "Secure cookies are not returned to http.",
    from_url: "http://www.host.test/",
    set_cookies: ["A=a; secure"],
    content: "A=a",
    queries: [
        Query { to_url: "http://www.host.test", want: "" },
        Query { to_url: "http://www.host.test/", want: "" },
        Query { to_url: "http://www.host.test/some/path", want: "" },
        Query { to_url: "https://www.host.test", want: "A=a" },
        Query { to_url: "https://www.host.test/", want: "A=a" },
        Query { to_url: "https://www.host.test/some/path", want: "A=a" }
    ],
}, JarTest {
    description: "Secure cookies are sent for localhost",
    from_url: "http://localhost:8910/",
    set_cookies: ["A=a; secure"],
    content: "A=a",
    queries: [
        Query { to_url: "http://localhost:8910", want: "A=a" },
        Query { to_url: "http://localhost:8910/", want: "A=a" },
        Query { to_url: "http://localhost:8910/some/path", want: "A=a" },
        Query { to_url: "https://localhost:8910", want: "A=a" },
        Query { to_url: "https://localhost:8910/", want: "A=a" },
        Query { to_url: "https://localhost:8910/some/path", want: "A=a" }
    ],
}, JarTest {
    description: "Secure cookies are sent for localhost (tld)",
    from_url: "http://example.LOCALHOST:8910/",
    set_cookies: ["A=a; secure"],
    content: "A=a",
    queries: [
        Query { to_url: "http://example.LOCALHOST:8910", want: "A=a" },
        Query { to_url: "http://example.LOCALHOST:8910/", want: "A=a" },
        Query { to_url: "http://example.LOCALHOST:8910/some/path", want: "A=a" },
        Query { to_url: "https://example.LOCALHOST:8910", want: "A=a" },
        Query { to_url: "https://example.LOCALHOST:8910/", want: "A=a" },
        Query { to_url: "https://example.LOCALHOST:8910/some/path", want: "A=a" }
    ],
}, JarTest {
    description: "Secure cookies are sent for localhost (ipv6)",
    from_url: "http://[::1]:8910/",
    set_cookies: ["A=a; secure"],
    content: "A=a",
    queries: [
        Query { to_url: "http://[::1]:8910", want: "A=a" },
        Query { to_url: "http://[::1]:8910/", want: "A=a" },
        Query { to_url: "http://[::1]:8910/some/path", want: "A=a" },
        Query { to_url: "https://[::1]:8910", want: "A=a" },
        Query { to_url: "https://[::1]:8910/", want: "A=a" },
        Query { to_url: "https://[::1]:8910/some/path", want: "A=a" }
    ],
}, JarTest {
    description: "Localhost only if it's a segment",
    from_url: "http://notlocalhost/",
    set_cookies: ["A=a; secure"],
    content: "A=a",
    queries: [
        Query { to_url: "http://notlocalhost", want: "" },
        Query { to_url: "http://notlocalhost/", want: "" },
        Query { to_url: "http://notlocalhost/some/path", want: "" },
        Query { to_url: "https://notlocalhost", want: "A=a" },
        Query { to_url: "https://notlocalhost/", want: "A=a" },
        Query { to_url: "https://notlocalhost/some/path", want: "A=a" }
    ],
}, JarTest {
    description: "Explicit path.",
    from_url: "http://www.host.test/",
    set_cookies: ["A=a; path=/some/path"],
    content: "A=a",
    queries: [
        Query { to_url: "http://www.host.test", want: "" },
        Query { to_url: "http://www.host.test/", want: "" },
        Query { to_url: "http://www.host.test/some", want: "" },
        Query { to_url: "http://www.host.test/some/", want: "" },
        Query { to_url: "http://www.host.test/some/path", want: "A=a" },
        Query { to_url: "http://www.host.test/some/paths", want: "" },
        Query { to_url: "http://www.host.test/some/path/foo", want: "A=a" },
        Query { to_url: "http://www.host.test/some/path/foo/", want: "A=a" }
    ],
}, JarTest {
    description: "Implicit path #1: path is a directory.",
    from_url: "http://www.host.test/some/path/",
    set_cookies: ["A=a"],
    content: "A=a",
    queries: [
        Query { to_url: "http://www.host.test", want: "" },
        Query { to_url: "http://www.host.test/", want: "" },
        Query { to_url: "http://www.host.test/some", want: "" },
        Query { to_url: "http://www.host.test/some/", want: "" },
        Query { to_url: "http://www.host.test/some/path", want: "A=a" },
        Query { to_url: "http://www.host.test/some/paths", want: "" },
        Query { to_url: "http://www.host.test/some/path/foo", want: "A=a" },
        Query { to_url: "http://www.host.test/some/path/foo/", want: "A=a" }
    ],
}, JarTest {
    description: "Implicit path #2: path is not a directory.",
    from_url: "http://www.host.test/some/path/index.html",
    set_cookies: ["A=a"],
    content: "A=a",
    queries: [
        Query { to_url: "http://www.host.test", want: "" },
        Query { to_url: "http://www.host.test/", want: "" },
        Query { to_url: "http://www.host.test/some", want: "" },
        Query { to_url: "http://www.host.test/some/", want: "" },
        Query { to_url: "http://www.host.test/some/path", want: "A=a" },
        Query { to_url: "http://www.host.test/some/paths", want: "" },
        Query { to_url: "http://www.host.test/some/path/foo", want: "A=a" },
        Query { to_url: "http://www.host.test/some/path/foo/", want: "A=a" }
    ],
}, JarTest {
    description: "Implicit path #3: no path in URL at all.",
    from_url: "http://www.host.test",
    set_cookies: ["A=a"],
    content: "A=a",
    queries: [Query { to_url: "http://www.host.test", want: "A=a" }, Query { to_url: "http://www.host.test/", want: "A=a" }, Query { to_url: "http://www.host.test/some/path", want: "A=a" }],
}, JarTest {
    description: "Cookies are sorted by path length.",
    from_url: "http://www.host.test/",
    set_cookies: ["A=a; path=/foo/bar", "B=b; path=/foo/bar/baz/qux", "C=c; path=/foo/bar/baz", "D=d; path=/foo"],
    content: "A=a B=b C=c D=d",
    queries: [Query { to_url: "http://www.host.test/foo/bar/baz/qux", want: "B=b C=c A=a D=d" }, Query { to_url: "http://www.host.test/foo/bar/baz/", want: "C=c A=a D=d" }, Query { to_url: "http://www.host.test/foo/bar", want: "A=a D=d" }],
}, JarTest {
    description: "Creation time determines sorting on same length paths.",
    from_url: "http://www.host.test/",
    set_cookies: [
        "A=a; path=/foo/bar", "X=x; path=/foo/bar", "Y=y; path=/foo/bar/baz/qux",
        "B=b; path=/foo/bar/baz/qux", "C=c; path=/foo/bar/baz", "W=w; path=/foo/bar/baz",
        "Z=z; path=/foo", "D=d; path=/foo"
    ],
    content: "A=a B=b C=c D=d W=w X=x Y=y Z=z",
    queries: [Query { to_url: "http://www.host.test/foo/bar/baz/qux", want: "Y=y B=b C=c W=w A=a X=x Z=z D=d" }, Query { to_url: "http://www.host.test/foo/bar/baz/", want: "C=c W=w A=a X=x Z=z D=d" }, Query { to_url: "http://www.host.test/foo/bar", want: "A=a X=x Z=z D=d" }],
}, JarTest {
    description: "Sorting of same-name cookies.",
    from_url: "http://www.host.test/",
    set_cookies: [
        "A=1; path=/", "A=2; path=/path", "A=3; path=/quux", "A=4; path=/path/foo",
        "A=5; domain=.host.test; path=/path", "A=6; domain=.host.test; path=/quux",
        "A=7; domain=.host.test; path=/path/foo"
    ],
    content: "A=1 A=2 A=3 A=4 A=5 A=6 A=7",
    queries: [Query { to_url: "http://www.host.test/path", want: "A=2 A=5 A=1" }, Query { to_url: "http://www.host.test/path/foo", want: "A=4 A=7 A=2 A=5 A=1" }],
}, JarTest {
    description: "Disallow domain cookie on public suffix.",
    from_url: "http://www.bbc.co.uk",
    set_cookies: ["a=1", "b=2; domain=co.uk"],
    content: "a=1",
    queries: [Query { to_url: "http://www.bbc.co.uk", want: "a=1" }],
}, JarTest {
    description: "Host cookie on IP.",
    from_url: "http://192.168.0.10",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "http://192.168.0.10", want: "a=1" }],
}, JarTest {
    description: "Domain cookies on IP.",
    from_url: "http://192.168.0.10",
    set_cookies: ["a=1; domain=192.168.0.10", "b=2; domain=172.31.9.9", "c=3; domain=.192.168.0.10"],
    content: "a=1",
    queries: [Query { to_url: "http://192.168.0.10", want: "a=1" }, Query { to_url: "http://172.31.9.9", want: "" }, Query { to_url: "http://www.fancy.192.168.0.10", want: "" }],
}, JarTest {
    description: "Port is ignored #1.",
    from_url: "http://www.host.test/",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "http://www.host.test", want: "a=1" }, Query { to_url: "http://www.host.test:8080/", want: "a=1" }],
}, JarTest {
    description: "Port is ignored #2.",
    from_url: "http://www.host.test:8080/",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "http://www.host.test", want: "a=1" }, Query { to_url: "http://www.host.test:8080/", want: "a=1" }, Query { to_url: "http://www.host.test:1234/", want: "a=1" }],
}, JarTest {
    description: "IPv6 zone is not treated as a host.",
    from_url: "https://example.com/",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "https://[::1%25.example.com]:80/", want: "" }],
}, JarTest {
    description: "Retrieval of cookies with quoted values",
    from_url: "http://www.host.test/",
    set_cookies: ["cookie-1=\"quoted\"", "cookie-2=\"quoted with spaces\"", "cookie-3=\"quoted,with,commas\"", "cookie-4= ,"],
    content: "cookie-1=\"quoted\" cookie-2=\"quoted with spaces\" cookie-3=\"quoted,with,commas\" cookie-4=\" ,\"",
    queries: [Query { to_url: "http://www.host.test", want: "cookie-1=\"quoted\" cookie-2=\"quoted with spaces\" cookie-3=\"quoted,with,commas\" cookie-4=\" ,\"" }],
}]

export function test_basics(t: &testing::T) {
    for test in basics_tests {
        let jar = new_test_jar()
        test.run(t, jar)
    }
}

// update_and_delete_tests contains jarTests which must be performed on the same
// Jar.
let update_and_delete_tests: [JarTest; 12] = [JarTest {
    description: "Set initial cookies.",
    from_url: "http://www.host.test",
    set_cookies: ["a=1", "b=2; secure", "c=3; httponly", "d=4; secure; httponly"],
    content: "a=1 b=2 c=3 d=4",
    queries: [Query { to_url: "http://www.host.test", want: "a=1 c=3" }, Query { to_url: "https://www.host.test", want: "a=1 b=2 c=3 d=4" }],
}, JarTest {
    description: "Update value via http.",
    from_url: "http://www.host.test",
    set_cookies: ["a=w", "b=x; secure", "c=y; httponly", "d=z; secure; httponly"],
    content: "a=w b=x c=y d=z",
    queries: [Query { to_url: "http://www.host.test", want: "a=w c=y" }, Query { to_url: "https://www.host.test", want: "a=w b=x c=y d=z" }],
}, JarTest {
    description: "Clear Secure flag from an http.",
    from_url: "http://www.host.test/",
    set_cookies: ["b=xx", "d=zz; httponly"],
    content: "a=w b=xx c=y d=zz",
    queries: [Query { to_url: "http://www.host.test", want: "a=w b=xx c=y d=zz" }],
}, JarTest {
    description: "Delete all.",
    from_url: "http://www.host.test/",
    set_cookies: ["a=1; max-Age=-1", "b=2; " + expires_in(-10), "c=2; max-age=-1; " + expires_in(-10), "d=4; max-age=-1; " + expires_in(10)],
    content: "",
    queries: [Query { to_url: "http://www.host.test", want: "" }],
}, JarTest {
    description: "Refill #1.",
    from_url: "http://www.host.test",
    set_cookies: ["A=1", "A=2; path=/foo", "A=3; domain=.host.test", "A=4; path=/foo; domain=.host.test"],
    content: "A=1 A=2 A=3 A=4",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=4 A=1 A=3" }],
}, JarTest {
    description: "Refill #2.",
    from_url: "http://www.google.com",
    set_cookies: ["A=6", "A=7; path=/foo", "A=8; domain=.google.com", "A=9; path=/foo; domain=.google.com"],
    content: "A=1 A=2 A=3 A=4 A=6 A=7 A=8 A=9",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=4 A=1 A=3" }, Query { to_url: "http://www.google.com/foo", want: "A=7 A=9 A=6 A=8" }],
}, JarTest {
    description: "Delete A7.",
    from_url: "http://www.google.com",
    set_cookies: ["A=; path=/foo; max-age=-1"],
    content: "A=1 A=2 A=3 A=4 A=6 A=8 A=9",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=4 A=1 A=3" }, Query { to_url: "http://www.google.com/foo", want: "A=9 A=6 A=8" }],
}, JarTest {
    description: "Delete A4.",
    from_url: "http://www.host.test",
    set_cookies: ["A=; path=/foo; domain=host.test; max-age=-1"],
    content: "A=1 A=2 A=3 A=6 A=8 A=9",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=1 A=3" }, Query { to_url: "http://www.google.com/foo", want: "A=9 A=6 A=8" }],
}, JarTest {
    description: "Delete A6.",
    from_url: "http://www.google.com",
    set_cookies: ["A=; max-age=-1"],
    content: "A=1 A=2 A=3 A=8 A=9",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=1 A=3" }, Query { to_url: "http://www.google.com/foo", want: "A=9 A=8" }],
}, JarTest {
    description: "Delete A3.",
    from_url: "http://www.host.test",
    set_cookies: ["A=; domain=host.test; max-age=-1"],
    content: "A=1 A=2 A=8 A=9",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=1" }, Query { to_url: "http://www.google.com/foo", want: "A=9 A=8" }],
}, JarTest {
    description: "No cross-domain delete.",
    from_url: "http://www.host.test",
    set_cookies: ["A=; domain=google.com; max-age=-1", "A=; path=/foo; domain=google.com; max-age=-1"],
    content: "A=1 A=2 A=8 A=9",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=1" }, Query { to_url: "http://www.google.com/foo", want: "A=9 A=8" }],
}, JarTest {
    description: "Delete A8 and A9.",
    from_url: "http://www.google.com",
    set_cookies: ["A=; domain=google.com; max-age=-1", "A=; path=/foo; domain=google.com; max-age=-1"],
    content: "A=1 A=2",
    queries: [Query { to_url: "http://www.host.test/foo", want: "A=2 A=1" }, Query { to_url: "http://www.google.com/foo", want: "" }],
}]

export function test_update_and_delete(t: &testing::T) {
    let jar = new_test_jar()
    for test in update_and_delete_tests {
        test.run(t, jar)
    }
}

export function test_expiration(t: &testing::T) {
    let jar = new_test_jar()
    JarTest {
        description: "Expiration.",
        from_url: "http://www.host.test",
        set_cookies: [
            "a=1", "b=2; max-age=3", "c=3; " + expires_in(3), "d=4; max-age=5",
            "e=5; " + expires_in(5), "f=6; max-age=100"
        ],
        content: "a=1 b=2 c=3 d=4 e=5 f=6",
        queries: [
            Query { to_url: "http://www.host.test", want: "a=1 b=2 c=3 d=4 e=5 f=6" },
            Query { to_url: "http://www.host.test", want: "a=1 d=4 e=5 f=6" },
            Query { to_url: "http://www.host.test", want: "a=1 d=4 e=5 f=6" },
            Query { to_url: "http://www.host.test", want: "a=1 f=6" },
            Query { to_url: "http://www.host.test", want: "a=1 f=6" }
        ],
    }.run(t, jar)
}

// chromium_basics_tests contains fundamental tests. Each jarTest has to be
// performed on a fresh, empty Jar.
let chromium_basics_tests: [JarTest; 18] = [JarTest {
    description: "DomainWithTrailingDotTest.",
    from_url: "http://www.google.com/",
    set_cookies: ["a=1; domain=.www.google.com.", "b=2; domain=.www.google.com.."],
    content: "",
    queries: [Query { to_url: "http://www.google.com", want: "" }],
}, JarTest {
    description: "ValidSubdomainTest #1.",
    from_url: "http://a.b.c.d.com",
    set_cookies: ["a=1; domain=.a.b.c.d.com", "b=2; domain=.b.c.d.com", "c=3; domain=.c.d.com", "d=4; domain=.d.com"],
    content: "a=1 b=2 c=3 d=4",
    queries: [Query { to_url: "http://a.b.c.d.com", want: "a=1 b=2 c=3 d=4" }, Query { to_url: "http://b.c.d.com", want: "b=2 c=3 d=4" }, Query { to_url: "http://c.d.com", want: "c=3 d=4" }, Query { to_url: "http://d.com", want: "d=4" }],
}, JarTest {
    description: "ValidSubdomainTest #2.",
    from_url: "http://a.b.c.d.com",
    set_cookies: [
        "a=1; domain=.a.b.c.d.com", "b=2; domain=.b.c.d.com", "c=3; domain=.c.d.com",
        "d=4; domain=.d.com", "X=bcd; domain=.b.c.d.com", "X=cd; domain=.c.d.com"
    ],
    content: "X=bcd X=cd a=1 b=2 c=3 d=4",
    queries: [Query { to_url: "http://b.c.d.com", want: "b=2 c=3 d=4 X=bcd X=cd" }, Query { to_url: "http://c.d.com", want: "c=3 d=4 X=cd" }],
}, JarTest {
    description: "InvalidDomainTest #1.",
    from_url: "http://foo.bar.com",
    set_cookies: [
        "a=1; domain=.yo.foo.bar.com", "b=2; domain=.foo.com", "c=3; domain=.bar.foo.com",
        "d=4; domain=.foo.bar.com.net", "e=5; domain=ar.com", "f=6; domain=.", "g=7; domain=/",
        "h=8; domain=http://foo.bar.com", "i=9; domain=..foo.bar.com", "j=10; domain=..bar.com",
        "k=11; domain=.foo.bar.com?blah", "l=12; domain=.foo.bar.com/blah",
        "m=12; domain=.foo.bar.com:80", "n=14; domain=.foo.bar.com:",
        "o=15; domain=.foo.bar.com#sup"
    ],
    content: "",
    queries: [Query { to_url: "http://foo.bar.com", want: "" }],
}, JarTest {
    description: "InvalidDomainTest #2.",
    from_url: "http://foo.com.com",
    set_cookies: ["a=1; domain=.foo.com.com.com"],
    content: "",
    queries: [Query { to_url: "http://foo.bar.com", want: "" }],
}, JarTest {
    description: "DomainWithoutLeadingDotTest #1.",
    from_url: "http://manage.hosted.filefront.com",
    set_cookies: ["a=1; domain=filefront.com"],
    content: "a=1",
    queries: [Query { to_url: "http://www.filefront.com", want: "a=1" }],
}, JarTest {
    description: "DomainWithoutLeadingDotTest #2.",
    from_url: "http://www.google.com",
    set_cookies: ["a=1; domain=www.google.com"],
    content: "a=1",
    queries: [Query { to_url: "http://www.google.com", want: "a=1" }, Query { to_url: "http://sub.www.google.com", want: "a=1" }, Query { to_url: "http://something-else.com", want: "" }],
}, JarTest {
    description: "CaseInsensitiveDomainTest.",
    from_url: "http://www.google.com",
    set_cookies: ["a=1; domain=.GOOGLE.COM", "b=2; domain=.www.gOOgLE.coM"],
    content: "a=1 b=2",
    queries: [Query { to_url: "http://www.google.com", want: "a=1 b=2" }],
}, JarTest {
    description: "TestIpAddress #1.",
    from_url: "http://1.2.3.4/foo",
    set_cookies: ["a=1; path=/"],
    content: "a=1",
    queries: [Query { to_url: "http://1.2.3.4/foo", want: "a=1" }],
}, JarTest {
    description: "TestIpAddress #2.",
    from_url: "http://1.2.3.4/foo",
    set_cookies: ["a=1; domain=.1.2.3.4", "b=2; domain=.3.4"],
    content: "",
    queries: [Query { to_url: "http://1.2.3.4/foo", want: "" }],
}, JarTest {
    description: "TestIpAddress #3.",
    from_url: "http://1.2.3.4/foo",
    set_cookies: ["a=1; domain=1.2.3.3"],
    content: "",
    queries: [Query { to_url: "http://1.2.3.4/foo", want: "" }],
}, JarTest {
    description: "TestIpAddress #4.",
    from_url: "http://1.2.3.4/foo",
    set_cookies: ["a=1; domain=1.2.3.4"],
    content: "a=1",
    queries: [Query { to_url: "http://1.2.3.4/foo", want: "a=1" }],
}, JarTest {
    description: "TestNonDottedAndTLD #2.",
    from_url: "http://com./index.html",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "http://com./index.html", want: "a=1" }, Query { to_url: "http://no-cookies.com./index.html", want: "" }],
}, JarTest {
    description: "TestNonDottedAndTLD #3.",
    from_url: "http://a.b",
    set_cookies: ["a=1; domain=.b", "b=2; domain=b"],
    content: "",
    queries: [Query { to_url: "http://bar.foo", want: "" }],
}, JarTest {
    description: "TestNonDottedAndTLD #4.",
    from_url: "http://google.com",
    set_cookies: ["a=1; domain=.com", "b=2; domain=com"],
    content: "",
    queries: [Query { to_url: "http://google.com", want: "" }],
}, JarTest {
    description: "TestNonDottedAndTLD #5.",
    from_url: "http://google.co.uk",
    set_cookies: ["a=1; domain=.co.uk", "b=2; domain=.uk"],
    content: "",
    queries: [Query { to_url: "http://google.co.uk", want: "" }, Query { to_url: "http://else.co.com", want: "" }, Query { to_url: "http://else.uk", want: "" }],
}, JarTest {
    description: "TestHostEndsWithDot.",
    from_url: "http://www.google.com",
    set_cookies: ["a=1", "b=2; domain=.www.google.com."],
    content: "a=1",
    queries: [Query { to_url: "http://www.google.com", want: "a=1" }],
}, JarTest {
    description: "PathTest",
    from_url: "http://www.google.izzle",
    set_cookies: ["a=1; path=/wee"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.google.izzle/wee", want: "a=1" },
        Query { to_url: "http://www.google.izzle/wee/", want: "a=1" },
        Query { to_url: "http://www.google.izzle/wee/war", want: "a=1" },
        Query { to_url: "http://www.google.izzle/wee/war/more/more", want: "a=1" },
        Query { to_url: "http://www.google.izzle/weehee", want: "" },
        Query { to_url: "http://www.google.izzle/", want: "" }
    ],
}]

export function test_chromium_basics(t: &testing::T) {
    for test in chromium_basics_tests {
        let jar = new_test_jar()
        test.run(t, jar)
    }
}

// chromium_domain_tests contains jarTests which must be executed all on the
// same Jar.
let chromium_domain_tests: [JarTest; 7] = [JarTest {
    description: "Fill #1.",
    from_url: "http://www.google.izzle",
    set_cookies: ["A=B"],
    content: "A=B",
    queries: [Query { to_url: "http://www.google.izzle", want: "A=B" }],
}, JarTest {
    description: "Fill #2.",
    from_url: "http://www.google.izzle",
    set_cookies: ["C=D; domain=.google.izzle"],
    content: "A=B C=D",
    queries: [Query { to_url: "http://www.google.izzle", want: "A=B C=D" }],
}, JarTest {
    description: "Verify A is a host cookie and not accessible from subdomain.",
    from_url: "http://unused.nil",
    set_cookies: [],
    content: "A=B C=D",
    queries: [Query { to_url: "http://foo.www.google.izzle", want: "C=D" }],
}, JarTest {
    description: "Verify domain cookies are found on proper domain.",
    from_url: "http://www.google.izzle",
    set_cookies: ["E=F; domain=.www.google.izzle"],
    content: "A=B C=D E=F",
    queries: [Query { to_url: "http://www.google.izzle", want: "A=B C=D E=F" }],
}, JarTest {
    description: "Leading dots in domain attributes are optional.",
    from_url: "http://www.google.izzle",
    set_cookies: ["G=H; domain=www.google.izzle"],
    content: "A=B C=D E=F G=H",
    queries: [Query { to_url: "http://www.google.izzle", want: "A=B C=D E=F G=H" }],
}, JarTest {
    description: "Verify domain enforcement works #1.",
    from_url: "http://www.google.izzle",
    set_cookies: ["K=L; domain=.bar.www.google.izzle"],
    content: "A=B C=D E=F G=H",
    queries: [Query { to_url: "http://bar.www.google.izzle", want: "C=D E=F G=H" }],
}, JarTest {
    description: "Verify domain enforcement works #2.",
    from_url: "http://unused.nil",
    set_cookies: [],
    content: "A=B C=D E=F G=H",
    queries: [Query { to_url: "http://www.google.izzle", want: "A=B C=D E=F G=H" }],
}]

export function test_chromium_domain(t: &testing::T) {
    let jar = new_test_jar()
    for test in chromium_domain_tests {
        test.run(t, jar)
    }
}

// chromium_deletion_tests must be performed all on the same Jar.
let chromium_deletion_tests: [JarTest; 8] = [JarTest {
    description: "Create session cookie a1.",
    from_url: "http://www.google.com",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "http://www.google.com", want: "a=1" }],
}, JarTest {
    description: "Delete sc a1 via MaxAge.",
    from_url: "http://www.google.com",
    set_cookies: ["a=1; max-age=-1"],
    content: "",
    queries: [Query { to_url: "http://www.google.com", want: "" }],
}, JarTest {
    description: "Create session cookie b2.",
    from_url: "http://www.google.com",
    set_cookies: ["b=2"],
    content: "b=2",
    queries: [Query { to_url: "http://www.google.com", want: "b=2" }],
}, JarTest {
    description: "Delete sc b2 via Expires.",
    from_url: "http://www.google.com",
    set_cookies: ["b=2; " + expires_in(-10)],
    content: "",
    queries: [Query { to_url: "http://www.google.com", want: "" }],
}, JarTest {
    description: "Create persistent cookie c3.",
    from_url: "http://www.google.com",
    set_cookies: ["c=3; max-age=3600"],
    content: "c=3",
    queries: [Query { to_url: "http://www.google.com", want: "c=3" }],
}, JarTest {
    description: "Delete pc c3 via MaxAge.",
    from_url: "http://www.google.com",
    set_cookies: ["c=3; max-age=-1"],
    content: "",
    queries: [Query { to_url: "http://www.google.com", want: "" }],
}, JarTest {
    description: "Create persistent cookie d4.",
    from_url: "http://www.google.com",
    set_cookies: ["d=4; max-age=3600"],
    content: "d=4",
    queries: [Query { to_url: "http://www.google.com", want: "d=4" }],
}, JarTest {
    description: "Delete pc d4 via Expires.",
    from_url: "http://www.google.com",
    set_cookies: ["d=4; " + expires_in(-10)],
    content: "",
    queries: [Query { to_url: "http://www.google.com", want: "" }],
}]

export function test_chromium_deletion(t: &testing::T) {
    let jar = new_test_jar()
    for test in chromium_deletion_tests {
        test.run(t, jar)
    }
}

// domain_handling_tests tests and documents the rules for domain handling.
// Each test must be performed on an empty new Jar.
let domain_handling_tests: [JarTest; 11] = [JarTest {
    description: "Host cookie",
    from_url: "http://www.host.test",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.host.test", want: "a=1" },
        Query { to_url: "http://host.test", want: "" },
        Query { to_url: "http://bar.host.test", want: "" },
        Query { to_url: "http://foo.www.host.test", want: "" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Domain cookie #1",
    from_url: "http://www.host.test",
    set_cookies: ["a=1; domain=host.test"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.host.test", want: "a=1" },
        Query { to_url: "http://host.test", want: "a=1" },
        Query { to_url: "http://bar.host.test", want: "a=1" },
        Query { to_url: "http://foo.www.host.test", want: "a=1" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Domain cookie #2",
    from_url: "http://www.host.test",
    set_cookies: ["a=1; domain=.host.test"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.host.test", want: "a=1" },
        Query { to_url: "http://host.test", want: "a=1" },
        Query { to_url: "http://bar.host.test", want: "a=1" },
        Query { to_url: "http://foo.www.host.test", want: "a=1" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Host cookie on IDNA domain #1",
    from_url: "http://www.bücher.test",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.bücher.test", want: "a=1" },
        Query { to_url: "http://www.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://bücher.test", want: "" },
        Query { to_url: "http://xn--bcher-kva.test", want: "" },
        Query { to_url: "http://bar.bücher.test", want: "" },
        Query { to_url: "http://bar.xn--bcher-kva.test", want: "" },
        Query { to_url: "http://foo.www.bücher.test", want: "" },
        Query { to_url: "http://foo.www.xn--bcher-kva.test", want: "" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Host cookie on IDNA domain #2",
    from_url: "http://www.xn--bcher-kva.test",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.bücher.test", want: "a=1" },
        Query { to_url: "http://www.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://bücher.test", want: "" },
        Query { to_url: "http://xn--bcher-kva.test", want: "" },
        Query { to_url: "http://bar.bücher.test", want: "" },
        Query { to_url: "http://bar.xn--bcher-kva.test", want: "" },
        Query { to_url: "http://foo.www.bücher.test", want: "" },
        Query { to_url: "http://foo.www.xn--bcher-kva.test", want: "" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Domain cookie on IDNA domain #1",
    from_url: "http://www.bücher.test",
    set_cookies: ["a=1; domain=xn--bcher-kva.test"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.bücher.test", want: "a=1" },
        Query { to_url: "http://www.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://bücher.test", want: "a=1" },
        Query { to_url: "http://xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://bar.bücher.test", want: "a=1" },
        Query { to_url: "http://bar.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://foo.www.bücher.test", want: "a=1" },
        Query { to_url: "http://foo.www.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Domain cookie on IDNA domain #2",
    from_url: "http://www.xn--bcher-kva.test",
    set_cookies: ["a=1; domain=xn--bcher-kva.test"],
    content: "a=1",
    queries: [
        Query { to_url: "http://www.bücher.test", want: "a=1" },
        Query { to_url: "http://www.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://bücher.test", want: "a=1" },
        Query { to_url: "http://xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://bar.bücher.test", want: "a=1" },
        Query { to_url: "http://bar.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://foo.www.bücher.test", want: "a=1" },
        Query { to_url: "http://foo.www.xn--bcher-kva.test", want: "a=1" },
        Query { to_url: "http://other.test", want: "" }, Query { to_url: "http://test", want: "" }
    ],
}, JarTest {
    description: "Host cookie on TLD.",
    from_url: "http://com",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [Query { to_url: "http://com", want: "a=1" }, Query { to_url: "http://any.com", want: "" }, Query { to_url: "http://any.test", want: "" }],
}, JarTest {
    description: "Domain cookie on TLD becomes a host cookie.",
    from_url: "http://com",
    set_cookies: ["a=1; domain=com"],
    content: "a=1",
    queries: [Query { to_url: "http://com", want: "a=1" }, Query { to_url: "http://any.com", want: "" }, Query { to_url: "http://any.test", want: "" }],
}, JarTest {
    description: "Host cookie on public suffix.",
    from_url: "http://co.uk",
    set_cookies: ["a=1"],
    content: "a=1",
    queries: [
        Query { to_url: "http://co.uk", want: "a=1" }, Query { to_url: "http://uk", want: "" },
        Query { to_url: "http://some.co.uk", want: "" },
        Query { to_url: "http://foo.some.co.uk", want: "" },
        Query { to_url: "http://any.uk", want: "" }
    ],
}, JarTest {
    description: "Domain cookie on public suffix is ignored.",
    from_url: "http://some.co.uk",
    set_cookies: ["a=1; domain=co.uk"],
    content: "",
    queries: [
        Query { to_url: "http://co.uk", want: "" }, Query { to_url: "http://uk", want: "" },
        Query { to_url: "http://some.co.uk", want: "" },
        Query { to_url: "http://foo.some.co.uk", want: "" },
        Query { to_url: "http://any.uk", want: "" }
    ],
}]

export function test_domain_handling(t: &testing::T) {
    for test in domain_handling_tests {
        let jar = new_test_jar()
        test.run(t, jar)
    }
}

export function test_issue19384(mutable t: &testing::T) {
    let cookies: [&http::Cookie] = [&http::Cookie { "name", "value" }]
    for host in ["", ".", "..", "..."] {
        let (mutable jar, _) = new(nil)
        let u = &url::URL { scheme: "http", host: host, path: "/" }
        {
            let got = jar.cookies(u)
            if got.length() != 0 {
                t.common.errorf("host %q, got %v", host, got)
            }
        }
        jar.set_cookies(u, cookies)
        {
            let got = jar.cookies(u)
            if got.length() != 1 or got[0].value != "value" {
                t.common.errorf("host %q, got %v", host, got)
            }
        }
    }
}

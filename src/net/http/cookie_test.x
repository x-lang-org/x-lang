// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/http/cookie_test.x
module http

import encoding.json
import errors
import fmt
import log
import os
import reflect
import slices
import strings
import testing
import time

let write_set_cookies_tests: [struct { export cookie: &Cookie, export raw: string }] = [struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-1", value: "v$1" }, raw: "cookie-1=v$1" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-2", value: "two", max_age: 3600 }, raw: "cookie-2=two; Max-Age=3600" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-3", value: "three", domain: ".example.com" }, raw: "cookie-3=three; Domain=example.com" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-4", value: "four", path: "/restricted/" }, raw: "cookie-4=four; Path=/restricted/" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-5", value: "five", domain: "wrong;bad.abc" }, raw: "cookie-5=five" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-6", value: "six", domain: "bad-.abc" }, raw: "cookie-6=six" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-7", value: "seven", domain: "127.0.0.1" }, raw: "cookie-7=seven; Domain=127.0.0.1" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-8", value: "eight", domain: "::1" }, raw: "cookie-8=eight" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-9", value: "expiring", expires: time::unix(1257894000, 0) }, raw: "cookie-9=expiring; Expires=Tue, 10 Nov 2009 23:00:00 GMT" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-10", value: "expiring-1601", expires: time::date(1601, 1, 1, 1, 1, 1, 1, time::utc) }, raw: "cookie-10=expiring-1601; Expires=Mon, 01 Jan 1601 01:01:01 GMT" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-11", value: "invalid-expiry", expires: time::date(1600, 1, 1, 1, 1, 1, 1, time::utc) }, raw: "cookie-11=invalid-expiry" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-12", value: "samesite-default", same_site: SAME_SITE_DEFAULT_MODE }, raw: "cookie-12=samesite-default" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-13", value: "samesite-lax", same_site: SAME_SITE_LAX_MODE }, raw: "cookie-13=samesite-lax; SameSite=Lax" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-14", value: "samesite-strict", same_site: SAME_SITE_STRICT_MODE }, raw: "cookie-14=samesite-strict; SameSite=Strict" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie-15", value: "samesite-none", same_site: SAME_SITE_NONE_MODE }, raw: "cookie-15=samesite-none; SameSite=None" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie {
    name: "cookie-16",
    value: "partitioned",
    same_site: SAME_SITE_NONE_MODE,
    secure: true,
    path: "/",
    partitioned: true,
}, raw: "cookie-16=partitioned; Path=/; Secure; SameSite=None; Partitioned" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-1", value: "a z" }, raw: "special-1=\"a z\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-2", value: " z" }, raw: "special-2=\" z\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-3", value: "a " }, raw: "special-3=\"a \"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-4", value: " " }, raw: "special-4=\" \"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-5", value: "a,z" }, raw: "special-5=\"a,z\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-6", value: ",z" }, raw: "special-6=\",z\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-7", value: "a," }, raw: "special-7=\"a,\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "special-8", value: "," }, raw: "special-8=\",\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "empty-value", value: "" }, raw: "empty-value=" }, struct { export cookie: &Cookie, export raw: string } { cookie: nil, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "" }, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "\t" }, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "\r" }, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "a\nb", value: "v" }, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "a\nb", value: "v" }, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "a\rb", value: "v" }, raw: "" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie", value: "quoted", quoted: true }, raw: "cookie=\"quoted\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie", value: "quoted with spaces", quoted: true }, raw: "cookie=\"quoted with spaces\"" }, struct { export cookie: &Cookie, export raw: string } { cookie: &Cookie { name: "cookie", value: "quoted,with,commas", quoted: true }, raw: "cookie=\"quoted,with,commas\"" }]

export function test_write_set_cookies(mutable t: &testing::T) {
    defer log::set_output(os::stderr)
    let mutable logbuf = strings::Builder {}
    log::set_output(&logbuf)
    for (i, tt) in write_set_cookies_tests {
        {
            let g = tt.cookie.string()
            let e = tt.raw
            if g != e {
                t.errorf("Test %d, expecting:\n%s\nGot:\n%s\n", i, e, g)
            }
        }
    }
    {
        let got = logbuf.string()
        let sub = "dropping domain attribute"
        if not strings::contains(got, sub) {
            t.errorf("Expected substring %q in log output. Got:\n%s", sub, got)
        }
    }
}

type HeaderOnlyResponseWriter = Header

export function (ho: HeaderOnlyResponseWriter).header() -> Header {
    return ho as Header
}

export function (ho: HeaderOnlyResponseWriter).write(_: [byte]) -> (integer, Error) {
    panic("NOIMPL")
}

export function (ho: HeaderOnlyResponseWriter).write_header(_: integer) {
    panic("NOIMPL")
}

export function test_set_cookie(mutable t: &testing::T) {
    let m = Header::new()
    set_cookie(m as HeaderOnlyResponseWriter, &Cookie { name: "cookie-1", value: "one", path: "/restricted/" })
    set_cookie(m as HeaderOnlyResponseWriter, &Cookie { name: "cookie-2", value: "two", max_age: 3600 })
    {
        let l = m["Set-Cookie"].length()
        if l != 2 {
            t.fatalf("expected %d cookies, got %d", 2, l)
        }
    }
    {
        let g = m["Set-Cookie"][0]
        let e = "cookie-1=one; Path=/restricted/"
        if g != e {
            t.errorf("cookie #1: want %q, got %q", e, g)
        }
    }
    {
        let g = m["Set-Cookie"][1]
        let e = "cookie-2=two; Max-Age=3600"
        if g != e {
            t.errorf("cookie #2: want %q, got %q", e, g)
        }
    }
}

let add_cookie_tests: [struct { export cookies: [&Cookie], export raw: string }] = [struct { export cookies: [&Cookie], export raw: string } { cookies: ([&Cookie])::with_length(0), raw: "" }, struct { export cookies: [&Cookie], export raw: string } { cookies: [&Cookie { name: "cookie-1", value: "v$1" }], raw: "cookie-1=v$1" }, struct { export cookies: [&Cookie], export raw: string } { cookies: [&Cookie { name: "cookie-1", value: "v$1" }, &Cookie { name: "cookie-2", value: "v$2" }, &Cookie { name: "cookie-3", value: "v$3" }], raw: "cookie-1=v$1; cookie-2=v$2; cookie-3=v$3" }, struct { export cookies: [&Cookie], export raw: string } { cookies: [&Cookie { name: "cookie-1", value: "quoted", quoted: true }, &Cookie { name: "cookie-2", value: "quoted with spaces", quoted: true }, &Cookie { name: "cookie-3", value: "quoted,with,commas", quoted: true }], raw: "cookie-1=\"quoted\"; cookie-2=\"quoted with spaces\"; cookie-3=\"quoted,with,commas\"" }]

export function test_add_cookie(mutable t: &testing::T) {
    for (i, tt) in add_cookie_tests {
        let (mutable req, _) = new_request("GET", "http://example.com/", nil)
        for c in tt.cookies {
            req.add_cookie(c)
        }
        {
            let g = req.header.get("Cookie")
            if g != tt.raw {
                t.errorf("Test %d:\nwant: %s\n got: %s\n", i, tt.raw, g)
            }
        }
    }
}

let read_set_cookies_tests: [struct { header: Header, cookies: [&Cookie], godebug: string }] = [struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["Cookie-1=v$1"] }, cookies: [&Cookie { name: "Cookie-1", value: "v$1", raw: "Cookie-1=v$1" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["NID=99=YsDT5i3E-CXax-; expires=Wed, 23-Nov-2011 01:05:03 GMT; path=/; domain=.google.ch; HttpOnly"] }, cookies: [&Cookie {
    name: "NID",
    value: "99=YsDT5i3E-CXax-",
    path: "/",
    domain: ".google.ch",
    http_only: true,
    expires: time::date(2011, 11, 23, 1, 5, 3, 0, time::utc),
    raw_expires: "Wed, 23-Nov-2011 01:05:03 GMT",
    raw: "NID=99=YsDT5i3E-CXax-; expires=Wed, 23-Nov-2011 01:05:03 GMT; path=/; domain=.google.ch; HttpOnly",
}] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": [".ASPXAUTH=7E3AA; expires=Wed, 07-Mar-2012 14:25:06 GMT; path=/; HttpOnly"] }, cookies: [&Cookie {
    name: ".ASPXAUTH",
    value: "7E3AA",
    path: "/",
    expires: time::date(2012, 3, 7, 14, 25, 6, 0, time::utc),
    raw_expires: "Wed, 07-Mar-2012 14:25:06 GMT",
    http_only: true,
    raw: ".ASPXAUTH=7E3AA; expires=Wed, 07-Mar-2012 14:25:06 GMT; path=/; HttpOnly",
}] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["ASP.NET_SessionId=foo; path=/; HttpOnly"] }, cookies: [&Cookie {
    name: "ASP.NET_SessionId",
    value: "foo",
    path: "/",
    http_only: true,
    raw: "ASP.NET_SessionId=foo; path=/; HttpOnly",
}] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["samesitedefault=foo; SameSite"] }, cookies: [&Cookie {
    name: "samesitedefault",
    value: "foo",
    same_site: SAME_SITE_DEFAULT_MODE,
    raw: "samesitedefault=foo; SameSite",
}] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["samesiteinvalidisdefault=foo; SameSite=invalid"] }, cookies: [&Cookie {
    name: "samesiteinvalidisdefault",
    value: "foo",
    same_site: SAME_SITE_DEFAULT_MODE,
    raw: "samesiteinvalidisdefault=foo; SameSite=invalid",
}] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["samesitelax=foo; SameSite=Lax"] }, cookies: [&Cookie { name: "samesitelax", value: "foo", same_site: SAME_SITE_LAX_MODE, raw: "samesitelax=foo; SameSite=Lax" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["samesitestrict=foo; SameSite=Strict"] }, cookies: [&Cookie {
    name: "samesitestrict",
    value: "foo",
    same_site: SAME_SITE_STRICT_MODE,
    raw: "samesitestrict=foo; SameSite=Strict",
}] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["samesitenone=foo; SameSite=None"] }, cookies: [&Cookie { name: "samesitenone", value: "foo", same_site: SAME_SITE_NONE_MODE, raw: "samesitenone=foo; SameSite=None" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-1=a z"] }, cookies: [&Cookie { name: "special-1", value: "a z", raw: "special-1=a z" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-2=\" z\""] }, cookies: [&Cookie { name: "special-2", value: " z", quoted: true, raw: "special-2=\" z\"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-3=\"a \""] }, cookies: [&Cookie { name: "special-3", value: "a ", quoted: true, raw: "special-3=\"a \"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-4=\" \""] }, cookies: [&Cookie { name: "special-4", value: " ", quoted: true, raw: "special-4=\" \"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-5=a,z"] }, cookies: [&Cookie { name: "special-5", value: "a,z", raw: "special-5=a,z" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-6=\",z\""] }, cookies: [&Cookie { name: "special-6", value: ",z", quoted: true, raw: "special-6=\",z\"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-7=a,"] }, cookies: [&Cookie { name: "special-7", value: "a,", raw: "special-7=a," }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-8=\",\""] }, cookies: [&Cookie { name: "special-8", value: ",", quoted: true, raw: "special-8=\",\"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["special-9 =\",\""] }, cookies: [&Cookie { name: "special-9", value: ",", quoted: true, raw: "special-9 =\",\"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": ["cookie=\"quoted\""] }, cookies: [&Cookie { name: "cookie", value: "quoted", quoted: true, raw: "cookie=\"quoted\"" }] }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": slices::repeat(([string]) { "a=" }, DEFAULT_COOKIE_MAX_NUM + 1) }, cookies: ([&Cookie])::with_length(0) }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": slices::repeat(([string]) { "a=" }, 10) }, cookies: ([&Cookie])::with_length(0), godebug: "httpcookiemaxnum=5" }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": strings::split(strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..], ";") }, cookies: slices::repeat(([&Cookie]) { &Cookie { name: "a", value: "", quoted: false, raw: "a=" } }, DEFAULT_COOKIE_MAX_NUM + 1), godebug: "httpcookiemaxnum=0" }, struct { header: Header, cookies: [&Cookie], godebug: string } { header: { "Set-Cookie": strings::split(strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..], ";") }, cookies: slices::repeat(([&Cookie]) { &Cookie { name: "a", value: "", quoted: false, raw: "a=" } }, DEFAULT_COOKIE_MAX_NUM + 1), godebug: fmt::sprintf("httpcookiemaxnum=%v", DEFAULT_COOKIE_MAX_NUM + 1) }]

function to_json(v: any) -> string {
    let (b, err) = json::marshal(v)
    if err != nil {
        return fmt::sprintf("%#v", v)
    }
    return b as string
}

export function test_read_set_cookies(mutable t: &testing::T) {
    for (i, tt) in read_set_cookies_tests {
        t.setenv("GODEBUG", tt.godebug)
        {
            let mutable n = 0
            while n < 2 {
                let c = read_set_cookies(tt.header)
                if not reflect::deep_equal(c, tt.cookies) {
                    t.errorf("#%d readSetCookies: have\n%s\nwant\n%s\n", i, to_json(c), to_json(tt.cookies))
                }
                n += 1
            }
        }
    }
}

let read_cookies_tests: [struct { header: Header, filter: string, cookies: [&Cookie], godebug: string }] = [
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": ["Cookie-1=v$1", "c2=v2"] }, filter: "", cookies: [&Cookie { name: "Cookie-1", value: "v$1" }, &Cookie { name: "c2", value: "v2" }] },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": ["Cookie-1=v$1", "c2=v2"] }, filter: "c2", cookies: [&Cookie { name: "c2", value: "v2" }] },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": ["Cookie-1=v$1; c2=v2"] }, filter: "", cookies: [&Cookie { name: "Cookie-1", value: "v$1" }, &Cookie { name: "c2", value: "v2" }] },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": ["Cookie-1=v$1; c2=v2"] }, filter: "c2", cookies: [&Cookie { name: "c2", value: "v2" }] },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": ["Cookie-1=\"v$1\"; c2=\"v2\""] }, filter: "", cookies: [&Cookie { name: "Cookie-1", value: "v$1", quoted: true }, &Cookie { name: "c2", value: "v2", quoted: true }] },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": ["Cookie-1=\"v$1\"; c2=v2;"] }, filter: "", cookies: [&Cookie { name: "Cookie-1", value: "v$1", quoted: true }, &Cookie { name: "c2", value: "v2" }] },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": [""] }, filter: "", cookies: ([&Cookie])::with_length(0) },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": [strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..]] }, cookies: ([&Cookie])::with_length(0) },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": slices::repeat(([string]) { "a=" }, 10) }, cookies: ([&Cookie])::with_length(0), godebug: "httpcookiemaxnum=5" },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": [strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..]] }, cookies: slices::repeat(([&Cookie]) { &Cookie { name: "a", value: "", quoted: false } }, DEFAULT_COOKIE_MAX_NUM + 1), godebug: "httpcookiemaxnum=0" },
    struct { header: Header, filter: string, cookies: [&Cookie], godebug: string } { header: { "Cookie": slices::repeat(([string]) { "a=" }, DEFAULT_COOKIE_MAX_NUM + 1) }, cookies: slices::repeat(([&Cookie]) { &Cookie { name: "a", value: "", quoted: false } }, DEFAULT_COOKIE_MAX_NUM + 1), godebug: fmt::sprintf("httpcookiemaxnum=%v", DEFAULT_COOKIE_MAX_NUM + 1) }
]

export function test_read_cookies(mutable t: &testing::T) {
    for (i, tt) in read_cookies_tests {
        t.setenv("GODEBUG", tt.godebug)
        {
            let mutable n = 0
            while n < 2 {
                let c = read_cookies(tt.header, tt.filter)
                if not reflect::deep_equal(c, tt.cookies) {
                    t.errorf("#%d readCookies:\nhave: %s\nwant: %s\n", i, to_json(c), to_json(tt.cookies))
                }
                n += 1
            }
        }
    }
}

export function test_set_cookie_double_quotes(mutable t: &testing::T) {
    let mutable res = &Response { header: Header::new() }
    res.header.add("Set-Cookie", "quoted0=none; max-age=30")
    res.header.add("Set-Cookie", "quoted1=\"cookieValue\"; max-age=31")
    res.header.add("Set-Cookie", "quoted2=cookieAV; max-age=\"32\"")
    res.header.add("Set-Cookie", "quoted3=\"both\"; max-age=\"33\"")
    let got = res.cookies()
    let want: [&Cookie] = [&Cookie { name: "quoted0", value: "none", max_age: 30 }, &Cookie { name: "quoted1", value: "cookieValue", max_age: 31 }, &Cookie { name: "quoted2", value: "cookieAV" }, &Cookie { name: "quoted3", value: "both" }]
    if got.length() != want.length() {
        t.fatalf("got %d cookies, want %d", got.length(), want.length())
    }
    for (i, w) in want {
        let g = got[i]
        if g.name != w.name or g.value != w.value or g.max_age != w.max_age {
            t.errorf("cookie #%d:\ngot  %v\nwant %v", i, g, w)
        }
    }
}

export function test_cookie_sanitize_value(mutable t: &testing::T) {
    defer log::set_output(os::stderr)
    let mutable logbuf = strings::Builder {}
    log::set_output(&logbuf)
    let tests: [struct { in: string, quoted: boolean, want: string }] = [
        struct { in: string, quoted: boolean, want: string } { in: "foo", quoted: false, want: "foo" },
        struct { in: string, quoted: boolean, want: string } { in: "foo;bar", quoted: false, want: "foobar" },
        struct { in: string, quoted: boolean, want: string } { in: "foo\\bar", quoted: false, want: "foobar" },
        struct { in: string, quoted: boolean, want: string } { in: "foo\"bar", quoted: false, want: "foobar" },
        struct { in: string, quoted: boolean, want: string } { in: "\x00\x7e\x7f\x80", quoted: false, want: "\x7e" },
        struct { in: string, quoted: boolean, want: string } { in: "withquotes", quoted: true, want: "\"withquotes\"" },
        struct { in: string, quoted: boolean, want: string } { in: "\"withquotes\"", quoted: true, want: "\"withquotes\"" },
        struct { in: string, quoted: boolean, want: string } { in: "a z", quoted: false, want: "\"a z\"" },
        struct { in: string, quoted: boolean, want: string } { in: " z", quoted: false, want: "\" z\"" },
        struct { in: string, quoted: boolean, want: string } { in: "a ", quoted: false, want: "\"a \"" },
        struct { in: string, quoted: boolean, want: string } { in: "a,z", quoted: false, want: "\"a,z\"" },
        struct { in: string, quoted: boolean, want: string } { in: ",z", quoted: false, want: "\",z\"" },
        struct { in: string, quoted: boolean, want: string } { in: "a,", quoted: false, want: "\"a,\"" },
        struct { in: string, quoted: boolean, want: string } { in: "", quoted: true, want: "\"\"" }
    ]
    for tt in tests {
        {
            let got = sanitize_cookie_value(tt.in, tt.quoted)
            if got != tt.want {
                t.errorf("sanitizeCookieValue(%q) = %q; want %q", tt.in, got, tt.want)
            }
        }
    }
    {
        let got = logbuf.string()
        let sub = "dropping invalid bytes"
        if not strings::contains(got, sub) {
            t.errorf("Expected substring %q in log output. Got:\n%s", sub, got)
        }
    }
}

export function test_cookie_sanitize_path(mutable t: &testing::T) {
    defer log::set_output(os::stderr)
    let mutable logbuf = strings::Builder {}
    log::set_output(&logbuf)
    let tests: [struct { in: string, want: string }] = [struct { in: string, want: string } { in: "/path", want: "/path" }, struct { in: string, want: string } { in: "/path with space/", want: "/path with space/" }, struct { in: string, want: string } { in: "/just;no;semicolon\x00orstuff/", want: "/justnosemicolonorstuff/" }]
    for tt in tests {
        {
            let got = sanitize_cookie_path(tt.in)
            if got != tt.want {
                t.errorf("sanitizeCookiePath(%q) = %q; want %q", tt.in, got, tt.want)
            }
        }
    }
    {
        let got = logbuf.string()
        let sub = "dropping invalid bytes"
        if not strings::contains(got, sub) {
            t.errorf("Expected substring %q in log output. Got:\n%s", sub, got)
        }
    }
}

export function test_cookie_valid(mutable t: &testing::T) {
    let tests: [struct { cookie: &Cookie, valid: boolean }] = [struct { cookie: &Cookie, valid: boolean } { cookie: nil, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "" }, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "invalid-value", value: "foo\"bar" }, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "invalid-path", path: "/foo;bar/" }, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "invalid-secure-for-partitioned", value: "foo", path: "/", secure: false, partitioned: true }, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "invalid-domain", domain: "example.com:80" }, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "invalid-expiry", value: "", expires: time::date(1600, 1, 1, 1, 1, 1, 1, time::utc) }, valid: false }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "valid-empty" }, valid: true }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "valid-expires", value: "foo", path: "/bar", domain: "example.com", expires: time::unix(0, 0) }, valid: true }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "valid-max-age", value: "foo", path: "/bar", domain: "example.com", max_age: 60 }, valid: true }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie {
        name: "valid-all-fields",
        value: "foo",
        path: "/bar",
        domain: "example.com",
        expires: time::unix(0, 0),
        max_age: 0,
    }, valid: true }, struct { cookie: &Cookie, valid: boolean } { cookie: &Cookie { name: "valid-partitioned", value: "foo", path: "/", secure: true, partitioned: true }, valid: true }]
    for tt in tests {
        let err = tt.cookie.valid()
        if err != nil and tt.valid {
            t.errorf("%#v.Valid() returned error %v; want nil", tt.cookie, err)
        }
        if err == nil and not tt.valid {
            t.errorf("%#v.Valid() returned nil; want error", tt.cookie)
        }
    }
}

export function benchmark_cookie_string(mutable b: &testing::B) {
    const WANT_COOKIE_STRING = "cookie-9=i3e01nf61b6t23bvfmplnanol3; Path=/restricted/; Domain=example.com; Expires=Tue, 10 Nov 2009 23:00:00 GMT; Max-Age=3600"
    let mutable c = &Cookie {
        name: "cookie-9",
        value: "i3e01nf61b6t23bvfmplnanol3",
        expires: time::unix(1257894000, 0),
        path: "/restricted/",
        domain: ".example.com",
        max_age: 3600,
    }
    let mutable benchmark_cookie_string: string = ""
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            benchmark_cookie_string = c.string()
            i += 1
        }
    }
    {
        let have = benchmark_cookie_string
        let want = WANT_COOKIE_STRING
        if have != want {
            b.fatalf("Have: %v Want: %v", have, want)
        }
    }
}

export function benchmark_read_set_cookies(mutable b: &testing::B) {
    let header: Header = { "Set-Cookie": ["NID=99=YsDT5i3E-CXax-; expires=Wed, 23-Nov-2011 01:05:03 GMT; path=/; domain=.google.ch; HttpOnly", ".ASPXAUTH=7E3AA; expires=Wed, 07-Mar-2012 14:25:06 GMT; path=/; HttpOnly"] }
    let want_cookies: [&Cookie] = [&Cookie {
        name: "NID",
        value: "99=YsDT5i3E-CXax-",
        path: "/",
        domain: ".google.ch",
        http_only: true,
        expires: time::date(2011, 11, 23, 1, 5, 3, 0, time::utc),
        raw_expires: "Wed, 23-Nov-2011 01:05:03 GMT",
        raw: "NID=99=YsDT5i3E-CXax-; expires=Wed, 23-Nov-2011 01:05:03 GMT; path=/; domain=.google.ch; HttpOnly",
    }, &Cookie {
        name: ".ASPXAUTH",
        value: "7E3AA",
        path: "/",
        expires: time::date(2012, 3, 7, 14, 25, 6, 0, time::utc),
        raw_expires: "Wed, 07-Mar-2012 14:25:06 GMT",
        http_only: true,
        raw: ".ASPXAUTH=7E3AA; expires=Wed, 07-Mar-2012 14:25:06 GMT; path=/; HttpOnly",
    }]
    let mutable c: [&Cookie] = nil
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            c = read_set_cookies(header)
            i += 1
        }
    }
    if not reflect::deep_equal(c, want_cookies) {
        b.fatalf("readSetCookies:\nhave: %s\nwant: %s\n", to_json(c), to_json(want_cookies))
    }
}

export function benchmark_read_cookies(mutable b: &testing::B) {
    let cookie = "de=; client_region=0; rpld1=0:hispeed.ch|20:che|21:zh|22:zurich|23:47.36|24:8.53|; rpld0=1:08|; backplane-channel=newspaper.com:1471; devicetype=0; osfam=0; rplmct=2; s_pers=%20s_vmonthnum%3D1472680800496%2526vn%253D1%7C1472680800496%3B%20s_nr%3D1471686767664-New%7C1474278767664%3B%20s_lv%3D1471686767669%7C1566294767669%3B%20s_lv_s%3DFirst%2520Visit%7C1471688567669%3B%20s_monthinvisit%3Dtrue%7C1471688567677%3B%20gvp_p5%3Dsports%253Ablog%253Aearly-lead%2520-%2520184693%2520-%252020160820%2520-%2520u-s%7C1471688567681%3B%20gvp_p51%3Dwp%2520-%2520sports%7C1471688567684%3B; s_sess=%20s_wp_ep%3Dhomepage%3B%20s._ref%3Dhttps%253A%252F%252Fwww.google.ch%252F%3B%20s_cc%3Dtrue%3B%20s_ppvl%3Dsports%25253Ablog%25253Aearly-lead%252520-%252520184693%252520-%25252020160820%252520-%252520u-lawyer%252C12%252C12%252C502%252C1231%252C502%252C1680%252C1050%252C2%252CP%3B%20s_ppv%3Dsports%25253Ablog%25253Aearly-lead%252520-%252520184693%252520-%25252020160820%252520-%252520u-s-lawyer%252C12%252C12%252C502%252C1231%252C502%252C1680%252C1050%252C2%252CP%3B%20s_dslv%3DFirst%2520Visit%3B%20s_sq%3Dwpninewspapercom%253D%252526pid%25253Dsports%2525253Ablog%2525253Aearly-lead%25252520-%25252520184693%25252520-%2525252020160820%25252520-%25252520u-s%252526pidt%25253D1%252526oid%25253Dhttps%2525253A%2525252F%2525252Fwww.newspaper.com%2525252F%2525253Fnid%2525253Dmenu_nav_homepage%252526ot%25253DA%3B"
    let header: Header = { "Cookie": [cookie] }
    let want_cookies: [&Cookie] = [
        &Cookie { name: "de", value: "" }, &Cookie { name: "client_region", value: "0" },
        &Cookie { name: "rpld1", value: "0:hispeed.ch|20:che|21:zh|22:zurich|23:47.36|24:8.53|" },
        &Cookie { name: "rpld0", value: "1:08|" },
        &Cookie { name: "backplane-channel", value: "newspaper.com:1471" },
        &Cookie { name: "devicetype", value: "0" }, &Cookie { name: "osfam", value: "0" },
        &Cookie { name: "rplmct", value: "2" },
        &Cookie { name: "s_pers", value: "%20s_vmonthnum%3D1472680800496%2526vn%253D1%7C1472680800496%3B%20s_nr%3D1471686767664-New%7C1474278767664%3B%20s_lv%3D1471686767669%7C1566294767669%3B%20s_lv_s%3DFirst%2520Visit%7C1471688567669%3B%20s_monthinvisit%3Dtrue%7C1471688567677%3B%20gvp_p5%3Dsports%253Ablog%253Aearly-lead%2520-%2520184693%2520-%252020160820%2520-%2520u-s%7C1471688567681%3B%20gvp_p51%3Dwp%2520-%2520sports%7C1471688567684%3B" },
        &Cookie { name: "s_sess", value: "%20s_wp_ep%3Dhomepage%3B%20s._ref%3Dhttps%253A%252F%252Fwww.google.ch%252F%3B%20s_cc%3Dtrue%3B%20s_ppvl%3Dsports%25253Ablog%25253Aearly-lead%252520-%252520184693%252520-%25252020160820%252520-%252520u-lawyer%252C12%252C12%252C502%252C1231%252C502%252C1680%252C1050%252C2%252CP%3B%20s_ppv%3Dsports%25253Ablog%25253Aearly-lead%252520-%252520184693%252520-%25252020160820%252520-%252520u-s-lawyer%252C12%252C12%252C502%252C1231%252C502%252C1680%252C1050%252C2%252CP%3B%20s_dslv%3DFirst%2520Visit%3B%20s_sq%3Dwpninewspapercom%253D%252526pid%25253Dsports%2525253Ablog%2525253Aearly-lead%25252520-%25252520184693%25252520-%2525252020160820%25252520-%25252520u-s%252526pidt%25253D1%252526oid%25253Dhttps%2525253A%2525252F%2525252Fwww.newspaper.com%2525252F%2525253Fnid%2525253Dmenu_nav_homepage%252526ot%25253DA%3B" }
    ]
    let mutable c: [&Cookie] = nil
    b.run("readCookies", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                c = read_cookies(header, "")
                i += 1
            }
        }
    })
    if not reflect::deep_equal(c, want_cookies) {
        b.fatalf("readCookies:\nhave: %s\nwant: %s\n", to_json(c), to_json(want_cookies))
    }
    b.run("ParseCookie", function(mutable b: &testing::B) {
        b.report_allocs()
        {
            let mutable i = 0
            while i < b.n {
                (c, _) = parse_cookie(cookie)
                i += 1
            }
        }
    })
    if not reflect::deep_equal(c, want_cookies) {
        b.fatalf("ParseCookie:\nhave: %s\nwant: %s\n", to_json(c), to_json(want_cookies))
    }
}

export function test_parse_cookie(mutable t: &testing::T) {
    let tests: [struct { line: string, cookies: [&Cookie], err: Error, godebug: string }] = [
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "Cookie-1=v$1", cookies: [&Cookie { name: "Cookie-1", value: "v$1" }] },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "Cookie-1=v$1;c2=v2", cookies: [&Cookie { name: "Cookie-1", value: "v$1" }, &Cookie { name: "c2", value: "v2" }] },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "Cookie-1=\"v$1\";c2=\"v2\"", cookies: [&Cookie { name: "Cookie-1", value: "v$1", quoted: true }, &Cookie { name: "c2", value: "v2", quoted: true }] },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "k1=", cookies: [&Cookie { name: "k1", value: "" }] },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "", err: err_blank_cookie },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "equal-not-found", err: err_equal_not_found_in_cookie },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "=v1", err: err_invalid_cookie_name },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: "k1=\\", err: err_invalid_cookie_value },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..], err: err_cookie_num_limit_exceeded },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: strings::repeat(";a=", 10)[1..], err: err_cookie_num_limit_exceeded, godebug: "httpcookiemaxnum=5" },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..], cookies: slices::repeat(([&Cookie]) { &Cookie { name: "a", value: "", quoted: false } }, DEFAULT_COOKIE_MAX_NUM + 1), godebug: "httpcookiemaxnum=0" },
        struct { line: string, cookies: [&Cookie], err: Error, godebug: string } { line: strings::repeat(";a=", DEFAULT_COOKIE_MAX_NUM + 1)[1..], cookies: slices::repeat(([&Cookie]) { &Cookie { name: "a", value: "", quoted: false } }, DEFAULT_COOKIE_MAX_NUM + 1), godebug: fmt::sprintf("httpcookiemaxnum=%v", DEFAULT_COOKIE_MAX_NUM + 1) }
    ]
    for (i, tt) in tests {
        t.setenv("GODEBUG", tt.godebug)
        let (got_cookies, got_err) = parse_cookie(tt.line)
        if not errors::is(got_err, tt.err) {
            t.errorf("#%d ParseCookie got error %v, want error %v", i, got_err, tt.err)
        }
        if not reflect::deep_equal(got_cookies, tt.cookies) {
            t.errorf("#%d ParseCookie:\ngot cookies: %s\nwant cookies: %s\n", i, to_json(got_cookies), to_json(tt.cookies))
        }
    }
}

export function test_parse_set_cookie(mutable t: &testing::T) {
    let tests: [struct { line: string, cookie: &Cookie, err: Error }] = [struct { line: string, cookie: &Cookie, err: Error } { line: "Cookie-1=v$1", cookie: &Cookie { name: "Cookie-1", value: "v$1", raw: "Cookie-1=v$1" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "NID=99=YsDT5i3E-CXax-; expires=Wed, 23-Nov-2011 01:05:03 GMT; path=/; domain=.google.ch; HttpOnly", cookie: &Cookie {
        name: "NID",
        value: "99=YsDT5i3E-CXax-",
        path: "/",
        domain: ".google.ch",
        http_only: true,
        expires: time::date(2011, 11, 23, 1, 5, 3, 0, time::utc),
        raw_expires: "Wed, 23-Nov-2011 01:05:03 GMT",
        raw: "NID=99=YsDT5i3E-CXax-; expires=Wed, 23-Nov-2011 01:05:03 GMT; path=/; domain=.google.ch; HttpOnly",
    } }, struct { line: string, cookie: &Cookie, err: Error } { line: ".ASPXAUTH=7E3AA; expires=Wed, 07-Mar-2012 14:25:06 GMT; path=/; HttpOnly", cookie: &Cookie {
        name: ".ASPXAUTH",
        value: "7E3AA",
        path: "/",
        expires: time::date(2012, 3, 7, 14, 25, 6, 0, time::utc),
        raw_expires: "Wed, 07-Mar-2012 14:25:06 GMT",
        http_only: true,
        raw: ".ASPXAUTH=7E3AA; expires=Wed, 07-Mar-2012 14:25:06 GMT; path=/; HttpOnly",
    } }, struct { line: string, cookie: &Cookie, err: Error } { line: "ASP.NET_SessionId=foo; path=/; HttpOnly", cookie: &Cookie {
        name: "ASP.NET_SessionId",
        value: "foo",
        path: "/",
        http_only: true,
        raw: "ASP.NET_SessionId=foo; path=/; HttpOnly",
    } }, struct { line: string, cookie: &Cookie, err: Error } { line: "samesitedefault=foo; SameSite", cookie: &Cookie {
        name: "samesitedefault",
        value: "foo",
        same_site: SAME_SITE_DEFAULT_MODE,
        raw: "samesitedefault=foo; SameSite",
    } }, struct { line: string, cookie: &Cookie, err: Error } { line: "samesiteinvalidisdefault=foo; SameSite=invalid", cookie: &Cookie {
        name: "samesiteinvalidisdefault",
        value: "foo",
        same_site: SAME_SITE_DEFAULT_MODE,
        raw: "samesiteinvalidisdefault=foo; SameSite=invalid",
    } }, struct { line: string, cookie: &Cookie, err: Error } { line: "samesitelax=foo; SameSite=Lax", cookie: &Cookie { name: "samesitelax", value: "foo", same_site: SAME_SITE_LAX_MODE, raw: "samesitelax=foo; SameSite=Lax" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "samesitestrict=foo; SameSite=Strict", cookie: &Cookie {
        name: "samesitestrict",
        value: "foo",
        same_site: SAME_SITE_STRICT_MODE,
        raw: "samesitestrict=foo; SameSite=Strict",
    } }, struct { line: string, cookie: &Cookie, err: Error } { line: "samesitenone=foo; SameSite=None", cookie: &Cookie { name: "samesitenone", value: "foo", same_site: SAME_SITE_NONE_MODE, raw: "samesitenone=foo; SameSite=None" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-1=a z", cookie: &Cookie { name: "special-1", value: "a z", raw: "special-1=a z" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-2=\" z\"", cookie: &Cookie { name: "special-2", value: " z", quoted: true, raw: "special-2=\" z\"" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-3=\"a \"", cookie: &Cookie { name: "special-3", value: "a ", quoted: true, raw: "special-3=\"a \"" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-4=\" \"", cookie: &Cookie { name: "special-4", value: " ", quoted: true, raw: "special-4=\" \"" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-5=a,z", cookie: &Cookie { name: "special-5", value: "a,z", raw: "special-5=a,z" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-6=\",z\"", cookie: &Cookie { name: "special-6", value: ",z", quoted: true, raw: "special-6=\",z\"" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-7=a,", cookie: &Cookie { name: "special-7", value: "a,", raw: "special-7=a," } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-8=\",\"", cookie: &Cookie { name: "special-8", value: ",", quoted: true, raw: "special-8=\",\"" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "special-9 =\",\"", cookie: &Cookie { name: "special-9", value: ",", quoted: true, raw: "special-9 =\",\"" } }, struct { line: string, cookie: &Cookie, err: Error } { line: "", err: err_blank_cookie }, struct { line: string, cookie: &Cookie, err: Error } { line: "equal-not-found", err: err_equal_not_found_in_cookie }, struct { line: string, cookie: &Cookie, err: Error } { line: "=v1", err: err_invalid_cookie_name }, struct { line: string, cookie: &Cookie, err: Error } { line: "k1=\\", err: err_invalid_cookie_value }]
    for (i, tt) in tests {
        let (got_cookie, got_err) = parse_set_cookie(tt.line)
        if not errors::is(got_err, tt.err) {
            t.errorf("#%d ParseSetCookie got error %v, want error %v", i, got_err, tt.err)
            continue
        }
        if not reflect::deep_equal(got_cookie, tt.cookie) {
            t.errorf("#%d ParseSetCookie:\ngot cookie: %s\nwant cookie: %s\n", i, to_json(got_cookie), to_json(tt.cookie))
        }
    }
}

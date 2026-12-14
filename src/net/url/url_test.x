// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/url/url_test.go
module url

import bytes
import encoding as encoding_pkg
import encoding.gob
import encoding.json
import fmt
import internal.diff
import io
import maps
import net
import reflect
import slices
import strconv
import strings
import testing

export struct URLTest {
    in: string,
    out: &URL,
    roundtrip: string,
}

let urltests: [URLTest] = [URLTest { in: "http://www.google.com", out: &URL { scheme: "http", host: "www.google.com" }, roundtrip: "" }, URLTest { in: "http://www.google.com/", out: &URL { scheme: "http", host: "www.google.com", path: "/" }, roundtrip: "" }, URLTest { in: "http://www.google.com/file%20one%26two", out: &URL { scheme: "http", host: "www.google.com", path: "/file one&two", raw_path: "/file%20one%26two" }, roundtrip: "" }, URLTest { in: "http://www.google.com/#file%20one%26two", out: &URL { scheme: "http", host: "www.google.com", path: "/", fragment: "file one&two", raw_fragment: "file%20one%26two" }, roundtrip: "" }, URLTest { in: "ftp://webmaster@www.google.com/", out: &URL { scheme: "ftp", user: user("webmaster"), host: "www.google.com", path: "/" }, roundtrip: "" }, URLTest { in: "ftp://john%20doe@www.google.com/", out: &URL { scheme: "ftp", user: user("john doe"), host: "www.google.com", path: "/" }, roundtrip: "ftp://john%20doe@www.google.com/" }, URLTest { in: "http://www.google.com/?", out: &URL { scheme: "http", host: "www.google.com", path: "/", force_query: true }, roundtrip: "" }, URLTest { in: "http://www.google.com/?foo=bar?", out: &URL { scheme: "http", host: "www.google.com", path: "/", raw_query: "foo=bar?" }, roundtrip: "" }, URLTest { in: "http://www.google.com/?q=go+language", out: &URL { scheme: "http", host: "www.google.com", path: "/", raw_query: "q=go+language" }, roundtrip: "" }, URLTest { in: "http://www.google.com/?q=go%20language", out: &URL { scheme: "http", host: "www.google.com", path: "/", raw_query: "q=go%20language" }, roundtrip: "" }, URLTest { in: "http://www.google.com/a%20b?q=c+d", out: &URL { scheme: "http", host: "www.google.com", path: "/a b", raw_query: "q=c+d" }, roundtrip: "" }, URLTest { in: "http:www.google.com/?q=go+language", out: &URL { scheme: "http", opaque: "www.google.com/", raw_query: "q=go+language" }, roundtrip: "http:www.google.com/?q=go+language" }, URLTest { in: "http:%2f%2fwww.google.com/?q=go+language", out: &URL { scheme: "http", opaque: "%2f%2fwww.google.com/", raw_query: "q=go+language" }, roundtrip: "http:%2f%2fwww.google.com/?q=go+language" }, URLTest { in: "mailto:/webmaster@golang.org", out: &URL { scheme: "mailto", path: "/webmaster@golang.org", omit_host: true }, roundtrip: "" }, URLTest { in: "mailto:webmaster@golang.org", out: &URL { scheme: "mailto", opaque: "webmaster@golang.org" }, roundtrip: "" }, URLTest { in: "/foo?query=http://bad", out: &URL { path: "/foo", raw_query: "query=http://bad" }, roundtrip: "" }, URLTest { in: "//foo", out: &URL { host: "foo" }, roundtrip: "" }, URLTest { in: "//user@foo/path?a=b", out: &URL { user: user("user"), host: "foo", path: "/path", raw_query: "a=b" }, roundtrip: "" }, URLTest { in: "///threeslashes", out: &URL { path: "///threeslashes" }, roundtrip: "" }, URLTest { in: "http://user:password@google.com", out: &URL { scheme: "http", user: user_password("user", "password"), host: "google.com" }, roundtrip: "http://user:password@google.com" }, URLTest { in: "http://j@ne:password@google.com", out: &URL { scheme: "http", user: user_password("j@ne", "password"), host: "google.com" }, roundtrip: "http://j%40ne:password@google.com" }, URLTest { in: "http://jane:p@ssword@google.com", out: &URL { scheme: "http", user: user_password("jane", "p@ssword"), host: "google.com" }, roundtrip: "http://jane:p%40ssword@google.com" }, URLTest { in: "http://j@ne:password@google.com/p@th?q=@go", out: &URL { scheme: "http", user: user_password("j@ne", "password"), host: "google.com", path: "/p@th", raw_query: "q=@go" }, roundtrip: "http://j%40ne:password@google.com/p@th?q=@go" }, URLTest { in: "http://www.google.com/?q=go+language#foo", out: &URL { scheme: "http", host: "www.google.com", path: "/", raw_query: "q=go+language", fragment: "foo" }, roundtrip: "" }, URLTest { in: "http://www.google.com/?q=go+language#foo&bar", out: &URL { scheme: "http", host: "www.google.com", path: "/", raw_query: "q=go+language", fragment: "foo&bar" }, roundtrip: "http://www.google.com/?q=go+language#foo&bar" }, URLTest { in: "http://www.google.com/?q=go+language#foo%26bar", out: &URL {
    scheme: "http",
    host: "www.google.com",
    path: "/",
    raw_query: "q=go+language",
    fragment: "foo&bar",
    raw_fragment: "foo%26bar",
}, roundtrip: "http://www.google.com/?q=go+language#foo%26bar" }, URLTest { in: "file:///home/adg/rabbits", out: &URL { scheme: "file", host: "", path: "/home/adg/rabbits" }, roundtrip: "file:///home/adg/rabbits" }, URLTest { in: "file:///C:/FooBar/Baz.txt", out: &URL { scheme: "file", host: "", path: "/C:/FooBar/Baz.txt" }, roundtrip: "file:///C:/FooBar/Baz.txt" }, URLTest { in: "MaIlTo:webmaster@golang.org", out: &URL { scheme: "mailto", opaque: "webmaster@golang.org" }, roundtrip: "mailto:webmaster@golang.org" }, URLTest { in: "a/b/c", out: &URL { path: "a/b/c" }, roundtrip: "a/b/c" }, URLTest { in: "http://%3Fam:pa%3Fsword@google.com", out: &URL { scheme: "http", user: user_password("?am", "pa?sword"), host: "google.com" }, roundtrip: "" }, URLTest { in: "http://192.168.0.1/", out: &URL { scheme: "http", host: "192.168.0.1", path: "/" }, roundtrip: "" }, URLTest { in: "http://192.168.0.1:8080/", out: &URL { scheme: "http", host: "192.168.0.1:8080", path: "/" }, roundtrip: "" }, URLTest { in: "http://[fe80::1]/", out: &URL { scheme: "http", host: "[fe80::1]", path: "/" }, roundtrip: "" }, URLTest { in: "http://[fe80::1]:8080/", out: &URL { scheme: "http", host: "[fe80::1]:8080", path: "/" }, roundtrip: "" }, URLTest { in: "https://[2001:db8::1]:8443/test/path", out: &URL { scheme: "https", host: "[2001:db8::1]:8443", path: "/test/path" }, roundtrip: "" }, URLTest { in: "http://[fe80::1%25en0]/", out: &URL { scheme: "http", host: "[fe80::1%en0]", path: "/" }, roundtrip: "" }, URLTest { in: "http://[fe80::1%25en0]:8080/", out: &URL { scheme: "http", host: "[fe80::1%en0]:8080", path: "/" }, roundtrip: "" }, URLTest { in: "http://[fe80::1%25%65%6e%301-._~]/", out: &URL { scheme: "http", host: "[fe80::1%en01-._~]", path: "/" }, roundtrip: "http://[fe80::1%25en01-._~]/" }, URLTest { in: "http://[fe80::1%25%65%6e%301-._~]:8080/", out: &URL { scheme: "http", host: "[fe80::1%en01-._~]:8080", path: "/" }, roundtrip: "http://[fe80::1%25en01-._~]:8080/" }, URLTest { in: "http://rest.rsc.io/foo%2fbar/baz%2Fquux?alt=media", out: &URL {
    scheme: "http",
    host: "rest.rsc.io",
    path: "/foo/bar/baz/quux",
    raw_path: "/foo%2fbar/baz%2Fquux",
    raw_query: "alt=media",
}, roundtrip: "" }, URLTest { in: "mysql://a,b,c/bar", out: &URL { scheme: "mysql", host: "a,b,c", path: "/bar" }, roundtrip: "" }, URLTest { in: "scheme://!$&'()*+,;=hello!:1/path", out: &URL { scheme: "scheme", host: "!$&'()*+,;=hello!:1", path: "/path" }, roundtrip: "" }, URLTest { in: "http://host/!$&'()*+,;=:@[hello]", out: &URL { scheme: "http", host: "host", path: "/!$&'()*+,;=:@[hello]", raw_path: "/!$&'()*+,;=:@[hello]" }, roundtrip: "" }, URLTest { in: "http://example.com/oid/[order_id]", out: &URL { scheme: "http", host: "example.com", path: "/oid/[order_id]", raw_path: "/oid/[order_id]" }, roundtrip: "" }, URLTest { in: "http://192.168.0.2:8080/foo", out: &URL { scheme: "http", host: "192.168.0.2:8080", path: "/foo" }, roundtrip: "" }, URLTest { in: "http://192.168.0.2:/foo", out: &URL { scheme: "http", host: "192.168.0.2:", path: "/foo" }, roundtrip: "" }, URLTest { in: "http://[2b01:e34:ef40:7730:8e70:5aff:fefe:edac]:8080/foo", out: &URL { scheme: "http", host: "[2b01:e34:ef40:7730:8e70:5aff:fefe:edac]:8080", path: "/foo" }, roundtrip: "" }, URLTest { in: "http://[2b01:e34:ef40:7730:8e70:5aff:fefe:edac]:/foo", out: &URL { scheme: "http", host: "[2b01:e34:ef40:7730:8e70:5aff:fefe:edac]:", path: "/foo" }, roundtrip: "" }, URLTest { in: "http://hello.世界.com/foo", out: &URL { scheme: "http", host: "hello.世界.com", path: "/foo" }, roundtrip: "http://hello.%E4%B8%96%E7%95%8C.com/foo" }, URLTest { in: "http://hello.%e4%b8%96%e7%95%8c.com/foo", out: &URL { scheme: "http", host: "hello.世界.com", path: "/foo" }, roundtrip: "http://hello.%E4%B8%96%E7%95%8C.com/foo" }, URLTest { in: "http://hello.%E4%B8%96%E7%95%8C.com/foo", out: &URL { scheme: "http", host: "hello.世界.com", path: "/foo" }, roundtrip: "" }, URLTest { in: "http://example.com//foo", out: &URL { scheme: "http", host: "example.com", path: "//foo" }, roundtrip: "" }, URLTest { in: "myscheme://authority<\"hi\">/foo", out: &URL { scheme: "myscheme", host: "authority<\"hi\">", path: "/foo" }, roundtrip: "" }, URLTest { in: "tcp://[2020::2020:20:2020:2020%25Windows%20Loves%20Spaces]:2020", out: &URL { scheme: "tcp", host: "[2020::2020:20:2020:2020%Windows Loves Spaces]:2020" }, roundtrip: "" }, URLTest { in: "magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335aa7c1367a88a&dn", out: &URL { scheme: "magnet", host: "", path: "", raw_query: "xt=urn:btih:c12fe1c06bba254a9dc9f519b335aa7c1367a88a&dn" }, roundtrip: "magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335aa7c1367a88a&dn" }, URLTest { in: "mailto:?subject=hi", out: &URL { scheme: "mailto", host: "", path: "", raw_query: "subject=hi" }, roundtrip: "mailto:?subject=hi" }, URLTest { in: "postgres://host1:1,host2:2,host3:3", out: &URL { scheme: "postgres", host: "host1:1,host2:2,host3:3", path: "" }, roundtrip: "postgres://host1:1,host2:2,host3:3" }, URLTest { in: "postgresql://host1:1,host2:2,host3:3", out: &URL { scheme: "postgresql", host: "host1:1,host2:2,host3:3", path: "" }, roundtrip: "postgresql://host1:1,host2:2,host3:3" }, URLTest { in: "mongodb://user:password@host1:1,host2:2,host3:3", out: &URL { scheme: "mongodb", user: user_password("user", "password"), host: "host1:1,host2:2,host3:3", path: "" }, roundtrip: "" }, URLTest { in: "mongodb+srv://user:password@host1:1,host2:2,host3:3", out: &URL { scheme: "mongodb+srv", user: user_password("user", "password"), host: "host1:1,host2:2,host3:3", path: "" }, roundtrip: "" }, URLTest { in: "", out: &URL { scheme: "http", omit_host: true, path: "//host/path" }, roundtrip: "http:%2F/host/path" }]

// more useful string for debugging than fmt's struct printer
function ufmt(mutable u: &URL) -> string {
    let mutable user: any = nil
    let mutable pass: any = nil
    if u.user != nil {
        user = u.user.username()
        {
            let (p, ok) = u.user.password()
            if ok {
                pass = p
            }
        }
    }
    return fmt::sprintf("opaque=%q, scheme=%q, user=%#v, pass=%#v, host=%q, path=%q, rawpath=%q, rawq=%q, frag=%q, rawfrag=%q, forcequery=%v, omithost=%t", u.opaque, u.scheme, user, pass, u.host, u.path, u.raw_path, u.raw_query, u.fragment, u.raw_fragment, u.force_query, u.omit_host)
}

export function benchmark_string(mutable b: &testing::B) {
    b.stop_timer()
    b.report_allocs()
    for tt in urltests {
        if tt.in == "" {
            continue
        }
        let (mutable u, err) = parse(tt.in)
        if err != nil {
            b.common.errorf("Parse(%q) returned error %s", tt.in, err)
            continue
        }
        if tt.roundtrip == "" {
            continue
        }
        b.start_timer()
        let mutable g: string = ""
        {
            let mutable i = 0
            while i < b.n {
                g = u.string()
                i += 1
            }
        }
        b.stop_timer()
        {
            let w = tt.roundtrip
            if b.n > 0 and g != w {
                b.common.errorf("Parse(%q).String() == %q, want %q", tt.in, g, w)
            }
        }
    }
}

export function test_parse(mutable t: &testing::T) {
    for tt in urltests {
        if tt.in == "" {
            continue
        }
        let (u, err) = parse(tt.in)
        if err != nil {
            t.common.errorf("Parse(%q) returned error %v", tt.in, err)
            continue
        }
        if not reflect::deep_equal(u, tt.out) {
            t.common.errorf("Parse(%q):\n\tgot  %v\n\twant %v\n", tt.in, ufmt(u), ufmt(tt.out))
        }
    }
}

const PATH_THAT_LOOKS_SCHEME_RELATIVE = "//not.a.user@not.a.host/just/a/path"

let parse_request_url_tests: [struct { url: string, expected_valid: boolean }] = [
    struct { url: string, expected_valid: boolean } { url: "http://foo.com", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://foo.com/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://foo.com/path", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: PATH_THAT_LOOKS_SCHEME_RELATIVE, expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "//not.a.user@%66%6f%6f.com/just/a/path/also", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "*", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://192.168.0.1/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://192.168.0.1:8080/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1]/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1]:8080/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1%25en0]/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1%25en0]:8080/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1%25%65%6e%301-._~]/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1%25%65%6e%301-._~]:8080/", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "foo.html", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "../dir/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: " http://foo.com", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://192.168.0.%31/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://192.168.0.%31:8080/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::%31]/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::%31]:8080/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::%31%25en0]/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::%31%25en0]:8080/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1%en0]/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "http://[fe80::1%en0]:8080/", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[1:2:3:4:5:6:7:8]", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[2001:db8::a:b:c:d]", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[fe80::1%25eth0]", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[fe80::abc:def%254]", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[2001:db8::1]/path", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[fe80::1%25eth0]/path?query=1", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[::ffff:192.0.2.1]", expected_valid: true },
    struct { url: string, expected_valid: boolean } { url: "https://[:1] ", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[1:2:3:4:5:6:7:8:9]", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[1::1::1]", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[1:2:3:]", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[ffff::127.0.0.4000]", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[0:0::test.com]:80", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[2001:db8::test.com]", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://[test.com]", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://1:2:3:4:5:6:7:8", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://1:2:3:4:5:6:7:8:80", expected_valid: false },
    struct { url: string, expected_valid: boolean } { url: "https://example.com:80:", expected_valid: false }
]

export function test_parse_request_uri(mutable t: &testing::T) {
    for test in parse_request_url_tests {
        let (_, err) = parse_request_uri(test.url)
        if test.expected_valid and err != nil {
            t.common.errorf("ParseRequestURI(%q) gave err %v; want no error", test.url, err)
        } else if not test.expected_valid and err == nil {
            t.common.errorf("ParseRequestURI(%q) gave nil error; want some error", test.url)
        }
    }
    let (url, err) = parse_request_uri(PATH_THAT_LOOKS_SCHEME_RELATIVE)
    if err != nil {
        t.common.fatalf("Unexpected error %v", err)
    }
    if url.path != PATH_THAT_LOOKS_SCHEME_RELATIVE {
        t.common.errorf("ParseRequestURI path:\ngot  %q\nwant %q", url.path, PATH_THAT_LOOKS_SCHEME_RELATIVE)
    }
}

let string_url_tests: [struct { url: URL, want: string }] = [struct { url: URL, want: string } { url: URL { scheme: "http", host: "www.google.com", path: "search" }, want: "http://www.google.com/search" }, struct { url: URL, want: string } { url: URL { path: "this:that" }, want: "./this:that" }, struct { url: URL, want: string } { url: URL { path: "here/this:that" }, want: "here/this:that" }, struct { url: URL, want: string } { url: URL { scheme: "http", host: "www.google.com", path: "this:that" }, want: "http://www.google.com/this:that" }]

export function test_url_string(mutable t: &testing::T) {
    for tt in urltests {
        let mutable u = tt.out
        if tt.in != "" {
            let mutable err: Error = nil
            (u, err) = parse(tt.in)
            if err != nil {
                t.common.errorf("Parse(%q) returned error %s", tt.in, err)
                continue
            }
        }
        let mutable expected = tt.in
        if tt.roundtrip != "" {
            expected = tt.roundtrip
        }
        let s = u.string()
        if s != expected {
            t.common.errorf("Parse(%q).String() == %q (expected %q)", tt.in, s, expected)
        }
    }
    for tt in string_url_tests {
        {
            let got = tt.url.string()
            if got != tt.want {
                t.common.errorf("%+v.String() = %q; want %q", tt.url, got, tt.want)
            }
        }
    }
}

export function test_url_redacted(mutable t: &testing::T) {
    let cases: [struct { name: string, url: &URL, want: string }] = [
        struct { name: string, url: &URL, want: string } { name: "non-blank Password", url: &URL { scheme: "http", host: "host.tld", path: "this:that", user: user_password("user", "password") }, want: "http://user:xxxxx@host.tld/this:that" },
        struct { name: string, url: &URL, want: string } { name: "blank Password", url: &URL { scheme: "http", host: "host.tld", path: "this:that", user: user("user") }, want: "http://user@host.tld/this:that" },
        struct { name: string, url: &URL, want: string } { name: "nil User", url: &URL { scheme: "http", host: "host.tld", path: "this:that", user: user_password("", "password") }, want: "http://:xxxxx@host.tld/this:that" },
        struct { name: string, url: &URL, want: string } { name: "blank Username, blank Password", url: &URL { scheme: "http", host: "host.tld", path: "this:that" }, want: "http://host.tld/this:that" },
        struct { name: string, url: &URL, want: string } { name: "empty URL", url: &URL {}, want: "" },
        struct { name: string, url: &URL, want: string } { name: "nil URL", url: nil, want: "" }
    ]
    for tt in cases {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let g = tt.url.redacted()
                let w = tt.want
                if g != w {
                    t.common.fatalf("got: %q\nwant: %q", g, w)
                }
            }
        })
    }
}

export struct EscapeTest {
    in: string,
    out: string,
    err: Error,
}

let unescape_tests: [EscapeTest] = [
    EscapeTest { in: "", out: "", err: nil }, EscapeTest { in: "abc", out: "abc", err: nil },
    EscapeTest { in: "1%41", out: "1A", err: nil },
    EscapeTest { in: "1%41%42%43", out: "1ABC", err: nil },
    EscapeTest { in: "%4a", out: "J", err: nil }, EscapeTest { in: "%6F", out: "o", err: nil },
    EscapeTest { in: "%", out: "", err: "%" as EscapeError },
    EscapeTest { in: "%a", out: "", err: "%a" as EscapeError },
    EscapeTest { in: "%1", out: "", err: "%1" as EscapeError },
    EscapeTest { in: "123%45%6", out: "", err: "%6" as EscapeError },
    EscapeTest { in: "%zzzzz", out: "", err: "%zz" as EscapeError },
    EscapeTest { in: "a+b", out: "a b", err: nil },
    EscapeTest { in: "a%20b", out: "a b", err: nil }
]

export function test_unescape(mutable t: &testing::T) {
    for tt in unescape_tests {
        let (mutable actual, mutable err) = query_unescape(tt.in)
        if actual != tt.out or (err != nil) != (tt.err != nil) {
            t.common.errorf("QueryUnescape(%q) = %q, %s; want %q, %s", tt.in, actual, err, tt.out, tt.err)
        }
        let mutable in = tt.in
        let mutable out = tt.out
        if strings::contains(tt.in, "+") {
            in = strings::replace_all(tt.in, "+", "%20")
            let (actual, err) = path_unescape(in)
            if actual != tt.out or (err != nil) != (tt.err != nil) {
                t.common.errorf("PathUnescape(%q) = %q, %s; want %q, %s", in, actual, err, tt.out, tt.err)
            }
            if tt.err == nil {
                let (s, err) = query_unescape(strings::replace_all(tt.in, "+", "XXX"))
                if err != nil {
                    continue
                }
                in = tt.in
                out = strings::replace_all(s, "XXX", "+")
            }
        }
        (actual, err) = path_unescape(in)
        if actual != out or (err != nil) != (tt.err != nil) {
            t.common.errorf("PathUnescape(%q) = %q, %s; want %q, %s", in, actual, err, out, tt.err)
        }
    }
}

let query_escape_tests: [EscapeTest] = [
    EscapeTest { in: "", out: "", err: nil }, EscapeTest { in: "abc", out: "abc", err: nil },
    EscapeTest { in: "one two", out: "one+two", err: nil },
    EscapeTest { in: "10%", out: "10%25", err: nil },
    EscapeTest { in: " ?&=#+%!<>#\"{}|\\^[]`☺\t:/@$'()*,;", out: "+%3F%26%3D%23%2B%25%21%3C%3E%23%22%7B%7D%7C%5C%5E%5B%5D%60%E2%98%BA%09%3A%2F%40%24%27%28%29%2A%2C%3B", err: nil }
]

export function test_query_escape(mutable t: &testing::T) {
    for tt in query_escape_tests {
        let actual = query_escape(tt.in)
        if tt.out != actual {
            t.common.errorf("QueryEscape(%q) = %q, want %q", tt.in, actual, tt.out)
        }
        let (roundtrip, err) = query_unescape(actual)
        if roundtrip != tt.in or err != nil {
            t.common.errorf("QueryUnescape(%q) = %q, %s; want %q, %s", actual, roundtrip, err, tt.in, "[no error]")
        }
    }
}

let path_escape_tests: [EscapeTest] = [
    EscapeTest { in: "", out: "", err: nil }, EscapeTest { in: "abc", out: "abc", err: nil },
    EscapeTest { in: "abc+def", out: "abc+def", err: nil },
    EscapeTest { in: "a/b", out: "a%2Fb", err: nil },
    EscapeTest { in: "one two", out: "one%20two", err: nil },
    EscapeTest { in: "10%", out: "10%25", err: nil },
    EscapeTest { in: " ?&=#+%!<>#\"{}|\\^[]`☺\t:/@$'()*,;", out: "%20%3F&=%23+%25%21%3C%3E%23%22%7B%7D%7C%5C%5E%5B%5D%60%E2%98%BA%09:%2F@$%27%28%29%2A%2C%3B", err: nil }
]

export function test_path_escape(mutable t: &testing::T) {
    for tt in path_escape_tests {
        let actual = path_escape(tt.in)
        if tt.out != actual {
            t.common.errorf("PathEscape(%q) = %q, want %q", tt.in, actual, tt.out)
        }
        let (roundtrip, err) = path_unescape(actual)
        if roundtrip != tt.in or err != nil {
            t.common.errorf("PathUnescape(%q) = %q, %s; want %q, %s", actual, roundtrip, err, tt.in, "[no error]")
        }
    }
}

export struct EncodeQueryTest {
    m: Values,
    expected: string,
}

let encode_query_tests: [EncodeQueryTest] = [EncodeQueryTest { m: nil, expected: "" }, EncodeQueryTest { m: Values::new(), expected: "" }, EncodeQueryTest { m: { "q": ["puppies"], "oe": ["utf8"] }, expected: "oe=utf8&q=puppies" }, EncodeQueryTest { m: { "q": ["dogs", "&", "7"] }, expected: "q=dogs&q=%26&q=7" }, EncodeQueryTest { m: { "a": ["a1", "a2", "a3"], "b": ["b1", "b2", "b3"], "c": ["c1", "c2", "c3"] }, expected: "a=a1&a=a2&a=a3&b=b1&b=b2&b=b3&c=c1&c=c2&c=c3" }, EncodeQueryTest { m: {
    "a": ["a"],
    "b": ["b"],
    "c": ["c"],
    "d": ["d"],
    "e": ["e"],
    "f": ["f"],
    "g": ["g"],
    "h": ["h"],
    "i": ["i"],
}, expected: "a=a&b=b&c=c&d=d&e=e&f=f&g=g&h=h&i=i" }]

export function test_encode_query(mutable t: &testing::T) {
    for tt in encode_query_tests {
        {
            let q = tt.m.encode()
            if q != tt.expected {
                t.common.errorf("EncodeQuery(%+v) = %q, want %q", tt.m, q, tt.expected)
            }
        }
    }
}

export function benchmark_encode_query(mutable b: &testing::B) {
    for tt in encode_query_tests {
        b.run(tt.expected, function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                tt.m.encode()
            }
        })
    }
}

let resolve_path_tests: [struct { base: string, ref: string, expected: string }] = [
    struct { base: string, ref: string, expected: string } { base: "a/b", ref: ".", expected: "/a/" },
    struct { base: string, ref: string, expected: string } { base: "a/b", ref: "c", expected: "/a/c" },
    struct { base: string, ref: string, expected: string } { base: "a/b", ref: "..", expected: "/" },
    struct { base: string, ref: string, expected: string } { base: "a/", ref: "..", expected: "/" },
    struct { base: string, ref: string, expected: string } { base: "a/", ref: "../..", expected: "/" },
    struct { base: string, ref: string, expected: string } { base: "a/b/c", ref: "..", expected: "/a/" },
    struct { base: string, ref: string, expected: string } { base: "a/b/c", ref: "../d", expected: "/a/d" },
    struct { base: string, ref: string, expected: string } { base: "a/b/c", ref: ".././d", expected: "/a/d" },
    struct { base: string, ref: string, expected: string } { base: "a/b", ref: "./..", expected: "/" },
    struct { base: string, ref: string, expected: string } { base: "a/./b", ref: ".", expected: "/a/" },
    struct { base: string, ref: string, expected: string } { base: "a/../", ref: ".", expected: "/" },
    struct { base: string, ref: string, expected: string } { base: "a/.././b", ref: "c", expected: "/c" }
]

export function test_resolve_path(mutable t: &testing::T) {
    for test in resolve_path_tests {
        let got = resolve_path(test.base, test.ref)
        if got != test.expected {
            t.common.errorf("For %q + %q got %q; expected %q", test.base, test.ref, got, test.expected)
        }
    }
}

export function benchmark_resolve_path(mutable b: &testing::B) {
    b.run("Simple", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                resolve_path("a/b/c", ".././d")
                i += 1
            }
        }
    })
    b.run("Deep", function(mutable b: &testing::B) {
        let base = strings::repeat("a/", 100) + "b"
        let ref = "c"
        b.reset_timer()
        while b.loop() {
            resolve_path(base, ref)
        }
    })
    b.run("Backtrack", function(mutable b: &testing::B) {
        let base = strings::repeat("a/", 100) + "b"
        let ref = strings::repeat("../", 50) + "c"
        b.reset_timer()
        while b.loop() {
            resolve_path(base, ref)
        }
    })
}

let resolve_reference_tests: [struct { base: string, rel: string, expected: string }] = [
    struct { base: string, rel: string, expected: string } { base: "http://foo.com?a=b", rel: "https://bar.com/", expected: "https://bar.com/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/", rel: "https://bar.com/?a=b", expected: "https://bar.com/?a=b" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/", rel: "https://bar.com/?", expected: "https://bar.com/?" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: "mailto:foo@example.com", expected: "mailto:foo@example.com" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: "/baz", expected: "http://foo.com/baz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar?a=b#f", rel: "/baz", expected: "http://foo.com/baz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar?a=b", rel: "/baz?", expected: "http://foo.com/baz?" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar?a=b", rel: "/baz?c=d", expected: "http://foo.com/baz?c=d" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: "http://foo.com//baz", expected: "http://foo.com//baz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: "http://foo.com///baz/quux", expected: "http://foo.com///baz/quux" },
    struct { base: string, rel: string, expected: string } { base: "https://foo.com/bar?a=b", rel: "//bar.com/quux", expected: "https://bar.com/quux" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com", rel: ".", expected: "http://foo.com/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: ".", expected: "http://foo.com/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/", rel: ".", expected: "http://foo.com/bar/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com", rel: "bar", expected: "http://foo.com/bar" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/", rel: "bar", expected: "http://foo.com/bar" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux", expected: "http://foo.com/bar/quux" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz/", rel: "quux", expected: "http://foo.com/bar/baz/quux" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "../quux", expected: "http://foo.com/quux" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "../../../../../quux", expected: "http://foo.com/quux" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: "..", expected: "http://foo.com/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "./..", expected: "http://foo.com/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/dotdot/../tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/../tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/.././tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/./../tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/dotdot/././../../tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/dotdot/./.././../tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/dotdot/dotdot/./../../.././././tail", expected: "http://foo.com/bar/quux/tail" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar/baz", rel: "quux/./dotdot/../dotdot/../dot/./tail/..", expected: "http://foo.com/bar/quux/dot/" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/dot/./dotdot/../foo/bar", rel: "../baz", expected: "http://foo.com/dot/baz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: "...", expected: "http://foo.com/..." },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/bar", rel: ".#frag", expected: "http://foo.com/#frag" },
    struct { base: string, rel: string, expected: string } { base: "http://example.org/", rel: "#!$&%27()*+,;=", expected: "http://example.org/#!$&%27()*+,;=" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/foo%2fbar/", rel: "../baz", expected: "http://foo.com/baz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/1/2%2f/3%2f4/5", rel: "../../a/b/c", expected: "http://foo.com/1/a/b/c" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/1/2/3", rel: "./a%2f../../b/..%2fc", expected: "http://foo.com/1/2/b/..%2fc" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/1/2%2f/3%2f4/5", rel: "./a%2f../b/../c", expected: "http://foo.com/1/2%2f/3%2f4/a%2f../c" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/foo%20bar/", rel: "../baz", expected: "http://foo.com/baz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/foo", rel: "../bar%2fbaz", expected: "http://foo.com/bar%2fbaz" },
    struct { base: string, rel: string, expected: string } { base: "http://foo.com/foo%2dbar/", rel: "./baz-quux", expected: "http://foo.com/foo%2dbar/baz-quux" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g:h", expected: "g:h" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g", expected: "http://a/b/c/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "./g", expected: "http://a/b/c/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g/", expected: "http://a/b/c/g/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "/g", expected: "http://a/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "//g", expected: "http://g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "?y", expected: "http://a/b/c/d;p?y" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g?y", expected: "http://a/b/c/g?y" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "#s", expected: "http://a/b/c/d;p?q#s" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g#s", expected: "http://a/b/c/g#s" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g?y#s", expected: "http://a/b/c/g?y#s" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: ";x", expected: "http://a/b/c/;x" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g;x", expected: "http://a/b/c/g;x" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g;x?y#s", expected: "http://a/b/c/g;x?y#s" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "", expected: "http://a/b/c/d;p?q" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: ".", expected: "http://a/b/c/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "./", expected: "http://a/b/c/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "..", expected: "http://a/b/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../", expected: "http://a/b/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../g", expected: "http://a/b/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../..", expected: "http://a/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../../", expected: "http://a/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../../g", expected: "http://a/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../../../g", expected: "http://a/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "../../../../g", expected: "http://a/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "/./g", expected: "http://a/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "/../g", expected: "http://a/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g.", expected: "http://a/b/c/g." },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: ".g", expected: "http://a/b/c/.g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g..", expected: "http://a/b/c/g.." },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "..g", expected: "http://a/b/c/..g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "./../g", expected: "http://a/b/g" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "./g/.", expected: "http://a/b/c/g/" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g/./h", expected: "http://a/b/c/g/h" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g/../h", expected: "http://a/b/c/h" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g;x=1/./y", expected: "http://a/b/c/g;x=1/y" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g;x=1/../y", expected: "http://a/b/c/y" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g?y/./x", expected: "http://a/b/c/g?y/./x" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g?y/../x", expected: "http://a/b/c/g?y/../x" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g#s/./x", expected: "http://a/b/c/g#s/./x" },
    struct { base: string, rel: string, expected: string } { base: "http://a/b/c/d;p?q", rel: "g#s/../x", expected: "http://a/b/c/g#s/../x" },
    struct { base: string, rel: string, expected: string } { base: "https://a/b/c/d;p?q", rel: "//g?q", expected: "https://g?q" },
    struct { base: string, rel: string, expected: string } { base: "https://a/b/c/d;p?q", rel: "//g#s", expected: "https://g#s" },
    struct { base: string, rel: string, expected: string } { base: "https://a/b/c/d;p?q", rel: "//g/d/e/f?y#s", expected: "https://g/d/e/f?y#s" },
    struct { base: string, rel: string, expected: string } { base: "https://a/b/c/d;p#s", rel: "?y", expected: "https://a/b/c/d;p?y" },
    struct { base: string, rel: string, expected: string } { base: "https://a/b/c/d;p?q#s", rel: "?y", expected: "https://a/b/c/d;p?y" },
    struct { base: string, rel: string, expected: string } { base: "https://a/b/c/d;p?q#s", rel: "?", expected: "https://a/b/c/d;p?" },
    struct { base: string, rel: string, expected: string } { base: "https://foo.com/bar?a=b", rel: "http:opaque", expected: "http:opaque" },
    struct { base: string, rel: string, expected: string } { base: "http:opaque?x=y#zzz", rel: "https:/foo?a=b#frag", expected: "https:/foo?a=b#frag" },
    struct { base: string, rel: string, expected: string } { base: "http:opaque?x=y#zzz", rel: "https:foo:bar", expected: "https:foo:bar" },
    struct { base: string, rel: string, expected: string } { base: "http:opaque?x=y#zzz", rel: "https:bar/baz?a=b#frag", expected: "https:bar/baz?a=b#frag" },
    struct { base: string, rel: string, expected: string } { base: "http:opaque?x=y#zzz", rel: "https://user@host:1234?a=b#frag", expected: "https://user@host:1234?a=b#frag" },
    struct { base: string, rel: string, expected: string } { base: "http:opaque?x=y#zzz", rel: "?a=b#frag", expected: "http:opaque?a=b#frag" }
]

export function test_resolve_reference(mutable t: &testing::T) {
    let must_parse = function(url: string) -> &URL {
        let (u, err) = parse(url)
        if err != nil {
            t.common.fatalf("Parse(%q) got err %v", url, err)
        }
        return u
    }
    let opaque = &URL { scheme: "scheme", opaque: "opaque" }
    for test in resolve_reference_tests {
        let mutable base = must_parse(test.base)
        let rel = must_parse(test.rel)
        let mutable url = base.resolve_reference(rel)
        {
            let got = url.string()
            if got != test.expected {
                t.common.errorf("URL(%q).ResolveReference(%q)\ngot  %q\nwant %q", test.base, test.rel, got, test.expected)
            }
        }
        if base == url {
            t.common.errorf("Expected URL.ResolveReference to return new URL instance.")
        }
        let mutable err: Error = nil
        (url, err) = base.parse(test.rel)
        if err != nil {
            t.common.errorf("URL(%q).Parse(%q) failed: %v", test.base, test.rel, err)
        } else {
            {
                let got = url.string()
                if got != test.expected {
                    t.common.errorf("URL(%q).Parse(%q)\ngot  %q\nwant %q", test.base, test.rel, got, test.expected)
                } else if base == url {
                    t.common.errorf("Expected URL.Parse to return new URL instance.")
                }
            }
        }
        url = base.resolve_reference(opaque)
        if *url != *opaque {
            t.common.errorf("ResolveReference failed to resolve opaque URL:\ngot  %#v\nwant %#v", url, opaque)
        }
        (url, err) = base.parse("scheme:opaque")
        if err != nil {
            t.common.errorf("URL(%q).Parse(\"scheme:opaque\") failed: %v", test.base, err)
        } else if *url != *opaque {
            t.common.errorf("Parse failed to resolve opaque URL:\ngot  %#v\nwant %#v", opaque, url)
        } else if base == url {
            t.common.errorf("Expected URL.Parse to return new URL instance.")
        }
    }
}

export function test_query_values(mutable t: &testing::T) {
    let (mutable u, _) = parse("http://x.com?foo=bar&bar=1&bar=2&baz")
    let v = u.query()
    if v.length() != 3 {
        t.common.errorf("got %d keys in Query values, want 3", v.length())
    }
    {
        let g = v.get("foo")
        let e = "bar"
        if g != e {
            t.common.errorf("Get(foo) = %q, want %q", g, e)
        }
    }
    {
        let g = v.get("Foo")
        let e = ""
        if g != e {
            t.common.errorf("Get(Foo) = %q, want %q", g, e)
        }
    }
    {
        let g = v.get("bar")
        let e = "1"
        if g != e {
            t.common.errorf("Get(bar) = %q, want %q", g, e)
        }
    }
    {
        let g = v.get("baz")
        let e = ""
        if g != e {
            t.common.errorf("Get(baz) = %q, want %q", g, e)
        }
    }
    {
        let h = v.has("foo")
        let e = true
        if h != e {
            t.common.errorf("Has(foo) = %t, want %t", h, e)
        }
    }
    {
        let h = v.has("bar")
        let e = true
        if h != e {
            t.common.errorf("Has(bar) = %t, want %t", h, e)
        }
    }
    {
        let h = v.has("baz")
        let e = true
        if h != e {
            t.common.errorf("Has(baz) = %t, want %t", h, e)
        }
    }
    {
        let h = v.has("noexist")
        let e = false
        if h != e {
            t.common.errorf("Has(noexist) = %t, want %t", h, e)
        }
    }
    v.del("bar")
    {
        let g = v.get("bar")
        let e = ""
        if g != e {
            t.common.errorf("second Get(bar) = %q, want %q", g, e)
        }
    }
}

struct ParseTest {
    query: string,
    out: Values,
    ok: boolean,
}

let parse_tests: [ParseTest] = [
    ParseTest { query: "a=1", out: { "a": ["1"] }, ok: true },
    ParseTest { query: "a=1&b=2", out: { "a": ["1"], "b": ["2"] }, ok: true },
    ParseTest { query: "a=1&a=2&a=banana", out: { "a": ["1", "2", "banana"] }, ok: true },
    ParseTest { query: "ascii=%3Ckey%3A+0x90%3E", out: { "ascii": ["<key: 0x90>"] }, ok: true },
    ParseTest { query: "a=1;b=2", out: Values::new(), ok: false },
    ParseTest { query: "a;b=1", out: Values::new(), ok: false },
    ParseTest { query: "a=%3B", out: { "a": [";"] }, ok: true },
    ParseTest { query: "a%3Bb=1", out: { "a;b": ["1"] }, ok: true },
    ParseTest { query: "a=1&a=2;a=banana", out: { "a": ["1"] }, ok: false },
    ParseTest { query: "a;b&c=1", out: { "c": ["1"] }, ok: false },
    ParseTest { query: "a=1&b=2;a=3&c=4", out: { "a": ["1"], "c": ["4"] }, ok: false },
    ParseTest { query: "a=1&b=2;c=3", out: { "a": ["1"] }, ok: false },
    ParseTest { query: ";", out: Values::new(), ok: false },
    ParseTest { query: "a=1;", out: Values::new(), ok: false },
    ParseTest { query: "a=1&;", out: { "a": ["1"] }, ok: false },
    ParseTest { query: ";a=1&b=2", out: { "b": ["2"] }, ok: false },
    ParseTest { query: "a=1&b=2;", out: { "a": ["1"] }, ok: false }
]

export function test_parse_query(mutable t: &testing::T) {
    for test in parse_tests {
        t.run(test.query, function(mutable t: &testing::T) {
            let (form, err) = parse_query(test.query)
            if test.ok != (err == nil) {
                let mutable want = "<error>"
                if test.ok {
                    want = "<nil>"
                }
                t.common.errorf("Unexpected error: %v, want %v", err, want)
            }
            if form.length() != test.out.length() {
                t.common.errorf("len(form) = %d, want %d", form.length(), test.out.length())
            }
            for (k, evs) in test.out {
                let (vs, ok) = form[k]
                if not ok {
                    t.common.errorf("Missing key %q", k)
                    continue
                }
                if vs.length() != evs.length() {
                    t.common.errorf("len(form[%q]) = %d, want %d", k, vs.length(), evs.length())
                    continue
                }
                for (j, ev) in evs {
                    {
                        let v = vs[j]
                        if v != ev {
                            t.common.errorf("form[%q][%d] = %q, want %q", k, j, v, ev)
                        }
                    }
                }
            }
        })
    }
}

export function test_parse_query_limits(mutable t: &testing::T) {
    for test in [
        struct { params: integer, godebug: string, want_err: boolean } { params: 10, want_err: false },
        struct { params: integer, godebug: string, want_err: boolean } { params: DEFAULT_MAX_PARAMS, want_err: false },
        struct { params: integer, godebug: string, want_err: boolean } { params: DEFAULT_MAX_PARAMS + 1, want_err: true },
        struct { params: integer, godebug: string, want_err: boolean } { params: 10, godebug: "urlmaxqueryparams=9", want_err: true },
        struct { params: integer, godebug: string, want_err: boolean } { params: DEFAULT_MAX_PARAMS + 1, godebug: "urlmaxqueryparams=0", want_err: false }
    ] {
        t.setenv("GODEBUG", test.godebug)
        let mutable want = Values::new()
        let mutable b = strings::Builder {}
        for i in 0..<test.params {
            if i > 0 {
                b.write_string("&")
            }
            let p = fmt::sprintf("p%v", i)
            b.write_string(p)
            want[p] = [""]
        }
        let query = b.string()
        let (got, err) = parse_query(query)
        {
            let got_err = err != nil
            let want_err = test.want_err
            if got_err != want_err {
                t.common.errorf("GODEBUG=%v ParseQuery(%v params) = %v, want error: %v", test.godebug, test.params, err, want_err)
            }
        }
        if err != nil {
            continue
        }
        {
            let got = got.length()
            let want = test.params
            if got != want {
                t.common.errorf("GODEBUG=%v ParseQuery(%v params): got %v params, want %v", test.godebug, test.params, got, want)
            }
        }
    }
}

export struct RequestURITest {
    url: &URL,
    out: string,
}

let requritests: [RequestURITest] = [
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "" }, out: "/" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/a b" }, out: "/a%20b" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", opaque: "/%2F/%2F/" }, out: "/%2F/%2F/" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", opaque: "//other.example.com/%2F/%2F/" }, out: "http://other.example.com/%2F/%2F/" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/////", raw_path: "/%2F/%2F/" }, out: "/%2F/%2F/" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/////", raw_path: "/WRONG/" }, out: "/////" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/a b", raw_query: "q=go+language" }, out: "/a%20b?q=go+language" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/a b", raw_path: "/a b", raw_query: "q=go+language" }, out: "/a%20b?q=go+language" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/a?b", raw_path: "/a?b", raw_query: "q=go+language" }, out: "/a%3Fb?q=go+language" },
    RequestURITest { url: &URL { scheme: "myschema", opaque: "opaque" }, out: "opaque" },
    RequestURITest { url: &URL { scheme: "myschema", opaque: "opaque", raw_query: "q=go+language" }, out: "opaque?q=go+language" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "//foo" }, out: "//foo" },
    RequestURITest { url: &URL { scheme: "http", host: "example.com", path: "/foo", force_query: true }, out: "/foo?" }
]

export function test_request_uri(mutable t: &testing::T) {
    for tt in requritests {
        let s = tt.url.request_uri()
        if s != tt.out {
            t.common.errorf("%#v.RequestURI() == %q (expected %q)", tt.url, s, tt.out)
        }
    }
}

export function test_parse_failure(mutable t: &testing::T) {
    // Test that the first parse error is returned.
    const URL = "%gh&%ij"
    let (_, err) = parse_query(URL)
    let err_str = fmt::sprint(err)
    if not strings::contains(err_str, "%gh") {
        t.common.errorf("ParseQuery(%q) returned error %q, want something containing %q\"", URL, err_str, "%gh")
    }
}

export function test_parse_errors(mutable t: &testing::T) {
    let tests: [struct { in: string, want_err: boolean }] = [
        struct { in: string, want_err: boolean } { in: "http://[::1]", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::1]:80", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::1]:namedport", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://x:namedport", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::1]/", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::1]a", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::1]%23", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::1%25en0]", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::1]:", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://x:", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::1]:%38%30", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::1%25%41]", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[%10::1]", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::1]/%48", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://%41:8080/", want_err: true },
        struct { in: string, want_err: boolean } { in: "mysql://x@y(z:123)/foo", want_err: true },
        struct { in: string, want_err: boolean } { in: "mysql://x@y(1.2.3.4:123)/foo", want_err: true },
        struct { in: string, want_err: boolean } { in: " http://foo.com", want_err: true },
        struct { in: string, want_err: boolean } { in: "ht tp://foo.com", want_err: true },
        struct { in: string, want_err: boolean } { in: "ahttp://foo.com", want_err: false },
        struct { in: string, want_err: boolean } { in: "1http://foo.com", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[]%20%48%54%54%50%2f%31%2e%31%0a%4d%79%48%65%61%64%65%72%3a%20%31%32%33%0a%0a/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://a b.com/", want_err: true },
        struct { in: string, want_err: boolean } { in: "cache_object://foo", want_err: true },
        struct { in: string, want_err: boolean } { in: "cache_object:foo", want_err: true },
        struct { in: string, want_err: boolean } { in: "cache_object:foo/bar", want_err: true },
        struct { in: string, want_err: boolean } { in: "cache_object/:foo/bar", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[192.168.0.1]/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[192.168.0.1]:8080/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::ffff:192.168.0.1]/", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::ffff:192.168.0.1000]/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::ffff:192.168.0.1]:8080/", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[::ffff:c0a8:1]/", want_err: false },
        struct { in: string, want_err: boolean } { in: "http://[not-an-ip]/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[fe80::1%foo]/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[fe80::1", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://fe80::1]/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[test.com]/", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://example.com[::1]", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://example.com[::1", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://[::1", want_err: true },
        struct { in: string, want_err: boolean } { in: "http://.[::1]", want_err: true },
        struct { in: string, want_err: boolean } { in: "http:// [::1]", want_err: true },
        struct { in: string, want_err: boolean } { in: "hxxp://mathepqo[.]serveftp(.)com:9059", want_err: true }
    ]
    for tt in tests {
        let (u, err) = parse(tt.in)
        if tt.want_err {
            if err == nil {
                t.common.errorf("Parse(%q) = %#v; want an error", tt.in, u)
            }
            continue
        }
        if err != nil {
            t.common.errorf("Parse(%q) = %v; want no error", tt.in, err)
        }
    }
}

// Issue 11202
export function test_star_request(mutable t: &testing::T) {
    let (mutable u, err) = parse("*")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = u.request_uri()
        let want = "*"
        if got != want {
            t.common.errorf("RequestURI = %q; want %q", got, want)
        }
    }
}

struct ShouldEscapeTest {
    in: byte,
    mode: Encoding,
    escape: boolean,
}

let should_escape_tests: [ShouldEscapeTest] = [
    ShouldEscapeTest { in: 'a', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: 'a', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: 'a', mode: ENCODE_QUERY_COMPONENT, escape: false },
    ShouldEscapeTest { in: 'a', mode: ENCODE_FRAGMENT, escape: false },
    ShouldEscapeTest { in: 'a', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: 'z', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: 'A', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: 'Z', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: '0', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: '9', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: '-', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: '-', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: '-', mode: ENCODE_QUERY_COMPONENT, escape: false },
    ShouldEscapeTest { in: '-', mode: ENCODE_FRAGMENT, escape: false },
    ShouldEscapeTest { in: '.', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: '_', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: '~', mode: ENCODE_PATH, escape: false },
    ShouldEscapeTest { in: ':', mode: ENCODE_USER_PASSWORD, escape: true },
    ShouldEscapeTest { in: '/', mode: ENCODE_USER_PASSWORD, escape: true },
    ShouldEscapeTest { in: '?', mode: ENCODE_USER_PASSWORD, escape: true },
    ShouldEscapeTest { in: '@', mode: ENCODE_USER_PASSWORD, escape: true },
    ShouldEscapeTest { in: '$', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: '&', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: '+', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: ',', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: ';', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: '=', mode: ENCODE_USER_PASSWORD, escape: false },
    ShouldEscapeTest { in: '!', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '$', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '&', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '\'', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '(', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: ')', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '*', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '+', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: ',', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: ';', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '=', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: ':', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '[', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: ']', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '0', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '9', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: 'A', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: 'z', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '_', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '-', mode: ENCODE_HOST, escape: false },
    ShouldEscapeTest { in: '.', mode: ENCODE_HOST, escape: false }
]

export function test_should_escape(mutable t: &testing::T) {
    for tt in should_escape_tests {
        if should_escape(tt.in, tt.mode) != tt.escape {
            t.common.errorf("shouldEscape(%q, %v) returned %v; expected %v", tt.in, tt.mode, not tt.escape, tt.escape)
        }
    }
}

struct TimeoutError {
    timeout_field: boolean,
}

export function (e: &TimeoutError).error() -> string {
    return "timeout error"
}

export function (e: &TimeoutError).timeout() -> boolean {
    return e.timeout_field
}

struct TemporaryError {
    temporary_field: boolean,
}

export function (e: &TemporaryError).error() -> string {
    return "temporary error"
}

export function (e: &TemporaryError).temporary() -> boolean {
    return e.temporary_field
}

struct TimeoutTemporaryError {
    timeout_error: TimeoutError,
    temporary_error: TemporaryError,
}

export function (self_recv: &TimeoutTemporaryError).temporary() -> boolean {
    return self_recv.temporary_error.temporary()
}

export function (self_recv: &TimeoutTemporaryError).timeout() -> boolean {
    return self_recv.timeout_error.timeout()
}

export function (e: &TimeoutTemporaryError).error() -> string {
    return "timeout/temporary error"
}

let net_error_tests: [struct { err: Error, timeout: boolean, temporary: boolean }] = [
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TimeoutError { timeout_field: true } }, timeout: true, temporary: false },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TimeoutError { timeout_field: false } }, timeout: false, temporary: false },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TemporaryError { temporary_field: true } }, timeout: false, temporary: true },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TemporaryError { temporary_field: false } }, timeout: false, temporary: false },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TimeoutTemporaryError { timeout_error: TimeoutError { timeout_field: true }, temporary_error: TemporaryError { temporary_field: true } } }, timeout: true, temporary: true },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TimeoutTemporaryError { timeout_error: TimeoutError { timeout_field: false }, temporary_error: TemporaryError { temporary_field: true } } }, timeout: false, temporary: true },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TimeoutTemporaryError { timeout_error: TimeoutError { timeout_field: true }, temporary_error: TemporaryError { temporary_field: false } } }, timeout: true, temporary: false },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: &TimeoutTemporaryError { timeout_error: TimeoutError { timeout_field: false }, temporary_error: TemporaryError { temporary_field: false } } }, timeout: false, temporary: false },
    struct { err: Error, timeout: boolean, temporary: boolean } { err: &ErrorValue { op: "Get", url: "http://google.com/", err: io::eof }, timeout: false, temporary: false }
]

// Test that url.Error implements net.Error and that it forwards
export function test_url_error_implements_net_error(mutable t: &testing::T) {
    for (i, tt) in net_error_tests {
        let (err, ok) = try_as<net::ErrorValue>(tt.err)
        if not ok {
            t.common.errorf("%d: %T does not implement net.Error", i + 1, tt.err)
            continue
        }
        if err.timeout() != tt.timeout {
            t.common.errorf("%d: err.Timeout(): got %v, want %v", i + 1, err.timeout(), tt.timeout)
            continue
        }
        if err.temporary() != tt.temporary {
            t.common.errorf("%d: err.Temporary(): got %v, want %v", i + 1, err.temporary(), tt.temporary)
        }
    }
}

export function test_url_hostname_and_port(mutable t: &testing::T) {
    let tests: [struct { in: string, host: string, port: string }] = [
        struct { in: string, host: string, port: string } { in: "foo.com:80", host: "foo.com", port: "80" },
        struct { in: string, host: string, port: string } { in: "foo.com", host: "foo.com", port: "" },
        struct { in: string, host: string, port: string } { in: "foo.com:", host: "foo.com", port: "" },
        struct { in: string, host: string, port: string } { in: "FOO.COM", host: "FOO.COM", port: "" },
        struct { in: string, host: string, port: string } { in: "1.2.3.4", host: "1.2.3.4", port: "" },
        struct { in: string, host: string, port: string } { in: "1.2.3.4:80", host: "1.2.3.4", port: "80" },
        struct { in: string, host: string, port: string } { in: "[1:2:3:4]", host: "1:2:3:4", port: "" },
        struct { in: string, host: string, port: string } { in: "[1:2:3:4]:80", host: "1:2:3:4", port: "80" },
        struct { in: string, host: string, port: string } { in: "[::1]:80", host: "::1", port: "80" },
        struct { in: string, host: string, port: string } { in: "[::1]", host: "::1", port: "" },
        struct { in: string, host: string, port: string } { in: "[::1]:", host: "::1", port: "" },
        struct { in: string, host: string, port: string } { in: "localhost", host: "localhost", port: "" },
        struct { in: string, host: string, port: string } { in: "localhost:443", host: "localhost", port: "443" },
        struct { in: string, host: string, port: string } { in: "some.super.long.domain.example.org:8080", host: "some.super.long.domain.example.org", port: "8080" },
        struct { in: string, host: string, port: string } { in: "[2001:0db8:85a3:0000:0000:8a2e:0370:7334]:17000", host: "2001:0db8:85a3:0000:0000:8a2e:0370:7334", port: "17000" },
        struct { in: string, host: string, port: string } { in: "[2001:0db8:85a3:0000:0000:8a2e:0370:7334]", host: "2001:0db8:85a3:0000:0000:8a2e:0370:7334", port: "" },
        struct { in: string, host: string, port: string } { in: "[google.com]:80", host: "google.com", port: "80" },
        struct { in: string, host: string, port: string } { in: "google.com]:80", host: "google.com]", port: "80" },
        struct { in: string, host: string, port: string } { in: "google.com:80_invalid_port", host: "google.com:80_invalid_port", port: "" },
        struct { in: string, host: string, port: string } { in: "[::1]extra]:80", host: "::1]extra", port: "80" },
        struct { in: string, host: string, port: string } { in: "google.com]extra:extra", host: "google.com]extra:extra", port: "" }
    ]
    for tt in tests {
        let mutable u = &URL { host: tt.in }
        let host = u.hostname()
        let port = u.port()
        if host != tt.host {
            t.common.errorf("Hostname for Host %q = %q; want %q", tt.in, host, tt.host)
        }
        if port != tt.port {
            t.common.errorf("Port for Host %q = %q; want %q", tt.in, port, tt.port)
        }
    }
}

export function test_json(mutable t: &testing::T) {
    let (mutable u, mutable err) = parse("https://www.google.com/x?y=z")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable js: [byte] = nil
    (js, err) = json::marshal(u)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable u1 = &URL {}
    err = json::unmarshal(js, u1)
    if err != nil {
        t.common.fatal(err)
    }
    if u1.string() != u.string() {
        t.common.errorf("json decoded to: %s\nwant: %s\n", u1, u)
    }
}

export function test_gob(mutable t: &testing::T) {
    let (mutable u, mutable err) = parse("https://www.google.com/x?y=z")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable w = bytes::Buffer {}
    err = gob::new_encoder(&w).encode(u)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable u1 = &URL {}
    err = gob::new_decoder(&w).decode(u1)
    if err != nil {
        t.common.fatal(err)
    }
    if u1.string() != u.string() {
        t.common.errorf("json decoded to: %s\nwant: %s\n", u1, u)
    }
}

export function test_nil_user(mutable t: &testing::T) {
    defer function() {
        {
            let v = recover()
            if v != nil {
                t.common.fatalf("unexpected panic: %v", v)
            }
        }
    }()
    let (mutable u, err) = parse("http://foo.com/")
    if err != nil {
        t.common.fatalf("parse err: %v", err)
    }
    {
        let v = u.user.username()
        if v != "" {
            t.common.fatalf("expected empty username, got %s", v)
        }
    }
    {
        let (v, ok) = u.user.password()
        if v != "" or ok {
            t.common.fatalf("expected empty password, got %s (%v)", v, ok)
        }
    }
    {
        let v = u.user.string()
        if v != "" {
            t.common.fatalf("expected empty string, got %s", v)
        }
    }
}

export function test_invalid_user_password(mutable t: &testing::T) {
    let (_, err) = parse("http://user^:passwo^rd@foo.com/")
    {
        let got = fmt::sprint(err)
        let wantsub = "net/url: invalid userinfo"
        if not strings::contains(got, wantsub) {
            t.common.errorf("error = %q; want substring %q", got, wantsub)
        }
    }
}

export function test_reject_control_characters(mutable t: &testing::T) {
    let tests = ["http://foo.com/?foo\nbar", "http\r://foo.com/", "http://foo\x7f.com/"]
    for s in tests {
        let (_, err) = parse(s)
        const WANT_SUB = "net/url: invalid control character in URL"
        {
            let got = fmt::sprint(err)
            if not strings::contains(got, WANT_SUB) {
                t.common.errorf("Parse(%q) error = %q; want substring %q", s, got, WANT_SUB)
            }
        }
    }
    {
        let (_, err) = parse("http://foo.com/ctl\x80")
        if err != nil {
            t.common.errorf("error parsing URL with non-ASCII control byte: %v", err)
        }
    }
}

let escape_benchmarks: [struct { unescaped: string, query: string, path: string }] = [
    struct { unescaped: string, query: string, path: string } { unescaped: "one two", query: "one+two", path: "one%20two" },
    struct { unescaped: string, query: string, path: string } { unescaped: "Фотки собак", query: "%D0%A4%D0%BE%D1%82%D0%BA%D0%B8+%D1%81%D0%BE%D0%B1%D0%B0%D0%BA", path: "%D0%A4%D0%BE%D1%82%D0%BA%D0%B8%20%D1%81%D0%BE%D0%B1%D0%B0%D0%BA" },
    struct { unescaped: string, query: string, path: string } { unescaped: "shortrun(break)shortrun", query: "shortrun%28break%29shortrun", path: "shortrun%28break%29shortrun" },
    struct { unescaped: string, query: string, path: string } { unescaped: "longerrunofcharacters(break)anotherlongerrunofcharacters", query: "longerrunofcharacters%28break%29anotherlongerrunofcharacters", path: "longerrunofcharacters%28break%29anotherlongerrunofcharacters" },
    struct { unescaped: string, query: string, path: string } { unescaped: strings::repeat("padded/with+various%characters?that=need$some@escaping+paddedsowebreak/256bytes", 4), query: strings::repeat("padded%2Fwith%2Bvarious%25characters%3Fthat%3Dneed%24some%40escaping%2Bpaddedsowebreak%2F256bytes", 4), path: strings::repeat("padded%2Fwith+various%25characters%3Fthat=need$some@escaping+paddedsowebreak%2F256bytes", 4) }
]

export function benchmark_query_escape(mutable b: &testing::B) {
    for tc in escape_benchmarks {
        b.run("", function(mutable b: &testing::B) {
            b.report_allocs()
            let mutable g: string = ""
            {
                let mutable i = 0
                while i < b.n {
                    g = query_escape(tc.unescaped)
                    i += 1
                }
            }
            b.stop_timer()
            if g != tc.query {
                b.common.errorf("QueryEscape(%q) == %q, want %q", tc.unescaped, g, tc.query)
            }
        })
    }
}

export function benchmark_path_escape(mutable b: &testing::B) {
    for tc in escape_benchmarks {
        b.run("", function(mutable b: &testing::B) {
            b.report_allocs()
            let mutable g: string = ""
            {
                let mutable i = 0
                while i < b.n {
                    g = path_escape(tc.unescaped)
                    i += 1
                }
            }
            b.stop_timer()
            if g != tc.path {
                b.common.errorf("PathEscape(%q) == %q, want %q", tc.unescaped, g, tc.path)
            }
        })
    }
}

export function benchmark_query_unescape(mutable b: &testing::B) {
    for tc in escape_benchmarks {
        b.run("", function(mutable b: &testing::B) {
            b.report_allocs()
            let mutable g: string = ""
            {
                let mutable i = 0
                while i < b.n {
                    (g, _) = query_unescape(tc.query)
                    i += 1
                }
            }
            b.stop_timer()
            if g != tc.unescaped {
                b.common.errorf("QueryUnescape(%q) == %q, want %q", tc.query, g, tc.unescaped)
            }
        })
    }
}

export function benchmark_path_unescape(mutable b: &testing::B) {
    for tc in escape_benchmarks {
        b.run("", function(mutable b: &testing::B) {
            b.report_allocs()
            let mutable g: string = ""
            {
                let mutable i = 0
                while i < b.n {
                    (g, _) = path_unescape(tc.path)
                    i += 1
                }
            }
            b.stop_timer()
            if g != tc.unescaped {
                b.common.errorf("PathUnescape(%q) == %q, want %q", tc.path, g, tc.unescaped)
            }
        })
    }
}

export function test_join_path(mutable t: &testing::T) {
    let tests: [struct { base: string, elem: [string], out: string }] = [
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com", elem: ["go"], out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/a/b/c", elem: ["../../../go"], out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/", elem: ["../go"], out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com", elem: ["../go", "../../go", "../../../go"], out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/../go", elem: nil, out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/", elem: ["./go"], out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com//", elem: ["/go"], out: "https://go.googlesource.com/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com//", elem: ["/go", "a", "b", "c"], out: "https://go.googlesource.com/go/a/b/c" },
        struct { base: string, elem: [string], out: string } { base: "http://[fe80::1%en0]:8080/", elem: ["/go"] },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com", elem: ["go/"], out: "https://go.googlesource.com/go/" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com", elem: ["go//"], out: "https://go.googlesource.com/go/" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com", elem: nil, out: "https://go.googlesource.com/" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/", elem: nil, out: "https://go.googlesource.com/" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/a%2fb", elem: ["c"], out: "https://go.googlesource.com/a%2fb/c" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/a%2fb", elem: ["c%2fd"], out: "https://go.googlesource.com/a%2fb/c%2fd" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/a/b", elem: ["/go"], out: "https://go.googlesource.com/a/b/go" },
        struct { base: string, elem: [string], out: string } { base: "https://go.googlesource.com/", elem: ["100%"] },
        struct { base: string, elem: [string], out: string } { base: "/", elem: nil, out: "/" },
        struct { base: string, elem: [string], out: string } { base: "a", elem: nil, out: "a" },
        struct { base: string, elem: [string], out: string } { base: "a", elem: ["b"], out: "a/b" },
        struct { base: string, elem: [string], out: string } { base: "a", elem: ["../b"], out: "b" },
        struct { base: string, elem: [string], out: string } { base: "a", elem: ["../../b"], out: "b" },
        struct { base: string, elem: [string], out: string } { base: "", elem: ["a"], out: "a" },
        struct { base: string, elem: [string], out: string } { base: "", elem: ["../a"], out: "a" }
    ]
    for tt in tests {
        let mutable want_err = "nil"
        if tt.out == "" {
            want_err = "non-nil error"
        }
        let (mutable out, mutable err) = join_path(tt.base, tt.elem...)
        if out != tt.out or (err == nil) != (tt.out != "") {
            t.common.errorf("JoinPath(%q, %q) = %q, %v, want %q, %v", tt.base, tt.elem, out, err, tt.out, want_err)
        }
        let mutable u: &URL = nil
        (u, err) = parse(tt.base)
        if err != nil {
            if tt.out != "" {
                t.common.errorf("Parse(%q) = %v", tt.base, err)
            }
            continue
        }
        if tt.out == "" {
            tt.out = tt.base
        }
        out = u.join_path(tt.elem...).string()
        if out != tt.out {
            t.common.errorf("Parse(%q).JoinPath(%q) = %q, want %q", tt.base, tt.elem, out, tt.out)
        }
    }
}

export function test_parse_strict_ipv6(mutable t: &testing::T) {
    t.setenv("GODEBUG", "urlstrictcolons=0")
    let tests: [struct { url: string }] = [struct { url: string } { url: "https://1:2:3:4:5:6:7:8" }, struct { url: string } { url: "https://1:2:3:4:5:6:7:8:80" }, struct { url: string } { url: "https://example.com:80:" }]
    for (i, tc) in tests {
        t.run(strconv::itoa(i), function(mutable t: &testing::T) {
            let (_, err) = parse(tc.url)
            if err != nil {
                t.common.errorf("Parse(%q) error = %v, want nil", tc.url, err)
            }
        })
    }
}

export function test_url_clone(mutable t: &testing::T) {
    let tests: [struct { name: string, in: &URL }] = [
        struct { name: string, in: &URL } { name: "nil", in: nil },
        struct { name: string, in: &URL } { name: "zero value", in: &URL {} },
        struct { name: string, in: &URL } { name: "Populated but nil .User", in: &URL { user: nil, host: "foo", path: "/path", raw_query: "a=b" } },
        struct { name: string, in: &URL } { name: "non-nil .User", in: &URL { user: user("user"), host: "foo", path: "/path", raw_query: "a=b" } },
        struct { name: string, in: &URL } { name: "non-nil .User: user and password set", in: &URL { user: user_password("user", "password"), host: "foo", path: "/path", raw_query: "a=b" } }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable cloned = tt.in.clone()
            if not reflect::deep_equal(tt.in, cloned) {
                t.common.fatalf("Differing values\n%s", diff::diff("original", tt.in.string() as [byte], "cloned", cloned.string() as [byte]))
            }
            if tt.in == nil {
                return
            }
            if tt.in == cloned {
                t.common.fatalf("URL: same pointer returned: %p", cloned)
            }
            cloned.scheme = "https"
            if cloned.scheme == tt.in.scheme {
                t.common.error("Inconsistent state: cloned.scheme changed and reflected in the input's scheme")
            }
            if reflect::deep_equal(tt.in, cloned) {
                t.common.fatal("Inconsistent state: cloned and input are somehow the same")
            }
            if not reflect::deep_equal(tt.in.user, cloned.user) {
                t.common.fatalf("Differing .User\n%s", diff::diff("original", tt.in.string() as [byte], "cloned", cloned.string() as [byte]))
            }
            let both_nil = tt.in.user == nil and cloned.user == nil
            if not both_nil and tt.in.user == cloned.user {
                t.common.fatalf(".User: same pointer returned: %p", cloned.user)
            }
        })
    }
}

export function test_values_clone(mutable t: &testing::T) {
    let tests: [struct { name: string, in: Values }] = [
        struct { name: string, in: Values } { name: "nil", in: nil },
        struct { name: string, in: Values } { name: "empty", in: Values::new() },
        struct { name: string, in: Values } { name: "1 key, nil values", in: { "1": nil } },
        struct { name: string, in: Values } { name: "1 key, no values", in: { "1": [] } },
        struct { name: string, in: Values } { name: "1 key, some values", in: { "1": ["a", "b"] } },
        struct { name: string, in: Values } { name: "multiple keys, diverse values", in: { "1": ["a", "b"], "X": nil, "B": ["abcdefghi"] } }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable cloned1 = tt.in.clone()
            if not reflect::deep_equal(tt.in, cloned1) {
                t.common.fatal("reflect.DeepEqual failed")
            }
            if cloned1 == nil and tt.in == nil {
                return
            }
            if cloned1.length() == 0 and tt.in.length() == 0 and (cloned1 == nil or tt.in == nil) {
                t.common.fatalf("Inconsistency: both have len=0, yet not both nil\nCloned: %#v\nOriginal: %#v\n", cloned1, tt.in)
            }
            cloned1["XXXXXXXXXXX"] = ["a", "b"]
            if reflect::deep_equal(tt.in, cloned1) {
                t.common.fatal("Inconsistent state: cloned and input are somehow the same")
            }
            let cloned2 = tt.in.clone()
            if not reflect::deep_equal(tt.in, cloned2) {
                t.common.fatal("reflect.DeepEqual failed")
            }
            cloned2.add("a", "A")
            if not cloned2.has("a") {
                t.common.error("Cloned doesn't have the desired key: a")
            }
            if not cloned2.has("a") {
                t.common.error("Cloned doesn't have the desired key: a")
            }
            if reflect::deep_equal(tt.in, cloned2) {
                t.common.fatal("reflect.DeepEqual unexpectedly passed after modify cloned")
            }
            cloned2.del("a")
            if not reflect::deep_equal(tt.in, cloned2) {
                t.common.fatal("reflect.DeepEqual failed")
            }
            let mutable cloned3 = tt.in.clone()
            let cloned_keys = slices::collect(maps::keys(cloned3))
            if cloned_keys.length() == 0 {
                return
            }
            let key0 = cloned_keys[0]
            if cloned3[key0].length() == 0 {
                cloned3[key0] = cloned3[key0].appending("golang")
            } else {
                cloned3[key0][0] = "directly modified"
                {
                    let got = cloned3.get(key0)
                    let want = "directly modified"
                    if got != want {
                        t.common.errorf("Get failed:\n\tGot:  %q\n\tWant: %q", got, want)
                    }
                }
            }
            if reflect::deep_equal(tt.in, cloned3) {
                t.common.fatal("reflect.DeepEqual unexpectedly passed after modify cloned")
            }
            let cloned4 = tt.in.clone()
            if not reflect::deep_equal(tt.in, cloned4) {
                t.common.fatal("reflect.DeepEqual failed")
            }
            cloned4.set(key0, "good night")
            if reflect::deep_equal(tt.in, cloned4) {
                t.common.fatal("reflect.DeepEqual unexpectedly passed after modify cloned")
            }
            {
                let got = cloned4.get(key0)
                let want = "good night"
                if got != want {
                    t.common.errorf("Get failed:\n\tGot:  %q\n\tWant: %q", got, want)
                }
            }
        })
    }
}

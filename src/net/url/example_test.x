// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/url/example_test.go
module url_test

import encoding.json
import fmt
import log
import net.url
import strings

export function example_path_escape() {
    let path = url::path_escape("my/cool+blog&about,stuff")
    fmt::println(path)
}

export function example_path_unescape() {
    let escaped_path = "my%2Fcool+blog&about%2Cstuff"
    let (path, err) = url::path_unescape(escaped_path)
    if err != nil {
        log::fatal(err)
    }
    fmt::println(path)
}

export function example_query_escape() {
    let query = url::query_escape("my/cool+blog&about,stuff")
    fmt::println(query)
}

export function example_query_unescape() {
    let escaped_query = "my%2Fcool%2Bblog%26about%2Cstuff"
    let (query, err) = url::query_unescape(escaped_query)
    if err != nil {
        log::fatal(err)
    }
    fmt::println(query)
}

export function example_values() {
    let v = url::Values::new()
    v.set("name", "Ava")
    v.add("friend", "Jess")
    v.add("friend", "Sarah")
    v.add("friend", "Zoe")
    fmt::println(v.encode())
    fmt::println(v.get("name"))
    fmt::println(v.get("friend"))
    fmt::println(v["friend"])
}

export function example_values_add() {
    let v = url::Values::new()
    v.add("cat sounds", "meow")
    v.add("cat sounds", "mew")
    v.add("cat sounds", "mau")
    fmt::println(v["cat sounds"])
}

export function example_values_del() {
    let v = url::Values::new()
    v.add("cat sounds", "meow")
    v.add("cat sounds", "mew")
    v.add("cat sounds", "mau")
    fmt::println(v["cat sounds"])
    v.del("cat sounds")
    fmt::println(v["cat sounds"])
}

export function example_values_encode() {
    let v = url::Values::new()
    v.add("cat sounds", "meow")
    v.add("cat sounds", "mew/")
    v.add("cat sounds", "mau$")
    fmt::println(v.encode())
}

export function example_values_get() {
    let v = url::Values::new()
    v.add("cat sounds", "meow")
    v.add("cat sounds", "mew")
    v.add("cat sounds", "mau")
    fmt::printf("%q\n", v.get("cat sounds"))
    fmt::printf("%q\n", v.get("dog sounds"))
}

export function example_values_has() {
    let v = url::Values::new()
    v.add("cat sounds", "meow")
    v.add("cat sounds", "mew")
    v.add("cat sounds", "mau")
    fmt::println(v.has("cat sounds"))
    fmt::println(v.has("dog sounds"))
}

export function example_values_set() {
    let v = url::Values::new()
    v.add("cat sounds", "meow")
    v.add("cat sounds", "mew")
    v.add("cat sounds", "mau")
    fmt::println(v["cat sounds"])
    v.set("cat sounds", "meow")
    fmt::println(v["cat sounds"])
}

export function example_url() {
    let (mutable u, err) = url::parse("http://bing.com/search?q=dotnet")
    if err != nil {
        log::fatal(err)
    }
    u.scheme = "https"
    u.host = "google.com"
    let q = u.query()
    q.set("q", "golang")
    u.raw_query = q.encode()
    fmt::println(u)
}

export function example_url_roundtrip() {
    let (mutable u, err) = url::parse("https://example.com/foo%2fbar")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.path)
    fmt::println(u.raw_path)
    fmt::println(u.string())
}

export function example_url_resolve_reference() {
    let (u, mutable err) = url::parse("../../..//search?q=dotnet")
    if err != nil {
        log::fatal(err)
    }
    let mutable base: &url::URL = nil
    (base, err) = url::parse("http://example.com/directory/")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(base.resolve_reference(u))
}

export function example_parse_query() {
    let (m, err) = url::parse_query("x=1&y=2&y=3")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(to_json(m))
}

export function example_url_escaped_path() {
    let (mutable u, err) = url::parse("http://example.com/x/y%2Fz")
    if err != nil {
        log::fatal(err)
    }
    fmt::println("Path:", u.path)
    fmt::println("RawPath:", u.raw_path)
    fmt::println("EscapedPath:", u.escaped_path())
}

export function example_url_escaped_fragment() {
    let (mutable u, err) = url::parse("http://example.com/#x/y%2Fz")
    if err != nil {
        log::fatal(err)
    }
    fmt::println("Fragment:", u.fragment)
    fmt::println("RawFragment:", u.raw_fragment)
    fmt::println("EscapedFragment:", u.escaped_fragment())
}

export function example_url_hostname() {
    let (mutable u, mutable err) = url::parse("https://example.org:8000/path")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.hostname())
    (u, err) = url::parse("https://[2001:0db8:85a3:0000:0000:8a2e:0370:7334]:17000")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.hostname())
}

export function example_url_is_abs() {
    let mutable u = url::URL { host: "example.com", path: "foo" }
    fmt::println(u.is_abs())
    u.scheme = "http"
    fmt::println(u.is_abs())
}

export function example_url_join_path() {
    let (mutable u, err) = url::parse("https://example.com/foo/bar")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.join_path("baz", "qux"))
}

export function example_url_marshal_binary() {
    let (mutable u, _) = url::parse("https://example.org")
    let (b, err) = u.marshal_binary()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", b)
}

export function example_url_parse() {
    let (mutable u, mutable err) = url::parse("https://example.org")
    if err != nil {
        log::fatal(err)
    }
    let mutable rel: &url::URL = nil
    (rel, err) = u.parse("/foo")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(rel)
    (_, err) = u.parse(":foo")
    {
        let (_, ok) = try_as<&url::ErrorValue>(err)
        if not ok {
            log::fatal(err)
        }
    }
}

export function example_url_port() {
    let (mutable u, mutable err) = url::parse("https://example.org")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.port())
    (u, err) = url::parse("https://example.org:8080")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.port())
}

export function example_url_query() {
    let (mutable u, err) = url::parse("https://example.org/?a=1&a=2&b=&=3&&&&")
    if err != nil {
        log::fatal(err)
    }
    let q = u.query()
    fmt::println(q["a"])
    fmt::println(q.get("b"))
    fmt::println(q.get(""))
}

export function example_url_string() {
    let mutable u = &url::URL {
        scheme: "https",
        user: url::user_password("me", "pass"),
        host: "example.com",
        path: "foo/bar",
        raw_query: "x=1&y=2",
        fragment: "anchor",
    }
    fmt::println(u.string())
    u.opaque = "opaque"
    fmt::println(u.string())
}

export function example_url_unmarshal_binary() {
    let mutable u = &url::URL {}
    let err = u.unmarshal_binary("https://example.org/foo" as [byte])
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", u)
}

export function example_url_redacted() {
    let mutable u = &url::URL { scheme: "https", user: url::user_password("user", "password"), host: "example.com", path: "foo/bar" }
    fmt::println(u.redacted())
    u.user = url::user_password("me", "newerPassword")
    fmt::println(u.redacted())
}

export function example_url_request_uri() {
    let (mutable u, err) = url::parse("https://example.org/path?foo=bar")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(u.request_uri())
}

function to_json(m: any) -> string {
    let (js, err) = json::marshal(m)
    if err != nil {
        log::fatal(err)
    }
    return strings::replace_all(js as string, ",", ", ")
}

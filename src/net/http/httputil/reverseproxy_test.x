// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Reverse proxy tests.

// Translated from go1.27.5 src/net/http/httputil/reverseproxy_test.go
module httputil

import bufio
import bytes
import context
import errors
import fmt
import io
import log
import net
import net.http
import net.http.httptest
import net.http.httptrace
import net.http.internal.ascii
import net.textproto
import net.url
import os
import reflect
import runtime
import slices
import strconv
import strings
import sync
import testing
import time

const FAKE_HOP_HEADER = "X-Fake-Hop-Header-For-Test"

function init() {
    in_our_tests = true
    hop_headers = hop_headers.appending(FAKE_HOP_HEADER)
}

export function test_reverse_proxy(mutable t: &testing::T) {
    const BACKEND_RESPONSE = "I am the backend"
    const BACKEND_STATUS = 404
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, mutable r: &http::Request) {
        if r.method == "GET" and r.form_value("mode") == "hangup" {
            let (c, _, _) = (assert_as<http::Hijacker>(w)).hijack()
            c.close()
            return
        }
        if r.transfer_encoding.length() > 0 {
            t.common.errorf("backend got unexpected TransferEncoding: %v", r.transfer_encoding)
        }
        if r.header.get("X-Forwarded-For") == "" {
            t.common.errorf("didn't get X-Forwarded-For header")
        }
        {
            let c = r.header.get("Connection")
            if c != "" {
                t.common.errorf("handler got Connection header value %q", c)
            }
        }
        {
            let c = r.header.get("Te")
            if c != "trailers" {
                t.common.errorf("handler got Te header value %q; want 'trailers'", c)
            }
        }
        {
            let c = r.header.get("Upgrade")
            if c != "" {
                t.common.errorf("handler got Upgrade header value %q", c)
            }
        }
        {
            let c = r.header.get("Proxy-Connection")
            if c != "" {
                t.common.errorf("handler got Proxy-Connection header value %q", c)
            }
        }
        {
            let g = r.host
            let e = "some-name"
            if g != e {
                t.common.errorf("backend got Host header %q, want %q", g, e)
            }
        }
        w.header().set("Trailers", "not a special header field name")
        w.header().set("Trailer", "X-Trailer")
        w.header().set("X-Foo", "bar")
        w.header().set("Upgrade", "foo")
        w.header().set(FAKE_HOP_HEADER, "foo")
        w.header().add("X-Multi-Value", "foo")
        w.header().add("X-Multi-Value", "bar")
        http::set_cookie(w, &http::Cookie { name: "flavor", value: "chocolateChip" })
        w.write_header(BACKEND_STATUS)
        w.write(BACKEND_RESPONSE as [byte])
        w.header().set("X-Trailer", "trailer_value")
        w.header().set(http::TRAILER_PREFIX + "X-Unannounced-Trailer", "unannounced_trailer_value")
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let mutable frontend_client = frontend.client()
    let (mutable get_req, _) = http::new_request("GET", frontend.url, nil)
    get_req.host = "some-name"
    get_req.header.set("Connection", "close, TE")
    get_req.header.add("Te", "foo")
    get_req.header.add("Te", "bar, trailers")
    get_req.header.set("Proxy-Connection", "should be deleted")
    get_req.header.set("Upgrade", "foo")
    get_req.close = true
    let mutable res: &http::Response = nil
    (res, err) = frontend_client.do(get_req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    {
        let g = res.status_code
        let e = BACKEND_STATUS
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    {
        let g = res.header.get("X-Foo")
        let e = "bar"
        if g != e {
            t.common.errorf("got X-Foo %q; expected %q", g, e)
        }
    }
    {
        let c = res.header.get(FAKE_HOP_HEADER)
        if c != "" {
            t.common.errorf("got %s header value %q", FAKE_HOP_HEADER, c)
        }
    }
    {
        let g = res.header.get("Trailers")
        let e = "not a special header field name"
        if g != e {
            t.common.errorf("header Trailers = %q; want %q", g, e)
        }
    }
    {
        let g = res.header["X-Multi-Value"].length()
        let e = 2
        if g != e {
            t.common.errorf("got %d X-Multi-Value header values; expected %d", g, e)
        }
    }
    {
        let g = res.header["Set-Cookie"].length()
        let e = 1
        if g != e {
            t.common.fatalf("got %d SetCookies, want %d", g, e)
        }
    }
    {
        let g = res.trailer
        let e = { "X-Trailer": nil }
        if not reflect::deep_equal(g, e) {
            t.common.errorf("before reading body, Trailer = %#v; want %#v", g, e)
        }
    }
    {
        let cookie = res.cookies()[0]
        if cookie.name != "flavor" {
            t.common.errorf("unexpected cookie %q", cookie.name)
        }
    }
    let (body_bytes, _) = io::read_all(res.body)
    {
        let g = body_bytes as string
        let e = BACKEND_RESPONSE
        if g != e {
            t.common.errorf("got body %q; expected %q", g, e)
        }
    }
    {
        let g = res.trailer.get("X-Trailer")
        let e = "trailer_value"
        if g != e {
            t.common.errorf("Trailer(X-Trailer) = %q ; want %q", g, e)
        }
    }
    {
        let g = res.trailer.get("X-Unannounced-Trailer")
        let e = "unannounced_trailer_value"
        if g != e {
            t.common.errorf("Trailer(X-Unannounced-Trailer) = %q ; want %q", g, e)
        }
    }
    res.body.close()
    (get_req, _) = http::new_request("GET", frontend.url + "/?mode=hangup", nil)
    get_req.close = true
    (res, err) = frontend_client.do(get_req)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    if res.status_code != http::STATUS_BAD_GATEWAY {
        t.common.errorf("request to bad proxy = %v; want 502 StatusBadGateway", res.status)
    }
}

// Issue 16875: remove any proxied headers mentioned in the "Connection"
// header value.
export function test_reverse_proxy_strip_headers_present_in_connection(mutable t: &testing::T) {
    const FAKE_CONNECTION_TOKEN = "X-Fake-Connection-Token"
    const BACKEND_RESPONSE = "I am the backend"
    // SOME_CONN_HEADER is some arbitrary header to be declared as a hop-by-hop header
    // in the Request's Connection header.
    const SOME_CONN_HEADER = "X-Some-Conn-Header"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        {
            let c = r.header.get("Connection")
            if c != "" {
                t.common.errorf("handler got header %q = %q; want empty", "Connection", c)
            }
        }
        {
            let c = r.header.get(FAKE_CONNECTION_TOKEN)
            if c != "" {
                t.common.errorf("handler got header %q = %q; want empty", FAKE_CONNECTION_TOKEN, c)
            }
        }
        {
            let c = r.header.get(SOME_CONN_HEADER)
            if c != "" {
                t.common.errorf("handler got header %q = %q; want empty", SOME_CONN_HEADER, c)
            }
        }
        w.header().add("Connection", "Upgrade, " + FAKE_CONNECTION_TOKEN)
        w.header().add("Connection", SOME_CONN_HEADER)
        w.header().set(SOME_CONN_HEADER, "should be deleted")
        w.header().set(FAKE_CONNECTION_TOKEN, "should be deleted")
        io::write_string(w, BACKEND_RESPONSE)
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    let mutable frontend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        proxy_handler.serve_http(w, r)
        {
            let c = r.header.get(SOME_CONN_HEADER)
            if c != "should be deleted" {
                t.common.errorf("handler modified header %q = %q; want %q", SOME_CONN_HEADER, c, "should be deleted")
            }
        }
        {
            let c = r.header.get(FAKE_CONNECTION_TOKEN)
            if c != "should be deleted" {
                t.common.errorf("handler modified header %q = %q; want %q", FAKE_CONNECTION_TOKEN, c, "should be deleted")
            }
        }
        let c = r.header["Connection"]
        let mutable cf: [string] = nil
        for f in c {
            for sf in strings::split_seq(f, ",") {
                {
                    sf = strings::trim_space(sf)
                    if sf != "" {
                        cf = cf.appending(sf)
                    }
                }
            }
        }
        slices::sort(cf)
        let expected_values = ["Upgrade", SOME_CONN_HEADER, FAKE_CONNECTION_TOKEN]
        slices::sort(expected_values)
        if not slices::equal(cf, expected_values) {
            t.common.errorf("handler modified header %q = %q; want %q", "Connection", cf, expected_values)
        }
    } as http::HandlerFunc)
    defer frontend.close()
    let (get_req, _) = http::new_request("GET", frontend.url, nil)
    get_req.header.add("Connection", "Upgrade, " + FAKE_CONNECTION_TOKEN)
    get_req.header.add("Connection", SOME_CONN_HEADER)
    get_req.header.set(SOME_CONN_HEADER, "should be deleted")
    get_req.header.set(FAKE_CONNECTION_TOKEN, "should be deleted")
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(get_req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    let mutable body_bytes: [byte] = nil
    (body_bytes, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("reading body: %v", err)
    }
    {
        let got = body_bytes as string
        let want = BACKEND_RESPONSE
        if got != want {
            t.common.errorf("got body %q; want %q", got, want)
        }
    }
    {
        let c = res.header.get("Connection")
        if c != "" {
            t.common.errorf("handler got header %q = %q; want empty", "Connection", c)
        }
    }
    {
        let c = res.header.get(SOME_CONN_HEADER)
        if c != "" {
            t.common.errorf("handler got header %q = %q; want empty", SOME_CONN_HEADER, c)
        }
    }
    {
        let c = res.header.get(FAKE_CONNECTION_TOKEN)
        if c != "" {
            t.common.errorf("handler got header %q = %q; want empty", FAKE_CONNECTION_TOKEN, c)
        }
    }
}

export function test_reverse_proxy_strip_empty_connection(mutable t: &testing::T) {
    // See Issue 46313.
    const BACKEND_RESPONSE = "I am the backend"
    // SOME_CONN_HEADER is some arbitrary header to be declared as a hop-by-hop header
    // in the Request's Connection header.
    const SOME_CONN_HEADER = "X-Some-Conn-Header"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        {
            let c = r.header.values("Connection")
            if c.length() != 0 {
                t.common.errorf("handler got header %q = %v; want empty", "Connection", c)
            }
        }
        {
            let c = r.header.get(SOME_CONN_HEADER)
            if c != "" {
                t.common.errorf("handler got header %q = %q; want empty", SOME_CONN_HEADER, c)
            }
        }
        w.header().add("Connection", "")
        w.header().add("Connection", SOME_CONN_HEADER)
        w.header().set(SOME_CONN_HEADER, "should be deleted")
        io::write_string(w, BACKEND_RESPONSE)
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    let mutable frontend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        proxy_handler.serve_http(w, r)
        {
            let c = r.header.get(SOME_CONN_HEADER)
            if c != "should be deleted" {
                t.common.errorf("handler modified header %q = %q; want %q", SOME_CONN_HEADER, c, "should be deleted")
            }
        }
    } as http::HandlerFunc)
    defer frontend.close()
    let (get_req, _) = http::new_request("GET", frontend.url, nil)
    get_req.header.add("Connection", "")
    get_req.header.add("Connection", SOME_CONN_HEADER)
    get_req.header.set(SOME_CONN_HEADER, "should be deleted")
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(get_req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    let mutable body_bytes: [byte] = nil
    (body_bytes, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("reading body: %v", err)
    }
    {
        let got = body_bytes as string
        let want = BACKEND_RESPONSE
        if got != want {
            t.common.errorf("got body %q; want %q", got, want)
        }
    }
    {
        let c = res.header.get("Connection")
        if c != "" {
            t.common.errorf("handler got header %q = %q; want empty", "Connection", c)
        }
    }
    {
        let c = res.header.get(SOME_CONN_HEADER)
        if c != "" {
            t.common.errorf("handler got header %q = %q; want empty", SOME_CONN_HEADER, c)
        }
    }
}

export function test_x_forwarded_for(mutable t: &testing::T) {
    const PREV_FORWARDED_FOR = "client ip"
    const BACKEND_RESPONSE = "I am the backend"
    const BACKEND_STATUS = 404
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        if r.header.get("X-Forwarded-For") == "" {
            t.common.errorf("didn't get X-Forwarded-For header")
        }
        if not strings::contains(r.header.get("X-Forwarded-For"), PREV_FORWARDED_FOR) {
            t.common.errorf("X-Forwarded-For didn't contain prior data")
        }
        w.write_header(BACKEND_STATUS)
        w.write(BACKEND_RESPONSE as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let proxy_handler = new_single_host_reverse_proxy(backend_url)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (mutable get_req, _) = http::new_request("GET", frontend.url, nil)
    get_req.header.set("Connection", "close")
    get_req.header.set("X-Forwarded-For", PREV_FORWARDED_FOR)
    get_req.close = true
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(get_req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    {
        let g = res.status_code
        let e = BACKEND_STATUS
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    let (body_bytes, _) = io::read_all(res.body)
    {
        let g = body_bytes as string
        let e = BACKEND_RESPONSE
        if g != e {
            t.common.errorf("got body %q; expected %q", g, e)
        }
    }
}

// Issue 38079: don't append to X-Forwarded-For if it's present but nil
export function test_x_forwarded_for_omit(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        {
            let v = r.header.get("X-Forwarded-For")
            if v != "" {
                t.common.errorf("got X-Forwarded-For header: %q", v)
            }
        }
        w.write("hi" as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let old_director = proxy_handler.director
    proxy_handler.director = function(mutable r: &http::Request) {
        r.header["X-Forwarded-For"] = nil
        old_director(r)
    }
    let (mutable get_req, _) = http::new_request("GET", frontend.url, nil)
    get_req.host = "some-name"
    get_req.close = true
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(get_req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    res.body.close()
}

export function test_reverse_proxy_rewrite_strips_forwarded(mutable t: &testing::T) {
    let headers = ["Forwarded", "X-Forwarded-For", "X-Forwarded-Host", "X-Forwarded-Proto"]
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        for h in headers {
            {
                let v = r.header.get(h)
                if v != "" {
                    t.common.errorf("got %v header: %q", h, v)
                }
            }
        }
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let proxy_handler = &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
        r.set_url(backend_url)
    } }
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (mutable get_req, _) = http::new_request("GET", frontend.url, nil)
    get_req.host = "some-name"
    get_req.close = true
    for h in headers {
        get_req.header.set(h, "x")
    }
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(get_req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    res.body.close()
}

let proxy_query_tests: [struct { base_suffix: string, req_suffix: string, want: string }] = [struct { base_suffix: string, req_suffix: string, want: string } { base_suffix: "", req_suffix: "", want: "" }, struct { base_suffix: string, req_suffix: string, want: string } { base_suffix: "?sta=tic", req_suffix: "?us=er", want: "sta=tic&us=er" }, struct { base_suffix: string, req_suffix: string, want: string } { base_suffix: "", req_suffix: "?us=er", want: "us=er" }, struct { base_suffix: string, req_suffix: string, want: string } { base_suffix: "?sta=tic", req_suffix: "", want: "sta=tic" }]

export function test_reverse_proxy_query(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("X-Got-Query", r.url.raw_query)
        w.write("hi" as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    for (i, tt) in proxy_query_tests {
        let (backend_url, mutable err) = url::parse(backend.url + tt.base_suffix)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable frontend = httptest::new_server(new_single_host_reverse_proxy(backend_url))
        let (mutable req, _) = http::new_request("GET", frontend.url + tt.req_suffix, nil)
        req.close = true
        let mutable res: &http::Response = nil
        (res, err) = frontend.client().do(req)
        if err != nil {
            t.common.fatalf("%d. Get: %v", i, err)
        }
        {
            let g = res.header.get("X-Got-Query")
            let e = tt.want
            if g != e {
                t.common.errorf("%d. got query %q; expected %q", i, g, e)
            }
        }
        res.body.close()
        frontend.close()
    }
}

export function test_reverse_proxy_flush_interval(mutable t: &testing::T) {
    const EXPECTED = "hi"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write(EXPECTED as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.flush_interval = time::MICROSECOND
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (mutable req, _) = http::new_request("GET", frontend.url, nil)
    req.close = true
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    {
        let (body_bytes, _) = io::read_all(res.body)
        if body_bytes as string != EXPECTED {
            t.common.errorf("got body %q; expected %q", body_bytes, EXPECTED)
        }
    }
}

struct MockFlusher {
    export response_writer: http::ResponseWriter,
    flushed: boolean,
}

export function (self_recv: MockFlusher).header() -> http::Header {
    return self_recv.response_writer.header()
}

export function (self_recv: MockFlusher).write(p_0: [byte]) -> (integer, Error) {
    return self_recv.response_writer.write(p_0)
}

export function (self_recv: MockFlusher).write_header(status_code: integer) {
    self_recv.response_writer.write_header(status_code)
}

export function (mutable m: &MockFlusher).flush() {
    m.flushed = true
}

struct WrappedRW {
    export response_writer: http::ResponseWriter,
}

export function (self_recv: WrappedRW).header() -> http::Header {
    return self_recv.response_writer.header()
}

export function (self_recv: WrappedRW).write(p_0: [byte]) -> (integer, Error) {
    return self_recv.response_writer.write(p_0)
}

export function (self_recv: WrappedRW).write_header(status_code: integer) {
    self_recv.response_writer.write_header(status_code)
}

export function (w: &WrappedRW).unwrap() -> http::ResponseWriter {
    return w.response_writer
}

export function test_reverse_proxy_response_controller_flush_interval(mutable t: &testing::T) {
    const EXPECTED = "hi"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write(EXPECTED as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable mf = &MockFlusher {}
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.flush_interval = -1
    let proxy_with_middleware = function(mutable w: http::ResponseWriter, r: &http::Request) {
        mf.response_writer = w
        w = &WrappedRW { response_writer: mf }
        proxy_handler.serve_http(w, r)
    } as http::HandlerFunc
    let mutable frontend = httptest::new_server(proxy_with_middleware)
    defer frontend.close()
    let (mutable req, _) = http::new_request("GET", frontend.url, nil)
    req.close = true
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    {
        let (body_bytes, _) = io::read_all(res.body)
        if body_bytes as string != EXPECTED {
            t.common.errorf("got body %q; expected %q", body_bytes, EXPECTED)
        }
    }
    if not mf.flushed {
        t.common.errorf("response writer was not flushed")
    }
}

export function test_reverse_proxy_flush_interval_headers(mutable t: &testing::T) {
    const EXPECTED = "hi"
    let stop_ch = Channel<struct {}>::new()
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.header().add("MyHeader", EXPECTED)
        w.write_header(200)
        (assert_as<http::Flusher>(w)).flush()
        stop_ch.receive()
    } as http::HandlerFunc)
    defer backend.close()
    defer stop_ch.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.flush_interval = time::MICROSECOND
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (mutable req, _) = http::new_request("GET", frontend.url, nil)
    req.close = true
    let (ctx, cancel) = context::with_timeout(req.context(), 10 * time::SECOND)
    defer cancel()
    req = req.with_context(ctx)
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    if res.header.get("MyHeader") != EXPECTED {
        t.common.errorf("got header %q; expected %q", res.header.get("MyHeader"), EXPECTED)
    }
}

export function test_reverse_proxy_cancellation(mutable t: &testing::T) {
    const BACKEND_RESPONSE = "I am the backend"
    let req_in_flight = Channel<struct {}>::new()
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        req_in_flight.close()
        wait race {
            time::after(10 * time::SECOND).receive() => {
                t.common.error("Handler never saw CloseNotify")
                return
            }
            (assert_as<http::CloseNotifier>(w)).close_notify().receive() => {
            }
        }
        w.write_header(http::STATUS_OK)
        w.write(BACKEND_RESPONSE as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    backend.config.error_log = log::new(io::discard, "", 0)
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let mutable frontend_client = frontend.client()
    let (get_req, _) = http::new_request("GET", frontend.url, nil)
    concurrently { function() {
        req_in_flight.receive()
        (assert_as<&http::Transport>(frontend_client.transport)).cancel_request(get_req)
    }() }
    let mutable res: &http::Response = nil
    (res, err) = frontend_client.do(get_req)
    if res != nil {
        t.common.errorf("got response %v; want nil", res.status)
    }
    if err == nil {
        t.common.error("Server.Client().Do() returned nil error; want non-nil error")
    }
}

function req(mutable t: &testing::T, v: string) -> &http::Request {
    let (req, err) = http::read_request(bufio::new_reader(strings::new_reader(v)))
    if err != nil {
        t.common.fatal(err)
    }
    return req
}

// Issue 12344
export function test_nil_body(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write("hi" as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let mutable frontend = httptest::new_server(function(w: http::ResponseWriter, _: &http::Request) {
        let (back_url, _) = url::parse(backend.url)
        let mutable rp = new_single_host_reverse_proxy(back_url)
        let mutable r = req(t, "GET / HTTP/1.0\r\n\r\n")
        r.body = nil
        rp.serve_http(w, r)
    } as http::HandlerFunc)
    defer frontend.close()
    let (res, mutable err) = http::get(frontend.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    if slurp as string != "hi" {
        t.common.errorf("Got %q; want %q", slurp, "hi")
    }
}

// Issue 15524
export function test_user_agent_header(mutable t: &testing::T) {
    let mutable got_ua: string = ""
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        got_ua = r.header.get("User-Agent")
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = &ReverseProxy {}
    proxy_handler.error_log = log::new(io::discard, "", 0)
    proxy_handler.director = function(mutable req: &http::Request) {
        req.url = backend_url
    }
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let mutable frontend_client = frontend.client()
    for sent_ua in ["explicit UA", ""] {
        let (mutable get_req, _) = http::new_request("GET", frontend.url, nil)
        get_req.header.set("User-Agent", sent_ua)
        get_req.close = true
        let (res, err) = frontend_client.do(get_req)
        if err != nil {
            t.common.fatalf("Get: %v", err)
        }
        res.body.close()
        {
            let got = got_ua
            let want = sent_ua
            if got != want {
                t.common.errorf("got forwarded User-Agent %q, want %q", got, want)
            }
        }
    }
}

struct BufferPool_inner {
    get_field: () -> [byte],
    put_field: ([byte]) -> unit,
}

export function (bp: BufferPool_inner).get() -> [byte] {
    return bp.get_field()
}

export function (bp: BufferPool_inner).put(v: [byte]) {
    bp.put_field(v)
}

export function test_reverse_proxy_get_put_buffer(mutable t: &testing::T) {
    const MSG = "hi"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, MSG)
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable mu = sync::Mutex {}
    let mutable log: [string] = nil
    let add_log = function(event: string) {
        mu.lock()
        defer mu.unlock()
        log = log.appending(event)
    }
    let mutable rp = new_single_host_reverse_proxy(backend_url)
    const SIZE = 1234
    rp.buffer_pool = BufferPool_inner { get_field: function() -> [byte] {
        add_log("getBuf")
        return ([byte])::with_length(SIZE)
    }, put_field: function(p: [byte]) {
        add_log("putBuf-" + strconv::itoa(p.length()))
    } }
    let mutable frontend = httptest::new_server(rp)
    defer frontend.close()
    let (mutable req, _) = http::new_request("GET", frontend.url, nil)
    req.close = true
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatalf("reading body: %v", err)
    }
    if slurp as string != MSG {
        t.common.errorf("msg = %q; want %q", slurp, MSG)
    }
    let want_log = ["getBuf", "putBuf-" + strconv::itoa(SIZE)]
    mu.lock()
    defer mu.unlock()
    if not slices::equal(log, want_log) {
        t.common.errorf("Log events = %q; want %q", log, want_log)
    }
}

export function test_reverse_proxy_post(mutable t: &testing::T) {
    const BACKEND_RESPONSE = "I am the backend"
    const BACKEND_STATUS = 200
    let request_body = bytes::repeat("a" as [byte], 1 << 20)
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        let (slurp, err) = io::read_all(r.body)
        if err != nil {
            t.common.errorf("Backend body read = %v", err)
        }
        if slurp.length() != request_body.length() {
            t.common.errorf("Backend read %d request body bytes; want %d", slurp.length(), request_body.length())
        }
        if not bytes::equal(slurp, request_body) {
            t.common.error("Backend read wrong request body.")
        }
        w.write(BACKEND_RESPONSE as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let proxy_handler = new_single_host_reverse_proxy(backend_url)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (post_req, _) = http::new_request("POST", frontend.url, bytes::new_reader(request_body))
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().do(post_req)
    if err != nil {
        t.common.fatalf("Do: %v", err)
    }
    defer res.body.close()
    {
        let g = res.status_code
        let e = BACKEND_STATUS
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    let (body_bytes, _) = io::read_all(res.body)
    {
        let g = body_bytes as string
        let e = BACKEND_RESPONSE
        if g != e {
            t.common.errorf("got body %q; expected %q", g, e)
        }
    }
}

export type RoundTripperFunc = (&http::Request) -> (&http::Response, Error)

export function (fn: RoundTripperFunc).round_trip(req: &http::Request) -> (&http::Response, Error) {
    return fn(req)
}

// Issue 16036: send a Request with a nil Body when possible
export function test_reverse_proxy_nil_body(mutable t: &testing::T) {
    let (backend_url, _) = url::parse("http://fake.tld/")
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    proxy_handler.transport = function(req: &http::Request) -> (&http::Response, Error) {
        if req.body != nil {
            t.common.error("Body != nil; want a nil Body")
        }
        return (nil, errors::new("done testing the interesting part; so force a 502 Gateway error"))
    } as RoundTripperFunc
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (res, err) = frontend.client().get(frontend.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.status_code != 502 {
        t.common.errorf("status code = %v; want 502 (Gateway Error)", res.status)
    }
}

// Issue 33142: always allocate the request headers
export function test_reverse_proxy_allocated_header(mutable t: &testing::T) {
    let mutable proxy_handler = &ReverseProxy {}
    proxy_handler.error_log = log::new(io::discard, "", 0)
    proxy_handler.director = function(_: &http::Request) {
    }
    proxy_handler.transport = function(req: &http::Request) -> (&http::Response, Error) {
        if req.header == nil {
            t.common.error("Header == nil; want a non-nil Header")
        }
        return (nil, errors::new("done testing the interesting part; so force a 502 Gateway error"))
    } as RoundTripperFunc
    proxy_handler.serve_http(httptest::new_recorder(), &http::Request {
        method: "GET",
        url: &url::URL { scheme: "http", host: "fake.tld", path: "/" },
        proto: "HTTP/1.0",
        proto_major: 1,
    })
}

// Issue 14237. Test ModifyResponse and that an error from it
// causes the proxy to return StatusBadGateway, or StatusOK otherwise.
export function test_reverse_proxy_modify_response(mutable t: &testing::T) {
    let mutable backend_server = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.header().add("X-Hit-Mod", fmt::sprintf("%v", r.url.path == "/mod"))
    } as http::HandlerFunc)
    defer backend_server.close()
    let (rp_url, _) = url::parse(backend_server.url)
    let mutable rproxy = new_single_host_reverse_proxy(rp_url)
    rproxy.error_log = log::new(io::discard, "", 0)
    rproxy.modify_response = function(resp: &http::Response) -> Error {
        if resp.header.get("X-Hit-Mod") != "true" {
            return fmt::errorf("tried to by-pass proxy")
        }
        return nil
    }
    let mutable frontend_proxy = httptest::new_server(rproxy)
    defer frontend_proxy.close()
    let tests: [struct { url: string, want_code: integer }] = [struct { url: string, want_code: integer } { url: frontend_proxy.url + "/mod", want_code: http::STATUS_OK }, struct { url: string, want_code: integer } { url: frontend_proxy.url + "/schedule", want_code: http::STATUS_BAD_GATEWAY }]
    for (i, tt) in tests {
        let (resp, err) = http::get(tt.url)
        if err != nil {
            t.common.fatalf("failed to reach proxy: %v", err)
        }
        {
            let g = resp.status_code
            let e = tt.want_code
            if g != e {
                t.common.errorf("#%d: got res.StatusCode %d; expected %d", i, g, e)
            }
        }
        resp.body.close()
    }
}

struct FailingRoundTripper {}

export function (FailingRoundTripper).round_trip(_: &http::Request) -> (&http::Response, Error) {
    return (nil, errors::new("some error"))
}

struct StaticResponseRoundTripper {
    res: &http::Response,
}

export function (rt: StaticResponseRoundTripper).round_trip(_: &http::Request) -> (&http::Response, Error) {
    return (rt.res, nil)
}

export function test_reverse_proxy_error_handler(mutable t: &testing::T) {
    let tests: [struct { name: string, want_code: integer, error_handler: (http::ResponseWriter, &http::Request, Error) -> unit, transport: http::RoundTripper, modify_response: (&http::Response) -> Error }] = [struct { name: string, want_code: integer, error_handler: (http::ResponseWriter, &http::Request, Error) -> unit, transport: http::RoundTripper, modify_response: (&http::Response) -> Error } { name: "default", want_code: http::STATUS_BAD_GATEWAY }, struct { name: string, want_code: integer, error_handler: (http::ResponseWriter, &http::Request, Error) -> unit, transport: http::RoundTripper, modify_response: (&http::Response) -> Error } { name: "errorhandler", want_code: http::STATUS_TEAPOT, error_handler: function(rw: http::ResponseWriter, req: &http::Request, err: Error) {
        rw.write_header(http::STATUS_TEAPOT)
    } }, struct { name: string, want_code: integer, error_handler: (http::ResponseWriter, &http::Request, Error) -> unit, transport: http::RoundTripper, modify_response: (&http::Response) -> Error } {
        name: "modifyresponse_noerr",
        transport: StaticResponseRoundTripper { res: &http::Response { status_code: 345, body: http::no_body } },
        modify_response: function(mutable res: &http::Response) -> Error {
            res.status_code += 1
            return nil
        },
        error_handler: function(rw: http::ResponseWriter, req: &http::Request, err: Error) {
            rw.write_header(http::STATUS_TEAPOT)
        },
        want_code: 346,
    }, struct { name: string, want_code: integer, error_handler: (http::ResponseWriter, &http::Request, Error) -> unit, transport: http::RoundTripper, modify_response: (&http::Response) -> Error } {
        name: "modifyresponse_err",
        transport: StaticResponseRoundTripper { res: &http::Response { status_code: 345, body: http::no_body } },
        modify_response: function(mutable res: &http::Response) -> Error {
            res.status_code += 1
            return errors::new("some error to trigger errorHandler")
        },
        error_handler: function(rw: http::ResponseWriter, req: &http::Request, err: Error) {
            rw.write_header(http::STATUS_TEAPOT)
        },
        want_code: http::STATUS_TEAPOT,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let target = &url::URL { scheme: "http", host: "dummy.tld", path: "/" }
            let mutable rproxy = new_single_host_reverse_proxy(target)
            rproxy.transport = tt.transport
            rproxy.modify_response = tt.modify_response
            if rproxy.transport == nil {
                rproxy.transport = FailingRoundTripper {}
            }
            rproxy.error_log = log::new(io::discard, "", 0)
            if tt.error_handler != nil {
                rproxy.error_handler = tt.error_handler
            }
            let mutable frontend_proxy = httptest::new_server(rproxy)
            defer frontend_proxy.close()
            let (resp, err) = http::get(frontend_proxy.url + "/test")
            if err != nil {
                t.common.fatalf("failed to reach proxy: %v", err)
            }
            {
                let g = resp.status_code
                let e = tt.want_code
                if g != e {
                    t.common.errorf("got res.StatusCode %d; expected %d", g, e)
                }
            }
            resp.body.close()
        })
    }
}

// Issue 16659: log errors from short read
export function test_reverse_proxy_copy_buffer(mutable t: &testing::T) {
    let mutable backend_server = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        let out = "this call was relayed by the reverse proxy"
        w.header().set("Content-Length", fmt::sprintf("%d", out.length() * 2))
        fmt::fprintln(w, out)
    } as http::HandlerFunc)
    defer backend_server.close()
    let (rp_url, mutable err) = url::parse(backend_server.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_log = bytes::Buffer {}
    let mutable rproxy = new_single_host_reverse_proxy(rp_url)
    rproxy.error_log = log::new(&proxy_log, "", log::LSHORTFILE)
    let donec = Channel<boolean>::new(1)
    let mutable frontend_proxy = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        defer function() {
            donec.send(true)
        }()
        rproxy.serve_http(w, r)
    } as http::HandlerFunc)
    defer frontend_proxy.close()
    {
        (_, err) = frontend_proxy.client().get(frontend_proxy.url)
        if err == nil {
            t.common.fatalf("want non-nil error")
        }
    }
    donec.receive()
    let expected = ["EOF", "read"]
    for phrase in expected {
        if not bytes::contains(proxy_log.bytes(), phrase as [byte]) {
            t.common.errorf("expected log to contain phrase %q", phrase)
        }
    }
}

struct StaticTransport {
    res: &http::Response,
}

export function (t: &StaticTransport).round_trip(r: &http::Request) -> (&http::Response, Error) {
    return (t.res, nil)
}

export function benchmark_serve_http(mutable b: &testing::B) {
    let res = &http::Response { status_code: 200, body: io::nop_closer(strings::new_reader("")) }
    let mutable proxy = &ReverseProxy { director: function(_: &http::Request) {
    }, transport: &StaticTransport { res: res } }
    let w = httptest::new_recorder()
    let r = httptest::new_request("GET", "/", nil)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            proxy.serve_http(w, r)
            i += 1
        }
    }
}

export function test_serve_http_deep_copy(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write("Hello Gopher!" as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    struct Result {
        before: string,
        after: string,
    }
    let result_chan = Channel<Result>::new(1)
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    let mutable frontend = httptest::new_server(function(w: http::ResponseWriter, mutable r: &http::Request) {
        let before = r.url.string()
        proxy_handler.serve_http(w, r)
        let after = r.url.string()
        result_chan.send(Result { before: before, after: after })
    } as http::HandlerFunc)
    defer frontend.close()
    let want = Result { before: "/", after: "/" }
    let mutable res: &http::Response = nil
    (res, err) = frontend.client().get(frontend.url)
    if err != nil {
        t.common.fatalf("Do: %v", err)
    }
    res.body.close()
    let got = result_chan.receive()
    if got != want {
        t.common.errorf("got = %+v; want = %+v", got, want)
    }
}

// Issue 18327: verify we always do a deep copy of the Request.Header map
// before any mutations.
export function test_clones_request_headers(mutable t: &testing::T) {
    log::set_output(io::discard)
    defer log::set_output(os::stderr)
    let (mutable req, _) = http::new_request("GET", "http://foo.tld/", nil)
    req.remote_addr = "1.2.3.4:56789"
    let mutable rp = &ReverseProxy { director: function(req: &http::Request) {
        req.header.set("From-Director", "1")
    }, transport: function(req: &http::Request) -> (&http::Response, Error) {
        {
            let v = req.header.get("From-Director")
            if v != "1" {
                t.common.errorf("From-Directory value = %q; want 1", v)
            }
        }
        return (nil, io::eof)
    } as RoundTripperFunc_inner }
    rp.serve_http(httptest::new_recorder(), req)
    for h in ["From-Director", "X-Forwarded-For"] {
        if req.header.get(h) != "" {
            t.common.errorf("%v header mutation modified caller's request", h)
        }
    }
}

type RoundTripperFunc_inner = (&http::Request) -> (&http::Response, Error)

export function (fn: RoundTripperFunc_inner).round_trip(req: &http::Request) -> (&http::Response, Error) {
    return fn(req)
}

export function test_modify_response_closes_body(mutable t: &testing::T) {
    let (mutable req, _) = http::new_request("GET", "http://foo.tld/", nil)
    req.remote_addr = "1.2.3.4:56789"
    let close_check = &CheckCloser {}
    let mutable log_buf = &strings::Builder {}
    let out_err = errors::new("ModifyResponse error")
    let mutable rp = &ReverseProxy {
        director: function(req: &http::Request) {
        },
        transport: &StaticTransport { res: &http::Response { status_code: 200, body: close_check } },
        error_log: log::new(log_buf, "", 0),
        modify_response: function(_: &http::Response) -> Error {
            return out_err
        },
    }
    let mutable rec = httptest::new_recorder()
    rp.serve_http(rec, req)
    let res = rec.result()
    {
        let g = res.status_code
        let e = http::STATUS_BAD_GATEWAY
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    if not close_check.closed {
        t.common.errorf("body should have been closed")
    }
    {
        let g = log_buf.string()
        let e = out_err.error()
        if not strings::contains(g, e) {
            t.common.errorf("ErrorLog %q does not contain %q", g, e)
        }
    }
}

struct CheckCloser {
    closed: boolean,
}

export function (mutable cc: &CheckCloser).close() -> Error {
    cc.closed = true
    return nil
}

export function (cc: &CheckCloser).read(b: [byte]) -> (integer, Error) {
    return (b.length(), nil)
}

// Issue 23643: panic on body copy error
export function test_reverse_proxy_panic_body_error(mutable t: &testing::T) {
    log::set_output(io::discard)
    defer log::set_output(os::stderr)
    let mutable backend_server = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        let out = "this call was relayed by the reverse proxy"
        w.header().set("Content-Length", fmt::sprintf("%d", out.length() * 2))
        fmt::fprintln(w, out)
    } as http::HandlerFunc)
    defer backend_server.close()
    let (rp_url, err) = url::parse(backend_server.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable rproxy = new_single_host_reverse_proxy(rp_url)
    defer function() {
        let err = recover()
        if err == nil {
            t.common.fatal("handler should have panicked")
        }
        if err != http::err_abort_handler {
            t.common.fatal("expected ErrAbortHandler, got", err)
        }
    }()
    let (req, _) = http::new_request("GET", "http://foo.tld/", nil)
    rproxy.serve_http(httptest::new_recorder(), req)
}

// Issue #46866: panic without closing incoming request body causes a panic
export function test_reverse_proxy_panic_closes_incoming_body(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        let out = "this call was relayed by the reverse proxy"
        w.header().set("Content-Length", fmt::sprintf("%d", out.length() * 2))
        fmt::fprintln(w, out)
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let frontend_client = frontend.client()
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 2 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                {
                    let mutable j = 0
                    while j < 10 {
                        const REQ_LEN = 6 * 1024 * 1024
                        let (mutable req, _) = http::new_request("POST", frontend.url, &io::LimitedReader { r: 'x' as NeverEnding, n: REQ_LEN })
                        req.content_length = REQ_LEN
                        let (resp, _) = frontend_client.transport.round_trip(req)
                        if resp != nil {
                            io::copy(io::discard, resp.body)
                            resp.body.close()
                        }
                        j += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_select_flush_interval(mutable t: &testing::T) {
    let tests: [struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration }] = [struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "default",
        res: &http::Response {},
        p: &ReverseProxy { flush_interval: 123 },
        want: 123,
    }, struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "server-sent events overrides non-zero",
        res: &http::Response { header: { "Content-Type": ["text/event-stream"] } },
        p: &ReverseProxy { flush_interval: 123 },
        want: -1,
    }, struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "server-sent events overrides zero",
        res: &http::Response { header: { "Content-Type": ["text/event-stream"] } },
        p: &ReverseProxy { flush_interval: 0 },
        want: -1,
    }, struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "server-sent events with media-type parameters overrides non-zero",
        res: &http::Response { header: { "Content-Type": ["text/event-stream;charset=utf-8"] } },
        p: &ReverseProxy { flush_interval: 123 },
        want: -1,
    }, struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "server-sent events with media-type parameters overrides zero",
        res: &http::Response { header: { "Content-Type": ["text/event-stream;charset=utf-8"] } },
        p: &ReverseProxy { flush_interval: 0 },
        want: -1,
    }, struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "Content-Length: -1, overrides non-zero",
        res: &http::Response { content_length: -1 },
        p: &ReverseProxy { flush_interval: 123 },
        want: -1,
    }, struct { name: string, p: &ReverseProxy, res: &http::Response, want: time::Duration } {
        name: "Content-Length: -1, overrides zero",
        res: &http::Response { content_length: -1 },
        p: &ReverseProxy { flush_interval: 0 },
        want: -1,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let got = tt.p.flush_interval(tt.res)
            if got != tt.want {
                t.common.errorf("flushLatency = %v; want %v", got, tt.want)
            }
        })
    }
}

export function test_reverse_proxy_web_socket(mutable t: &testing::T) {
    let mutable backend_server = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        if upgrade_type(r.header) != "websocket" {
            t.common.error("unexpected backend request")
            http::error(w, "unexpected request", 400)
            return
        }
        let (c, _, err) = (assert_as<http::Hijacker>(w)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        defer c.close()
        io::write_string(c, "HTTP/1.1 101 Switching Protocols\r\nConnection: upgrade\r\nUpgrade: WebSocket\r\n\r\n")
        let mutable bs = bufio::new_scanner(c)
        if not bs.scan() {
            t.common.errorf("backend failed to read line from client: %v", bs.err())
            return
        }
        fmt::fprintf(c, "backend got %q\n", bs.text())
    } as http::HandlerFunc)
    defer backend_server.close()
    let (back_url, _) = url::parse(backend_server.url)
    let mutable rproxy = new_single_host_reverse_proxy(back_url)
    rproxy.error_log = log::new(io::discard, "", 0)
    rproxy.modify_response = function(res: &http::Response) -> Error {
        res.header.add("X-Modified", "true")
        return nil
    }
    let handler = function(rw: http::ResponseWriter, req: &http::Request) {
        rw.header().set("X-Header", "X-Value")
        rproxy.serve_http(rw, req)
        {
            let got = rw.header().get("X-Modified")
            let want = "true"
            if got != want {
                t.common.errorf("response writer X-Modified header = %q; want %q", got, want)
            }
        }
    } as http::HandlerFunc
    let mutable frontend_proxy = httptest::new_server(handler)
    defer frontend_proxy.close()
    let (req, _) = http::new_request("GET", frontend_proxy.url, nil)
    req.header.set("Connection", "Upgrade")
    req.header.set("Upgrade", "websocket")
    let mutable c = frontend_proxy.client()
    let (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    if res.status_code != 101 {
        t.common.fatalf("status = %v; want 101", res.status)
    }
    let mutable got = res.header.get("X-Header")
    let mutable want = "X-Value"
    if got != want {
        t.common.errorf("Header(XHeader) = %q; want %q", got, want)
    }
    if not ascii::equal_fold(upgrade_type(res.header), "websocket") {
        t.common.fatalf("not websocket upgrade; got %#v", res.header)
    }
    let (rwc, ok) = try_as<io::ReadWriteCloser>(res.body)
    if not ok {
        t.common.fatalf("response body is of type %T; does not implement ReadWriteCloser", res.body)
    }
    defer rwc.close()
    {
        let got = res.header.get("X-Modified")
        let want = "true"
        if got != want {
            t.common.errorf("response X-Modified header = %q; want %q", got, want)
        }
    }
    io::write_string(rwc, "Hello\n")
    let mutable bs = bufio::new_scanner(rwc)
    if not bs.scan() {
        t.common.fatalf("Scan: %v", bs.err())
    }
    got = bs.text()
    want = "backend got \"Hello\""
    if got != want {
        t.common.errorf("got %#q, want %#q", got, want)
    }
}

export function test_reverse_proxy_web_socket_cancellation(mutable t: &testing::T) {
    let n = 5
    let trigger_cancel_ch = Channel<boolean>::new(n)
    let nth_response = function(i: integer) -> string {
        return fmt::sprintf("backend response #%d\n", i)
    }
    let terminal_msg = "final message"
    let mutable cst = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        {
            let g = upgrade_type(r.header)
            let ws = "websocket"
            if g != ws {
                t.common.errorf("Unexpected upgrade type %q, want %q", g, ws)
                http::error(w, "Unexpected request", 400)
                return
            }
        }
        let (conn, mutable bufrw, err) = (assert_as<http::Hijacker>(w)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        let upgrade_msg = "HTTP/1.1 101 Switching Protocols\r\nConnection: upgrade\r\nUpgrade: WebSocket\r\n\r\n"
        {
            let (_, err) = io::write_string(conn, upgrade_msg)
            if err != nil {
                t.common.error(err)
                return
            }
        }
        {
            let (_, _, err) = bufrw.reader.read_line()
            if err != nil {
                t.common.errorf("Failed to read line from client: %v", err)
                return
            }
        }
        {
            let mutable i = 0
            while i < n {
                {
                    let (_, err) = bufrw.writer.write_string(nth_response(i))
                    if err != nil {
                        wait race {
                            trigger_cancel_ch.receive() => {
                            }
                            _ => {
                                t.common.errorf("Writing response #%d failed: %v", i, err)
                            }
                        }
                        return
                    }
                }
                bufrw.writer.flush()
                time::sleep(time::SECOND)
                i += 1
            }
        }
        {
            let (_, err) = bufrw.writer.write_string(terminal_msg)
            if err != nil {
                wait race {
                    trigger_cancel_ch.receive() => {
                    }
                    _ => {
                        t.common.errorf("Failed to write terminal message: %v", err)
                    }
                }
            }
        }
        bufrw.writer.flush()
    } as http::HandlerFunc)
    defer cst.close()
    let (backend_url, _) = url::parse(cst.url)
    let mutable rproxy = new_single_host_reverse_proxy(backend_url)
    rproxy.error_log = log::new(io::discard, "", 0)
    rproxy.modify_response = function(res: &http::Response) -> Error {
        res.header.add("X-Modified", "true")
        return nil
    }
    let handler = function(rw: http::ResponseWriter, mutable req: &http::Request) {
        rw.header().set("X-Header", "X-Value")
        let (ctx, cancel) = context::with_cancel(req.context())
        concurrently { function() {
            trigger_cancel_ch.receive()
            cancel()
        }() }
        rproxy.serve_http(rw, req.with_context(ctx))
    } as http::HandlerFunc
    let mutable frontend_proxy = httptest::new_server(handler)
    defer frontend_proxy.close()
    let (req, _) = http::new_request("GET", frontend_proxy.url, nil)
    req.header.set("Connection", "Upgrade")
    req.header.set("Upgrade", "websocket")
    let (res, err) = frontend_proxy.client().do(req)
    if err != nil {
        t.common.fatalf("Dialing to frontend proxy: %v", err)
    }
    defer res.body.close()
    {
        let g = res.status_code
        let w = 101
        if g != w {
            t.common.fatalf("Switching protocols failed, got: %d, want: %d", g, w)
        }
    }
    {
        let g = res.header.get("X-Header")
        let w = "X-Value"
        if g != w {
            t.common.errorf("X-Header mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
    {
        let g = upgrade_type(res.header)
        let w = "websocket"
        if not ascii::equal_fold(g, w) {
            t.common.fatalf("Upgrade header mismatch\n\tgot:  %q\n\twant: %q", g, w)
        }
    }
    let (rwc, ok) = try_as<io::ReadWriteCloser>(res.body)
    if not ok {
        t.common.fatalf("Response body type mismatch, got %T, want io.ReadWriteCloser", res.body)
    }
    {
        let got = res.header.get("X-Modified")
        let want = "true"
        if got != want {
            t.common.errorf("response X-Modified header = %q; want %q", got, want)
        }
    }
    {
        let (_, err) = io::write_string(rwc, "Hello\n")
        if err != nil {
            t.common.fatalf("Failed to write first message: %v", err)
        }
    }
    let mutable br = bufio::new_reader(rwc)
    loop {
        let (line, err) = br.read_string('\n')
        when {
            line == terminal_msg => {
                t.common.fatalf("The websocket request was not canceled, unfortunately!")
            }
            err == io::eof => {
                return
            }
            err != nil => {
                t.common.fatalf("Unexpected error: %v", err)
            }
            line == nth_response(0) => {
                trigger_cancel_ch.close()
            }
        }
    }
}

export function test_reverse_proxy_web_socket_half_tcp(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let must_read = function(mutable t: &testing::T, mutable conn: &net::TCPConn, msg: string) {
        let b = ([byte])::with_length(msg.length())
        {
            let (_, err) = conn.conn.read(b)
            if err != nil {
                t.common.errorf("failed to read: %v", err)
            }
        }
        {
            let got = b as string
            let want = msg
            if got != want {
                t.common.errorf("got %#q, want %#q", got, want)
            }
        }
    }
    let must_read_error = function(mutable t: &testing::T, mutable conn: &net::TCPConn, e: Error) {
        let b = ([byte])::with_length(1)
        {
            let (_, err) = conn.conn.read(b)
            if not errors::is(err, e) {
                t.common.errorf("failed to read error: %v", err)
            }
        }
    }
    let must_write = function(mutable t: &testing::T, mutable conn: &net::TCPConn, msg: string) {
        {
            let (_, err) = conn.conn.write(msg as [byte])
            if err != nil {
                t.common.errorf("failed to write: %v", err)
            }
        }
    }
    let must_close_read = function(mutable t: &testing::T, mutable conn: &net::TCPConn) {
        {
            let err = conn.close_read()
            if err != nil {
                t.common.errorf("failed to CloseRead: %v", err)
            }
        }
    }
    let must_close_write = function(mutable t: &testing::T, mutable conn: &net::TCPConn) {
        {
            let err = conn.close_write()
            if err != nil {
                t.common.errorf("failed to CloseWrite: %v", err)
            }
        }
    }
    let tests = {
        "server close read": function(t: &testing::T, cli: &net::TCPConn, srv: &net::TCPConn) {
            must_close_read(t, srv)
            must_write(t, srv, "server sends")
            must_read(t, cli, "server sends")
        },
        "server close write": function(t: &testing::T, cli: &net::TCPConn, srv: &net::TCPConn) {
            must_close_write(t, srv)
            must_write(t, cli, "client sends")
            must_read(t, srv, "client sends")
            must_read_error(t, cli, io::eof)
        },
        "client close read": function(t: &testing::T, cli: &net::TCPConn, srv: &net::TCPConn) {
            must_close_read(t, cli)
            must_write(t, cli, "client sends")
            must_read(t, srv, "client sends")
        },
        "client close write": function(t: &testing::T, cli: &net::TCPConn, srv: &net::TCPConn) {
            must_close_write(t, cli)
            must_write(t, srv, "server sends")
            must_read(t, cli, "server sends")
            must_read_error(t, srv, io::eof)
        },
    }
    for (name, test) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable srv: &net::TCPConn = nil
            let mutable backend_server = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
                {
                    let g = upgrade_type(r.header)
                    let ws = "websocket"
                    if g != ws {
                        t.common.fatalf("Unexpected upgrade type %q, want %q", g, ws)
                    }
                }
                let (conn, _, err) = (assert_as<http::Hijacker>(w)).hijack()
                if err != nil {
                    conn.close()
                    t.common.fatalf("hijack failed: %v", err)
                }
                let mutable ok: boolean = false
                {
                    (srv, ok) = try_as<&net::TCPConn>(conn)
                    if not ok {
                        conn.close()
                        t.common.fatal("conn is not a TCPConn")
                    }
                }
                let upgrade_msg = "HTTP/1.1 101 Switching Protocols\r\nConnection: upgrade\r\nUpgrade: WebSocket\r\n\r\n"
                {
                    let (_, err) = io::write_string(srv, upgrade_msg)
                    if err != nil {
                        srv.conn.close()
                        t.common.fatalf("backend upgrade failed: %v", err)
                    }
                }
            } as http::HandlerFunc)
            defer backend_server.close()
            let (backend_url, _) = url::parse(backend_server.url)
            let mutable rproxy = new_single_host_reverse_proxy(backend_url)
            rproxy.error_log = log::new(io::discard, "", 0)
            let mutable frontend_proxy = httptest::new_server(function(rw: http::ResponseWriter, req: &http::Request) {
                rproxy.serve_http(rw, req)
            } as http::HandlerFunc)
            defer frontend_proxy.close()
            let (frontend_url, _) = url::parse(frontend_proxy.url)
            let (addr, mutable err) = net::resolve_tcp_addr("tcp", frontend_url.host)
            if err != nil {
                t.common.fatalf("failed to resolve TCP address: %v", err)
            }
            let mutable cli: &net::TCPConn = nil
            (cli, err) = net::dial_tcp("tcp", nil, addr)
            if err != nil {
                t.common.fatalf("failed to dial TCP address: %v", err)
            }
            defer cli.conn.close()
            let (mutable req, _) = http::new_request("GET", frontend_proxy.url, nil)
            req.header.set("Connection", "Upgrade")
            req.header.set("Upgrade", "websocket")
            {
                let err = req.write(cli)
                if err != nil {
                    t.common.fatalf("failed to write request: %v", err)
                }
            }
            let br = bufio::new_reader(cli)
            let mutable resp: &http::Response = nil
            (resp, err) = http::read_response(br, &http::Request { method: "GET" })
            if err != nil {
                t.common.fatalf("failed to read response: %v", err)
            }
            if resp.status_code != 101 {
                t.common.fatalf("status code not 101: %v", resp.status_code)
            }
            if strings::to_lower(resp.header.get("Upgrade")) != "websocket" or strings::to_lower(resp.header.get("Connection")) != "upgrade" {
                t.common.fatalf("frontend upgrade failed")
            }
            defer srv.conn.close()
            test(t, cli, srv)
        })
    }
}

export function test_reverse_proxy_upgrade_no_close_write(mutable t: &testing::T) {
    let backend_done = Channel<struct {}>::new()
    let backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Connection", "upgrade")
        w.header().set("Upgrade", "u")
        w.write_header(101)
        let (conn, _, err) = http::new_response_controller(w).hijack()
        if err != nil {
            t.common.errorf("Hijack: %v", err)
        }
        io::copy(io::discard, conn)
        backend_done.close()
    } as http::HandlerFunc)
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.modify_response = function(mutable resp: &http::Response) -> Error {
        struct ReadWriteCloserOnly {
            export read_write_closer: io::ReadWriteCloser,
        }
        resp.body = ReadWriteCloserOnly { read_write_closer: assert_as<io::ReadWriteCloser>(resp.body) }
        return nil
    }
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (req, _) = http::new_request("GET", frontend.url, nil)
    req.header.set("Connection", "upgrade")
    req.header.set("Upgrade", "u")
    let mutable resp: &http::Response = nil
    (resp, err) = frontend.client().do(req)
    if err != nil {
        t.common.fatal(err)
    }
    resp.body.close()
    backend_done.receive()
}

export function test_unannounced_trailer(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(http::STATUS_OK)
        (assert_as<http::Flusher>(w)).flush()
        w.header().set(http::TRAILER_PREFIX + "X-Unannounced-Trailer", "unannounced_trailer_value")
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let mutable frontend_client = frontend.client()
    let mutable res: &http::Response = nil
    (res, err) = frontend_client.get(frontend.url)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    io::read_all(res.body)
    res.body.close()
    {
        let g = res.trailer.get("X-Unannounced-Trailer")
        let w = "unannounced_trailer_value"
        if g != w {
            t.common.errorf("Trailer(X-Unannounced-Trailer) = %q; want %q", g, w)
        }
    }
}

export function test_set_url(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write(r.host as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let proxy_handler = &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
        r.set_url(backend_url)
    } }
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let mutable frontend_client = frontend.client()
    let mutable res: &http::Response = nil
    (res, err) = frontend_client.get(frontend.url)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("Reading body: %v", err)
    }
    {
        let got = body as string
        let want = backend_url.host
        if got != want {
            t.common.errorf("backend got Host %q, want %q", got, want)
        }
    }
}

export function test_single_join_slash(mutable t: &testing::T) {
    let tests: [struct { slasha: string, slashb: string, expected: string }] = [
        struct { slasha: string, slashb: string, expected: string } { slasha: "https://www.google.com/", slashb: "/favicon.ico", expected: "https://www.google.com/favicon.ico" },
        struct { slasha: string, slashb: string, expected: string } { slasha: "https://www.google.com", slashb: "/favicon.ico", expected: "https://www.google.com/favicon.ico" },
        struct { slasha: string, slashb: string, expected: string } { slasha: "https://www.google.com", slashb: "favicon.ico", expected: "https://www.google.com/favicon.ico" },
        struct { slasha: string, slashb: string, expected: string } { slasha: "https://www.google.com", slashb: "", expected: "https://www.google.com/" },
        struct { slasha: string, slashb: string, expected: string } { slasha: "", slashb: "favicon.ico", expected: "/favicon.ico" }
    ]
    for tt in tests {
        {
            let got = single_joining_slash(tt.slasha, tt.slashb)
            if got != tt.expected {
                t.common.errorf("singleJoiningSlash(%q,%q) want %q got %q", tt.slasha, tt.slashb, tt.expected, got)
            }
        }
    }
}

export function test_join_url_path(mutable t: &testing::T) {
    let tests: [struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string }] = [struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string } {
        a: &url::URL { path: "/a/b" },
        b: &url::URL { path: "/c" },
        want_path: "/a/b/c",
        want_raw: "",
    }, struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string } {
        a: &url::URL { path: "/a/b", raw_path: "badpath" },
        b: &url::URL { path: "c" },
        want_path: "/a/b/c",
        want_raw: "/a/b/c",
    }, struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string } {
        a: &url::URL { path: "/a/b", raw_path: "/a%2Fb" },
        b: &url::URL { path: "/c" },
        want_path: "/a/b/c",
        want_raw: "/a%2Fb/c",
    }, struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string } {
        a: &url::URL { path: "/a/b", raw_path: "/a%2Fb" },
        b: &url::URL { path: "/c" },
        want_path: "/a/b/c",
        want_raw: "/a%2Fb/c",
    }, struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string } {
        a: &url::URL { path: "/a/b/", raw_path: "/a%2Fb%2F" },
        b: &url::URL { path: "c" },
        want_path: "/a/b//c",
        want_raw: "/a%2Fb%2F/c",
    }, struct { a: &url::URL, b: &url::URL, want_path: string, want_raw: string } {
        a: &url::URL { path: "/a/b/", raw_path: "/a%2Fb/" },
        b: &url::URL { path: "/c/d", raw_path: "/c%2Fd" },
        want_path: "/a/b/c/d",
        want_raw: "/a%2Fb/c%2Fd",
    }]
    for tt in tests {
        let (p, rp) = join_url_path(tt.a, tt.b)
        if p != tt.want_path or rp != tt.want_raw {
            t.common.errorf("joinURLPath(URL(%q,%q),URL(%q,%q)) want (%q,%q) got (%q,%q)", tt.a.path, tt.a.raw_path, tt.b.path, tt.b.raw_path, tt.want_path, tt.want_raw, p, rp)
        }
    }
}

export function test_reverse_proxy_rewrite_replaces_out(mutable t: &testing::T) {
    const CONTENT = "response_content"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write(CONTENT as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let proxy_handler = &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
        (r.out, _) = http::new_request("GET", backend.url, nil)
    } }
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let (res, err) = frontend.client().get(frontend.url)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    let (body, _) = io::read_all(res.body)
    {
        let got = body as string
        let want = CONTENT
        if got != want {
            t.common.errorf("got response %q, want %q", got, want)
        }
    }
}

export function test1xx_headers_not_modified_after_round_trip(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        {
            let mutable i = 0
            while i < 5 {
                w.write_header(103)
                i += 1
            }
        }
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    let mutable rw = &TestResponseWriter {}
    function() {
        let (mutable ctx, cancel) = context::with_cancel(context::background())
        defer cancel()
        ctx = httptrace::with_client_trace(ctx, &httptrace::ClientTrace { got1xx_response: function(code: integer, header: textproto::MIMEHeader) -> Error {
            cancel()
            return nil
        } })
        let (req, _) = http::new_request_with_context(ctx, "GET", "http://go.dev/", nil)
        proxy_handler.serve_http(rw, req)
    }()
    for _ in rw.header().keys() {
    }
}

export function test1xx_responses(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        let h = w.header()
        h.add("Link", "</style.css>; rel=preload; as=style")
        h.add("Link", "</script.js>; rel=preload; as=script")
        w.write_header(http::STATUS_EARLY_HINTS)
        h.add("Link", "</foo.js>; rel=preload; as=script")
        w.write_header(http::STATUS_PROCESSING)
        w.write("Hello" as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, mutable err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = new_single_host_reverse_proxy(backend_url)
    proxy_handler.error_log = log::new(io::discard, "", 0)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    let mutable frontend_client = frontend.client()
    let check_link_headers = function(mutable t: &testing::T, expected: [string], got: [string]) {
        t.common.helper()
        if expected.length() != got.length() {
            t.common.errorf("Expected %d link headers; got %d", expected.length(), got.length())
        }
        for i in 0..<expected.length() {
            if i >= got.length() {
                t.common.errorf("Expected %q link header; got nothing", expected[i])
                continue
            }
            if expected[i] != got[i] {
                t.common.errorf("Expected %q link header; got %q", expected[i], got[i])
            }
        }
    }
    let mutable resp_counter: uint8 = 0
    let trace = &httptrace::ClientTrace { got1xx_response: function(code: integer, header: textproto::MIMEHeader) -> Error {
        when code is {
            http::STATUS_EARLY_HINTS => {
                check_link_headers(t, ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script"], header["Link"])
            }
            http::STATUS_PROCESSING => {
                check_link_headers(t, ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script", "</foo.js>; rel=preload; as=script"], header["Link"])
            }
            _ => {
                t.common.error("Unexpected 1xx response")
            }
        }
        resp_counter += 1
        return nil
    } }
    let (req, _) = http::new_request_with_context(httptrace::with_client_trace(context::background(), trace), "GET", frontend.url, nil)
    let mutable res: &http::Response = nil
    (res, err) = frontend_client.do(req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    defer res.body.close()
    if resp_counter != 2 {
        t.common.errorf("Expected 2 1xx responses; got %d", resp_counter)
    }
    check_link_headers(t, ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script", "</foo.js>; rel=preload; as=script"], res.header["Link"])
    let (body, _) = io::read_all(res.body)
    if body as string != "Hello" {
        t.common.errorf("Read body %q; want Hello", body)
    }
}

const TEST_WANTS_CLEAN_QUERY = true

const TEST_WANTS_RAW_QUERY = false

export function test_reverse_proxy_query_parameter_smuggling_director_does_not_parse_form(t: &testing::T) {
    test_reverse_proxy_query_parameter_smuggling(t, TEST_WANTS_RAW_QUERY, function(u: &url::URL) -> &ReverseProxy {
        let mutable proxy_handler = new_single_host_reverse_proxy(u)
        let old_director = proxy_handler.director
        proxy_handler.director = function(r: &http::Request) {
            old_director(r)
        }
        return proxy_handler
    })
}

export function test_reverse_proxy_query_parameter_smuggling_director_parses_form(t: &testing::T) {
    test_reverse_proxy_query_parameter_smuggling(t, TEST_WANTS_CLEAN_QUERY, function(u: &url::URL) -> &ReverseProxy {
        let mutable proxy_handler = new_single_host_reverse_proxy(u)
        let old_director = proxy_handler.director
        proxy_handler.director = function(mutable r: &http::Request) {
            r.form_value("a")
            old_director(r)
        }
        return proxy_handler
    })
}

export function test_reverse_proxy_query_parameter_smuggling_rewrite(t: &testing::T) {
    test_reverse_proxy_query_parameter_smuggling(t, TEST_WANTS_CLEAN_QUERY, function(u: &url::URL) -> &ReverseProxy {
        return &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
            r.set_url(u)
        } }
    })
}

export function test_reverse_proxy_query_parameter_smuggling_rewrite_preserves_raw_query(t: &testing::T) {
    test_reverse_proxy_query_parameter_smuggling(t, TEST_WANTS_RAW_QUERY, function(u: &url::URL) -> &ReverseProxy {
        return &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
            r.set_url(u)
            r.out.url.raw_query = r.in.url.raw_query
        } }
    })
}

function test_reverse_proxy_query_parameter_smuggling(mutable t: &testing::T, want_clean_query: boolean, new_proxy: (&url::URL) -> &ReverseProxy) {
    const CONTENT = "response_content"
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.write(r.url.raw_query as [byte])
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let proxy_handler = new_proxy(backend_url)
    let mutable frontend = httptest::new_server(proxy_handler)
    defer frontend.close()
    backend.config.error_log = log::new(io::discard, "", 0)
    frontend.config.error_log = log::new(io::discard, "", 0)
    for test in [struct { raw_query: string, clean_query: string } { raw_query: "a=1&a=2;b=3", clean_query: "a=1" }, struct { raw_query: string, clean_query: string } { raw_query: "a=1&a=%zz&b=3", clean_query: "a=1&b=3" }, struct { raw_query: string, clean_query: string } { raw_query: "a=%zz", clean_query: "" }, struct { raw_query: string, clean_query: string } { raw_query: strings::repeat("a=1&", 10000) + "a=1", clean_query: "" }] {
        let (res, err) = frontend.client().get(frontend.url + "?" + test.raw_query)
        if err != nil {
            t.common.fatalf("Get: %v", err)
        }
        defer res.body.close()
        let (body, _) = io::read_all(res.body)
        let mutable want_query = test.raw_query
        if want_clean_query {
            want_query = test.clean_query
        }
        {
            let got = body as string
            let want = want_query
            if got != want {
                t.common.errorf("proxy forwarded raw query %q as %q, want %q", test.raw_query, got, want)
            }
        }
    }
}

// Issue #72954: We should not call WriteHeader on a ResponseWriter after hijacking
// the connection.
export function test_reverse_proxy_hijack_copy_error(mutable t: &testing::T) {
    let mutable backend = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Upgrade", "someproto")
        w.write_header(http::STATUS_SWITCHING_PROTOCOLS)
    } as http::HandlerFunc)
    defer backend.close()
    let (backend_url, err) = url::parse(backend.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable proxy_handler = &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
        r.set_url(backend_url)
    }, modify_response: function(mutable resp: &http::Response) -> Error {
        resp.body = &TestReadWriteCloser { read_field: function(_: [byte]) -> (integer, Error) {
            return (0, errors::new("read error"))
        } }
        return nil
    } }
    let mutable hijacked = false
    let rw = &TestResponseWriter { write_header_field: function(status_code: integer) {
        if hijacked {
            t.common.errorf("WriteHeader(%v) called after Hijack", status_code)
        }
    }, hijack_field: function() -> (net::Conn, &bufio::ReadWriter, Error) {
        hijacked = true
        let (cli, srv) = net::pipe()
        concurrently { io::copy(io::discard, cli) }
        return (srv, bufio::new_read_writer(bufio::new_reader(srv), bufio::new_writer(srv)), nil)
    } }
    let (req, _) = http::new_request("GET", "http://example.tld/", nil)
    req.header.set("Upgrade", "someproto")
    proxy_handler.serve_http(rw, req)
}

struct TestResponseWriter {
    h: http::Header,
    write_header_field: (integer) -> unit,
    write_field: ([byte]) -> (integer, Error),
    hijack_field: () -> (net::Conn, &bufio::ReadWriter, Error),
}

export function (mutable rw: &TestResponseWriter).header() -> http::Header {
    if rw.h == nil {
        rw.h = http::Header::new()
    }
    return rw.h
}

export function (rw: &TestResponseWriter).write_header(status_code: integer) {
    if rw.write_header_field != nil {
        rw.write_header_field(status_code)
    }
}

export function (rw: &TestResponseWriter).write(p: [byte]) -> (integer, Error) {
    if rw.write_field != nil {
        return rw.write_field(p)
    }
    return (p.length(), nil)
}

export function (rw: &TestResponseWriter).hijack() -> (net::Conn, &bufio::ReadWriter, Error) {
    if rw.hijack_field != nil {
        return rw.hijack_field()
    }
    return (nil, nil, errors::err_unsupported)
}

struct TestReadWriteCloser {
    read_field: ([byte]) -> (integer, Error),
    write_field: ([byte]) -> (integer, Error),
    close_field: () -> Error,
}

export function (rc: &TestReadWriteCloser).read(p: [byte]) -> (integer, Error) {
    if rc.read_field != nil {
        return rc.read_field(p)
    }
    return (0, io::eof)
}

export function (rc: &TestReadWriteCloser).write(p: [byte]) -> (integer, Error) {
    if rc.write_field != nil {
        return rc.write_field(p)
    }
    return (p.length(), nil)
}

export function (rc: &TestReadWriteCloser).close() -> Error {
    if rc.close_field != nil {
        return rc.close_field()
    }
    return nil
}

export function test_reverse_proxy_connect(mutable t: &testing::T) {
    let proxy = &ReverseProxy { rewrite: function(mutable r: &ProxyRequest) {
        let (backend_url, _) = url::parse("http://backend.tld/")
        r.set_url(backend_url)
    } }
    let mutable frontend = httptest::new_server(proxy)
    defer frontend.close()
    let (req, _) = http::new_request("CONNECT", frontend.url, strings::new_reader("body"))
    let (resp, err) = frontend.client().do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer resp.body.close()
    {
        let got = resp.status_code
        let want = http::STATUS_METHOD_NOT_ALLOWED
        if got != want {
            t.common.errorf("on response to CONNECT: got status %v, want %v", got, want)
        }
    }
}

// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httptest/example_test.go
module httptest_test

import fmt
import io
import log
import net.http
import net.http.httptest

export function example_response_recorder() {
    let handler = function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, "<html><body>Hello World!</body></html>")
    }
    let req = httptest::new_request("GET", "http://example.com/foo", nil)
    let mutable w = httptest::new_recorder()
    handler(w, req)
    let resp = w.result()
    let (body, _) = io::read_all(resp.body)
    fmt::println(resp.status_code)
    fmt::println(resp.header.get("Content-Type"))
    fmt::println(body as string)
}

export function example_server() {
    let mutable ts = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        fmt::fprintln(w, "Hello, client")
    } as http::HandlerFunc)
    defer ts.close()
    let (res, mutable err) = http::get(ts.url)
    if err != nil {
        log::fatal(err)
    }
    let mutable greeting: [byte] = nil
    (greeting, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", greeting)
}

export function example_server_h_ttp2() {
    let mutable ts = httptest::new_unstarted_server(function(w: http::ResponseWriter, r: &http::Request) {
        fmt::fprintf(w, "Hello, %s", r.proto)
    } as http::HandlerFunc)
    ts.enable_http2 = true
    ts.start_tls()
    defer ts.close()
    let (res, mutable err) = ts.client().get(ts.url)
    if err != nil {
        log::fatal(err)
    }
    let mutable greeting: [byte] = nil
    (greeting, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", greeting)
}

export function example_new_tls_server() {
    let mutable ts = httptest::new_tls_server(function(w: http::ResponseWriter, r: &http::Request) {
        fmt::fprintln(w, "Hello, client")
    } as http::HandlerFunc)
    defer ts.close()
    let mutable client = ts.client()
    let (res, mutable err) = client.get(ts.url)
    if err != nil {
        log::fatal(err)
    }
    let mutable greeting: [byte] = nil
    (greeting, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", greeting)
}

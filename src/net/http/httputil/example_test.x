// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/http/httputil/example_test.x
module httputil_test

import fmt
import io
import log
import net.http
import net.http.httptest
import net.http.httputil
import net.url
import strings

export function example_dump_request() {
    let mutable ts = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        let (dump, err) = httputil::dump_request(r, true)
        if err != nil {
            http::error_val(w, fmt::sprint(err), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
        fmt::fprintf(w, "%q", dump)
    } as http::HandlerFunc)
    defer ts.close()
    const BODY = "Go is a general-purpose language designed with systems programming in mind."
    let (mutable req, mutable err) = http::new_request("POST", ts.url, strings::new_reader(BODY))
    if err != nil {
        log::fatal(err)
    }
    req.host = "www.example.org"
    let (resp, _re_0_1) = http::default_client.do(req)
    err = _re_0_1
    if err != nil {
        log::fatal(err)
    }
    defer resp.body.close()
    let (b, _re_1_1) = io::read_all(resp.body)
    err = _re_1_1
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", b)
}

export function example_dump_request_out() {
    const BODY = "Go is a general-purpose language designed with systems programming in mind."
    let (req, mutable err) = http::new_request("PUT", "http://www.example.org", strings::new_reader(BODY))
    if err != nil {
        log::fatal(err)
    }
    let (dump, _re_2_1) = httputil::dump_request_out(req, true)
    err = _re_2_1
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%q", dump)
}

export function example_dump_response() {
    const BODY = "Go is a general-purpose language designed with systems programming in mind."
    let mutable ts = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Date", "Wed, 19 Jul 1972 19:00:00 GMT")
        fmt::fprintln(w, BODY)
    } as http::HandlerFunc)
    defer ts.close()
    let (resp, mutable err) = http::get(ts.url)
    if err != nil {
        log::fatal(err)
    }
    defer resp.body.close()
    let (dump, _re_3_1) = httputil::dump_response(resp, true)
    err = _re_3_1
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%q", dump)
}

export function example_reverse_proxy() {
    let mutable backend_server = httptest::new_server(function(w: http::ResponseWriter, r: &http::Request) {
        fmt::fprintln(w, "this call was relayed by the reverse proxy")
    } as http::HandlerFunc)
    defer backend_server.close()
    let (rp_url, mutable err) = url::parse(backend_server.url)
    if err != nil {
        log::fatal(err)
    }
    let mutable frontend_proxy = httptest::new_server(&httputil::ReverseProxy { rewrite: function(mutable r: &httputil::ProxyRequest) {
        r.set_x_forwarded()
        r.set_url(rp_url)
    } })
    defer frontend_proxy.close()
    let (resp, _re_4_1) = http::get(frontend_proxy.url)
    err = _re_4_1
    if err != nil {
        log::fatal(err)
    }
    let (b, _re_5_1) = io::read_all(resp.body)
    err = _re_5_1
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s", b)
}

// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests for CGI (the child process perspective)

// Translated from go1.27.5 src/net/http/cgi/child_test.go
module cgi

import bufio
import bytes
import net.http
import net.http.httptest
import strings
import testing

export function test_request(mutable t: &testing::T) {
    let env = {
        "SERVER_PROTOCOL": "HTTP/1.1",
        "REQUEST_METHOD": "GET",
        "HTTP_HOST": "example.com",
        "HTTP_REFERER": "elsewhere",
        "HTTP_USER_AGENT": "goclient",
        "HTTP_FOO_BAR": "baz",
        "REQUEST_URI": "/path?a=b",
        "CONTENT_LENGTH": "123",
        "CONTENT_TYPE": "text/xml",
        "REMOTE_ADDR": "5.6.7.8",
        "REMOTE_PORT": "54321",
    }
    let (mutable req, err) = request_from_map(env)
    if err != nil {
        t.common.fatalf("RequestFromMap: %v", err)
    }
    {
        let g = req.user_agent()
        let e = "goclient"
        if e != g {
            t.common.errorf("expected UserAgent %q; got %q", e, g)
        }
    }
    {
        let g = req.method
        let e = "GET"
        if e != g {
            t.common.errorf("expected Method %q; got %q", e, g)
        }
    }
    {
        let g = req.header.get("Content-Type")
        let e = "text/xml"
        if e != g {
            t.common.errorf("expected Content-Type %q; got %q", e, g)
        }
    }
    {
        let g = req.content_length
        let e = 123 as int64
        if e != g {
            t.common.errorf("expected ContentLength %d; got %d", e, g)
        }
    }
    {
        let g = req.referer()
        let e = "elsewhere"
        if e != g {
            t.common.errorf("expected Referer %q; got %q", e, g)
        }
    }
    if req.header == nil {
        t.common.fatalf("unexpected nil Header")
    }
    {
        let g = req.header.get("Foo-Bar")
        let e = "baz"
        if e != g {
            t.common.errorf("expected Foo-Bar %q; got %q", e, g)
        }
    }
    {
        let g = req.url.string()
        let e = "http://example.com/path?a=b"
        if e != g {
            t.common.errorf("expected URL %q; got %q", e, g)
        }
    }
    {
        let g = req.form_value("a")
        let e = "b"
        if e != g {
            t.common.errorf("expected FormValue(a) %q; got %q", e, g)
        }
    }
    if req.trailer == nil {
        t.common.errorf("unexpected nil Trailer")
    }
    if req.tls != nil {
        t.common.errorf("expected nil TLS")
    }
    {
        let e = "5.6.7.8:54321"
        let g = req.remote_addr
        if e != g {
            t.common.errorf("RemoteAddr: got %q; want %q", g, e)
        }
    }
}

export function test_request_with_tls(mutable t: &testing::T) {
    let env = {
        "SERVER_PROTOCOL": "HTTP/1.1",
        "REQUEST_METHOD": "GET",
        "HTTP_HOST": "example.com",
        "HTTP_REFERER": "elsewhere",
        "REQUEST_URI": "/path?a=b",
        "CONTENT_TYPE": "text/xml",
        "HTTPS": "1",
        "REMOTE_ADDR": "5.6.7.8",
    }
    let (mutable req, err) = request_from_map(env)
    if err != nil {
        t.common.fatalf("RequestFromMap: %v", err)
    }
    {
        let g = req.url.string()
        let e = "https://example.com/path?a=b"
        if e != g {
            t.common.errorf("expected URL %q; got %q", e, g)
        }
    }
    if req.tls == nil {
        t.common.errorf("expected non-nil TLS")
    }
}

export function test_request_without_host(mutable t: &testing::T) {
    let env = {
        "SERVER_PROTOCOL": "HTTP/1.1",
        "HTTP_HOST": "",
        "REQUEST_METHOD": "GET",
        "REQUEST_URI": "/path?a=b",
        "CONTENT_LENGTH": "123",
    }
    let (mutable req, err) = request_from_map(env)
    if err != nil {
        t.common.fatalf("RequestFromMap: %v", err)
    }
    if req.url == nil {
        t.common.fatalf("unexpected nil URL")
    }
    {
        let g = req.url.string()
        let e = "/path?a=b"
        if e != g {
            t.common.errorf("URL = %q; want %q", g, e)
        }
    }
}

export function test_request_without_request_uri(mutable t: &testing::T) {
    let env = {
        "SERVER_PROTOCOL": "HTTP/1.1",
        "HTTP_HOST": "example.com",
        "REQUEST_METHOD": "GET",
        "SCRIPT_NAME": "/dir/scriptname",
        "PATH_INFO": "/p1/p2",
        "QUERY_STRING": "a=1&b=2",
        "CONTENT_LENGTH": "123",
    }
    let (mutable req, err) = request_from_map(env)
    if err != nil {
        t.common.fatalf("RequestFromMap: %v", err)
    }
    if req.url == nil {
        t.common.fatalf("unexpected nil URL")
    }
    {
        let g = req.url.string()
        let e = "http://example.com/dir/scriptname/p1/p2?a=1&b=2"
        if e != g {
            t.common.errorf("URL = %q; want %q", g, e)
        }
    }
}

export function test_request_without_remote_port(mutable t: &testing::T) {
    let env = {
        "SERVER_PROTOCOL": "HTTP/1.1",
        "HTTP_HOST": "example.com",
        "REQUEST_METHOD": "GET",
        "REQUEST_URI": "/path?a=b",
        "CONTENT_LENGTH": "123",
        "REMOTE_ADDR": "5.6.7.8",
    }
    let (req, err) = request_from_map(env)
    if err != nil {
        t.common.fatalf("RequestFromMap: %v", err)
    }
    {
        let e = "5.6.7.8:0"
        let g = req.remote_addr
        if e != g {
            t.common.errorf("RemoteAddr: got %q; want %q", g, e)
        }
    }
}

// CGI Specification RFC 3875 - section 4.1.16
// INCLUDED value for SERVER_PROTOCOL must be treated as an HTTP/1.0 request
export function test_included_server_protocol(mutable t: &testing::T) {
    let env = { "REQUEST_METHOD": "GET", "SERVER_PROTOCOL": "INCLUDED" }
    let (req, err) = request_from_map(env)
    if req.proto != "INCLUDED" {
        t.common.errorf("unexpected change to SERVER_PROTOCOL")
    }
    {
        let major = req.proto_major
        if major != 1 {
            t.common.errorf("ProtoMajor: got %d, want %d", major, 1)
        }
    }
    {
        let minor = req.proto_minor
        if minor != 0 {
            t.common.errorf("ProtoMinor: got %d, want %d", minor, 0)
        }
    }
    if err != nil {
        t.common.fatalf("expected INCLUDED to be treated as HTTP/1.0 request")
    }
}

export function test_response(mutable t: &testing::T) {
    let tests: [struct { name: string, body: string, want_ct: string }] = [struct { name: string, body: string, want_ct: string } { name: "no body", want_ct: "text/plain; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "html", body: "<html><head><title>test page</title></head><body>This is a body</body></html>", want_ct: "text/html; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "text", body: strings::repeat("gopher", 86), want_ct: "text/plain; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "jpg", body: "\xFF\xD8\xFF" + strings::repeat("B", 1024), want_ct: "image/jpeg" }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            let mutable resp = Response { req: httptest::new_request("GET", "/", nil), header_field: http::Header::new(), bufw: bufio::new_writer(&buf) }
            let (n, err) = resp.write(tt.body as [byte])
            if err != nil {
                t.common.errorf("Write: unexpected %v", err)
            }
            {
                let want = tt.body.length()
                if n != want {
                    t.common.errorf("reported short Write: got %v want %v", n, want)
                }
            }
            resp.write_cgi_header(nil)
            resp.flush()
            {
                let got = resp.header().get("Content-Type")
                if got != tt.want_ct {
                    t.common.errorf("wrong content-type: got %q, want %q", got, tt.want_ct)
                }
            }
            if not bytes::has_suffix(buf.bytes(), tt.body as [byte]) {
                t.common.errorf("body was not correctly written")
            }
        })
    }
}

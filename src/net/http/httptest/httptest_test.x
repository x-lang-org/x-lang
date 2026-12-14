// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httptest/httptest_test.go
module httptest

import context
import crypto.tls
import io
import net.http
import net.url
import reflect
import strings
import testing

export function test_new_request(mutable t: &testing::T) {
    let mutable got = new_request("GET", "/", nil)
    let mutable want = &http::Request {
        method: "GET",
        host: "example.com",
        url: &url::URL { path: "/" },
        header: http::Header::new(),
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        remote_addr: "192.0.2.1:1234",
        request_uri: "/",
    }
    got.body = nil
    want = want.with_context(context::background())
    if not reflect::deep_equal(got, want) {
        t.errorf("Request mismatch:\n got: %#v\nwant: %#v", got, want)
    }
}

export function test_new_request_with_context(mutable t: &testing::T) {
    for tt in ([struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string }; 7]) { struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "Empty method means GET",
        method: "",
        uri: "/",
        body: nil,
        want: &http::Request {
            method: "GET",
            host: "example.com",
            url: &url::URL { path: "/" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "/",
        },
        want_body: "",
    }, struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "GET with full URL",
        method: "GET",
        uri: "http://foo.com/path/%2f/bar/",
        body: nil,
        want: &http::Request {
            method: "GET",
            host: "foo.com",
            url: &url::URL { scheme: "http", path: "/path///bar/", raw_path: "/path/%2f/bar/", host: "foo.com" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "http://foo.com/path/%2f/bar/",
        },
        want_body: "",
    }, struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "GET with full https URL",
        method: "GET",
        uri: "https://foo.com/path/",
        body: nil,
        want: &http::Request {
            method: "GET",
            host: "foo.com",
            url: &url::URL { scheme: "https", path: "/path/", host: "foo.com" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "https://foo.com/path/",
            tls: &tls::ConnectionState { version: tls::VERSION_TLS12, handshake_complete: true, server_name: "foo.com" },
        },
        want_body: "",
    }, struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "Post with known length",
        method: "POST",
        uri: "/",
        body: strings::new_reader("foo"),
        want: &http::Request {
            method: "POST",
            host: "example.com",
            url: &url::URL { path: "/" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            content_length: 3,
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "/",
        },
        want_body: "foo",
    }, struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "Post with unknown length",
        method: "POST",
        uri: "/",
        body: Anon_httptest_test_0 { reader: strings::new_reader("foo") },
        want: &http::Request {
            method: "POST",
            host: "example.com",
            url: &url::URL { path: "/" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            content_length: -1,
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "/",
        },
        want_body: "foo",
    }, struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "Post with NoBody",
        method: "POST",
        uri: "/",
        body: http::no_body,
        want: &http::Request {
            method: "POST",
            host: "example.com",
            url: &url::URL { path: "/" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "/",
        },
    }, struct { name: string, method: string, uri: string, body: io::Reader, want: &http::Request, want_body: string } {
        name: "OPTIONS *",
        method: "OPTIONS",
        uri: "*",
        want: &http::Request {
            method: "OPTIONS",
            host: "example.com",
            url: &url::URL { path: "*" },
            header: http::Header::new(),
            proto: "HTTP/1.1",
            proto_major: 1,
            proto_minor: 1,
            remote_addr: "192.0.2.1:1234",
            request_uri: "*",
        },
    } } {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable got = new_request_with_context(context::background(), tt.method, tt.uri, tt.body)
            let (slurp, err) = io::read_all(got.body)
            if err != nil {
                t.errorf("ReadAll: %v", err)
            }
            if slurp as string != tt.want_body {
                t.errorf("Body = %q; want %q", slurp, tt.want_body)
            }
            tt.want = tt.want.with_context(context::background())
            got.body = nil
            if not reflect::deep_equal(got.url, tt.want.url) {
                t.errorf("Request.URL mismatch:\n got: %#v\nwant: %#v", got.url, tt.want.url)
            }
            if not reflect::deep_equal(got.header, tt.want.header) {
                t.errorf("Request.Header mismatch:\n got: %#v\nwant: %#v", got.header, tt.want.header)
            }
            if not reflect::deep_equal(got.tls, tt.want.tls) {
                t.errorf("Request.TLS mismatch:\n got: %#v\nwant: %#v", got.tls, tt.want.tls)
            }
            if not reflect::deep_equal(got, tt.want) {
                t.errorf("Request mismatch:\n got: %#v\nwant: %#v", got, tt.want)
            }
        })
    }
}

struct Anon_httptest_test_0 {
    export reader: io::Reader,
}

export function (self_recv: Anon_httptest_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

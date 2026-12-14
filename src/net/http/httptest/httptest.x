// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package httptest provides utilities for HTTP testing.

// Translated from go1.27.5 src/net/http/httptest/httptest.go
module httptest

import bufio
import bytes
import context
import crypto.tls
import io
import net.http
import strings

// new_request wraps NewRequestWithContext using context.Background.
export function new_request(method: string, target: string, body: io::Reader) -> &http::Request {
    return new_request_with_context(context::background(), method, target, body)
}

// new_request_with_context returns a new incoming server Request, suitable
// for passing to an `http::Handler` for testing.
// The target is the RFC 7230 "request-target": it may be either a
// path or an absolute URL. If target is an absolute URL, the host name
// from the URL is used. Otherwise, "example.com" is used.
// The TLS field is set to a non-nil dummy value if target has scheme
// "https".
// The Request.Proto is always HTTP/1.1.
// An empty method means "GET".
// The provided body may be nil. If the body is of type `bytes::Reader`,
// `strings::Reader`, `bytes::Buffer`, or the value `http::no_body`,
// the Request.ContentLength is set.
// NewRequest panics on error for ease of use in testing, where a
// panic is acceptable.
// To generate a client HTTP request instead of a server request, see
// the NewRequest function in the net/http package.
export function new_request_with_context(ctx: context::Context, mutable method: string, target: string, body: io::Reader) -> &http::Request {
    if method == "" {
        method = "GET"
    }
    let (mutable req, err) = http::read_request(bufio::new_reader(strings::new_reader(method + " " + target + " HTTP/1.0\r\n\r\n")))
    if err != nil {
        panic("invalid NewRequest arguments; " + err.error())
    }
    req = req.with_context(ctx)
    req.proto = "HTTP/1.1"
    req.proto_minor = 1
    req.close = false
    if body != nil {
        when body is {
            &bytes::Buffer as v => {
                req.content_length = v.len() as int64
            }
            &bytes::Reader as v => {
                req.content_length = v.len() as int64
            }
            &strings::Reader as v => {
                req.content_length = v.len() as int64
            }
            _ => {
                req.content_length = -1
            }
        }
        if body == http::no_body {
            req.content_length = 0
        }
        {
            let (rc, ok) = try_as<io::ReadCloser>(body)
            if ok {
                req.body = rc
            } else {
                req.body = io::nop_closer(body)
            }
        }
    }
    req.remote_addr = "192.0.2.1:1234"
    if req.host == "" {
        req.host = "example.com"
    }
    if strings::has_prefix(target, "https://") {
        req.tls = &tls::ConnectionState { version: tls::VERSION_TLS12, handshake_complete: true, server_name: req.host }
    }
    return req
}

// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/responsewrite_test.go
module http

import io
import strings
import testing

struct RespWriteTest {
    export resp: Response,
    export raw: string,
}

export function test_response_write(mutable t: &testing::T) {
    let mutable resp_write_tests: [RespWriteTest] = [RespWriteTest { resp: Response {
        status_code: 503,
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("abcdef")),
        content_length: 6,
    }, raw: "HTTP/1.0 503 Service Unavailable\r\n" + "Content-Length: 6\r\n\r\n" + "abcdef" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("abcdef")),
        content_length: -1,
    }, raw: "HTTP/1.0 200 OK\r\n" + "\r\n" + "abcdef" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("abcdef")),
        content_length: -1,
        close: true,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "abcdef" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req11("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("abcdef")),
        content_length: -1,
        close: false,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "abcdef" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req11("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("abcdef")),
        content_length: -1,
        transfer_encoding: ["chunked"],
        close: false,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + "6\r\nabcdef\r\n0\r\n\r\n" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req11("GET"),
        header: Header::new(),
        body: nil,
        content_length: 0,
        close: false,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Content-Length: 0\r\n" + "\r\n" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req11("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("")),
        content_length: 0,
        close: false,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Content-Length: 0\r\n" + "\r\n" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req11("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("foo")),
        content_length: 0,
        close: false,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "\r\nfoo" }, RespWriteTest { resp: Response {
        status_code: 200,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: Header::new(),
        body: io::nop_closer(strings::new_reader("abcdef")),
        content_length: 6,
        transfer_encoding: ["chunked"],
        close: true,
    }, raw: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + "6\r\nabcdef\r\n0\r\n\r\n" }, RespWriteTest { resp: Response {
        status_code: 204,
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: { "Foo": [" Bar\nBaz "] },
        body: nil,
        content_length: 0,
        transfer_encoding: ["chunked"],
        close: true,
    }, raw: "HTTP/1.1 204 No Content\r\n" + "Connection: close\r\n" + "Foo: Bar Baz\r\n" + "\r\n" }, RespWriteTest { resp: Response {
        status_code: STATUS_OK,
        proto_major: 1,
        proto_minor: 1,
        request: &Request { method: "POST" },
        header: Header::new(),
        content_length: 0,
        transfer_encoding: nil,
        body: nil,
    }, raw: "HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n" }, RespWriteTest { resp: Response {
        status_code: STATUS_OK,
        proto_major: 1,
        proto_minor: 1,
        request: &Request { method: "POST" },
        header: Header::new(),
        content_length: -1,
        body: io::nop_closer(strings::new_reader("abcdef")),
    }, raw: "HTTP/1.1 200 OK\r\nConnection: close\r\n\r\nabcdef" }, RespWriteTest { resp: Response {
        status_code: 7,
        status: "license to violate specs",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        body: nil,
    }, raw: "HTTP/1.0 007 license to violate specs\r\nContent-Length: 0\r\n\r\n" }, RespWriteTest { resp: Response {
        status_code: 123,
        status: "123 Sesame Street",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        body: nil,
    }, raw: "HTTP/1.0 123 Sesame Street\r\n\r\n" }, RespWriteTest { resp: Response {
        status_code: 204,
        status: "No Content",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        body: nil,
    }, raw: "HTTP/1.0 204 No Content\r\n\r\n" }]
    for i in 0..<resp_write_tests.length() {
        let mutable tt = &resp_write_tests[i]
        let mutable braw = strings::Builder {}
        let err = tt.resp.write(&braw)
        if err != nil {
            t.common.errorf("error writing #%d: %s", i, err)
            continue
        }
        let sraw = braw.string()
        if sraw != tt.raw {
            t.common.errorf("Test %d, expecting:\n%q\nGot:\n%q\n", i, tt.raw, sraw)
            continue
        }
    }
}

// Response.Write shares the trailer validation added for Issue #78775 with
// Request.Write, so an invalid trailer name or value must be rejected rather
// than written.
export function test_response_write_invalid_trailer(mutable t: &testing::T) {
    let tests: [struct { name: string, trailer: Header, want_err: string }] = [struct { name: string, trailer: Header, want_err: string } { name: "key", trailer: { "X-Trailer\r\nInjected: 1": ["ok"] }, want_err: "net/http: invalid trailer field name \"X-Trailer\\r\\nInjected: 1\"" }, struct { name: string, trailer: Header, want_err: string } { name: "value", trailer: { "X-Trailer": ["evil\r\nInjected: 1"] }, want_err: "net/http: invalid trailer field value for \"X-Trailer\"" }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable resp = Response {
                status_code: 200,
                proto_major: 1,
                proto_minor: 1,
                request: dummy_req("GET"),
                header: Header::new(),
                body: io::nop_closer(strings::new_reader("abcdef")),
                content_length: -1,
                transfer_encoding: ["chunked"],
                trailer: tt.trailer,
            }
            let mutable b = strings::Builder {}
            let err = resp.write(&b)
            if err == nil or err.error() != tt.want_err {
                t.common.fatalf("Response.Write error = %v, want %q", err, tt.want_err)
            }
        })
    }
}

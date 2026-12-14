// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/readrequest_test.go
module http

import bufio
import bytes
import fmt
import io
import net.url
import reflect
import strings
import testing

struct ReqTest {
    export raw: string,
    export req: &Request,
    export body: string,
    export trailer: Header,
    export error: string,
}

let no_error = ""

let no_body_str = ""

let no_trailer: Header = nil

let mutable req_tests: [ReqTest] = [ReqTest {
    raw: "GET http://www.techcrunch.com/ HTTP/1.1\r\n" + "Host: www.techcrunch.com\r\n" + "User-Agent: Fake\r\n" + "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8\r\n" + "Accept-Language: en-us,en;q=0.5\r\n" + "Accept-Encoding: gzip,deflate\r\n" + "Accept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.7\r\n" + "Keep-Alive: 300\r\n" + "Content-Length: 7\r\n" + "Proxy-Connection: keep-alive\r\n\r\n" + "abcdef\n???",
    req: &Request {
        method: "GET",
        url: &url::URL { scheme: "http", host: "www.techcrunch.com", path: "/" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: {
            "Accept": ["text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"],
            "Accept-Language": ["en-us,en;q=0.5"],
            "Accept-Encoding": ["gzip,deflate"],
            "Accept-Charset": ["ISO-8859-1,utf-8;q=0.7,*;q=0.7"],
            "Keep-Alive": ["300"],
            "Proxy-Connection": ["keep-alive"],
            "Content-Length": ["7"],
            "User-Agent": ["Fake"],
        },
        close: false,
        content_length: 7,
        host: "www.techcrunch.com",
        request_uri: "http://www.techcrunch.com/",
    },
    body: "abcdef\n",
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "GET / HTTP/1.1\r\n" + "Host: foo.com\r\n\r\n",
    req: &Request {
        method: "GET",
        url: &url::URL { path: "/" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: false,
        content_length: 0,
        host: "foo.com",
        request_uri: "/",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "GET //user@host/is/actually/a/path/ HTTP/1.1\r\n" + "Host: test\r\n\r\n",
    req: &Request {
        method: "GET",
        url: &url::URL { path: "//user@host/is/actually/a/path/" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: false,
        content_length: 0,
        host: "test",
        request_uri: "//user@host/is/actually/a/path/",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "GET ../../../../etc/passwd HTTP/1.1\r\n" + "Host: test\r\n\r\n",
    req: nil,
    body: no_body_str,
    trailer: no_trailer,
    error: "parse \"../../../../etc/passwd\": invalid URI for request",
}, ReqTest {
    raw: "GET  HTTP/1.1\r\n" + "Host: test\r\n\r\n",
    req: nil,
    body: no_body_str,
    trailer: no_trailer,
    error: "parse \"\": empty url",
}, ReqTest {
    raw: "POST / HTTP/1.1\r\n" + "Host: foo.com\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + "3\r\nfoo\r\n" + "3\r\nbar\r\n" + "0\r\n" + "Trailer-Key: Trailer-Value\r\n" + "\r\n",
    req: &Request {
        method: "POST",
        url: &url::URL { path: "/" },
        transfer_encoding: ["chunked"],
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        content_length: -1,
        host: "foo.com",
        request_uri: "/",
    },
    body: "foobar",
    trailer: { "Trailer-Key": ["Trailer-Value"] },
    error: no_error,
}, ReqTest {
    raw: "POST / HTTP/1.1\r\n" + "Host: foo.com\r\n" + "Transfer-Encoding: chunked\r\n" + "Content-Length: 9999\r\n\r\n" + "3\r\nfoo\r\n" + "3\r\nbar\r\n" + "0\r\n" + "\r\n",
    req: &Request {
        method: "POST",
        url: &url::URL { path: "/" },
        transfer_encoding: ["chunked"],
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        content_length: -1,
        host: "foo.com",
        request_uri: "/",
    },
    body: "foobar",
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "POST / HTTP/1.1\r\n" + "Host: foo.com\r\n" + "Transfer-Encoding: chunked\r\n" + "Content-Length: notdigits\r\n\r\n" + "3\r\nfoo\r\n" + "3\r\nbar\r\n" + "0\r\n" + "\r\n",
    req: nil,
    body: no_body_str,
    trailer: no_trailer,
    error: "bad Content-Length \"notdigits\"",
}, ReqTest {
    raw: "CONNECT www.google.com:443 HTTP/1.1\r\n\r\n",
    req: &Request {
        method: "CONNECT",
        url: &url::URL { host: "www.google.com:443" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: false,
        content_length: 0,
        host: "www.google.com:443",
        request_uri: "www.google.com:443",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "CONNECT 127.0.0.1:6060 HTTP/1.1\r\n\r\n",
    req: &Request {
        method: "CONNECT",
        url: &url::URL { host: "127.0.0.1:6060" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: false,
        content_length: 0,
        host: "127.0.0.1:6060",
        request_uri: "127.0.0.1:6060",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "CONNECT /_goRPC_ HTTP/1.1\r\n\r\n",
    req: &Request {
        method: "CONNECT",
        url: &url::URL { path: "/_goRPC_" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: false,
        content_length: 0,
        host: "",
        request_uri: "/_goRPC_",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "NOTIFY * HTTP/1.1\r\nServer: foo\r\n\r\n",
    req: &Request {
        method: "NOTIFY",
        url: &url::URL { path: "*" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: { "Server": ["foo"] },
        close: false,
        content_length: 0,
        request_uri: "*",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "OPTIONS * HTTP/1.1\r\nServer: foo\r\n\r\n",
    req: &Request {
        method: "OPTIONS",
        url: &url::URL { path: "*" },
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: { "Server": ["foo"] },
        close: false,
        content_length: 0,
        request_uri: "*",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "GET / HTTP/1.1\r\nHost: issue8261.com\r\nConnection: close\r\n\r\n",
    req: &Request {
        method: "GET",
        url: &url::URL { path: "/" },
        header: { "Connection": ["close"] },
        host: "issue8261.com",
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        close: true,
        request_uri: "/",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "HEAD / HTTP/1.1\r\nHost: issue8261.com\r\nConnection: close\r\nContent-Length: 0\r\n\r\n",
    req: &Request {
        method: "HEAD",
        url: &url::URL { path: "/" },
        header: { "Connection": ["close"], "Content-Length": ["0"] },
        host: "issue8261.com",
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        close: true,
        request_uri: "/",
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}, ReqTest {
    raw: "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n",
    req: &Request {
        method: "PRI",
        url: &url::URL { path: "*" },
        header: Header::new(),
        proto: "HTTP/2.0",
        proto_major: 2,
        proto_minor: 0,
        request_uri: "*",
        content_length: -1,
        close: true,
    },
    body: no_body_str,
    trailer: no_trailer,
    error: no_error,
}]

export function test_read_request(mutable t: &testing::T) {
    for i in 0..<req_tests.length() {
        let tt = &req_tests[i]
        let (mutable req, err) = read_request(bufio::new_reader(strings::new_reader(tt.raw)))
        if err != nil {
            if err.error() != tt.error {
                t.common.errorf("#%d: error %q, want error %q", i, err.error(), tt.error)
            }
            continue
        }
        let rbody = req.body
        req.body = nil
        let test_name = fmt::sprintf("Test %d (%q)", i, tt.raw)
        diff(t, test_name, req, tt.req)
        let mutable bout = strings::Builder {}
        if rbody != nil {
            let (_, err) = io::copy(&bout, rbody)
            if err != nil {
                t.common.fatalf("%s: copying body: %v", test_name, err)
            }
            rbody.close()
        }
        let body = bout.string()
        if body != tt.body {
            t.common.errorf("%s: Body = %q want %q", test_name, body, tt.body)
        }
        if not reflect::deep_equal(tt.trailer, req.trailer) {
            t.common.errorf("%s: Trailers differ.\n got: %v\nwant: %v", test_name, req.trailer, tt.trailer)
        }
    }
}

// req_bytes treats req as a request (with \n delimiters) and returns it with \r\n delimiters,
// ending in \r\n\r\n
function req_bytes(req: string) -> [byte] {
    return (strings::replace_all(strings::trim_space(req), "\n", "\r\n") + "\r\n\r\n") as [byte]
}

let bad_request_tests: [struct { name: string, req: [byte] }] = [
    struct { name: string, req: [byte] } { name: "bad_connect_host", req: req_bytes("CONNECT []%20%48%54%54%50%2f%31%2e%31%0a%4d%79%48%65%61%64%65%72%3a%20%31%32%33%0a%0a HTTP/1.0") },
    struct { name: string, req: [byte] } { name: "smuggle_two_contentlen", req: req_bytes("POST / HTTP/1.1\nContent-Length: 3\nContent-Length: 4\n\nabc") },
    struct { name: string, req: [byte] } { name: "smuggle_two_content_len_head", req: req_bytes("HEAD / HTTP/1.1\nHost: foo\nContent-Length: 4\nContent-Length: 5\n\n1234") },
    struct { name: string, req: [byte] } { name: "leading_space_in_header", req: req_bytes("GET / HTTP/1.1\n Host: foo") },
    struct { name: string, req: [byte] } { name: "leading_tab_in_header", req: req_bytes("GET / HTTP/1.1\n" + "\t" + "Host: foo") }
]

export function test_read_request_bad(mutable t: &testing::T) {
    for tt in bad_request_tests {
        let (got, err) = read_request(bufio::new_reader(bytes::new_reader(tt.req)))
        if err == nil {
            let (all, err) = io::read_all(got.body)
            t.common.errorf("%s: got unexpected request = %#v\n  Body = %q, %v", tt.name, got, all, err)
        }
    }
}

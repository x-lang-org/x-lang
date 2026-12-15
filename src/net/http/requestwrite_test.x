// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/http/requestwrite_test.x
module http

import bufio
import bytes
import errors
import fmt
import io
import net
import net.url
import strings
import testing
import testing.iotest
import testing.synctest
import time

struct ReqWriteTest {
    export req: Request,
    export body: any,
    export want_write: string,
    export want_proxy: string,
    export want_error: Error,
}

let mutable req_write_tests: [ReqWriteTest] = [ReqWriteTest { req: Request {
    method: "GET",
    url: &url::URL { scheme: "http", host: "www.techcrunch.com", path: "/" },
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    header: {
        "Accept": ["text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"],
        "Accept-Charset": ["ISO-8859-1,utf-8;q=0.7,*;q=0.7"],
        "Accept-Encoding": ["gzip,deflate"],
        "Accept-Language": ["en-us,en;q=0.5"],
        "Keep-Alive": ["300"],
        "Proxy-Connection": ["keep-alive"],
        "User-Agent": ["Fake"],
    },
    body: nil,
    close: false,
    host: "www.techcrunch.com",
    form: ({string: [string]})::new(),
}, want_write: "GET / HTTP/1.1\r\n" + "Host: www.techcrunch.com\r\n" + "User-Agent: Fake\r\n" + "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8\r\n" + "Accept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.7\r\n" + "Accept-Encoding: gzip,deflate\r\n" + "Accept-Language: en-us,en;q=0.5\r\n" + "Keep-Alive: 300\r\n" + "Proxy-Connection: keep-alive\r\n\r\n", want_proxy: "GET http://www.techcrunch.com/ HTTP/1.1\r\n" + "Host: www.techcrunch.com\r\n" + "User-Agent: Fake\r\n" + "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8\r\n" + "Accept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.7\r\n" + "Accept-Encoding: gzip,deflate\r\n" + "Accept-Language: en-us,en;q=0.5\r\n" + "Keep-Alive: 300\r\n" + "Proxy-Connection: keep-alive\r\n\r\n" }, ReqWriteTest {
    req: Request {
        method: "GET",
        url: &url::URL { scheme: "http", host: "www.google.com", path: "/search" },
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        transfer_encoding: ["chunked"],
    },
    body: "abcdef" as [byte],
    want_write: "GET /search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("abcdef") + chunk(""),
    want_proxy: "GET http://www.google.com/search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("abcdef") + chunk(""),
}, ReqWriteTest {
    req: Request {
        method: "POST",
        url: &url::URL { scheme: "http", host: "www.google.com", path: "/search" },
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: true,
        transfer_encoding: ["chunked"],
    },
    body: "abcdef" as [byte],
    want_write: "POST /search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Connection: close\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("abcdef") + chunk(""),
    want_proxy: "POST http://www.google.com/search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Connection: close\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("abcdef") + chunk(""),
}, ReqWriteTest {
    req: Request {
        method: "POST",
        url: &url::URL { scheme: "http", host: "www.google.com", path: "/search" },
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        close: true,
        content_length: 6,
    },
    body: "abcdef" as [byte],
    want_write: "POST /search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Connection: close\r\n" + "Content-Length: 6\r\n" + "\r\n" + "abcdef",
    want_proxy: "POST http://www.google.com/search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Connection: close\r\n" + "Content-Length: 6\r\n" + "\r\n" + "abcdef",
}, ReqWriteTest {
    req: Request {
        method: "POST",
        url: must_parse_url("http://example.com/"),
        host: "example.com",
        header: { "Content-Length": ["10"] },
        content_length: 6,
    },
    body: "abcdef" as [byte],
    want_write: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 6\r\n" + "\r\n" + "abcdef",
    want_proxy: "POST http://example.com/ HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 6\r\n" + "\r\n" + "abcdef",
}, ReqWriteTest { req: Request { method: "GET", url: must_parse_url("/search"), host: "www.google.com" }, want_write: "GET /search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "\r\n" }, ReqWriteTest {
    req: Request {
        method: "POST",
        url: must_parse_url("/"),
        host: "example.com",
        proto_major: 1,
        proto_minor: 1,
        content_length: 0,
    },
    body: function() -> io::ReadCloser {
        return io::nop_closer(io::limit_reader(strings::new_reader("xx"), 0))
    },
    want_write: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n0\r\n\r\n",
    want_proxy: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n0\r\n\r\n",
}, ReqWriteTest {
    req: Request {
        method: "POST",
        url: must_parse_url("/"),
        host: "example.com",
        proto_major: 1,
        proto_minor: 1,
        content_length: 0,
    },
    body: function() -> io::ReadCloser {
        return nil
    },
    want_write: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 0\r\n" + "\r\n",
    want_proxy: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 0\r\n" + "\r\n",
}, ReqWriteTest {
    req: Request {
        method: "POST",
        url: must_parse_url("/"),
        host: "example.com",
        proto_major: 1,
        proto_minor: 1,
        content_length: 0,
    },
    body: function() -> io::ReadCloser {
        return io::nop_closer(io::limit_reader(strings::new_reader("xx"), 1))
    },
    want_write: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("x") + chunk(""),
    want_proxy: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("x") + chunk(""),
}, ReqWriteTest { req: Request {
    method: "POST",
    url: must_parse_url("/"),
    host: "example.com",
    proto_major: 1,
    proto_minor: 1,
    content_length: 10,
}, body: "12345" as [byte], want_error: errors::new("http: ContentLength=10 with Body length 5") }, ReqWriteTest { req: Request {
    method: "POST",
    url: must_parse_url("/"),
    host: "example.com",
    proto_major: 1,
    proto_minor: 1,
    content_length: 4,
}, body: "12345678" as [byte], want_error: errors::new("http: ContentLength=4 with Body length 8") }, ReqWriteTest { req: Request {
    method: "POST",
    url: must_parse_url("/"),
    host: "example.com",
    proto_major: 1,
    proto_minor: 1,
    content_length: 5,
}, want_error: errors::new("http: Request.ContentLength=5 with nil Body") }, ReqWriteTest { req: Request {
    method: "POST",
    url: must_parse_url("/"),
    host: "example.com",
    proto_major: 1,
    proto_minor: 1,
    content_length: 0,
}, body: function() -> io::ReadCloser {
    let err = errors::new("Custom reader error")
    let err_reader = iotest::err_reader(err)
    return io::nop_closer(io::multi_reader(strings::new_reader("x"), err_reader))
}, want_error: errors::new("Custom reader error") }, ReqWriteTest { req: Request {
    method: "POST",
    url: must_parse_url("/"),
    host: "example.com",
    proto_major: 1,
    proto_minor: 1,
    content_length: 0,
}, body: function() -> io::ReadCloser {
    let err = errors::new("Custom reader error")
    let err_reader = iotest::err_reader(err)
    return io::nop_closer(err_reader)
}, want_error: errors::new("Custom reader error") }, ReqWriteTest { req: Request { method: "GET", url: must_parse_url("/foo"), proto_major: 1, proto_minor: 0, header: { "X-Foo": ["X-Bar"] } }, want_write: "GET /foo HTTP/1.1\r\n" + "Host: \r\n" + "User-Agent: Go-http-client/1.1\r\n" + "X-Foo: X-Bar\r\n\r\n" }, ReqWriteTest { req: Request {
    method: "GET",
    host: "",
    url: &url::URL { scheme: "http", host: "", path: "/search" },
    proto_major: 1,
    proto_minor: 1,
    header: { "Host": ["bad.example.com"] },
}, want_write: "GET /search HTTP/1.1\r\n" + "Host: \r\n" + "User-Agent: Go-http-client/1.1\r\n\r\n" }, ReqWriteTest { req: Request {
    method: "GET",
    url: &url::URL { scheme: "http", host: "www.google.com", opaque: "/%2F/%2F/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
}, want_write: "GET /%2F/%2F/ HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n\r\n" }, ReqWriteTest { req: Request {
    method: "GET",
    url: &url::URL { scheme: "http", host: "x.google.com", opaque: "//y.google.com/%2F/%2F/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
}, want_write: "GET http://y.google.com/%2F/%2F/ HTTP/1.1\r\n" + "Host: x.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n\r\n" }, ReqWriteTest { req: Request {
    method: "GET",
    url: &url::URL { scheme: "http", host: "www.google.com", path: "/" },
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    header: { "ALL-CAPS": ["x"] },
}, want_write: "GET / HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "ALL-CAPS: x\r\n" + "\r\n" }, ReqWriteTest { req: Request { method: "GET", url: &url::URL { host: "[fe80::1%en0]" } }, want_write: "GET / HTTP/1.1\r\n" + "Host: [fe80::1]\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "\r\n" }, ReqWriteTest { req: Request { method: "GET", url: &url::URL { host: "www.example.com" }, host: "[fe80::1%en0]:8080" }, want_write: "GET / HTTP/1.1\r\n" + "Host: [fe80::1]:8080\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "\r\n" }, ReqWriteTest { req: Request { method: "CONNECT", url: &url::URL { scheme: "https", host: "proxy.com" } }, want_write: "CONNECT proxy.com HTTP/1.1\r\n" + "Host: proxy.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "\r\n" }, ReqWriteTest { req: Request { method: "CONNECT", url: &url::URL { scheme: "https", host: "proxy.com", opaque: "backend:443" } }, want_write: "CONNECT backend:443 HTTP/1.1\r\n" + "Host: proxy.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "\r\n" }, ReqWriteTest { req: Request { method: "GET", url: must_parse_url("/foo"), header: { "X-Foo": ["X-Bar"], "X-Idempotency-Key": nil } }, want_write: "GET /foo HTTP/1.1\r\n" + "Host: \r\n" + "User-Agent: Go-http-client/1.1\r\n" + "X-Foo: X-Bar\r\n\r\n" }, ReqWriteTest { req: Request { method: "GET", url: must_parse_url("/foo"), header: { "X-Foo": ["X-Bar"], "X-Idempotency-Key": ([string])::with_length(0) } }, want_write: "GET /foo HTTP/1.1\r\n" + "Host: \r\n" + "User-Agent: Go-http-client/1.1\r\n" + "X-Foo: X-Bar\r\n\r\n" }, ReqWriteTest { req: Request { method: "GET", url: &url::URL { host: "www.example.com", raw_query: "new\nline" } }, want_error: errors::new("net/http: can't write control character in Request.URL") }, ReqWriteTest {
    req: Request {
        method: "PATCH",
        url: must_parse_url("/"),
        host: "example.com",
        proto_major: 1,
        proto_minor: 1,
        content_length: 0,
    },
    body: nil,
    want_write: "PATCH / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 0\r\n\r\n",
    want_proxy: "PATCH / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 0\r\n\r\n",
}, ReqWriteTest { req: Request {
    method: "POST",
    url: &url::URL { scheme: "http", host: "example.com", path: "/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
    transfer_encoding: ["chunked"],
    trailer: { "X-Trailer": ["ok"] },
}, body: "abcdef" as [byte], want_write: "POST / HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n" + "Trailer: X-Trailer\r\n\r\n" + chunk("abcdef") + "0\r\n" + "X-Trailer: ok\r\n" + "\r\n" }, ReqWriteTest { req: Request {
    method: "POST",
    url: &url::URL { scheme: "http", host: "example.com", path: "/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
    transfer_encoding: ["chunked"],
    trailer: { "X-Trailer\r\nInjected: 1": ["ok"] },
}, body: "abcdef" as [byte], want_error: errors::new("net/http: invalid trailer field name \"X-Trailer\\r\\nInjected: 1\"") }, ReqWriteTest { req: Request {
    method: "POST",
    url: &url::URL { scheme: "http", host: "example.com", path: "/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
    transfer_encoding: ["chunked"],
    trailer: { "X-Trailer": ["evil\r\nInjected: 1"] },
}, body: "abcdef" as [byte], want_error: errors::new("net/http: invalid trailer field value for \"X-Trailer\"") }, ReqWriteTest { req: Request {
    method: "POST",
    url: &url::URL { scheme: "http", host: "example.com", path: "/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
    transfer_encoding: ["chunked"],
    trailer: { "": ["ok"] },
}, body: "abcdef" as [byte], want_error: errors::new("net/http: invalid trailer field name \"\"") }, ReqWriteTest { req: Request {
    method: "POST",
    url: &url::URL { scheme: "http", host: "example.com", path: "/" },
    proto_major: 1,
    proto_minor: 1,
    header: Header::new(),
    transfer_encoding: ["chunked"],
    trailer: { "X-Trailer": ["ok", "evil\r\nInjected: 1"] },
}, body: "abcdef" as [byte], want_error: errors::new("net/http: invalid trailer field value for \"X-Trailer\"") }]

export function test_request_write(mutable t: &testing::T) {
    for i in 0..<req_write_tests.length() {
        let mutable tt = &req_write_tests[i]
        let set_body = function() {
            if tt.body == nil {
                return
            }
            when tt.body is {
                [byte] as b => {
                    tt.req.body = io::nop_closer(bytes::new_reader(b))
                }
                () -> io::ReadCloser as b => {
                    tt.req.body = b()
                }
            }
        }
        set_body()
        if tt.req.header == nil {
            tt.req.header = Header::new()
        }
        let mutable braw = strings::Builder {}
        let mutable err = tt.req.write(&braw)
        {
            let g = fmt::sprintf("%v", err)
            let e = fmt::sprintf("%v", tt.want_error)
            if g != e {
                t.errorf("writing #%d, err = %q, want %q", i, g, e)
                continue
            }
        }
        if err != nil {
            continue
        }
        if tt.want_write != "" {
            let sraw = braw.string()
            if sraw != tt.want_write {
                t.errorf("Test %d, expecting:\n%s\nGot:\n%s\n", i, tt.want_write, sraw)
                continue
            }
        }
        if tt.want_proxy != "" {
            set_body()
            let mutable praw = strings::Builder {}
            err = tt.req.write_proxy(&praw)
            if err != nil {
                t.errorf("WriteProxy #%d: %s", i, err)
                continue
            }
            let sraw = praw.string()
            if sraw != tt.want_proxy {
                t.errorf("Test Proxy %d, expecting:\n%s\nGot:\n%s\n", i, tt.want_proxy, sraw)
                continue
            }
        }
    }
}

export function test_request_write_transport(mutable t: &testing::T) {
    t.parallel()
    synctest::test(t, test_request_write_transport_inner)
}

function test_request_write_transport_inner(mutable t: &testing::T) {
    let match_substr = function(substr: string) -> (string) -> Error {
        return function(written: string) -> Error {
            if not strings::contains(written, substr) {
                return fmt::errorf("expected substring %q in request: %s", substr, written)
            }
            return nil
        }
    }
    let no_content_length_or_transfer_encoding = function(req: string) -> Error {
        if strings::contains(req, "Content-Length: ") {
            return fmt::errorf("unexpected Content-Length in request: %s", req)
        }
        if strings::contains(req, "Transfer-Encoding: ") {
            return fmt::errorf("unexpected Transfer-Encoding in request: %s", req)
        }
        return nil
    }
    let all = function(checks: [(string) -> Error]...) -> (string) -> Error {
        return function(req: string) -> Error {
            for c in checks {
                {
                    let err = c(req)
                    if err != nil {
                        return err
                    }
                }
            }
            return nil
        }
    }
    struct TestCase {
        method: string,
        clen: int64,
        body: io::ReadCloser,
        want: (string) -> Error,
        init: (&TestCase) -> unit,
        after_req_read: () -> unit,
    }
    let tests: [TestCase] = [TestCase { method: "GET", want: no_content_length_or_transfer_encoding }, TestCase { method: "GET", body: io::nop_closer(strings::new_reader("")), want: no_content_length_or_transfer_encoding }, TestCase {
        method: "GET",
        clen: -1,
        body: io::nop_closer(strings::new_reader("")),
        want: no_content_length_or_transfer_encoding,
    }, TestCase {
        method: "GET",
        clen: 7,
        body: io::nop_closer(strings::new_reader("foobody")),
        want: all(match_substr("Content-Length: 7"), match_substr("foobody")),
    }, TestCase {
        method: "GET",
        clen: -1,
        body: io::nop_closer(strings::new_reader("foobody")),
        want: all(match_substr("Transfer-Encoding: chunked"), match_substr("\r\n1\r\nf\r\n"), match_substr("oobody")),
    }, TestCase {
        method: "POST",
        clen: -1,
        body: io::nop_closer(strings::new_reader("foobody")),
        want: all(match_substr("Transfer-Encoding: chunked"), match_substr("foobody")),
    }, TestCase {
        method: "POST",
        clen: -1,
        body: io::nop_closer(strings::new_reader("")),
        want: all(match_substr("Transfer-Encoding: chunked")),
    }, TestCase {
        method: "GET",
        clen: -1,
        init: function(mutable tt: &TestCase) {
            let (pr, mutable pw) = io::pipe()
            tt.after_req_read = function() {
                pw.close()
            }
            tt.body = io::nop_closer(pr)
        },
        want: match_substr("Transfer-Encoding: chunked"),
    }]
    for (i, tt) in tests {
        if tt.init != nil {
            tt.init(&tt)
        }
        let req = &Request {
            method: tt.method,
            url: &url::URL { scheme: "http", host: "example.com" },
            header: Header::new(),
            content_length: tt.clen,
            body: tt.body,
        }
        let (got, err) = dump_request_out(req, tt.after_req_read)
        if err != nil {
            t.errorf("test[%d]: %v", i, err)
            continue
        }
        {
            let err = tt.want(got as string)
            if err != nil {
                t.errorf("test[%d]: %v", i, err)
            }
        }
    }
}

struct CloseChecker {
    export reader: io::Reader,
    closed: boolean,
}

export function (self_recv: CloseChecker).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (mutable rc: &CloseChecker).close() -> Error {
    rc.closed = true
    return nil
}

// test_request_write_closes_body tests that Request.Write closes its request.Body.
// It also indirectly tests NewRequest and that it doesn't wrap an existing Closer
// inside a NopCloser, and that it serializes it correctly.
export function test_request_write_closes_body(mutable t: &testing::T) {
    let rc = &CloseChecker { reader: strings::new_reader("my body") }
    let (mutable req, err) = new_request("POST", "http://foo.com/", rc)
    if err != nil {
        t.fatal(err)
    }
    let mutable buf = &strings::Builder {}
    {
        let err = req.write(buf)
        if err != nil {
            t.error(err)
        }
    }
    if not rc.closed {
        t.error("body not closed after write")
    }
    let expected = "POST / HTTP/1.1\r\n" + "Host: foo.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("my body") + chunk("")
    if buf.string() != expected {
        t.errorf("write:\n got: %s\nwant: %s", buf.string(), expected)
    }
}

function chunk(s: string) -> string {
    return fmt::sprintf("%x\r\n%s\r\n", s.length(), s)
}

function must_parse_url(s: string) -> &url::URL {
    let (u, err) = url::parse(s)
    if err != nil {
        panic(fmt::sprintf("Error parsing URL %q: %v", s, err))
    }
    return u
}

type WriterFunc = ([byte]) -> (integer, Error)

export function (f: WriterFunc).write(p: [byte]) -> (integer, Error) {
    return f(p)
}

// test_request_write_error tests the Write err != nil checks in (*Request).write.
export function test_request_write_error(mutable t: &testing::T) {
    let mutable fail_after = 0
    let mutable write_count = 0
    let err_fail = errors::new("fake write failure")
    let w = Anon_requestwrite_test_0 { byte_writer: nil, writer: function(p: [byte]) -> (integer, Error) {
        let mutable err: Error = nil
        write_count += 1
        if fail_after == 0 {
            err = err_fail
        }
        fail_after -= 1
        return (p.length(), err)
    } as WriterFunc }
    let (mutable req, _) = new_request("GET", "http://example.com/", nil)
    const WRITE_CALLS = 4
    let mutable saw_good = false
    {
        let mutable n = 0
        while n <= WRITE_CALLS + 2 {
            fail_after = n
            write_count = 0
            let err = req.write(w)
            let mutable want_err: Error = nil
            if n < WRITE_CALLS {
                want_err = err_fail
            }
            if err != want_err {
                t.errorf("for fail-after %d Writes, err = %v; want %v", n, err, want_err)
                n += 1
                continue
            }
            if err == nil {
                saw_good = true
                if write_count != WRITE_CALLS {
                    t.fatalf("writeCalls constant is outdated in test")
                }
            }
            if write_count > WRITE_CALLS or write_count > n + 1 {
                t.errorf("for fail-after %d, saw unexpectedly high (%d) write calls", n, write_count)
            }
            n += 1
        }
    }
    if not saw_good {
        t.fatalf("writeCalls constant is outdated in test")
    }
}

// dump_request_out is a modified copy of net/http/httputil.DumpRequestOut.
// Unlike the original, this version doesn't mutate the req.Body and
// try to restore it. It always dumps the whole body.
// And it doesn't support https.
function dump_request_out(req: &Request, on_read_headers: () -> unit) -> ([byte], Error) {
    let mutable buf = bytes::Buffer {}
    let (mutable pr, mutable pw) = io::pipe()
    defer pr.close()
    defer pw.close()
    let dr = &DelegateReader { c: Channel<io::Reader>::new() }
    let mutable t = &Transport { dial: function(net: string, addr: string) -> (net::Conn, Error) {
        return (&DumpConn { writer: io::multi_writer(&buf, pw), reader: dr }, nil)
    } }
    defer t.close_idle_connections()
    concurrently { function() {
        let (req, err) = read_request(bufio::new_reader(pr))
        if err == nil {
            if on_read_headers != nil {
                on_read_headers()
            }
            io::copy(io::discard, req.body)
            req.body.close()
        }
        dr.c.send(strings::new_reader("HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n"))
    }() }
    let (_, err) = t.round_trip(req)
    if err != nil {
        return (nil, err)
    }
    return (buf.bytes(), nil)
}

// DelegateReader is a reader that delegates to another reader,
// once it arrives on a channel.
struct DelegateReader {
    c: Channel<io::Reader>,
    r: io::Reader,
}

export function (mutable r: &DelegateReader).read(p: [byte]) -> (integer, Error) {
    if r.r == nil {
        r.r = r.c.receive()
    }
    return r.r.read(p)
}

// DumpConn is a net.Conn that writes to Writer and reads from Reader.
struct DumpConn {
    export writer: io::Writer,
    export reader: io::Reader,
}

export function (self_recv: DumpConn).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: DumpConn).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (c: &DumpConn).close() -> Error {
    return nil
}

export function (c: &DumpConn).local_addr() -> net::Addr {
    return nil
}

export function (c: &DumpConn).remote_addr() -> net::Addr {
    return nil
}

export function (c: &DumpConn).set_deadline(t: time::Time) -> Error {
    return nil
}

export function (c: &DumpConn).set_read_deadline(t: time::Time) -> Error {
    return nil
}

export function (c: &DumpConn).set_write_deadline(t: time::Time) -> Error {
    return nil
}

struct Anon_requestwrite_test_0 {
    export byte_writer: io::ByteWriter,
    export writer: io::Writer,
}

export function (self_recv: Anon_requestwrite_test_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (self_recv: Anon_requestwrite_test_0).write_byte(c: byte) -> Error {
    return self_recv.byte_writer.write_byte(c)
}

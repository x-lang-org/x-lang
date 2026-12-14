// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// End-to-end serving tests

// Translated from go1.27.5 src/net/http/serve_test.go
module http_test

import bufio
import bytes
import compress.gzip
import compress.zlib
import context
import crypto.rand as crand
import crypto.tls
import crypto.x509
import encoding.json
import errors
import fmt
import internal.testenv
import io
import log
import math.rand
import mime.multipart
import net
import net.http as .
import net.http.httptest
import net.http.httptrace
import net.http.httputil
import net.http.internal
import net.http.internal.testcert
import net.url
import os
import path.filepath
import reflect
import regexp
import runtime
import slices
import strconv
import strings
import sync
import sync.atomic
import syscall
import testing
import testing.synctest
import time

type DummyAddr = string

struct OneConnListener {
    conn: net::Conn,
}

export function (mutable l: &OneConnListener).accept() -> (net::Conn, Error) {
    let mutable c: net::Conn = nil
    let mutable err: Error = nil
    c = l.conn
    if c == nil {
        err = io::eof
        return (c, err)
    }
    err = nil
    l.conn = nil
    return (c, err)
}

export function (l: &OneConnListener).close() -> Error {
    return nil
}

export function (l: &OneConnListener).addr() -> net::Addr {
    return "test-address" as DummyAddr
}

export function (a: DummyAddr).network() -> string {
    return a as string
}

export function (a: DummyAddr).string() -> string {
    return a as string
}

struct NoopConn {}

export function (NoopConn).local_addr() -> net::Addr {
    return "local-addr" as DummyAddr
}

export function (NoopConn).remote_addr() -> net::Addr {
    return "remote-addr" as DummyAddr
}

export function (NoopConn).set_deadline(t: time::Time) -> Error {
    return nil
}

export function (NoopConn).set_read_deadline(t: time::Time) -> Error {
    return nil
}

export function (NoopConn).set_write_deadline(t: time::Time) -> Error {
    return nil
}

struct RwTestConn {
    export reader: io::Reader,
    export writer: io::Writer,
    noop_conn: NoopConn,
    close_func: () -> Error,
    closec: Channel<boolean>,
}

export function (self_recv: RwTestConn).local_addr() -> net::Addr {
    return self_recv.noop_conn.local_addr()
}

export function (self_recv: RwTestConn).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: RwTestConn).remote_addr() -> net::Addr {
    return self_recv.noop_conn.remote_addr()
}

export function (self_recv: RwTestConn).set_deadline(t: time::Time) -> Error {
    return self_recv.noop_conn.set_deadline(t)
}

export function (self_recv: RwTestConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.noop_conn.set_read_deadline(t)
}

export function (self_recv: RwTestConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.noop_conn.set_write_deadline(t)
}

export function (self_recv: RwTestConn).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (c: &RwTestConn).close() -> Error {
    if c.close_func != nil {
        return c.close_func()
    }
    wait race {
        c.closec.send(true) => {
        }
        _ => {
        }
    }
    return nil
}

struct TestConn {
    read_mu: sync::Mutex,
    read_buf: bytes::Buffer,
    write_buf: bytes::Buffer,
    closec: Channel<boolean>,
    noop_conn: NoopConn,
}

export function (self_recv: TestConn).local_addr() -> net::Addr {
    return self_recv.noop_conn.local_addr()
}

export function (self_recv: TestConn).remote_addr() -> net::Addr {
    return self_recv.noop_conn.remote_addr()
}

export function (self_recv: TestConn).set_deadline(t: time::Time) -> Error {
    return self_recv.noop_conn.set_deadline(t)
}

export function (self_recv: TestConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.noop_conn.set_read_deadline(t)
}

export function (self_recv: TestConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.noop_conn.set_write_deadline(t)
}

function new_test_conn() -> &TestConn {
    return &TestConn { closec: Channel<boolean>::new(1) }
}

export function (mutable c: &TestConn).read(b: [byte]) -> (integer, Error) {
    c.read_mu.lock()
    defer c.read_mu.unlock()
    return c.read_buf.read(b)
}

export function (mutable c: &TestConn).write(b: [byte]) -> (integer, Error) {
    return c.write_buf.write(b)
}

export function (c: &TestConn).close() -> Error {
    wait race {
        c.closec.send(true) => {
        }
        _ => {
        }
    }
    return nil
}

// req_bytes treats req as a request (with \n delimiters) and returns it with \r\n delimiters,
// ending in \r\n\r\n
function req_bytes(req: string) -> [byte] {
    return (strings::replace_all(strings::trim_space(req), "\n", "\r\n") + "\r\n\r\n") as [byte]
}

struct HandlerTest {
    logbuf: bytes::Buffer,
    handler: Handler,
}

function new_handler_test(h: Handler) -> HandlerTest {
    return HandlerTest { handler: h }
}

function (mutable ht: &HandlerTest).raw_response(req: string) -> string {
    let reqb = req_bytes(req)
    let mutable output = strings::Builder {}
    let conn = &RwTestConn { reader: bytes::new_reader(reqb), writer: &output, closec: Channel<boolean>::new(1) }
    let ln = &OneConnListener { conn: conn }
    let mutable srv = &Server { error_log: log::new(&ht.logbuf, "", 0), handler: ht.handler }
    concurrently { srv.serve(ln) }
    conn.closec.receive()
    return output.string()
}

export function test_consuming_body_on_next_conn(mutable t: &testing::T) {
    t.parallel()
    defer after_test(t)
    let mutable conn = &TestConn {}
    {
        let mutable i = 0
        while i < 2 {
            conn.read_buf.write(("POST / HTTP/1.1\r\n" + "Host: test\r\n" + "Content-Length: 11\r\n" + "\r\n" + "foo=1&bar=1") as [byte])
            i += 1
        }
    }
    let mutable req_num = 0
    let ch = Channel<&Request>::new()
    let servech = Channel<Error>::new()
    let listener = &OneConnListener { conn: conn }
    let handler = function(res: ResponseWriter, req: &Request) {
        req_num += 1
        ch.send(req)
    }
    concurrently { function() {
        servech.send(serve(listener, handler as HandlerFunc))
    }() }
    let mutable req: &Request = nil
    req = ch.receive()
    if req == nil {
        t.common.fatal("Got nil first request.")
    }
    if req.method != "POST" {
        t.common.errorf("For request #1's method, got %q; expected %q", req.method, "POST")
    }
    req = ch.receive()
    if req == nil {
        t.common.fatal("Got nil first request.")
    }
    if req.method != "POST" {
        t.common.errorf("For request #2's method, got %q; expected %q", req.method, "POST")
    }
    {
        let serveerr = servech.receive()
        if serveerr != io::eof {
            t.common.errorf("Serve returned %q; expected EOF", serveerr)
        }
    }
}

type StringHandler = string

export function (s: StringHandler).serve_http(w: ResponseWriter, r: &Request) {
    w.header().set("Result", s as string)
}

let handlers: [struct { pattern: string, msg: string }] = [struct { pattern: string, msg: string } { pattern: "/", msg: "Default" }, struct { pattern: string, msg: string } { pattern: "/someDir/", msg: "someDir" }, struct { pattern: string, msg: string } { pattern: "/#/", msg: "hash" }, struct { pattern: string, msg: string } { pattern: "someHost.com/someDir/", msg: "someHost.com/someDir" }]

let vtests: [struct { url: string, expected: string }] = [
    struct { url: string, expected: string } { url: "http://localhost/someDir/apage", expected: "someDir" },
    struct { url: string, expected: string } { url: "http://localhost/%23/apage", expected: "hash" },
    struct { url: string, expected: string } { url: "http://localhost/otherDir/apage", expected: "Default" },
    struct { url: string, expected: string } { url: "http://someHost.com/someDir/apage", expected: "someHost.com/someDir" },
    struct { url: string, expected: string } { url: "http://otherHost.com/someDir/apage", expected: "someDir" },
    struct { url: string, expected: string } { url: "http://otherHost.com/aDir/apage", expected: "Default" },
    struct { url: string, expected: string } { url: "http://localhost/someDir", expected: "/someDir/" },
    struct { url: string, expected: string } { url: "http://localhost/%23", expected: "/%23/" },
    struct { url: string, expected: string } { url: "http://someHost.com/someDir", expected: "/someDir/" }
]

export function test_host_handlers(t: &testing::T) {
    run(t, test_host_handlers_inner, [HTTP1_MODE])
}

function test_host_handlers_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable mux = new_serve_mux()
    for h in handlers {
        mux.handle(h.pattern, h.msg as StringHandler)
    }
    let ts = new_client_server_test(t, mode, mux).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    let mutable cc = httputil::new_client_conn(conn, nil)
    for vt in vtests {
        let mutable r: &Response = nil
        let mutable req: Request = http::Request {}
        {
            (req.url, err) = url::parse(vt.url)
            if err != nil {
                t.common.errorf("cannot parse url: %v", err)
                continue
            }
        }
        {
            let err = cc.write(&req)
            if err != nil {
                t.common.errorf("writing request: %v", err)
                continue
            }
        }
        let mutable err: Error = nil
        (r, err) = cc.read(&req)
        if err != nil {
            t.common.errorf("reading response: %v", err)
            continue
        }
        when r.status_code is {
            STATUS_OK => {
                let s = r.header.get("Result")
                if s != vt.expected {
                    t.common.errorf("Get(%q) = %q, want %q", vt.url, s, vt.expected)
                }
            }
            STATUS_TEMPORARY_REDIRECT => {
                let s = r.header.get("Location")
                if s != vt.expected {
                    t.common.errorf("Get(%q) = %q, want %q", vt.url, s, vt.expected)
                }
            }
            _ => {
                t.common.errorf("Get(%q) unhandled status code %d", vt.url, r.status_code)
            }
        }
    }
}

let serve_mux_register: [struct { pattern: string, h: Handler }] = [
    struct { pattern: string, h: http::Handler } { pattern: "/dir/", h: serve(200) },
    struct { pattern: string, h: http::Handler } { pattern: "/search", h: serve(201) },
    struct { pattern: string, h: http::Handler } { pattern: "codesearch.google.com/search", h: serve(202) },
    struct { pattern: string, h: http::Handler } { pattern: "codesearch.google.com/", h: serve(203) },
    struct { pattern: string, h: http::Handler } { pattern: "example.com/", h: check_query_string_handler as HandlerFunc },
    struct { pattern: string, h: http::Handler } { pattern: "/pkg/bar/extra%2fpath", h: serve(200) }
]

// serve returns a handler that sends a response with the given code.
function serve(code: integer) -> HandlerFunc {
    return function(w: ResponseWriter, r: &Request) {
        w.write_header(code)
    }
}

// check_query_string_handler checks if r.URL.RawQuery has the same value
// as the URL excluding the scheme and the query string and sends 200
// response code if it is, 500 otherwise.
function check_query_string_handler(w: ResponseWriter, r: &Request) {
    let mutable u = *r.url
    u.scheme = "http"
    u.host = r.host
    u.raw_query = ""
    if "http://" + r.url.raw_query == u.string() {
        w.write_header(200)
    } else {
        w.write_header(500)
    }
}

let serve_mux_tests: [struct { method: string, host: string, path: string, code: integer, pattern: string }] = [struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/",
    code: 404,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/dir",
    code: 307,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/dir/",
    code: 200,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/dir/file",
    code: 200,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/search",
    code: 201,
    pattern: "/search",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/search/",
    code: 404,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/search/foo",
    code: 404,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "codesearch.google.com",
    path: "/search",
    code: 202,
    pattern: "codesearch.google.com/search",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "codesearch.google.com",
    path: "/search/",
    code: 203,
    pattern: "codesearch.google.com/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "codesearch.google.com",
    path: "/search/foo",
    code: 203,
    pattern: "codesearch.google.com/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "codesearch.google.com",
    path: "/",
    code: 203,
    pattern: "codesearch.google.com/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "codesearch.google.com:443",
    path: "/",
    code: 203,
    pattern: "codesearch.google.com/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "images.google.com",
    path: "/search",
    code: 201,
    pattern: "/search",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "images.google.com",
    path: "/search/",
    code: 404,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "images.google.com",
    path: "/search/foo",
    code: 404,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/../search",
    code: 307,
    pattern: "/search",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/dir/..",
    code: 307,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/dir/..",
    code: 307,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "GET",
    host: "google.com",
    path: "/dir/./file",
    code: 307,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "CONNECT",
    host: "google.com",
    path: "/dir",
    code: 307,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "CONNECT",
    host: "google.com",
    path: "/../search",
    code: 404,
    pattern: "",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "CONNECT",
    host: "google.com",
    path: "/dir/..",
    code: 200,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "CONNECT",
    host: "google.com",
    path: "/dir/..",
    code: 200,
    pattern: "/dir/",
}, struct { method: string, host: string, path: string, code: integer, pattern: string } {
    method: "CONNECT",
    host: "google.com",
    path: "/dir/./file",
    code: 200,
    pattern: "/dir/",
}]

export function test_serve_mux_handler(mutable t: &testing::T) {
    set_parallel(t)
    let mutable mux = new_serve_mux()
    for e in serve_mux_register {
        mux.handle(e.pattern, e.h)
    }
    for tt in serve_mux_tests {
        let r = &Request { method: tt.method, host: tt.host, url: &url::URL { path: tt.path } }
        let (h, pattern) = mux.handler(r)
        let rr = httptest::new_recorder()
        h.serve_http(rr, r)
        if pattern != tt.pattern or rr.code != tt.code {
            t.common.errorf("%s %s %s = %d, %q, want %d, %q", tt.method, tt.host, tt.path, rr.code, pattern, tt.code, tt.pattern)
        }
    }
}

// Issue 73688
export function test_serve_mux_handler_trailing_slash(mutable t: &testing::T) {
    set_parallel(t)
    let mutable mux = new_serve_mux()
    const ORIGINAL = "/{x}/"
    mux.handle(ORIGINAL, not_found_handler())
    let (r, _) = new_request("POST", "/foo", nil)
    let (_, p) = mux.handler(r)
    if p != ORIGINAL {
        t.common.errorf("got %q, want %q", p, ORIGINAL)
    }
}

// Issue 24297
export function test_serve_mux_handle_func_with_nil_handler(mutable t: &testing::T) {
    set_parallel(t)
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.common.error("expected call to mux.HandleFunc to panic")
            }
        }
    }()
    let mutable mux = new_serve_mux()
    mux.handle_func("/", nil)
}

let serve_mux_tests2: [struct { method: string, host: string, url: string, code: integer, redir_ok: boolean }] = [struct { method: string, host: string, url: string, code: integer, redir_ok: boolean } {
    method: "GET",
    host: "google.com",
    url: "/",
    code: 404,
    redir_ok: false,
}, struct { method: string, host: string, url: string, code: integer, redir_ok: boolean } {
    method: "GET",
    host: "example.com",
    url: "/test/?example.com/test/",
    code: 200,
    redir_ok: false,
}, struct { method: string, host: string, url: string, code: integer, redir_ok: boolean } {
    method: "GET",
    host: "example.com",
    url: "test/?example.com/test/",
    code: 200,
    redir_ok: true,
}, struct { method: string, host: string, url: string, code: integer, redir_ok: boolean } {
    method: "GET",
    host: "google.com",
    url: "/pkg/bar//extra%2fpath",
    code: 200,
    redir_ok: true,
}, struct { method: string, host: string, url: string, code: integer, redir_ok: boolean } {
    method: "GET",
    host: "google.com",
    url: "/dir/b%2fc/..",
    code: 200,
    redir_ok: true,
}, struct { method: string, host: string, url: string, code: integer, redir_ok: boolean } {
    method: "GET",
    host: "google.com",
    url: "/doesnotexist/b%2fc/..",
    code: 404,
    redir_ok: true,
}]

// test_serve_mux_handler_redirects tests that automatic redirects generated by
// mux.Handler() shouldn't clear the request's query string.
export function test_serve_mux_handler_redirects(mutable t: &testing::T) {
    set_parallel(t)
    let mutable mux = new_serve_mux()
    for e in serve_mux_register {
        mux.handle(e.pattern, e.h)
    }
    for tt in serve_mux_tests2 {
        let mutable tries = 1
        let mutable turl = tt.url
        loop {
            let (u, e) = url::parse(turl)
            if e != nil {
                t.common.fatal(e)
            }
            let r = &Request { method: tt.method, host: tt.host, url: u }
            let (h, _) = mux.handler(r)
            let rr = httptest::new_recorder()
            h.serve_http(rr, r)
            if rr.code != 307 {
                if rr.code != tt.code {
                    t.common.errorf("%s %s %s = %d, want %d", tt.method, tt.host, tt.url, rr.code, tt.code)
                }
                break
            }
            if not tt.redir_ok {
                t.common.errorf("%s %s %s, unexpected redirect", tt.method, tt.host, tt.url)
                break
            }
            turl = rr.header_map.get("Location")
            tries -= 1
        }
        if tries < 0 {
            t.common.errorf("%s %s %s, too many redirects", tt.method, tt.host, tt.url)
        }
    }
}

export function test_serve_mux_handler_redirect_post(mutable t: &testing::T) {
    set_parallel(t)
    let mutable mux = new_serve_mux()
    mux.handle_func("POST /test/", function(w: ResponseWriter, r: &Request) {
        w.write_header(200)
    })
    let mutable code: integer = 0
    let mutable retries: integer = 0
    let start_url = "http://example.com/test"
    let mutable req_url = start_url
    {
        retries = 0
        while retries <= 1 {
            let r = httptest::new_request("POST", req_url, strings::new_reader("hello world"))
            let (h, _) = mux.handler(r)
            let mutable rr = httptest::new_recorder()
            h.serve_http(rr, r)
            code = rr.code
            when rr.code is {
                307 => {
                    req_url = rr.result().header.get("Location")
                    retries += 1
                    continue
                }
                200 => {
                }
                _ => {
                    t.common.errorf("unhandled response code: %v", rr.code)
                }
            }
            retries += 1
        }
    }
    if code != 200 {
        t.common.errorf("POST %s = %d after %d retries, want = 200", start_url, code, retries)
    }
}

// Tests for https://golang.org/issue/900
export function test_mux_redirect_leading_slashes(mutable t: &testing::T) {
    set_parallel(t)
    let paths = ["//foo.txt", "///foo.txt", "/../../foo.txt"]
    for path in paths {
        let (req, err) = read_request(bufio::new_reader(strings::new_reader("GET " + path + " HTTP/1.1\r\nHost: test\r\n\r\n")))
        if err != nil {
            t.common.errorf("%s", err)
        }
        let mutable mux = new_serve_mux()
        let mutable resp = httptest::new_recorder()
        mux.serve_http(resp, req)
        {
            let loc = resp.header().get("Location")
            let expected = "/foo.txt"
            if loc != expected {
                t.common.errorf("Expected Location header set to %q; got %q", expected, loc)
                return
            }
        }
        {
            let code = resp.code
            let expected = STATUS_TEMPORARY_REDIRECT
            if code != expected {
                t.common.errorf("Expected response code of StatusPermanentRedirect; got %d", code)
                return
            }
        }
    }
}

// Test that the special cased "/route" redirect
// implicitly created by a registered "/route/"
// properly sets the query string in the redirect URL.
// See Issue 17841.
export function test_serve_with_slash_redirect_keeps_query_string(t: &testing::T) {
    run(t, test_serve_with_slash_redirect_keeps_query_string_inner, [HTTP1_MODE])
}

function test_serve_with_slash_redirect_keeps_query_string_inner(mutable t: &testing::T, mode: TestMode) {
    let write_back_query = function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "%s", r.url.raw_query)
    }
    let mutable mux = new_serve_mux()
    mux.handle_func("/testOne", write_back_query)
    mux.handle_func("/testTwo/", write_back_query)
    mux.handle_func("/testThree", write_back_query)
    mux.handle_func("/testThree/", function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "%s:bar", r.url.raw_query)
    })
    let mutable ts = new_client_server_test(t, mode, mux).ts
    let tests: [struct { path: string, method: string, want: string, status_ok: boolean }; 10] = [struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testOne?this=that",
        method: "GET",
        want: "this=that",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testTwo?foo=bar",
        method: "GET",
        want: "foo=bar",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testTwo?a=1&b=2&a=3",
        method: "GET",
        want: "a=1&b=2&a=3",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testTwo?",
        method: "GET",
        want: "",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testThree?foo",
        method: "GET",
        want: "foo",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testThree/?foo",
        method: "GET",
        want: "foo:bar",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testThree?foo",
        method: "CONNECT",
        want: "foo",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testThree/?foo",
        method: "CONNECT",
        want: "foo:bar",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testOne/foo/..?foo",
        method: "GET",
        want: "foo",
        status_ok: true,
    }, struct { path: string, method: string, want: string, status_ok: boolean } {
        path: "/testOne/foo/..?foo",
        method: "CONNECT",
        want: "404 page not found\n",
        status_ok: false,
    }]
    for (i, tt) in tests {
        let (req, _) = new_request(tt.method, ts.url + tt.path, nil)
        let (res, err) = ts.client().do(req)
        if err != nil {
            continue
        }
        let (slurp, _) = io::read_all(res.body)
        res.body.close()
        if not tt.status_ok {
            {
                let got = res.status_code
                let want = 404
                if got != want {
                    t.common.errorf("#%d: Status = %d; want = %d", i, got, want)
                }
            }
        }
        {
            let got = slurp as string
            let want = tt.want
            if got != want {
                t.common.errorf("#%d: Body = %q; want = %q", i, got, want)
            }
        }
    }
}

export function test_serve_with_slash_redirect_for_host_patterns(mutable t: &testing::T) {
    set_parallel(t)
    let mutable mux = new_serve_mux()
    mux.handle("example.com/pkg/foo/", "example.com/pkg/foo/" as StringHandler)
    mux.handle("example.com/pkg/bar", "example.com/pkg/bar" as StringHandler)
    mux.handle("example.com/pkg/bar/", "example.com/pkg/bar/" as StringHandler)
    mux.handle("example.com:3000/pkg/connect/", "example.com:3000/pkg/connect/" as StringHandler)
    mux.handle("example.com:9000/", "example.com:9000/" as StringHandler)
    mux.handle("/pkg/baz/", "/pkg/baz/" as StringHandler)
    mux.handle("example.com/a%2fb/", "example.com/a%2fb/" as StringHandler)
    let tests: [struct { method: string, url: string, code: integer, loc: string, want: string }] = [struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com/",
        code: 404,
        loc: "",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com/pkg/foo",
        code: 307,
        loc: "/pkg/foo/",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com/pkg/bar",
        code: 200,
        loc: "",
        want: "example.com/pkg/bar",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com/pkg/bar/",
        code: 200,
        loc: "",
        want: "example.com/pkg/bar/",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com/pkg/baz",
        code: 307,
        loc: "/pkg/baz/",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com:3000/pkg/foo",
        code: 307,
        loc: "/pkg/foo/",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com/",
        code: 404,
        loc: "",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com:3000/",
        code: 404,
        loc: "",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com:9000/",
        code: 200,
        loc: "",
        want: "example.com:9000/",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com/pkg/foo",
        code: 307,
        loc: "/pkg/foo/",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com:3000/pkg/foo",
        code: 404,
        loc: "",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com:3000/pkg/baz",
        code: 307,
        loc: "/pkg/baz/",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "CONNECT",
        url: "http://example.com:3000/pkg/connect",
        code: 307,
        loc: "/pkg/connect/",
        want: "",
    }, struct { method: string, url: string, code: integer, loc: string, want: string } {
        method: "GET",
        url: "http://example.com/a%2fb",
        code: 307,
        loc: "/a%2fb/",
        want: "",
    }]
    for (i, tt) in tests {
        let (req, _) = new_request(tt.method, tt.url, nil)
        let w = httptest::new_recorder()
        mux.serve_http(w, req)
        {
            let got = w.code
            let want = tt.code
            if got != want {
                t.common.errorf("#%d: Status = %d; want = %d", i, got, want)
            }
        }
        if tt.code == 307 {
            {
                let got = w.header_map.get("Location")
                let want = tt.loc
                if got != want {
                    t.common.errorf("#%d: Location = %q; want = %q", i, got, want)
                }
            }
        } else {
            {
                let got = w.header_map.get("Result")
                let want = tt.want
                if got != want {
                    t.common.errorf("#%d: Result = %q; want = %q", i, got, want)
                }
            }
        }
    }
}

// Test that we don't attempt trailing-slash redirect on a path that already has
// a trailing slash.
// See issue #65624.
export function test_mux_no_slash_redirect_with_trailing_slash(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    mux.handle_func("/{x}/", function(w: ResponseWriter, r: &Request) {
        fmt::fprintln(w, "ok")
    })
    let w = httptest::new_recorder()
    let (req, _) = new_request("GET", "/", nil)
    mux.serve_http(w, req)
    {
        let g = w.code
        let w = 404
        if g != w {
            t.common.errorf("got %d, want %d", g, w)
        }
    }
}

// Test that we don't attempt trailing-slash response 405 on a path that already has
// a trailing slash.
// See issue #67657.
export function test_mux_no_slash405_with_trailing_slash(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    mux.handle_func("GET /{x}/", function(w: ResponseWriter, r: &Request) {
        fmt::fprintln(w, "ok")
    })
    let w = httptest::new_recorder()
    let (req, _) = new_request("GET", "/", nil)
    mux.serve_http(w, req)
    {
        let g = w.code
        let w = 404
        if g != w {
            t.common.errorf("got %d, want %d", g, w)
        }
    }
}

export function test_should_redirect_concurrency(t: &testing::T) {
    run(t, test_should_redirect_concurrency_inner)
}

function test_should_redirect_concurrency_inner(t: &testing::T, mode: TestMode) {
    let mutable mux = new_serve_mux()
    new_client_server_test(t, mode, mux)
    mux.handle_func("/", function(w: ResponseWriter, r: &Request) {
    })
}

export function benchmark_serve_mux(b: &testing::B) {
    benchmark_serve_mux_inner(b, true)
}

export function benchmark_serve_mux_skip_serve(b: &testing::B) {
    benchmark_serve_mux_inner(b, false)
}

function benchmark_serve_mux_inner(mutable b: &testing::B, run_handler: boolean) {
    struct Test {
        path: string,
        code: integer,
        req: &Request,
    }
    let mutable tests: [Test] = nil
    let endpoints = ["search", "dir", "file", "change", "count", "s"]
    for e in endpoints {
        {
            let mutable i = 200
            while i < 230 {
                let p = fmt::sprintf("/%s/%d/", e, i)
                tests = tests.appending(Test { path: p, code: i, req: &Request { method: "GET", host: "localhost", url: &url::URL { path: p } } })
                i += 1
            }
        }
    }
    let mutable mux = new_serve_mux()
    for tt in tests {
        mux.handle(tt.path, serve(tt.code))
    }
    let mutable rw = httptest::new_recorder()
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            for tt in tests {
                *rw = httptest::ResponseRecorder {}
                let (h, pattern) = mux.handler(tt.req)
                if run_handler {
                    h.serve_http(rw, tt.req)
                    if pattern != tt.path or rw.code != tt.code {
                        b.common.fatalf("got %d, %q, want %d, %q", rw.code, pattern, tt.code, tt.path)
                    }
                }
            }
            i += 1
        }
    }
}

export function test_server_timeouts(t: &testing::T) {
    run(t, test_server_timeouts_inner, [HTTP1_MODE])
}

function test_server_timeouts_inner(t: &testing::T, mode: TestMode) {
    run_time_sensitive_test(t, [
        10 * time::MILLISECOND, 50 * time::MILLISECOND, 100 * time::MILLISECOND,
        500 * time::MILLISECOND, 1 * time::SECOND
    ], function(t: &testing::T, timeout: time::Duration) -> Error {
        return test_server_timeouts_with_timeout(t, timeout, mode)
    })
}

function test_server_timeouts_with_timeout(t: &testing::T, timeout: time::Duration, mode: TestMode) -> Error {
    let mutable req_num = atomic::Int32 {}
    let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
        fmt::fprintf(res, "req=%d", req_num.add(1))
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.read_timeout = timeout
        ts.config.write_timeout = timeout
    })
    defer cst.close()
    let mutable ts = cst.ts
    let mutable c = ts.client()
    let (mutable r, mutable err) = c.get(ts.url)
    if err != nil {
        return fmt::errorf("http Get #1: %v", err)
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(r.body)
    let mutable expected = "req=1"
    if got as string != expected or err != nil {
        return fmt::errorf("Unexpected response for request #1; got %q ,%v; expected %q, nil", got as string, err, expected)
    }
    let t1 = time::now()
    let mutable conn: net::Conn = nil
    (conn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        return fmt::errorf("Dial: %v", err)
    }
    let buf = ([byte])::with_length(1)
    let mutable n: integer = 0
    (n, err) = conn.read(buf)
    conn.close()
    let latency = time::since(t1)
    if n != 0 or err != io::eof {
        return fmt::errorf("Read = %v, %v, wanted %v, %v", n, err, 0, io::eof)
    }
    let min_latency = timeout / 5 * 4
    if latency < min_latency {
        return fmt::errorf("got EOF after %s, want >= %s", latency, min_latency)
    }
    (r, err) = c.get(ts.url)
    if err != nil {
        return fmt::errorf("http Get #2: %v", err)
    }
    (got, err) = io::read_all(r.body)
    r.body.close()
    expected = "req=2"
    if got as string != expected or err != nil {
        return fmt::errorf("Get #2 got %q, %v, want %q, nil", got as string, err, expected)
    }
    if not testing::short() {
        let (conn, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            return fmt::errorf("long Dial: %v", err)
        }
        defer conn.close()
        concurrently { io::copy(io::discard, conn) }
        {
            let mutable i = 0
            while i < 5 {
                let (_, err) = conn.write("GET / HTTP/1.1\r\nHost: foo\r\n\r\n" as [byte])
                if err != nil {
                    return fmt::errorf("on write %d: %v", i, err)
                }
                time::sleep(timeout / 2)
                i += 1
            }
        }
    }
    return nil
}

export function test_server_unencrypted_http2_header_timeout(mutable t: &testing::T) {
    for test in [struct { name: string, f: (&FakeNetConn) -> unit } { name: "client sends nothing", f: function(conn: &FakeNetConn) {
    } }, struct { name: string, f: (&FakeNetConn) -> unit } { name: "client sends slowly", f: function(mutable conn: &FakeNetConn) {
        conn.write("PRI" as [byte])
        time::sleep(100 * time::MILLISECOND)
        conn.write(" * " as [byte])
        time::sleep(100 * time::MILLISECOND)
        conn.write("HTT" as [byte])
        time::sleep(100 * time::MILLISECOND)
    } }, struct { name: string, f: (&FakeNetConn) -> unit } { name: "header read expires", f: function(mutable conn: &FakeNetConn) {
        time::sleep(100 * time::MILLISECOND)
        conn.write("GET / HTTP/1.1\r\nHost: example.tld\r\n" as [byte])
    } }] {
        t.run(test.name, function(t: &testing::T) {
            synctest::test(t, function(mutable t: &testing::T) {
                let mutable listener = fake_net_listen()
                defer listener.close()
                let mutable srv = &Server { protocols: &Protocols {}, read_header_timeout: 1 * time::SECOND }
                srv.protocols.set_http1(true)
                srv.protocols.set_unencrypted_http2(true)
                concurrently { srv.serve(listener) }
                let conn = listener.connect()
                concurrently { test.f(conn) }
                let start = time::now()
                let (_, err) = io::read_all(conn)
                if err != nil {
                    t.common.errorf("ReadAll from server: %v, want EOF", err)
                }
                {
                    let got = time::since(start)
                    let want = srv.read_header_timeout
                    if got != want {
                        t.common.errorf("connection closed after %v, want %v", got, want)
                    }
                }
            })
        })
    }
}

export function test_server_read_header_timeout_is_cleared(t: &testing::T) {
    run_synctest(t, test_server_read_header_timeout_is_cleared_inner, [HTTP2_UNENCRYPTED_MODE])
}

function test_server_read_header_timeout_is_cleared_inner(mutable t: &testing::T, mode: TestMode) {
    const TIMEOUT = time::SECOND
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write_header(200)
        new_response_controller(w).flush()
        time::sleep(2 * TIMEOUT)
        io::write_string(w, "ok")
    } as HandlerFunc, function(mutable s: &Server) {
        s.read_header_timeout = TIMEOUT
    }, opt_fake_net)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatalf("reading response body after ReadHeaderTimeout: %v", err)
    }
    {
        let want = "ok"
        if got as string != want {
            t.common.fatalf("response body = %q, want %q", got, want)
        }
    }
}

export function test_server_read_timeout(t: &testing::T) {
    run(t, test_server_read_timeout_inner, http3_skipped_mode)
}

function test_server_read_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let resp_body = "response body"
    {
        let mutable timeout = 5 * time::MILLISECOND
        loop {
            let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
                let (_, err) = io::copy(io::discard, req.body)
                if not errors::is(err, os::err_deadline_exceeded) {
                    t.common.errorf("server timed out reading request body: got err %v; want os.ErrDeadlineExceeded", err)
                }
                res.write(resp_body as [byte])
            } as HandlerFunc, function(mutable ts: &httptest::Server) {
                ts.config.read_header_timeout = -1
                ts.config.read_timeout = timeout
                t.common.logf("Server.Config.ReadTimeout = %v", timeout)
            })
            let mutable retries = atomic::Int32 {}
            (assert_as<&Transport>(cst.c.transport)).proxy = function(_: &Request) -> (&url::URL, Error) {
                if retries.add(1) != 1 {
                    return (nil, errors::new("too many retries"))
                }
                return (nil, nil)
            }
            let (pr, mutable pw) = io::pipe()
            let (res, mutable err) = cst.c.post(cst.ts.url, "text/apocryphal", pr)
            if err != nil {
                t.common.logf("Get error, retrying: %v", err)
                cst.close()
                timeout *= 2
                continue
            }
            defer res.body.close()
            let mutable got: [byte] = nil
            (got, err) = io::read_all(res.body)
            if got as string != resp_body or err != nil {
                t.common.errorf("client read response body: %q, %v; want %q, nil", got as string, err, resp_body)
            }
            pw.close()
            break
            timeout *= 2
        }
    }
}

export function test_server_no_read_timeout(t: &testing::T) {
    run(t, test_server_no_read_timeout_inner, http3_skipped_mode)
}

function test_server_no_read_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let req_body = "Hello, Gophers!"
    let res_body = "Hi, Gophers!"
    for timeout in [0, -1] {
        let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
            let mutable ctl = new_response_controller(res)
            ctl.enable_full_duplex()
            res.write_header(STATUS_OK)
            {
                let err = ctl.flush()
                if err != nil {
                    t.common.errorf("server flush response: %v", err)
                    return
                }
            }
            let (got, err) = io::read_all(req.body)
            if got as string != req_body or err != nil {
                t.common.errorf("server read request body: %v; got %q, want %q", err, got, req_body)
            }
            res.write(res_body as [byte])
        } as HandlerFunc, function(mutable ts: &httptest::Server) {
            ts.config.read_timeout = timeout
            t.common.logf("Server.Config.ReadTimeout = %d", timeout)
        })
        let (pr, mutable pw) = io::pipe()
        let (res, mutable err) = cst.c.post(cst.ts.url, "text/plain", pr)
        if err != nil {
            t.common.fatal(err)
        }
        defer res.body.close()
        time::sleep(10 * time::MILLISECOND)
        pw.write(req_body as [byte])
        pw.close()
        let mutable got: [byte] = nil
        (got, err) = io::read_all(res.body)
        if got as string != res_body or err != nil {
            t.common.errorf("client read response body: %v; got %v, want %q", err, got, res_body)
        }
    }
}

export function test_server_write_timeout(t: &testing::T) {
    run(t, test_server_write_timeout_inner, http3_skipped_mode)
}

function test_server_write_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    {
        let mutable timeout = 5 * time::MILLISECOND
        loop {
            let errc = Channel<Error>::new(2)
            let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
                errc.send(nil)
                let (_, err) = io::copy(res, 'a' as NeverEnding)
                errc.send(err)
            } as HandlerFunc, function(mutable ts: &httptest::Server) {
                ts.config.write_timeout = timeout
                t.common.logf("Server.Config.WriteTimeout = %v", timeout)
            })
            let mutable retries = atomic::Int32 {}
            (assert_as<&Transport>(cst.c.transport)).proxy = function(_: &Request) -> (&url::URL, Error) {
                if retries.add(1) != 1 {
                    return (nil, errors::new("too many retries"))
                }
                return (nil, nil)
            }
            let (res, mutable err) = cst.c.get(cst.ts.url)
            if err != nil {
                t.common.logf("Get error, retrying: %v", err)
                cst.close()
                timeout *= 2
                continue
            }
            defer res.body.close()
            (_, err) = io::copy(io::discard, res.body)
            if err == nil {
                t.common.errorf("client reading from truncated request body: got nil error, want non-nil")
            }
            wait race {
                errc.receive() => {
                    err = errc.receive()
                    if not errors::is(err, os::err_deadline_exceeded) {
                        t.common.errorf("server timed out writing request body: got err %v; want os.ErrDeadlineExceeded", err)
                    }
                    return
                }
                _ => {
                    t.common.logf("handler didn't run, retrying")
                    cst.close()
                }
            }
            timeout *= 2
        }
    }
}

export function test_server_no_write_timeout(t: &testing::T) {
    run(t, test_server_no_write_timeout_inner)
}

function test_server_no_write_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    for timeout in [0, -1] {
        let handler_done = Channel<struct {}>::new()
        let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
            defer handler_done.close()
            let (_, err) = io::copy(res, 'a' as NeverEnding)
            t.common.logf("server write response: %v", err)
        } as HandlerFunc, function(mutable ts: &httptest::Server) {
            ts.config.write_timeout = timeout
            t.common.logf("Server.Config.WriteTimeout = %d", timeout)
        })
        let (res, mutable err) = cst.c.get(cst.ts.url)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable n: int64 = 0
        (n, err) = io::copy_n(io::discard, res.body, 1 << 20)
        if n != 1 << 20 or err != nil {
            t.common.errorf("client read response body: %d, %v", n, err)
        }
        res.body.close()
        cst.ts.config.shutdown(context::background())
        handler_done.receive()
    }
}

// Test that the HTTP/2 server handles Server.WriteTimeout (Issue 18437)
export function test_write_deadline_extended_on_new_request(t: &testing::T) {
    run(t, test_write_deadline_extended_on_new_request_inner)
}

function test_write_deadline_extended_on_new_request_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let mutable ts = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.write_timeout = 250 * time::MILLISECOND
    }).ts
    let mutable c = ts.client()
    {
        let mutable i = 1
        while i <= 3 {
            let (req, mutable err) = new_request("GET", ts.url, nil)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable r: &http::Response = nil
            (r, err) = c.do(req)
            if err != nil {
                t.common.fatalf("http2 Get #%d: %v", i, err)
            }
            r.body.close()
            time::sleep(ts.config.write_timeout / 2)
            i += 1
        }
    }
}

// try_timeouts runs testFunc with increasing timeouts. Test passes on first success,
// and fails if all timeouts fail.
function try_timeouts(mutable t: &testing::T, test_func: (time::Duration) -> Error) {
    let tries: [time::Duration] = [250 * time::MILLISECOND, 500 * time::MILLISECOND, 1 * time::SECOND]
    for (i, timeout) in tries {
        let err = test_func(timeout)
        if err == nil {
            return
        }
        t.common.logf("failed at %v: %v", timeout, err)
        if i != tries.length() - 1 {
            t.common.logf("retrying at %v ...", tries[i + 1])
        }
    }
    t.common.fatal("all attempts failed")
}

// Test that the HTTP/2 server RSTs stream on slow write.
export function test_write_deadline_enforced_per_stream(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    set_parallel(t)
    run(t, function(t: &testing::T, mode: TestMode) {
        try_timeouts(t, function(timeout: time::Duration) -> Error {
            return test_write_deadline_enforced_per_stream_inner(t, mode, timeout)
        })
    }, http3_skipped_mode)
}

function test_write_deadline_enforced_per_stream_inner(t: &testing::T, mode: TestMode, timeout: time::Duration) -> Error {
    let first_request = Channel<boolean>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
        wait race {
            first_request.send(true) => {
            }
            _ => {
                time::sleep(timeout)
            }
        }
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.write_timeout = timeout / 2
    })
    defer cst.close()
    let mutable ts = cst.ts
    let mutable c = ts.client()
    let (mutable req, mutable err) = new_request("GET", ts.url, nil)
    if err != nil {
        return fmt::errorf("NewRequest: %v", err)
    }
    let mutable r: &http::Response = nil
    (r, err) = c.do(req)
    if err != nil {
        return fmt::errorf("Get #1: %v", err)
    }
    r.body.close()
    (req, err) = new_request("GET", ts.url, nil)
    if err != nil {
        return fmt::errorf("NewRequest: %v", err)
    }
    (r, err) = c.do(req)
    if err == nil {
        r.body.close()
        return fmt::errorf("Get #2 expected error, got nil")
    }
    if mode == HTTP2_MODE {
        let expected = "stream ID 3; INTERNAL_ERROR"
        if not strings::contains(err.error(), expected) {
            return fmt::errorf("http2 Get #2: expected error to contain %q, got %q", expected, err)
        }
    }
    return nil
}

// Test that the HTTP/2 server does not send RST when WriteDeadline not set.
export function test_no_write_deadline(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    set_parallel(t)
    defer after_test(t)
    run(t, function(t: &testing::T, mode: TestMode) {
        try_timeouts(t, function(timeout: time::Duration) -> Error {
            return test_no_write_deadline_inner(t, mode, timeout)
        })
    })
}

function test_no_write_deadline_inner(t: &testing::T, mode: TestMode, timeout: time::Duration) -> Error {
    let first_request = Channel<boolean>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(res: ResponseWriter, req: &Request) {
        wait race {
            first_request.send(true) => {
            }
            _ => {
                time::sleep(timeout)
            }
        }
    } as HandlerFunc)
    defer cst.close()
    let mutable ts = cst.ts
    let mutable c = ts.client()
    {
        let mutable i = 0
        while i < 2 {
            let (req, mutable err) = new_request("GET", ts.url, nil)
            if err != nil {
                return fmt::errorf("NewRequest: %v", err)
            }
            let mutable r: &http::Response = nil
            (r, err) = c.do(req)
            if err != nil {
                return fmt::errorf("Get #%d: %v", i, err)
            }
            r.body.close()
            i += 1
        }
    }
    return nil
}

// golang.org/issue/4741 -- setting only a write timeout that triggers
// shouldn't cause a handler to block forever on reads (next HTTP
// request) that will never happen.
export function test_only_write_timeout(t: &testing::T) {
    run(t, test_only_write_timeout_inner, [HTTP1_MODE])
}

function test_only_write_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable mu = sync::RWMutex {}
    let mutable conn: net::Conn = nil
    let after_timeout_errc = Channel<Error>::new(1)
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, req: &Request) {
        let buf = ([byte])::with_length(512 << 10)
        let (_, mutable err) = w.write(buf)
        if err != nil {
            t.common.errorf("handler Write error: %v", err)
            return
        }
        mu.r_lock()
        defer mu.r_unlock()
        if conn == nil {
            t.common.error("no established connection found")
            return
        }
        conn.set_write_deadline(time::now().add(-30 * time::SECOND))
        (_, err) = w.write(buf)
        after_timeout_errc.send(err)
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.listener = TrackLastConnListener { listener: ts.listener, mu: &mu, last: &conn }
    }).ts
    let mutable c = ts.client()
    let err = function() -> Error {
        let (res, mutable err) = c.get(ts.url)
        if err != nil {
            return err
        }
        (_, err) = io::copy(io::discard, res.body)
        res.body.close()
        return err
    }()
    if err == nil {
        t.common.errorf("expected an error copying body from Get request")
    }
    {
        let err = after_timeout_errc.receive()
        if err == nil {
            t.common.error("expected write error after timeout")
        }
    }
}

// TrackLastConnListener tracks the last net.Conn that was accepted.
struct TrackLastConnListener {
    export listener: net::Listener,
    mu: &sync::RWMutex,
    last: &net::Conn,
}

export function (self_recv: TrackLastConnListener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (self_recv: TrackLastConnListener).close() -> Error {
    return self_recv.listener.close()
}

export function (mutable l: TrackLastConnListener).accept() -> (net::Conn, Error) {
    let mutable c: net::Conn = nil
    let mutable err: Error = nil
    (c, err) = l.listener.accept()
    if err == nil {
        l.mu.lock()
        *l.last = c
        l.mu.unlock()
    }
    return (c, err)
}

// test_identity_response verifies that a handler can unset
export function test_identity_response(t: &testing::T) {
    run(t, test_identity_response_inner)
}

function test_identity_response_inner(mutable t: &testing::T, mode: TestMode) {
    if mode == HTTP2_MODE {
        t.common.skip("https://go.dev/issue/56019")
    }
    let handler = function(rw: ResponseWriter, mutable req: &Request) {
        rw.header().set("Content-Length", "3")
        rw.header().set("Transfer-Encoding", req.form_value("te"))
        when {
            req.form_value("overwrite") == "1" => {
                let (_, err) = rw.write("foo TOO LONG" as [byte])
                if err != err_content_length {
                    t.common.errorf("expected ErrContentLength; got %v", err)
                }
            }
            req.form_value("underwrite") == "1" => {
                rw.header().set("Content-Length", "500")
                rw.write("too short" as [byte])
            }
            _ => {
                rw.write("foo" as [byte])
            }
        }
    } as HandlerFunc
    let mutable ts = new_client_server_test(t, mode, handler).ts
    let mutable c = ts.client()
    for te in ["", "identity"] {
        let url = ts.url + "/?te=" + te
        let (res, err) = c.get(url)
        if err != nil {
            t.common.fatalf("error with Get of %s: %v", url, err)
        }
        {
            let cl = res.content_length
            let expected = 3 as int64
            if cl != expected {
                t.common.errorf("for %s expected res.ContentLength of %d; got %d", url, expected, cl)
            }
        }
        {
            let cl = res.header.get("Content-Length")
            let expected = "3"
            if cl != expected {
                t.common.errorf("for %s expected Content-Length header of %q; got %q", url, expected, cl)
            }
        }
        {
            let tl = res.transfer_encoding.length()
            let expected = 0
            if tl != expected {
                t.common.errorf("for %s expected len(res.TransferEncoding) of %d; got %d (%v)", url, expected, tl, res.transfer_encoding)
            }
        }
        res.body.close()
    }
    let url = ts.url + "/?overwrite=1"
    let (res, mutable err) = c.get(url)
    if err != nil {
        t.common.fatalf("error with Get of %s: %v", url, err)
    }
    res.body.close()
    if mode != HTTP1_MODE {
        return
    }
    let mutable conn: net::Conn = nil
    (conn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("error dialing: %v", err)
    }
    (_, err) = conn.write("GET /?underwrite=1 HTTP/1.1\r\nHost: foo\r\n\r\n" as [byte])
    if err != nil {
        t.common.fatalf("error writing: %v", err)
    }
    let (got, _) = io::read_all(conn)
    let expected_suffix = "\r\n\r\ntoo short"
    if not strings::has_suffix(got as string, expected_suffix) {
        t.common.errorf("Expected output to end with %q; got response body %q", expected_suffix, got as string)
    }
}

function test_tcp_connection_closes(mutable t: &testing::T, req: string, h: Handler) {
    set_parallel(t)
    let s = new_client_server_test(t, HTTP1_MODE, h).ts
    let (conn, mutable err) = net::dial("tcp", s.listener.addr().string())
    if err != nil {
        t.common.fatal("dial error:", err)
    }
    defer conn.close()
    (_, err) = fmt::fprint(conn, req)
    if err != nil {
        t.common.fatal("print error:", err)
    }
    let r = bufio::new_reader(conn)
    let mutable res: &http::Response = nil
    (res, err) = read_response(r, &Request { method: "GET" })
    if err != nil {
        t.common.fatal("ReadResponse error:", err)
    }
    (_, err) = io::read_all(r)
    if err != nil {
        t.common.fatal("read error:", err)
    }
    if not res.close {
        t.common.errorf("Response.Close = false; want true")
    }
}

function test_tcp_connection_stays_open(mutable t: &testing::T, req: string, handler: Handler) {
    set_parallel(t)
    let ts = new_client_server_test(t, HTTP1_MODE, handler).ts
    let (conn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    let br = bufio::new_reader(conn)
    {
        let mutable i = 0
        while i < 2 {
            {
                let (_, err) = io::write_string(conn, req)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let (res, err) = read_response(br, nil)
            if err != nil {
                t.common.fatalf("res %d: %v", i + 1, err)
            }
            {
                let (_, err) = io::copy(io::discard, res.body)
                if err != nil {
                    t.common.fatalf("res %d body copy: %v", i + 1, err)
                }
            }
            res.body.close()
            i += 1
        }
    }
}

// test_serve_http10_close verifies that HTTP/1.0 requests won't be kept alive.
export function test_serve_http10_close(t: &testing::T) {
    test_tcp_connection_closes(t, "GET / HTTP/1.0\r\n\r\n", function(w: ResponseWriter, r: &Request) {
        serve_file(w, r, "testdata/file")
    } as HandlerFunc)
}

// test_client_can_close verifies that clients can also force a connection to close.
export function test_client_can_close(t: &testing::T) {
    test_tcp_connection_closes(t, "GET / HTTP/1.1\r\nHost: foo\r\nConnection: close\r\n\r\n", function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc)
}

// TestHandlersCanSetConnectionClose verifies that handlers can force a connection to close,
// even for HTTP/1.1 requests.
export function test_handlers_can_set_connection_close11(t: &testing::T) {
    test_tcp_connection_closes(t, "GET / HTTP/1.1\r\nHost: foo\r\n\r\n\r\n", function(w: ResponseWriter, r: &Request) {
        w.header().set("Connection", "close")
    } as HandlerFunc)
}

export function test_handlers_can_set_connection_close10(t: &testing::T) {
    test_tcp_connection_closes(t, "GET / HTTP/1.0\r\nConnection: keep-alive\r\n\r\n", function(w: ResponseWriter, r: &Request) {
        w.header().set("Connection", "close")
    } as HandlerFunc)
}

export function test_http2_upgrade_closes_connection(t: &testing::T) {
    test_tcp_connection_closes(t, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc)
}

function send204(w: ResponseWriter, r: &Request) {
    w.write_header(204)
}

function send304(w: ResponseWriter, r: &Request) {
    w.write_header(304)
}

// Issue 15647: 204 responses can't have bodies, so HTTP/1.0 keep-alive conns should stay open.
export function test_http10_keep_alive204_response(t: &testing::T) {
    test_tcp_connection_stays_open(t, "GET / HTTP/1.0\r\nConnection: keep-alive\r\n\r\n", send204 as HandlerFunc)
}

export function test_http11_keep_alive204_response(t: &testing::T) {
    test_tcp_connection_stays_open(t, "GET / HTTP/1.1\r\nHost: foo\r\n\r\n", send204 as HandlerFunc)
}

export function test_http10_keep_alive304_response(t: &testing::T) {
    test_tcp_connection_stays_open(t, "GET / HTTP/1.0\r\nConnection: keep-alive\r\nIf-Modified-Since: Mon, 02 Jan 2006 15:04:05 GMT\r\n\r\n", send304 as HandlerFunc)
}

// Issue 15703
export function test_keep_alive_final_chunk_with_eof(t: &testing::T) {
    run(t, test_keep_alive_final_chunk_with_eof_inner)
}

function test_keep_alive_final_chunk_with_eof_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        (assert_as<Flusher>(w)).flush()
        w.write(("{\"Addr\": \"" + r.remote_addr + "\"}") as [byte])
    } as HandlerFunc)
    struct Data {
        export addr: string,
    }
    let mutable addrs: [Data; 2] = ([Data; 2])::zero()
    for i in 0..<addrs.length() {
        let (res, err) = cst.c.get(cst.ts.url)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = json::new_decoder(res.body).decode(&addrs[i])
            if err != nil {
                t.common.fatal(err)
            }
        }
        if addrs[i].addr == "" {
            t.common.fatal("no address")
        }
        res.body.close()
    }
    if addrs[0] != addrs[1] {
        t.common.fatalf("connection not reused")
    }
}

export function test_sets_remote_addr(t: &testing::T) {
    run(t, test_sets_remote_addr_inner)
}

function test_sets_remote_addr_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "%s", r.remote_addr)
    } as HandlerFunc)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatalf("Get error: %v", err)
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("ReadAll error: %v", err)
    }
    let ip = body as string
    if not strings::has_prefix(ip, "127.0.0.1:") and not strings::has_prefix(ip, "[::1]:") {
        t.common.fatalf("Expected local addr; got %q", ip)
    }
}

struct BlockingRemoteAddrListener {
    export listener: net::Listener,
    conns: Channel<net::Conn>,
}

export function (self_recv: BlockingRemoteAddrListener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (self_recv: BlockingRemoteAddrListener).close() -> Error {
    return self_recv.listener.close()
}

export function (l: &BlockingRemoteAddrListener).accept() -> (net::Conn, Error) {
    let (c, err) = l.listener.accept()
    if err != nil {
        return (nil, err)
    }
    let brac = &BlockingRemoteAddrConn { conn: c, addrs: Channel<net::Addr>::new(1) }
    l.conns.send(brac)
    return (brac, nil)
}

struct BlockingRemoteAddrConn {
    export conn: net::Conn,
    addrs: Channel<net::Addr>,
}

export function (self_recv: BlockingRemoteAddrConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: BlockingRemoteAddrConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: BlockingRemoteAddrConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: BlockingRemoteAddrConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: BlockingRemoteAddrConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: BlockingRemoteAddrConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: BlockingRemoteAddrConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (c: &BlockingRemoteAddrConn).remote_addr() -> net::Addr {
    return c.addrs.receive()
}

// Issue 12943
export function test_server_allows_blocking_remote_addr(t: &testing::T) {
    run(t, test_server_allows_blocking_remote_addr_inner, [HTTP1_MODE])
}

function test_server_allows_blocking_remote_addr_inner(mutable t: &testing::T, mode: TestMode) {
    let conns = Channel<net::Conn>::new()
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "RA:%s", r.remote_addr)
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.listener = &BlockingRemoteAddrListener { listener: ts.listener, conns: conns }
    }).ts
    let mutable c = ts.client()
    (assert_as<&Transport>(c.transport)).disable_keep_alives = true
    let fetch = function(num: integer, response: Channel<string>) {
        let (resp, mutable err) = c.get(ts.url)
        if err != nil {
            t.common.errorf("Request %d: %v", num, err)
            response.send("")
            return
        }
        defer resp.body.close()
        let mutable body: [byte] = nil
        (body, err) = io::read_all(resp.body)
        if err != nil {
            t.common.errorf("Request %d: %v", num, err)
            response.send("")
            return
        }
        response.send(body as string)
    }
    let response1c = Channel<string>::new(1)
    concurrently { fetch(1, response1c) }
    let conn1 = conns.receive()
    let response2c = Channel<string>::new(1)
    concurrently { fetch(2, response2c) }
    let conn2 = conns.receive()
    (assert_as<&BlockingRemoteAddrConn>(conn2)).addrs.send(&net::TCPAddr { ip: net::parse_ip("12.12.12.12"), port: 12 })
    let response2 = response2c.receive()
    {
        let g = response2
        let e = "RA:12.12.12.12:12"
        if g != e {
            t.common.fatalf("response 2 addr = %q; want %q", g, e)
        }
    }
    (assert_as<&BlockingRemoteAddrConn>(conn1)).addrs.send(&net::TCPAddr { ip: net::parse_ip("21.21.21.21"), port: 21 })
    let response1 = response1c.receive()
    {
        let g = response1
        let e = "RA:21.21.21.21:21"
        if g != e {
            t.common.fatalf("response 1 addr = %q; want %q", g, e)
        }
    }
}

// test_head_responses verifies that all MIME type sniffing and Content-Length
// counting of GET requests also happens on HEAD requests.
export function test_head_responses(t: &testing::T) {
    run(t, test_head_responses_inner)
}

function test_head_responses_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (_, mutable err) = w.write("<html>" as [byte])
        if err != nil {
            t.common.errorf("ResponseWriter.Write: %v", err)
        }
        (_, err) = io::copy(w, struct { export reader: io::Reader } { reader: strings::new_reader("789a") })
        if err != nil {
            t.common.errorf("Copy(ResponseWriter, ...): %v", err)
        }
    } as HandlerFunc)
    let (res, mutable err) = cst.c.head(cst.ts.url)
    if err != nil {
        t.common.error(err)
    }
    if res.transfer_encoding.length() > 0 {
        t.common.errorf("expected no TransferEncoding; got %v", res.transfer_encoding)
    }
    {
        let ct = res.header.get("Content-Type")
        if ct != "text/html; charset=utf-8" {
            t.common.errorf("Content-Type: %q; want text/html; charset=utf-8", ct)
        }
    }
    {
        let v = res.content_length
        if v != 10 and mode != HTTP3_MODE {
            t.common.errorf("Content-Length: %d; want 10", v)
        }
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.common.error(err)
    }
    if body.length() > 0 {
        t.common.errorf("got unexpected body %q", body as string)
    }
}

// Ensure ResponseWriter.ReadFrom doesn't write a body in response to a HEAD request.
// https://go.dev/issue/68609
export function test_head_reader_from(t: &testing::T) {
    run(t, test_head_reader_from_inner, [HTTP1_MODE])
}

function test_head_reader_from_inner(mutable t: &testing::T, mode: TestMode) {
    let want_body = strings::repeat("a", 4096)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        (assert_as<io::ReaderFrom>(w)).read_from(strings::new_reader(want_body))
    } as HandlerFunc)
    let (mutable res, mutable err) = cst.c.head(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got_body: [byte] = nil
    (got_body, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatal(err)
    }
    if got_body as string != want_body {
        t.common.errorf("got unexpected body len=%v, want %v", got_body.length(), want_body.length())
    }
}

// Ensure ResponseWriter.ReadFrom respects declared Content-Length header.
// https://go.dev/issue/78179.
export function test_reader_from_too_long(t: &testing::T) {
    run(t, test_reader_from_too_long_inner, [HTTP1_MODE])
}

function test_reader_from_too_long_inner(mutable t: &testing::T, mode: TestMode) {
    let content_len = 600
    let tests: [struct { name: string, reader: io::Reader, want_handler_err: Error }] = [
        struct { name: string, reader: io::Reader, want_handler_err: Error } { name: "reader of correct length", reader: strings::new_reader(strings::repeat("a", content_len)) },
        struct { name: string, reader: io::Reader, want_handler_err: Error } { name: "wrapped reader of correct outer length", reader: io::limit_reader(strings::new_reader(strings::repeat("a", 2 * content_len)), content_len as int64) },
        struct { name: string, reader: io::Reader, want_handler_err: Error } { name: "wrapped reader of correct inner length", reader: io::limit_reader(io::limit_reader(strings::new_reader(strings::repeat("a", 2 * content_len)), content_len as int64), (2 * content_len) as int64) },
        struct { name: string, reader: io::Reader, want_handler_err: Error } { name: "reader that is too long", reader: strings::new_reader(strings::repeat("a", 2 * content_len)), want_handler_err: err_content_length },
        struct { name: string, reader: io::Reader, want_handler_err: Error } { name: "wrapped reader that is too long", reader: io::limit_reader(strings::new_reader(strings::repeat("a", 2 * content_len)), (2 * content_len) as int64), want_handler_err: err_content_length }
    ]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
                w.header().set("Content-Length", strconv::itoa(content_len))
                let (n, err) = (assert_as<io::ReaderFrom>(w)).read_from(tc.reader)
                if n as integer != content_len or not errors::is(err, tc.want_handler_err) {
                    t.common.errorf("got %v, %v from w.ReadFrom; want %v, %v", n, err, content_len, tc.want_handler_err)
                }
            } as HandlerFunc)
            let (res, mutable err) = cst.c.get(cst.ts.url)
            if err != nil {
                t.common.fatal(err)
            }
            defer res.body.close()
            let mutable got_body: [byte] = nil
            (got_body, err) = io::read_all(res.body)
            if err != nil {
                t.common.fatal(err)
            }
            if got_body.length() != content_len {
                t.common.errorf("got unexpected body len=%v, want %v", got_body.length(), content_len)
            }
        })
    }
}

export function test_tls_handshake_timeout(t: &testing::T) {
    run(t, test_tls_handshake_timeout_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_tls_handshake_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable err_log = &strings::Builder {}
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.read_timeout = 250 * time::MILLISECOND
        ts.config.error_log = log::new(err_log, "", 0)
    })
    let ts = cst.ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("Dial: %v", err)
    }
    let buf: [byte; 1] = ([byte; 1])::zero()
    let mutable n: integer = 0
    (n, err) = conn.read(buf[..])
    if err == nil or n != 0 {
        t.common.errorf("Read = %d, %v; want an error and no bytes", n, err)
    }
    conn.close()
    cst.close()
    {
        let v = err_log.string()
        if not strings::contains(v, "timeout") and not strings::contains(v, "TLS handshake") {
            t.common.errorf("expected a TLS handshake timeout error; got %q", v)
        }
    }
}

export function test_tls_server(t: &testing::T) {
    run(t, test_tls_server_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_tls_server_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if r.tls != nil {
            w.header().set("X-TLS-Set", "true")
            if r.tls.handshake_complete {
                w.header().set("X-TLS-HandshakeComplete", "true")
            }
        }
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(io::discard, "", 0)
    }).ts
    let (idle_conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("Dial: %v", err)
    }
    defer idle_conn.close()
    if not strings::has_prefix(ts.url, "https://") {
        t.common.errorf("expected test TLS server to start with https://, got %q", ts.url)
        return
    }
    let mutable client = ts.client()
    let mutable res: &http::Response = nil
    (res, err) = client.get(ts.url)
    if err != nil {
        t.common.error(err)
        return
    }
    if res == nil {
        t.common.errorf("got nil Response")
        return
    }
    defer res.body.close()
    if res.header.get("X-TLS-Set") != "true" {
        t.common.errorf("expected X-TLS-Set response header")
        return
    }
    if res.header.get("X-TLS-HandshakeComplete") != "true" {
        t.common.errorf("expected X-TLS-HandshakeComplete header")
    }
}

struct FakeConnectionStateConn {
    export conn: net::Conn,
}

export function (self_recv: FakeConnectionStateConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: FakeConnectionStateConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: FakeConnectionStateConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: FakeConnectionStateConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: FakeConnectionStateConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: FakeConnectionStateConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: FakeConnectionStateConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: FakeConnectionStateConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (fcsc: &FakeConnectionStateConn).connection_state() -> tls::ConnectionState {
    return tls::ConnectionState { server_name: "example.com" }
}

export function test_tls_server_without_tls_conn(mutable t: &testing::T) {
    let (pr, pw) = net::pipe()
    let c = Channel<integer>::new()
    let listener = &OneConnListener { conn: &FakeConnectionStateConn { conn: pr } }
    let mutable server = &Server { handler: function(writer: ResponseWriter, request: &Request) {
        if request.tls == nil {
            t.common.fatal("request.TLS is nil, expected not nil")
        }
        if request.tls.server_name != "example.com" {
            t.common.fatalf("request.TLS.ServerName is %s, expected %s", request.tls.server_name, "example.com")
        }
        writer.header().set("X-TLS-ServerName", "example.com")
    } as HandlerFunc }
    concurrently { function() {
        let (mutable req, _) = new_request(METHOD_GET, "https://example.com", nil)
        req.write(pw)
        let (resp, _) = read_response(bufio::new_reader(pw), req)
        {
            let hdr = resp.header.get("X-TLS-ServerName")
            if hdr != "example.com" {
                t.common.errorf("response header X-TLS-ServerName is %s, expected %s", hdr, "example.com")
            }
        }
        c.close()
        pw.close()
    }() }
    server.serve(listener)
    c.receive()
    pr.close()
}

export function test_serve_tls(mutable t: &testing::T) {
    cond_skip_http2(t)
    defer after_test(t)
    defer set_test_hook_server_serve(nil)
    let (cert, mutable err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        t.common.fatal(err)
    }
    let tls_conf = &tls::Config { certificates: [cert] }
    let ln = new_local_listener(t)
    defer ln.close()
    let addr = ln.addr().string()
    let serving = Channel<boolean>::new(1)
    set_test_hook_server_serve(function(s: &Server, ln: net::Listener) {
        serving.send(true)
    })
    let handler = function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc
    let mutable s = &Server { addr: addr, tls_config: tls_conf, handler: handler }
    let errc = Channel<Error>::new(1)
    concurrently { function() {
        errc.send(s.serve_tls(ln, "", ""))
    }() }
    wait race {
        let err = errc.receive() => {
            t.common.fatalf("ServeTLS: %v", err)
        }
        serving.receive() => {
        }
    }
    let mutable c: &tls::Conn = nil
    (c, err) = tls::dial("tcp", ln.addr().string(), &tls::Config { insecure_skip_verify: true, next_protos: ["h2", "http/1.1"] })
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    {
        let got = c.connection_state().negotiated_protocol
        let want = "h2"
        if got != want {
            t.common.errorf("NegotiatedProtocol = %q; want %q", got, want)
        }
    }
    {
        let got = c.connection_state().negotiated_protocol_is_mutual
        let want = true
        if got != want {
            t.common.errorf("NegotiatedProtocolIsMutual = %v; want %v", got, want)
        }
    }
}

// Test that the HTTPS server nicely rejects plaintext HTTP/1.x requests.
export function test_tls_server_reject_http_requests(t: &testing::T) {
    run(t, test_tls_server_reject_http_requests_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_tls_server_reject_http_requests_inner(mutable t: &testing::T, mode: TestMode) {
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        t.common.error("unexpected HTTPS request")
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        let mutable err_buf = bytes::Buffer {}
        ts.config.error_log = log::new(&err_buf, "", 0)
    }).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    io::write_string(conn, "GET / HTTP/1.1\r\nHost: foo\r\n\r\n")
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(conn)
    if err != nil {
        t.common.fatal(err)
    }
    const WANT_PREFIX = "HTTP/1.0 400 Bad Request\r\n"
    if not strings::has_prefix(slurp as string, WANT_PREFIX) {
        t.common.errorf("response = %q; wanted prefix %q", slurp, WANT_PREFIX)
    }
}

// Issue 15908
export function test_automatic_http2_serve_no_tls_config(t: &testing::T) {
    test_automatic_http2_serve(t, nil, true)
}

export function test_automatic_http2_serve_non_h2_tls_config(t: &testing::T) {
    test_automatic_http2_serve(t, &tls::Config {}, false)
}

export function test_automatic_http2_serve_h2_tls_config(t: &testing::T) {
    test_automatic_http2_serve(t, &tls::Config { next_protos: ["h2"] }, true)
}

function test_automatic_http2_serve(mutable t: &testing::T, tls_conf: &tls::Config, want_h2: boolean) {
    set_parallel(t)
    defer after_test(t)
    let ln = new_local_listener(t)
    ln.close()
    let mutable s: Server = http::Server {}
    s.tls_config = tls_conf
    {
        let err = s.serve(ln)
        if err == nil {
            t.common.fatal("expected an error")
        }
    }
    let got_h2 = s.tls_next_proto["h2"] != nil
    if got_h2 != want_h2 {
        t.common.errorf("http2 configured = %v; want %v", got_h2, want_h2)
    }
}

export function test_automatic_http2_serve_with_tls_config(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let ln = new_local_listener(t)
    ln.close()
    let mutable s: Server = http::Server {}
    s.tls_config = &tls::Config { next_protos: ["h2"] }
    {
        let err = s.serve(ln)
        if err == nil {
            t.common.fatal("expected an error")
        }
    }
    let on = s.tls_next_proto["h2"] != nil
    if not on {
        t.common.errorf("http2 wasn't automatically enabled")
    }
}

export function test_automatic_http2_listen_and_serve(mutable t: &testing::T) {
    let (cert, err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        t.common.fatal(err)
    }
    test_automatic_http2_listen_and_serve_inner(t, &tls::Config { certificates: [cert] })
}

export function test_automatic_http2_listen_and_serve_get_certificate(mutable t: &testing::T) {
    let (mutable cert, err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        t.common.fatal(err)
    }
    test_automatic_http2_listen_and_serve_inner(t, &tls::Config { get_certificate: function(client_hello: &tls::ClientHelloInfo) -> (&tls::Certificate, Error) {
        return (&cert, nil)
    } })
}

export function test_automatic_http2_listen_and_serve_get_config_for_client(mutable t: &testing::T) {
    let (cert, err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        t.common.fatal(err)
    }
    let conf = &tls::Config { next_protos: ["h2"], certificates: [cert] }
    test_automatic_http2_listen_and_serve_inner(t, &tls::Config { get_config_for_client: function(client_hello: &tls::ClientHelloInfo) -> (&tls::Config, Error) {
        return (conf, nil)
    } })
}

function test_automatic_http2_listen_and_serve_inner(mutable t: &testing::T, tls_conf: &tls::Config) {
    cond_skip_http2(t)
    defer after_test(t)
    defer set_test_hook_server_serve(nil)
    let mutable ok: boolean = false
    let mutable s: &Server = nil
    const MAX_TRIES = 5
    let mutable ln: net::Listener = nil
    label 'try:
    let mutable try = 0
    while try < MAX_TRIES {
        ln = new_local_listener(t)
        let addr = ln.addr().string()
        ln.close()
        t.common.logf("Got %v", addr)
        let lnc = Channel<net::Listener>::new(1)
        set_test_hook_server_serve(function(s: &Server, ln: net::Listener) {
            lnc.send(ln)
        })
        s = &Server { addr: addr, tls_config: tls_conf }
        let errc = Channel<Error>::new(1)
        concurrently { function() {
            errc.send(s.listen_and_serve_tls("", ""))
        }() }
        wait race {
            let err = errc.receive() => {
                t.common.logf("On try #%v: %v", try + 1, err)
                continue
            }
            ln = lnc.receive() => {
                ok = true
                t.common.logf("Listening on %v", ln.addr().string())
                break 'try
            }
        }
        try += 1
    }
    if not ok {
        t.common.fatalf("Failed to start up after %d tries", MAX_TRIES)
    }
    defer ln.close()
    let (mutable c, err) = tls::dial("tcp", ln.addr().string(), &tls::Config { insecure_skip_verify: true, next_protos: ["h2", "http/1.1"] })
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    {
        let got = c.connection_state().negotiated_protocol
        let want = "h2"
        if got != want {
            t.common.errorf("NegotiatedProtocol = %q; want %q", got, want)
        }
    }
    {
        let got = c.connection_state().negotiated_protocol_is_mutual
        let want = true
        if got != want {
            t.common.errorf("NegotiatedProtocolIsMutual = %v; want %v", got, want)
        }
    }
}

struct ServerExpectTest {
    content_length: integer,
    chunked: boolean,
    expectation: string,
    read_body: boolean,
    expected_response: string,
}

function expect_test(content_length: integer, expectation: string, read_body: boolean, expected_response: string) -> ServerExpectTest {
    return ServerExpectTest {
        content_length: content_length,
        expectation: expectation,
        read_body: read_body,
        expected_response: expected_response,
    }
}

let server_expect_tests: [ServerExpectTest] = [
    expect_test(100, "100-continue", true, "100 Continue"),
    expect_test(100, "100-cOntInUE", true, "100 Continue"),
    expect_test(100, "", true, "200 OK"),
    expect_test(100, "100-continue", false, "401 Unauthorized"),
    expect_test(100, "", false, "401 Unauthorized"),
    expect_test(0, "a-pony", false, "417 Expectation Failed"),
    expect_test(0, "100-continue", true, "200 OK"),
    expect_test(0, "100-continue", false, "401 Unauthorized"),
    ServerExpectTest { expectation: "100-continue", read_body: true, chunked: true, expected_response: "100 Continue" }
]

// Tests that the server responds to the "Expect" request header
// correctly.
export function test_server_expect(t: &testing::T) {
    run(t, test_server_expect_inner, [HTTP1_MODE])
}

function test_server_expect_inner(mutable t: &testing::T, mode: TestMode) {
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if strings::contains(r.url.raw_query, "readbody=true") {
            io::read_all(r.body)
            w.write("Hi" as [byte])
        } else {
            w.write_header(STATUS_UNAUTHORIZED)
        }
    } as HandlerFunc).ts
    let run_test = function(test: ServerExpectTest) {
        let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatalf("Dial: %v", err)
        }
        defer conn.close()
        let write_body = test.content_length != 0 and strings::to_lower(test.expectation) != "100-continue"
        let mutable wg = sync::WaitGroup {}
        wg.add(1)
        defer wg.wait()
        concurrently { function() {
            defer wg.done()
            let mutable content_len = fmt::sprintf("Content-Length: %d", test.content_length)
            if test.chunked {
                content_len = "Transfer-Encoding: chunked"
            }
            let (_, mutable err) = fmt::fprintf(conn, "POST /?readbody=%v HTTP/1.1\r\n" + "Connection: close\r\n" + "%s\r\n" + "Expect: %s\r\nHost: foo\r\n\r\n", test.read_body, content_len, test.expectation)
            if err != nil {
                t.common.errorf("On test %#v, error writing request headers: %v", test, err)
                return
            }
            if write_body {
                let mutable targ: io::WriteCloser = struct { export writer: io::Writer, export closer: io::Closer } { writer: conn, closer: io::nop_closer(nil) }
                if test.chunked {
                    targ = httputil::new_chunked_writer(conn)
                }
                let body = strings::repeat("A", test.content_length)
                (_, err) = fmt::fprint(targ, body)
                if err == nil {
                    err = targ.close()
                }
                if err != nil {
                    if not test.read_body {
                        t.common.logf("On test %#v, acceptable error writing request body: %v", test, err)
                        return
                    }
                    t.common.errorf("On test %#v, error writing request body: %v", test, err)
                }
            }
        }() }
        let mutable bufr = bufio::new_reader(conn)
        let mutable line: string = ""
        (line, err) = bufr.read_string('\n')
        if err != nil {
            if write_body and not test.read_body {
                t.common.logf("On test %#v, acceptable error from ReadString: %v", test, err)
                return
            }
            t.common.fatalf("On test %#v, ReadString: %v", test, err)
        }
        if not strings::contains(line, test.expected_response) {
            t.common.errorf("On test %#v, got first line = %q; want %q", test, line, test.expected_response)
        }
    }
    for test in server_expect_tests {
        run_test(test)
    }
}

// Under a ~256KB (maxPostHandlerReadBytes) threshold, the server
// should consume client request bodies that a handler didn't read.
export function test_server_unread_request_body_little(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let mutable conn = &TestConn {}
    let body = strings::repeat("x", 100 << 10)
    conn.read_buf.write(fmt::sprintf("POST / HTTP/1.1\r\n" + "Host: test\r\n" + "Content-Length: %d\r\n" + "\r\n", body.length()) as [byte])
    conn.read_buf.write(body as [byte])
    let done = Channel<boolean>::new()
    let read_buf_len = function() -> integer {
        conn.read_mu.lock()
        defer conn.read_mu.unlock()
        return conn.read_buf.len()
    }
    let ls = &OneConnListener { conn: conn }
    concurrently { serve(ls, function(rw: ResponseWriter, req: &Request) {
        defer done.close()
        {
            let buf_len = read_buf_len()
            if buf_len < body.length() / 2 {
                t.common.errorf("on request, read buffer length is %d; expected about 100 KB", buf_len)
            }
        }
        rw.write_header(200)
        (assert_as<Flusher>(rw)).flush()
        {
            let g = read_buf_len()
            let e = 0
            if g != e {
                t.common.errorf("after WriteHeader, read buffer length is %d; want %d", g, e)
            }
        }
        {
            let c = rw.header().get("Connection")
            if c != "" {
                t.common.errorf("Connection header = %q; want \"\"", c)
            }
        }
    } as HandlerFunc) }
    done.receive()
}

// Over a ~256KB (maxPostHandlerReadBytes) threshold, the server
// should ignore client request bodies that a handler didn't read
// and close the connection.
export function test_server_unread_request_body_large(mutable t: &testing::T) {
    set_parallel(t)
    if testing::short() and testenv::builder() == "" {
        t.common.log("skipping in short mode")
    }
    let mutable conn = &TestConn {}
    let body = strings::repeat("x", 1 << 20)
    conn.read_buf.write(fmt::sprintf("POST / HTTP/1.1\r\n" + "Host: test\r\n" + "Content-Length: %d\r\n" + "\r\n", body.length()) as [byte])
    conn.read_buf.write(body as [byte])
    conn.closec = Channel<boolean>::new(1)
    let ls = &OneConnListener { conn: conn }
    concurrently { serve(ls, function(rw: ResponseWriter, req: &Request) {
        if conn.read_buf.len() < body.length() / 2 {
            t.common.errorf("on request, read buffer length is %d; expected about 1MB", conn.read_buf.len())
        }
        rw.write_header(200)
        (assert_as<Flusher>(rw)).flush()
        if conn.read_buf.len() < body.length() / 2 {
            t.common.errorf("post-WriteHeader, read buffer length is %d; expected about 1MB", conn.read_buf.len())
        }
    } as HandlerFunc) }
    conn.closec.receive()
    {
        let res = conn.write_buf.string()
        if not strings::contains(res, "Connection: close") {
            t.common.errorf("Expected a Connection: close header; got response: %s", res)
        }
    }
}

struct HandlerBodyCloseTest {
    body_size: integer,
    body_chunked: boolean,
    req_conn_close: boolean,
    want_eof_search: boolean,
    want_next_req: boolean,
}

function (t: HandlerBodyCloseTest).connection_header() -> string {
    if t.req_conn_close {
        return "Connection: close\r\n"
    }
    return ""
}

let handler_body_close_tests: [HandlerBodyCloseTest; 8] = [HandlerBodyCloseTest {
    body_size: 20 << 10,
    body_chunked: false,
    req_conn_close: false,
    want_eof_search: true,
    want_next_req: true,
}, HandlerBodyCloseTest {
    body_size: 20 << 10,
    body_chunked: true,
    req_conn_close: false,
    want_eof_search: true,
    want_next_req: true,
}, HandlerBodyCloseTest {
    body_size: 20 << 10,
    body_chunked: false,
    req_conn_close: true,
    want_eof_search: false,
    want_next_req: false,
}, HandlerBodyCloseTest {
    body_size: 20 << 10,
    body_chunked: true,
    req_conn_close: true,
    want_eof_search: true,
    want_next_req: false,
}, HandlerBodyCloseTest {
    body_size: 1 << 20,
    body_chunked: false,
    req_conn_close: false,
    want_eof_search: false,
    want_next_req: false,
}, HandlerBodyCloseTest {
    body_size: 1 << 20,
    body_chunked: true,
    req_conn_close: false,
    want_eof_search: true,
    want_next_req: false,
}, HandlerBodyCloseTest {
    body_size: 1 << 20,
    body_chunked: true,
    req_conn_close: true,
    want_eof_search: true,
    want_next_req: false,
}, HandlerBodyCloseTest {
    body_size: 1 << 20,
    body_chunked: false,
    req_conn_close: true,
    want_eof_search: false,
    want_next_req: false,
}]

export function test_handler_body_close(mutable t: &testing::T) {
    set_parallel(t)
    if testing::short() and testenv::builder() == "" {
        t.common.skip("skipping in -short mode")
    }
    for (i, tt) in handler_body_close_tests {
        test_handler_body_close_inner(t, i, tt)
    }
}

function test_handler_body_close_inner(mutable t: &testing::T, i: integer, tt: HandlerBodyCloseTest) {
    let mutable conn = &TestConn {}
    let body = strings::repeat("x", tt.body_size)
    if tt.body_chunked {
        conn.read_buf.write_string("POST / HTTP/1.1\r\n" + "Host: test\r\n" + tt.connection_header() + "Transfer-Encoding: chunked\r\n" + "\r\n")
        let cw = internal::new_chunked_writer(&conn.read_buf)
        io::write_string(cw, body)
        cw.close()
        conn.read_buf.write_string("\r\n")
    } else {
        conn.read_buf.write(fmt::sprintf("POST / HTTP/1.1\r\n" + "Host: test\r\n" + tt.connection_header() + "Content-Length: %d\r\n" + "\r\n", body.length()) as [byte])
        conn.read_buf.write(body as [byte])
    }
    if not tt.req_conn_close {
        conn.read_buf.write_string("GET / HTTP/1.1\r\nHost: test\r\n\r\n")
    }
    conn.closec = Channel<boolean>::new(1)
    let read_buf_len = function() -> integer {
        conn.read_mu.lock()
        defer conn.read_mu.unlock()
        return conn.read_buf.len()
    }
    let ls = &OneConnListener { conn: conn }
    let mutable num_reqs: integer = 0
    let mutable size0: integer = 0
    let mutable size1: integer = 0
    concurrently { serve(ls, function(rw: ResponseWriter, req: &Request) {
        num_reqs += 1
        if num_reqs == 1 {
            size0 = read_buf_len()
            req.body.close()
            size1 = read_buf_len()
        }
    } as HandlerFunc) }
    conn.closec.receive()
    if num_reqs < 1 or num_reqs > 2 {
        t.common.fatalf("%d. bug in test. unexpected number of requests = %d", i, num_reqs)
    }
    let did_search = size0 != size1
    if did_search != tt.want_eof_search {
        t.common.errorf("%d. did EOF search = %v; want %v (size went from %d to %d)", i, did_search, not did_search, size0, size1)
    }
    if tt.want_next_req and num_reqs != 2 {
        t.common.errorf("%d. numReq = %d; want 2", i, num_reqs)
    }
}

// TestHandlerBodyConsumer represents a function injected into a test handler to
// vary work done on a request Body.
struct TestHandlerBodyConsumer {
    name: string,
    f: (io::ReadCloser) -> unit,
}

let test_handler_body_consumers: [TestHandlerBodyConsumer] = [TestHandlerBodyConsumer { name: "nil", f: function(_: io::ReadCloser) {
} }, TestHandlerBodyConsumer { name: "close", f: function(r: io::ReadCloser) {
    r.close()
} }, TestHandlerBodyConsumer { name: "discard", f: function(r: io::ReadCloser) {
    io::copy(io::discard, r)
} }]

export function test_request_body_read_error_closes_connection(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    for handler in test_handler_body_consumers {
        let mutable conn = &TestConn {}
        conn.read_buf.write_string("POST /public HTTP/1.1\r\n" + "Host: test\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n" + "hax\r\n" + "GET /secret HTTP/1.1\r\n" + "Host: test\r\n" + "\r\n")
        conn.closec = Channel<boolean>::new(1)
        let ls = &OneConnListener { conn: conn }
        let mutable num_reqs: integer = 0
        concurrently { serve(ls, function(_: ResponseWriter, req: &Request) {
            num_reqs += 1
            if strings::contains(req.url.path, "secret") {
                t.common.error("Request for /secret encountered, should not have happened.")
            }
            handler.f(req.body)
        } as HandlerFunc) }
        conn.closec.receive()
        if num_reqs != 1 {
            t.common.errorf("Handler %v: got %d reqs; want 1", handler.name, num_reqs)
        }
    }
}

export function test_invalid_trailer_closes_connection(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    for handler in test_handler_body_consumers {
        let mutable conn = &TestConn {}
        conn.read_buf.write_string("POST /public HTTP/1.1\r\n" + "Host: test\r\n" + "Trailer: hack\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n" + "3\r\n" + "hax\r\n" + "0\r\n" + "I'm not a valid trailer\r\n" + "GET /secret HTTP/1.1\r\n" + "Host: test\r\n" + "\r\n")
        conn.closec = Channel<boolean>::new(1)
        let ln = &OneConnListener { conn: conn }
        let mutable num_reqs: integer = 0
        concurrently { serve(ln, function(_: ResponseWriter, req: &Request) {
            num_reqs += 1
            if strings::contains(req.url.path, "secret") {
                t.common.errorf("Handler %s, Request for /secret encountered, should not have happened.", handler.name)
            }
            handler.f(req.body)
        } as HandlerFunc) }
        conn.closec.receive()
        if num_reqs != 1 {
            t.common.errorf("Handler %s: got %d reqs; want 1", handler.name, num_reqs)
        }
    }
}

// SlowTestConn is a net.Conn that provides a means to simulate parts of a
// request being received piecemeal. Deadlines can be set and enforced in both
// Read and Write.
struct SlowTestConn {
    script: [any],
    closec: Channel<boolean>,
    mu: sync::Mutex,
    rd: time::Time,
    wd: time::Time,
    noop_conn: NoopConn,
}

export function (self_recv: SlowTestConn).local_addr() -> net::Addr {
    return self_recv.noop_conn.local_addr()
}

export function (self_recv: SlowTestConn).remote_addr() -> net::Addr {
    return self_recv.noop_conn.remote_addr()
}

export function (mutable c: &SlowTestConn).set_deadline(t: time::Time) -> Error {
    c.set_read_deadline(t)
    c.set_write_deadline(t)
    return nil
}

export function (mutable c: &SlowTestConn).set_read_deadline(t: time::Time) -> Error {
    c.mu.lock()
    defer c.mu.unlock()
    c.rd = t
    return nil
}

export function (mutable c: &SlowTestConn).set_write_deadline(t: time::Time) -> Error {
    c.mu.lock()
    defer c.mu.unlock()
    c.wd = t
    return nil
}

export function (mutable c: &SlowTestConn).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    c.mu.lock()
    defer c.mu.unlock()
    label 'restart:
    if not c.rd.is_zero() and time::now().after(c.rd) {
        return (0, syscall::ETIMEDOUT)
    }
    if c.script.length() == 0 {
        return (0, io::eof)
    }
    when c.script[0] is {
        time::Duration as cue => {
            if not c.rd.is_zero() {
                {
                    let remaining = time::until(c.rd)
                    if remaining < cue {
                        c.script[0] = cue - remaining
                        time::sleep(remaining)
                        return (0, syscall::ETIMEDOUT)
                    }
                }
            }
            c.script = c.script[1..]
            time::sleep(cue)
            jump 'restart
        }
        string as cue => {
            n = b.copy_from(cue)
            if cue.length() > n {
                c.script[0] = cue[n..]
            } else {
                c.script = c.script[1..]
            }
        }
        _ => {
            panic("unknown cue in slowTestConn script")
        }
    }
    return (n, err)
}

export function (c: &SlowTestConn).close() -> Error {
    wait race {
        c.closec.send(true) => {
        }
        _ => {
        }
    }
    return nil
}

export function (c: &SlowTestConn).write(b: [byte]) -> (integer, Error) {
    if not c.wd.is_zero() and time::now().after(c.wd) {
        return (0, syscall::ETIMEDOUT)
    }
    return (b.length(), nil)
}

export function test_request_body_timeout_closes_connection(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    defer after_test(t)
    for handler in test_handler_body_consumers {
        let conn = &SlowTestConn { script: ["POST /public HTTP/1.1\r\n" + "Host: test\r\n" + "Content-Length: 10000\r\n" + "\r\n", "foo bar baz", 600 * time::MILLISECOND, "GET /secret HTTP/1.1\r\n" + "Host: test\r\n" + "\r\n"], closec: Channel<boolean>::new(1) }
        let ls = &OneConnListener { conn: conn }
        let mutable num_reqs: integer = 0
        let mutable s = Server { handler: function(_: ResponseWriter, req: &Request) {
            num_reqs += 1
            if strings::contains(req.url.path, "secret") {
                t.common.error("Request for /secret encountered, should not have happened.")
            }
            handler.f(req.body)
        } as HandlerFunc, read_timeout: 400 * time::MILLISECOND }
        concurrently { s.serve(ls) }
        conn.closec.receive()
        if num_reqs != 1 {
            t.common.errorf("Handler %v: got %d reqs; want 1", handler.name, num_reqs)
        }
    }
}

// CancelableTimeoutContext overwrites the error message to DeadlineExceeded
struct CancelableTimeoutContext {
    export context: context::Context,
}

export function (self_recv: CancelableTimeoutContext).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: CancelableTimeoutContext).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: CancelableTimeoutContext).value(key: any) -> any {
    return self_recv.context.value(key)
}

export function (c: CancelableTimeoutContext).err() -> Error {
    if c.context.err() != nil {
        return context::deadline_exceeded
    }
    return nil
}

export function test_timeout_handler(t: &testing::T) {
    run(t, test_timeout_handler_inner)
}

function test_timeout_handler_inner(mutable t: &testing::T, mode: TestMode) {
    let send_hi = Channel<boolean>::new(1)
    let write_errors = Channel<Error>::new(1)
    let say_hi = function(w: ResponseWriter, r: &Request) {
        send_hi.receive()
        let (_, werr) = w.write("hi" as [byte])
        write_errors.send(werr)
    } as HandlerFunc
    let (ctx, cancel) = context::with_cancel(context::background())
    let h = new_test_timeout_handler(say_hi, CancelableTimeoutContext { context: ctx })
    let mutable cst = new_client_server_test(t, mode, h)
    send_hi.send(true)
    let (mutable res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.error(err)
    }
    {
        let g = res.status_code
        let e = STATUS_OK
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    let (mutable body, _) = io::read_all(res.body)
    {
        let g = body as string
        let e = "hi"
        if g != e {
            t.common.errorf("got body %q; expected %q", g, e)
        }
    }
    {
        let g = write_errors.receive()
        if g != nil {
            t.common.errorf("got unexpected Write error on first request: %v", g)
        }
    }
    cancel()
    (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.error(err)
    }
    {
        let g = res.status_code
        let e = STATUS_SERVICE_UNAVAILABLE
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    (body, _) = io::read_all(res.body)
    if not strings::contains(body as string, "<title>Timeout</title>") {
        t.common.errorf("expected timeout body; got %q", body as string)
    }
    {
        let g = res.header.get("Content-Type")
        let w = "text/html; charset=utf-8"
        if g != w {
            t.common.errorf("response content-type = %q; want %q", g, w)
        }
    }
    send_hi.send(true)
    {
        let g = write_errors.receive()
        let e = err_handler_timeout
        if g != e {
            t.common.errorf("expected Write error of %v; got %v", e, g)
        }
    }
}

// See issues 8209 and 8414.
export function test_timeout_handler_race(t: &testing::T) {
    run(t, test_timeout_handler_race_inner)
}

function test_timeout_handler_race_inner(t: &testing::T, mode: TestMode) {
    let delay_hi = function(w: ResponseWriter, r: &Request) {
        let (mutable ms, _) = strconv::atoi(r.url.path[1..])
        if ms == 0 {
            ms = 1
        }
        {
            let mutable i = 0
            while i < ms {
                w.write("hi" as [byte])
                time::sleep(time::MILLISECOND)
                i += 1
            }
        }
    } as HandlerFunc
    let mutable ts = new_client_server_test(t, mode, timeout_handler(delay_hi, 20 * time::MILLISECOND, "")).ts
    let mutable c = ts.client()
    let mutable wg = sync::WaitGroup {}
    let mutable gate = Channel<boolean>::new(10)
    let mutable n = 50
    if testing::short() {
        n = 10
        gate = Channel<boolean>::new(3)
    }
    {
        let mutable i = 0
        while i < n {
            gate.send(true)
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                defer function() {
                    gate.receive()
                }()
                let (res, err) = c.get(fmt::sprintf("%s/%d", ts.url, rand::intn(50)))
                if err == nil {
                    io::copy(io::discard, res.body)
                    res.body.close()
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

// See issues 8209 and 8414.
// Both issues involved panics in the implementation of TimeoutHandler.
export function test_timeout_handler_race_header(t: &testing::T) {
    run(t, test_timeout_handler_race_header_inner)
}

function test_timeout_handler_race_header_inner(mutable t: &testing::T, mode: TestMode) {
    let delay204 = function(w: ResponseWriter, r: &Request) {
        w.write_header(204)
    } as HandlerFunc
    let mutable ts = new_client_server_test(t, mode, timeout_handler(delay204, time::NANOSECOND, "")).ts
    let mutable wg = sync::WaitGroup {}
    let gate = Channel<boolean>::new(50)
    let mutable n = 500
    if testing::short() {
        n = 10
    }
    let mutable c = ts.client()
    {
        let mutable i = 0
        while i < n {
            gate.send(true)
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                defer function() {
                    gate.receive()
                }()
                let (res, err) = c.get(ts.url)
                if err != nil {
                    t.common.log(err)
                    return
                }
                defer res.body.close()
                io::copy(io::discard, res.body)
            }() }
            i += 1
        }
    }
    wg.wait()
}

// Issue 9162
export function test_timeout_handler_race_header_timeout(t: &testing::T) {
    run(t, test_timeout_handler_race_header_timeout_inner)
}

function test_timeout_handler_race_header_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let send_hi = Channel<boolean>::new(1)
    let write_errors = Channel<Error>::new(1)
    let say_hi = function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Type", "text/plain")
        send_hi.receive()
        let (_, werr) = w.write("hi" as [byte])
        write_errors.send(werr)
    } as HandlerFunc
    let (ctx, cancel) = context::with_cancel(context::background())
    let h = new_test_timeout_handler(say_hi, CancelableTimeoutContext { context: ctx })
    let mutable cst = new_client_server_test(t, mode, h)
    send_hi.send(true)
    let (mutable res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.error(err)
    }
    {
        let g = res.status_code
        let e = STATUS_OK
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    let (mutable body, _) = io::read_all(res.body)
    {
        let g = body as string
        let e = "hi"
        if g != e {
            t.common.errorf("got body %q; expected %q", g, e)
        }
    }
    {
        let g = write_errors.receive()
        if g != nil {
            t.common.errorf("got unexpected Write error on first request: %v", g)
        }
    }
    cancel()
    (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.error(err)
    }
    {
        let g = res.status_code
        let e = STATUS_SERVICE_UNAVAILABLE
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    (body, _) = io::read_all(res.body)
    if not strings::contains(body as string, "<title>Timeout</title>") {
        t.common.errorf("expected timeout body; got %q", body as string)
    }
    send_hi.send(true)
    {
        let g = write_errors.receive()
        let e = err_handler_timeout
        if g != e {
            t.common.errorf("expected Write error of %v; got %v", e, g)
        }
    }
}

// Issue 14568.
export function test_timeout_handler_start_timer_when_serving(t: &testing::T) {
    run(t, test_timeout_handler_start_timer_when_serving_inner)
}

function test_timeout_handler_start_timer_when_serving_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping sleeping test in -short mode")
    }
    let handler: HandlerFunc = function(w: ResponseWriter, _: &Request) {
        w.write_header(STATUS_NO_CONTENT)
    }
    let timeout = 300 * time::MILLISECOND
    let mutable ts = new_client_server_test(t, mode, timeout_handler(handler, timeout, "")).ts
    defer ts.close()
    let mutable c = ts.client()
    time::sleep(2 * timeout)
    let (res, err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.status_code != STATUS_NO_CONTENT {
        t.common.errorf("got res.StatusCode %d, want %v", res.status_code, STATUS_NO_CONTENT)
    }
}

export function test_timeout_handler_context_canceled(t: &testing::T) {
    run(t, test_timeout_handler_context_canceled_inner)
}

function test_timeout_handler_context_canceled_inner(mutable t: &testing::T, mode: TestMode) {
    let write_errors = Channel<Error>::new(1)
    let say_hi = function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Type", "text/plain")
        let mutable err: Error = nil
        {
            let mutable i = 0
            while i < 100 {
                (_, err) = w.write("a" as [byte])
                if err != nil {
                    break
                }
                time::sleep(1 * time::MILLISECOND)
                i += 1
            }
        }
        write_errors.send(err)
    } as HandlerFunc
    let (ctx, cancel) = context::with_cancel(context::background())
    cancel()
    let h = new_test_timeout_handler(say_hi, ctx)
    let mutable cst = new_client_server_test(t, mode, h)
    defer cst.close()
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.error(err)
    }
    {
        let g = res.status_code
        let e = STATUS_SERVICE_UNAVAILABLE
        if g != e {
            t.common.errorf("got res.StatusCode %d; expected %d", g, e)
        }
    }
    let (body, _) = io::read_all(res.body)
    {
        let g = body as string
        let e = ""
        if g != e {
            t.common.errorf("got body %q; expected %q", g, e)
        }
    }
    {
        let g = write_errors.receive()
        let e = context::canceled
        if g != e {
            t.common.errorf("got unexpected Write in handler: %v, want %g", g, e)
        }
    }
}

// https://golang.org/issue/15948
export function test_timeout_handler_empty_response(t: &testing::T) {
    run(t, test_timeout_handler_empty_response_inner)
}

function test_timeout_handler_empty_response_inner(mutable t: &testing::T, mode: TestMode) {
    let handler: HandlerFunc = function(w: ResponseWriter, _: &Request) {
    }
    let timeout = 300 * time::MILLISECOND
    let mutable ts = new_client_server_test(t, mode, timeout_handler(handler, timeout, "")).ts
    let mutable c = ts.client()
    let (res, err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.status_code != STATUS_OK {
        t.common.errorf("got res.StatusCode %d, want %v", res.status_code, STATUS_OK)
    }
}

// https://golang.org/issues/22084
export function test_timeout_handler_panic_recovery(t: &testing::T) {
    let wrapper = function(h: Handler) -> Handler {
        return timeout_handler(h, time::SECOND, "")
    }
    run(t, function(t: &testing::T, mode: TestMode) {
        test_handler_panic_inner(t, false, mode, wrapper, "intentional death for testing")
    }, test_not_parallel, http3_skipped_mode)
}

export function test_redirect_bad_path(mutable t: &testing::T) {
    let rr = httptest::new_recorder()
    let req = &Request { method: "GET", url: &url::URL { scheme: "http", path: "not-empty-but-no-leading-slash" } }
    redirect(rr, req, "", 304)
    if rr.code != 304 {
        t.common.errorf("Code = %d; want 304", rr.code)
    }
}

export function test_redirect_escaped_path(mutable t: &testing::T) {
    let base_url = "http://example.com/foo%2Fbar/"
    let redirect_url = "qux%2Fbaz"
    let req = httptest::new_request("GET", base_url, no_body)
    let mutable rr = httptest::new_recorder()
    redirect(rr, req, redirect_url, STATUS_MOVED_PERMANENTLY)
    let want_url = "/foo%2Fbar/qux%2Fbaz"
    {
        let got = rr.result().header.get("Location")
        if got != want_url {
            t.common.errorf("Redirect(%s, %s) = %s, want = %s", base_url, redirect_url, got, want_url)
        }
    }
}

// Test different URL formats and schemes
export function test_redirect(mutable t: &testing::T) {
    let (req, _) = new_request("GET", "http://example.com/qux/", nil)
    let tests: [struct { in: string, want: string }] = [
        struct { in: string, want: string } { in: "http://foobar.com/baz", want: "http://foobar.com/baz" },
        struct { in: string, want: string } { in: "https://foobar.com/baz", want: "https://foobar.com/baz" },
        struct { in: string, want: string } { in: "test://foobar.com/baz", want: "test://foobar.com/baz" },
        struct { in: string, want: string } { in: "//foobar.com/baz", want: "//foobar.com/baz" },
        struct { in: string, want: string } { in: "/foobar.com/baz", want: "/foobar.com/baz" },
        struct { in: string, want: string } { in: "foobar.com/baz", want: "/qux/foobar.com/baz" },
        struct { in: string, want: string } { in: "../quux/foobar.com/baz", want: "/quux/foobar.com/baz" },
        struct { in: string, want: string } { in: "///foobar.com/baz", want: "/foobar.com/baz" },
        struct { in: string, want: string } { in: "/foo?next=http://bar.com/", want: "/foo?next=http://bar.com/" },
        struct { in: string, want: string } { in: "http://localhost:8080/_ah/login?continue=http://localhost:8080/", want: "http://localhost:8080/_ah/login?continue=http://localhost:8080/" },
        struct { in: string, want: string } { in: "/фубар", want: "/%d1%84%d1%83%d0%b1%d0%b0%d1%80" },
        struct { in: string, want: string } { in: "http://foo.com/фубар", want: "http://foo.com/%d1%84%d1%83%d0%b1%d0%b0%d1%80" }
    ]
    for tt in tests {
        let mutable rec = httptest::new_recorder()
        redirect(rec, req, tt.in, 302)
        {
            let got = rec.code
            let want = 302
            if got != want {
                t.common.errorf("Redirect(%q) generated status code %v; want %v", tt.in, got, want)
            }
        }
        {
            let got = rec.header().get("Location")
            if got != tt.want {
                t.common.errorf("Redirect(%q) generated Location header %q; want %q", tt.in, got, tt.want)
            }
        }
    }
}

// Test that Redirect sets Content-Type header for GET and HEAD requests
// and writes a short HTML body, unless the request already has a Content-Type header.
export function test_redirect_content_type_and_body(mutable t: &testing::T) {
    struct CtHeader {
        export values: [string],
    }
    let tests: [struct { method: string, ct: &CtHeader, want_ct: string, want_body: string }] = [struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_GET,
        ct: nil,
        want_ct: "text/html; charset=utf-8",
        want_body: "<a href=\"/foo\">Found</a>.\n\n",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_HEAD,
        ct: nil,
        want_ct: "text/html; charset=utf-8",
        want_body: "",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_POST,
        ct: nil,
        want_ct: "",
        want_body: "",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_DELETE,
        ct: nil,
        want_ct: "",
        want_body: "",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: "foo",
        ct: nil,
        want_ct: "",
        want_body: "",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_GET,
        ct: &CtHeader { values: ["application/test"] },
        want_ct: "application/test",
        want_body: "",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_GET,
        ct: &CtHeader { values: [] },
        want_ct: "",
        want_body: "",
    }, struct { method: string, ct: &CtHeader, want_ct: string, want_body: string } {
        method: METHOD_GET,
        ct: &CtHeader { values: nil },
        want_ct: "",
        want_body: "",
    }]
    for tt in tests {
        let req = httptest::new_request(tt.method, "http://example.com/qux/", nil)
        let mutable rec = httptest::new_recorder()
        if tt.ct != nil {
            rec.header()["Content-Type"] = tt.ct.values
        }
        redirect(rec, req, "/foo", 302)
        {
            let got = rec.code
            let want = 302
            if got != want {
                t.common.errorf("Redirect(%q, %#v) generated status code %v; want %v", tt.method, tt.ct, got, want)
            }
        }
        {
            let got = rec.header().get("Content-Type")
            let want = tt.want_ct
            if got != want {
                t.common.errorf("Redirect(%q, %#v) generated Content-Type header %q; want %q", tt.method, tt.ct, got, want)
            }
        }
        let resp = rec.result()
        let (body, err) = io::read_all(resp.body)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let got = body as string
            let want = tt.want_body
            if got != want {
                t.common.errorf("Redirect(%q, %#v) generated Body %q; want %q", tt.method, tt.ct, got, want)
            }
        }
    }
}

// test_zero_length_post_and_response exercises an optimization done by the Transport:
// when there is no body (either because the method doesn't permit a body, or an
// explicit Content-Length of zero is present), then the transport can re-use the
// connection immediately. But when it re-uses the connection, it typically closes
// the previous request's body, which is not optimal for zero-lengthed bodies,
// as the client would then see http.ErrBodyReadAfterClose and not 0, io.EOF.
export function test_zero_length_post_and_response(t: &testing::T) {
    run(t, test_zero_length_post_and_response_inner)
}

function test_zero_length_post_and_response_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(rw: ResponseWriter, r: &Request) {
        let (all, err) = io::read_all(r.body)
        if err != nil {
            t.common.fatalf("handler ReadAll: %v", err)
        }
        if all.length() != 0 {
            t.common.errorf("handler got %d bytes; expected 0", all.length())
        }
        rw.header().set("Content-Length", "0")
    } as HandlerFunc)
    let (mutable req, mutable err) = new_request("POST", cst.ts.url, strings::new_reader(""))
    if err != nil {
        t.common.fatal(err)
    }
    req.content_length = 0
    let mutable resp: [&Response; 5] = ([&http::Response; 5])::zero()
    for i in 0..<resp.length() {
        (resp[i], err) = cst.c.do(req)
        if err != nil {
            t.common.fatalf("client post #%d: %v", i, err)
        }
    }
    for i in 0..<resp.length() {
        let (all, err) = io::read_all(resp[i].body)
        if err != nil {
            t.common.fatalf("req #%d: client ReadAll: %v", i, err)
        }
        if all.length() != 0 {
            t.common.errorf("req #%d: client got %d bytes; expected 0", i, all.length())
        }
    }
}

export function test_handler_panic_nil(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_handler_panic_inner(t, false, mode, nil, nil)
    }, test_not_parallel, http3_skipped_mode)
}

export function test_handler_panic(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_handler_panic_inner(t, false, mode, nil, "intentional death for testing")
    }, test_not_parallel, http3_skipped_mode)
}

export function test_handler_panic_with_hijack(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_handler_panic_inner(t, true, mode, nil, "intentional death for testing")
    }, [HTTP1_MODE])
}

function test_handler_panic_inner(mutable t: &testing::T, with_hijack: boolean, mode: TestMode, wrapper: (Handler) -> Handler, panic_value: any) {
    let (mutable pr, mutable pw) = io::pipe()
    defer pw.close()
    let mutable handler: Handler = function(w: ResponseWriter, r: &Request) {
        if with_hijack {
            let (rwc, _, err) = (assert_as<Hijacker>(w)).hijack()
            if err != nil {
                t.common.logf("unexpected error: %v", err)
            }
            defer rwc.close()
        }
        panic(panic_value)
    } as HandlerFunc
    if wrapper != nil {
        handler = wrapper(handler)
    }
    let mutable cst = new_client_server_test(t, mode, handler, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(pw, "", 0)
    })
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        let buf = ([byte])::with_length(4 << 10)
        let (_, err) = pr.read(buf)
        pr.close()
        if err != nil and err != io::eof {
            t.common.error(err)
        }
        done.send(true)
    }() }
    let (_, err) = cst.c.get(cst.ts.url)
    if err == nil {
        t.common.logf("expected an error")
    }
    if panic_value == nil {
        return
    }
    done.receive()
}

struct TerrorWriter {
    t: &testing::T,
}

export function (mutable w: TerrorWriter).write(p: [byte]) -> (integer, Error) {
    w.t.common.errorf("%s", p)
    return (p.length(), nil)
}

// Issue 16456: allow writing 0 bytes on hijacked conn to test hijack
// without any log spam.
export function test_server_write_hijack_zero_bytes(t: &testing::T) {
    run(t, test_server_write_hijack_zero_bytes_inner, [HTTP1_MODE])
}

function test_server_write_hijack_zero_bytes_inner(mutable t: &testing::T, mode: TestMode) {
    let done = Channel<struct {}>::new()
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        defer done.close()
        (assert_as<Flusher>(w)).flush()
        let (conn, _, mutable err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            t.common.errorf("Hijack: %v", err)
            return
        }
        defer conn.close()
        (_, err) = w.write(nil)
        if err != err_hijacked {
            t.common.errorf("Write error = %v; want ErrHijacked", err)
        }
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(TerrorWriter { t: t }, "Unexpected write: ", 0)
    }).ts
    let mutable c = ts.client()
    let (res, err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    done.receive()
}

export function test_server_no_date(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_server_no_header(t, mode, "Date")
    })
}

export function test_server_content_type(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_server_no_header(t, mode, "Content-Type")
    })
}

function test_server_no_header(mutable t: &testing::T, mode: TestMode, header: string) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header()[header] = nil
        io::write_string(w, "<html>foo</html>")
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    {
        let (got, ok) = res.header[header]
        if ok {
            t.common.fatalf("Expected no %s header; got %q", header, got)
        }
    }
}

export function test_strip_prefix(t: &testing::T) {
    run(t, test_strip_prefix_inner)
}

function test_strip_prefix_inner(mutable t: &testing::T, mode: TestMode) {
    let h = function(w: ResponseWriter, r: &Request) {
        w.header().set("X-Path", r.url.path)
        w.header().set("X-RawPath", r.url.raw_path)
    } as HandlerFunc
    let mutable ts = new_client_server_test(t, mode, strip_prefix("/foo/bar", h)).ts
    let mutable c = ts.client()
    let cases: [struct { req_path: string, path: string, raw_path: string }] = [struct { req_path: string, path: string, raw_path: string } { req_path: "/foo/bar/qux", path: "/qux", raw_path: "" }, struct { req_path: string, path: string, raw_path: string } { req_path: "/foo/bar%2Fqux", path: "/qux", raw_path: "%2Fqux" }, struct { req_path: string, path: string, raw_path: string } { req_path: "/foo%2Fbar/qux", path: "", raw_path: "" }, struct { req_path: string, path: string, raw_path: string } { req_path: "/bar", path: "", raw_path: "" }]
    for tc in cases {
        t.run(tc.req_path, function(mutable t: &testing::T) {
            let (res, err) = c.get(ts.url + tc.req_path)
            if err != nil {
                t.common.fatal(err)
            }
            res.body.close()
            if tc.path == "" {
                if res.status_code != STATUS_NOT_FOUND {
                    t.common.errorf("got %q, want 404 Not Found", res.status)
                }
                return
            }
            if res.status_code != STATUS_OK {
                t.common.fatalf("got %q, want 200 OK", res.status)
            }
            {
                let g = res.header.get("X-Path")
                let w = tc.path
                if g != w {
                    t.common.errorf("got Path %q, want %q", g, w)
                }
            }
            {
                let g = res.header.get("X-RawPath")
                let w = tc.raw_path
                if g != w {
                    t.common.errorf("got RawPath %q, want %q", g, w)
                }
            }
        })
    }
}

// https://golang.org/issue/18952.
export function test_strip_prefix_not_modify_request(mutable t: &testing::T) {
    let h = strip_prefix("/foo", not_found_handler())
    let req = httptest::new_request("GET", "/foo/bar", nil)
    h.serve_http(httptest::new_recorder(), req)
    if req.url.path != "/foo/bar" {
        t.common.errorf("StripPrefix should not modify the provided Request, but it did")
    }
}

export function test_request_limit(t: &testing::T) {
    run(t, test_request_limit_inner, http3_skipped_mode)
}

function test_request_limit_inner(mutable t: &testing::T, mode: TestMode) {
    let bytes_per_header = "header12345: val12345\r\n".length()
    let num_headers = (DEFAULT_MAX_HEADER_BYTES + 4096) / bytes_per_header + 1
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        t.common.fatalf("didn't expect to get request in Handler")
    } as HandlerFunc, function(mutable s: &Server) {
        s.max_header_value_count = num_headers
    }, opt_quiet_log)
    let (req, _) = new_request("GET", cst.ts.url, nil)
    for i in 0..<num_headers {
        req.header.set(fmt::sprintf("header%05d", i), fmt::sprintf("val%05d", i))
    }
    let (res, err) = cst.c.do(req)
    if res != nil {
        defer res.body.close()
    }
    if mode == HTTP2_MODE {
        if err == nil and res.status_code != 431 {
            t.common.fatalf("expected 431 response status; got: %d %s", res.status_code, res.status)
        }
    } else {
        if err != nil {
            t.common.fatalf("Do: %v", err)
        }
        if res.status_code != 431 {
            t.common.fatalf("expected 431 response status; got: %d %s", res.status_code, res.status)
        }
    }
}

export function test_request_header_value_count_limit(t: &testing::T) {
    run(t, test_request_header_value_count_limit_inner, http3_skipped_mode)
}

function test_request_header_value_count_limit_inner(mutable t: &testing::T, mode: TestMode) {
    let tests: [struct { name: string, limit: integer, setup: (&Request) -> unit, want_status: integer }] = [struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_status: integer } {
        name: "below limit",
        limit: 15,
        setup: function(req: &Request) {
            for i in 0..<5 {
                req.header.add(fmt::sprintf("X-Header-%d", i), "val")
            }
        },
        want_status: 200,
    }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_status: integer } {
        name: "above limit",
        limit: 15,
        setup: function(req: &Request) {
            for i in 0..<16 {
                req.header.add(fmt::sprintf("X-Header-%d", i), "val")
            }
        },
        want_status: 431,
    }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_status: integer } {
        name: "comma separated values count as one",
        limit: 15,
        setup: function(req: &Request) {
            let mutable vals = ([string])::with_length(16)
            for i in 0..<vals.length() {
                vals[i] = "val"
            }
            req.header.add("X-Comma", strings::join(vals, ", "))
        },
        want_status: 200,
    }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_status: integer } {
        name: "multiple values count as multiple",
        limit: 15,
        setup: function(req: &Request) {
            for _ in 0..<16 {
                req.header.add("X-Repeated", "val")
            }
        },
        want_status: 431,
    }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_status: integer } {
        name: "comma separated trailer values count as multiple",
        limit: 15,
        setup: function(mutable req: &Request) {
            req.body = no_body
            req.transfer_encoding = ["chunked"]
            req.trailer = Header::new()
            for i in 0..<16 {
                req.trailer[fmt::sprintf("X-Trailer-%d", i)] = nil
            }
        },
        want_status: 431,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
                w.write_header(STATUS_OK)
            } as HandlerFunc, function(mutable s: &Server) {
                s.max_header_value_count = tt.limit
            }, opt_quiet_log)
            let (req, _) = new_request("GET", cst.ts.url, nil)
            tt.setup(req)
            let (res, err) = cst.c.do(req)
            if err != nil {
                t.common.fatal(err)
            }
            defer res.body.close()
            if res.status_code != tt.want_status {
                t.common.errorf("got status %d, want %d", res.status_code, tt.want_status)
            }
        })
    }
}

export function test_request_trailer_header_value_count_limit(t: &testing::T) {
    run(t, test_request_trailer_header_value_count_limit_inner, http3_skipped_mode)
}

function test_request_trailer_header_value_count_limit_inner(mutable t: &testing::T, mode: TestMode) {
    let tests: [struct { name: string, limit: integer, setup: (&Request) -> unit, want_err: boolean }] = [struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_err: boolean } { name: "below limit", limit: 15, setup: function(mutable req: &Request) {
        req.trailer = Header::new()
        for i in 0..<14 {
            req.trailer.add(fmt::sprintf("X-Trailer-%d", i), "val")
        }
    } }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_err: boolean } {
        name: "above limit",
        limit: 15,
        setup: function(mutable req: &Request) {
            req.trailer = Header::new()
            for i in 0..<16 {
                req.trailer.add(fmt::sprintf("X-Trailer-%d", i), "val")
            }
        },
        want_err: true,
    }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_err: boolean } { name: "comma separated values count as one", limit: 15, setup: function(mutable req: &Request) {
        req.trailer = Header::new()
        let mutable vals = ([string])::with_length(16)
        for i in 0..<vals.length() {
            vals[i] = "val"
        }
        req.trailer.add("X-Comma-Trailer", strings::join(vals, ", "))
    } }, struct { name: string, limit: integer, setup: (&http::Request) -> unit, want_err: boolean } {
        name: "multiple values count as multiple",
        limit: 15,
        setup: function(mutable req: &Request) {
            req.trailer = Header::new()
            for _ in 0..<16 {
                req.trailer.add("X-Repeated-Trailer", "val")
            }
        },
        want_err: true,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
                let (_, err) = io::copy(io::discard, r.body)
                if (err != nil) != tt.want_err {
                    t.common.errorf("Read = %v, want %v", err, tt.want_err)
                }
            } as HandlerFunc, function(mutable s: &Server) {
                s.max_header_value_count = tt.limit
            }, opt_quiet_log)
            let (mutable req, _) = new_request("GET", cst.ts.url, strings::new_reader("some body"))
            req.transfer_encoding = ["chunked"]
            tt.setup(req)
            let (res, err) = cst.c.do(req)
            if err != nil and not tt.want_err {
                t.common.fatalf("unexpected Do error: %v", err)
            }
            if err == nil {
                res.body.close()
            }
        })
    }
}

type NeverEnding = byte

export function (b: NeverEnding).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = b as byte
    }
    return (p.length(), nil)
}

struct BodyLimitReader {
    mu: sync::Mutex,
    count: integer,
    limit: integer,
    closed: Channel<struct {}>,
}

export function (mutable r: &BodyLimitReader).read(mutable p: [byte]) -> (integer, Error) {
    r.mu.lock()
    defer r.mu.unlock()
    wait race {
        r.closed.receive() => {
            return (0, errors::new("closed"))
        }
        _ => {
        }
    }
    if r.count > r.limit {
        return (0, errors::new("at limit"))
    }
    r.count += p.length()
    for i in 0..<p.length() {
        p[i] = 'a'
    }
    return (p.length(), nil)
}

export function (mutable r: &BodyLimitReader).close() -> Error {
    r.mu.lock()
    defer r.mu.unlock()
    r.closed.close()
    return nil
}

export function test_request_body_limit(t: &testing::T) {
    run(t, test_request_body_limit_inner)
}

function test_request_body_limit_inner(mutable t: &testing::T, mode: TestMode) {
    const LIMIT = 1 << 20
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        r.body = max_bytes_reader(w, r.body, LIMIT)
        let (n, err) = io::copy(io::discard, r.body)
        if err == nil {
            t.common.errorf("expected error from io.Copy")
        }
        if n != LIMIT {
            t.common.errorf("io.Copy = %d, want %d", n, LIMIT)
        }
        let (mb_err, ok) = try_as<&MaxBytesError>(err)
        if not ok {
            t.common.errorf("expected MaxBytesError, got %T", err)
        }
        if mb_err.limit != LIMIT {
            t.common.errorf("MaxBytesError.Limit = %d, want %d", mb_err.limit, LIMIT)
        }
    } as HandlerFunc)
    let body = &BodyLimitReader { closed: Channel<struct {}>::new(), limit: LIMIT * 200 }
    let (req, _) = new_request("POST", cst.ts.url, body)
    let (resp, err) = cst.c.do(req)
    if err == nil {
        resp.body.close()
    }
    body.closed.receive()
    if body.count > LIMIT * 100 {
        t.common.errorf("handler restricted the request body to %d bytes, but client managed to write %d", LIMIT, body.count)
    }
}

// test_client_write_shutdown tests that if the client shuts down the write
// side of their TCP connection, the server doesn't send a 400 Bad Request.
export function test_client_write_shutdown(t: &testing::T) {
    run(t, test_client_write_shutdown_inner, http3_skipped_mode)
}

function test_client_write_shutdown_inner(mutable t: &testing::T, mode: TestMode) {
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping test; see https://golang.org/issue/17906")
    }
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("Dial: %v", err)
    }
    err = (assert_as<&net::TCPConn>(conn)).close_write()
    if err != nil {
        t.common.fatalf("CloseWrite: %v", err)
    }
    let mutable bs: [byte] = nil
    (bs, err) = io::read_all(conn)
    if err != nil {
        t.common.errorf("ReadAll: %v", err)
    }
    let got = bs as string
    if got != "" {
        t.common.errorf("read %q from server; want nothing", got)
    }
}

// Tests that chunked server responses that write 1 byte at a time are
// buffered before chunk headers are added, not after chunk headers.
export function test_server_buffered_chunking(mutable t: &testing::T) {
    let mutable conn = &TestConn {}
    conn.read_buf.write("GET / HTTP/1.1\r\nHost: foo\r\n\r\n" as [byte])
    conn.closec = Channel<boolean>::new(1)
    let ls = &OneConnListener { conn: conn }
    concurrently { serve(ls, function(rw: ResponseWriter, req: &Request) {
        (assert_as<Flusher>(rw)).flush()
        rw.write(['x'])
        rw.write(['y'])
        rw.write(['z'])
    } as HandlerFunc) }
    conn.closec.receive()
    if not bytes::has_suffix(conn.write_buf.bytes(), "\r\n\r\n3\r\nxyz\r\n0\r\n\r\n" as [byte]) {
        t.common.errorf("response didn't end with a single 3 byte 'xyz' chunk; got:\n%q", conn.write_buf.bytes())
    }
}

// Tests that the server flushes its response headers out when it's
// ignoring the response body and waits a bit before forcefully
// closing the TCP connection, causing the client to get a RST.
// See https://golang.org/issue/3595
export function test_server_graceful_close(t: &testing::T) {
    run(t, test_server_graceful_close_inner, [HTTP1_MODE], test_not_parallel)
}

function test_server_graceful_close_inner(t: &testing::T, mode: TestMode) {
    run_time_sensitive_test(t, [
        1 * time::MILLISECOND, 5 * time::MILLISECOND, 10 * time::MILLISECOND,
        50 * time::MILLISECOND, 100 * time::MILLISECOND, 500 * time::MILLISECOND, time::SECOND,
        5 * time::SECOND
    ], function(mutable t: &testing::T, timeout: time::Duration) -> Error {
        set_rst_avoidance_delay(t, timeout)
        t.common.logf("set RST avoidance delay to %v", timeout)
        const BODY_SIZE = 5 << 20
        let mutable req = fmt::sprintf("POST / HTTP/1.1\r\nHost: foo.com\r\nContent-Length: %d\r\n\r\n", BODY_SIZE) as [byte]
        {
            let mutable i = 0
            while i < BODY_SIZE {
                req = req.appending('x')
                i += 1
            }
        }
        let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
            error(w, "bye", STATUS_UNAUTHORIZED)
        } as HandlerFunc)
        defer cst.close()
        let ts = cst.ts
        let (conn, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            return err
        }
        let write_err = Channel<Error>::new()
        concurrently { function() {
            let (_, err) = conn.write(req)
            write_err.send(err)
        }() }
        defer function() {
            conn.close()
            write_err.receive()
        }()
        let mutable br = bufio::new_reader(conn)
        let mutable line_num = 0
        loop {
            let (line, err) = br.read_string('\n')
            if err == io::eof {
                break
            }
            if err != nil {
                return fmt::errorf("ReadLine: %v", err)
            }
            line_num += 1
            if line_num == 1 and not strings::contains(line, "401 Unauthorized") {
                t.common.errorf("Response line = %q; want a 401", line)
            }
        }
        return nil
    })
}

export function test_case_sensitive_method(t: &testing::T) {
    run(t, test_case_sensitive_method_inner)
}

function test_case_sensitive_method_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if r.method != "get" {
            t.common.errorf("Got method %q; want \"get\"", r.method)
        }
    } as HandlerFunc)
    defer cst.close()
    let (req, _) = new_request("get", cst.ts.url, nil)
    let (res, err) = cst.c.do(req)
    if err != nil {
        t.common.error(err)
        return
    }
    res.body.close()
}

// test_content_length_zero tests that for both an HTTP/1.0 and HTTP/1.1
// request (both keep-alive), when a Handler never writes any
// response, the net/http package adds a "Content-Length: 0" response
// header.
export function test_content_length_zero(t: &testing::T) {
    run(t, test_content_length_zero_inner, [HTTP1_MODE])
}

function test_content_length_zero_inner(mutable t: &testing::T, mode: TestMode) {
    let ts = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
    } as HandlerFunc).ts
    for version in ["HTTP/1.0", "HTTP/1.1"] {
        let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatalf("error dialing: %v", err)
        }
        (_, err) = fmt::fprintf(conn, "GET / %v\r\nConnection: keep-alive\r\nHost: foo\r\n\r\n", version)
        if err != nil {
            t.common.fatalf("error writing: %v", err)
        }
        let (req, _) = new_request("GET", "/", nil)
        let mutable res: &http::Response = nil
        (res, err) = read_response(bufio::new_reader(conn), req)
        if err != nil {
            t.common.fatalf("error reading response: %v", err)
        }
        {
            let te = res.transfer_encoding
            if te.length() > 0 {
                t.common.errorf("For version %q, Transfer-Encoding = %q; want none", version, te)
            }
        }
        {
            let cl = res.content_length
            if cl != 0 {
                t.common.errorf("For version %q, Content-Length = %v; want 0", version, cl)
            }
        }
        conn.close()
    }
}

export function test_close_notifier(t: &testing::T) {
    run(t, test_close_notifier_inner, [HTTP1_MODE])
}

function test_close_notifier_inner(mutable t: &testing::T, mode: TestMode) {
    let got_req = Channel<boolean>::new(1)
    let saw_close = Channel<boolean>::new(1)
    let mutable ts = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
        got_req.send(true)
        let cc = (assert_as<CloseNotifier>(rw)).close_notify()
        cc.receive()
        saw_close.send(true)
    } as HandlerFunc).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("error dialing: %v", err)
    }
    let diec = Channel<boolean>::new()
    concurrently { function() {
        (_, err) = fmt::fprintf(conn, "GET / HTTP/1.1\r\nConnection: keep-alive\r\nHost: foo\r\n\r\n")
        if err != nil {
            t.common.error(err)
            return
        }
        diec.receive()
        conn.close()
    }() }
    label 'for:
    loop {
        wait race {
            got_req.receive() => {
                diec.send(true)
            }
            saw_close.receive() => {
                break 'for
            }
        }
    }
    ts.close()
}

// Tests that a pipelined request does not cause the first request's
// Handler's CloseNotify channel to fire.
// Issue 13165 (where it used to deadlock), but behavior changed in Issue 23921.
export function test_close_notifier_pipelined(t: &testing::T) {
    run(t, test_close_notifier_pipelined_inner, [HTTP1_MODE])
}

function test_close_notifier_pipelined_inner(mutable t: &testing::T, mode: TestMode) {
    let got_req = Channel<boolean>::new(2)
    let saw_close = Channel<boolean>::new(2)
    let ts = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
        got_req.send(true)
        let cc = (assert_as<CloseNotifier>(rw)).close_notify()
        wait race {
            cc.receive() => {
                t.common.error("unexpected CloseNotify")
            }
            time::after(100 * time::MILLISECOND).receive() => {
            }
        }
        saw_close.send(true)
    } as HandlerFunc).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("error dialing: %v", err)
    }
    let diec = Channel<boolean>::new(1)
    defer diec.close()
    concurrently { function() {
        const REQ = "GET / HTTP/1.1\r\nConnection: keep-alive\r\nHost: foo\r\n\r\n"
        (_, err) = io::write_string(conn, REQ + REQ)
        if err != nil {
            t.common.error(err)
            return
        }
        diec.receive()
        conn.close()
    }() }
    let mutable reqs = 0
    let mutable closes = 0
    loop {
        wait race {
            got_req.receive() => {
                reqs += 1
                if reqs > 2 {
                    t.common.fatal("too many requests")
                }
            }
            saw_close.receive() => {
                closes += 1
                if closes > 1 {
                    return
                }
            }
        }
    }
}

export function test_close_notifier_chan_leak(t: &testing::T) {
    defer after_test(t)
    let req = req_bytes("GET / HTTP/1.0\nHost: golang.org")
    {
        let mutable i = 0
        while i < 20 {
            let mutable output = bytes::Buffer {}
            let conn = &RwTestConn { reader: bytes::new_reader(req), writer: &output, closec: Channel<boolean>::new(1) }
            let ln = &OneConnListener { conn: conn }
            let handler = function(rw: ResponseWriter, r: &Request) {
                _ = (assert_as<CloseNotifier>(rw)).close_notify()
            } as HandlerFunc
            concurrently { serve(ln, handler) }
            conn.closec.receive()
            i += 1
        }
    }
}

// Tests that we can use CloseNotifier in one request, and later call Hijack
// on a second request on the same connection.
// It also tests that the connReader stitches together its background
// 1-byte read for CloseNotifier when CloseNotifier doesn't fire with
// the rest of the second HTTP later.
// Issue 9763.
// HTTP/1-only test. (http2 doesn't have Hijack)
export function test_hijack_after_close_notifier(t: &testing::T) {
    run(t, test_hijack_after_close_notifier_inner, [HTTP1_MODE])
}

function test_hijack_after_close_notifier_inner(mutable t: &testing::T, mode: TestMode) {
    let script = Channel<string>::new(2)
    script.send("closenotify")
    script.send("hijack")
    script.close()
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let plan = script.receive()
        when plan is {
            "closenotify" => {
                (assert_as<CloseNotifier>(w)).close_notify()
                w.header().set("X-Addr", r.remote_addr)
            }
            "hijack" => {
                let (c, _, err) = (assert_as<Hijacker>(w)).hijack()
                if err != nil {
                    t.common.errorf("Hijack in Handler: %v", err)
                    return
                }
                {
                    let (_, ok) = try_as<&net::TCPConn>(c)
                    if not ok {
                        t.common.errorf("type of hijacked conn is %T; want *net.TCPConn", c)
                    }
                }
                fmt::fprintf(c, "HTTP/1.0 200 OK\r\nX-Addr: %v\r\nContent-Length: 0\r\n\r\n", r.remote_addr)
                c.close()
                return
            }
            _ => {
                panic("bogus plan; too many requests")
            }
        }
    } as HandlerFunc).ts
    let (res1, mutable err) = ts.client().get(ts.url)
    if err != nil {
        log::fatal(err)
    }
    let mutable res2: &http::Response = nil
    (res2, err) = ts.client().get(ts.url)
    if err != nil {
        log::fatal(err)
    }
    let addr1 = res1.header.get("X-Addr")
    let addr2 = res2.header.get("X-Addr")
    if addr1 == "" or addr1 != addr2 {
        t.common.errorf("addr1, addr2 = %q, %q; want same", addr1, addr2)
    }
}

export function test_hijack_before_request_body_read(t: &testing::T) {
    run(t, test_hijack_before_request_body_read_inner, [HTTP1_MODE])
}

function test_hijack_before_request_body_read_inner(mutable t: &testing::T, mode: TestMode) {
    let request_body = bytes::repeat("a" as [byte], 1 << 20)
    let body_okay = Channel<boolean>::new(1)
    let got_close_notify = Channel<boolean>::new(1)
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        defer body_okay.close()
        let req_body = r.body
        r.body = nil
        let gone = (assert_as<CloseNotifier>(w)).close_notify()
        let (slurp, err) = io::read_all(req_body)
        if err != nil {
            t.common.errorf("Body read: %v", err)
            return
        }
        if slurp.length() != request_body.length() {
            t.common.errorf("Backend read %d request body bytes; want %d", slurp.length(), request_body.length())
            return
        }
        if not bytes::equal(slurp, request_body) {
            t.common.error("Backend read wrong request body.")
            return
        }
        body_okay.send(true)
        gone.receive()
        got_close_notify.send(true)
    } as HandlerFunc).ts
    let (conn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    fmt::fprintf(conn, "POST / HTTP/1.1\r\nHost: foo\r\nContent-Length: %d\r\n\r\n%s", request_body.length(), request_body)
    if not (body_okay.receive()) {
        return
    }
    conn.close()
    got_close_notify.receive()
}

export function test_options(t: &testing::T) {
    run(t, test_options_inner, [HTTP1_MODE])
}

function test_options_inner(mutable t: &testing::T, mode: TestMode) {
    let uric = Channel<string>::new(2)
    let mutable mux = new_serve_mux()
    mux.handle_func("/", function(w: ResponseWriter, r: &Request) {
        uric.send(r.request_uri)
    })
    let ts = new_client_server_test(t, mode, mux).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    (_, err) = conn.write("OPTIONS * HTTP/1.1\r\nHost: foo.com\r\n\r\n" as [byte])
    if err != nil {
        t.common.fatal(err)
    }
    let br = bufio::new_reader(conn)
    let mutable res: &http::Response = nil
    (res, err) = read_response(br, &Request { method: "OPTIONS" })
    if err != nil {
        t.common.fatal(err)
    }
    if res.status_code != 200 {
        t.common.errorf("Got non-200 response to OPTIONS *: %#v", res)
    }
    (_, err) = conn.write("GET * HTTP/1.1\r\nHost: foo.com\r\n\r\n" as [byte])
    if err != nil {
        t.common.fatal(err)
    }
    (res, err) = read_response(br, &Request { method: "GET" })
    if err != nil {
        t.common.fatal(err)
    }
    if res.status_code != 400 {
        t.common.errorf("Got non-400 response to GET *: %#v", res)
    }
    (res, err) = get(ts.url + "/second")
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    {
        let got = uric.receive()
        if got != "/second" {
            t.common.errorf("Handler saw request for %q; want /second", got)
        }
    }
}

export function test_options_handler(t: &testing::T) {
    run(t, test_options_handler_inner, [HTTP1_MODE])
}

function test_options_handler_inner(mutable t: &testing::T, mode: TestMode) {
    let rc = Channel<&Request>::new(1)
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        rc.send(r)
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.disable_general_options_handler = true
    }).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    (_, err) = conn.write("OPTIONS * HTTP/1.1\r\nHost: foo.com\r\n\r\n" as [byte])
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = rc.receive()
        if got.method != "OPTIONS" or got.request_uri != "*" {
            t.common.errorf("Expected OPTIONS * request, got %v", got)
        }
    }
}

// Tests regarding the ordering of Write, WriteHeader, Header, and
// Flush calls. In Go 1.0, rw.WriteHeader immediately flushed the
// (*response).header to the wire. In Go 1.1, the actual wire flush is
// delayed, so we could maybe tack on a Content-Length and better
// Content-Type after we see more (or all) of the output. To preserve
// compatibility with Go 1, we need to be careful to track which
// headers were live at the time of WriteHeader, so we write the same
// ones, even if the handler modifies them (~erroneously) after the
// first Write.
export function test_header_to_wire(mutable t: &testing::T) {
    let tests: [struct { name: string, handler: (ResponseWriter, &Request) -> unit, check: (string, string) -> Error }] = [struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "write without Header", handler: function(rw: ResponseWriter, r: &Request) {
        rw.write("hello world" as [byte])
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Content-Length:") {
            return errors::new("no content-length")
        }
        if not strings::contains(got, "Content-Type: text/plain") {
            return errors::new("no content-type")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "Header mutation before write", handler: function(rw: ResponseWriter, r: &Request) {
        let h = rw.header()
        h.set("Content-Type", "some/type")
        rw.write("hello world" as [byte])
        h.set("Too-Late", "bogus")
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Content-Length:") {
            return errors::new("no content-length")
        }
        if not strings::contains(got, "Content-Type: some/type") {
            return errors::new("wrong content-type")
        }
        if strings::contains(got, "Too-Late") {
            return errors::new("don't want too-late header")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "write then useless Header mutation", handler: function(rw: ResponseWriter, r: &Request) {
        rw.write("hello world" as [byte])
        rw.header().set("Too-Late", "Write already wrote headers")
    }, check: function(got: string, logs: string) -> Error {
        if strings::contains(got, "Too-Late") {
            return errors::new("header appeared from after WriteHeader")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "flush then write", handler: function(rw: ResponseWriter, r: &Request) {
        (assert_as<Flusher>(rw)).flush()
        rw.write("post-flush" as [byte])
        rw.header().set("Too-Late", "Write already wrote headers")
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Transfer-Encoding: chunked") {
            return errors::new("not chunked")
        }
        if strings::contains(got, "Too-Late") {
            return errors::new("header appeared from after WriteHeader")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "header then flush", handler: function(rw: ResponseWriter, r: &Request) {
        rw.header().set("Content-Type", "some/type")
        (assert_as<Flusher>(rw)).flush()
        rw.write("post-flush" as [byte])
        rw.header().set("Too-Late", "Write already wrote headers")
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Transfer-Encoding: chunked") {
            return errors::new("not chunked")
        }
        if strings::contains(got, "Too-Late") {
            return errors::new("header appeared from after WriteHeader")
        }
        if not strings::contains(got, "Content-Type: some/type") {
            return errors::new("wrong content-type")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "sniff-on-first-write content-type", handler: function(rw: ResponseWriter, r: &Request) {
        rw.write("<html><head></head><body>some html</body></html>" as [byte])
        rw.header().set("Content-Type", "x/wrong")
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Content-Type: text/html") {
            return errors::new("wrong content-type; want html")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "explicit content-type wins", handler: function(rw: ResponseWriter, r: &Request) {
        rw.header().set("Content-Type", "some/type")
        rw.write("<html><head></head><body>some html</body></html>" as [byte])
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Content-Type: some/type") {
            return errors::new("wrong content-type; want html")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "empty handler", handler: function(rw: ResponseWriter, r: &Request) {
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Content-Length: 0") {
            return errors::new("want 0 content-length")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "only Header, no write", handler: function(rw: ResponseWriter, r: &Request) {
        rw.header().set("Some-Header", "some-value")
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "Some-Header") {
            return errors::new("didn't get header")
        }
        return nil
    } }, struct { name: string, handler: (http::ResponseWriter, &http::Request) -> unit, check: (string, string) -> Error } { name: "WriteHeader call", handler: function(rw: ResponseWriter, r: &Request) {
        rw.write_header(404)
        rw.header().set("Too-Late", "some-value")
    }, check: function(got: string, logs: string) -> Error {
        if not strings::contains(got, "404") {
            return errors::new("wrong status")
        }
        if strings::contains(got, "Too-Late") {
            return errors::new("shouldn't have seen Too-Late")
        }
        return nil
    } }]
    for tc in tests {
        let mutable ht = new_handler_test(tc.handler as HandlerFunc)
        let got = ht.raw_response("GET / HTTP/1.1\nHost: golang.org")
        let logs = ht.logbuf.string()
        {
            let err = tc.check(got, logs)
            if err != nil {
                t.common.errorf("%s: %v\nGot response:\n%s\n\n%s", tc.name, err, got, logs)
            }
        }
    }
}

struct ErrorListener {
    errs: [Error],
}

export function (mutable l: &ErrorListener).accept() -> (net::Conn, Error) {
    let c: net::Conn = nil
    let mutable err: Error = nil
    if l.errs.length() == 0 {
        return (nil, io::eof)
    }
    err = l.errs[0]
    l.errs = l.errs[1..]
    return (c, err)
}

export function (l: &ErrorListener).close() -> Error {
    return nil
}

export function (l: &ErrorListener).addr() -> net::Addr {
    return "test-address" as DummyAddr
}

export function test_accept_max_fds(mutable t: &testing::T) {
    set_parallel(t)
    let ln = &ErrorListener { errs: [&net::OpError { op: "accept", err: syscall::EMFILE }] }
    let mutable server = &Server { handler: function(_: ResponseWriter, _: &Request) {
    } as HandlerFunc as HandlerFunc, error_log: log::new(io::discard, "", 0) }
    let err = server.serve(ln)
    if err != io::eof {
        t.common.errorf("got error %v, want EOF", err)
    }
}

export function test_write_after_hijack(mutable t: &testing::T) {
    let req = req_bytes("GET / HTTP/1.1\nHost: golang.org")
    let mutable buf = strings::Builder {}
    let wrotec = Channel<boolean>::new(1)
    let conn = &RwTestConn { reader: bytes::new_reader(req), writer: &buf, closec: Channel<boolean>::new(1) }
    let handler = function(rw: ResponseWriter, r: &Request) {
        let (conn, mutable bufrw, err) = (assert_as<Hijacker>(rw)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        concurrently { function() {
            bufrw.writer.write("[hijack-to-bufw]" as [byte])
            bufrw.writer.flush()
            conn.write("[hijack-to-conn]" as [byte])
            conn.close()
            wrotec.send(true)
        }() }
    } as HandlerFunc
    let ln = &OneConnListener { conn: conn }
    concurrently { serve(ln, handler) }
    conn.closec.receive()
    wrotec.receive()
    {
        let g = buf.string()
        let w = "[hijack-to-bufw][hijack-to-conn]"
        if g != w {
            t.common.errorf("wrote %q; want %q", g, w)
        }
    }
}

export function test_double_hijack(mutable t: &testing::T) {
    let req = req_bytes("GET / HTTP/1.1\nHost: golang.org")
    let mutable buf = bytes::Buffer {}
    let conn = &RwTestConn { reader: bytes::new_reader(req), writer: &buf, closec: Channel<boolean>::new(1) }
    let handler = function(rw: ResponseWriter, r: &Request) {
        let (conn, _, mutable err) = (assert_as<Hijacker>(rw)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        (_, _, err) = (assert_as<Hijacker>(rw)).hijack()
        if err == nil {
            t.common.errorf("got err = nil;  want err != nil")
        }
        conn.close()
    } as HandlerFunc
    let ln = &OneConnListener { conn: conn }
    concurrently { serve(ln, handler) }
    conn.closec.receive()
}

// https://golang.org/issue/5955
// Note that this does not test the "request too large"
// exit path from the http server. This is intentional;
// not sending Connection: close is just a minor wire
// optimization and is pointless if dealing with a
// badly behaved client.
export function test_http10_connection_header(t: &testing::T) {
    run(t, test_http10_connection_header_inner, [HTTP1_MODE])
}

function test_http10_connection_header_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable mux = new_serve_mux()
    mux.handle("/", function(_: ResponseWriter, _: &Request) {
    } as HandlerFunc)
    let ts = new_client_server_test(t, mode, mux).ts
    let tests: [struct { req: string, expect: [string] }] = [struct { req: string, expect: [string] } { req: "GET / HTTP/1.0\r\n\r\n", expect: nil }, struct { req: string, expect: [string] } { req: "OPTIONS * HTTP/1.0\r\n\r\n", expect: nil }, struct { req: string, expect: [string] } { req: "GET / HTTP/1.0\r\nConnection: keep-alive\r\n\r\n", expect: ["keep-alive"] }]
    for tt in tests {
        let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatal("dial err:", err)
        }
        (_, err) = fmt::fprint(conn, tt.req)
        if err != nil {
            t.common.fatal("conn write err:", err)
        }
        let mutable resp: &http::Response = nil
        (resp, err) = read_response(bufio::new_reader(conn), &Request { method: "GET" })
        if err != nil {
            t.common.fatal("ReadResponse err:", err)
        }
        conn.close()
        resp.body.close()
        let got = resp.header["Connection"]
        if not slices::equal(got, tt.expect) {
            t.common.errorf("wrong Connection headers for request %q. Got %q expect %q", tt.req, got, tt.expect)
        }
    }
}

// See golang.org/issue/5660
export function test_server_reader_from_order(t: &testing::T) {
    run(t, test_server_reader_from_order_inner)
}

function test_server_reader_from_order_inner(mutable t: &testing::T, mode: TestMode) {
    let (pr, mutable pw) = io::pipe()
    const SIZE = 3 << 20
    let mutable cst = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
        rw.header().set("Content-Type", "text/plain")
        let done = Channel<boolean>::new()
        concurrently { function() {
            io::copy(rw, pr)
            done.close()
        }() }
        time::sleep(25 * time::MILLISECOND)
        let (n, err) = io::copy(io::discard, req.body)
        if err != nil {
            t.common.errorf("handler Copy: %v", err)
            return
        }
        if n != SIZE {
            t.common.errorf("handler Copy = %d; want %d", n, SIZE)
        }
        pw.write("hi" as [byte])
        pw.close()
        done.receive()
    } as HandlerFunc)
    let (req, mutable err) = new_request("POST", cst.ts.url, io::limit_reader('a' as NeverEnding, SIZE))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable res: &http::Response = nil
    (res, err) = cst.c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable all: [byte] = nil
    (all, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    if all as string != "hi" {
        t.common.errorf("Body = %q; want hi", all)
    }
}

// Issue 6157, Issue 6685
export function test_codes_preventing_content_type_and_body(mutable t: &testing::T) {
    for code in [STATUS_NOT_MODIFIED, STATUS_NO_CONTENT] {
        let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
            if r.url.path == "/header" {
                w.header().set("Content-Length", "123")
            }
            w.write_header(code)
            if r.url.path == "/more" {
                w.write("stuff" as [byte])
            }
        } as HandlerFunc)
        for req in [
            "GET / HTTP/1.0", "GET /header HTTP/1.0", "GET /more HTTP/1.0",
            "GET / HTTP/1.1\nHost: foo", "GET /header HTTP/1.1\nHost: foo",
            "GET /more HTTP/1.1\nHost: foo"
        ] {
            let got = ht.raw_response(req)
            let want_status = fmt::sprintf("%d %s", code, status_text(code))
            if not strings::contains(got, want_status) {
                t.common.errorf("Code %d: Wanted %q Modified for %q: %s", code, want_status, req, got)
            } else if strings::contains(got, "Content-Length") {
                t.common.errorf("Code %d: Got a Content-Length from %q: %s", code, req, got)
            } else if strings::contains(got, "stuff") {
                t.common.errorf("Code %d: Response contains a body from %q: %s", code, req, got)
            }
        }
    }
}

export function test_content_type_okay_on204(mutable t: &testing::T) {
    let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Length", "123")
        w.header().set("Content-Type", "foo/bar")
        w.write_header(204)
    } as HandlerFunc)
    let got = ht.raw_response("GET / HTTP/1.1\nHost: foo")
    if not strings::contains(got, "Content-Type: foo/bar") {
        t.common.errorf("Response = %q; want Content-Type: foo/bar", got)
    }
    if strings::contains(got, "Content-Length: 123") {
        t.common.errorf("Response = %q; don't want a Content-Length", got)
    }
}

// Issue 6995
// A server Handler can receive a Request, and then turn around and
// give a copy of that Request.Body out to the Transport (e.g. any
// proxy).  So then two people own that Request.Body (both the server
// and the http client), and both think they can close it on failure.
// Therefore, all incoming server requests Bodies need to be thread-safe.
export function test_transport_and_server_shared_body_race(t: &testing::T) {
    run(t, test_transport_and_server_shared_body_race_inner, test_not_parallel, http3_skipped_mode)
}

function test_transport_and_server_shared_body_race_inner(t: &testing::T, mode: TestMode) {
    run_time_sensitive_test(t, [
        1 * time::MILLISECOND, 5 * time::MILLISECOND, 10 * time::MILLISECOND,
        50 * time::MILLISECOND, 100 * time::MILLISECOND, 500 * time::MILLISECOND, time::SECOND,
        5 * time::SECOND
    ], function(mutable t: &testing::T, timeout: time::Duration) -> Error {
        set_rst_avoidance_delay(t, timeout)
        t.common.logf("set RST avoidance delay to %v", timeout)
        const BODY_SIZE = 1 << 20
        let mutable wg = sync::WaitGroup {}
        let mutable backend = new_client_server_test(t, mode, function(rw: ResponseWriter, mutable req: &Request) {
            wg.add(1)
            defer wg.done()
            let (n, err) = io::copy_n(rw, req.body, BODY_SIZE)
            t.common.logf("backend CopyN: %v, %v", n, err)
            req.context().done().receive()
        } as HandlerFunc)
        defer function() {
            wg.wait()
            backend.close()
        }()
        let mutable proxy: &ClientServerTest = nil
        proxy = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
            let (mutable req2, _) = new_request("POST", backend.ts.url, req.body)
            req2.content_length = BODY_SIZE
            let cancel = Channel<struct {}>::new()
            req2.cancel = cancel
            let (bresp, mutable err) = proxy.c.do(req2)
            if err != nil {
                t.common.errorf("Proxy outbound request: %v", err)
                return
            }
            (_, err) = io::copy_n(io::discard, bresp.body, BODY_SIZE / 2)
            if err != nil {
                t.common.errorf("Proxy copy error: %v", err)
                return
            }
            t.common.cleanup(function() {
                bresp.body.close()
            })
            if mode == HTTP2_MODE {
                cancel.close()
            } else {
                (assert_as<&Transport>(proxy.c.transport)).cancel_request(req2)
            }
            rw.write("OK" as [byte])
        } as HandlerFunc)
        defer proxy.close()
        let (req, _) = new_request("POST", proxy.ts.url, io::limit_reader('a' as NeverEnding, BODY_SIZE))
        let (res, err) = proxy.c.do(req)
        if err != nil {
            return fmt::errorf("original request: %v", err)
        }
        res.body.close()
        return nil
    })
}

// Test that a hanging Request.Body.Read from another task can't
// cause the Handler task's Request.Body.Close to block.
// See issue 7121.
export function test_request_body_close_doesnt_block(t: &testing::T) {
    run(t, test_request_body_close_doesnt_block_inner, [HTTP1_MODE])
}

function test_request_body_close_doesnt_block_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    let read_err_ch = Channel<Error>::new(1)
    let err_ch = Channel<Error>::new(2)
    let server = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
        concurrently { function(body: io::Reader) {
            let (_, err) = body.read(([byte])::with_length(100))
            read_err_ch.send(err)
        }(req.body) }
        time::sleep(500 * time::MILLISECOND)
    } as HandlerFunc).ts
    let close_conn = Channel<boolean>::new()
    defer close_conn.close()
    concurrently { function() {
        let (conn, mutable err) = net::dial("tcp", server.listener.addr().string())
        if err != nil {
            err_ch.send(err)
            return
        }
        defer conn.close()
        (_, err) = conn.write("POST / HTTP/1.1\r\nConnection: close\r\nHost: foo\r\nContent-Length: 100000\r\n\r\n" as [byte])
        if err != nil {
            err_ch.send(err)
            return
        }
        close_conn.receive()
    }() }
    wait race {
        let err = read_err_ch.receive() => {
            if err == nil {
                t.common.error("Read was nil. Expected error.")
            }
        }
        let err = err_ch.receive() => {
            t.common.error(err)
        }
    }
}

// test that ResponseWriter implements io.StringWriter.
export function test_response_writer_write_string(mutable t: &testing::T) {
    let okc = Channel<boolean>::new(1)
    let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
        let (_, ok) = try_as<io::StringWriter>(w)
        okc.send(ok)
    } as HandlerFunc)
    ht.raw_response("GET / HTTP/1.0")
    wait race {
        let ok = okc.receive() => {
            if not ok {
                t.common.error("ResponseWriter did not implement io.StringWriter")
            }
        }
        _ => {
            t.common.error("handler was never called")
        }
    }
}

export function test_server_conn_state(t: &testing::T) {
    run(t, test_server_conn_state_inner, [HTTP1_MODE])
}

function test_server_conn_state_inner(mutable t: &testing::T, mode: TestMode) {
    let handler = {
        "/": function(w: ResponseWriter, r: &Request) {
            fmt::fprintf(w, "Hello.")
        },
        "/close": function(w: ResponseWriter, r: &Request) {
            w.header().set("Connection", "close")
            fmt::fprintf(w, "Hello.")
        },
        "/hijack": function(w: ResponseWriter, r: &Request) {
            let (c, _, _) = (assert_as<Hijacker>(w)).hijack()
            c.write("HTTP/1.0 200 OK\r\nConnection: close\r\n\r\nHello." as [byte])
            c.close()
        },
        "/hijack-panic": function(w: ResponseWriter, r: &Request) {
            let (c, _, _) = (assert_as<Hijacker>(w)).hijack()
            c.write("HTTP/1.0 200 OK\r\nConnection: close\r\n\r\nHello." as [byte])
            c.close()
            panic("intentional panic")
        },
    }
    // A stateLog is a log of states over the lifetime of a connection.
    struct StateLog {
        active: net::Conn,
        got: [ConnState],
        want: [ConnState],
        complete: Channel<struct {}>,
    }
    let active_log = Channel<&StateLog>::new(1)
    let want_log = function(do_requests: () -> unit, want: [ConnState]...) {
        t.common.helper()
        let complete = Channel<struct {}>::new()
        active_log.send(&StateLog { want: want, complete: complete })
        do_requests()
        complete.receive()
        let sl = active_log.receive()
        if not slices::equal(sl.got, sl.want) {
            t.common.errorf("Request(s) produced unexpected state sequence.\nGot:  %v\nWant: %v", sl.got, sl.want)
        }
    }
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        handler[r.url.path](w, r)
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(io::discard, "", 0)
        ts.config.conn_state = function(c: net::Conn, state: ConnState) {
            if c == nil {
                t.common.errorf("nil conn seen in state %s", state)
                return
            }
            let mutable sl = active_log.receive()
            if sl.active == nil and state == STATE_NEW {
                sl.active = c
            } else if sl.active != c {
                t.common.errorf("unexpected conn in state %s", state)
                active_log.send(sl)
                return
            }
            sl.got = sl.got.appending(state)
            if sl.complete != nil and (sl.got.length() >= sl.want.length() or not slices::equal(sl.got, sl.want[..<sl.got.length()])) {
                sl.complete.close()
                sl.complete = nil
            }
            active_log.send(sl)
        }
    }).ts
    defer function() {
        active_log.send(&StateLog {})
        ts.close()
    }()
    let mutable c = ts.client()
    let must_get = function(url: string, mutable headers: [string]...) {
        t.common.helper()
        let (req, mutable err) = new_request("GET", url, nil)
        if err != nil {
            t.common.fatal(err)
        }
        while headers.length() > 0 {
            req.header.add(headers[0], headers[1])
            headers = headers[2..]
        }
        let mutable res: &http::Response = nil
        (res, err) = c.do(req)
        if err != nil {
            t.common.errorf("Error fetching %s: %v", url, err)
            return
        }
        (_, err) = io::read_all(res.body)
        defer res.body.close()
        if err != nil {
            t.common.errorf("Error reading %s: %v", url, err)
        }
    }
    want_log(function() {
        must_get(ts.url + "/")
        must_get(ts.url + "/close")
    }, STATE_NEW, STATE_ACTIVE, STATE_IDLE, STATE_ACTIVE, STATE_CLOSED)
    want_log(function() {
        must_get(ts.url + "/")
        must_get(ts.url + "/", "Connection", "close")
    }, STATE_NEW, STATE_ACTIVE, STATE_IDLE, STATE_ACTIVE, STATE_CLOSED)
    want_log(function() {
        must_get(ts.url + "/hijack")
    }, STATE_NEW, STATE_ACTIVE, STATE_HIJACKED)
    want_log(function() {
        must_get(ts.url + "/hijack-panic")
    }, STATE_NEW, STATE_ACTIVE, STATE_HIJACKED)
    want_log(function() {
        let (c, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        c.close()
    }, STATE_NEW, STATE_CLOSED)
    want_log(function() {
        let (c, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        {
            let (_, err) = io::write_string(c, "BOGUS REQUEST\r\n\r\n")
            if err != nil {
                t.common.fatal(err)
            }
        }
        c.read(([byte])::with_length(1))
        c.close()
    }, STATE_NEW, STATE_ACTIVE, STATE_CLOSED)
    want_log(function() {
        let (c, mutable err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        {
            let (_, err) = io::write_string(c, "GET / HTTP/1.1\r\nHost: foo\r\n\r\n")
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable res: &http::Response = nil
        (res, err) = read_response(bufio::new_reader(c), nil)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let (_, err) = io::copy(io::discard, res.body)
            if err != nil {
                t.common.fatal(err)
            }
        }
        c.close()
    }, STATE_NEW, STATE_ACTIVE, STATE_IDLE, STATE_CLOSED)
}

export function test_server_keep_alives_enabled_result_close(t: &testing::T) {
    run(t, test_server_keep_alives_enabled_result_close_inner, [HTTP1_MODE])
}

function test_server_keep_alives_enabled_result_close_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.set_keep_alives_enabled(false)
    }).ts
    let (res, err) = ts.client().get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if not res.close {
        t.common.errorf("Body.Close == false; want true")
    }
}

// golang.org/issue/7856
export function test_server_empty_body_race(t: &testing::T) {
    run(t, test_server_empty_body_race_inner)
}

function test_server_empty_body_race_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable n: int32 = 0
    let mutable cst = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
        atomic::add_int32(&n, 1)
    } as HandlerFunc, opt_quiet_log)
    let mutable wg = sync::WaitGroup {}
    const REQS = 20
    {
        let mutable i = 0
        while i < REQS {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let (mutable res, mutable err) = cst.c.get(cst.ts.url)
                if err != nil {
                    time::sleep(10 * time::MILLISECOND)
                    (res, err) = cst.c.get(cst.ts.url)
                    if err != nil {
                        t.common.error(err)
                        return
                    }
                }
                defer res.body.close()
                (_, err) = io::copy(io::discard, res.body)
                if err != nil {
                    t.common.error(err)
                    return
                }
            }() }
            i += 1
        }
    }
    wg.wait()
    {
        let got = atomic::load_int32(&n)
        if got != REQS {
            t.common.errorf("handler ran %d times; want %d", got, REQS)
        }
    }
}

export function test_server_conn_state_new(mutable t: &testing::T) {
    let mutable saw_new = false
    let mutable srv = &Server { conn_state: function(c: net::Conn, state: ConnState) {
        if state == STATE_NEW {
            saw_new = true
        }
    }, handler: function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc }
    srv.serve(&OneConnListener { conn: &RwTestConn { reader: strings::new_reader("GET / HTTP/1.1\r\nHost: foo\r\n\r\n"), writer: io::discard } })
    if not saw_new {
        t.common.error("StateNew not seen")
    }
}

struct CloseWriteTestConn {
    rw_test_conn: RwTestConn,
    did_close_write: boolean,
}

export function (self_recv: &CloseWriteTestConn).close() -> Error {
    return self_recv.rw_test_conn.close()
}

export function (self_recv: CloseWriteTestConn).local_addr() -> net::Addr {
    return self_recv.rw_test_conn.noop_conn.local_addr()
}

export function (self_recv: CloseWriteTestConn).read(p: [byte]) -> (integer, Error) {
    return self_recv.rw_test_conn.reader.read(p)
}

export function (self_recv: CloseWriteTestConn).remote_addr() -> net::Addr {
    return self_recv.rw_test_conn.noop_conn.remote_addr()
}

export function (self_recv: CloseWriteTestConn).set_deadline(t: time::Time) -> Error {
    return self_recv.rw_test_conn.noop_conn.set_deadline(t)
}

export function (self_recv: CloseWriteTestConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.rw_test_conn.noop_conn.set_read_deadline(t)
}

export function (self_recv: CloseWriteTestConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.rw_test_conn.noop_conn.set_write_deadline(t)
}

export function (self_recv: CloseWriteTestConn).write(p: [byte]) -> (integer, Error) {
    return self_recv.rw_test_conn.writer.write(p)
}

export function (mutable c: &CloseWriteTestConn).close_write() -> Error {
    c.did_close_write = true
    return nil
}

export function test_close_write(mutable t: &testing::T) {
    set_rst_avoidance_delay(t, 1 * time::MILLISECOND)
    let mutable srv: Server = http::Server {}
    let mutable test_conn = CloseWriteTestConn {}
    let c = export_server_new_conn(&srv, &test_conn)
    export_close_write_and_wait(c)
    if not test_conn.did_close_write {
        t.common.error("didn't see CloseWrite call")
    }
}

// This verifies that a handler can Flush and then Hijack.
// A similar test crashed once during development, but it was only
// testing this tangentially and temporarily until another TODO was
// fixed.
// So add an explicit test for this.
export function test_server_flush_and_hijack(t: &testing::T) {
    run(t, test_server_flush_and_hijack_inner, [HTTP1_MODE])
}

function test_server_flush_and_hijack_inner(mutable t: &testing::T, mode: TestMode) {
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        io::write_string(w, "Hello, ")
        (assert_as<Flusher>(w)).flush()
        let (conn, mutable buf, _) = (assert_as<Hijacker>(w)).hijack()
        buf.writer.write_string("6\r\nworld!\r\n0\r\n\r\n")
        {
            let err = buf.writer.flush()
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = conn.close()
            if err != nil {
                t.common.error(err)
            }
        }
    } as HandlerFunc).ts
    let (res, mutable err) = get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    let mutable all: [byte] = nil
    (all, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let want = "Hello, world!"
        if all as string != want {
            t.common.errorf("Got %q; want %q", all, want)
        }
    }
}

// golang.org/issue/8534 -- the Server shouldn't reuse a connection
// for keep-alive after it's seen any Write error (e.g. a timeout) on
// that net.Conn.
// To test, verify we don't timeout or see fewer unique client
// addresses (== unique connections) than requests.
export function test_server_keep_alive_after_write_error(t: &testing::T) {
    run(t, test_server_keep_alive_after_write_error_inner, [HTTP1_MODE])
}

function test_server_keep_alive_after_write_error_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    const NUM_REQ = 3
    let addrc = Channel<string>::new(NUM_REQ)
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        addrc.send(r.remote_addr)
        time::sleep(500 * time::MILLISECOND)
        (assert_as<Flusher>(w)).flush()
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.write_timeout = 250 * time::MILLISECOND
    }).ts
    let errc = Channel<Error>::new(NUM_REQ)
    concurrently { function() {
        defer errc.close()
        {
            let mutable i = 0
            while i < NUM_REQ {
                let (res, err) = get(ts.url)
                if res != nil {
                    res.body.close()
                }
                errc.send(err)
                i += 1
            }
        }
    }() }
    let mutable addr_seen = ({string: boolean})::new()
    let mutable num_okay = 0
    loop {
        wait race {
            let v = addrc.receive() => {
                addr_seen[v] = true
            }
            let (err, ok) = errc.receive() => {
                if not ok {
                    if addr_seen.length() != NUM_REQ {
                        t.common.errorf("saw %d unique client addresses; want %d", addr_seen.length(), NUM_REQ)
                    }
                    if num_okay != 0 {
                        t.common.errorf("got %d successful client requests; want 0", num_okay)
                    }
                    return
                }
                if err == nil {
                    num_okay += 1
                }
            }
        }
    }
}

// Issue 9987: shouldn't add automatic Content-Length (or
// Content-Type) if a Transfer-Encoding was set by the handler.
export function test_no_content_length_if_transfer_encoding(t: &testing::T) {
    run(t, test_no_content_length_if_transfer_encoding_inner, [HTTP1_MODE])
}

function test_no_content_length_if_transfer_encoding_inner(mutable t: &testing::T, mode: TestMode) {
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Transfer-Encoding", "foo")
        io::write_string(w, "<html>")
    } as HandlerFunc).ts
    let (c, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("Dial: %v", err)
    }
    defer c.close()
    {
        let (_, err) = io::write_string(c, "GET / HTTP/1.1\r\nHost: foo\r\n\r\n")
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable bs = bufio::new_scanner(c)
    let mutable got = strings::Builder {}
    while bs.scan() {
        if strings::trim_space(bs.text()) == "" {
            break
        }
        got.write_string(bs.text())
        got.write_byte('\n')
    }
    {
        let err = bs.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
    if strings::contains(got.string(), "Content-Length") {
        t.common.errorf("Unexpected Content-Length in response headers: %s", got.string())
    }
    if strings::contains(got.string(), "Content-Type") {
        t.common.errorf("Unexpected Content-Type in response headers: %s", got.string())
    }
}

// tolerate extra CRLF(s) before Request-Line on subsequent requests on a conn
// Issue 10876.
export function test_tolerate_crlf_before_request_line(mutable t: &testing::T) {
    let req = ("POST / HTTP/1.1\r\nHost: golang.org\r\nContent-Length: 3\r\n\r\nABC" + "\r\n\r\n" + "GET / HTTP/1.1\r\nHost: golang.org\r\n\r\n") as [byte]
    let mutable buf = bytes::Buffer {}
    let conn = &RwTestConn { reader: bytes::new_reader(req), writer: &buf, closec: Channel<boolean>::new(1) }
    let ln = &OneConnListener { conn: conn }
    let mutable num_req = 0
    concurrently { serve(ln, function(rw: ResponseWriter, r: &Request) {
        num_req += 1
    } as HandlerFunc) }
    conn.closec.receive()
    if num_req != 2 {
        t.common.errorf("num requests = %d; want 2", num_req)
        t.common.logf("Res: %s", buf.bytes())
    }
}

export function test_issue13893_expect100(mutable t: &testing::T) {
    let req = req_bytes("PUT /readbody HTTP/1.1\nUser-Agent: PycURL/7.22.0\nHost: 127.0.0.1:9000\nAccept: */*\nExpect: 100-continue\nContent-Length: 10\n\nHelloWorld\n\n")
    let mutable buf = bytes::Buffer {}
    let conn = &RwTestConn { reader: bytes::new_reader(req), writer: &buf, closec: Channel<boolean>::new(1) }
    let ln = &OneConnListener { conn: conn }
    concurrently { serve(ln, function(w: ResponseWriter, r: &Request) {
        {
            let (_, ok) = r.header["Expect"]
            if not ok {
                t.common.error("Expect header should not be filtered out")
            }
        }
    } as HandlerFunc) }
    conn.closec.receive()
}

export function test_issue11549_expect100(mutable t: &testing::T) {
    let req = req_bytes("PUT /readbody HTTP/1.1\nUser-Agent: PycURL/7.22.0\nHost: 127.0.0.1:9000\nAccept: */*\nExpect: 100-continue\nContent-Length: 10\n\nHelloWorldPUT /noreadbody HTTP/1.1\nUser-Agent: PycURL/7.22.0\nHost: 127.0.0.1:9000\nAccept: */*\nExpect: 100-continue\nContent-Length: 10\n\nGET /should-be-ignored HTTP/1.1\nHost: foo\n\n")
    let mutable buf = strings::Builder {}
    let conn = &RwTestConn { reader: bytes::new_reader(req), writer: &buf, closec: Channel<boolean>::new(1) }
    let ln = &OneConnListener { conn: conn }
    let mutable num_req = 0
    concurrently { serve(ln, function(w: ResponseWriter, r: &Request) {
        num_req += 1
        if r.url.path == "/readbody" {
            io::read_all(r.body)
        }
        io::write_string(w, "Hello world!")
    } as HandlerFunc) }
    conn.closec.receive()
    if num_req != 2 {
        t.common.errorf("num requests = %d; want 2", num_req)
    }
    if not strings::contains(buf.string(), "Connection: close\r\n") {
        t.common.errorf("expected 'Connection: close' in response; got: %s", buf.string())
    }
}

// If a Handler finishes and there's an unread request body,
// verify the server implicitly tries to do a read on it before replying.
export function test_handler_finish_skip_big_content_length_read(mutable t: &testing::T) {
    set_parallel(t)
    let mutable conn = new_test_conn()
    conn.read_buf.write_string("POST / HTTP/1.1\r\n" + "Host: test\r\n" + "Content-Length: 9999999999\r\n" + "\r\n" + strings::repeat("a", 1 << 20))
    let ls = &OneConnListener { conn: conn }
    let mutable in_handler_len: integer = 0
    concurrently { serve(ls, function(rw: ResponseWriter, req: &Request) {
        in_handler_len = conn.read_buf.len()
        rw.write_header(404)
    } as HandlerFunc) }
    conn.closec.receive()
    let after_handler_len = conn.read_buf.len()
    if after_handler_len != in_handler_len {
        t.common.errorf("unexpected implicit read. Read buffer went from %d -> %d", in_handler_len, after_handler_len)
    }
}

export function test_handler_sets_body_nil(t: &testing::T) {
    run(t, test_handler_sets_body_nil_inner)
}

function test_handler_sets_body_nil_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        r.body = nil
        fmt::fprintf(w, "%v", r.remote_addr)
    } as HandlerFunc)
    let get = function() -> string {
        let (res, mutable err) = cst.c.get(cst.ts.url)
        if err != nil {
            t.common.fatal(err)
        }
        defer res.body.close()
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        if err != nil {
            t.common.fatal(err)
        }
        return slurp as string
    }
    let a = get()
    let b = get()
    if a != b {
        t.common.errorf("Failed to reuse connections between requests: %v vs %v", a, b)
    }
}

// Test that we validate the Host header.
// Issue 11206 (invalid bytes in Host) and 13624 (Host present in HTTP/1.1)
export function test_server_validates_host_header(mutable t: &testing::T) {
    let tests: [struct { proto: string, host: string, want: integer }] = [
        struct { proto: string, host: string, want: integer } { proto: "HTTP/0.9", host: "", want: 505 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: \r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: 1.2.3.4\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: foo.com\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: foo-bar_baz.com\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: foo.com:80\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: ::1\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: [::1]\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: [::1]:80\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: [::1%25en0]:80\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: 1.2.3.4\r\n", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: \x06\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: \xff\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: {\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: }\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.1", host: "Host: first\r\nHost: second\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.0", host: "", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.0", host: "Host: first\r\nHost: second\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "HTTP/1.0", host: "Host: \xff\r\n", want: 400 },
        struct { proto: string, host: string, want: integer } { proto: "PRI * HTTP/2.0", host: "", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "CONNECT golang.org:443 HTTP/1.1", host: "", want: 200 },
        struct { proto: string, host: string, want: integer } { proto: "PRI / HTTP/2.0", host: "", want: 505 },
        struct { proto: string, host: string, want: integer } { proto: "GET / HTTP/2.0", host: "", want: 505 },
        struct { proto: string, host: string, want: integer } { proto: "GET / HTTP/3.0", host: "", want: 505 }
    ]
    for tt in tests {
        let mutable conn = new_test_conn()
        let mutable method_target = "GET / "
        if not strings::has_prefix(tt.proto, "HTTP/") {
            method_target = ""
        }
        io::write_string(&conn.read_buf, method_target + tt.proto + "\r\n" + tt.host + "\r\n")
        let ln = &OneConnListener { conn: conn }
        let mutable srv = Server { error_log: quiet_log, handler: function(_: ResponseWriter, _: &Request) {
        } as HandlerFunc }
        concurrently { srv.serve(ln) }
        conn.closec.receive()
        let (res, err) = read_response(bufio::new_reader(&conn.write_buf), nil)
        if err != nil {
            t.common.errorf("For %s %q, ReadResponse: %v", tt.proto, tt.host, res)
            continue
        }
        if res.status_code != tt.want {
            t.common.errorf("For %s %q, Status = %d; want %d", tt.proto, tt.host, res.status_code, tt.want)
        }
    }
}

export function test_server_handlers_can_handle_h2_pri(t: &testing::T) {
    run(t, test_server_handlers_can_handle_h2_pri_inner, [HTTP1_MODE])
}

function test_server_handlers_can_handle_h2_pri_inner(mutable t: &testing::T, mode: TestMode) {
    const UPGRADE_RESPONSE = "upgrade here"
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (conn, br, mutable err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        if r.method != "PRI" or r.request_uri != "*" {
            t.common.errorf("Got method/target %q %q; want PRI *", r.method, r.request_uri)
            return
        }
        if not r.close {
            t.common.errorf("Request.Close = true; want false")
        }
        const WANT = "SM\r\n\r\n"
        let buf = ([byte])::with_length(WANT.length())
        let mutable n: integer = 0
        (n, err) = io::read_full(br, buf)
        if err != nil or buf[..<n] as string != WANT {
            t.common.errorf("Read = %v, %v (%q), want %q", n, err, buf[..<n], WANT)
            return
        }
        io::write_string(conn, UPGRADE_RESPONSE)
    } as HandlerFunc).ts
    let (c, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("Dial: %v", err)
    }
    defer c.close()
    io::write_string(c, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n")
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(c)
    if err != nil {
        t.common.fatal(err)
    }
    if slurp as string != UPGRADE_RESPONSE {
        t.common.errorf("Handler response = %q; want %q", slurp, UPGRADE_RESPONSE)
    }
}

// Test that we validate the valid bytes in HTTP/1 headers.
// Issue 11207.
export function test_server_validates_headers(mutable t: &testing::T) {
    set_parallel(t)
    let tests: [struct { header: string, want: integer }] = [
        struct { header: string, want: integer } { header: "", want: 200 },
        struct { header: string, want: integer } { header: "Foo: bar\r\n", want: 200 },
        struct { header: string, want: integer } { header: "X-Foo: bar\r\n", want: 200 },
        struct { header: string, want: integer } { header: "Foo: a space\r\n", want: 200 },
        struct { header: string, want: integer } { header: "A space: foo\r\n", want: 400 },
        struct { header: string, want: integer } { header: "foo\xffbar: foo\r\n", want: 400 },
        struct { header: string, want: integer } { header: "foo\x00bar: foo\r\n", want: 400 },
        struct { header: string, want: integer } { header: "Foo: " + strings::repeat("x", 1 << 21) + "\r\n", want: 431 },
        struct { header: string, want: integer } { header: "Foo : bar\r\n", want: 400 },
        struct { header: string, want: integer } { header: "Foo\t: bar\r\n", want: 400 },
        struct { header: string, want: integer } { header: ": empty key\r\n", want: 400 },
        struct { header: string, want: integer } { header: "Content-Length: notdigits\r\n", want: 400 },
        struct { header: string, want: integer } { header: "Content-Length: notdigits\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n", want: 400 },
        struct { header: string, want: integer } { header: "foo: foo foo\r\n", want: 200 },
        struct { header: string, want: integer } { header: "foo: foo\tfoo\r\n", want: 200 },
        struct { header: string, want: integer } { header: "foo: foo\x00foo\r\n", want: 400 },
        struct { header: string, want: integer } { header: "foo: foo\x7ffoo\r\n", want: 400 },
        struct { header: string, want: integer } { header: "foo: foo\xfffoo\r\n", want: 200 }
    ]
    for tt in tests {
        let mutable conn = new_test_conn()
        io::write_string(&conn.read_buf, "GET / HTTP/1.1\r\nHost: foo\r\n" + tt.header + "\r\n")
        let ln = &OneConnListener { conn: conn }
        let mutable srv = Server { error_log: quiet_log, handler: function(_: ResponseWriter, _: &Request) {
        } as HandlerFunc }
        concurrently { srv.serve(ln) }
        conn.closec.receive()
        let (res, err) = read_response(bufio::new_reader(&conn.write_buf), nil)
        if err != nil {
            t.common.errorf("For %q, ReadResponse: %v", tt.header, res)
            continue
        }
        if res.status_code != tt.want {
            t.common.errorf("For %q, Status = %d; want %d", tt.header, res.status_code, tt.want)
        }
    }
}

export function test_server_request_context_cancel_serve_http_done(t: &testing::T) {
    run(t, test_server_request_context_cancel_serve_http_done_inner, http3_skipped_mode)
}

function test_server_request_context_cancel_serve_http_done_inner(mutable t: &testing::T, mode: TestMode) {
    let ctxc = Channel<context::Context>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        let ctx = r.context()
        wait race {
            ctx.done().receive() => {
                t.common.error("should not be Done in ServeHTTP")
            }
            _ => {
            }
        }
        ctxc.send(ctx)
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    let ctx = ctxc.receive()
    wait race {
        ctx.done().receive() => {
        }
        _ => {
            t.common.error("context should be done after ServeHTTP completes")
        }
    }
}

// Tests that the Request.Context available to the Handler is canceled
// if the peer closes their TCP connection. This requires that the server
// is always blocked in a Read call so it notices the EOF from the client.
// See issues 15927 and 15224.
export function test_server_request_context_cancel_conn_close(t: &testing::T) {
    run(t, test_server_request_context_cancel_conn_close_inner, [HTTP1_MODE])
}

function test_server_request_context_cancel_conn_close_inner(mutable t: &testing::T, mode: TestMode) {
    let in_handler = Channel<struct {}>::new()
    let handler_done = Channel<struct {}>::new()
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        in_handler.close()
        r.context().done().receive()
        handler_done.close()
    } as HandlerFunc).ts
    let (c, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    io::write_string(c, "GET / HTTP/1.1\r\nHost: foo\r\n\r\n")
    in_handler.receive()
    c.close()
    handler_done.receive()
}

export function test_server_context_server_context_key(t: &testing::T) {
    run(t, test_server_context_server_context_key_inner, http3_skipped_mode)
}

function test_server_context_server_context_key_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        let ctx = r.context()
        let got = ctx.value(server_context_key)
        {
            let (_, ok) = try_as<&Server>(got)
            if not ok {
                t.common.errorf("context value = %T; want *http.Server", got)
            }
        }
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}

export function test_server_context_local_addr_context_key(t: &testing::T) {
    run(t, test_server_context_local_addr_context_key_inner, http3_skipped_mode)
}

function test_server_context_local_addr_context_key_inner(mutable t: &testing::T, mode: TestMode) {
    let ch = Channel<any>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        ch.send(r.context().value(local_addr_context_key))
    } as HandlerFunc)
    {
        let (_, err) = cst.c.head(cst.ts.url)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let host = cst.ts.listener.addr().string()
    let got = ch.receive()
    {
        let (addr, ok) = try_as<net::Addr>(got)
        if not ok {
            t.common.errorf("local addr value = %T; want net.Addr", got)
        } else if fmt::sprint(addr) != host {
            t.common.errorf("local addr = %v; want %v", addr, host)
        }
    }
}

// https://golang.org/issue/15960
export function test_handler_set_transfer_encoding_chunked(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
        w.header().set("Transfer-Encoding", "chunked")
        w.write("hello" as [byte])
    } as HandlerFunc)
    let resp = ht.raw_response("GET / HTTP/1.1\nHost: foo")
    const HDR = "Transfer-Encoding: chunked"
    {
        let n = strings::count(resp, HDR)
        if n != 1 {
            t.common.errorf("want 1 occurrence of %q in response, got %v\nresponse: %v", HDR, n, resp)
        }
    }
}

// https://golang.org/issue/16063
export function test_handler_set_transfer_encoding_gzip(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
        w.header().set("Transfer-Encoding", "gzip")
        let mutable gz = gzip::new_writer(w)
        gz.write("hello" as [byte])
        gz.close()
    } as HandlerFunc)
    let resp = ht.raw_response("GET / HTTP/1.1\nHost: foo")
    for v in ["gzip", "chunked"] {
        let hdr = "Transfer-Encoding: " + v
        {
            let n = strings::count(resp, hdr)
            if n != 1 {
                t.common.errorf("want 1 occurrence of %q in response, got %v\nresponse: %v", hdr, n, resp)
            }
        }
    }
}

export function benchmark_client_server(b: &testing::B) {
    run(b, benchmark_client_server_inner, [HTTP1_MODE, HTTPS1_MODE, HTTP2_MODE])
}

function benchmark_client_server_inner(mutable b: &testing::B, mode: TestMode) {
    b.report_allocs()
    b.stop_timer()
    let mutable ts = new_client_server_test(b, mode, function(rw: ResponseWriter, r: &Request) {
        fmt::fprintf(rw, "Hello world.\n")
    } as HandlerFunc).ts
    b.start_timer()
    let mutable c = ts.client()
    {
        let mutable i = 0
        while i < b.n {
            let (res, mutable err) = c.get(ts.url)
            if err != nil {
                b.common.fatal("Get:", err)
            }
            let mutable all: [byte] = nil
            (all, err) = io::read_all(res.body)
            res.body.close()
            if err != nil {
                b.common.fatal("ReadAll:", err)
            }
            let body = all as string
            if body != "Hello world.\n" {
                b.common.fatal("Got body:", body)
            }
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_client_server_parallel(mutable b: &testing::B) {
    for parallelism in [4, 64] {
        b.run(fmt::sprint(parallelism), function(b: &testing::B) {
            run(b, function(b: &testing::B, mode: TestMode) {
                benchmark_client_server_parallel_inner(b, parallelism, mode)
            }, [HTTP1_MODE, HTTPS1_MODE, HTTP2_MODE])
        })
    }
}

function benchmark_client_server_parallel_inner(mutable b: &testing::B, parallelism: integer, mode: TestMode) {
    b.report_allocs()
    let mutable ts = new_client_server_test(b, mode, function(rw: ResponseWriter, r: &Request) {
        fmt::fprintf(rw, "Hello world.\n")
    } as HandlerFunc).ts
    b.reset_timer()
    b.set_parallelism(parallelism)
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable c = ts.client()
        while pb.next() {
            let (res, mutable err) = c.get(ts.url)
            if err != nil {
                b.common.logf("Get: %v", err)
                continue
            }
            let mutable all: [byte] = nil
            (all, err) = io::read_all(res.body)
            res.body.close()
            if err != nil {
                b.common.logf("ReadAll: %v", err)
                continue
            }
            let body = all as string
            if body != "Hello world.\n" {
                panic("Got body: " + body)
            }
        }
    })
}

// A benchmark for profiling the server without the HTTP client code.
// The client code runs in a subprocess.
// For use like:
// $ go test -c
// $ ./http.test -test.run='^$' -test.bench='^BenchmarkServer$' -test.benchtime=15s -test.cpuprofile=http.prof
// $ go tool pprof http.test http.prof
// (pprof) web
export function benchmark_server(mutable b: &testing::B) {
    b.report_allocs()
    {
        let url = os::getenv("GO_TEST_BENCH_SERVER_URL")
        if url != "" {
            let (n, err) = strconv::atoi(os::getenv("GO_TEST_BENCH_CLIENT_N"))
            if err != nil {
                panic(err)
            }
            {
                let mutable i = 0
                while i < n {
                    let (res, mutable err) = get(url)
                    if err != nil {
                        log::panicf("Get: %v", err)
                    }
                    let mutable all: [byte] = nil
                    (all, err) = io::read_all(res.body)
                    res.body.close()
                    if err != nil {
                        log::panicf("ReadAll: %v", err)
                    }
                    let body = all as string
                    if body != "Hello world.\n" {
                        log::panicf("Got body: %q", body)
                    }
                    i += 1
                }
            }
            os::exit(0)
            return
        }
    }
    let res = "Hello world.\n" as [byte]
    b.stop_timer()
    let mutable ts = httptest::new_server(function(rw: ResponseWriter, r: &Request) {
        rw.header().set("Content-Type", "text/html; charset=utf-8")
        rw.write(res)
    } as HandlerFunc)
    defer ts.close()
    b.start_timer()
    let mutable cmd = testenv::command(b, os::args[0], "-test.run=^$", "-test.bench=^BenchmarkServer$")
    cmd.env = [fmt::sprintf("GO_TEST_BENCH_CLIENT_N=%d", b.n), fmt::sprintf("GO_TEST_BENCH_SERVER_URL=%s", ts.url)].extend(os::environ())
    let (out, err) = cmd.combined_output()
    if err != nil {
        b.common.errorf("Test failure: %v, with output: %s", err, out)
    }
}

// get_no_body wraps Get but closes any Response.Body before returning the response.
function get_no_body(url_str: string) -> (&Response, Error) {
    let (res, err) = get(url_str)
    if err != nil {
        return (nil, err)
    }
    res.body.close()
    return (res, nil)
}

// A benchmark for profiling the client without the HTTP server code.
// The server code runs in a subprocess.
export function benchmark_client(mutable b: &testing::B) {
    let data = "Hello world.\n" as [byte]
    let url = start_client_benchmark_server(b, function(w: ResponseWriter, _: &Request) {
        w.header().set("Content-Type", "text/html; charset=utf-8")
        w.write(data)
    } as HandlerFunc)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (res, mutable err) = get(url)
            if err != nil {
                b.common.fatalf("Get: %v", err)
            }
            let mutable body: [byte] = nil
            (body, err) = io::read_all(res.body)
            res.body.close()
            if err != nil {
                b.common.fatalf("ReadAll: %v", err)
            }
            if not bytes::equal(body, data) {
                b.common.fatalf("Got body: %q", body)
            }
            i += 1
        }
    }
    b.stop_timer()
}

function start_client_benchmark_server(mutable b: &testing::B, handler: Handler) -> string {
    b.report_allocs()
    b.stop_timer()
    {
        let server = os::getenv("GO_TEST_BENCH_SERVER")
        if server != "" {
            let mutable port = os::getenv("GO_TEST_BENCH_SERVER_PORT")
            if port == "" {
                port = "0"
            }
            let (ln, err) = net::listen("tcp", "localhost:" + port)
            if err != nil {
                log::fatal(err)
            }
            fmt::println(ln.addr().string())
            handle_func("/", function(w: ResponseWriter, mutable r: &Request) {
                r.parse_form()
                if r.form.get("stop") != "" {
                    os::exit(0)
                }
                handler.serve_http(w, r)
            })
            let mutable srv: Server = http::Server {}
            log::fatal(srv.serve(ln))
        }
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable cmd = testenv::command_context(b, ctx, os::args[0], "-test.run=^$", "-test.bench=^" + b.common.name() + "$")
    cmd.env = cmd.environ().appending("GO_TEST_BENCH_SERVER=yes")
    cmd.stderr = os::stderr
    let (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        b.common.fatal(err)
    }
    {
        let err = cmd.start()
        if err != nil {
            b.common.fatalf("subprocess failed to start: %v", err)
        }
    }
    let done = Channel<Error>::new(1)
    concurrently { function() {
        done.send(cmd.wait())
        done.close()
    }() }
    let mutable bs = bufio::new_scanner(stdout)
    if not bs.scan() {
        b.common.fatalf("failed to read listening URL from child: %v", bs.err())
    }
    let url = "http://" + strings::trim_space(bs.text()) + "/"
    {
        let (_, err) = get_no_body(url)
        if err != nil {
            b.common.fatalf("initial probe of child process failed: %v", err)
        }
    }
    b.common.cleanup(function() {
        get_no_body(url + "?stop=yes")
        {
            let err = done.receive()
            if err != nil {
                b.common.fatalf("subprocess failed: %v", err)
            }
        }
        cancel()
        done.receive()
        after_test(b)
    })
    return url
}

export function benchmark_client_gzip(mutable b: &testing::B) {
    const RESPONSE_SIZE = 1024 * 1024
    let mutable buf = bytes::Buffer {}
    let mutable gz = gzip::new_writer(&buf)
    {
        let (_, err) = io::copy_n(gz, crand::reader, RESPONSE_SIZE)
        if err != nil {
            b.common.fatal(err)
        }
    }
    gz.close()
    let data = buf.bytes()
    let url = start_client_benchmark_server(b, function(w: ResponseWriter, _: &Request) {
        w.header().set("Content-Encoding", "gzip")
        w.write(data)
    } as HandlerFunc)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (res, mutable err) = get(url)
            if err != nil {
                b.common.fatalf("Get: %v", err)
            }
            let mutable n: int64 = 0
            (n, err) = io::copy(io::discard, res.body)
            res.body.close()
            if err != nil {
                b.common.fatalf("ReadAll: %v", err)
            }
            if n != RESPONSE_SIZE {
                b.common.fatalf("ReadAll: expected %d bytes, got %d", RESPONSE_SIZE, n)
            }
            i += 1
        }
    }
    b.stop_timer()
}

export function benchmark_server_fake_conn_no_keep_alive(mutable b: &testing::B) {
    b.report_allocs()
    let req = req_bytes("GET / HTTP/1.0\nHost: golang.org\nAccept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8\nUser-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_8_2) AppleWebKit/537.17 (KHTML, like Gecko) Chrome/24.0.1312.52 Safari/537.17\nAccept-Encoding: gzip,deflate,sdch\nAccept-Language: en-US,en;q=0.8\nAccept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.3\n")
    let res = "Hello world!\n" as [byte]
    let mutable conn = new_test_conn()
    let handler = function(rw: ResponseWriter, r: &Request) {
        rw.header().set("Content-Type", "text/html; charset=utf-8")
        rw.write(res)
    } as HandlerFunc
    let mutable ln = &OneConnListener {}
    {
        let mutable i = 0
        while i < b.n {
            conn.read_buf.reset()
            conn.write_buf.reset()
            conn.read_buf.write(req)
            ln.conn = conn
            serve(ln, handler)
            conn.closec.receive()
            i += 1
        }
    }
}

// RepeatReader reads content count times, then EOFs.
struct RepeatReader {
    content: [byte],
    count: integer,
    off: integer,
}

export function (mutable r: &RepeatReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if r.count <= 0 {
        return (0, io::eof)
    }
    n = p.copy_from(r.content[r.off..])
    r.off += n
    if r.off == r.content.length() {
        r.count -= 1
        r.off = 0
    }
    return (n, err)
}

export function benchmark_server_fake_conn_with_keep_alive(mutable b: &testing::B) {
    b.report_allocs()
    let req = req_bytes("GET / HTTP/1.1\nHost: golang.org\nAccept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8\nUser-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_8_2) AppleWebKit/537.17 (KHTML, like Gecko) Chrome/24.0.1312.52 Safari/537.17\nAccept-Encoding: gzip,deflate,sdch\nAccept-Language: en-US,en;q=0.8\nAccept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.3\n")
    let res = "Hello world!\n" as [byte]
    let conn = &RwTestConn { reader: &RepeatReader { content: req, count: b.n }, writer: io::discard, closec: Channel<boolean>::new(1) }
    let mutable handled = 0
    let handler = function(rw: ResponseWriter, r: &Request) {
        handled += 1
        rw.header().set("Content-Type", "text/html; charset=utf-8")
        rw.write(res)
    } as HandlerFunc
    let ln = &OneConnListener { conn: conn }
    concurrently { serve(ln, handler) }
    conn.closec.receive()
    if b.n != handled {
        b.common.errorf("b.N=%d but handled %d", b.n, handled)
    }
}

// same as above, but representing the most simple possible request
// and handler. Notably: the handler does not call rw.Header().
export function benchmark_server_fake_conn_with_keep_alive_lite(mutable b: &testing::B) {
    b.report_allocs()
    let req = req_bytes("GET / HTTP/1.1\nHost: golang.org\n")
    let res = "Hello world!\n" as [byte]
    let conn = &RwTestConn { reader: &RepeatReader { content: req, count: b.n }, writer: io::discard, closec: Channel<boolean>::new(1) }
    let mutable handled = 0
    let handler = function(rw: ResponseWriter, r: &Request) {
        handled += 1
        rw.write(res)
    } as HandlerFunc
    let ln = &OneConnListener { conn: conn }
    concurrently { serve(ln, handler) }
    conn.closec.receive()
    if b.n != handled {
        b.common.errorf("b.N=%d but handled %d", b.n, handled)
    }
}

const SOME_RESPONSE = "<html>some response</html>"

// A Response that's just no bigger than 2KB, the buffer-before-chunking threshold.
let response = bytes::repeat(SOME_RESPONSE as [byte], (2 << 10) / SOME_RESPONSE.length())

// Both Content-Type and Content-Length set. Should be no buffering.
export function benchmark_server_handler_type_len(b: &testing::B) {
    benchmark_handler(b, function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Type", "text/html")
        w.header().set("Content-Length", strconv::itoa(response.length()))
        w.write(response)
    } as HandlerFunc)
}

// A Content-Type is set, but no length. No sniffing, but will count the Content-Length.
export function benchmark_server_handler_no_len(b: &testing::B) {
    benchmark_handler(b, function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Type", "text/html")
        w.write(response)
    } as HandlerFunc)
}

// A Content-Length is set, but the Content-Type will be sniffed.
export function benchmark_server_handler_no_type(b: &testing::B) {
    benchmark_handler(b, function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Length", strconv::itoa(response.length()))
        w.write(response)
    } as HandlerFunc)
}

// Neither a Content-Type or Content-Length, so sniffed and counted.
export function benchmark_server_handler_no_header(b: &testing::B) {
    benchmark_handler(b, function(w: ResponseWriter, r: &Request) {
        w.write(response)
    } as HandlerFunc)
}

function benchmark_handler(mutable b: &testing::B, h: Handler) {
    b.report_allocs()
    let req = req_bytes("GET / HTTP/1.1\nHost: golang.org\n")
    let conn = &RwTestConn { reader: &RepeatReader { content: req, count: b.n }, writer: io::discard, closec: Channel<boolean>::new(1) }
    let mutable handled = 0
    let handler = function(rw: ResponseWriter, r: &Request) {
        handled += 1
        h.serve_http(rw, r)
    } as HandlerFunc
    let ln = &OneConnListener { conn: conn }
    concurrently { serve(ln, handler) }
    conn.closec.receive()
    if b.n != handled {
        b.common.errorf("b.N=%d but handled %d", b.n, handled)
    }
}

export function benchmark_server_hijack(mutable b: &testing::B) {
    b.report_allocs()
    let req = req_bytes("GET / HTTP/1.1\nHost: golang.org\n")
    let h = function(w: ResponseWriter, r: &Request) {
        let (conn, _, err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            panic(err)
        }
        conn.close()
    } as HandlerFunc
    let mutable conn = &RwTestConn { writer: io::discard, closec: Channel<boolean>::new(1) }
    let mutable ln = &OneConnListener { conn: conn }
    {
        let mutable i = 0
        while i < b.n {
            conn.reader = bytes::new_reader(req)
            ln.conn = conn
            serve(ln, h)
            conn.closec.receive()
            i += 1
        }
    }
}

export function benchmark_close_notifier(b: &testing::B) {
    run(b, benchmark_close_notifier_inner, [HTTP1_MODE])
}

function benchmark_close_notifier_inner(mutable b: &testing::B, mode: TestMode) {
    b.report_allocs()
    b.stop_timer()
    let saw_close = Channel<boolean>::new()
    let ts = new_client_server_test(b, mode, function(rw: ResponseWriter, req: &Request) {
        (assert_as<CloseNotifier>(rw)).close_notify().receive()
        saw_close.send(true)
    } as HandlerFunc).ts
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
            if err != nil {
                b.common.fatalf("error dialing: %v", err)
            }
            (_, err) = fmt::fprintf(conn, "GET / HTTP/1.1\r\nConnection: keep-alive\r\nHost: foo\r\n\r\n")
            if err != nil {
                b.common.fatal(err)
            }
            conn.close()
            saw_close.receive()
            i += 1
        }
    }
    b.stop_timer()
}

// Verify this doesn't race (Issue 16505)
export function test_concurrent_server_serve(t: &testing::T) {
    set_parallel(t)
    {
        let mutable i = 0
        while i < 100 {
            let ln1 = &OneConnListener { conn: nil }
            let ln2 = &OneConnListener { conn: nil }
            let mutable srv = Server {}
            concurrently { function() {
                srv.serve(ln1)
            }() }
            concurrently { function() {
                srv.serve(ln2)
            }() }
            i += 1
        }
    }
}

export function test_server_idle_timeout(t: &testing::T) {
    run(t, test_server_idle_timeout_inner, [HTTP1_MODE])
}

function test_server_idle_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    run_time_sensitive_test(t, [10 * time::MILLISECOND, 100 * time::MILLISECOND, 1 * time::SECOND, 10 * time::SECOND], function(mutable t: &testing::T, read_header_timeout: time::Duration) -> Error {
        let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
            io::copy(io::discard, r.body)
            io::write_string(w, r.remote_addr)
        } as HandlerFunc, function(mutable ts: &httptest::Server) {
            ts.config.read_header_timeout = read_header_timeout
            ts.config.idle_timeout = 2 * read_header_timeout
        })
        defer cst.close()
        let mutable ts = cst.ts
        t.common.logf("ReadHeaderTimeout = %v", ts.config.read_header_timeout)
        t.common.logf("IdleTimeout = %v", ts.config.idle_timeout)
        let mutable c = ts.client()
        let get = function() -> (string, Error) {
            let (res, mutable err) = c.get(ts.url)
            if err != nil {
                return ("", err)
            }
            defer res.body.close()
            let mutable slurp: [byte] = nil
            (slurp, err) = io::read_all(res.body)
            if err != nil {
                t.common.fatal(err)
            }
            return (slurp as string, nil)
        }
        let (a1, mutable err) = get()
        if err != nil {
            return err
        }
        let mutable a2: string = ""
        (a2, err) = get()
        if err != nil {
            return err
        }
        if a1 != a2 {
            return fmt::errorf("did requests on different connections")
        }
        time::sleep(ts.config.idle_timeout * 3 / 2)
        let mutable a3: string = ""
        (a3, err) = get()
        if err != nil {
            return err
        }
        if a2 == a3 {
            return fmt::errorf("request three unexpectedly on same connection")
        }
        let mutable conn: net::Conn = nil
        (conn, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            return err
        }
        defer conn.close()
        conn.write("GET / HTTP/1.1\r\nHost: foo.com\r\n" as [byte])
        time::sleep(ts.config.read_header_timeout * 2)
        {
            let (_, err) = io::copy_n(io::discard, conn, 1)
            if err == nil {
                return fmt::errorf("copy byte succeeded; want err")
            }
        }
        return nil
    })
}

function get(mutable t: &testing::T, mutable c: &Client, url: string) -> string {
    let (res, mutable err) = c.get(url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    return slurp as string
}

// Tests that calls to Server.SetKeepAlivesEnabled(false) closes any
// currently-open connections.
export function test_server_set_keep_alives_enabled_closes_conns(t: &testing::T) {
    run(t, test_server_set_keep_alives_enabled_closes_conns_inner, [HTTP1_MODE])
}

function test_server_set_keep_alives_enabled_closes_conns_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        io::write_string(w, r.remote_addr)
    } as HandlerFunc).ts
    let c = ts.client()
    let tr = assert_as<&Transport>(c.transport)
    let get = function() -> string {
        return get(t, c, ts.url)
    }
    let a1 = get()
    let a2 = get()
    if a1 == a2 {
        t.common.logf("made two requests from a single conn %q (as expected)", a1)
    } else {
        t.common.errorf("server reported requests from %q and %q; expected same connection", a1, a2)
    }
    {
        let conns = tr.idle_conn_strs_for_testing()
        if conns.length() != 1 {
            t.common.errorf("found %d idle conns (%q); want 1", conns.length(), conns)
        }
    }
    ts.config.set_keep_alives_enabled(false)
    wait_condition(t, 10 * time::MILLISECOND, function(d: time::Duration) -> boolean {
        {
            let conns = tr.idle_conn_strs_for_testing()
            if conns.length() > 0 {
                if d > 0 {
                    t.common.logf("idle conns %v after SetKeepAlivesEnabled called = %q; waiting for empty", d, conns)
                }
                return false
            }
        }
        return true
    })
}

export function test_server_shutdown(t: &testing::T) {
    run(t, test_server_shutdown_inner, http3_skipped_mode)
}

function test_server_shutdown_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst: &ClientServerTest = nil
    let mutable once = sync::Once {}
    let states_res = Channel<{ConnState: integer}>::new(1)
    let shutdown_res = Channel<Error>::new(1)
    let got_on_shutdown = Channel<struct {}>::new()
    let handler = function(w: ResponseWriter, r: &Request) {
        let mutable first = false
        once.do(function() {
            states_res.send(cst.ts.config.export_all_conns_by_state())
            concurrently { function() {
                shutdown_res.send(cst.ts.config.shutdown(context::background()))
            }() }
            first = true
        })
        if first {
            got_on_shutdown.receive()
            while not t.common.failed() {
                let (res, err) = cst.c.get(cst.ts.url)
                if err != nil {
                    break
                }
                let (out, _) = io::read_all(res.body)
                res.body.close()
                if mode == HTTP2_MODE {
                    t.common.logf("%v: unexpected success (%q). Listener should be closed before OnShutdown is called.", cst.ts.url, out)
                    t.common.logf("Retrying to work around https://go.dev/issue/59038.")
                    continue
                }
                t.common.errorf("%v: unexpected success (%q). Listener should be closed before OnShutdown is called.", cst.ts.url, out)
            }
        }
        io::write_string(w, r.remote_addr)
    } as HandlerFunc
    cst = new_client_server_test(t, mode, handler, function(mutable srv: &httptest::Server) {
        srv.config.register_on_shutdown(function() {
            got_on_shutdown.close()
        })
    })
    let out = get(t, cst.c, cst.ts.url)
    t.common.logf("%v: %q", cst.ts.url, out)
    {
        let err = shutdown_res.receive()
        if err != nil {
            t.common.fatalf("Shutdown: %v", err)
        }
    }
    got_on_shutdown.receive()
    {
        let states = states_res.receive()
        if states[STATE_ACTIVE] != 1 {
            t.common.errorf("connection in wrong state, %v", states)
        }
    }
}

export function test_server_shutdown_state_new(t: &testing::T) {
    run_synctest(t, test_server_shutdown_state_new_inner, http3_skipped_mode)
}

function test_server_shutdown_state_new_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("test takes 5-6 seconds; skipping in short mode")
    }
    let mutable listener = fake_net_listen()
    defer listener.close()
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.listener.close()
        ts.listener = listener
        ts.config.error_log = log::new(io::discard, "", 0)
    }).ts
    let mutable c = listener.connect()
    defer c.close()
    synctest::wait()
    let mutable shutdown_res = run_async(function() -> (struct {}, Error) {
        return (struct {}, ts.config.shutdown(context::background()))
    })
    // TODO(#59037): This timeout is hard-coded in closeIdleConnections.
    // It is undocumented, and some users may find it surprising.
    // Either document it, or switch to a less surprising behavior.
    const EXPECT_TIMEOUT = 5 * time::SECOND
    time::sleep(EXPECT_TIMEOUT - 1)
    synctest::wait()
    if shutdown_res.done() {
        t.common.fatal("shutdown too soon")
    }
    if c.is_closed_by_peer() {
        t.common.fatal("connection was closed by server too soon")
    }
    time::sleep(2 * time::SECOND)
    synctest::wait()
    {
        let (_, err) = shutdown_res.result()
        if err != nil {
            t.common.fatalf("Shutdown() = %v, want complete", err)
        }
    }
    if not c.is_closed_by_peer() {
        t.common.fatalf("connection was not closed by server after shutdown")
    }
}

// Issue 17878: tests that we can call Close twice.
export function test_server_close_deadlock(t: &testing::T) {
    let mutable s: Server = http::Server {}
    s.close()
    s.close()
}

// Issue 17717: tests that Server.SetKeepAlivesEnabled is respected by
// both HTTP/1 and HTTP/2.
export function test_server_keep_alives_enabled(t: &testing::T) {
    run_synctest(t, test_server_keep_alives_enabled_inner, http3_skipped_mode)
}

function test_server_keep_alives_enabled_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc, opt_fake_net)
    defer cst.close()
    let mutable srv = cst.ts.config
    srv.set_keep_alives_enabled(false)
    for try in 0..<2 {
        synctest::wait()
        if not srv.export_all_conns_idle() {
            t.common.fatalf("test server still has active conns before request %v", try)
        }
        let mutable conns = 0
        let mutable info = httptrace::GotConnInfo {}
        let ctx = httptrace::with_client_trace(context::background(), &httptrace::ClientTrace { got_conn: function(v: httptrace::GotConnInfo) {
            conns += 1
            info = v
        } })
        let (req, mutable err) = new_request_with_context(ctx, "GET", cst.ts.url, nil)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable res: &http::Response = nil
        (res, err) = cst.c.do(req)
        if err != nil {
            t.common.fatal(err)
        }
        res.body.close()
        if conns != 1 {
            t.common.fatalf("request %v: got %v conns, want 1", try, conns)
        }
        if info.reused or info.was_idle {
            t.common.fatalf("request %v: Reused=%v (want false), WasIdle=%v (want false)", try, info.reused, info.was_idle)
        }
    }
}

// Issue 18447: test that the Server's ReadTimeout is stopped while
// the server's doing its 1-byte background read between requests,
// waiting for the connection to maybe close.
export function test_server_cancels_read_timeout_when_idle(t: &testing::T) {
    run(t, test_server_cancels_read_timeout_when_idle_inner)
}

function test_server_cancels_read_timeout_when_idle_inner(t: &testing::T, mode: TestMode) {
    run_time_sensitive_test(t, [
        10 * time::MILLISECOND, 50 * time::MILLISECOND, 250 * time::MILLISECOND, time::SECOND,
        2 * time::SECOND
    ], function(mutable t: &testing::T, timeout: time::Duration) -> Error {
        let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
            wait race {
                time::after(2 * timeout).receive() => {
                    fmt::fprint(w, "ok")
                }
                r.context().done().receive() => {
                    fmt::fprint(w, r.context().err())
                }
            }
        } as HandlerFunc, function(mutable ts: &httptest::Server) {
            ts.config.read_timeout = timeout
            t.common.logf("Server.Config.ReadTimeout = %v", timeout)
        })
        defer cst.close()
        let mutable ts = cst.ts
        let mutable retries = atomic::Int32 {}
        (assert_as<&Transport>(cst.c.transport)).proxy = function(_: &Request) -> (&url::URL, Error) {
            if retries.add(1) != 1 {
                return (nil, errors::new("too many retries"))
            }
            return (nil, nil)
        }
        let mutable c = ts.client()
        let (res, mutable err) = c.get(ts.url)
        if err != nil {
            return fmt::errorf("Get: %v", err)
        }
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        res.body.close()
        if err != nil {
            return fmt::errorf("Body ReadAll: %v", err)
        }
        if slurp as string != "ok" {
            return fmt::errorf("got: %q, want ok", slurp)
        }
        return nil
    })
}

// Issue 54784: test that the Server's ReadHeaderTimeout only starts once the
// beginning of a request has been received, rather than including time the
// connection spent idle.
export function test_server_cancels_read_header_timeout_when_idle(t: &testing::T) {
    run(t, test_server_cancels_read_header_timeout_when_idle_inner, [HTTP1_MODE])
}

function test_server_cancels_read_header_timeout_when_idle_inner(t: &testing::T, mode: TestMode) {
    run_time_sensitive_test(t, [
        10 * time::MILLISECOND, 50 * time::MILLISECOND, 250 * time::MILLISECOND, time::SECOND,
        2 * time::SECOND
    ], function(mutable t: &testing::T, timeout: time::Duration) -> Error {
        let mutable cst = new_client_server_test(t, mode, serve(200), function(mutable ts: &httptest::Server) {
            ts.config.read_header_timeout = timeout
            ts.config.idle_timeout = 0
        })
        defer cst.close()
        let ts = cst.ts
        let (conn, err) = net::dial("tcp", ts.listener.addr().string())
        if err != nil {
            t.common.fatalf("dial failed: %v", err)
        }
        let br = bufio::new_reader(conn)
        defer conn.close()
        {
            let (_, err) = conn.write("GET / HTTP/1.1\r\nHost: e.com\r\n\r\n" as [byte])
            if err != nil {
                return fmt::errorf("writing first request failed: %v", err)
            }
        }
        {
            let (_, err) = read_response(br, nil)
            if err != nil {
                return fmt::errorf("first response (before timeout) failed: %v", err)
            }
        }
        time::sleep(timeout * 3 / 2)
        {
            let (_, err) = conn.write("GET / HTTP/1.1\r\nHost: e.com\r\n\r\n" as [byte])
            if err != nil {
                return fmt::errorf("writing second request failed: %v", err)
            }
        }
        {
            let (_, err) = read_response(br, nil)
            if err != nil {
                return fmt::errorf("second response (after timeout) failed: %v", err)
            }
        }
        return nil
    })
}

// run_time_sensitive_test runs test with the provided durations until one passes.
// If they all fail, t.Fatal is called with the last one's duration and error value.
function run_time_sensitive_test(mutable t: &testing::T, durations: [time::Duration], test: (&testing::T, time::Duration) -> Error) {
    for (i, d) in durations {
        let err = test(t, d)
        if err == nil {
            return
        }
        if i == durations.length() - 1 or t.common.failed() {
            t.common.fatalf("failed with duration %v: %v", d, err)
        }
        t.common.logf("retrying after error with duration %v: %v", d, err)
    }
}

// Issue 18535: test that the Server doesn't try to do a background
// read if it's already done one.
export function test_server_duplicate_background_read(t: &testing::T) {
    run(t, test_server_duplicate_background_read_inner, [HTTP1_MODE])
}

function test_server_duplicate_background_read_inner(mutable t: &testing::T, mode: TestMode) {
    if runtime::GOOS == "netbsd" and runtime::GOARCH == "arm" {
        testenv::skip_flaky(t, 24826)
    }
    let mutable goroutines = 5
    let mutable requests = 2000
    if testing::short() {
        goroutines = 3
        requests = 100
    }
    let hts = new_client_server_test(t, mode, not_found as HandlerFunc).ts
    let req_bytes = "GET / HTTP/1.1\r\nHost: e.com\r\n\r\n" as [byte]
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < goroutines {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let (cn, err) = net::dial("tcp", hts.listener.addr().string())
                if err != nil {
                    t.common.error(err)
                    return
                }
                defer cn.close()
                wg.add(1)
                concurrently { function() {
                    defer wg.done()
                    io::copy(io::discard, cn)
                }() }
                {
                    let mutable j = 0
                    while j < requests {
                        if t.common.failed() {
                            return
                        }
                        let (_, err) = cn.write(req_bytes)
                        if err != nil {
                            t.common.error(err)
                            return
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

// Test that the bufio.Reader returned by Hijack includes any buffered
// byte (from the Server's backgroundRead) in its buffer. We want the
// Handler code to be able to tell that a byte is available via
// bufio.Reader.Buffered(), without resorting to Reading it
// (potentially blocking) to get at it.
export function test_server_hijack_gets_background_byte(t: &testing::T) {
    run(t, test_server_hijack_gets_background_byte_inner, [HTTP1_MODE])
}

function test_server_hijack_gets_background_byte_inner(mutable t: &testing::T, mode: TestMode) {
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping test; see https://golang.org/issue/18657")
    }
    let done = Channel<struct {}>::new()
    let in_handler = Channel<boolean>::new(1)
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        defer done.close()
        in_handler.send(true)
        let (conn, mutable buf, mutable err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        let mutable peek: [byte] = nil
        (peek, err) = buf.reader.peek(3)
        if peek as string != "foo" or err != nil {
            t.common.errorf("Peek = %q, %v; want foo, nil", peek, err)
        }
        wait race {
            r.context().done().receive() => {
                t.common.error("context unexpectedly canceled")
            }
            _ => {
            }
        }
    } as HandlerFunc).ts
    let (cn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer cn.close()
    {
        let (_, err) = cn.write("GET / HTTP/1.1\r\nHost: e.com\r\n\r\n" as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    in_handler.receive()
    {
        let (_, err) = cn.write("foo" as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = (assert_as<&net::TCPConn>(cn)).close_write()
        if err != nil {
            t.common.fatal(err)
        }
    }
    done.receive()
}

// Test that the bufio.Reader returned by Hijack yields the entire body.
export function test_server_hijack_gets_full_body(t: &testing::T) {
    run(t, test_server_hijack_gets_full_body_inner, [HTTP1_MODE])
}

function test_server_hijack_gets_full_body_inner(mutable t: &testing::T, mode: TestMode) {
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping test; see https://golang.org/issue/18657")
    }
    let done = Channel<struct {}>::new()
    let needle = strings::repeat("x", 100 * 1024)
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        defer done.close()
        let (conn, buf, mutable err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        let got = ([byte])::with_length(needle.length())
        let mutable n: integer = 0
        (n, err) = io::read_full(buf.reader, got)
        if n != needle.length() or got as string != needle or err != nil {
            t.common.errorf("Peek = %q, %v; want 'x'*4096, nil", got, err)
        }
    } as HandlerFunc).ts
    let (cn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer cn.close()
    let mutable buf = "GET / HTTP/1.1\r\nHost: e.com\r\n\r\n" as [byte]
    buf = buf.extend(needle as [byte])
    {
        let (_, err) = cn.write(buf)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = (assert_as<&net::TCPConn>(cn)).close_write()
        if err != nil {
            t.common.fatal(err)
        }
    }
    done.receive()
}

// Like TestServerHijackGetsBackgroundByte above but sending a
// immediate 1MB of data to the server to fill up the server's 4KB
// buffer.
export function test_server_hijack_gets_background_byte_big(t: &testing::T) {
    run(t, test_server_hijack_gets_background_byte_big_inner, [HTTP1_MODE])
}

function test_server_hijack_gets_background_byte_big_inner(mutable t: &testing::T, mode: TestMode) {
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping test; see https://golang.org/issue/18657")
    }
    let done = Channel<struct {}>::new()
    const SIZE = 8 << 10
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        defer done.close()
        let (conn, buf, mutable err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(buf.reader)
        if err != nil {
            t.common.errorf("Copy: %v", err)
        }
        let mutable all_x = true
        for v in slurp {
            if v != 'x' {
                all_x = false
            }
        }
        if slurp.length() != SIZE {
            t.common.errorf("read %d; want %d", slurp.length(), SIZE)
        } else if not all_x {
            t.common.errorf("read %q; want %d 'x'", slurp, SIZE)
        }
    } as HandlerFunc).ts
    let (cn, err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer cn.close()
    {
        let (_, err) = fmt::fprintf(cn, "GET / HTTP/1.1\r\nHost: e.com\r\n\r\n%s", strings::repeat("x", SIZE))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = (assert_as<&net::TCPConn>(cn)).close_write()
        if err != nil {
            t.common.fatal(err)
        }
    }
    done.receive()
}

// Issue 18319: test that the Server validates the request method.
export function test_server_validates_method(mutable t: &testing::T) {
    let tests: [struct { method: string, want: integer }] = [struct { method: string, want: integer } { method: "GET", want: 200 }, struct { method: string, want: integer } { method: "GE(T", want: 400 }]
    for tt in tests {
        let mutable conn = new_test_conn()
        io::write_string(&conn.read_buf, tt.method + " / HTTP/1.1\r\nHost: foo.example\r\n\r\n")
        let ln = &OneConnListener { conn: conn }
        concurrently { serve(ln, serve(200)) }
        conn.closec.receive()
        let (res, err) = read_response(bufio::new_reader(&conn.write_buf), nil)
        if err != nil {
            t.common.errorf("For %s, ReadResponse: %v", tt.method, res)
            continue
        }
        if res.status_code != tt.want {
            t.common.errorf("For %s, Status = %d; want %d", tt.method, res.status_code, tt.want)
        }
    }
}

// Listener for TestServerListenNotComparableListener.
type EofListenerNotComparable = [integer]

export function (EofListenerNotComparable).accept() -> (net::Conn, Error) {
    return (nil, io::eof)
}

export function (EofListenerNotComparable).addr() -> net::Addr {
    return nil
}

export function (EofListenerNotComparable).close() -> Error {
    return nil
}

// Issue 24812: don't crash on non-comparable Listener
export function test_server_listen_not_comparable_listener(t: &testing::T) {
    let mutable s: Server = http::Server {}
    s.serve(EofListenerNotComparable::with_length(1))
}

// CountCloseListener is a Listener wrapper that counts the number of Close calls.
struct CountCloseListener {
    export listener: net::Listener,
    closes: int32,
}

export function (self_recv: CountCloseListener).accept() -> (net::Conn, Error) {
    return self_recv.listener.accept()
}

export function (self_recv: CountCloseListener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (mutable p: &CountCloseListener).close() -> Error {
    let mutable err: Error = nil
    {
        let n = atomic::add_int32(&p.closes, 1)
        if n == 1 and p.listener != nil {
            err = p.listener.close()
        }
    }
    return err
}

// Issue 24803: don't call Listener.Close on Server.Shutdown.
export function test_server_close_listener_once(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let ln = new_local_listener(t)
    defer ln.close()
    let mutable cl = &CountCloseListener { listener: ln }
    let mutable server = &Server {}
    let sdone = Channel<boolean>::new(1)
    concurrently { function() {
        server.serve(cl)
        sdone.send(true)
    }() }
    time::sleep(10 * time::MILLISECOND)
    server.shutdown(context::background())
    ln.close()
    sdone.receive()
    let nclose = atomic::load_int32(&cl.closes)
    if nclose != 1 {
        t.common.errorf("Close calls = %v; want 1", nclose)
    }
}

// Issue 20239: don't block in Serve if Shutdown is called first.
export function test_server_shutdown_then_serve(mutable t: &testing::T) {
    let mutable srv: Server = http::Server {}
    let mutable cl = &CountCloseListener { listener: nil }
    srv.shutdown(context::background())
    let got = srv.serve(cl)
    if got != err_server_closed {
        t.common.errorf("Serve err = %v; want ErrServerClosed", got)
    }
    let nclose = atomic::load_int32(&cl.closes)
    if nclose != 1 {
        t.common.errorf("Close calls = %v; want 1", nclose)
    }
}

// Issue 23351: document and test behavior of ServeMux with ports
export function test_strip_port_from_host(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    mux.handle_func("example.com/", function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "OK")
    })
    mux.handle_func("example.com:9000/", function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "uh-oh!")
    })
    let req = httptest::new_request("GET", "http://example.com:9000/", nil)
    let mutable rw = httptest::new_recorder()
    mux.serve_http(rw, req)
    let response = rw.body.string()
    if response != "OK" {
        t.common.errorf("Response gotten was %q", response)
    }
}

export function test_server_contexts(t: &testing::T) {
    run(t, test_server_contexts_inner, http3_skipped_mode)
}

function test_server_contexts_inner(mutable t: &testing::T, mode: TestMode) {
    struct BaseKey {}
    struct ConnKey {}
    let ch = Channel<context::Context>::new(1)
    let mutable ts = new_client_server_test(t, mode, function(rw: ResponseWriter, mutable r: &Request) {
        ch.send(r.context())
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.base_context = function(ln: net::Listener) -> context::Context {
            if strings::contains(reflect::type_of(ln).string(), "onceClose") {
                t.common.errorf("unexpected onceClose listener type %T", ln)
            }
            return context::with_value(context::background(), BaseKey {}, "base")
        }
        ts.config.conn_context = function(ctx: context::Context, c: net::Conn) -> context::Context {
            {
                let got = ctx.value(BaseKey {})
                let want = "base"
                if got != want {
                    t.common.errorf("in ConnContext, base context key = %#v; want %q", got, want)
                }
            }
            return context::with_value(ctx, ConnKey {}, "conn")
        }
    }).ts
    let (res, err) = ts.client().get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    let ctx = ch.receive()
    {
        let got = ctx.value(BaseKey {})
        let want = "base"
        if got != want {
            t.common.errorf("base context key = %#v; want %q", got, want)
        }
    }
    {
        let got = ctx.value(ConnKey {})
        let want = "conn"
        if got != want {
            t.common.errorf("conn context key = %#v; want %q", got, want)
        }
    }
}

// Issue 35750: check ConnContext not modifying context for other connections
export function test_conn_context_not_modifying_all_contexts(t: &testing::T) {
    run(t, test_conn_context_not_modifying_all_contexts_inner)
}

function test_conn_context_not_modifying_all_contexts_inner(mutable t: &testing::T, mode: TestMode) {
    struct ConnKey {}
    let mutable ts = new_client_server_test(t, mode, function(rw: ResponseWriter, r: &Request) {
        rw.header().set("Connection", "close")
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.conn_context = function(ctx: context::Context, c: net::Conn) -> context::Context {
            {
                let got = ctx.value(ConnKey {})
                if got != nil {
                    t.common.errorf("in ConnContext, unexpected context key = %#v", got)
                }
            }
            return context::with_value(ctx, ConnKey {}, "conn")
        }
    }).ts
    let mutable res: &Response = nil
    let mutable err: Error = nil
    (res, err) = ts.client().get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    (res, err) = ts.client().get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}

// Issue 30710: ensure that as per the spec, a server responds
// with 501 Not Implemented for unsupported transfer-encodings.
export function test_unsupported_transfer_encodings_return501(t: &testing::T) {
    run(t, test_unsupported_transfer_encodings_return501_inner, [HTTP1_MODE])
}

function test_unsupported_transfer_encodings_return501_inner(mutable t: &testing::T, mode: TestMode) {
    let cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write("Hello, World!" as [byte])
    } as HandlerFunc).ts
    let (server_url, err) = url::parse(cst.url)
    if err != nil {
        t.common.fatalf("Failed to parse server URL: %v", err)
    }
    let unsupported_t_es = ["fugazi", "foo-bar", "unknown", "\" chunked\""]
    for bad_te in unsupported_t_es {
        let http1_req_body = fmt::sprintf("" + "POST / HTTP/1.1\r\nConnection: close\r\n" + "Host: localhost\r\nTransfer-Encoding: %s\r\n\r\n", bad_te)
        let (got_body, err) = fetch_wire_response(server_url.host, http1_req_body as [byte])
        if err != nil {
            t.common.errorf("%q. unexpected error: %v", bad_te, err)
            continue
        }
        let want_body = fmt::sprintf("" + "HTTP/1.1 501 Not Implemented\r\nContent-Type: text/plain; charset=utf-8\r\n" + "Connection: close\r\n\r\nUnsupported transfer encoding")
        if got_body as string != want_body {
            t.common.errorf("%q. body\ngot\n%q\nwant\n%q", bad_te, got_body, want_body)
        }
    }
}

// Issue 31753: don't sniff when Content-Encoding is set
export function test_content_encoding_no_sniffing(t: &testing::T) {
    run(t, test_content_encoding_no_sniffing_inner, http3_skipped_mode)
}

function test_content_encoding_no_sniffing_inner(mutable t: &testing::T, mode: TestMode) {
    struct Setting {
        name: string,
        body: [byte],
        content_encoding: any,
        want_content_type: string,
    }
    let settings: [&Setting] = [&Setting { "gzip content-encoding, gzipped", "application/gzip", "", function() -> [byte] {
        let mutable buf = &bytes::Buffer {}
        let mutable gzw = gzip::new_writer(buf)
        gzw.write("doctype html><p>Hello</p>" as [byte])
        gzw.close()
        return buf.bytes()
    }() }, &Setting { "zlib content-encoding, zlibbed", "application/zlib", "", function() -> [byte] {
        let mutable buf = &bytes::Buffer {}
        let mutable zw = zlib::new_writer(buf)
        zw.write("doctype html><p>Hello</p>" as [byte])
        zw.close()
        return buf.bytes()
    }() }, &Setting { "no content-encoding", "application/x-gzip", function() -> [byte] {
        let mutable buf = &bytes::Buffer {}
        let mutable gzw = gzip::new_writer(buf)
        gzw.write("doctype html><p>Hello</p>" as [byte])
        gzw.close()
        return buf.bytes()
    }() }, &Setting { "phony content-encoding", "foo/bar", "doctype html><p>Hello</p>" as [byte] }, &Setting { "empty but set content-encoding", "", "audio/mpeg", "ID3" as [byte] }]
    for tt in settings {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable cst = new_client_server_test(t, mode, function(rw: ResponseWriter, r: &Request) {
                if tt.content_encoding != nil {
                    rw.header().set("Content-Encoding", assert_as<string>(tt.content_encoding))
                }
                rw.write(tt.body)
            } as HandlerFunc)
            let (res, err) = cst.c.get(cst.ts.url)
            if err != nil {
                t.common.fatalf("Failed to fetch URL: %v", err)
            }
            defer res.body.close()
            {
                let g = res.header.get("Content-Encoding")
                let w = tt.content_encoding
                if g != w {
                    if w != nil {
                        t.common.errorf("Content-Encoding mismatch\n\tgot:  %q\n\twant: %q", g, w)
                    } else if g != "" {
                        t.common.errorf("Unexpected Content-Encoding %q", g)
                    }
                }
            }
            {
                let g = res.header.get("Content-Type")
                let w = tt.want_content_type
                if g != w {
                    t.common.errorf("Content-Type mismatch\n\tgot:  %q\n\twant: %q", g, w)
                }
            }
        })
    }
}

// Issue 30803: ensure that TimeoutHandler logs spurious
// WriteHeader calls, for consistency with other Handlers.
export function test_timeout_handler_superfluous_logs(t: &testing::T) {
    run(t, test_timeout_handler_superfluous_logs_inner, [HTTP1_MODE])
}

function test_timeout_handler_superfluous_logs_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let (pc, cur_file, _, _) = runtime::caller(0)
    let cur_file_base_name = filepath::base(cur_file)
    let test_func_name = runtime::func_for_pc(pc).name()
    let timeout_msg = "timed out here!"
    let tests: [struct { name: string, must_timeout: boolean, want_resp: string }] = [struct { name: string, must_timeout: boolean, want_resp: string } { name: "return before timeout", want_resp: "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n" }, struct { name: string, must_timeout: boolean, want_resp: string } { name: "return after timeout", must_timeout: true, want_resp: fmt::sprintf("HTTP/1.1 503 Service Unavailable\r\nContent-Length: %d\r\n\r\n%s", timeout_msg.length(), timeout_msg) }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let exit_handler = Channel<boolean>::new(1)
            defer exit_handler.close()
            let last_line = Channel<integer>::new(1)
            let sh = function(w: ResponseWriter, r: &Request) {
                w.write_header(404)
                w.write_header(404)
                w.write_header(404)
                w.write_header(404)
                let (_, _, line, _) = runtime::caller(0)
                last_line.send(line)
                exit_handler.receive()
            } as HandlerFunc
            if not tt.must_timeout {
                exit_handler.send(true)
            }
            let mutable log_buf = &strings::Builder {}
            let srv_log = log::new(log_buf, "", 0)
            let mutable dur = 20 * time::MILLISECOND
            if not tt.must_timeout {
                dur = 10 * time::SECOND
            }
            let th = timeout_handler(sh, dur, timeout_msg)
            let mutable cst = new_client_server_test(t, mode, th, opt_with_server_log(srv_log))
            defer cst.close()
            let (res, err) = cst.c.get(cst.ts.url)
            if err != nil {
                t.common.fatalf("Unexpected error: %v", err)
            }
            res.header.del("Date")
            res.header.del("Content-Type")
            let (blob, _) = httputil::dump_response(res, true)
            {
                let g = blob as string
                let w = tt.want_resp
                if g != w {
                    t.common.errorf("Response mismatch\nGot\n%q\n\nWant\n%q", g, w)
                }
            }
            let log_entries = strings::split(strings::trim_space(log_buf.string()), "\n")
            {
                let g = log_entries.length()
                let w = 3
                if g != w {
                    let (blob, _) = json::marshal_indent(log_entries, "", "  ")
                    t.common.fatalf("Server logs count mismatch\ngot %d, want %d\n\nGot\n%s\n", g, w, blob)
                }
            }
            let last_spurious_line = last_line.receive()
            let first_spurious_line = last_spurious_line - 3
            for (i, log_entry) in log_entries {
                let want_line = first_spurious_line + i
                let pat = fmt::sprintf("^http: superfluous response.WriteHeader call from %s.func\\d+.\\d+ \\(%s:%d\\)$", test_func_name, cur_file_base_name, want_line)
                let mutable re = regexp::must_compile(pat)
                if not re.match_string(log_entry) {
                    t.common.errorf("Log entry mismatch\n\t%s\ndoes not match\n\t%s", log_entry, pat)
                }
            }
        })
    }
}

// fetch_wire_response is a helper for dialing to host,
// sending http1ReqBody as the payload and retrieving
// the response as it was sent on the wire.
function fetch_wire_response(host: string, http1_req_body: [byte]) -> ([byte], Error) {
    let (conn, err) = net::dial("tcp", host)
    if err != nil {
        return (nil, err)
    }
    defer conn.close()
    {
        let (_, err) = conn.write(http1_req_body)
        if err != nil {
            return (nil, err)
        }
    }
    return io::read_all(conn)
}

export function benchmark_response_status_line(mutable b: &testing::B) {
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let bw = bufio::new_writer(io::discard)
        let buf3: [byte; 3] = ([byte; 3])::zero()
        while pb.next() {
            export_write_status_line(bw, true, 200, buf3[..])
        }
    })
}

export function test_disable_keep_alive_upgrade(t: &testing::T) {
    run(t, test_disable_keep_alive_upgrade_inner, [HTTP1_MODE])
}

function test_disable_keep_alive_upgrade_inner(mutable t: &testing::T, mode: TestMode) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let mutable s = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Connection", "Upgrade")
        w.header().set("Upgrade", "someProto")
        w.write_header(STATUS_SWITCHING_PROTOCOLS)
        let (c, buf, err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            return
        }
        defer c.close()
        io::copy(c, buf)
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.set_keep_alives_enabled(false)
    }).ts
    let mutable cl = s.client()
    (assert_as<&Transport>(cl.transport)).disable_keep_alives = true
    let (resp, mutable err) = cl.get(s.url)
    if err != nil {
        t.common.fatalf("failed to perform request: %v", err)
    }
    defer resp.body.close()
    if resp.status_code != STATUS_SWITCHING_PROTOCOLS {
        t.common.fatalf("unexpected status code: %v", resp.status_code)
    }
    let (rwc, ok) = try_as<io::ReadWriteCloser>(resp.body)
    if not ok {
        t.common.fatalf("Response.Body is not an io.ReadWriteCloser: %T", resp.body)
    }
    (_, err) = rwc.write("hello" as [byte])
    if err != nil {
        t.common.fatalf("failed to write to body: %v", err)
    }
    let b = ([byte])::with_length(5)
    (_, err) = io::read_full(rwc, b)
    if err != nil {
        t.common.fatalf("failed to read from body: %v", err)
    }
    if b as string != "hello" {
        t.common.fatalf("unexpected value read from body:\ngot: %q\nwant: %q", b, "hello")
    }
}

struct TlogWriter {
    t: &testing::T,
}

export function (mutable w: TlogWriter).write(p: [byte]) -> (integer, Error) {
    w.t.common.log(p as string)
    return (p.length(), nil)
}

export function test_write_header_switching_protocols(t: &testing::T) {
    run(t, test_write_header_switching_protocols_inner, [HTTP1_MODE])
}

function test_write_header_switching_protocols_inner(mutable t: &testing::T, mode: TestMode) {
    const WANT_BODY = "want"
    const WANT_UPGRADE = "someProto"
    let ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Connection", "Upgrade")
        w.header().set("Upgrade", WANT_UPGRADE)
        w.write_header(STATUS_SWITCHING_PROTOCOLS)
        new_response_controller(w).flush()
        w.write_header(200)
        {
            let (_, err) = w.write("x" as [byte])
            if err == nil {
                t.common.errorf("Write to body after 101 Switching Protocols unexpectedly succeeded")
            }
        }
        let (c, _, err) = new_response_controller(w).hijack()
        if err != nil {
            t.common.errorf("Hijack: %v", err)
            return
        }
        defer c.close()
        {
            let (_, err) = c.write(WANT_BODY as [byte])
            if err != nil {
                t.common.errorf("Write to hijacked body: %v", err)
            }
        }
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(TlogWriter { t: t }, "log: ", 0)
    }).ts
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.common.fatalf("net.Dial: %v", err)
    }
    (_, err) = conn.write("GET / HTTP/1.1\r\nHost: foo\r\n\r\n" as [byte])
    if err != nil {
        t.common.fatalf("conn.Write: %v", err)
    }
    defer conn.close()
    let r = bufio::new_reader(conn)
    let mutable res: &http::Response = nil
    (res, err) = read_response(r, &Request { method: "GET" })
    if err != nil {
        t.common.fatal("ReadResponse error:", err)
    }
    if res.status_code != STATUS_SWITCHING_PROTOCOLS {
        t.common.errorf("Response StatusCode=%v, want 101", res.status_code)
    }
    {
        let got = res.header.get("Upgrade")
        if got != WANT_UPGRADE {
            t.common.errorf("Response Upgrade header = %q, want %q", got, WANT_UPGRADE)
        }
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(r)
    if err != nil {
        t.common.error(err)
    }
    if body as string != WANT_BODY {
        t.common.errorf("Response body = %q, want %q", body as string, WANT_BODY)
    }
}

export function test_mux_redirect_relative(mutable t: &testing::T) {
    set_parallel(t)
    let (req, err) = read_request(bufio::new_reader(strings::new_reader("GET http://example.com HTTP/1.1\r\nHost: test\r\n\r\n")))
    if err != nil {
        t.common.errorf("%s", err)
    }
    let mutable mux = new_serve_mux()
    let mutable resp = httptest::new_recorder()
    mux.serve_http(resp, req)
    {
        let got = resp.header().get("Location")
        let want = "/"
        if got != want {
            t.common.errorf("Location header expected %q; got %q", want, got)
        }
    }
    {
        let got = resp.code
        let want = STATUS_TEMPORARY_REDIRECT
        if got != want {
            t.common.errorf("Expected response code %d; got %d", want, got)
        }
    }
}

// test_query_semicolon tests the behavior of semicolons in queries. See Issue 25192.
export function test_query_semicolon(mutable t: &testing::T) {
    t.common.cleanup(function() {
        after_test(t)
    })
    let tests: [struct { query: string, x_no_semicolons: string, x_with_semicolons: string, expect_parse_form_err: boolean }] = [struct { query: string, x_no_semicolons: string, x_with_semicolons: string, expect_parse_form_err: boolean } {
        query: "?a=1;x=bad&x=good",
        x_no_semicolons: "good",
        x_with_semicolons: "bad",
        expect_parse_form_err: true,
    }, struct { query: string, x_no_semicolons: string, x_with_semicolons: string, expect_parse_form_err: boolean } {
        query: "?a=1;b=bad&x=good",
        x_no_semicolons: "good",
        x_with_semicolons: "good",
        expect_parse_form_err: true,
    }, struct { query: string, x_no_semicolons: string, x_with_semicolons: string, expect_parse_form_err: boolean } {
        query: "?a=1%3Bx=bad&x=good%3B",
        x_no_semicolons: "good;",
        x_with_semicolons: "good;",
        expect_parse_form_err: false,
    }, struct { query: string, x_no_semicolons: string, x_with_semicolons: string, expect_parse_form_err: boolean } {
        query: "?a=1;x=good;x=bad",
        x_no_semicolons: "",
        x_with_semicolons: "good",
        expect_parse_form_err: true,
    }]
    run(t, function(mutable t: &testing::T, mode: TestMode) {
        for tt in tests {
            t.run(tt.query + "/allow=false", function(t: &testing::T) {
                let allow_semicolons = false
                test_query_semicolon_inner(t, mode, tt.query, tt.x_no_semicolons, allow_semicolons, tt.expect_parse_form_err)
            })
            t.run(tt.query + "/allow=true", function(t: &testing::T) {
                let allow_semicolons = true
                let expect_parse_form_err = false
                test_query_semicolon_inner(t, mode, tt.query, tt.x_with_semicolons, allow_semicolons, expect_parse_form_err)
            })
        }
    })
}

function test_query_semicolon_inner(mutable t: &testing::T, mode: TestMode, query: string, want_x: string, allow_semicolons: boolean, expect_parse_form_err: boolean) {
    let write_back_x = function(w: ResponseWriter, mutable r: &Request) {
        let x = r.url.query().get("x")
        if expect_parse_form_err {
            {
                let err = r.parse_form()
                if err == nil or not strings::contains(err.error(), "semicolon") {
                    t.common.errorf("expected error mentioning semicolons from ParseForm, got %v", err)
                }
            }
        } else {
            {
                let err = r.parse_form()
                if err != nil {
                    t.common.errorf("expected no error from ParseForm, got %v", err)
                }
            }
        }
        {
            let got = r.form_value("x")
            if x != got {
                t.common.errorf("got %q from FormValue, want %q", got, x)
            }
        }
        fmt::fprintf(w, "%s", x)
    }
    let mutable h = write_back_x as HandlerFunc as Handler
    if allow_semicolons {
        h = allow_query_semicolons(h)
    }
    let log_buf = &strings::Builder {}
    let mutable ts = new_client_server_test(t, mode, h, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(log_buf, "", 0)
    }).ts
    let (req, _) = new_request("GET", ts.url + query, nil)
    let (res, err) = ts.client().do(req)
    if err != nil {
        t.common.fatal(err)
    }
    let (slurp, _) = io::read_all(res.body)
    res.body.close()
    {
        let got = res.status_code
        let want = 200
        if got != want {
            t.common.errorf("Status = %d; want = %d", got, want)
        }
    }
    {
        let got = slurp as string
        let want = want_x
        if got != want {
            t.common.errorf("Body = %q; want = %q", got, want)
        }
    }
}

export function test_max_bytes_handler(mutable t: &testing::T) {
    defer after_test(t)
    for max_size in [100, 1_000, 1_000_000] {
        for request_size in [100, 1_000, 1_000_000] {
            t.run(fmt::sprintf("max size %d request size %d", max_size, request_size), function(t: &testing::T) {
                run(t, function(t: &testing::T, mode: TestMode) {
                    test_max_bytes_handler_inner(t, mode, max_size, request_size)
                }, test_not_parallel)
            })
        }
    }
}

function test_max_bytes_handler_inner(t: &testing::T, mode: TestMode, max_size: int64, request_size: int64) {
    run_time_sensitive_test(t, [
        1 * time::MILLISECOND, 5 * time::MILLISECOND, 10 * time::MILLISECOND,
        50 * time::MILLISECOND, 100 * time::MILLISECOND, 500 * time::MILLISECOND, time::SECOND,
        5 * time::SECOND
    ], function(mutable t: &testing::T, timeout: time::Duration) -> Error {
        set_rst_avoidance_delay(t, timeout)
        t.common.logf("set RST avoidance delay to %v", timeout)
        let mutable mu = sync::Mutex {}
        let mutable handler_n: int64 = 0
        let mutable handler_err: Error = nil
        let echo = function(w: ResponseWriter, r: &Request) {
            mu.lock()
            defer mu.unlock()
            let mutable buf = bytes::Buffer {}
            (handler_n, handler_err) = io::copy(&buf, r.body)
            io::copy(w, &buf)
        } as HandlerFunc
        let mutable cst = new_client_server_test(t, mode, max_bytes_handler(echo, max_size))
        defer cst.close()
        let mutable ts = cst.ts
        let mutable c = ts.client()
        let body = strings::repeat("a", request_size as integer)
        let mutable wg = sync::WaitGroup {}
        defer wg.wait()
        let get_body = function() -> (io::ReadCloser, Error) {
            wg.add(1)
            let body = &WgReadCloser { reader: strings::new_reader(body), wg: &wg }
            return (body, nil)
        }
        let (req_body, _) = get_body()
        let (mutable req, mutable err) = new_request("POST", ts.url, req_body)
        if err != nil {
            req_body.close()
            t.common.fatal(err)
        }
        req.content_length = body.length() as int64
        req.get_body = get_body
        req.header.set("Content-Type", "text/plain")
        let mutable buf = strings::Builder {}
        let mutable res: &http::Response = nil
        (res, err) = c.do(req)
        if err != nil {
            return fmt::errorf("unexpected connection error: %v", err)
        } else {
            (_, err) = io::copy(&buf, res.body)
            res.body.close()
            if err != nil {
                return fmt::errorf("unexpected read error: %v", err)
            }
        }
        mu.lock()
        defer mu.unlock()
        if handler_n > max_size {
            t.common.errorf("expected max request body %d; got %d", max_size, handler_n)
        }
        if request_size > max_size and handler_err == nil {
            t.common.error("expected error on handler side; got nil")
        }
        if request_size <= max_size {
            if handler_err != nil {
                t.common.errorf("%d expected nil error on handler side; got %v", request_size, handler_err)
            }
            if handler_n != request_size {
                t.common.errorf("expected request of size %d; got %d", request_size, handler_n)
            }
        }
        if buf.len() != handler_n as integer {
            t.common.errorf("expected echo of size %d; got %d", handler_n, buf.len())
        }
        return nil
    })
}

export function test_server_max_bytes_header_race(t: &testing::T) {
    run_synctest(t, function(mutable t: &testing::T, mode: TestMode) {
        let mutable cst = new_client_server_test(t, mode, max_bytes_handler(function(w: ResponseWriter, r: &Request) {
            let mutable wg = sync::WaitGroup {}
            defer wg.wait()
            wg.go(function() {
                io::read_all(r.body)
            })
            w.header().set("X-Test", "1")
            w.write_header(413)
        } as HandlerFunc, 4), opt_fake_net)
        let (res, err) = cst.c.post(cst.ts.url, "text/plain", strings::new_reader("hello"))
        if err != nil {
            t.common.fatal(err)
        }
        defer res.body.close()
        if res.status_code != 413 {
            t.common.errorf("want status 413, got %v", res.status)
        }
    })
}

export function test_early_hints(mutable t: &testing::T) {
    let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
        let h = w.header()
        h.add("Link", "</style.css>; rel=preload; as=style")
        h.add("Link", "</script.js>; rel=preload; as=script")
        w.write_header(STATUS_EARLY_HINTS)
        h.add("Link", "</foo.js>; rel=preload; as=script")
        w.write_header(STATUS_EARLY_HINTS)
        w.write("stuff" as [byte])
    } as HandlerFunc)
    let got = ht.raw_response("GET / HTTP/1.1\nHost: golang.org")
    let expected = "HTTP/1.1 103 Early Hints\r\nLink: </style.css>; rel=preload; as=style\r\nLink: </script.js>; rel=preload; as=script\r\n\r\nHTTP/1.1 103 Early Hints\r\nLink: </style.css>; rel=preload; as=style\r\nLink: </script.js>; rel=preload; as=script\r\nLink: </foo.js>; rel=preload; as=script\r\n\r\nHTTP/1.1 200 OK\r\nLink: </style.css>; rel=preload; as=style\r\nLink: </script.js>; rel=preload; as=script\r\nLink: </foo.js>; rel=preload; as=script\r\nDate: "
    if not strings::contains(got, expected) {
        t.common.errorf("unexpected response; got %q; should start by %q", got, expected)
    }
}

export function test_processing(mutable t: &testing::T) {
    let mutable ht = new_handler_test(function(w: ResponseWriter, r: &Request) {
        w.write_header(STATUS_PROCESSING)
        w.write("stuff" as [byte])
    } as HandlerFunc)
    let got = ht.raw_response("GET / HTTP/1.1\nHost: golang.org")
    let expected = "HTTP/1.1 102 Processing\r\n\r\nHTTP/1.1 200 OK\r\nDate: "
    if not strings::contains(got, expected) {
        t.common.errorf("unexpected response; got %q; should start by %q", got, expected)
    }
}

export function test_parse_form_cleanup(t: &testing::T) {
    run(t, test_parse_form_cleanup_inner, http3_skipped_mode)
}

function test_parse_form_cleanup_inner(mutable t: &testing::T, mode: TestMode) {
    if mode == HTTP2_MODE {
        t.common.skip("https://go.dev/issue/20253")
    }
    const MAX_MEMORY = 1024
    const KEY = "file"
    if runtime::GOOS == "windows" {
        t.common.skip("https://go.dev/issue/25965")
    }
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        r.parse_multipart_form(MAX_MEMORY)
        let (f, _, err) = r.form_file(KEY)
        if err != nil {
            t.common.errorf("r.FormFile(%q) = %v", KEY, err)
            return
        }
        let (mutable of, ok) = try_as<&os::File>(f)
        if not ok {
            t.common.errorf("r.FormFile(%q) returned type %T, want *os.File", KEY, f)
            return
        }
        w.write(of.name() as [byte])
    } as HandlerFunc)
    let f_buf = &bytes::Buffer {}
    let mutable mw = multipart::new_writer(f_buf)
    let (mf, mutable err) = mw.create_form_file(KEY, "myfile.txt")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = mf.write(bytes::repeat("A" as [byte], MAX_MEMORY * 2))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = mw.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable req: &http::Request = nil
    (req, err) = new_request("POST", cst.ts.url, f_buf)
    if err != nil {
        t.common.fatal(err)
    }
    req.header.set("Content-Type", mw.form_data_content_type())
    let mutable res: &http::Response = nil
    (res, err) = cst.c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    let mutable fname: [byte] = nil
    (fname, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    cst.close()
    {
        let (_, err) = os::stat(fname as string)
        if not errors::is(err, os::err_not_exist) {
            t.common.errorf("file %q exists after HTTP handler returned", fname as string)
        }
    }
}

export function test_head_body(t: &testing::T) {
    const IDENTITY_MODE = false
    const CHUNKED_MODE = true
    run(t, function(mutable t: &testing::T, mode: TestMode) {
        t.run("identity", function(t: &testing::T) {
            test_head_body_inner(t, mode, IDENTITY_MODE, "HEAD")
        })
        t.run("chunked", function(t: &testing::T) {
            test_head_body_inner(t, mode, CHUNKED_MODE, "HEAD")
        })
    })
}

export function test_get_body(t: &testing::T) {
    const IDENTITY_MODE = false
    const CHUNKED_MODE = true
    run(t, function(mutable t: &testing::T, mode: TestMode) {
        t.run("identity", function(t: &testing::T) {
            test_head_body_inner(t, mode, IDENTITY_MODE, "GET")
        })
        t.run("chunked", function(t: &testing::T) {
            test_head_body_inner(t, mode, CHUNKED_MODE, "GET")
        })
    })
}

function test_head_body_inner(mutable t: &testing::T, mode: TestMode, chunked: boolean, method: string) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (b, err) = io::read_all(r.body)
        if err != nil {
            t.common.errorf("server reading body: %v", err)
            return
        }
        w.header().set("X-Request-Body", b as string)
        w.header().set("Content-Length", "0")
    } as HandlerFunc)
    defer cst.close()
    for req_body in ["", "", "request_body", ""] {
        let mutable body_reader: io::Reader = nil
        if req_body != "" {
            body_reader = strings::new_reader(req_body)
            if chunked {
                body_reader = bufio::new_reader(body_reader)
            }
        }
        let (req, mutable err) = new_request(method, cst.ts.url, body_reader)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable res: &http::Response = nil
        (res, err) = cst.c.do(req)
        if err != nil {
            t.common.fatal(err)
        }
        res.body.close()
        {
            let got = res.status_code
            let want = 200
            if got != want {
                t.common.errorf("%v request with %d-byte body: StatusCode = %v, want %v", method, req_body.length(), got, want)
            }
        }
        {
            let got = res.header.get("X-Request-Body")
            let want = req_body
            if got != want {
                t.common.errorf("%v request with %d-byte body: handler read body %q, want %q", method, req_body.length(), got, want)
            }
        }
    }
}

// test_disable_content_length verifies that the Content-Length is set by default
// or disabled when the header is set to nil.
export function test_disable_content_length(t: &testing::T) {
    run(t, test_disable_content_length_inner)
}

function test_disable_content_length_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable no_cl = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header()["Content-Length"] = nil
        fmt::fprintf(w, "OK")
    } as HandlerFunc)
    let (mutable res, mutable err) = no_cl.c.get(no_cl.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (got, have_cl) = res.header["Content-Length"]
        if have_cl {
            t.common.errorf("Unexpected Content-Length: %q", got)
        }
    }
    {
        let err = res.body.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable with_cl = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "OK")
    } as HandlerFunc)
    (res, err) = with_cl.c.get(with_cl.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = res.header.get("Content-Length")
        if got != "2" and mode != HTTP3_MODE {
            t.common.errorf("Content-Length: %q; want 2", got)
        }
    }
    {
        let err = res.body.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_error_content_length(t: &testing::T) {
    run(t, test_error_content_length_inner)
}

function test_error_content_length_inner(mutable t: &testing::T, mode: TestMode) {
    const ERROR_BODY = "an error occurred"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Length", "1000")
        error(w, ERROR_BODY, 400)
    } as HandlerFunc)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatalf("Get(%q) = %v", cst.ts.url, err)
    }
    defer res.body.close()
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("io.ReadAll(res.Body) = %v", err)
    }
    if body as string != ERROR_BODY + "\n" {
        t.common.fatalf("read body: %q, want %q", body as string, ERROR_BODY)
    }
}

export function test_error(mutable t: &testing::T) {
    let mutable w = httptest::new_recorder()
    w.header().set("Content-Length", "1")
    w.header().set("X-Content-Type-Options", "scratch and sniff")
    w.header().set("Other", "foo")
    error(w, "oops", 432)
    let h = w.header()
    for hdr in ["Content-Length"] {
        {
            let (v, ok) = h[hdr]
            if ok {
                t.common.errorf("%s: %q, want not present", hdr, v)
            }
        }
    }
    {
        let v = h.get("Content-Type")
        if v != "text/plain; charset=utf-8" {
            t.common.errorf("Content-Type: %q, want %q", v, "text/plain; charset=utf-8")
        }
    }
    {
        let v = h.get("X-Content-Type-Options")
        if v != "nosniff" {
            t.common.errorf("X-Content-Type-Options: %q, want %q", v, "nosniff")
        }
    }
}

export function test_server_read_after_write_header100_continue(t: &testing::T) {
    run(t, test_server_read_after_write_header100_continue_inner)
}

function test_server_read_after_write_header100_continue_inner(mutable t: &testing::T, mode: TestMode) {
    t.common.skip("https://go.dev/issue/67555")
    let body = "body" as [byte]
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write_header(200)
        new_response_controller(w).flush()
        io::read_all(r.body)
        w.write(body)
    } as HandlerFunc, function(mutable tr: &Transport) {
        tr.expect_continue_timeout = 24 * time::HOUR
    })
    let (req, _) = new_request("GET", cst.ts.url, strings::new_reader("body"))
    req.header.set("Expect", "100-continue")
    let (res, mutable err) = cst.c.do(req)
    if err != nil {
        t.common.fatalf("Get(%q) = %v", cst.ts.url, err)
    }
    defer res.body.close()
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("io.ReadAll(res.Body) = %v", err)
    }
    if not bytes::equal(got, body) {
        t.common.fatalf("response body = %q, want %q", got, body)
    }
}

export function test_server_read_after_handler_done100_continue(t: &testing::T) {
    run(t, test_server_read_after_handler_done100_continue_inner)
}

function test_server_read_after_handler_done100_continue_inner(mutable t: &testing::T, mode: TestMode) {
    t.common.skip("https://go.dev/issue/67555")
    let readyc = Channel<struct {}>::new()
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        concurrently { function() {
            readyc.receive()
            io::read_all(r.body)
            readyc.receive()
        }() }
    } as HandlerFunc, function(mutable tr: &Transport) {
        tr.expect_continue_timeout = 24 * time::HOUR
    })
    let (req, _) = new_request("GET", cst.ts.url, strings::new_reader("body"))
    req.header.set("Expect", "100-continue")
    let (res, err) = cst.c.do(req)
    if err != nil {
        t.common.fatalf("Get(%q) = %v", cst.ts.url, err)
    }
    res.body.close()
    readyc.send(struct {})
    readyc.send(struct {})
}

export function test_server_read_after_handler_abort100_continue(t: &testing::T) {
    run(t, test_server_read_after_handler_abort100_continue_inner)
}

function test_server_read_after_handler_abort100_continue_inner(mutable t: &testing::T, mode: TestMode) {
    t.common.skip("https://go.dev/issue/67555")
    let readyc = Channel<struct {}>::new()
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        concurrently { function() {
            readyc.receive()
            io::read_all(r.body)
            readyc.receive()
        }() }
        panic(err_abort_handler)
    } as HandlerFunc, function(mutable tr: &Transport) {
        tr.expect_continue_timeout = 24 * time::HOUR
    })
    let (req, _) = new_request("GET", cst.ts.url, strings::new_reader("body"))
    req.header.set("Expect", "100-continue")
    let (res, err) = cst.c.do(req)
    if err == nil {
        res.body.close()
    }
    readyc.send(struct {})
    readyc.send(struct {})
}

// Issue 75933.
export function test_server_expect100_continue_unread_body(t: &testing::T) {
    run(t, test_server_expect100_continue_unread_body_inner)
}

function test_server_expect100_continue_unread_body_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write_header(STATUS_OK)
        io::read_all(r.body)
    } as HandlerFunc)
    let (req, _) = new_request("POST", cst.ts.url, strings::new_reader("some body"))
    req.header.set("Expect", "100-continue")
    cst.c.timeout = 2 * time::SECOND
    cst.tr.expect_continue_timeout = 10 * time::SECOND
    let (resp, err) = cst.c.do(req)
    if err != nil {
        t.common.fatalf("Request failed: %v (likely due to hang)", err)
    }
    defer resp.body.close()
    if resp.status_code != STATUS_OK {
        t.common.errorf("expected 200 OK, got %v", resp.status)
    }
}

export function test_invalid_chunked_bodies(mutable t: &testing::T) {
    for test in [struct { name: string, b: string } { name: "bare LF in chunk size", b: "1\na\r\n0\r\n\r\n" }, struct { name: string, b: string } { name: "bare LF at body end", b: "1\r\na\r\n0\r\n\n" }] {
        t.run(test.name, function(mutable t: &testing::T) {
            let reqc = Channel<Error>::new()
            let ts = new_client_server_test(t, HTTP1_MODE, function(w: ResponseWriter, r: &Request) {
                let (got, err) = io::read_all(r.body)
                if err == nil {
                    t.common.logf("read body: %q", got)
                }
                reqc.send(err)
            } as HandlerFunc).ts
            let (server_url, mutable err) = url::parse(ts.url)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable conn: net::Conn = nil
            (conn, err) = net::dial("tcp", server_url.host)
            if err != nil {
                t.common.fatal(err)
            }
            {
                let (_, err) = conn.write(("POST / HTTP/1.1\r\n" + "Host: localhost\r\n" + "Transfer-Encoding: chunked\r\n" + "Connection: close\r\n" + "\r\n" + test.b) as [byte])
                if err != nil {
                    t.common.fatal(err)
                }
            }
            (assert_as<&net::TCPConn>(conn)).close_write()
            {
                let err = reqc.receive()
                if err == nil {
                    t.common.errorf("server handler: io.ReadAll(r.Body) succeeded, want error")
                }
            }
        })
    }
}

// Issue #72100: Verify that we don't modify the caller's TLS.Config.NextProtos slice.
export function test_server_tls_next_protos(t: &testing::T) {
    run(t, test_server_tls_next_protos_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_server_tls_next_protos_inner(mutable t: &testing::T, mode: TestMode) {
    cond_skip_http2(t)
    let (cert, mutable err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable leaf_cert: &x509::Certificate = nil
    (leaf_cert, err) = x509::parse_certificate(cert.certificate[0])
    if err != nil {
        t.common.fatal(err)
    }
    let mutable certpool = x509::new_cert_pool()
    certpool.add_cert(leaf_cert)
    let mutable protos = &Protocols {}
    when mode is {
        HTTPS1_MODE => {
            protos.set_http1(true)
        }
        HTTP2_MODE => {
            protos.set_http2(true)
        }
    }
    let want_next_protos = ["http/1.1", "h2", "other"]
    let next_protos = slices::clone(want_next_protos)
    let mutable srv = &Server { tls_config: &tls::Config { certificates: [cert], next_protos: next_protos }, handler: function(w: ResponseWriter, req: &Request) {
    } as HandlerFunc, protocols: protos }
    let tr = &Transport { tls_client_config: &tls::Config { root_c_as: certpool, next_protos: next_protos }, protocols: protos }
    let listener = new_local_listener(t)
    let srvc = Channel<Error>::new(1)
    concurrently { function() {
        srvc.send(srv.serve_tls(listener, "", ""))
    }() }
    t.common.cleanup(function() {
        srv.close()
        srvc.receive()
    })
    let mutable client = &Client { transport: tr }
    let mutable resp: &http::Response = nil
    (resp, err) = client.get("https://" + listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    resp.body.close()
    if not slices::equal(next_protos, want_next_protos) {
        t.common.fatalf("after running test: original NextProtos slice = %v, want %v", next_protos, want_next_protos)
    }
}

// Verifies that starting a server with HTTP/2 disabled and an empty TLSConfig does not panic.
// (Tests fix in CL 758560.)
export function test_server_http2_disabled(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let li = fake_net_listen()
        let mutable srv = &Server {}
        srv.protocols = &Protocols {}
        srv.protocols.set_http1(true)
        concurrently { srv.serve_tls(li, "", "") }
        synctest::wait()
        srv.shutdown(t.common.context())
    })
}

export function test_server_connection_reuse(mutable t: &testing::T) {
    for test in [struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "small body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Content-Length: 1", "", "x"],
        want_response: 200,
        want_reused: true,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "large body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Content-Length: 300000", ""],
        want_response: 200,
        want_reused: false,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "small body full duplex",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Content-Length: 1", "", "x"],
        handler: function(w: ResponseWriter, req: &Request) {
            new_response_controller(w).enable_full_duplex()
        },
        want_response: 200,
        want_reused: true,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "large body full duplex",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Content-Length: 300000", ""],
        handler: function(w: ResponseWriter, req: &Request) {
            new_response_controller(w).enable_full_duplex()
        },
        want_response: 200,
        want_reused: false,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        skip: "https://go.dev/issue/75933",
        name: "100-continue unconsumed small body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Expect: 100-continue", "Content-Length: 1", ""],
        want100_continue: false,
        want_response: 200,
        want_reused: true,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "100-continue unconsumed large body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Expect: 100-continue", "Content-Length: 300000", ""],
        want100_continue: false,
        want_response: 200,
        want_reused: false,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "100-continue consumed small body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Expect: 100-continue", "Content-Length: 1", ""],
        handler: function(w: ResponseWriter, req: &Request) {
            io::copy(io::discard, req.body)
        },
        want100_continue: true,
        continue_body_size: 1,
        want_response: 200,
        want_reused: true,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "small wrapped body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Content-Length: 1", "", "x"],
        handler: function(w: ResponseWriter, mutable req: &Request) {
            new_response_controller(w).enable_full_duplex()
            req.body = struct { export read_closer: io::ReadCloser } { read_closer: req.body }
        },
        want_response: 200,
        want_reused: true,
    }, struct { name: string, message: [string], handler: http::HandlerFunc, continue_body_size: integer, want100_continue: boolean, want_response: integer, want_reused: boolean, skip: string } {
        name: "large wrapped body",
        message: ["POST / HTTP/1.1", "Host: example.tld", "Content-Length: 300000", ""],
        handler: function(w: ResponseWriter, mutable req: &Request) {
            new_response_controller(w).enable_full_duplex()
            req.body = struct { export read_closer: io::ReadCloser } { read_closer: req.body }
        },
        want_response: 200,
        want_reused: false,
    }] {
        t.run(test.name, function(mutable t: &testing::T) {
            if test.skip != "" {
                t.common.skip(test.skip)
            }
            synctest::test(t, function(mutable t: &testing::T) {
                let mutable st = new_http1_server_test(t, test.handler)
                let mutable conn = st.dial()
                conn.write_message(test.message...)
                let mutable resp = conn.read_response()
                {
                    let got = resp.status_code == 100
                    let want = test.want100_continue
                    if got != want {
                        t.common.fatalf("100-Continue response: %v, want %v", got, want)
                    }
                }
                if resp.status_code == 100 {
                    conn.conn.write(bytes::repeat("x" as [byte], test.continue_body_size))
                    resp = conn.read_response()
                }
                {
                    let got = resp.status_code
                    let want = test.want_response
                    if got != want {
                        t.common.fatalf("got response %v, want %v", got, want)
                    }
                }
                if test.want_reused {
                    conn.want_idle()
                } else {
                    conn.want_closed()
                }
            })
        })
    }
}

// A handler may close the request body itself. When it has not read the body
// to EOF, Close drains the remainder; reaching the end of the body is the
// expected outcome and must not be reported to the caller as an error.
export function test_server_request_body_close_after_partial_read(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let close_err = Channel<Error>::new(1)
        let mutable st = new_http1_server_test(t, function(w: ResponseWriter, req: &Request) {
            {
                let (_, err) = io::read_full(req.body, ([byte])::with_length(2))
                if err != nil {
                    close_err.send(fmt::errorf("reading request body: %v", err))
                    return
                }
            }
            close_err.send(req.body.close())
        })
        let mutable conn = st.dial()
        conn.write_message("POST / HTTP/1.1", "Host: example.tld", "Content-Length: 4", "", "test")
        {
            let got = conn.read_response().status_code
            let want = 200
            if got != want {
                t.common.fatalf("got response %v, want %v", got, want)
            }
        }
        {
            let err = close_err.receive()
            if err != nil {
                t.common.errorf("Request.Body.Close() = %v, want nil", err)
            }
        }
    })
}

export function test_server_connect_success(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        const CODE = 200
        let body = "body" as [byte]
        let mutable srv = &Server { handler: function(w: ResponseWriter, req: &Request) {
            w.write_header(CODE)
            w.write(body)
        } as HandlerFunc }
        let mutable l = fake_net_listen()
        defer l.close()
        concurrently { srv.serve(l) }
        let mutable conn = l.connect()
        defer conn.close()
        io::write_string(conn, "CONNECT backend.example.tld:80 HTTP/1.1\r\nHost: example.tld\r\n\r\n")
        let mutable bufr = bufio::new_reader(conn)
        synctest::wait()
        let (resp, err) = read_response(bufr, nil)
        if err != nil {
            t.common.fatal(err)
        }
        if resp.status_code != CODE {
            t.common.errorf("response status = %v, want %v", resp.status_code, CODE)
        }
        if resp.content_length != -1 {
            t.common.errorf("Content-Length: %v; want absent", resp.content_length)
        }
        if resp.transfer_encoding.length() > 0 {
            t.common.errorf("Transfer-Encoding: %q; want absent", resp.transfer_encoding)
        }
        for h in ["Content-Length", "Transfer-Encoding"] {
            {
                let (got, ok) = resp.header[h]
                if ok {
                    t.common.errorf("response header %q = %q; want absent", h, got)
                }
            }
        }
        let got = ([byte])::with_length(body.length())
        {
            let (_, err) = io::read_full(bufr, got)
            if err != nil or not bytes::equal(got, body) {
                t.common.fatalf("want bytes %q, got %q (err %v)", body, got, err)
            }
        }
        if not conn.is_closed_by_peer() {
            t.common.errorf("connection not closed by peer")
        }
        {
            let (got, err) = bufr.peek(32)
            if got.length() != 0 or err != io::eof {
                t.common.errorf("read from conn: %q, %v; expect conn to be closed", got, err)
            }
        }
    })
}

export function test_server_connect_failure(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        const CODE = 409
        let body = "body" as [byte]
        let mutable srv = &Server { handler: function(w: ResponseWriter, req: &Request) {
            w.header().set("Content-Length", strconv::itoa(body.length()))
            w.write_header(CODE)
            w.write(body)
        } as HandlerFunc }
        let mutable l = fake_net_listen()
        defer l.close()
        concurrently { srv.serve(l) }
        let mutable conn = l.connect()
        defer conn.close()
        io::write_string(conn, "CONNECT backend.example.tld:80 HTTP/1.1\r\nHost: example.tld\r\n\r\n")
        let mutable bufr = bufio::new_reader(conn)
        synctest::wait()
        let (resp, err) = read_response(bufr, nil)
        if err != nil {
            t.common.fatal(err)
        }
        if resp.status_code != CODE {
            t.common.errorf("response status = %v, want %v", resp.status_code, CODE)
        }
        if not resp.close {
            t.common.errorf("Connection: close not set; want it to be")
        }
        let got = ([byte])::with_length(body.length())
        {
            let (_, err) = io::read_full(bufr, got)
            if err != nil or not bytes::equal(got, body) {
                t.common.fatalf("want bytes %q, got %q (err %v)", body, got, err)
            }
        }
        if not conn.is_closed_by_peer() {
            t.common.errorf("connection not closed by peer")
        }
        {
            let (got, err) = bufr.peek(32)
            if got.length() != 0 or err != io::eof {
                t.common.errorf("read from conn: %q, %v; expect conn to be closed", got, err)
            }
        }
    })
}

export function test_server_handler_many_trailers(t: &testing::T) {
    run_synctest(t, test_server_handler_many_trailers_inner)
}

function test_server_handler_many_trailers_inner(mutable t: &testing::T, mode: TestMode) {
    const NUM_TRAILERS = 100000
    let trailer_key = function(i: integer) -> string {
        return fmt::sprintf("A-%d", i)
    }
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable trailers = strings::Builder {}
        for i in 0..<NUM_TRAILERS {
            if i > 0 {
                trailers.write_string(", ")
            }
            trailers.write_string(trailer_key(i))
        }
        w.header().set("Trailer", trailers.string())
        w.write_header(STATUS_OK)
        w.write("body" as [byte])
        for i in 0..<NUM_TRAILERS {
            w.header().set(trailer_key(i), strconv::itoa(i))
        }
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    io::read_all(res.body)
}

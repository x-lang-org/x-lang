// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/http1_server_test.go
module http_test

import bufio
import bytes
import errors
import internal.nettest
import io
import net.http
import net.http.httptest
import slices
import strings
import sync
import testing
import testing.synctest

// An http1ServerTest tests an HTTP/1 server using a fake network.
// It must be used in a synctest bubble.
struct Http1ServerTest {
    t: &testing::T,
    ts: &httptest::Server,
}

function new_http1_server_test(t: &testing::T, mutable h: http::HandlerFunc) -> &Http1ServerTest {
    if h == nil {
        h = function(w: http::ResponseWriter, req: &http::Request) {
        }
    }
    let st = &Http1ServerTest { t: t, ts: httptest::new_test_server(t, h) }
    return st
}

// Http1ServerTest.client returns a Client that sends requests to the server.
function (mutable st: &Http1ServerTest).client() -> &http::Client {
    return st.ts.client()
}

// Http1ServerTest.transport returns a Transport that sends requests to the server.
function (mutable st: &Http1ServerTest).transport() -> &http::Transport {
    return assert_as<&http::Transport>(st.ts.client().transport)
}

// Http1ServerTest.dial returns a connection to the server.
function (mutable st: &Http1ServerTest).dial() -> &Http1TestConn {
    let mutable t = st.t
    t.common.helper()
    let (nc, err) = st.transport().dial_context(st.t.common.context(), "tcp", "example.tld")
    if err != nil {
        t.common.fatal(err)
    }
    t.common.cleanup(function() {
        nc.close()
    })
    let mutable conn = assert_as<&nettest::Conn>(nc)
    conn.set_read_error(err_would_block)
    return &Http1TestConn { t: st.t, conn: conn, bufr: bufio::new_reader(conn) }
}

let err_would_block = errors::new("would block")

struct Http1TestConn {
    t: &testing::T,
    conn: &nettest::Conn,
    bufr: &bufio::Reader,
}

// Http1TestConn.write_message writes a number of CRLF-terminated lines to the connection.
function (mutable tc: &Http1TestConn).write_message(lines: [string]...) {
    let mutable t = tc.t
    t.common.helper()
    {
        let (_, err) = tc.conn.write((strings::join(lines, "\r\n") + "\r\n") as [byte])
        if err != nil {
            t.common.fatalf("conn write: %v", err)
        }
    }
}

// Http1TestConn.read_request reads a request from the connection (not including the request body).
function (tc: &Http1TestConn).read_request() -> &http::Request {
    let mutable t = tc.t
    t.common.helper()
    synctest::wait()
    let (req, err) = http::read_request(tc.bufr)
    if err != nil {
        t.common.fatalf("ReadRequest: %v", err)
    }
    return req
}

// Http1TestConn.read_response reads a response from the connection (not including the response body).
function (tc: &Http1TestConn).read_response() -> &http::Response {
    let mutable t = tc.t
    t.common.helper()
    synctest::wait()
    let (resp, err) = http::read_response(tc.bufr, nil)
    if err != nil {
        t.common.fatalf("ReadResponse: %v", err)
    }
    return resp
}

function (mutable tc: &Http1TestConn).want_response(want_start: string, want_headers: http::Header) {
    let mutable t = tc.t
    t.common.helper()
    synctest::wait()
    let (got_start, err) = tc.bufr.read_string('\n')
    if err != nil {
        t.common.fatalf("read from conn: %q, %v; want start line %q", got_start, err, want_start)
    }
    {
        let got = got_start
        let want = want_start + "\r\n"
        if got != want {
            t.common.fatalf("read start line:\n%q\nwant:\n%q", got, want)
        }
    }
    let mutable got_headers = http::Header::new()
    loop {
        let (mutable line, err) = tc.bufr.read_string('\n')
        if err != nil {
            t.common.fatalf("read from conn: %v (want header)", err)
        }
        let mutable ok: boolean = false
        (line, ok) = strings::cut_suffix(line, "\r\n")
        if not ok {
            t.common.fatalf("header line has no CRLF suffix: %q", line)
        }
        if line == "" {
            break
        }
        let mutable k: string = ""
        let mutable v: string = ""
        (k, v, ok) = strings::cut(line, ": ")
        if not ok {
            t.common.fatalf("invalid header line: %q", line)
        }
        got_headers[k] = got_headers[k].appending(v)
    }
    for (k, wantv) in want_headers {
        let gotv = got_headers[k]
        if not slices::equal(gotv, wantv) {
            t.common.errorf("header %v = %q, want %q", k, gotv, wantv)
        }
    }
    if t.common.failed() {
        t.common.fail_now()
    }
}

// Http1TestConn.want_bytes asserts that the given bytes can be read from the connection.
function (tc: &Http1TestConn).want_bytes(want: [byte]) {
    let mutable t = tc.t
    t.common.helper()
    synctest::wait()
    let mutable got = ([byte])::with_length(want.length())
    let (n, err) = io::read_full(tc.bufr, got)
    got = got[..<n]
    if err != nil or not bytes::equal(want, got) {
        t.common.fatalf("want bytes %q, got %q and error %v", want, got, err)
    }
}

// Http1TestConn.want_idle asserts that the connection is not closed and has no pending data to read.
function (mutable tc: &Http1TestConn).want_idle() {
    let mutable t = tc.t
    t.common.helper()
    synctest::wait()
    {
        let (got, err) = tc.bufr.peek(32)
        if got.length() != 0 or not errors::is(err, err_would_block) {
            t.common.fatalf("read from conn: %q, %v; expect conn to be idle", got, err)
        }
    }
}

// Http1TestConn.want_closed asserts that the connection is read-closed and has no pending data to read.
function (mutable tc: &Http1TestConn).want_closed() {
    let mutable t = tc.t
    t.common.helper()
    synctest::wait()
    {
        let (got, err) = tc.bufr.peek(32)
        if got.length() != 0 or err != io::eof {
            t.common.fatalf("read from conn: %q; expect conn to be closed", got)
        }
    }
}

struct TestHandler {
    t: &testing::T,
    mu: sync::Mutex,
    calls: [&TestHandlerCall],
    closed: boolean,
}

function new_test_handler(mutable t: &testing::T) -> &TestHandler {
    let h = &TestHandler { t: t }
    t.common.cleanup(function() {
        if not h.closed {
            t.common.errorf("testHandler.Close not called")
        }
    })
    return h
}

export function (mutable h: &TestHandler).close() {
    h.t.common.helper()
    synctest::wait()
    h.mu.lock()
    defer h.mu.unlock()
    if h.calls.length() > 0 {
        h.t.common.errorf("test finished with %v handler calls unhandled", h.calls.length())
    }
    for call in h.calls {
        call.exit()
    }
    h.calls = nil
    h.closed = true
}

export function (mutable h: &TestHandler).serve_http(w: http::ResponseWriter, req: &http::Request) {
    let call = &TestHandlerCall { w: w, req: req, ch: Channel<() -> unit>::new() }
    h.mu.lock()
    if h.closed {
        h.t.common.errorf("test handler called after close")
    }
    h.calls = h.calls.appending(call)
    h.mu.unlock()
    for f in call.ch {
        f()
    }
}

function (mutable h: &TestHandler).next_call() -> &TestHandlerCall {
    h.t.common.helper()
    synctest::wait()
    h.mu.lock()
    defer h.mu.unlock()
    if h.calls.length() == 0 {
        h.t.common.fatal("expected server handler call, got none")
    }
    let call = h.calls[0]
    h.calls = h.calls[1..]
    h.t.common.cleanup(call.exit)
    return call
}

// TestHandlerCall is a call to the server handler's ServeHTTP method.
struct TestHandlerCall {
    w: http::ResponseWriter,
    req: &http::Request,
    close_once: sync::Once,
    ch: Channel<() -> unit>,
}

// TestHandlerCall.do executes f in the handler's task.
function (call: &TestHandlerCall).do(f: (http::ResponseWriter, &http::Request) -> unit) {
    let donec = Channel<struct {}>::new()
    call.ch.send(function() {
        defer donec.close()
        f(call.w, call.req)
    })
    donec.receive()
}

// TestHandlerCall.exit causes the handler to return.
function (mutable call: &TestHandlerCall).exit() {
    call.close_once.do(function() {
        call.ch.close()
    })
}

function join_crlf(s: [string]...) -> string {
    return strings::join(s, "\r\n")
}

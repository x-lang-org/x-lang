// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// White-box tests for transport.go (in package http instead of http_test).

// Translated from go1.27.5 src/net/http/transport_internal_test.go
module http

import bytes
import context
import crypto.tls
import errors
import io
import net
import net.http.internal.http2
import net.http.internal.testcert
import strings
import testing

// Issue 15446: incorrect wrapping of errors when server closes an idle connection.
export function test_transport_persist_conn_read_loop_eof(mutable t: &testing::T) {
    let ln = new_local_listener(t)
    defer ln.close()
    let connc = Channel<net::Conn>::new(1)
    concurrently { function() {
        defer connc.close()
        let (c, err) = ln.accept()
        if err != nil {
            t.common.error(err)
            return
        }
        connc.send(c)
    }() }
    let mutable tr = &Transport {}
    let (mutable req, _) = new_request("GET", "http://" + ln.addr().string(), nil)
    req = req.with_t(t)
    let (ctx, cancel) = context::with_cancel_cause(context::background())
    let treq = &TransportRequest { request: req, ctx: ctx, cancel: cancel }
    let cm = ConnectMethod { target_scheme: "http", target_addr: ln.addr().string() }
    let (mutable pc, mutable err) = tr.get_conn(treq, cm)
    if err != nil {
        t.common.fatal(err)
    }
    defer pc.close(errors::new("test over"))
    let conn = connc.receive()
    if conn == nil {
        return
    }
    conn.close()
    (_, err) = pc.round_trip(treq)
    if not is_nothing_written_error(err) and not is_transport_read_from_server_error(err) and err != err_server_closed_idle {
        t.common.errorf("roundTrip = %#v, %v; want errServerClosedIdle, transportReadFromServerError, or nothingWrittenError", err, err)
    }
    pc.closech.receive()
    err = pc.closed
    if not is_nothing_written_error(err) and not is_transport_read_from_server_error(err) and err != err_server_closed_idle {
        t.common.errorf("pc.closed = %#v, %v; want errServerClosedIdle or transportReadFromServerError, or nothingWrittenError", err, err)
    }
}

function is_nothing_written_error(err: Error) -> boolean {
    let (_, ok) = try_as<NothingWrittenError>(err)
    return ok
}

function is_transport_read_from_server_error(err: Error) -> boolean {
    let (_, ok) = try_as<TransportReadFromServerError>(err)
    return ok
}

function new_local_listener(mutable t: &testing::T) -> net::Listener {
    let (mutable ln, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        (ln, err) = net::listen("tcp6", "[::1]:0")
    }
    if err != nil {
        t.common.fatal(err)
    }
    return ln
}

function dummy_request(method: string) -> &Request {
    let (req, err) = new_request(method, "http://fake.tld/", nil)
    if err != nil {
        panic(err)
    }
    return req
}

function dummy_request_with_body(method: string) -> &Request {
    let (req, err) = new_request(method, "http://fake.tld/", strings::new_reader("foo"))
    if err != nil {
        panic(err)
    }
    return req
}

function dummy_request_with_body_no_get_body(method: string) -> &Request {
    let mutable req = dummy_request_with_body(method)
    req.get_body = nil
    return req
}

// Issue22091Error acts like a golang.org/x/net/http2.ErrNoCachedConn.
struct Issue22091Error {}

export function (Issue22091Error).is_http2_no_cached_conn_error() {
}

export function (Issue22091Error).error() -> string {
    return "issue22091Error"
}

export function test_transport_should_retry_request(mutable t: &testing::T) {
    let tests: [struct { pc: &PersistConn, req: &Request, err: Error, want: boolean }] = [struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: false },
        req: dummy_request("POST"),
        err: NothingWrittenError {},
        want: false,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request("POST"),
        err: NothingWrittenError {},
        want: true,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request("POST"),
        err: http2::err_no_cached_conn,
        want: true,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: nil,
        req: nil,
        err: Issue22091Error {},
        want: true,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request("POST"),
        err: err_missing_host,
        want: false,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request("POST"),
        err: TransportReadFromServerError {},
        want: false,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request("GET"),
        err: TransportReadFromServerError {},
        want: true,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request("GET"),
        err: err_server_closed_idle,
        want: true,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request_with_body("POST"),
        err: NothingWrittenError {},
        want: true,
    }, struct { pc: &PersistConn, req: &Request, err: Error, want: boolean } {
        pc: &PersistConn { reused: true },
        req: dummy_request_with_body_no_get_body("POST"),
        err: NothingWrittenError {},
        want: false,
    }]
    for (i, tt) in tests {
        let got = tt.pc.should_retry_request(tt.req, tt.err)
        if got != tt.want {
            t.common.errorf("%d. shouldRetryRequest = %v; want %v", i, got, tt.want)
        }
    }
}

type RoundTripFunc = (&Request) -> (&Response, Error)

export function (f: RoundTripFunc).round_trip(r: &Request) -> (&Response, Error) {
    return f(r)
}

// Issue 25009
export function test_transport_body_alt_rewind(mutable t: &testing::T) {
    let (cert, mutable err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        t.common.fatal(err)
    }
    let ln = new_local_listener(t)
    defer ln.close()
    concurrently { function() {
        let tln = tls::new_listener(ln, &tls::Config { next_protos: ["foo"], certificates: [cert] })
        {
            let mutable i = 0
            while i < 2 {
                let (sc, err) = tln.accept()
                if err != nil {
                    t.common.error(err)
                    return
                }
                {
                    let err = (assert_as<&tls::Conn>(sc)).handshake()
                    if err != nil {
                        t.common.error(err)
                        return
                    }
                }
                sc.close()
                i += 1
            }
        }
    }() }
    let addr = ln.addr().string()
    let (req, _) = new_request("POST", "https://example.org/", bytes::new_buffer_string("request"))
    let mutable round_tripped = false
    let tr = &Transport { disable_keep_alives: true, tls_next_proto: { "foo": function(authority: string, c: &tls::Conn) -> RoundTripper {
        return function(r: &Request) -> (&Response, Error) {
            let (n, _) = io::copy(io::discard, r.body)
            if n == 0 {
                t.common.error("body length is zero")
            }
            if round_tripped {
                return (&Response { body: no_body, status_code: 200 }, nil)
            }
            round_tripped = true
            return (nil, http2::err_no_cached_conn)
        } as RoundTripFunc
    } }, dial_tls: function(_: string, _: string) -> (net::Conn, Error) {
        let (mutable tc, err) = tls::dial("tcp", addr, &tls::Config { insecure_skip_verify: true, next_protos: ["foo"] })
        if err != nil {
            return (nil, err)
        }
        {
            let err = tc.handshake()
            if err != nil {
                return (nil, err)
            }
        }
        return (tc, nil)
    } }
    let mutable c = &Client { transport: tr }
    (_, err) = c.do(req)
    if err != nil {
        t.common.error(err)
    }
}

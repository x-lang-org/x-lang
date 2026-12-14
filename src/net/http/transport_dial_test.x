// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/transport_dial_test.go
module http_test

import context
import crypto.tls
import errors
import io
import net
import net.http
import net.http.httptrace
import strings
import sync
import testing
import testing.synctest
import time

// Successive requests use the same HTTP/1 connection.
export function test_transport_pool_conn_reuse_prior_connection(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE)
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/1.1")
        rt1.finish()
        let mutable rt2 = dt.round_trip()
        rt2.want_done(c1, "HTTP/1.1")
        rt2.finish()
    })
}

// Two HTTP/1 requests made at the same time use different connections.
export function test_transport_pool_conn_cannot_reuse_connection_in_use(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE)
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/1.1")
        let mutable rt2 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        c2.finish(nil)
        rt2.want_done(c2, "HTTP/1.1")
    })
}

// When an HTTP/2 connection is at its stream limit
// a new request is made on a new connection.
function test_transport_pool_conn_http2_no_strict_max_concurrent_requests(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP2_MODE, function(mutable srv: &http::Server) {
            srv.http2 = &http::HTTP2Config { max_concurrent_streams: 2 }
        })
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/2.0")
        let mutable rt2 = dt.round_trip()
        rt2.want_done(c1, "HTTP/2.0")
        let mutable rt3 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        c2.finish(nil)
        rt3.want_done(c2, "HTTP/2.0")
        rt1.finish()
        rt2.finish()
        rt3.finish()
        let mutable rt4 = dt.round_trip()
        rt4.want_done(c1, "HTTP/2.0")
        let mutable rt5 = dt.round_trip()
        rt5.want_done(c1, "HTTP/2.0")
        let mutable rt6 = dt.round_trip()
        rt6.want_done(c2, "HTTP/2.0")
        rt4.finish()
        rt5.finish()
        rt6.finish()
    })
}

// When an HTTP/2 connection is at its stream limit
// and StrictMaxConcurrentRequests = true,
// a new request waits for a slot on the existing connection.
export function test_transport_pool_conn_http2_strict_max_concurrent_requests(mutable t: &testing::T) {
    t.common.skip("skipped until h2_bundle.go includes support for StrictMaxConcurrentRequests")
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP2_MODE, function(mutable srv: &http::Server) {
            srv.http2.max_concurrent_streams = 2
        }, function(mutable tr: &http::Transport) {
            tr.http2 = &http::HTTP2Config { strict_max_concurrent_requests: true }
        })
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/2.0")
        let mutable rt2 = dt.round_trip()
        rt2.want_done(c1, "HTTP/2.0")
        let mutable rt3 = dt.round_trip()
        rt1.finish()
        rt3.want_done(c1, "HTTP/2.0")
        rt2.finish()
        rt3.finish()
    })
}

// A new request made while an HTTP/2 dial is in progress will start a second dial.
export function test_transport_pool_conn_http2_startup(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP2_MODE, function(srv: &http::Server) {
        })
        let mutable rt1 = dt.round_trip()
        let mutable rt2 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        let mutable c2 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/2.0")
        rt2.want_done(c1, "HTTP/2.0")
        rt1.finish()
        rt2.finish()
        c2.finish(nil)
    })
}

// When a request finishes using an HTTP/1 connection,
// a pending request attempting to dial a new connection will use the newly-available one.
export function test_transport_pool_conn_connection_becomes_available_during_dial(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE)
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/1.1")
        let mutable rt2 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        rt1.finish()
        rt2.want_done(c1, "HTTP/1.1")
        let mutable rt3 = dt.round_trip()
        let mutable c3 = dt.want_dial()
        c2.finish(nil)
        rt3.want_done(c2, "HTTP/1.1")
        c3.finish(nil)
    })
}

// Connections are not reused when DisableKeepAlives = true.
export function test_transport_pool_disable_keep_alives(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE, function(mutable tr: &http::Transport) {
            tr.disable_keep_alives = true
        })
        for _ in 0..<2 {
            let mutable rt = dt.round_trip()
            let mutable c = dt.want_dial()
            c.finish(nil)
            rt.want_done(c, "HTTP/1.1")
            rt.finish()
        }
    })
}

// Canceling a request before its connection is created returns the conn to the pool.
export function test_transport_pool_cancel_request_reuses_conn(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE)
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        rt1.cancel()
        rt1.want_error()
        let mutable rt2 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        c1.finish(nil)
        rt2.want_done(c1, "HTTP/1.1")
        rt2.finish()
        c2.finish(nil)
    })
}

// Connections are not reused when DisableKeepAlives = true.
export function test_transport_pool_cancel_request_with_disable_keep_alives(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE, function(mutable tr: &http::Transport) {
            tr.disable_keep_alives = true
        })
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        rt1.cancel()
        rt1.want_error()
        c1.finish(nil)
        let mutable rt2 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        c2.finish(nil)
        rt2.want_done(c2, "HTTP/1.1")
        rt2.finish()
    })
}

// Connections are not reused after an error.
export function test_transport_pool_connection_broken(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE)
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/1.1")
        c1.fake_net_conn.close()
        rt1.finish()
        let mutable rt2 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        c2.finish(nil)
        rt2.want_done(c2, "HTTP/1.1")
        c2.fake_net_conn.close()
        rt2.finish()
    })
}

// MaxIdleConnsPerHost limits the number of idle connections.
export function test_transport_pool_closes_conns_past_max_idle_conns_per_host(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let mutable dt = new_transport_dial_tester(t, HTTP1_MODE, function(mutable tr: &http::Transport) {
            tr.max_idle_conns_per_host = 1
        })
        let mutable rt1 = dt.round_trip("host1.fake.tld")
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/1.1")
        let mutable rt2 = dt.round_trip("host1.fake.tld")
        let mutable c2 = dt.want_dial()
        c2.finish(nil)
        rt2.want_done(c2, "HTTP/1.1")
        let mutable rt3 = dt.round_trip("host2.fake.tld")
        let mutable c3 = dt.want_dial()
        c3.finish(nil)
        rt3.want_done(c3, "HTTP/1.1")
        rt3.finish()
        rt2.finish()
        rt1.finish()
        c1.want_closed()
        let mutable rt4 = dt.round_trip("host1.fake.tld")
        rt4.want_done(c2, "HTTP/1.1")
        rt4.finish()
        let mutable rt5 = dt.round_trip("host2.fake.tld")
        rt5.want_done(c3, "HTTP/1.1")
        rt5.finish()
    })
}

// Current (but probably wrong) behavior:
// MaxIdleConnsPerHost doesn't apply to HTTP/2 connections.
export function test_transport_pool_max_idle_conns_per_host_http2(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        t.common.skip("skipped until h2_bundle.go includes support for MaxConcurrentStreams")
        let mutable dt = new_transport_dial_tester(t, HTTP2_MODE, function(mutable srv: &http::Server) {
            srv.http2 = &http::HTTP2Config { max_concurrent_streams: 1 }
        }, function(mutable tr: &http::Transport) {
            tr.max_idle_conns_per_host = 1
        })
        let mutable rt1 = dt.round_trip()
        let mutable c1 = dt.want_dial()
        c1.finish(nil)
        rt1.want_done(c1, "HTTP/2.0")
        let mutable rt2 = dt.round_trip()
        let mutable c2 = dt.want_dial()
        c2.finish(nil)
        rt2.want_done(c2, "HTTP/2.0")
        rt1.finish()
        rt2.finish()
        let mutable rt3 = dt.round_trip()
        rt3.want_done(c1, "HTTP/2.0")
        let mutable rt4 = dt.round_trip()
        rt4.want_done(c2, "HTTP/2.0")
    })
}

// A transportDialTester manages a test of a connection's Dials.
struct TransportDialTester {
    t: &testing::T,
    cst: &ClientServerTest,
    dials_mu: sync::Mutex,
    dials: [&TransportDialTesterConn],
    round_trip_count: integer,
    dial_count: integer,
}

// A transportDialTesterRoundTrip is a RoundTrip made as part of a dial test.
struct TransportDialTesterRoundTrip {
    t: &testing::T,
    round_trip_id: integer,
    cancel: context::CancelFunc,
    req_body: io::WriteCloser,
    resp_body_closed: boolean,
    returned: boolean,
    res: &http::Response,
    err: Error,
    conn: &TransportDialTesterConn,
}

// A transportDialTesterConn is a client connection created by the Transport as
// part of a dial test.
struct TransportDialTesterConn {
    t: &testing::T,
    conn_id: integer,
    ready: Channel<Error>,
    protos: [string],
    closed: Channel<struct {}>,
    fake_net_conn: &FakeNetConn,
}

export function (self_recv: TransportDialTesterConn).is_closed_by_peer() -> boolean {
    return self_recv.fake_net_conn.is_closed_by_peer()
}

export function (self_recv: TransportDialTesterConn).local_addr() -> net::Addr {
    return self_recv.fake_net_conn.local_addr()
}

export function (self_recv: TransportDialTesterConn).peek() -> [byte] {
    return self_recv.fake_net_conn.peek()
}

export function (self_recv: TransportDialTesterConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.fake_net_conn.read(b)
}

export function (self_recv: TransportDialTesterConn).remote_addr() -> net::Addr {
    return self_recv.fake_net_conn.remote_addr()
}

export function (self_recv: TransportDialTesterConn).set_deadline(t: time::Time) -> Error {
    return self_recv.fake_net_conn.set_deadline(t)
}

export function (self_recv: TransportDialTesterConn).set_read_buffer_size(size: integer) {
    self_recv.fake_net_conn.set_read_buffer_size(size)
}

export function (self_recv: TransportDialTesterConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.fake_net_conn.set_read_deadline(t)
}

export function (self_recv: TransportDialTesterConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.fake_net_conn.set_write_deadline(t)
}

export function (self_recv: TransportDialTesterConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.fake_net_conn.write(b)
}

function new_transport_dial_tester(mutable t: &testing::T, mode: TestMode, opts: [any]...) -> &TransportDialTester {
    t.common.helper()
    let mutable dt = &TransportDialTester { t: t }
    let dial_context = function(_: context::Context, network: string, address: string) -> (&TransportDialTesterConn, Error) {
        let mutable c = &TransportDialTesterConn { t: t, ready: Channel<Error>::new(), closed: Channel<struct {}>::new() }
        dt.dials_mu.lock()
        dt.dials = dt.dials.appending(c)
        dt.dials_mu.unlock()
        wait race {
            let err = c.ready.receive() => {
                if err != nil {
                    return (nil, err)
                }
            }
            t.common.context().done().receive() => {
                t.common.errorf("test finished with dial in progress")
                return (nil, errors::new("test finished"))
            }
        }
        c.fake_net_conn = dt.cst.li.connect()
        t.common.cleanup(function() {
            c.fake_net_conn.close()
        })
        return (c, nil)
    }
    dt.cst = new_client_server_test(t, mode, function(w: http::ResponseWriter, r: &http::Request) {
        http::new_response_controller(w).enable_full_duplex()
        w.write_header(200)
        http::new_response_controller(w).flush()
        io::read_all(r.body)
    } as http::HandlerFunc, [opt_fake_net, function(mutable tr: &http::Transport) {
        tr.dial_context = function(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
            return dial_context(ctx, network, dt.cst.ts.listener.addr().string())
        }
        tr.dial_tls_context = function(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
            let (conn, err) = dial_context(ctx, network, dt.cst.ts.listener.addr().string())
            if err != nil {
                return (nil, err)
            }
            let mutable config = &tls::Config { insecure_skip_verify: true, next_protos: ["h2", "http/1.1"] }
            if conn.protos != nil {
                config.next_protos = conn.protos
            }
            let mutable tc = tls::client(conn, config)
            {
                let err = tc.handshake()
                if err != nil {
                    return (nil, err)
                }
            }
            return (tc, nil)
        }
    }].extend(opts)...)
    return dt
}

// TransportDialTester.round_trip starts a RoundTrip.
// It returns immediately, without waiting for the RoundTrip call to complete.
function (mutable dt: &TransportDialTester).round_trip(opts: [any]...) -> &TransportDialTesterRoundTrip {
    dt.t.common.helper()
    let mutable host = "fake.tld"
    for o in opts {
        when o is {
            string as o => {
                host = o
            }
            _ => {
                dt.t.common.fatalf("unknown option type %T", o)
            }
        }
    }
    let (mutable ctx, cancel) = context::with_cancel(context::background())
    let (pr, pw) = io::pipe()
    dt.round_trip_count += 1
    let mutable rt = &TransportDialTesterRoundTrip { t: dt.t, round_trip_id: dt.round_trip_count, req_body: pw, cancel: cancel }
    dt.t.common.logf("RoundTrip %v: started", rt.round_trip_id)
    dt.t.common.cleanup(function() {
        rt.cancel()
        rt.finish()
    })
    concurrently { function() {
        ctx = httptrace::with_client_trace(ctx, &httptrace::ClientTrace { got_conn: function(info: httptrace::GotConnInfo) {
            let mutable c = info.conn
            {
                let (mutable tls_conn, ok) = try_as<&tls::Conn>(c)
                if ok {
                    c = tls_conn.net_conn()
                }
            }
            rt.conn = assert_as<&TransportDialTesterConn>(c)
        } })
        let (proto, _, _) = strings::cut(dt.cst.ts.url, ":")
        let (req, _) = http::new_request_with_context(ctx, "POST", proto + "://" + host, pr)
        req.header.set("Content-Type", "text/plain")
        (rt.res, rt.err) = dt.cst.tr.round_trip(req)
        dt.t.common.logf("RoundTrip %v: done (err:%v)", rt.round_trip_id, rt.err)
        rt.returned = true
    }() }
    return rt
}

// TransportDialTesterRoundTrip.want_done indicates that a RoundTrip should have returned.
function (mutable rt: &TransportDialTesterRoundTrip).want_done(c: &TransportDialTesterConn, want_proto: string) {
    rt.t.common.helper()
    synctest::wait()
    if not rt.returned {
        rt.t.common.fatalf("RoundTrip %v: still running, want to have returned", rt.round_trip_id)
    }
    if rt.err != nil {
        rt.t.common.fatalf("RoundTrip %v: want success, got err %v", rt.round_trip_id, rt.err)
    }
    if rt.conn != c {
        rt.t.common.fatalf("RoundTrip %v: want on conn %v, got conn %v", rt.round_trip_id, c.conn_id, rt.conn.conn_id)
    }
    {
        let got = rt.conn
        let want = c
        if got != want {
            rt.t.common.fatalf("RoundTrip %v: sent on conn %v, want conn %v", rt.round_trip_id, got.conn_id, want.conn_id)
        }
    }
    {
        let got = rt.res.proto
        let want = want_proto
        if got != want {
            rt.t.common.fatalf("RoundTrip %v: got protocol %q, want %q", rt.round_trip_id, got, want)
        }
    }
}

// TransportDialTesterRoundTrip.want_error indicates that a RoundTrip should have returned with an error.
function (mutable rt: &TransportDialTesterRoundTrip).want_error() {
    rt.t.common.helper()
    synctest::wait()
    if not rt.returned {
        rt.t.common.fatalf("RoundTrip %v: still running, want to have returned", rt.round_trip_id)
    }
    if rt.err == nil {
        rt.t.common.fatalf("RoundTrip %v: success, want error", rt.round_trip_id)
    }
}

// TransportDialTesterRoundTrip.finish completes a RoundTrip by sending the request body, consuming the response body,
// and closing the response body.
function (mutable rt: &TransportDialTesterRoundTrip).finish() {
    rt.t.common.helper()
    synctest::wait()
    if not rt.returned {
        rt.t.common.fatalf("RoundTrip %v: still running, want to have returned", rt.round_trip_id)
    }
    if rt.err != nil {
        return
    }
    if rt.resp_body_closed {
        return
    }
    rt.resp_body_closed = true
    rt.req_body.close()
    io::read_all(rt.res.body)
    rt.res.body.close()
    rt.t.common.logf("RoundTrip %v: closed request body", rt.round_trip_id)
}

// TransportDialTester.want_dial waits for the Transport to start a Dial.
function (mutable dt: &TransportDialTester).want_dial() -> &TransportDialTesterConn {
    dt.t.common.helper()
    synctest::wait()
    dt.dials_mu.lock()
    defer dt.dials_mu.unlock()
    if dt.dials.length() == 0 {
        dt.t.common.fatalf("no dial started, want one")
    }
    let mutable c = dt.dials[0]
    dt.dials = dt.dials[1..]
    dt.dial_count += 1
    c.conn_id = dt.dial_count
    dt.t.common.logf("Dial %v: started", c.conn_id)
    return c
}

// TransportDialTesterConn.finish completes a Dial.
function (mutable c: &TransportDialTesterConn).finish(err: Error) {
    c.t.common.helper()
    c.t.common.logf("Dial %v: finished (err:%v)", c.conn_id, err)
    c.ready.send(err)
    c.ready.close()
}

function (mutable c: &TransportDialTesterConn).want_closed() {
    c.t.common.helper()
    c.closed.receive()
}

export function (mutable c: &TransportDialTesterConn).close() -> Error {
    wait race {
        c.closed.receive() => {
        }
        _ => {
            c.t.common.logf("Conn %v: closed", c.conn_id)
            c.closed.close()
        }
    }
    return nil
}

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/clientconn_test.go
module http_test

import context
import fmt
import io
import net.http
import sync
import sync.atomic
import testing
import testing.synctest
import time

export function test_transport_new_client_conn_round_trip(t: &testing::T) {
    run(t, test_transport_new_client_conn_round_trip_inner, http3_skipped_mode)
}

function test_transport_new_client_conn_round_trip_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: http::ResponseWriter, req: &http::Request) {
        io::write_string(w, req.host)
    } as http::HandlerFunc, opt_fake_net)
    let scheme = mode.scheme()
    let (mutable cc, mutable err) = cst.tr.new_client_conn(t.common.context(), scheme, cst.ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer cc.close()
    for host in ["example.tld", "go.dev"] {
        let (req, _) = http::new_request("GET", fmt::sprintf("%v://%v/", scheme, host), nil)
        let (resp, err) = cc.round_trip(req)
        if err != nil {
            t.common.fatal(err)
        }
        let (got, _) = io::read_all(resp.body)
        if got as string != host {
            t.common.errorf("got response body %q, want %v", got, host)
        }
        resp.body.close()
        cst.tr.close_idle_connections()
    }
    {
        let err = cc.err()
        if err != nil {
            t.common.errorf("before close: ClientConn.Err() = %v, want nil", err)
        }
    }
    cc.close()
    {
        let err = cc.err()
        if err == nil {
            t.common.errorf("after close: ClientConn.Err() = nil, want error")
        }
    }
    let (req, _) = http::new_request("GET", scheme + "://example.tld/", nil)
    let mutable resp: &http::Response = nil
    (resp, err) = cc.round_trip(req)
    if err == nil {
        resp.body.close()
        t.common.errorf("after close: cc.RoundTrip succeeded, want error")
    }
    t.common.log(err)
}

function new_client_conn_test(t: testing::TB, mode: TestMode, mutable h: http::HandlerFunc, opts: [any]...) -> (&ClientServerTest, &http::ClientConn) {
    if h == nil {
        h = function(w: http::ResponseWriter, req: &http::Request) {
        }
    }
    let mutable cst = new_client_server_test(t, mode, h, opts...)
    let (mutable cc, err) = cst.tr.new_client_conn(t.context(), mode.scheme(), cst.ts.listener.addr().string())
    if err != nil {
        t.fatal(err)
    }
    t.cleanup(function() {
        cc.close()
    })
    synctest::wait()
    return (cst, cc)
}

// test_client_conn_reserve_all reserves every concurrency slot on a connection.
export function test_client_conn_reserve_all(t: &testing::T) {
    run_synctest(t, test_client_conn_reserve_all_inner, http3_skipped_mode)
}

function test_client_conn_reserve_all_inner(mutable t: &testing::T, mode: TestMode) {
    let (cst, mutable cc) = new_client_conn_test(t, mode, nil, opt_fake_net, function(mutable s: &http::Server) {
        s.http2 = &http::HTTP2Config { max_concurrent_streams: 3 }
    })
    let mutable want = 1
    when mode is {
        HTTP2_MODE | HTTP2_UNENCRYPTED_MODE => {
            want = cst.ts.config.http2.max_concurrent_streams
        }
    }
    let available = cc.available()
    if available != want {
        t.common.fatalf("cc.Available() = %v, want %v", available, want)
    }
    for i in 0..<available {
        {
            let err = cc.reserve()
            if err != nil {
                t.common.fatalf("cc.Reserve() #%v = %v, want nil", i, err)
            }
        }
        {
            let got = cc.available()
            let want = available - i - 1
            if got != want {
                t.common.fatalf("cc.Available() = %v, want %v", got, want)
            }
        }
        {
            let got = cc.in_flight()
            let want = i + 1
            if got != want {
                t.common.fatalf("cc.InFlight() = %v, want %v", got, want)
            }
        }
    }
    {
        let err = cc.reserve()
        if err == nil {
            t.common.fatalf("cc.Reserve() = nil, want error")
        }
    }
}

// test_client_conn_reserve_parallel starts concurrent tasks which reserve every
// concurrency slot on a connection.
export function test_client_conn_reserve_parallel(t: &testing::T) {
    run_synctest(t, test_client_conn_reserve_parallel_inner, http3_skipped_mode)
}

function test_client_conn_reserve_parallel_inner(mutable t: &testing::T, mode: TestMode) {
    let (_, mutable cc) = new_client_conn_test(t, mode, nil, opt_fake_net, function(mutable s: &http::Server) {
        s.http2 = &http::HTTP2Config { max_concurrent_streams: 3 }
    })
    let mutable wg = sync::WaitGroup {}
    let mutable mu = sync::Mutex {}
    let mutable success: integer = 0
    let mutable failure: integer = 0
    let available = cc.available()
    const EXTRA = 2
    for _ in 0..<available + EXTRA {
        wg.go(function() {
            let err = cc.reserve()
            mu.lock()
            defer mu.unlock()
            if err == nil {
                success += 1
            } else {
                failure += 1
            }
        })
    }
    wg.wait()
    {
        let got = success
        let want = available
        if got != want {
            t.common.errorf("%v successful reservations, want %v", got, want)
        }
    }
    {
        let got = failure
        let want = EXTRA
        if got != want {
            t.common.errorf("%v failed reservations, want %v", got, want)
        }
    }
}

// test_client_conn_reserve_release repeatedly reserves and releases concurrency slots.
export function test_client_conn_reserve_release(t: &testing::T) {
    run_synctest(t, test_client_conn_reserve_release_inner, http3_skipped_mode)
}

function test_client_conn_reserve_release_inner(mutable t: &testing::T, mode: TestMode) {
    let (_, mutable cc) = new_client_conn_test(t, mode, nil, opt_fake_net, function(mutable s: &http::Server) {
        s.http2 = &http::HTTP2Config { max_concurrent_streams: 3 }
    })
    let available = cc.available()
    for i in 0..<2 * available {
        {
            let err = cc.reserve()
            if err != nil {
                t.common.fatalf("cc.Reserve() #%v = %v, want nil", i, err)
            }
        }
        cc.release()
    }
    {
        let got = cc.available()
        let want = available
        if got != want {
            t.common.fatalf("cc.Available() = %v, want %v", available, want)
        }
    }
}

// test_client_conn_reserve_and_consume reserves a concurrency slot on a connection,
// and then verifies that various events consume the reservation.
export function test_client_conn_reserve_and_consume(mutable t: &testing::T) {
    for test in [struct { name: string, consume: (&testing::T, &http::ClientConn, TestMode) -> unit, handler: (http::ResponseWriter, &http::Request, Channel<struct {}>) -> unit, h1_closed: boolean } { name: "release", consume: function(t: &testing::T, mutable cc: &http::ClientConn, mode: TestMode) {
        cc.release()
    } }, struct { name: string, consume: (&testing::T, &http::ClientConn, TestMode) -> unit, handler: (http::ResponseWriter, &http::Request, Channel<struct {}>) -> unit, h1_closed: boolean } { name: "invalid field name", consume: function(mutable t: &testing::T, mutable cc: &http::ClientConn, mode: TestMode) {
        let (mutable req, _) = http::new_request("GET", mode.scheme() + "://example.tld/", nil)
        req.header["invalid field name"] = ["x"]
        let (_, err) = cc.round_trip(req)
        if err == nil {
            t.common.fatalf("RoundTrip succeeded, want failure")
        }
    } }, struct { name: string, consume: (&testing::T, &http::ClientConn, TestMode) -> unit, handler: (http::ResponseWriter, &http::Request, Channel<struct {}>) -> unit, h1_closed: boolean } { name: "body close", consume: function(mutable t: &testing::T, mutable cc: &http::ClientConn, mode: TestMode) {
        let (req, _) = http::new_request("GET", mode.scheme() + "://example.tld/", nil)
        let (resp, err) = cc.round_trip(req)
        if err != nil {
            t.common.fatalf("RoundTrip: %v", err)
        }
        resp.body.close()
    } }, struct { name: string, consume: (&testing::T, &http::ClientConn, TestMode) -> unit, handler: (http::ResponseWriter, &http::Request, Channel<struct {}>) -> unit, h1_closed: boolean } {
        name: "cancel",
        consume: function(mutable t: &testing::T, mutable cc: &http::ClientConn, mode: TestMode) {
            let (ctx, cancel) = context::with_cancel(t.common.context())
            concurrently { function() {
                let (req, _) = http::new_request_with_context(ctx, "GET", mode.scheme() + "://example.tld/", nil)
                let (_, err) = cc.round_trip(req)
                if err == nil {
                    t.common.errorf("RoundTrip succeeded, want failure")
                }
            }() }
            synctest::wait()
            cancel()
        },
        handler: function(w: http::ResponseWriter, req: &http::Request, donec: Channel<struct {}>) {
            donec.receive()
        },
        h1_closed: true,
    }, struct { name: string, consume: (&testing::T, &http::ClientConn, TestMode) -> unit, handler: (http::ResponseWriter, &http::Request, Channel<struct {}>) -> unit, h1_closed: boolean } {
        name: "early body close",
        consume: function(mutable t: &testing::T, mutable cc: &http::ClientConn, mode: TestMode) {
            let (req, _) = http::new_request("GET", mode.scheme() + "://example.tld/", nil)
            let (resp, err) = cc.round_trip(req)
            if err != nil {
                t.common.fatalf("RoundTrip: %v", err)
            }
            t.common.logf("%T", resp.body)
            resp.body.close()
        },
        handler: function(w: http::ResponseWriter, req: &http::Request, donec: Channel<struct {}>) {
            w.write_header(200)
            http::new_response_controller(w).flush()
            donec.receive()
        },
        h1_closed: true,
    }] {
        t.run(test.name, function(t: &testing::T) {
            run_synctest(t, function(mutable t: &testing::T, mode: TestMode) {
                let donec = Channel<struct {}>::new()
                defer donec.close()
                let handler = function(w: http::ResponseWriter, req: &http::Request) {
                    if test.handler != nil {
                        test.handler(w, req, donec)
                    }
                }
                let (_, mutable cc) = new_client_conn_test(t, mode, handler, opt_fake_net)
                let mutable state_hook_calls = 0
                cc.set_state_hook(function(cc: &http::ClientConn) {
                    state_hook_calls += 1
                })
                synctest::wait()
                state_hook_calls = 0
                let avail = cc.available()
                {
                    let err = cc.reserve()
                    if err != nil {
                        t.common.fatalf("cc.Reserve() = %v, want nil", err)
                    }
                }
                synctest::wait()
                {
                    let got = state_hook_calls
                    let want = 0
                    if got != want {
                        t.common.errorf("connection state hook calls: %v, want %v", got, want)
                    }
                }
                test.consume(t, cc, mode)
                if mode == HTTP1_MODE or mode == HTTPS1_MODE {
                    time::sleep(http::max_post_close_read_time)
                }
                synctest::wait()
                if state_hook_calls == 0 {
                    t.common.errorf("connection state hook calls: %v, want >1", state_hook_calls)
                }
                if test.h1_closed and (mode == HTTP1_MODE or mode == HTTPS1_MODE) {
                    {
                        let got = cc.available()
                        let want = 0
                        if got != want {
                            t.common.errorf("cc.Available() = %v, want %v", got, want)
                        }
                    }
                    {
                        let got = cc.in_flight()
                        let want = 0
                        if got != want {
                            t.common.errorf("cc.InFlight() = %v, want %v", got, want)
                        }
                    }
                    {
                        let err = cc.err()
                        if err == nil {
                            t.common.errorf("cc.Err() = nil, want closed connection")
                        }
                    }
                } else {
                    {
                        let got = cc.available()
                        let want = avail
                        if got != want {
                            t.common.errorf("cc.Available() = %v, want %v", got, want)
                        }
                    }
                    {
                        let got = cc.in_flight()
                        let want = 0
                        if got != want {
                            t.common.errorf("cc.InFlight() = %v, want %v", got, want)
                        }
                    }
                    {
                        let err = cc.err()
                        if err != nil {
                            t.common.errorf("cc.Err() = %v, want nil", err)
                        }
                    }
                }
                if cc.available() > 0 {
                    {
                        let err = cc.reserve()
                        if err != nil {
                            t.common.errorf("cc.Reserve() = %v, want success", err)
                        }
                    }
                }
            }, http3_skipped_mode)
        })
    }
}

// test_client_conn_round_trip_blocks verifies that RoundTrip blocks until a concurrency
// slot is available on a connection.
export function test_client_conn_round_trip_blocks(t: &testing::T) {
    run_synctest(t, test_client_conn_round_trip_blocks_inner, http3_skipped_mode)
}

function test_client_conn_round_trip_blocks_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable handler_calls = atomic::Int64 {}
    let requestc = Channel<struct {}>::new()
    let handler = function(w: http::ResponseWriter, req: &http::Request) {
        handler_calls.add(1)
        requestc.receive()
    }
    let (_, mutable cc) = new_client_conn_test(t, mode, handler, opt_fake_net, function(mutable s: &http::Server) {
        s.http2 = &http::HTTP2Config { max_concurrent_streams: 3 }
    })
    let available = cc.available()
    let mutable responses = atomic::Int64 {}
    const EXTRA = 2
    for _ in 0..<available + EXTRA {
        concurrently { function() {
            let (req, _) = http::new_request("GET", mode.scheme() + "://example.tld/", nil)
            let (resp, err) = cc.round_trip(req)
            responses.add(1)
            if err != nil {
                t.common.errorf("RoundTrip: %v", err)
                return
            }
            resp.body.close()
        }() }
    }
    synctest::wait()
    {
        let got = handler_calls.load() as integer
        let want = available
        if got != want {
            t.common.errorf("got %v handler calls, want %v", got, want)
        }
    }
    {
        let got = responses.load() as integer
        let want = 0
        if got != want {
            t.common.errorf("got %v responses, want %v", got, want)
        }
    }
    for i in 0..<available + EXTRA {
        requestc.send(struct {})
        synctest::wait()
        {
            let got = responses.load() as integer
            let want = i + 1
            if got != want {
                t.common.errorf("got %v responses, want %v", got, want)
            }
        }
    }
}

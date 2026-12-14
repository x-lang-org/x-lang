// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/synctest/example_test.go
module synctest_test

import bufio
import bytes
import context
import io
import net
import net.http
import strings
import testing
import testing.synctest
import time

export function test_time(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let start = time::now()
        concurrently { function() {
            time::sleep(1 * time::NANOSECOND)
            t.common.log(time::since(start))
        }() }
        time::sleep(2 * time::NANOSECOND)
        t.common.log(time::since(start))
    })
}

export function test_wait(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable done = false
        concurrently { function() {
            done = true
        }() }
        synctest::wait()
        t.common.log(done)
    })
}

export function test_context_after_func(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let (ctx, cancel) = context::with_cancel(t.common.context())
        let mutable after_func_called = false
        context::after_func(ctx, function() {
            after_func_called = true
        })
        synctest::wait()
        if after_func_called {
            t.common.fatalf("before context is canceled: AfterFunc called")
        }
        cancel()
        synctest::wait()
        if not after_func_called {
            t.common.fatalf("after context is canceled: AfterFunc not called")
        }
    })
}

export function test_context_with_timeout(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        // Create a context.Context which is canceled after a timeout.
        const TIMEOUT = 5 * time::SECOND
        let (ctx, cancel) = context::with_timeout(t.common.context(), TIMEOUT)
        defer cancel()
        time::sleep(TIMEOUT - time::NANOSECOND)
        synctest::wait()
        {
            let err = ctx.err()
            if err != nil {
                t.common.fatalf("before timeout: ctx.Err() = %v, want nil\n", err)
            }
        }
        time::sleep(time::NANOSECOND)
        synctest::wait()
        {
            let err = ctx.err()
            if err != context::deadline_exceeded {
                t.common.fatalf("after timeout: ctx.Err() = %v, want DeadlineExceeded\n", err)
            }
        }
    })
}

export function test_http_transport100_continue(mutable t: &testing::T) {
    synctest::test(t, function(_: &testing::T) {
        let (srv_conn, cli_conn) = net::pipe()
        defer cli_conn.close()
        defer srv_conn.close()
        let mutable tr = &http::Transport { dial_context: function(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
            return (cli_conn, nil)
        }, expect_continue_timeout: 5 * time::SECOND }
        let body = "request body"
        concurrently { function() {
            let (req, _) = http::new_request("PUT", "http://test.tld/", strings::new_reader(body))
            req.header.set("Expect", "100-continue")
            let (resp, err) = tr.round_trip(req)
            if err != nil {
                t.common.errorf("RoundTrip: unexpected error %v\n", err)
            } else {
                resp.body.close()
            }
        }() }
        let (req, err) = http::read_request(bufio::new_reader(srv_conn))
        if err != nil {
            t.common.fatalf("ReadRequest: %v\n", err)
        }
        let mutable got_body = bytes::Buffer {}
        concurrently { io::copy(&got_body, req.body) }
        synctest::wait()
        {
            let got = got_body.string()
            let want = ""
            if got != want {
                t.common.fatalf("before sending 100 Continue, read body: %q, want %q\n", got, want)
            }
        }
        srv_conn.write("HTTP/1.1 100 Continue\r\n\r\n" as [byte])
        synctest::wait()
        {
            let got = got_body.string()
            let want = body
            if got != want {
                t.common.fatalf("after sending 100 Continue, read body: %q, want %q\n", got, want)
            }
        }
        srv_conn.write("HTTP/1.1 200 OK\r\n\r\n" as [byte])
    })
}

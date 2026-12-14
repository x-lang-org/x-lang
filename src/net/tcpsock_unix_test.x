// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9 && !windows

// Translated from go1.27.5 src/net/tcpsock_unix_test.go
module net

import context
import math.rand
import runtime
import sync
import syscall
import testing
import time

// See golang.org/issue/14548.
export function test_tcp_spurious_conn_setup_completion(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    let ln = new_local_listener(t, "tcp")
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function(ln: Listener) {
        defer wg.done()
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            wg.add(1)
            concurrently { function(c: Conn) {
                let b: [byte; 1] = ([byte; 1])::zero()
                c.read(b[..])
                c.close()
                wg.done()
            }(c) }
        }
    }(ln) }
    let attempts = 1e4 as integer
    wg.add(attempts)
    let throttle = Channel<struct {}>::new(runtime::gomaxprocs(-1) * 2)
    {
        let mutable i = 0
        while i < attempts {
            throttle.send(struct {})
            concurrently { function(i: integer) {
                defer function() {
                    throttle.receive()
                    wg.done()
                }()
                let mutable d = Dialer { timeout: 50 * time::MILLISECOND }
                let (c, err) = d.dial(ln.addr().network(), ln.addr().string())
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.errorf("#%d: %v (original error: %v)", i, perr, err)
                        }
                    }
                    return
                }
                let b: [byte; 1] = ([byte; 1])::zero()
                {
                    let (_, err) = c.write(b[..])
                    if err != nil {
                        {
                            let perr = parse_write_error(err)
                            if perr != nil {
                                t.common.errorf("#%d: %v", i, err)
                            }
                        }
                        if same_platform_error(err, syscall::ENOTCONN) {
                            t.common.errorf("#%d: %v", i, err)
                        }
                    }
                }
                c.close()
            }(i) }
            i += 1
        }
    }
    ln.close()
    wg.wait()
}

// Issue 19289.
// Test that a canceled Dial does not cause a subsequent Dial to succeed.
export function test_tcp_spurious_conn_setup_completion_with_cancel(mutable t: &testing::T) {
    must_have_external_network(t)
    defer dns_wait_group.wait()
    t.parallel()
    const TRIES = 10000
    let mutable wg = sync::WaitGroup {}
    wg.add(TRIES * 2)
    let sem = Channel<boolean>::new(5)
    {
        let mutable i = 0
        while i < TRIES {
            sem.send(true)
            let (ctx, cancel) = context::with_cancel(context::background())
            concurrently { function() {
                defer wg.done()
                time::sleep(rand::int63n((5 * time::MILLISECOND) as int64) as time::Duration)
                cancel()
            }() }
            concurrently { function(i: integer) {
                defer wg.done()
                let mutable dialer = Dialer {}
                let (_, err) = dialer.dial_context(ctx, "tcp", "golang.org:3")
                if err == nil {
                    t.common.errorf("Dial to unbound port succeeded on attempt %d", i)
                }
                sem.receive()
            }(i) }
            i += 1
        }
    }
    wg.wait()
}

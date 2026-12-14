// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js || wasip1

// Translated from go1.27.5 src/net/net_fake_test.go
module net

import errors
import syscall
import testing

export function test_fake_port_exhaustion(mutable t: &testing::T) {
    if testing::short() {
        t.common.skipf("skipping test that opens 1<<16 connections")
    }
    let ln = new_local_listener(t, "tcp")
    let done = Channel<struct {}>::new()
    concurrently { function() {
        let mutable accepted: [Conn] = nil
        defer function() {
            for c in accepted {
                c.close()
            }
            done.close()
        }()
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            accepted = accepted.appending(c)
        }
    }() }
    let mutable dialed: [Conn] = nil
    defer function() {
        ln.close()
        for c in dialed {
            c.close()
        }
        done.receive()
    }()
    while dialed.length() < (1 << 16) - 2 {
        let (c, err) = dial(ln.addr().network(), ln.addr().string())
        if err != nil {
            t.common.fatalf("unexpected error from Dial with %v connections: %v", dialed.length(), err)
        }
        dialed = dialed.appending(c)
        if testing::verbose() and dialed.length() % (1 << 12) == 0 {
            t.common.logf("dialed %d connections", dialed.length())
        }
    }
    t.common.logf("dialed %d connections", dialed.length())
    let (mutable c, mutable err) = dial(ln.addr().network(), ln.addr().string())
    if err == nil {
        c.close()
    }
    if errors::is(err, syscall::EADDRINUSE) {
        t.common.logf("Dial returned expected error: %v", err)
    } else {
        t.common.errorf("unexpected error from Dial: %v\nwant: %v", err, syscall::EADDRINUSE)
    }
    let mutable ln2: Listener = nil
    (ln2, err) = listen("tcp", "localhost:0")
    if err == nil {
        ln2.close()
    }
    if errors::is(err, syscall::EADDRINUSE) {
        t.common.logf("Listen returned expected error: %v", err)
    } else {
        t.common.errorf("unexpected error from Listen: %v\nwant: %v", err, syscall::EADDRINUSE)
    }
    dialed[0].close()
    dialed = dialed[1..]
    t.common.logf("closed one connection")
    (c, err) = dial(ln.addr().network(), ln.addr().string())
    if err == nil {
        c.close()
        t.common.logf("Dial succeeded")
    } else {
        t.common.errorf("unexpected error from Dial: %v", err)
    }
}

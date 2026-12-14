// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements API tests across platforms and should never have a build
// constraint.

// Translated from go1.27.5 src/net/conn_test.go
module net

import testing
import time

// SOME_TIMEOUT is used just to test that net.Conn implementations
// don't explode when their SetFooDeadline methods are called.
// It isn't actually used for testing timeouts.
const SOME_TIMEOUT = 1 * time::HOUR

export function test_conn_and_listener(mutable t: &testing::T) {
    for (i, network) in ["tcp", "unix", "unixpacket"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("skipping %s test", network)
            }
            let mutable ls = new_local_server(t, network)
            defer ls.teardown()
            let ch = Channel<Error>::new(1)
            let handler = function(mutable ls: &LocalServer, ln: Listener) {
                ls.transponder(ln, ch)
            }
            {
                let err = ls.buildup(handler)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            if ls.listener.addr().network() != network {
                t.common.fatalf("got %s; want %s", ls.listener.addr().network(), network)
            }
            let (c, err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            defer c.close()
            if c.local_addr().network() != network or c.remote_addr().network() != network {
                t.common.fatalf("got %s->%s; want %s->%s", c.local_addr().network(), c.remote_addr().network(), network, network)
            }
            c.set_deadline(time::now().add(SOME_TIMEOUT))
            c.set_read_deadline(time::now().add(SOME_TIMEOUT))
            c.set_write_deadline(time::now().add(SOME_TIMEOUT))
            {
                let (_, err) = c.write("CONN AND LISTENER TEST" as [byte])
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let rb = ([byte])::with_length(128)
            {
                let (_, err) = c.read(rb)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            for err in ch {
                t.common.errorf("#%d: %v", i, err)
            }
        })
    }
}

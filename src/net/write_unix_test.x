// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/net/write_unix_test.go
module net

import bytes
import syscall
import testing
import time

// Test that a client can't trigger an endless loop of write system
// calls on the server by shutting down the write side on the client.
// Possibility raised in the discussion of https://golang.org/cl/71973.
export function test_endless_write(mutable t: &testing::T) {
    t.parallel()
    let c = Channel<boolean>::new()
    let server = function(mutable cs: &TCPConn) -> Error {
        cs.close_write()
        c.receive()
        return nil
    }
    let client = function(mutable ss: &TCPConn) -> Error {
        defer c.close()
        let b = bytes::repeat(['a'], 8192)
        let mutable cagain = 0
        loop {
            let (n, mutable err) = ss.conn.fd.pfd.write_once(b)
            if n > 0 {
                cagain = 0
            }
            when err is {
                nil => {
                }
                syscall::EAGAIN => {
                    if cagain == 0 {
                        ss.conn.set_write_deadline(time::now().add(5 * time::MILLISECOND))
                    }
                    cagain += 1
                    if cagain > 20 {
                        t.common.error("looping on EAGAIN")
                        return nil
                    }
                    {
                        err = ss.conn.fd.pfd.wait_write()
                        if err != nil {
                            t.common.logf("client WaitWrite: %v", err)
                            return nil
                        }
                    }
                }
                _ => {
                    t.common.logf("client WriteOnce: %v", err)
                    return nil
                }
            }
        }
    }
    with_tcp_conn_pair(t, client, server)
}

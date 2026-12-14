// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/sendfile_unix_test.go
module net

import internal.testpty
import io
import os
import sync
import syscall
import testing

// Issue 70763: test that we don't fail on sendfile from a tty.
export function test_copy_from_tty(mutable t: &testing::T) {
    let (mutable pty, tty_name, mutable err) = testpty::open()
    if err != nil {
        t.common.skipf("skipping test because pty open failed: %v", err)
    }
    defer pty.close()
    let mutable tty_fd: integer = 0
    (tty_fd, err) = syscall::open(tty_name, syscall::O_RDWR, 0)
    if err != nil {
        t.common.skipf("skipping test because tty open failed: %v", err)
    }
    defer syscall::close(tty_fd)
    let mutable tty = os::new_file(tty_fd as uintptr, "tty")
    defer tty.close()
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let ch = Channel<boolean>::new()
    const DATA = "data\n"
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (conn, err) = ln.accept()
        if err != nil {
            t.common.error(err)
            return
        }
        defer conn.close()
        let buf = ([byte])::with_length(DATA.length())
        {
            let (_, err) = io::read_full(conn, buf)
            if err != nil {
                t.common.error(err)
            }
        }
        ch.send(true)
    }() }
    let mutable conn: Conn = nil
    (conn, err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.close()
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        {
            let (_, err) = pty.write(DATA as [byte])
            if err != nil {
                t.common.error(err)
            }
        }
        ch.receive()
        {
            let err = pty.close()
            if err != nil {
                t.common.error(err)
            }
        }
    }() }
    let lr = io::limit_reader(tty, DATA.length() as int64)
    {
        let (_, err) = io::copy(conn, lr)
        if err != nil {
            t.common.error(err)
        }
    }
}

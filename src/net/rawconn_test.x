// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rawconn_test.go
module net

import bytes
import runtime
import testing
import time
import syscall

export function test_raw_conn_read_write(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.run("TCP", function(mutable t: &testing::T) {
        let handler = function(ls: &LocalServer, ln: Listener) {
            let (c, mutable err) = ln.accept()
            if err != nil {
                t.common.error(err)
                return
            }
            defer c.close()
            let mutable cc: syscall::RawConn = nil
            (cc, err) = (assert_as<&TCPListener>(ln)).syscall_conn()
            if err != nil {
                t.common.fatal(err)
            }
            let mutable called = false
            let op = function(_: uintptr) -> boolean {
                called = true
                return true
            }
            err = cc.write(op)
            if err == nil {
                t.common.error("Write should return an error")
            }
            if called {
                t.common.error("Write shouldn't call op")
            }
            called = false
            err = cc.read(op)
            if err == nil {
                t.common.error("Read should return an error")
            }
            if called {
                t.common.error("Read shouldn't call op")
            }
            let b: [byte; 32] = ([byte; 32])::zero()
            let mutable n: integer = 0
            (n, err) = c.read(b[..])
            if err != nil {
                t.common.error(err)
                return
            }
            {
                let (_, err) = c.write(b[..<n])
                if err != nil {
                    t.common.error(err)
                    return
                }
            }
        }
        let mutable ls = new_local_server(t, "tcp")
        defer ls.teardown()
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let (c, mutable err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        let mutable cc: syscall::RawConn = nil
        (cc, err) = (assert_as<&TCPConn>(c)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        let data = "HELLO-R-U-THERE" as [byte]
        {
            let err = write_raw_conn(cc, data)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let b: [byte; 32] = ([byte; 32])::zero()
        let mutable n: integer = 0
        (n, err) = read_raw_conn(cc, b[..])
        if err != nil {
            t.common.fatal(err)
        }
        if bytes::compare(b[..<n], data) != 0 {
            t.common.fatalf("got %q; want %q", b[..<n], data)
        }
    })
    t.run("Deadline", function(mutable t: &testing::T) {
        when runtime::GOOS is {
            "windows" => {
                t.common.skipf("not supported on %s", runtime::GOOS)
            }
        }
        let ln = new_local_listener(t, "tcp")
        defer ln.close()
        let (c, mutable err) = dial(ln.addr().network(), ln.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        let mutable cc: syscall::RawConn = nil
        (cc, err) = (assert_as<&TCPConn>(c)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        let b: [byte; 1] = ([byte; 1])::zero()
        c.set_deadline(no_deadline)
        {
            let err = c.set_deadline(time::now().add(-1))
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            err = write_raw_conn(cc, b[..])
            if err == nil {
                t.common.fatal("Write should fail")
            }
        }
        {
            let perr = parse_write_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("got %v; want timeout", err)
        }
        {
            (_, err) = read_raw_conn(cc, b[..])
            if err == nil {
                t.common.fatal("Read should fail")
            }
        }
        {
            let perr = parse_read_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("got %v; want timeout", err)
        }
        c.set_read_deadline(no_deadline)
        {
            let err = c.set_read_deadline(time::now().add(-1))
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            (_, err) = read_raw_conn(cc, b[..])
            if err == nil {
                t.common.fatal("Read should fail")
            }
        }
        {
            let perr = parse_read_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("got %v; want timeout", err)
        }
        c.set_write_deadline(no_deadline)
        {
            let err = c.set_write_deadline(time::now().add(-1))
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            err = write_raw_conn(cc, b[..])
            if err == nil {
                t.common.fatal("Write should fail")
            }
        }
        {
            let perr = parse_write_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("got %v; want timeout", err)
        }
    })
}

export function test_raw_conn_control(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.run("TCP", function(mutable t: &testing::T) {
        let ln = new_local_listener(t, "tcp")
        defer ln.close()
        let (cc1, mutable err) = (assert_as<&TCPListener>(ln)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = control_raw_conn(cc1, ln.addr())
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable c: Conn = nil
        (c, err) = dial(ln.addr().network(), ln.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        let mutable cc2: syscall::RawConn = nil
        (cc2, err) = (assert_as<&TCPConn>(c)).syscall_conn()
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = control_raw_conn(cc2, c.local_addr())
            if err != nil {
                t.common.fatal(err)
            }
        }
        ln.close()
        {
            let err = control_raw_conn(cc1, ln.addr())
            if err == nil {
                t.common.fatal("Control after Close should fail")
            }
        }
        c.close()
        {
            let err = control_raw_conn(cc2, c.local_addr())
            if err == nil {
                t.common.fatal("Control after Close should fail")
            }
        }
    })
}

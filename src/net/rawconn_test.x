// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/net/rawconn_test.x
module net

import bytes
import runtime
import testing
import time

export function test_raw_conn_read_write(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.run("TCP", function(mutable t: &testing::T) {
        let handler = function(ls: &LocalServer, ln: Listener) {
            let (c, mutable err) = ln.accept()
            if err != nil {
                t.error(err)
                return
            }
            defer c.close()
            let (cc, _re_0_1) = (assert_as<&TCPListener>(ln)).syscall_conn()
            err = _re_0_1
            if err != nil {
                t.fatal(err)
            }
            let mutable called = false
            let op = function(_: uintptr) -> boolean {
                called = true
                return true
            }
            err = cc.write(op)
            if err == nil {
                t.error("Write should return an error")
            }
            if called {
                t.error("Write shouldn't call op")
            }
            called = false
            err = cc.read(op)
            if err == nil {
                t.error("Read should return an error")
            }
            if called {
                t.error("Read shouldn't call op")
            }
            let b: [byte; 32] = ([byte; 32])::zero()
            let (n, _re_1_1) = c.read(b[..])
            err = _re_1_1
            if err != nil {
                t.error(err)
                return
            }
            {
                let (_, err) = c.write(b[..<n])
                if err != nil {
                    t.error(err)
                    return
                }
            }
        }
        let mutable ls = new_local_server(t, "tcp")
        defer ls.teardown()
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.fatal(err)
            }
        }
        let (c, mutable err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
        if err != nil {
            t.fatal(err)
        }
        defer c.close()
        let (cc, _re_2_1) = (assert_as<&TCPConn>(c)).syscall_conn()
        err = _re_2_1
        if err != nil {
            t.fatal(err)
        }
        let data = "HELLO-R-U-THERE" as [byte]
        {
            let err = write_raw_conn(cc, data)
            if err != nil {
                t.fatal(err)
            }
        }
        let b: [byte; 32] = ([byte; 32])::zero()
        let (n, _re_3_1) = read_raw_conn(cc, b[..])
        err = _re_3_1
        if err != nil {
            t.fatal(err)
        }
        if bytes::compare(b[..<n], data) != 0 {
            t.fatalf("got %q; want %q", b[..<n], data)
        }
    })
    t.run("Deadline", function(mutable t: &testing::T) {
        when runtime::GOOS is {
            "windows" => {
                t.skipf("not supported on %s", runtime::GOOS)
            }
        }
        let ln = new_local_listener(t, "tcp")
        defer ln.close()
        let (c, mutable err) = dial(ln.addr().network(), ln.addr().string())
        if err != nil {
            t.fatal(err)
        }
        defer c.close()
        let (cc, _re_4_1) = (assert_as<&TCPConn>(c)).syscall_conn()
        err = _re_4_1
        if err != nil {
            t.fatal(err)
        }
        let b: [byte; 1] = ([byte; 1])::zero()
        c.set_deadline(no_deadline)
        {
            let err = c.set_deadline(time::now().add(-1))
            if err != nil {
                t.fatal(err)
            }
        }
        {
            err = write_raw_conn(cc, b[..])
            if err == nil {
                t.fatal("Write should fail")
            }
        }
        {
            let perr = parse_write_error(err)
            if perr != nil {
                t.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.errorf("got %v; want timeout", err)
        }
        {
            (_, err) = read_raw_conn(cc, b[..])
            if err == nil {
                t.fatal("Read should fail")
            }
        }
        {
            let perr = parse_read_error(err)
            if perr != nil {
                t.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.errorf("got %v; want timeout", err)
        }
        c.set_read_deadline(no_deadline)
        {
            let err = c.set_read_deadline(time::now().add(-1))
            if err != nil {
                t.fatal(err)
            }
        }
        {
            (_, err) = read_raw_conn(cc, b[..])
            if err == nil {
                t.fatal("Read should fail")
            }
        }
        {
            let perr = parse_read_error(err)
            if perr != nil {
                t.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.errorf("got %v; want timeout", err)
        }
        c.set_write_deadline(no_deadline)
        {
            let err = c.set_write_deadline(time::now().add(-1))
            if err != nil {
                t.fatal(err)
            }
        }
        {
            err = write_raw_conn(cc, b[..])
            if err == nil {
                t.fatal("Write should fail")
            }
        }
        {
            let perr = parse_write_error(err)
            if perr != nil {
                t.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.errorf("got %v; want timeout", err)
        }
    })
}

export function test_raw_conn_control(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.run("TCP", function(mutable t: &testing::T) {
        let ln = new_local_listener(t, "tcp")
        defer ln.close()
        let (cc1, mutable err) = (assert_as<&TCPListener>(ln)).syscall_conn()
        if err != nil {
            t.fatal(err)
        }
        {
            let err = control_raw_conn(cc1, ln.addr())
            if err != nil {
                t.fatal(err)
            }
        }
        let (c, _re_5_1) = dial(ln.addr().network(), ln.addr().string())
        err = _re_5_1
        if err != nil {
            t.fatal(err)
        }
        defer c.close()
        let (cc2, _re_6_1) = (assert_as<&TCPConn>(c)).syscall_conn()
        err = _re_6_1
        if err != nil {
            t.fatal(err)
        }
        {
            let err = control_raw_conn(cc2, c.local_addr())
            if err != nil {
                t.fatal(err)
            }
        }
        ln.close()
        {
            let err = control_raw_conn(cc1, ln.addr())
            if err == nil {
                t.fatal("Control after Close should fail")
            }
        }
        c.close()
        {
            let err = control_raw_conn(cc2, c.local_addr())
            if err == nil {
                t.fatal("Control after Close should fail")
            }
        }
    })
}

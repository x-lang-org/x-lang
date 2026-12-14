// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements API tests across platforms and will never have a build
// tag.

// Translated from go1.27.5 src/net/protoconn_test.go
module net

import internal.testenv
import os
import runtime
import testing
import time

export function test_tcp_listener_specific_methods(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let (la, mutable err) = resolve_tcp_addr("tcp4", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ln: &TCPListener = nil
    (ln, err) = listen_tcp("tcp4", la)
    if err != nil {
        t.common.fatal(err)
    }
    defer ln.close()
    ln.addr()
    must_set_deadline(t, ln.set_deadline, 30 * time::NANOSECOND)
    {
        let (c, err) = ln.accept()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.common.fatal(err)
            }
        } else {
            c.close()
        }
    }
    {
        let (mutable c, err) = ln.accept_tcp()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.common.fatal(err)
            }
        } else {
            c.conn.close()
        }
    }
    {
        let (mutable f, err) = ln.file()
        if err != nil {
            cond_fatalf(t, "file+net", "%v", err)
        } else {
            f.close()
        }
    }
}

export function test_tcp_conn_specific_methods(mutable t: &testing::T) {
    let (la, mutable err) = resolve_tcp_addr("tcp4", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ln: &TCPListener = nil
    (ln, err) = listen_tcp("tcp4", la)
    if err != nil {
        t.common.fatal(err)
    }
    let ch = Channel<Error>::new(1)
    let handler = function(mutable ls: &LocalServer, ln: Listener) {
        ls.transponder(ls.listener, ch)
    }
    let mutable ls = (&StreamListener { listener: ln }).new_local_server()
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable ra: &TCPAddr = nil
    (ra, err) = resolve_tcp_addr("tcp4", ls.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &TCPConn = nil
    (c, err) = dial_tcp("tcp4", nil, ra)
    if err != nil {
        t.common.fatal(err)
    }
    defer c.conn.close()
    c.set_keep_alive(false)
    c.set_keep_alive_period(3 * time::SECOND)
    c.set_linger(0)
    c.set_no_delay(false)
    c.conn.local_addr()
    c.conn.remote_addr()
    c.conn.set_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_write_deadline(time::now().add(SOME_TIMEOUT))
    {
        let (_, err) = c.conn.write("TCPCONN TEST" as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let rb = ([byte])::with_length(128)
    {
        let (_, err) = c.conn.read(rb)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for err in ch {
        t.common.error(err)
    }
}

export function test_udp_conn_specific_methods(mutable t: &testing::T) {
    let (la, mutable err) = resolve_udp_addr("udp4", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &UDPConn = nil
    (c, err) = listen_udp("udp4", la)
    if err != nil {
        t.common.fatal(err)
    }
    defer c.conn.close()
    c.conn.local_addr()
    c.conn.remote_addr()
    c.conn.set_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_write_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_read_buffer(2048)
    c.conn.set_write_buffer(2048)
    let wb = "UDPCONN TEST" as [byte]
    let rb = ([byte])::with_length(128)
    {
        let (_, err) = c.write_to_udp(wb, assert_as<&UDPAddr>(c.conn.local_addr()))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, err) = c.read_from_udp(rb)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, err) = c.write_msg_udp(wb, nil, assert_as<&UDPAddr>(c.conn.local_addr()))
        if err != nil {
            cond_fatalf(t, c.conn.local_addr().network(), "%v", err)
        }
    }
    {
        let (_, _, _, _, err) = c.read_msg_udp(rb, nil)
        if err != nil {
            cond_fatalf(t, c.conn.local_addr().network(), "%v", err)
        }
    }
    {
        let (mutable f, err) = c.conn.file()
        if err != nil {
            cond_fatalf(t, "file+net", "%v", err)
        } else {
            f.close()
        }
    }
    defer function() {
        {
            let p = recover()
            if p != nil {
                t.common.fatalf("panicked: %v", p)
            }
        }
    }()
    c.write_to_udp(wb, nil)
    c.write_msg_udp(wb, nil, nil)
}

export function test_ip_conn_specific_methods(mutable t: &testing::T) {
    if not testable_network("ip4") {
        t.common.skip("skipping: ip4 not supported")
    }
    let (la, mutable err) = resolve_ip_addr("ip4", "127.0.0.1")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &IPConn = nil
    (c, err) = listen_ip("ip4:icmp", la)
    if testenv::syscall_is_not_supported(err) {
        t.common.skipf("skipping: %v", err)
    } else if err != nil {
        t.common.fatal(err)
    }
    defer c.conn.close()
    c.conn.local_addr()
    c.conn.remote_addr()
    c.conn.set_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_write_deadline(time::now().add(SOME_TIMEOUT))
    c.conn.set_read_buffer(2048)
    c.conn.set_write_buffer(2048)
    {
        let (mutable f, err) = c.conn.file()
        if err != nil {
            cond_fatalf(t, "file+net", "%v", err)
        } else {
            f.close()
        }
    }
    defer function() {
        {
            let p = recover()
            if p != nil {
                t.common.fatalf("panicked: %v", p)
            }
        }
    }()
    let wb = "IPCONN TEST" as [byte]
    c.write_to_ip(wb, nil)
    c.write_msg_ip(wb, nil, nil)
}

export function test_unix_listener_specific_methods(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.common.skip("unix test")
    }
    let addr = test_unix_addr(t)
    let (la, mutable err) = resolve_unix_addr("unix", addr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable ln: &UnixListener = nil
    (ln, err) = listen_unix("unix", la)
    if err != nil {
        t.common.fatal(err)
    }
    defer ln.close()
    defer os::remove(addr)
    ln.addr()
    must_set_deadline(t, ln.set_deadline, 30 * time::NANOSECOND)
    {
        let (c, err) = ln.accept()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.common.fatal(err)
            }
        } else {
            c.close()
        }
    }
    {
        let (mutable c, err) = ln.accept_unix()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.common.fatal(err)
            }
        } else {
            c.conn.close()
        }
    }
    {
        let (mutable f, err) = ln.file()
        if err != nil {
            cond_fatalf(t, "file+net", "%v", err)
        } else {
            f.close()
        }
    }
}

export function test_unix_conn_specific_methods(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("unixgram test")
    }
    let addr1 = test_unix_addr(t)
    let addr2 = test_unix_addr(t)
    let addr3 = test_unix_addr(t)
    let (a1, mutable err) = resolve_unix_addr("unixgram", addr1)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c1: &UnixConn = nil
    (c1, err) = dial_unix("unixgram", a1, nil)
    if err != nil {
        t.common.fatal(err)
    }
    defer c1.conn.close()
    defer os::remove(addr1)
    c1.conn.local_addr()
    c1.conn.remote_addr()
    c1.conn.set_deadline(time::now().add(SOME_TIMEOUT))
    c1.conn.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c1.conn.set_write_deadline(time::now().add(SOME_TIMEOUT))
    c1.conn.set_read_buffer(2048)
    c1.conn.set_write_buffer(2048)
    let mutable a2: &UnixAddr = nil
    (a2, err) = resolve_unix_addr("unixgram", addr2)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c2: &UnixConn = nil
    (c2, err) = dial_unix("unixgram", a2, nil)
    if err != nil {
        t.common.fatal(err)
    }
    defer c2.conn.close()
    defer os::remove(addr2)
    c2.conn.local_addr()
    c2.conn.remote_addr()
    c2.conn.set_deadline(time::now().add(SOME_TIMEOUT))
    c2.conn.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c2.conn.set_write_deadline(time::now().add(SOME_TIMEOUT))
    c2.conn.set_read_buffer(2048)
    c2.conn.set_write_buffer(2048)
    let mutable a3: &UnixAddr = nil
    (a3, err) = resolve_unix_addr("unixgram", addr3)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c3: &UnixConn = nil
    (c3, err) = listen_unixgram("unixgram", a3)
    if err != nil {
        t.common.fatal(err)
    }
    defer c3.conn.close()
    defer os::remove(addr3)
    c3.conn.local_addr()
    c3.conn.remote_addr()
    c3.conn.set_deadline(time::now().add(SOME_TIMEOUT))
    c3.conn.set_read_deadline(time::now().add(SOME_TIMEOUT))
    c3.conn.set_write_deadline(time::now().add(SOME_TIMEOUT))
    c3.conn.set_read_buffer(2048)
    c3.conn.set_write_buffer(2048)
    let wb = "UNIXCONN TEST" as [byte]
    let rb1 = ([byte])::with_length(128)
    let rb2 = ([byte])::with_length(128)
    let rb3 = ([byte])::with_length(128)
    {
        let (_, _, err) = c1.write_msg_unix(wb, nil, a2)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, _, _, err) = c2.read_msg_unix(rb2, nil)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c2.write_to_unix(wb, a1)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, err) = c1.read_from_unix(rb1)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c3.write_to_unix(wb, a1)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, err) = c1.read_from_unix(rb1)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c2.write_to_unix(wb, a3)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, err) = c3.read_from_unix(rb3)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (mutable f, err) = c1.conn.file()
        if err != nil {
            cond_fatalf(t, "file+net", "%v", err)
        } else {
            f.close()
        }
    }
    defer function() {
        {
            let p = recover()
            if p != nil {
                t.common.fatalf("panicked: %v", p)
            }
        }
    }()
    c1.write_to_unix(wb, nil)
    c1.write_msg_unix(wb, nil, nil)
    c3.write_to_unix(wb, nil)
    c3.write_msg_unix(wb, nil, nil)
}

// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements API tests across platforms and will never have a build
// tag.

// X 0.0.3 — src/net/protoconn_test.x
module net

import internal.testenv
import os
import runtime
import testing
import time

export function test_tcp_listener_specific_methods(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let (la, mutable err) = resolve_tcp_addr("tcp4", "127.0.0.1:0")
    if err != nil {
        t.fatal(err)
    }
    let (mutable ln, _re_0_1) = listen_tcp("tcp4", la)
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    defer ln.close()
    ln.addr()
    must_set_deadline(t, ln.set_deadline, 30 * time::NANOSECOND)
    {
        let (c, err) = ln.accept()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.fatal(err)
            }
        } else {
            c.close()
        }
    }
    {
        let (mutable c, err) = ln.accept_tcp()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.fatal(err)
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
        t.fatal(err)
    }
    let (ln, _re_1_1) = listen_tcp("tcp4", la)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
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
            t.fatal(err)
        }
    }
    let (ra, _re_2_1) = resolve_tcp_addr("tcp4", ls.listener.addr().string())
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    let (mutable c, _re_3_1) = dial_tcp("tcp4", nil, ra)
    err = _re_3_1
    if err != nil {
        t.fatal(err)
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
            t.fatal(err)
        }
    }
    let rb = ([byte])::with_length(128)
    {
        let (_, err) = c.conn.read(rb)
        if err != nil {
            t.fatal(err)
        }
    }
    for err in ch {
        t.error(err)
    }
}

export function test_udp_conn_specific_methods(mutable t: &testing::T) {
    let (la, mutable err) = resolve_udp_addr("udp4", "127.0.0.1:0")
    if err != nil {
        t.fatal(err)
    }
    let (mutable c, _re_4_1) = listen_udp("udp4", la)
    err = _re_4_1
    if err != nil {
        t.fatal(err)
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
            t.fatal(err)
        }
    }
    {
        let (_, _, err) = c.read_from_udp(rb)
        if err != nil {
            t.fatal(err)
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
                t.fatalf("panicked: %v", p)
            }
        }
    }()
    c.write_to_udp(wb, nil)
    c.write_msg_udp(wb, nil, nil)
}

export function test_ip_conn_specific_methods(mutable t: &testing::T) {
    if not testable_network("ip4") {
        t.skip("skipping: ip4 not supported")
    }
    let (la, mutable err) = resolve_ip_addr("ip4", "127.0.0.1")
    if err != nil {
        t.fatal(err)
    }
    let (mutable c, _re_5_1) = listen_ip("ip4:icmp", la)
    err = _re_5_1
    if testenv::syscall_is_not_supported(err) {
        t.skipf("skipping: %v", err)
    } else if err != nil {
        t.fatal(err)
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
                t.fatalf("panicked: %v", p)
            }
        }
    }()
    let wb = "IPCONN TEST" as [byte]
    c.write_to_ip(wb, nil)
    c.write_msg_ip(wb, nil, nil)
}

export function test_unix_listener_specific_methods(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.skip("unix test")
    }
    let addr = test_unix_addr(t)
    let (la, mutable err) = resolve_unix_addr("unix", addr)
    if err != nil {
        t.fatal(err)
    }
    let (mutable ln, _re_6_1) = listen_unix("unix", la)
    err = _re_6_1
    if err != nil {
        t.fatal(err)
    }
    defer ln.close()
    defer os::remove(addr)
    ln.addr()
    must_set_deadline(t, ln.set_deadline, 30 * time::NANOSECOND)
    {
        let (c, err) = ln.accept()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.fatal(err)
            }
        } else {
            c.close()
        }
    }
    {
        let (mutable c, err) = ln.accept_unix()
        if err != nil {
            if not (assert_as<ErrorValue>(err)).timeout() {
                t.fatal(err)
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
        t.skip("unixgram test")
    }
    let addr1 = test_unix_addr(t)
    let addr2 = test_unix_addr(t)
    let addr3 = test_unix_addr(t)
    let (a1, mutable err) = resolve_unix_addr("unixgram", addr1)
    if err != nil {
        t.fatal(err)
    }
    let (mutable c1, _re_7_1) = dial_unix("unixgram", a1, nil)
    err = _re_7_1
    if err != nil {
        t.fatal(err)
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
    let (a2, _re_8_1) = resolve_unix_addr("unixgram", addr2)
    err = _re_8_1
    if err != nil {
        t.fatal(err)
    }
    let (mutable c2, _re_9_1) = dial_unix("unixgram", a2, nil)
    err = _re_9_1
    if err != nil {
        t.fatal(err)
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
    let (a3, _re_10_1) = resolve_unix_addr("unixgram", addr3)
    err = _re_10_1
    if err != nil {
        t.fatal(err)
    }
    let (mutable c3, _re_11_1) = listen_unixgram("unixgram", a3)
    err = _re_11_1
    if err != nil {
        t.fatal(err)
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
            t.fatal(err)
        }
    }
    {
        let (_, _, _, _, err) = c2.read_msg_unix(rb2, nil)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = c2.write_to_unix(wb, a1)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, _, err) = c1.read_from_unix(rb1)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = c3.write_to_unix(wb, a1)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, _, err) = c1.read_from_unix(rb1)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = c2.write_to_unix(wb, a3)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, _, err) = c3.read_from_unix(rb3)
        if err != nil {
            t.fatal(err)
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
                t.fatalf("panicked: %v", p)
            }
        }
    }()
    c1.write_to_unix(wb, nil)
    c1.write_msg_unix(wb, nil, nil)
    c3.write_to_unix(wb, nil)
    c3.write_msg_unix(wb, nil, nil)
}

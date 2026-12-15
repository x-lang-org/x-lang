// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.1 — src/net/unixsock_windows_test.x
module net

import internal.syscall.windows
import os
import reflect
import syscall
import testing

export function test_unix_conn_local_windows(mutable t: &testing::T) {
    if not windows::support_unix_socket() {
        t.skip("unix test")
    }
    let handler = function(ls: &LocalServer, ln: Listener) {
    }
    for laddr in (([string]) { "", test_unix_addr(t) }) {
        let taddr = test_unix_addr(t)
        let (ta, mutable err) = resolve_unix_addr("unix", taddr)
        if err != nil {
            t.fatal(err)
        }
        let (mutable ln, _re_0_1) = listen_unix("unix", ta)
        err = _re_0_1
        if err != nil {
            t.fatal(err)
        }
        let mutable ls = (&StreamListener { listener: ln }).new_local_server()
        defer ls.teardown()
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.fatal(err)
            }
        }
        let (la, _re_1_1) = resolve_unix_addr("unix", laddr)
        err = _re_1_1
        if err != nil {
            t.fatal(err)
        }
        let (mutable c, _re_2_1) = dial_unix("unix", la, ta)
        err = _re_2_1
        if err != nil {
            t.fatal(err)
        }
        defer function() {
            c.conn.close()
            if la != nil {
                defer os::remove(laddr)
            }
        }()
        {
            let (_, err) = c.conn.write("UNIXCONN LOCAL AND REMOTE NAME TEST" as [byte])
            if err != nil {
                t.fatal(err)
            }
        }
        if laddr == "" {
            laddr = "@"
        }
        let conn_addrs = ([struct { got: Addr, want: Addr }; 3]) { struct { got: Addr, want: Addr } { got: ln.addr(), want: ta }, struct { got: Addr, want: Addr } { got: c.conn.local_addr(), want: &UnixAddr { name: laddr, net: "unix" } }, struct { got: Addr, want: Addr } { got: c.conn.remote_addr(), want: ta } }
        for ca in conn_addrs {
            if not reflect::deep_equal(ca.got, ca.want) {
                t.fatalf("got %#v, expected %#v", ca.got, ca.want)
            }
        }
    }
}

export function test_unix_abstract_long_name_nul_start(mutable t: &testing::T) {
    if not windows::support_unix_socket() {
        t.skip("unix test")
    }
    let padded_addr = ([byte])::with_length(syscall::RawSockaddrUnix {}.path.length())
    padded_addr.copy_from("\x00abstract_test")
    let (la, mutable err) = resolve_unix_addr("unix", padded_addr as string)
    if err != nil {
        t.fatal(err)
    }
    let (mutable c, _re_3_1) = listen_unix("unix", la)
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    c.close()
}

export function test_mode_socket(mutable t: &testing::T) {
    if not windows::support_unix_socket() {
        t.skip("unix test")
    }
    let addr = test_unix_addr(t)
    let (l, mutable err) = listen("unix", addr)
    if err != nil {
        t.fatal(err)
    }
    defer l.close()
    let (stat, _re_4_1) = os::stat(addr)
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    let mode = stat.mode()
    if mode & os::MODE_SOCKET == 0 {
        t.fatalf("%v should have ModeSocket", mode)
    }
}

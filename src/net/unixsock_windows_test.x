// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/net/unixsock_windows_test.go
module net

import internal.syscall.windows
import os
import reflect
import syscall
import testing

export function test_unix_conn_local_windows(mutable t: &testing::T) {
    if not windows::support_unix_socket() {
        t.common.skip("unix test")
    }
    let handler = function(ls: &LocalServer, ln: Listener) {
    }
    for laddr in ["", test_unix_addr(t)] {
        let taddr = test_unix_addr(t)
        let (ta, mutable err) = resolve_unix_addr("unix", taddr)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable ln: &UnixListener = nil
        (ln, err) = listen_unix("unix", ta)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable ls = (&StreamListener { listener: ln }).new_local_server()
        defer ls.teardown()
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable la: &UnixAddr = nil
        (la, err) = resolve_unix_addr("unix", laddr)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable c: &UnixConn = nil
        (c, err) = dial_unix("unix", la, ta)
        if err != nil {
            t.common.fatal(err)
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
                t.common.fatal(err)
            }
        }
        if laddr == "" {
            laddr = "@"
        }
        let conn_addrs: [struct { got: Addr, want: Addr }; 3] = [struct { got: Addr, want: Addr } { got: ln.addr(), want: ta }, struct { got: Addr, want: Addr } { got: c.conn.local_addr(), want: &UnixAddr { name: laddr, net: "unix" } }, struct { got: Addr, want: Addr } { got: c.conn.remote_addr(), want: ta }]
        for ca in conn_addrs {
            if not reflect::deep_equal(ca.got, ca.want) {
                t.common.fatalf("got %#v, expected %#v", ca.got, ca.want)
            }
        }
    }
}

export function test_unix_abstract_long_name_nul_start(mutable t: &testing::T) {
    if not windows::support_unix_socket() {
        t.common.skip("unix test")
    }
    let padded_addr = ([byte])::with_length(syscall::RawSockaddrUnix {}.path.length())
    padded_addr.copy_from("\x00abstract_test")
    let (la, mutable err) = resolve_unix_addr("unix", padded_addr as string)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &UnixListener = nil
    (c, err) = listen_unix("unix", la)
    if err != nil {
        t.common.fatal(err)
    }
    c.close()
}

export function test_mode_socket(mutable t: &testing::T) {
    if not windows::support_unix_socket() {
        t.common.skip("unix test")
    }
    let addr = test_unix_addr(t)
    let (l, mutable err) = listen("unix", addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer l.close()
    let mutable stat: os::FileInfo = nil
    (stat, err) = os::stat(addr)
    if err != nil {
        t.common.fatal(err)
    }
    let mode = stat.mode()
    if mode & os::MODE_SOCKET == 0 {
        t.common.fatalf("%v should have ModeSocket", mode)
    }
}

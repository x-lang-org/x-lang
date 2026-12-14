// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/net/unixsock_test.go
module net

import bytes
import internal.testenv
import io
import os
import path.filepath
import reflect
import runtime
import syscall
import testing
import time

export function test_read_unixgram_with_unnamed_socket(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("unixgram test")
    }
    when runtime::GOOS is {
        "js" | "wasip1" => {
            t.common.skipf("skipping: syscall.Socket not implemented on %s", runtime::GOOS)
        }
    }
    if runtime::GOOS == "openbsd" {
        testenv::skip_flaky(t, 15157)
    }
    let addr = test_unix_addr(t)
    let (la, mutable err) = resolve_unix_addr("unixgram", addr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &UnixConn = nil
    (c, err) = listen_unixgram("unixgram", la)
    if err != nil {
        t.common.fatal(err)
    }
    defer function() {
        c.conn.close()
        os::remove(addr)
    }()
    let off = Channel<boolean>::new()
    let data: [byte; 5] = [1, 2, 3, 4, 5]
    concurrently { function() {
        defer function() {
            off.send(true)
        }()
        let (s, err) = syscall::socket(syscall::AF_UNIX, syscall::SOCK_DGRAM, 0)
        if err != nil {
            t.common.error(err)
            return
        }
        defer syscall::close(s)
        let rsa = &syscall::SockaddrUnix { name: addr }
        {
            let err = syscall::sendto(s, data[..], 0, rsa)
            if err != nil {
                t.common.error(err)
                return
            }
        }
    }() }
    off.receive()
    let b = ([byte])::with_length(64)
    c.conn.set_read_deadline(time::now().add(100 * time::MILLISECOND))
    let mutable n: integer = 0
    let mutable from: Addr = nil
    (n, from, err) = c.read_from(b)
    if err != nil {
        t.common.fatal(err)
    }
    if from != nil {
        t.common.fatalf("unexpected peer address: %v", from)
    }
    if not bytes::equal(b[..<n], data[..]) {
        t.common.fatalf("got %v; want %v", b[..<n], data[..])
    }
}

export function test_unixgram_zero_byte_payload(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("unixgram test")
    }
    let c1 = new_local_packet_listener(t, "unixgram")
    defer os::remove(c1.local_addr().string())
    defer c1.close()
    let (c2, err) = dial("unixgram", c1.local_addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(c2.local_addr().string())
    defer c2.close()
    for generic_read in [false, true] {
        let (n, mutable err) = c2.write(nil)
        if err != nil {
            t.common.fatal(err)
        }
        if n != 0 {
            t.common.errorf("got %d; want 0", n)
        }
        c1.set_read_deadline(time::now().add(100 * time::MILLISECOND))
        let b: [byte; 1] = ([byte; 1])::zero()
        let mutable peer: Addr = nil
        if generic_read {
            (_, err) = (assert_as<Conn>(c1)).read(b[..])
        } else {
            (_, peer, err) = c1.read_from(b[..])
        }
        when err is {
            nil => {
                if peer != nil {
                    t.common.fatalf("unexpected peer address: %v", peer)
                }
            }
            _ => {
                if not is_deadline_exceeded(err) {
                    t.common.fatal(err)
                }
            }
        }
    }
}

export function test_unixgram_zero_byte_buffer(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("unixgram test")
    }
    let c1 = new_local_packet_listener(t, "unixgram")
    defer os::remove(c1.local_addr().string())
    defer c1.close()
    let (c2, err) = dial("unixgram", c1.local_addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(c2.local_addr().string())
    defer c2.close()
    let b = "UNIXGRAM ZERO BYTE BUFFER TEST" as [byte]
    for generic_read in [false, true] {
        let (n, mutable err) = c2.write(b)
        if err != nil {
            t.common.fatal(err)
        }
        if n != b.length() {
            t.common.errorf("got %d; want %d", n, b.length())
        }
        c1.set_read_deadline(time::now().add(100 * time::MILLISECOND))
        let mutable peer: Addr = nil
        if generic_read {
            (_, err) = (assert_as<Conn>(c1)).read(nil)
        } else {
            (_, peer, err) = c1.read_from(nil)
        }
        when err is {
            nil => {
                if peer != nil {
                    t.common.fatalf("unexpected peer address: %v", peer)
                }
            }
            _ => {
                if not is_deadline_exceeded(err) {
                    t.common.fatal(err)
                }
            }
        }
    }
}

export function test_unixgram_write(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("unixgram test")
    }
    let addr = test_unix_addr(t)
    let (laddr, mutable err) = resolve_unix_addr("unixgram", addr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: PacketConn = nil
    (c, err) = listen_packet("unixgram", addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(addr)
    defer c.close()
    test_unixgram_write_conn(t, laddr)
    test_unixgram_write_packet_conn(t, laddr)
}

function test_unixgram_write_conn(mutable t: &testing::T, mutable raddr: &UnixAddr) {
    let (c, mutable err) = dial("unixgram", raddr.string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let b = "CONNECTED-MODE SOCKET" as [byte]
    {
        let (_, err) = (assert_as<&UnixConn>(c)).write_to_unix(b, raddr)
        if err == nil {
            t.common.fatal("should fail")
        } else if (assert_as<&OpError>(err)).err != err_write_to_connected {
            t.common.fatalf("should fail as ErrWriteToConnected: %v", err)
        }
    }
    {
        (_, err) = (assert_as<&UnixConn>(c)).write_to(b, raddr)
        if err == nil {
            t.common.fatal("should fail")
        } else if (assert_as<&OpError>(err)).err != err_write_to_connected {
            t.common.fatalf("should fail as ErrWriteToConnected: %v", err)
        }
    }
    {
        (_, _, err) = (assert_as<&UnixConn>(c)).write_msg_unix(b, nil, raddr)
        if err == nil {
            t.common.fatal("should fail")
        } else if (assert_as<&OpError>(err)).err != err_write_to_connected {
            t.common.fatalf("should fail as ErrWriteToConnected: %v", err)
        }
    }
    {
        let (_, err) = c.write(b)
        if err != nil {
            t.common.fatal(err)
        }
    }
}

function test_unixgram_write_packet_conn(mutable t: &testing::T, raddr: &UnixAddr) {
    let addr = test_unix_addr(t)
    let (c, err) = listen_packet("unixgram", addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove(addr)
    defer c.close()
    let b = "UNCONNECTED-MODE SOCKET" as [byte]
    {
        let (_, err) = (assert_as<&UnixConn>(c)).write_to_unix(b, raddr)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c.write_to(b, raddr)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, _, err) = (assert_as<&UnixConn>(c)).write_msg_unix(b, nil, raddr)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = (assert_as<&UnixConn>(c)).conn.write(b)
        if err == nil {
            t.common.fatal("should fail")
        }
    }
}

export function test_unix_conn_local_and_remote_names(mutable t: &testing::T) {
    if not testable_network("unix") {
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
        when runtime::GOOS is {
            "android" | "linux" | "windows" => {
                if laddr == "" {
                    laddr = "@"
                }
            }
        }
        let conn_addrs: [struct { got: Addr, want: Addr }; 3] = [struct { got: Addr, want: Addr } { got: ln.addr(), want: ta }, struct { got: Addr, want: Addr } { got: c.conn.local_addr(), want: &UnixAddr { name: laddr, net: "unix" } }, struct { got: Addr, want: Addr } { got: c.conn.remote_addr(), want: ta }]
        for ca in conn_addrs {
            if not reflect::deep_equal(ca.got, ca.want) {
                t.common.fatalf("got %#v, expected %#v", ca.got, ca.want)
            }
        }
    }
}

export function test_unixgram_conn_local_and_remote_names(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("unixgram test")
    }
    for laddr in ["", test_unix_addr(t)] {
        let taddr = test_unix_addr(t)
        let (ta, mutable err) = resolve_unix_addr("unixgram", taddr)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable c1: &UnixConn = nil
        (c1, err) = listen_unixgram("unixgram", ta)
        if err != nil {
            t.common.fatal(err)
        }
        defer function() {
            c1.conn.close()
            os::remove(taddr)
        }()
        let mutable la: &UnixAddr = nil
        if laddr != "" {
            {
                (la, err) = resolve_unix_addr("unixgram", laddr)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
        let mutable c2: &UnixConn = nil
        (c2, err) = dial_unix("unixgram", la, ta)
        if err != nil {
            t.common.fatal(err)
        }
        defer function() {
            c2.conn.close()
            if la != nil {
                defer os::remove(laddr)
            }
        }()
        when runtime::GOOS is {
            "android" | "linux" => {
                if laddr == "" {
                    laddr = "@"
                }
            }
        }
        let conn_addrs: [struct { got: Addr, want: Addr }; 4] = [struct { got: Addr, want: Addr } { got: c1.conn.local_addr(), want: ta }, struct { got: Addr, want: Addr } { got: c1.conn.remote_addr(), want: nil }, struct { got: Addr, want: Addr } { got: c2.conn.local_addr(), want: &UnixAddr { name: laddr, net: "unixgram" } }, struct { got: Addr, want: Addr } { got: c2.conn.remote_addr(), want: ta }]
        for ca in conn_addrs {
            if not reflect::deep_equal(ca.got, ca.want) {
                t.common.fatalf("got %#v; want %#v", ca.got, ca.want)
            }
        }
    }
}

export function test_unix_unlink(mutable t: &testing::T) {
    if not testable_network("unix") {
        t.common.skip("unix test")
    }
    when runtime::GOOS is {
        "js" | "wasip1" => {
            t.common.skipf("skipping: %s does not support Unlink", runtime::GOOS)
        }
    }
    let name = test_unix_addr(t)
    let listen = function(mutable t: &testing::T) -> &UnixListener {
        let (l, err) = listen("unix", name)
        if err != nil {
            t.common.fatal(err)
        }
        return assert_as<&UnixListener>(l)
    }
    let file_listener = function(mutable t: &testing::T, mutable l: &UnixListener) -> (&os::File, Listener) {
        let (f, mutable err) = l.file()
        if err != nil {
            t.common.fatal(err)
        }
        let mutable ln: Listener = nil
        (ln, err) = file_listener(f)
        if err != nil {
            t.common.fatal(err)
        }
        return (f, ln)
    }
    let check_exists = function(mutable t: &testing::T, desc: string) {
        {
            let (_, err) = os::stat(name)
            if err != nil {
                t.common.fatalf("unix socket does not exist %s: %v", desc, err)
            }
        }
    }
    let check_not_exists = function(mutable t: &testing::T, desc: string) {
        {
            let (_, err) = os::stat(name)
            if err == nil {
                t.common.fatalf("unix socket does exist %s: %v", desc, err)
            }
        }
    }
    t.run("Listen", function(t: &testing::T) {
        let mutable l = listen(t)
        check_exists(t, "after Listen")
        l.close()
        check_not_exists(t, "after Listener close")
    })
    t.run("FileListener", function(t: &testing::T) {
        let mutable l = listen(t)
        let (mutable f, l1) = file_listener(t, l)
        check_exists(t, "after FileListener")
        f.close()
        check_exists(t, "after File close")
        l1.close()
        check_exists(t, "after FileListener close")
        l.close()
        check_not_exists(t, "after Listener close")
    })
    t.run("SecondClose", function(mutable t: &testing::T) {
        let mutable l = listen(t)
        check_exists(t, "after Listen")
        l.close()
        check_not_exists(t, "after Listener close")
        {
            let err = os::write_file(name, "hello world" as [byte], 0o666)
            if err != nil {
                t.common.fatalf("cannot recreate socket file: %v", err)
            }
        }
        check_exists(t, "after writing temp file")
        l.close()
        check_exists(t, "after second Listener close")
        os::remove(name)
    })
    t.run("Listen/SetUnlinkOnClose(true)", function(t: &testing::T) {
        let mutable l = listen(t)
        check_exists(t, "after Listen")
        l.set_unlink_on_close(true)
        l.close()
        check_not_exists(t, "after Listener close")
    })
    t.run("Listen/SetUnlinkOnClose(false)", function(t: &testing::T) {
        let mutable l = listen(t)
        check_exists(t, "after Listen")
        l.set_unlink_on_close(false)
        l.close()
        check_exists(t, "after Listener close")
        os::remove(name)
    })
    t.run("FileListener/SetUnlinkOnClose(true)", function(t: &testing::T) {
        let mutable l = listen(t)
        let (mutable f, l1) = file_listener(t, l)
        check_exists(t, "after FileListener")
        (assert_as<&UnixListener>(l1)).set_unlink_on_close(true)
        f.close()
        check_exists(t, "after File close")
        l1.close()
        check_not_exists(t, "after FileListener close")
        l.close()
    })
    t.run("FileListener/SetUnlinkOnClose(false)", function(t: &testing::T) {
        let mutable l = listen(t)
        let (mutable f, l1) = file_listener(t, l)
        check_exists(t, "after FileListener")
        (assert_as<&UnixListener>(l1)).set_unlink_on_close(false)
        f.close()
        check_exists(t, "after File close")
        l1.close()
        check_exists(t, "after FileListener close")
        l.close()
    })
}

// Ensure UnixConn read methods return io.EOF directly instead of wrapping it
// in net.OpError, per the io.Reader contract. See issue #78137.
export function test_unix_conn_read_eof(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.common.skip("unix sockets not reliable on windows")
    }
    if not testable_network("unix") {
        t.common.skip("unix test")
    }
    let dir = t.common.temp_dir()
    let addr = &UnixAddr { name: filepath::join(dir, "sock"), net: "unix" }
    let listen = function(mutable t: &testing::T) -> &UnixListener {
        let (ln, err) = listen_unix("unix", addr)
        if err != nil {
            t.common.fatal(err)
        }
        return ln
    }
    let start_server = function(mutable t: &testing::T, mutable ln: &UnixListener) {
        concurrently { function() {
            let (mutable srv, err) = ln.accept_unix()
            if err != nil {
                t.common.error(err)
                return
            }
            srv.conn.close()
        }() }
    }
    let dial = function(mutable t: &testing::T) -> &UnixConn {
        let (cl, err) = dial_unix("unix", nil, addr)
        if err != nil {
            t.common.fatal(err)
        }
        return cl
    }
    t.run("ReadMsgUnix", function(mutable t: &testing::T) {
        let mutable ln = listen(t)
        defer ln.close()
        start_server(t, ln)
        let mutable cl = dial(t)
        defer cl.conn.close()
        let (_, _, _, _, err) = cl.read_msg_unix(([byte])::with_length(1), nil)
        if err != io::eof {
            t.common.fatalf("ReadMsgUnix returned %v, want io.EOF", err)
        }
    })
    t.run("ReadFromUnix", function(mutable t: &testing::T) {
        let mutable ln = listen(t)
        defer ln.close()
        start_server(t, ln)
        let mutable cl = dial(t)
        defer cl.conn.close()
        let buf = ([byte])::with_length(1)
        let (_, _, err) = cl.read_from_unix(buf)
        if err != io::eof {
            t.common.fatalf("ReadFromUnix returned %v, want io.EOF", err)
        }
    })
    t.run("ReadFrom", function(mutable t: &testing::T) {
        let mutable ln = listen(t)
        defer ln.close()
        start_server(t, ln)
        let mutable cl = dial(t)
        defer cl.conn.close()
        let buf = ([byte])::with_length(1)
        let (_, _, err) = cl.read_from(buf)
        if err != io::eof {
            t.common.fatalf("ReadFrom returned %v, want io.EOF", err)
        }
    })
}

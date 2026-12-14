// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/unixsock_linux_test.go
module net

import bytes
import reflect
import syscall
import testing
import time

export function test_unixgram_autobind(mutable t: &testing::T) {
    let laddr = &UnixAddr { name: "", net: "unixgram" }
    let (mutable c1, mutable err) = listen_unixgram("unixgram", laddr)
    if err != nil {
        t.common.fatal(err)
    }
    defer c1.conn.close()
    let auto_addr = assert_as<&UnixAddr>(c1.conn.local_addr())
    if auto_addr.name.length() <= 1 {
        t.common.fatalf("invalid autobind address: %v", auto_addr)
    }
    if auto_addr.name[0] != '@' {
        t.common.fatalf("invalid autobind address: %v", auto_addr)
    }
    let mutable c2: &UnixConn = nil
    (c2, err) = dial_unix("unixgram", nil, auto_addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer c2.conn.close()
    if not reflect::deep_equal(c1.conn.local_addr(), c2.conn.remote_addr()) {
        t.common.fatalf("expected autobind address %v, got %v", c1.conn.local_addr(), c2.conn.remote_addr())
    }
}

export function test_unix_autobind_close(mutable t: &testing::T) {
    let laddr = &UnixAddr { name: "", net: "unix" }
    let (mutable ln, err) = listen_unix("unix", laddr)
    if err != nil {
        t.common.fatal(err)
    }
    ln.close()
}

export function test_unix_abstract_long_name_nul_start(mutable t: &testing::T) {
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

export function test_unixgram_linux_abstract_long_name(mutable t: &testing::T) {
    if not testable_network("unixgram") {
        t.common.skip("abstract unix socket long name test")
    }
    let rsu = syscall::RawSockaddrUnix {}
    let addr_bytes = ([byte])::with_length(rsu.path.length())
    addr_bytes.copy_from("@abstract_test")
    let addr = addr_bytes as string
    let (la, mutable err) = resolve_unix_addr("unixgram", addr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &UnixConn = nil
    (c, err) = listen_unixgram("unixgram", la)
    if err != nil {
        t.common.fatal(err)
    }
    defer c.conn.close()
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

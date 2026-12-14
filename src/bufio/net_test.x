// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/bufio/net_test.go
module bufio_test

import bufio
import io
import net
import path.filepath
import strings
import sync
import testing

// test_copy_unixpacket tests that we can use bufio when copying
// across a unixpacket socket. This used to fail due to an unnecessary
// empty Write call that was interpreted as an EOF.
export function test_copy_unixpacket(mutable t: &testing::T) {
    let tmp_dir = t.common.temp_dir()
    let socket = filepath::join(tmp_dir, "unixsock")
    let addr = &net::UnixAddr { name: socket, net: "unixpacket" }
    let (mutable server, mutable err) = net::listen_unix("unixpacket", addr)
    if err != nil {
        t.common.skipf("skipping test because opening a unixpacket socket failed: %v", err)
    }
    let ch = Channel<integer>::new(1)
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let mutable tot = 0
        defer function() {
            ch.send(tot)
        }()
        let (server_conn, err) = server.accept()
        if err != nil {
            t.common.error(err)
            return
        }
        let buf = ([byte])::with_length(1024)
        loop {
            let (n, err) = server_conn.read(buf)
            tot += n
            if err == io::eof {
                return
            }
            if err != nil {
                t.common.error(err)
                return
            }
        }
    }() }
    let mutable client_conn: &net::UnixConn = nil
    (client_conn, err) = net::dial_unix("unixpacket", nil, addr)
    if err != nil {
        t.common.fatal(err)
    }
    defer wg.wait()
    defer client_conn.conn.close()
    const DATA = "data"
    let r = bufio::new_reader(strings::new_reader(DATA))
    let mutable n: int64 = 0
    (n, err) = io::copy(client_conn, r)
    if err != nil {
        t.common.fatal(err)
    }
    if n != DATA.length() as int64 {
        t.common.errorf("io.Copy returned %d, want %d", n, DATA.length())
    }
    client_conn.conn.close()
    let tot = ch.receive()
    if tot != DATA.length() {
        t.common.errorf("server read %d, want %d", tot, DATA.length())
    }
}

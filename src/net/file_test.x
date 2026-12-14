// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/file_test.go
module net

import os
import reflect
import runtime
import sync
import testing

let file_conn_tests: [struct { network: string }] = [struct { network: string } { network: "tcp" }, struct { network: string } { network: "udp" }, struct { network: string } { network: "unix" }, struct { network: string } { network: "unixpacket" }]

export function test_file_conn(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for tt in file_conn_tests {
        t.run(tt.network, function(mutable t: &testing::T) {
            if not testable_network(tt.network) {
                t.common.skipf("skipping %s test", tt.network)
            }
            let mutable network: string = ""
            let mutable address: string = ""
            when tt.network is {
                "udp" => {
                    let c = new_local_packet_listener(t, tt.network)
                    defer c.close()
                    network = c.local_addr().network()
                    address = c.local_addr().string()
                }
                _ => {
                    let handler = function(ls: &LocalServer, ln: Listener) {
                        let (c, err) = ln.accept()
                        if err != nil {
                            return
                        }
                        defer c.close()
                        let b: [byte; 1] = ([byte; 1])::zero()
                        c.read(b[..])
                    }
                    let mutable ls = new_local_server(t, tt.network)
                    defer ls.teardown()
                    {
                        let err = ls.buildup(handler)
                        if err != nil {
                            t.common.fatal(err)
                        }
                    }
                    network = ls.listener.addr().network()
                    address = ls.listener.addr().string()
                }
            }
            let (c1, mutable err) = dial(network, address)
            if err != nil {
                {
                    let perr = parse_dial_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let addr = c1.local_addr()
            let mutable f: &os::File = nil
            when c1 is {
                &TCPConn as c1 => {
                    (f, err) = c1.conn.file()
                }
                &UDPConn as c1 => {
                    (f, err) = c1.conn.file()
                }
                &UnixConn as c1 => {
                    (f, err) = c1.conn.file()
                }
            }
            {
                let err = c1.close()
                if err != nil {
                    {
                        let perr = parse_close_error(err, false)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.error(err)
                }
            }
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let mutable c2: Conn = nil
            (c2, err) = file_conn(f)
            {
                let err = f.close()
                if err != nil {
                    t.common.error(err)
                }
            }
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            defer c2.close()
            {
                let (_, err) = c2.write("FILECONN TEST" as [byte])
                if err != nil {
                    {
                        let perr = parse_write_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
            }
            if not reflect::deep_equal(c2.local_addr(), addr) {
                t.common.fatalf("got %#v; want %#v", c2.local_addr(), addr)
            }
        })
    }
}

let file_listener_tests: [struct { network: string }] = [struct { network: string } { network: "tcp" }, struct { network: string } { network: "unix" }, struct { network: string } { network: "unixpacket" }]

export function test_file_listener(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for tt in file_listener_tests {
        t.run(tt.network, function(mutable t: &testing::T) {
            if not testable_network(tt.network) {
                t.common.skipf("skipping %s test", tt.network)
            }
            let ln1 = new_local_listener(t, tt.network)
            when tt.network is {
                "unix" | "unixpacket" => {
                    defer os::remove(ln1.addr().string())
                }
            }
            let addr = ln1.addr()
            let mutable f: &os::File = nil
            let mutable err: Error = nil
            when ln1 is {
                &TCPListener as ln1 => {
                    (f, err) = ln1.file()
                }
                &UnixListener as ln1 => {
                    (f, err) = ln1.file()
                }
            }
            when tt.network is {
                "unix" | "unixpacket" => {
                    defer ln1.close()
                }
                _ => {
                    {
                        let err = ln1.close()
                        if err != nil {
                            t.common.error(err)
                        }
                    }
                }
            }
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let mutable ln2: Listener = nil
            (ln2, err) = file_listener(f)
            {
                let err = f.close()
                if err != nil {
                    t.common.error(err)
                }
            }
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            defer ln2.close()
            let mutable wg = sync::WaitGroup {}
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let (c, err) = dial(ln2.addr().network(), ln2.addr().string())
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.error(err)
                    return
                }
                c.close()
            }() }
            let mutable c: Conn = nil
            (c, err) = ln2.accept()
            if err != nil {
                {
                    let perr = parse_accept_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            c.close()
            wg.wait()
            if not reflect::deep_equal(ln2.addr(), addr) {
                t.common.fatalf("got %#v; want %#v", ln2.addr(), addr)
            }
        })
    }
}

let file_packet_conn_tests: [struct { network: string }] = [struct { network: string } { network: "udp" }, struct { network: string } { network: "unixgram" }]

export function test_file_packet_conn(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for tt in file_packet_conn_tests {
        t.run(tt.network, function(mutable t: &testing::T) {
            if not testable_network(tt.network) {
                t.common.skipf("skipping %s test", tt.network)
            }
            let c1 = new_local_packet_listener(t, tt.network)
            when tt.network is {
                "unixgram" => {
                    defer os::remove(c1.local_addr().string())
                }
            }
            let addr = c1.local_addr()
            let mutable f: &os::File = nil
            let mutable err: Error = nil
            when c1 is {
                &UDPConn as c1 => {
                    (f, err) = c1.conn.file()
                }
                &UnixConn as c1 => {
                    (f, err) = c1.conn.file()
                }
            }
            {
                let err = c1.close()
                if err != nil {
                    {
                        let perr = parse_close_error(err, false)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.error(err)
                }
            }
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let mutable c2: PacketConn = nil
            (c2, err) = file_packet_conn(f)
            {
                let err = f.close()
                if err != nil {
                    t.common.error(err)
                }
            }
            if err != nil {
                {
                    let perr = parse_common_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            defer c2.close()
            {
                let (_, err) = c2.write_to("FILEPACKETCONN TEST" as [byte], addr)
                if err != nil {
                    {
                        let perr = parse_write_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
            }
            if not reflect::deep_equal(c2.local_addr(), addr) {
                t.common.fatalf("got %#v; want %#v", c2.local_addr(), addr)
            }
        })
    }
}

// Issue 24483.
export function test_file_close_race(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not testable_network("tcp") {
        t.common.skip("tcp not supported")
    }
    let handler = function(ls: &LocalServer, ln: Listener) {
        let (c, err) = ln.accept()
        if err != nil {
            return
        }
        defer c.close()
        let b: [byte; 1] = ([byte; 1])::zero()
        c.read(b[..])
    }
    let mutable ls = new_local_server(t, "tcp")
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const TRIES = 100
    {
        let mutable i = 0
        while i < TRIES {
            let (c1, err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            let mutable tc = assert_as<&TCPConn>(c1)
            let mutable wg = sync::WaitGroup {}
            wg.add(2)
            concurrently { function() {
                defer wg.done()
                let (mutable f, err) = tc.conn.file()
                if err == nil {
                    f.close()
                }
            }() }
            concurrently { function() {
                defer wg.done()
                c1.close()
            }() }
            wg.wait()
            i += 1
        }
    }
}

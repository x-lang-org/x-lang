// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/server_test.go
module net

import fmt
import os
import testing

let tcp_server_tests: [struct { snet: string, saddr: string, tnet: string, taddr: string }] = [struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: ":0",
    tnet: "tcp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "0.0.0.0:0",
    tnet: "tcp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "tcp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::]:0",
    tnet: "tcp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: ":0",
    tnet: "tcp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "0.0.0.0:0",
    tnet: "tcp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "tcp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::]:0",
    tnet: "tcp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: ":0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "0.0.0.0:0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::]:0",
    tnet: "tcp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: ":0",
    tnet: "tcp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "0.0.0.0:0",
    tnet: "tcp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "tcp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::]:0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "127.0.0.1:0",
    tnet: "tcp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::ffff:127.0.0.1]:0",
    tnet: "tcp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp",
    saddr: "[::1]:0",
    tnet: "tcp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp4",
    saddr: ":0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp4",
    saddr: "0.0.0.0:0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp4",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp4",
    saddr: "127.0.0.1:0",
    tnet: "tcp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp6",
    saddr: ":0",
    tnet: "tcp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp6",
    saddr: "[::]:0",
    tnet: "tcp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string } {
    snet: "tcp6",
    saddr: "[::1]:0",
    tnet: "tcp6",
    taddr: "::1",
}]

// test_tcp_server tests concurrent accept-read-write servers.
export function test_tcp_server(mutable t: &testing::T) {
    const N = 3
    for (i, tt) in tcp_server_tests {
        t.run(tt.snet + " " + tt.saddr + "<-" + tt.taddr, function(mutable t: &testing::T) {
            if not testable_listen_args(tt.snet, tt.saddr, tt.taddr) {
                t.common.skip("not testable")
            }
            let (ln, err) = listen(tt.snet, tt.saddr)
            if err != nil {
                {
                    let perr = parse_dial_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let mutable lss: [&LocalServer] = nil
            let mutable tpchs: [Channel<Error>] = nil
            defer function() {
                for ls in lss {
                    ls.teardown()
                }
            }()
            {
                let mutable i = 0
                while i < N {
                    let ls = (&StreamListener { listener: ln }).new_local_server()
                    lss = lss.appending(ls)
                    tpchs = tpchs.appending(Channel<Error>::new(1))
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < N {
                    let ch = tpchs[i]
                    let handler = function(mutable ls: &LocalServer, ln: Listener) {
                        ls.transponder(ln, ch)
                    }
                    {
                        let err = lss[i].buildup(handler)
                        if err != nil {
                            t.common.fatal(err)
                        }
                    }
                    i += 1
                }
            }
            let mutable trchs: [Channel<Error>] = nil
            {
                let mutable i = 0
                while i < N {
                    let (_, port, mutable err) = split_host_port(lss[i].listener.addr().string())
                    if err != nil {
                        t.common.fatal(err)
                    }
                    let mutable d = Dialer { timeout: SOME_TIMEOUT }
                    let mutable c: Conn = nil
                    (c, err) = d.dial(tt.tnet, join_host_port(tt.taddr, port))
                    if err != nil {
                        {
                            let perr = parse_dial_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        t.common.fatal(err)
                    }
                    defer c.close()
                    trchs = trchs.appending(Channel<Error>::new(1))
                    concurrently { transceiver(c, "TCP SERVER TEST" as [byte], trchs[i]) }
                    i += 1
                }
            }
            for ch in trchs {
                for err in ch {
                    t.common.errorf("#%d: %v", i, err)
                }
            }
            for ch in tpchs {
                for err in ch {
                    t.common.errorf("#%d: %v", i, err)
                }
            }
        })
    }
}

// test_unix_and_unixpacket_server tests concurrent accept-read-write
// servers
export function test_unix_and_unixpacket_server(mutable t: &testing::T) {
    let unix_and_unixpacket_server_tests: [struct { network: string, address: string }] = [struct { network: string, address: string } { network: "unix", address: test_unix_addr(t) }, struct { network: string, address: string } { network: "unix", address: "@nettest/go/unix" }, struct { network: string, address: string } { network: "unixpacket", address: test_unix_addr(t) }, struct { network: string, address: string } { network: "unixpacket", address: "@nettest/go/unixpacket" }]
    const N = 3
    for (i, tt) in unix_and_unixpacket_server_tests {
        if not testable_listen_args(tt.network, tt.address, "") {
            t.common.logf("skipping %s test", tt.network + " " + tt.address)
            continue
        }
        let (ln, err) = listen(tt.network, tt.address)
        if err != nil {
            {
                let perr = parse_dial_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            t.common.fatal(err)
        }
        let mutable lss: [&LocalServer] = nil
        let mutable tpchs: [Channel<Error>] = nil
        defer function() {
            for ls in lss {
                ls.teardown()
            }
        }()
        {
            let mutable i = 0
            while i < N {
                let ls = (&StreamListener { listener: ln }).new_local_server()
                lss = lss.appending(ls)
                tpchs = tpchs.appending(Channel<Error>::new(1))
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < N {
                let ch = tpchs[i]
                let handler = function(mutable ls: &LocalServer, ln: Listener) {
                    ls.transponder(ln, ch)
                }
                {
                    let err = lss[i].buildup(handler)
                    if err != nil {
                        t.common.fatal(err)
                    }
                }
                i += 1
            }
        }
        let mutable trchs: [Channel<Error>] = nil
        {
            let mutable i = 0
            while i < N {
                let mutable d = Dialer { timeout: SOME_TIMEOUT }
                let (c, err) = d.dial(lss[i].listener.addr().network(), lss[i].listener.addr().string())
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
                {
                    let addr = c.local_addr()
                    if addr != nil {
                        t.common.logf("connected %s->%s", addr, lss[i].listener.addr())
                    }
                }
                defer c.close()
                trchs = trchs.appending(Channel<Error>::new(1))
                concurrently { transceiver(c, "UNIX AND UNIXPACKET SERVER TEST" as [byte], trchs[i]) }
                i += 1
            }
        }
        for ch in trchs {
            for err in ch {
                t.common.errorf("#%d: %v", i, err)
            }
        }
        for ch in tpchs {
            for err in ch {
                t.common.errorf("#%d: %v", i, err)
            }
        }
    }
}

let udp_server_tests: [struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean }] = [struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: ":0",
    tnet: "udp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "0.0.0.0:0",
    tnet: "udp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "udp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::]:0",
    tnet: "udp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: ":0",
    tnet: "udp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "0.0.0.0:0",
    tnet: "udp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "udp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::]:0",
    tnet: "udp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: ":0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "0.0.0.0:0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::]:0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: ":0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "0.0.0.0:0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::]:0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "127.0.0.1:0",
    tnet: "udp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::ffff:127.0.0.1]:0",
    tnet: "udp",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::1]:0",
    tnet: "udp",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp4",
    saddr: ":0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp4",
    saddr: "0.0.0.0:0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp4",
    saddr: "[::ffff:0.0.0.0]:0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp4",
    saddr: "127.0.0.1:0",
    tnet: "udp4",
    taddr: "127.0.0.1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp6",
    saddr: ":0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp6",
    saddr: "[::]:0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp6",
    saddr: "[::1]:0",
    tnet: "udp6",
    taddr: "::1",
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "127.0.0.1:0",
    tnet: "udp",
    taddr: "127.0.0.1",
    dial: true,
}, struct { snet: string, saddr: string, tnet: string, taddr: string, dial: boolean } {
    snet: "udp",
    saddr: "[::1]:0",
    tnet: "udp",
    taddr: "::1",
    dial: true,
}]

export function test_udp_server(mutable t: &testing::T) {
    for (i, tt) in udp_server_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            if not testable_listen_args(tt.snet, tt.saddr, tt.taddr) {
                t.common.skipf("skipping %s %s<-%s test", tt.snet, tt.saddr, tt.taddr)
            }
            t.common.logf("%s %s<-%s", tt.snet, tt.saddr, tt.taddr)
            let (c1, mutable err) = listen_packet(tt.snet, tt.saddr)
            if err != nil {
                {
                    let perr = parse_dial_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let mutable ls = (&PacketListener { packet_conn: c1 }).new_local_server()
            defer ls.teardown()
            let mutable tpch = Channel<Error>::new(1)
            let handler = function(ls: &LocalPacketServer, c: PacketConn) {
                packet_transponder(c, tpch)
            }
            {
                let err = ls.buildup(handler)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable trch = Channel<Error>::new(1)
            let mutable port: string = ""
            (_, port, err) = split_host_port(ls.packet_conn.local_addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            if tt.dial {
                let mutable d = Dialer { timeout: SOME_TIMEOUT }
                let (c2, err) = d.dial(tt.tnet, join_host_port(tt.taddr, port))
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
                defer c2.close()
                concurrently { transceiver(c2, "UDP SERVER TEST" as [byte], trch) }
            } else {
                let (c2, mutable err) = listen_packet(tt.tnet, join_host_port(tt.taddr, "0"))
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
                defer c2.close()
                let mutable dst: &UDPAddr = nil
                (dst, err) = resolve_udp_addr(tt.tnet, join_host_port(tt.taddr, port))
                if err != nil {
                    t.common.fatal(err)
                }
                concurrently { packet_transceiver(c2, "UDP SERVER TEST" as [byte], dst, trch) }
            }
            while trch != nil or tpch != nil {
                wait race {
                    let (err, ok) = trch.receive() => {
                        if not ok {
                            trch = nil
                        }
                        if err != nil {
                            t.common.errorf("client: %v", err)
                        }
                    }
                    let (err, ok) = tpch.receive() => {
                        if not ok {
                            tpch = nil
                        }
                        if err != nil {
                            t.common.errorf("server: %v", err)
                        }
                    }
                }
            }
        })
    }
}

export function test_unixgram_server(mutable t: &testing::T) {
    let unixgram_server_tests: [struct { saddr: string, caddr: string, dial: boolean }] = [struct { saddr: string, caddr: string, dial: boolean } { saddr: test_unix_addr(t), caddr: test_unix_addr(t) }, struct { saddr: string, caddr: string, dial: boolean } { saddr: test_unix_addr(t), caddr: test_unix_addr(t), dial: true }, struct { saddr: string, caddr: string, dial: boolean } { saddr: "@nettest/go/unixgram/server", caddr: "@nettest/go/unixgram/client" }]
    for (i, tt) in unixgram_server_tests {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            if not testable_listen_args("unixgram", tt.saddr, "") {
                t.common.skipf("skipping unixgram %s<-%s test", tt.saddr, tt.caddr)
            }
            t.common.logf("unixgram %s<-%s", tt.saddr, tt.caddr)
            let (c1, err) = listen_packet("unixgram", tt.saddr)
            if err != nil {
                {
                    let perr = parse_dial_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let mutable ls = (&PacketListener { packet_conn: c1 }).new_local_server()
            defer ls.teardown()
            let mutable tpch = Channel<Error>::new(1)
            let handler = function(ls: &LocalPacketServer, c: PacketConn) {
                packet_transponder(c, tpch)
            }
            {
                let err = ls.buildup(handler)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let mutable trch = Channel<Error>::new(1)
            if tt.dial {
                let mutable d = Dialer { timeout: SOME_TIMEOUT, local_addr: &UnixAddr { net: "unixgram", name: tt.caddr } }
                let (c2, err) = d.dial("unixgram", ls.packet_conn.local_addr().string())
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
                defer os::remove(c2.local_addr().string())
                defer c2.close()
                concurrently { transceiver(c2, c2.local_addr().string() as [byte], trch) }
            } else {
                let (c2, err) = listen_packet("unixgram", tt.caddr)
                if err != nil {
                    {
                        let perr = parse_dial_error(err)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
                defer os::remove(c2.local_addr().string())
                defer c2.close()
                concurrently { packet_transceiver(c2, "UNIXGRAM SERVER TEST" as [byte], ls.packet_conn.local_addr(), trch) }
            }
            while trch != nil or tpch != nil {
                wait race {
                    let (err, ok) = trch.receive() => {
                        if not ok {
                            trch = nil
                        }
                        if err != nil {
                            t.common.errorf("client: %v", err)
                        }
                    }
                    let (err, ok) = tpch.receive() => {
                        if not ok {
                            tpch = nil
                        }
                        if err != nil {
                            t.common.errorf("server: %v", err)
                        }
                    }
                }
            }
        })
    }
}

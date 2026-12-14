// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/tcpsock_test.go
module net

import context
import errors
import fmt
import internal.testenv
import io
import os
import reflect
import runtime
import sync
import testing
import time

export function benchmark_tcp4_one_shot(b: &testing::B) {
    benchmark_tcp(b, false, false, "127.0.0.1:0")
}

export function benchmark_tcp4_one_shot_timeout(b: &testing::B) {
    benchmark_tcp(b, false, true, "127.0.0.1:0")
}

export function benchmark_tcp4_persistent(b: &testing::B) {
    benchmark_tcp(b, true, false, "127.0.0.1:0")
}

export function benchmark_tcp4_persistent_timeout(b: &testing::B) {
    benchmark_tcp(b, true, true, "127.0.0.1:0")
}

export function benchmark_tcp6_one_shot(mutable b: &testing::B) {
    if not supports_i_pv6() {
        b.common.skip("ipv6 is not supported")
    }
    benchmark_tcp(b, false, false, "[::1]:0")
}

export function benchmark_tcp6_one_shot_timeout(mutable b: &testing::B) {
    if not supports_i_pv6() {
        b.common.skip("ipv6 is not supported")
    }
    benchmark_tcp(b, false, true, "[::1]:0")
}

export function benchmark_tcp6_persistent(mutable b: &testing::B) {
    if not supports_i_pv6() {
        b.common.skip("ipv6 is not supported")
    }
    benchmark_tcp(b, true, false, "[::1]:0")
}

export function benchmark_tcp6_persistent_timeout(mutable b: &testing::B) {
    if not supports_i_pv6() {
        b.common.skip("ipv6 is not supported")
    }
    benchmark_tcp(b, true, true, "[::1]:0")
}

function benchmark_tcp(mutable b: &testing::B, persistent: boolean, timeout: boolean, laddr: string) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    const MSG_LEN = 512
    let mutable conns = b.n
    let num_concurrent = runtime::gomaxprocs(-1) * 2
    let mutable msgs = 1
    if persistent {
        conns = num_concurrent
        msgs = b.n / conns
        if msgs == 0 {
            msgs = 1
        }
        if conns > b.n {
            conns = b.n
        }
    }
    let send_msg = function(c: Conn, buf: [byte]) -> boolean {
        let (n, err) = c.write(buf)
        if n != buf.length() or err != nil {
            b.common.log(err)
            return false
        }
        return true
    }
    let recv_msg = function(c: Conn, buf: [byte]) -> boolean {
        {
            let mutable read = 0
            while read != buf.length() {
                let (n, err) = c.read(buf)
                read += n
                if err != nil {
                    b.common.log(err)
                    return false
                }
            }
        }
        return true
    }
    let (ln, err) = listen("tcp", laddr)
    if err != nil {
        b.common.fatal(err)
    }
    defer ln.close()
    let server_sem = Channel<boolean>::new(num_concurrent)
    concurrently { function() {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                break
            }
            server_sem.send(true)
            concurrently { function(c: Conn) {
                defer function() {
                    c.close()
                    server_sem.receive()
                }()
                if timeout {
                    c.set_deadline(time::now().add(time::HOUR))
                }
                let buf: [byte; 512] = ([byte; 512])::zero()
                {
                    let mutable m = 0
                    while m < msgs {
                        if not recv_msg(c, buf[..]) or not send_msg(c, buf[..]) {
                            break
                        }
                        m += 1
                    }
                }
            }(c) }
        }
    }() }
    let client_sem = Channel<boolean>::new(num_concurrent)
    {
        let mutable i = 0
        while i < conns {
            client_sem.send(true)
            concurrently { function() {
                defer function() {
                    client_sem.receive()
                }()
                let (c, err) = dial("tcp", ln.addr().string())
                if err != nil {
                    b.common.log(err)
                    return
                }
                defer c.close()
                if timeout {
                    c.set_deadline(time::now().add(time::HOUR))
                }
                let buf: [byte; 512] = ([byte; 512])::zero()
                {
                    let mutable m = 0
                    while m < msgs {
                        if not send_msg(c, buf[..]) or not recv_msg(c, buf[..]) {
                            break
                        }
                        m += 1
                    }
                }
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < num_concurrent {
            client_sem.send(true)
            server_sem.send(true)
            i += 1
        }
    }
}

export function benchmark_tcp4_concurrent_read_write(b: &testing::B) {
    benchmark_tcp_concurrent_read_write(b, "127.0.0.1:0")
}

export function benchmark_tcp6_concurrent_read_write(mutable b: &testing::B) {
    if not supports_i_pv6() {
        b.common.skip("ipv6 is not supported")
    }
    benchmark_tcp_concurrent_read_write(b, "[::1]:0")
}

function benchmark_tcp_concurrent_read_write(mutable b: &testing::B, laddr: string) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    b.stop_timer()
    let p_1 = runtime::gomaxprocs(0)
    let n = b.n / p_1
    let w_1 = 1000
    let mutable clients = ([Conn])::with_length(p_1)
    let mutable servers = ([Conn])::with_length(p_1)
    let (ln, err) = listen("tcp", laddr)
    if err != nil {
        b.common.fatal(err)
    }
    defer ln.close()
    let done = Channel<boolean>::new()
    concurrently { function() {
        {
            let mutable p = 0
            while p < p_1 {
                let (s, err) = ln.accept()
                if err != nil {
                    b.common.error(err)
                    return
                }
                servers[p] = s
                p += 1
            }
        }
        done.send(true)
    }() }
    {
        let mutable p = 0
        while p < p_1 {
            let (c, err) = dial("tcp", ln.addr().string())
            if err != nil {
                b.common.fatal(err)
            }
            clients[p] = c
            p += 1
        }
    }
    done.receive()
    b.start_timer()
    let mutable wg = sync::WaitGroup {}
    wg.add(4 * p_1)
    {
        let mutable p = 0
        while p < p_1 {
            concurrently { function(c: Conn) {
                defer wg.done()
                let mutable buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n {
                        let mutable v = i as byte
                        {
                            let mutable w = 0
                            while w < w_1 {
                                v *= v
                                w += 1
                            }
                        }
                        buf[0] = v
                        let (_, err) = c.write(buf[..])
                        if err != nil {
                            b.common.error(err)
                            return
                        }
                        i += 1
                    }
                }
            }(clients[p]) }
            let pipe = Channel<byte>::new(128)
            concurrently { function(s: Conn) {
                defer wg.done()
                let buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n {
                        let (_, err) = s.read(buf[..])
                        if err != nil {
                            b.common.error(err)
                            return
                        }
                        pipe.send(buf[0])
                        i += 1
                    }
                }
            }(servers[p]) }
            concurrently { function(s: Conn) {
                defer wg.done()
                let mutable buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n {
                        let mutable v = pipe.receive()
                        {
                            let mutable w = 0
                            while w < w_1 {
                                v *= v
                                w += 1
                            }
                        }
                        buf[0] = v
                        let (_, err) = s.write(buf[..])
                        if err != nil {
                            b.common.error(err)
                            return
                        }
                        i += 1
                    }
                }
                s.close()
            }(servers[p]) }
            concurrently { function(c: Conn) {
                defer wg.done()
                let buf: [byte; 1] = ([byte; 1])::zero()
                {
                    let mutable i = 0
                    while i < n {
                        let (_, err) = c.read(buf[..])
                        if err != nil {
                            b.common.error(err)
                            return
                        }
                        i += 1
                    }
                }
                c.close()
            }(clients[p]) }
            p += 1
        }
    }
    wg.wait()
}

struct ResolveTCPAddrTest {
    network: string,
    lit_addr_or_name: string,
    addr: &TCPAddr,
    err: Error,
}

let mutable resolve_tcp_addr_tests: [ResolveTCPAddrTest] = [ResolveTCPAddrTest {
    network: "tcp",
    lit_addr_or_name: "127.0.0.1:0",
    addr: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 0 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp4",
    lit_addr_or_name: "127.0.0.1:65535",
    addr: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 65535 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp",
    lit_addr_or_name: "[::1]:0",
    addr: &TCPAddr { ip: parse_ip("::1"), port: 0 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp6",
    lit_addr_or_name: "[::1]:65535",
    addr: &TCPAddr { ip: parse_ip("::1"), port: 65535 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp",
    lit_addr_or_name: "[::1%en0]:1",
    addr: &TCPAddr { ip: parse_ip("::1"), port: 1, zone: "en0" },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp6",
    lit_addr_or_name: "[::1%911]:2",
    addr: &TCPAddr { ip: parse_ip("::1"), port: 2, zone: "911" },
    err: nil,
}, ResolveTCPAddrTest {
    network: "",
    lit_addr_or_name: "127.0.0.1:0",
    addr: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 0 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "",
    lit_addr_or_name: "[::1]:0",
    addr: &TCPAddr { ip: parse_ip("::1"), port: 0 },
    err: nil,
}, ResolveTCPAddrTest { network: "tcp", lit_addr_or_name: ":12345", addr: &TCPAddr { port: 12345 }, err: nil }, ResolveTCPAddrTest { network: "http", lit_addr_or_name: "127.0.0.1:0", addr: nil, err: "http" as UnknownNetworkError }, ResolveTCPAddrTest {
    network: "tcp",
    lit_addr_or_name: "127.0.0.1:http",
    addr: &TCPAddr { ip: parse_ip("127.0.0.1"), port: 80 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp",
    lit_addr_or_name: "[::ffff:127.0.0.1]:http",
    addr: &TCPAddr { ip: parse_ip("::ffff:127.0.0.1"), port: 80 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp",
    lit_addr_or_name: "[2001:db8::1]:http",
    addr: &TCPAddr { ip: parse_ip("2001:db8::1"), port: 80 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp4",
    lit_addr_or_name: "127.0.0.1:http",
    addr: &TCPAddr { ip: parse_ip("127.0.0.1"), port: 80 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp4",
    lit_addr_or_name: "[::ffff:127.0.0.1]:http",
    addr: &TCPAddr { ip: parse_ip("127.0.0.1"), port: 80 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp6",
    lit_addr_or_name: "[2001:db8::1]:http",
    addr: &TCPAddr { ip: parse_ip("2001:db8::1"), port: 80 },
    err: nil,
}, ResolveTCPAddrTest {
    network: "tcp4",
    lit_addr_or_name: "[2001:db8::1]:http",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "2001:db8::1" },
}, ResolveTCPAddrTest {
    network: "tcp6",
    lit_addr_or_name: "127.0.0.1:http",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "127.0.0.1" },
}, ResolveTCPAddrTest {
    network: "tcp6",
    lit_addr_or_name: "[::ffff:127.0.0.1]:http",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "::ffff:127.0.0.1" },
}]

export function test_resolve_tcp_addr(mutable t: &testing::T) {
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_localhost
    for tt in resolve_tcp_addr_tests {
        let (mutable addr, err) = resolve_tcp_addr(tt.network, tt.lit_addr_or_name)
        if not reflect::deep_equal(addr, tt.addr) or not reflect::deep_equal(err, tt.err) {
            t.common.errorf("ResolveTCPAddr(%q, %q) = %#v, %v, want %#v, %v", tt.network, tt.lit_addr_or_name, addr, err, tt.addr, tt.err)
            continue
        }
        if err == nil {
            let (addr2, err) = resolve_tcp_addr(addr.network(), addr.string())
            if not reflect::deep_equal(addr2, tt.addr) or err != tt.err {
                t.common.errorf("(%q, %q): ResolveTCPAddr(%q, %q) = %#v, %v, want %#v, %v", tt.network, tt.lit_addr_or_name, addr.network(), addr.string(), addr2, err, tt.addr, tt.err)
            }
        }
    }
}

let tcp_listener_name_tests: [struct { net: string, laddr: &TCPAddr }] = [struct { net: string, laddr: &TCPAddr } { net: "tcp4", laddr: &TCPAddr { ip: i_pv4(127, 0, 0, 1) } }, struct { net: string, laddr: &TCPAddr } { net: "tcp4", laddr: &TCPAddr {} }, struct { net: string, laddr: &TCPAddr } { net: "tcp4", laddr: nil }]

export function test_tcp_listener_name(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    for tt in tcp_listener_name_tests {
        let (mutable ln, err) = listen_tcp(tt.net, tt.laddr)
        if err != nil {
            t.common.fatal(err)
        }
        defer ln.close()
        let la = ln.addr()
        {
            let (a, ok) = try_as<&TCPAddr>(la)
            if not ok or a.port == 0 {
                t.common.fatalf("got %v; expected a proper address with non-zero port number", la)
            }
        }
    }
}

export function test_i_pv6_link_local_unicast_tcp(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    if not supports_i_pv6() {
        t.common.skip("IPv6 is not supported")
    }
    for (i, tt) in ipv6_link_local_unicast_tcp_tests {
        let (ln, mutable err) = listen(tt.network, tt.address)
        if err != nil {
            t.common.log(err)
            continue
        }
        let mutable ls = (&StreamListener { listener: ln }).new_local_server()
        defer ls.teardown()
        let ch = Channel<Error>::new(1)
        let handler = function(mutable ls: &LocalServer, ln: Listener) {
            ls.transponder(ln, ch)
        }
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let (la, ok) = try_as<&TCPAddr>(ln.addr())
            if not ok or (not tt.name_lookup and la.zone == "") {
                t.common.fatalf("got %v; expected a proper address with zone identifier", la)
            }
        }
        let mutable c: Conn = nil
        (c, err) = dial(tt.network, ls.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        {
            let (la, ok) = try_as<&TCPAddr>(c.local_addr())
            if not ok or (not tt.name_lookup and la.zone == "") {
                t.common.fatalf("got %v; expected a proper address with zone identifier", la)
            }
        }
        {
            let (ra, ok) = try_as<&TCPAddr>(c.remote_addr())
            if not ok or (not tt.name_lookup and ra.zone == "") {
                t.common.fatalf("got %v; expected a proper address with zone identifier", ra)
            }
        }
        {
            let (_, err) = c.write("TCP OVER IPV6 LINKLOCAL TEST" as [byte])
            if err != nil {
                t.common.fatal(err)
            }
        }
        let b = ([byte])::with_length(32)
        {
            let (_, err) = c.read(b)
            if err != nil {
                t.common.fatal(err)
            }
        }
        for err in ch {
            t.common.errorf("#%d: %v", i, err)
        }
    }
}

export function test_tcp_concurrent_accept(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let (ln, err) = listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    const N = 10
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                loop {
                    let (c, err) = ln.accept()
                    if err != nil {
                        break
                    }
                    c.close()
                }
                wg.done()
            }() }
            i += 1
        }
    }
    let attempts = 10 * N
    let mutable fails = 0
    let mutable d = &Dialer { timeout: 200 * time::MILLISECOND }
    {
        let mutable i = 0
        while i < attempts {
            let (c, err) = d.dial("tcp", ln.addr().string())
            if err != nil {
                fails += 1
            } else {
                c.close()
            }
            i += 1
        }
    }
    ln.close()
    wg.wait()
    if fails > attempts / 9 {
        t.common.fatalf("too many Dial failed: %v", fails)
    }
    if fails > 0 {
        t.common.logf("# of failed Dials: %v", fails)
    }
}

export function test_tcp_read_write_allocs(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    testenv::skip_if_optimization_off(t)
    let (ln, mutable err) = listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    defer ln.close()
    let mutable server: Conn = nil
    let errc = Channel<Error>::new(1)
    concurrently { function() {
        let mutable err: Error = nil
        (server, err) = ln.accept()
        errc.send(err)
    }() }
    let mutable client: Conn = nil
    (client, err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer client.close()
    {
        let err = errc.receive()
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer server.close()
    let buf: [byte; 128] = ([byte; 128])::zero()
    let mutable allocs = testing::allocs_per_run(1000, function() {
        let (_, mutable err) = server.write(buf[..])
        if err != nil {
            t.common.fatal(err)
        }
        (_, err) = io::read_full(client, buf[..])
        if err != nil {
            t.common.fatal(err)
        }
    })
    if allocs > 0 {
        t.common.errorf("got %v; want 0", allocs)
    }
    let bufwrt: [byte; 128] = ([byte; 128])::zero()
    let ch = Channel<boolean>::new()
    defer ch.close()
    concurrently { function() {
        while ch.receive() {
            let (_, err) = server.write(bufwrt[..])
            errc.send(err)
        }
    }() }
    allocs = testing::allocs_per_run(1000, function() {
        ch.send(true)
        {
            (_, err) = io::read_full(client, buf[..])
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = errc.receive()
            if err != nil {
                t.common.fatal(err)
            }
        }
    })
    if allocs > 0 {
        t.common.errorf("got %v; want 0", allocs)
    }
}

export function test_tcp_stress(mutable t: &testing::T) {
    const CONNS = 2
    const MSG_LEN = 512
    let mutable msgs = 1e4 as integer
    if testing::short() {
        msgs = 1e2
    }
    let send_msg = function(c: Conn, buf: [byte]) -> boolean {
        let (n, err) = c.write(buf)
        if n != buf.length() or err != nil {
            t.common.log(err)
            return false
        }
        return true
    }
    let recv_msg = function(c: Conn, buf: [byte]) -> boolean {
        {
            let mutable read = 0
            while read != buf.length() {
                let (n, err) = c.read(buf)
                read += n
                if err != nil {
                    t.common.log(err)
                    return false
                }
            }
        }
        return true
    }
    let (ln, err) = listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    let done = Channel<boolean>::new()
    concurrently { function() {
        defer function() {
            done.send(true)
        }()
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                break
            }
            concurrently { function(c: Conn) {
                defer c.close()
                let buf: [byte; 512] = ([byte; 512])::zero()
                {
                    let mutable m = 0
                    while m < msgs {
                        if not recv_msg(c, buf[..]) or not send_msg(c, buf[..]) {
                            break
                        }
                        m += 1
                    }
                }
            }(c) }
        }
    }() }
    {
        let mutable i = 0
        while i < CONNS {
            concurrently { function() {
                defer function() {
                    done.send(true)
                }()
                let (c, err) = dial("tcp", ln.addr().string())
                if err != nil {
                    t.common.log(err)
                    return
                }
                defer c.close()
                let buf: [byte; 512] = ([byte; 512])::zero()
                {
                    let mutable m = 0
                    while m < msgs {
                        if not send_msg(c, buf[..]) or not recv_msg(c, buf[..]) {
                            break
                        }
                        m += 1
                    }
                }
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < CONNS {
            done.receive()
            i += 1
        }
    }
    ln.close()
    done.receive()
}

// Test that >32-bit reads work on 64-bit systems.
// On 32-bit systems this tests that maxint reads work.
export function test_tcp_big(mutable t: &testing::T) {
    if not (*test_tcp_big_inner) {
        t.common.skip("test disabled; use -tcpbig to enable")
    }
    for writev in [false, true] {
        t.run(fmt::sprintf("writev=%v", writev), function(mutable t: &testing::T) {
            let ln = new_local_listener(t, "tcp")
            defer ln.close()
            let mutable x = (1 << 30) as integer
            x = x * 5 + (1 << 20)
            let done = Channel<integer>::new()
            concurrently { function() {
                defer done.close()
                let (c, mutable err) = ln.accept()
                if err != nil {
                    t.common.error(err)
                    return
                }
                let buf = ([byte])::with_length(x)
                let mutable n: integer = 0
                if writev {
                    let mutable n64: int64 = 0
                    (n64, err) = (&[buf]).write_to(c)
                    n = n64 as integer
                } else {
                    (n, err) = c.write(buf)
                }
                if n != buf.length() or err != nil {
                    t.common.errorf("Write(buf) = %d, %v, want %d, nil", n, err, x)
                }
                c.close()
            }() }
            let (c, mutable err) = dial("tcp", ln.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            let buf = ([byte])::with_length(x)
            let mutable n: integer = 0
            (n, err) = io::read_full(c, buf)
            if n != buf.length() or err != nil {
                t.common.errorf("Read(buf) = %d, %v, want %d, nil", n, err, x)
            }
            c.close()
            done.receive()
        })
    }
}

export function test_copy_pipe_into_tcp(mutable t: &testing::T) {
    when runtime::GOOS is {
        "js" | "wasip1" => {
            t.common.skipf("skipping: os.Pipe not supported on %s", runtime::GOOS)
        }
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let errc = Channel<Error>::new(1)
    defer function() {
        {
            let err = errc.receive()
            if err != nil {
                t.common.error(err)
            }
        }
    }()
    concurrently { function() {
        let (c, mutable err) = ln.accept()
        if err != nil {
            errc.send(err)
            return
        }
        defer c.close()
        let buf = ([byte])::with_length(100)
        let mutable n: integer = 0
        (n, err) = io::read_full(c, buf)
        if err != io::err_unexpected_eof or n != 2 {
            errc.send(fmt::errorf("got err=%q n=%v; want err=%q n=2", err, n, io::err_unexpected_eof))
            return
        }
        errc.send(nil)
    }() }
    let (c, mutable err) = dial("tcp", ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable r: &os::File = nil
    let mutable w: &os::File = nil
    (r, w, err) = os::pipe()
    if err != nil {
        t.common.fatal(err)
    }
    defer r.close()
    let errc2 = Channel<Error>::new(1)
    defer function() {
        {
            let err = errc2.receive()
            if err != nil {
                t.common.error(err)
            }
        }
    }()
    defer w.close()
    concurrently { function() {
        let (_, err) = io::copy(c, r)
        errc2.send(err)
    }() }
    let packet = ([byte])::with_length(1)
    (_, err) = w.write(packet)
    if err != nil {
        t.common.fatal(err)
    }
    time::sleep(100 * time::MILLISECOND)
    (_, err) = w.write(packet)
    if err != nil {
        t.common.fatal(err)
    }
}

export function benchmark_set_read_deadline(mutable b: &testing::B) {
    let ln = new_local_listener(b, "tcp")
    defer ln.close()
    let mutable serv: Conn = nil
    let done = Channel<Error>::new()
    concurrently { function() {
        let mutable err: Error = nil
        (serv, err) = ln.accept()
        done.send(err)
    }() }
    let (c, err) = dial("tcp", ln.addr().string())
    if err != nil {
        b.common.fatal(err)
    }
    defer c.close()
    {
        let err = done.receive()
        if err != nil {
            b.common.fatal(err)
        }
    }
    defer serv.close()
    c.set_write_deadline(time::now().add(2 * time::HOUR))
    let mutable deadline = time::now().add(time::HOUR)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            c.set_read_deadline(deadline)
            deadline = deadline.add(1)
            i += 1
        }
    }
}

export function test_dial_tcp_default_keep_alive(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let mutable got = (-1) as time::Duration
    test_hook_set_keep_alive = function(cfg: KeepAliveConfig) {
        got = cfg.idle
    }
    defer function() {
        test_hook_set_keep_alive = function(_: KeepAliveConfig) {
        }
    }()
    let (mutable c, err) = dial_tcp("tcp", nil, assert_as<&TCPAddr>(ln.addr()))
    if err != nil {
        t.common.fatal(err)
    }
    defer c.conn.close()
    if got != 0 {
        t.common.errorf("got keepalive %v; want %v", got, DEFAULT_TCP_KEEP_ALIVE_IDLE)
    }
}

export function test_tcp_listen_after_close(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let mutable wg = sync::WaitGroup {}
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable d = &Dialer {}
    {
        let mutable n = 2
        while n > 0 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let (c, err) = d.dial_context(ctx, ln.addr().network(), ln.addr().string())
                if err == nil {
                    ctx.done().receive()
                    c.close()
                }
            }() }
            n -= 1
        }
    }
    let (mutable c, mutable err) = ln.accept()
    if err == nil {
        c.close()
    } else {
        t.common.error(err)
    }
    time::sleep(10 * time::MILLISECOND)
    cancel()
    wg.wait()
    ln.close()
    (c, err) = ln.accept()
    if not errors::is(err, err_closed) {
        if err == nil {
            c.close()
        }
        t.common.errorf("after l.Close(), l.Accept() = _, %v\nwant %v", err, err_closed)
    }
}

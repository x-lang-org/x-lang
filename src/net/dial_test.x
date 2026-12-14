// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/dial_test.go
module net

import bufio
import context
import errors
import fmt
import internal.testenv
import io
import net.netip
import os
import runtime
import strings
import sync
import syscall
import testing
import time

let prohibitionary_dial_arg_tests: [struct { network: string, address: string }] = [struct { network: string, address: string } { network: "tcp6", address: "127.0.0.1" }, struct { network: string, address: string } { network: "tcp6", address: "::ffff:127.0.0.1" }]

export function test_prohibitionary_dial_arg(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not supports_i_pv4map() {
        t.common.skip("mapping ipv4 address inside ipv6 address not supported")
    }
    let (ln, mutable err) = listen("tcp", "[::]:0")
    if err != nil {
        t.common.fatal(err)
    }
    defer ln.close()
    let mutable port: string = ""
    (_, port, err) = split_host_port(ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    for (i, tt) in prohibitionary_dial_arg_tests {
        let (c, err) = dial(tt.network, join_host_port(tt.address, port))
        if err == nil {
            c.close()
            t.common.errorf("#%d: %v", i, err)
        }
    }
}

export function test_dial_local(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (_, port, mutable err) = split_host_port(ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: Conn = nil
    (c, err) = dial("tcp", join_host_port("", port))
    if err != nil {
        t.common.fatal(err)
    }
    c.close()
}

export function test_dialer_dual_stack_fd_leak(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("%s does not have full support of socktest", runtime::GOOS)
        }
        "windows" => {
            t.common.skipf("not implemented a way to cancel dial racers in TCP SYN-SENT state on %s", runtime::GOOS)
        }
        "openbsd" => {
            testenv::skip_flaky(t, 15157)
        }
    }
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    let before = sw.sockets()
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_localhost
    let handler = function(dss: &DualStackServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let (mutable dss, err) = new_dual_stack_server()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = dss.buildup(handler)
        if err != nil {
            dss.teardown()
            t.common.fatal(err)
        }
    }
    const N = 10
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    let mutable d = &Dialer { dual_stack: true, timeout: 5 * time::SECOND }
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                defer wg.done()
                let (c, err) = d.dial("tcp", join_host_port("localhost", dss.port))
                if err != nil {
                    t.common.error(err)
                    return
                }
                c.close()
            }() }
            i += 1
        }
    }
    wg.wait()
    dss.teardown()
    let after = sw.sockets()
    if after.length() != before.length() {
        t.common.errorf("got %d; want %d", after.length(), before.length())
    }
}

const SLOW_DST4 = "198.18.0.254"

const SLOW_DST6 = "2001:2::254"

// In some environments, the slow IPs may be explicitly unreachable, and fail
// more quickly than expected. This test hook prevents dialTCP from returning
// before the deadline.
function slow_dial_tcp(ctx: context::Context, network: string, laddr: &TCPAddr, mutable raddr: &TCPAddr) -> (&TCPConn, Error) {
    let mutable sd = &SysDialer { network: network, address: raddr.string() }
    let (c, err) = sd.do_dial_tcp(ctx, laddr, raddr)
    if parse_ip(SLOW_DST4).equal(raddr.ip) or parse_ip(SLOW_DST6).equal(raddr.ip) {
        ctx.done().receive()
    }
    return (c, err)
}

function dial_closed_port(mutable t: &testing::T) -> time::Duration {
    let (l, mutable err) = listen("tcp", "127.0.0.1:0")
    if err != nil {
        t.common.fatalf("dialClosedPort: Listen failed: %v", err)
    }
    let addr = l.addr().string()
    l.close()
    let start_time = time::now()
    let mutable c: Conn = nil
    (c, err) = dial("tcp", addr)
    if err == nil {
        c.close()
    }
    let elapsed = time::since(start_time)
    t.common.logf("dialClosedPort: measured delay %v", elapsed)
    return elapsed
}

export function test_dial_parallel(mutable t: &testing::T) {
    const INSTANT: time::Duration = 0
    const FALLBACK_DELAY = 200 * time::MILLISECOND
    let n_copies = function(s: string, n: integer) -> [string] {
        let mutable out = ([string])::with_length(n)
        {
            let mutable i = 0
            while i < n {
                out[i] = s
                i += 1
            }
        }
        return out
    }
    let test_cases: [struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration }] = [struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["127.0.0.1"],
        fallbacks: [],
        teardown_network: "",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["::1"],
        fallbacks: [],
        teardown_network: "",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["127.0.0.1", "::1"],
        fallbacks: [SLOW_DST6],
        teardown_network: "tcp6",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["::1", "127.0.0.1"],
        fallbacks: [SLOW_DST4],
        teardown_network: "tcp4",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: [SLOW_DST4],
        fallbacks: ["::1"],
        teardown_network: "",
        expect_ok: true,
        expect_elapsed: FALLBACK_DELAY,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["127.0.0.1", "::1"],
        fallbacks: [],
        teardown_network: "tcp4",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["::1", "127.0.0.1"],
        fallbacks: [],
        teardown_network: "tcp6",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: [SLOW_DST4, SLOW_DST6],
        fallbacks: ["::1", "127.0.0.1"],
        teardown_network: "tcp6",
        expect_ok: true,
        expect_elapsed: FALLBACK_DELAY,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["127.0.0.1"],
        fallbacks: ["::1"],
        teardown_network: "tcp4",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["::1"],
        fallbacks: ["127.0.0.1"],
        teardown_network: "tcp6",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: ["127.0.0.1"],
        fallbacks: [],
        teardown_network: "tcp4",
        expect_ok: false,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: [],
        fallbacks: [],
        teardown_network: "",
        expect_ok: false,
        expect_elapsed: INSTANT,
    }, struct { primaries: [string], fallbacks: [string], teardown_network: string, expect_ok: boolean, expect_elapsed: time::Duration } {
        primaries: n_copies("::1", 1000),
        fallbacks: [],
        teardown_network: "",
        expect_ok: true,
        expect_elapsed: INSTANT,
    }]
    let make_addrs = function(ips: [string], port: string) -> AddrList {
        let mutable out: AddrList = nil
        for ip in ips {
            let (addr, err) = resolve_tcp_addr("tcp", join_host_port(ip, port))
            if err != nil {
                t.common.fatal(err)
            }
            out = out.appending(addr)
        }
        return out
    }
    for (i, tt) in test_cases {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let dial_tcp = function(ctx: context::Context, network: string, laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
                let mutable n = "tcp6"
                if raddr.ip.to4() != nil {
                    n = "tcp4"
                }
                if n == tt.teardown_network {
                    return (nil, errors::new("unreachable"))
                }
                {
                    let r = raddr.ip.string()
                    if r == SLOW_DST4 or r == SLOW_DST6 {
                        ctx.done().receive()
                        return (nil, ctx.err())
                    }
                }
                return (&TCPConn {}, nil)
            }
            let primaries = make_addrs(tt.primaries, "80")
            let fallbacks = make_addrs(tt.fallbacks, "80")
            let mutable d = Dialer { fallback_delay: FALLBACK_DELAY }
            const FOREVER = 60 * time::MINUTE
            if tt.expect_elapsed == INSTANT {
                d.fallback_delay = FOREVER
            }
            let start_time = time::now()
            let mutable sd = &SysDialer { dialer: d, network: "tcp", address: "?", test_hook_dial_tcp: dial_tcp }
            let (mutable c, err) = sd.dial_parallel(context::background(), primaries, fallbacks)
            let elapsed = time::since(start_time)
            if c != nil {
                c.close()
            }
            if tt.expect_ok and err != nil {
                t.common.errorf("#%d: got %v; want nil", i, err)
            } else if not tt.expect_ok and err == nil {
                t.common.errorf("#%d: got nil; want non-nil", i)
            }
            if elapsed < tt.expect_elapsed or elapsed >= FOREVER {
                t.common.errorf("#%d: got %v; want >= %v, < forever", i, elapsed, tt.expect_elapsed)
            }
            let (ctx, cancel) = context::with_cancel(context::background())
            let mutable wg = sync::WaitGroup {}
            wg.add(1)
            concurrently { function() {
                time::sleep(5 * time::MILLISECOND)
                cancel()
                wg.done()
            }() }
            (c, _) = sd.dial_parallel(ctx, primaries, fallbacks)
            if c != nil {
                c.close()
            }
            wg.wait()
        })
    }
}

function lookup_slow_fast(ctx: context::Context, fn: (context::Context, string, string) -> ([IPAddr], Error), network: string, host: string) -> ([IPAddr], Error) {
    when host is {
        "slow6loopback4" => {
            return ([IPAddr { ip: parse_ip(SLOW_DST6) }, IPAddr { ip: parse_ip("127.0.0.1") }], nil)
        }
        _ => {
            return fn(ctx, network, host)
        }
    }
}

export function test_dialer_fallback_delay(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_slow_fast
    let orig_test_hook_dial_tcp = test_hook_dial_tcp
    defer function() {
        test_hook_dial_tcp = orig_test_hook_dial_tcp
    }()
    test_hook_dial_tcp = slow_dial_tcp
    let test_cases: [struct { dualstack: boolean, delay: time::Duration, expect_elapsed: time::Duration }] = [struct { dualstack: boolean, delay: time::Duration, expect_elapsed: time::Duration } { dualstack: true, delay: 1 * time::NANOSECOND, expect_elapsed: 0 }, struct { dualstack: boolean, delay: time::Duration, expect_elapsed: time::Duration } { dualstack: true, delay: 200 * time::MILLISECOND, expect_elapsed: 200 * time::MILLISECOND }, struct { dualstack: boolean, delay: time::Duration, expect_elapsed: time::Duration } { dualstack: true, delay: 0, expect_elapsed: 300 * time::MILLISECOND }]
    let handler = function(dss: &DualStackServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let (mutable dss, err) = new_dual_stack_server()
    if err != nil {
        t.common.fatal(err)
    }
    defer dss.teardown()
    {
        let err = dss.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for (i, tt) in test_cases {
        let mutable d = &Dialer { dual_stack: tt.dualstack, fallback_delay: tt.delay }
        let start_time = time::now()
        let (c, err) = d.dial("tcp", join_host_port("slow6loopback4", dss.port))
        let elapsed = time::since(start_time)
        if err == nil {
            c.close()
        } else if tt.dualstack {
            t.common.error(err)
        }
        let expect_min = tt.expect_elapsed - 1 * time::MILLISECOND
        let expect_max = tt.expect_elapsed + 95 * time::MILLISECOND
        if elapsed < expect_min {
            t.common.errorf("#%d: got %v; want >= %v", i, elapsed, expect_min)
        }
        if elapsed > expect_max {
            t.common.errorf("#%d: got %v; want <= %v", i, elapsed, expect_max)
        }
    }
}

export function test_dial_parallel_spurious_connection(mutable t: &testing::T) {
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    let mutable read_deadline = time::Time {}
    {
        let (td, ok) = t.deadline()
        if ok {
            const ARBITRARY_CLEANUP_MARGIN = 1 * time::SECOND
            read_deadline = td.add(-ARBITRARY_CLEANUP_MARGIN)
        } else {
            read_deadline = time::now().add(5 * time::SECOND)
        }
    }
    let mutable closed = sync::WaitGroup {}
    closed.add(2)
    let handler = function(dss: &DualStackServer, ln: Listener) {
        let (c, err) = ln.accept()
        if err != nil {
            t.common.fatal(err)
        }
        if runtime::GOOS == "darwin" and runtime::GOARCH == "arm64" {
            time::sleep(10 * time::MILLISECOND)
        }
        c.set_read_deadline(read_deadline)
        let b: [byte; 1] = ([byte; 1])::zero()
        {
            let (_, err) = c.read(b[..])
            if err != io::eof {
                t.common.errorf("got %v; want %v", err, io::eof)
            }
        }
        c.close()
        closed.done()
    }
    let (mutable dss, mutable err) = new_dual_stack_server()
    if err != nil {
        t.common.fatal(err)
    }
    defer dss.teardown()
    {
        let err = dss.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const FALLBACK_DELAY = 100 * time::MILLISECOND
    let mutable dialing = sync::WaitGroup {}
    dialing.add(2)
    let orig_test_hook_dial_tcp = test_hook_dial_tcp
    defer function() {
        test_hook_dial_tcp = orig_test_hook_dial_tcp
    }()
    test_hook_dial_tcp = function(ctx: context::Context, net: string, laddr: &TCPAddr, mutable raddr: &TCPAddr) -> (&TCPConn, Error) {
        dialing.done()
        dialing.wait()
        let mutable sd = &SysDialer { network: net, address: raddr.string() }
        return sd.do_dial_tcp(context::background(), laddr, raddr)
    }
    let d = Dialer { fallback_delay: FALLBACK_DELAY }
    let mutable sd = &SysDialer { dialer: d, network: "tcp", address: "?" }
    let make_addr = function(ip: string) -> AddrList {
        let (addr, err) = resolve_tcp_addr("tcp", join_host_port(ip, dss.port))
        if err != nil {
            t.common.fatal(err)
        }
        return [addr]
    }
    let mutable c: Conn = nil
    (c, err) = sd.dial_parallel(context::background(), make_addr("127.0.0.1"), make_addr("::1"))
    if err != nil {
        t.common.fatal(err)
    }
    c.close()
    closed.wait()
}

export function test_dialer_partial_deadline(mutable t: &testing::T) {
    let now = time::date(2000, time::JANUARY, 1, 0, 0, 0, 0, time::utc)
    let test_cases: [struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error }] = [struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now,
        deadline: now.add(12 * time::SECOND),
        addrs: 1,
        expect_deadline: now.add(12 * time::SECOND),
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now,
        deadline: now.add(12 * time::SECOND),
        addrs: 2,
        expect_deadline: now.add(6 * time::SECOND),
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now,
        deadline: now.add(12 * time::SECOND),
        addrs: 3,
        expect_deadline: now.add(4 * time::SECOND),
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now,
        deadline: now.add(12 * time::SECOND),
        addrs: 999,
        expect_deadline: now.add(2 * time::SECOND),
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now,
        deadline: now.add(1900 * time::MILLISECOND),
        addrs: 999,
        expect_deadline: now.add(1900 * time::MILLISECOND),
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now,
        deadline: no_deadline,
        addrs: 1,
        expect_deadline: no_deadline,
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now.add(-1 * time::MILLISECOND),
        deadline: now,
        addrs: 1,
        expect_deadline: now,
        expect_err: nil,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now.add(0 * time::MILLISECOND),
        deadline: now,
        addrs: 1,
        expect_deadline: no_deadline,
        expect_err: err_timeout,
    }, struct { now: time::Time, deadline: time::Time, addrs: integer, expect_deadline: time::Time, expect_err: Error } {
        now: now.add(1 * time::MILLISECOND),
        deadline: now,
        addrs: 1,
        expect_deadline: no_deadline,
        expect_err: err_timeout,
    }]
    for (i, tt) in test_cases {
        let (deadline, err) = partial_deadline(tt.now, tt.deadline, tt.addrs)
        if err != tt.expect_err {
            t.common.errorf("#%d: got %v; want %v", i, err, tt.expect_err)
        }
        if not deadline.equal(tt.expect_deadline) {
            t.common.errorf("#%d: got %v; want %v", i, deadline, tt.expect_deadline)
        }
    }
}

// is_eaddrinuse reports whether err is syscall.EADDRINUSE.
let mutable is_eaddrinuse = function(err: Error) -> boolean {
    return false
}

export function test_dialer_local_addr(mutable t: &testing::T) {
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    struct Test {
        network: string,
        raddr: string,
        laddr: Addr,
        error: Error,
    }
    let mutable tests: [Test] = [Test { network: "tcp4", raddr: "127.0.0.1", laddr: nil, error: nil }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &TCPAddr {}, error: nil }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0") }, error: nil }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0").to4() }, error: nil }, Test {
        network: "tcp4",
        raddr: "127.0.0.1",
        laddr: &TCPAddr { ip: parse_ip("::") },
        error: &AddrError { err: "some error" },
    }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to4() }, error: nil }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to16() }, error: nil }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &TCPAddr { ip: i_pv6loopback }, error: err_no_suitable_address }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &UDPAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp4", raddr: "127.0.0.1", laddr: &UnixAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp6", raddr: "::1", laddr: nil, error: nil }, Test { network: "tcp6", raddr: "::1", laddr: &TCPAddr {}, error: nil }, Test { network: "tcp6", raddr: "::1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0") }, error: nil }, Test { network: "tcp6", raddr: "::1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0").to4() }, error: nil }, Test { network: "tcp6", raddr: "::1", laddr: &TCPAddr { ip: parse_ip("::") }, error: nil }, Test {
        network: "tcp6",
        raddr: "::1",
        laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to4() },
        error: err_no_suitable_address,
    }, Test {
        network: "tcp6",
        raddr: "::1",
        laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to16() },
        error: err_no_suitable_address,
    }, Test { network: "tcp6", raddr: "::1", laddr: &TCPAddr { ip: i_pv6loopback }, error: nil }, Test { network: "tcp6", raddr: "::1", laddr: &UDPAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp6", raddr: "::1", laddr: &UnixAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp", raddr: "127.0.0.1", laddr: nil, error: nil }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr {}, error: nil }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0") }, error: nil }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0").to4() }, error: nil }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to4() }, error: nil }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to16() }, error: nil }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr { ip: i_pv6loopback }, error: err_no_suitable_address }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &UDPAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp", raddr: "127.0.0.1", laddr: &UnixAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp", raddr: "::1", laddr: nil, error: nil }, Test { network: "tcp", raddr: "::1", laddr: &TCPAddr {}, error: nil }, Test { network: "tcp", raddr: "::1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0") }, error: nil }, Test { network: "tcp", raddr: "::1", laddr: &TCPAddr { ip: parse_ip("0.0.0.0").to4() }, error: nil }, Test { network: "tcp", raddr: "::1", laddr: &TCPAddr { ip: parse_ip("::") }, error: nil }, Test {
        network: "tcp",
        raddr: "::1",
        laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to4() },
        error: err_no_suitable_address,
    }, Test {
        network: "tcp",
        raddr: "::1",
        laddr: &TCPAddr { ip: parse_ip("127.0.0.1").to16() },
        error: err_no_suitable_address,
    }, Test { network: "tcp", raddr: "::1", laddr: &TCPAddr { ip: i_pv6loopback }, error: nil }, Test { network: "tcp", raddr: "::1", laddr: &UDPAddr {}, error: &AddrError { err: "some error" } }, Test { network: "tcp", raddr: "::1", laddr: &UnixAddr {}, error: &AddrError { err: "some error" } }]
    let mutable issue34264_index = -1
    if supports_i_pv4map() {
        issue34264_index = tests.length()
        tests = tests.appending(Test { network: "tcp", raddr: "127.0.0.1", laddr: &TCPAddr { ip: parse_ip("::") }, error: nil })
    } else {
        tests = tests.appending(Test {
            network: "tcp",
            raddr: "127.0.0.1",
            laddr: &TCPAddr { ip: parse_ip("::") },
            error: &AddrError { err: "some error" },
        })
    }
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_localhost
    let handler = function(ls: &LocalServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let mutable lss: [&LocalServer; 2] = ([&LocalServer; 2])::zero()
    for (i, network) in ["tcp4", "tcp6"] {
        lss[i] = new_local_server(t, network)
        defer lss[i].teardown()
        {
            let err = lss[i].buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    for (i, tt) in tests {
        let mutable d = &Dialer { local_addr: tt.laddr }
        let mutable addr: string = ""
        let ip = parse_ip(tt.raddr)
        if ip.to4() != nil {
            addr = lss[0].listener.addr().string()
        }
        if ip.to16() != nil and ip.to4() == nil {
            addr = lss[1].listener.addr().string()
        }
        let (c, err) = d.dial(tt.network, addr)
        if (err == nil and tt.error != nil) or (err != nil and tt.error == nil) {
            if i == issue34264_index and runtime::GOOS == "freebsd" and is_eaddrinuse(err) {
                t.common.logf("%s %v->%s: got %v; want %v", tt.network, tt.laddr, tt.raddr, err, tt.error)
                t.common.logf("(spurious EADDRINUSE ignored on freebsd: see https://golang.org/issue/34264)")
            } else {
                t.common.errorf("%s %v->%s: got %v; want %v", tt.network, tt.laddr, tt.raddr, err, tt.error)
            }
        }
        if err != nil {
            {
                let perr = parse_dial_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            continue
        }
        c.close()
    }
}

export function test_dialer_dual_stack(mutable t: &testing::T) {
    testenv::skip_flaky(t, 13324)
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    let closed_port_delay = dial_closed_port(t)
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_localhost
    let handler = function(dss: &DualStackServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let timeout = 150 * time::MILLISECOND + closed_port_delay
    for dualstack in [false, true] {
        let (mutable dss, err) = new_dual_stack_server()
        if err != nil {
            t.common.fatal(err)
        }
        defer dss.teardown()
        {
            let err = dss.buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable d = &Dialer { dual_stack: dualstack, timeout: timeout }
        for _ in 0..<dss.lns.length() {
            let (c, err) = d.dial("tcp", join_host_port("localhost", dss.port))
            if err != nil {
                t.common.error(err)
                continue
            }
            {
                let addr = assert_as<&TCPAddr>(c.local_addr())
                when {
                    addr.ip.to4() != nil => {
                        dss.teardown_network("tcp4")
                    }
                    addr.ip.to16() != nil and addr.ip.to4() == nil => {
                        dss.teardown_network("tcp6")
                    }
                }
            }
            c.close()
        }
    }
}

export function test_dialer_keep_alive(mutable t: &testing::T) {
    t.common.cleanup(function() {
        test_hook_set_keep_alive = function(_: KeepAliveConfig) {
        }
    })
    let handler = function(ls: &LocalServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }
    let ln = new_local_listener(t, "tcp", &ListenConfig { keep_alive: -1 })
    let mutable ls = (&StreamListener { listener: ln }).new_local_server()
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let tests: [struct { ka: time::Duration, expected: time::Duration }] = [struct { ka: time::Duration, expected: time::Duration } { ka: -1, expected: -1 }, struct { ka: time::Duration, expected: time::Duration } { ka: 0, expected: 0 }, struct { ka: time::Duration, expected: time::Duration } { ka: 5 * time::SECOND, expected: 5 * time::SECOND }, struct { ka: time::Duration, expected: time::Duration } { ka: 30 * time::SECOND, expected: 30 * time::SECOND }]
    let mutable got: time::Duration = -1
    test_hook_set_keep_alive = function(cfg: KeepAliveConfig) {
        got = cfg.idle
    }
    for test in tests {
        got = -1
        let mutable d = Dialer { keep_alive: test.ka }
        let (c, err) = d.dial("tcp", ls.listener.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        c.close()
        if got != test.expected {
            t.common.errorf("Dialer.KeepAlive = %v: SetKeepAlive set to %v, want %v", d.keep_alive, got, test.expected)
        }
    }
}

export function test_dial_cancel(mutable t: &testing::T) {
    must_have_external_network(t)
    let mutable blackhole_ip_port = join_host_port(SLOW_DST4, "1234")
    if not supports_i_pv4() {
        blackhole_ip_port = join_host_port(SLOW_DST6, "1234")
    }
    let mutable ticker = time::new_ticker(10 * time::MILLISECOND)
    defer ticker.stop()
    const CANCEL_TICK = 5
    const TIMEOUT_TICK = 100
    let mutable d = Dialer {}
    let cancel = Channel<struct {}>::new()
    d.cancel = cancel
    let errc = Channel<Error>::new(1)
    let connc = Channel<Conn>::new(1)
    concurrently { function() {
        {
            let (c, err) = d.dial("tcp", blackhole_ip_port)
            if err != nil {
                errc.send(err)
            } else {
                connc.send(c)
            }
        }
    }() }
    let mutable ticks = 0
    loop {
        wait race {
            ticker.c.receive() => {
                ticks += 1
                if ticks == CANCEL_TICK {
                    cancel.close()
                }
                if ticks == TIMEOUT_TICK {
                    t.common.fatal("timeout waiting for dial to fail")
                }
            }
            let c = connc.receive() => {
                c.close()
                t.common.fatal("unexpected successful connection")
            }
            let err = errc.receive() => {
                {
                    let perr = parse_dial_error(err)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                if ticks < CANCEL_TICK {
                    let ignorable = ["connection refused", "unreachable", "no route to host", "invalid argument"]
                    let e = err.error()
                    for ignore in ignorable {
                        if strings::contains(e, ignore) {
                            t.common.skipf("connection to %v failed fast with %v", blackhole_ip_port, err)
                        }
                    }
                    t.common.fatalf("dial error after %d ticks (%d before cancel sent): %v", ticks, CANCEL_TICK - ticks, err)
                }
                {
                    let (oe, ok) = try_as<&OpError>(err)
                    if not ok or oe.err != err_canceled {
                        t.common.fatalf("dial error = %v (%T); want OpError with Err == errCanceled", err, err)
                    }
                }
                return
            }
        }
    }
}

export function test_cancel_after_dial(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("avoiding time.Sleep")
    }
    let ln = new_local_listener(t, "tcp")
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    defer function() {
        ln.close()
        wg.wait()
    }()
    concurrently { function() {
        loop {
            let (c, mutable err) = ln.accept()
            if err != nil {
                break
            }
            let mutable rb = bufio::new_reader(c)
            let mutable line: string = ""
            (line, err) = rb.read_string('\n')
            if err != nil {
                t.common.error(err)
                c.close()
                continue
            }
            {
                let (_, err) = c.write(line as [byte])
                if err != nil {
                    t.common.error(err)
                }
            }
            c.close()
        }
        wg.done()
    }() }
    let try = function() {
        let cancel = Channel<struct {}>::new()
        let mutable d = &Dialer { cancel: cancel }
        let (c, mutable err) = d.dial("tcp", ln.addr().string())
        cancel.close()
        time::sleep(10 * time::MILLISECOND)
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        // Send some data to confirm that the connection is still alive.
        const MESSAGE = "echo!\n"
        {
            let (_, err) = c.write(MESSAGE as [byte])
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable rb = bufio::new_reader(c)
        let mutable line: string = ""
        (line, err) = rb.read_string('\n')
        if err != nil {
            t.common.fatal(err)
        }
        if line != MESSAGE {
            t.common.errorf("got %q; want %q", line, MESSAGE)
        }
        {
            let (_, err) = rb.read_byte()
            if err != io::eof {
                t.common.errorf("got %v; want %v", err, io::eof)
            }
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            try()
            i += 1
        }
    }
}

export function test_dial_closed_port_fail_fast(mutable t: &testing::T) {
    if runtime::GOOS != "windows" {
        t.common.skip("skipping windows only test")
    }
    for network in ["tcp", "tcp4", "tcp6"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("skipping: can't listen on %s", network)
            }
            let ln = new_local_listener(t, network)
            let addr = ln.addr().string()
            let (conn1, err) = dial(network, addr)
            if err != nil {
                ln.close()
                t.common.fatal(err)
            }
            defer conn1.close()
            ln.close()
            let max_elapsed = time::SECOND
            loop {
                let start_time = time::now()
                let (conn2, err) = dial(network, addr)
                if err == nil {
                    conn2.close()
                    t.common.fatal("error expected")
                }
                let elapsed = time::since(start_time)
                if elapsed < max_elapsed {
                    break
                }
                t.common.logf("got %v; want < %v", elapsed, max_elapsed)
            }
        })
    }
}

// Issue 18806: it should always be possible to net.Dial a
// net.Listener().Addr().String when the listen address was ":n", even
// if the machine has halfway configured IPv6 such that it can bind on
// "::" not connect back to that same address.
export function test_dial_listener_addr(mutable t: &testing::T) {
    if not testable_network("tcp4") {
        t.common.skipf("skipping: can't listen on tcp4")
    }
    let (ln, mutable err) = listen("tcp4", "localhost:0")
    if err != nil {
        t.common.fatal(err)
    }
    defer ln.close()
    t.common.logf("listening on %q", ln.addr())
    let mutable port: string = ""
    (_, port, err) = split_host_port(ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let dial_addr = "[::]:" + port
    let mutable c: Conn = nil
    (c, err) = dial("tcp4", dial_addr)
    if err != nil {
        t.common.fatalf("Dial(\"tcp4\", %q): %v", dial_addr, err)
    }
    c.close()
    t.common.logf("Dial(\"tcp4\", %q) succeeded", dial_addr)
}

export function test_dialer_control(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
        "js" | "wasip1" => {
            t.common.skipf("skipping: fake net does not support Dialer.Control")
        }
    }
    t.run("StreamDial", function(mutable t: &testing::T) {
        for network in ["tcp", "tcp4", "tcp6", "unix", "unixpacket"] {
            if not testable_network(network) {
                continue
            }
            let ln = new_local_listener(t, network)
            defer ln.close()
            let mutable d = Dialer { control: control_on_conn_setup }
            let (c, err) = d.dial(network, ln.addr().string())
            if err != nil {
                t.common.error(err)
                continue
            }
            c.close()
        }
    })
    t.run("PacketDial", function(mutable t: &testing::T) {
        for network in ["udp", "udp4", "udp6", "unixgram"] {
            if not testable_network(network) {
                continue
            }
            let c1 = new_local_packet_listener(t, network)
            if network == "unixgram" {
                defer os::remove(c1.local_addr().string())
            }
            defer c1.close()
            let mutable d = Dialer { control: control_on_conn_setup }
            let (c2, err) = d.dial(network, c1.local_addr().string())
            if err != nil {
                t.common.error(err)
                continue
            }
            c2.close()
        }
    })
}

export function test_dialer_control_context(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("%s does not have full support of socktest", runtime::GOOS)
        }
        "js" | "wasip1" => {
            t.common.skipf("skipping: fake net does not support Dialer.ControlContext")
        }
    }
    t.run("StreamDial", function(mutable t: &testing::T) {
        for (i, network) in ["tcp", "tcp4", "tcp6", "unix", "unixpacket"] {
            t.run(network, function(mutable t: &testing::T) {
                if not testable_network(network) {
                    t.common.skipf("skipping: %s not available", network)
                }
                let ln = new_local_listener(t, network)
                defer ln.close()
                let mutable id: integer = 0
                let mutable d = Dialer { control_context: function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
                    id = assert_as<integer>(ctx.value("id"))
                    return control_on_conn_setup(network, address, c)
                } }
                let (c, err) = d.dial_context(context::with_value(context::background(), "id", i + 1), network, ln.addr().string())
                if err != nil {
                    t.common.fatal(err)
                }
                if id != i + 1 {
                    t.common.errorf("got id %d, want %d", id, i + 1)
                }
                c.close()
            })
        }
    })
}

export function test_dial_context(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
        "js" | "wasip1" => {
            t.common.skipf("skipping: fake net does not support Dialer.ControlContext")
        }
    }
    t.run("StreamDial", function(mutable t: &testing::T) {
        let mutable err: Error = nil
        for (i, network) in ["tcp", "tcp4", "tcp6", "unix", "unixpacket"] {
            if not testable_network(network) {
                continue
            }
            let ln = new_local_listener(t, network)
            defer ln.close()
            let mutable id: integer = 0
            let mutable d = Dialer { control_context: function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
                id = assert_as<integer>(ctx.value("id"))
                return control_on_conn_setup(network, address, c)
            } }
            let mutable c: Conn = nil
            when network is {
                "tcp" | "tcp4" | "tcp6" => {
                    let mutable raddr = netip::AddrPort {}
                    (raddr, err) = netip::parse_addr_port(ln.addr().string())
                    if err != nil {
                        t.common.error(err)
                        continue
                    }
                    (c, err) = d.dial_tcp(context::with_value(context::background(), "id", i + 1), network, (nil as &TCPAddr).addr_port(), raddr)
                }
                "unix" | "unixpacket" => {
                    let mutable raddr: &UnixAddr = nil
                    (raddr, err) = resolve_unix_addr(network, ln.addr().string())
                    if err != nil {
                        t.common.error(err)
                        continue
                    }
                    (c, err) = d.dial_unix(context::with_value(context::background(), "id", i + 1), network, nil, raddr)
                }
            }
            if err != nil {
                t.common.error(err)
                continue
            }
            if id != i + 1 {
                t.common.errorf("%s: got id %d, want %d", network, id, i + 1)
            }
            c.close()
        }
    })
    t.run("PacketDial", function(mutable t: &testing::T) {
        let mutable err: Error = nil
        for (i, network) in ["udp", "udp4", "udp6", "unixgram"] {
            if not testable_network(network) {
                continue
            }
            let c1 = new_local_packet_listener(t, network)
            if network == "unixgram" {
                defer os::remove(c1.local_addr().string())
            }
            defer c1.close()
            let mutable id: integer = 0
            let mutable d = Dialer { control_context: function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
                id = assert_as<integer>(ctx.value("id"))
                return control_on_conn_setup(network, address, c)
            } }
            let mutable c2: Conn = nil
            when network is {
                "udp" | "udp4" | "udp6" => {
                    let mutable raddr = netip::AddrPort {}
                    (raddr, err) = netip::parse_addr_port(c1.local_addr().string())
                    if err != nil {
                        t.common.error(err)
                        continue
                    }
                    (c2, err) = d.dial_udp(context::with_value(context::background(), "id", i + 1), network, (nil as &UDPAddr).addr_port(), raddr)
                }
                "unixgram" => {
                    let mutable raddr: &UnixAddr = nil
                    (raddr, err) = resolve_unix_addr(network, c1.local_addr().string())
                    if err != nil {
                        t.common.error(err)
                        continue
                    }
                    (c2, err) = d.dial_unix(context::with_value(context::background(), "id", i + 1), network, nil, raddr)
                }
            }
            if err != nil {
                t.common.error(err)
                continue
            }
            if id != i + 1 {
                t.common.errorf("%s: got id %d, want %d", network, id, i + 1)
            }
            c2.close()
        }
    })
}

export function test_dial_netip_invalid_raddr(mutable t: &testing::T) {
    let assert_err_missing_address = function(mutable t: &testing::T, name: string, err: Error) {
        t.common.helper()
        if err == nil {
            t.common.errorf("%s err = nil", name)
            return
        }
        let (e, ok) = try_as<&OpError>(err)
        if not ok {
            t.common.errorf("%s err = %#v, want *OpError", name, err)
            return
        }
        if e.err != err_missing_address {
            t.common.errorf("%s err = %#v, want *OpError errMissingAddress", name, err)
        }
    }
    let mutable d = Dialer {}
    let (_, mutable err) = d.dial_tcp(t.common.context(), "tcp", netip::AddrPort {}, netip::AddrPort {})
    assert_err_missing_address(t, "DialTCP()", err)
    (_, err) = d.dial_udp(t.common.context(), "udp", netip::AddrPort {}, netip::AddrPort {})
    assert_err_missing_address(t, "DialUDP()", err)
    (_, err) = d.dial_ip(t.common.context(), "ip6:ipv6-icmp", netip::Addr {}, netip::Addr {})
    assert_err_missing_address(t, "DialIP()", err)
}

// must_have_external_network is like testenv.MustHaveExternalNetwork
// except on non-Linux, non-mobile builders it permits the test to
// run in -short mode.
function must_have_external_network(mutable t: &testing::T) {
    t.common.helper()
    let definitely_has_longtest_builder = runtime::GOOS == "linux"
    let mobile = runtime::GOOS == "android" or runtime::GOOS == "ios"
    let fake = runtime::GOOS == "js" or runtime::GOOS == "wasip1"
    if testenv::builder() != "" and not definitely_has_longtest_builder and not mobile and not fake {
        return
    }
    testenv::must_have_external_network(t)
}

struct ContextWithNonZeroDeadline {
    export context: context::Context,
}

export function (self_recv: ContextWithNonZeroDeadline).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: ContextWithNonZeroDeadline).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: ContextWithNonZeroDeadline).value(key: any) -> any {
    return self_recv.context.value(key)
}

export function (ContextWithNonZeroDeadline).deadline() -> (time::Time, boolean) {
    return (time::unix(0, 0), false)
}

export function test_dial_with_non_zero_deadline(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (_, port, mutable err) = split_host_port(ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let ctx = ContextWithNonZeroDeadline { context: context::background() }
    let mutable dialer = Dialer {}
    let mutable c: Conn = nil
    (c, err) = dialer.dial_context(ctx, "tcp", join_host_port("", port))
    if err != nil {
        t.common.fatal(err)
    }
    c.close()
}

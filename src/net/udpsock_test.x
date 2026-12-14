// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/udpsock_test.go
module net

import errors
import fmt
import internal.asan
import internal.race
import internal.testenv
import net.netip
import os
import reflect
import runtime
import testing
import time

export function benchmark_udp6_link_local_unicast(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    if not supports_i_pv6() {
        b.common.skip("IPv6 is not supported")
    }
    let ifi = loopback_interface()
    if ifi == nil {
        b.common.skip("loopback interface not found")
    }
    let lla = ipv6_link_local_unicast_addr(ifi)
    if lla == "" {
        b.common.skip("IPv6 link-local unicast address not found")
    }
    let (c1, mutable err) = listen_packet("udp6", join_host_port(lla + "%" + ifi.name, "0"))
    if err != nil {
        b.common.fatal(err)
    }
    defer c1.close()
    let mutable c2: PacketConn = nil
    (c2, err) = listen_packet("udp6", join_host_port(lla + "%" + ifi.name, "0"))
    if err != nil {
        b.common.fatal(err)
    }
    defer c2.close()
    let buf: [byte; 1] = ([byte; 1])::zero()
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = c1.write_to(buf[..], c2.local_addr())
                if err != nil {
                    b.common.fatal(err)
                }
            }
            {
                let (_, _, err) = c2.read_from(buf[..])
                if err != nil {
                    b.common.fatal(err)
                }
            }
            i += 1
        }
    }
}

struct ResolveUDPAddrTest {
    network: string,
    lit_addr_or_name: string,
    addr: &UDPAddr,
    err: Error,
}

let mutable resolve_udp_addr_tests: [ResolveUDPAddrTest] = [ResolveUDPAddrTest {
    network: "udp",
    lit_addr_or_name: "127.0.0.1:0",
    addr: &UDPAddr { ip: i_pv4(127, 0, 0, 1), port: 0 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp4",
    lit_addr_or_name: "127.0.0.1:65535",
    addr: &UDPAddr { ip: i_pv4(127, 0, 0, 1), port: 65535 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp",
    lit_addr_or_name: "[::1]:0",
    addr: &UDPAddr { ip: parse_ip("::1"), port: 0 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp6",
    lit_addr_or_name: "[::1]:65535",
    addr: &UDPAddr { ip: parse_ip("::1"), port: 65535 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp",
    lit_addr_or_name: "[::1%en0]:1",
    addr: &UDPAddr { ip: parse_ip("::1"), port: 1, zone: "en0" },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp6",
    lit_addr_or_name: "[::1%911]:2",
    addr: &UDPAddr { ip: parse_ip("::1"), port: 2, zone: "911" },
    err: nil,
}, ResolveUDPAddrTest {
    network: "",
    lit_addr_or_name: "127.0.0.1:0",
    addr: &UDPAddr { ip: i_pv4(127, 0, 0, 1), port: 0 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "",
    lit_addr_or_name: "[::1]:0",
    addr: &UDPAddr { ip: parse_ip("::1"), port: 0 },
    err: nil,
}, ResolveUDPAddrTest { network: "udp", lit_addr_or_name: ":12345", addr: &UDPAddr { port: 12345 }, err: nil }, ResolveUDPAddrTest { network: "http", lit_addr_or_name: "127.0.0.1:0", addr: nil, err: "http" as UnknownNetworkError }, ResolveUDPAddrTest {
    network: "udp",
    lit_addr_or_name: "127.0.0.1:domain",
    addr: &UDPAddr { ip: parse_ip("127.0.0.1"), port: 53 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp",
    lit_addr_or_name: "[::ffff:127.0.0.1]:domain",
    addr: &UDPAddr { ip: parse_ip("::ffff:127.0.0.1"), port: 53 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp",
    lit_addr_or_name: "[2001:db8::1]:domain",
    addr: &UDPAddr { ip: parse_ip("2001:db8::1"), port: 53 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp4",
    lit_addr_or_name: "127.0.0.1:domain",
    addr: &UDPAddr { ip: parse_ip("127.0.0.1"), port: 53 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp4",
    lit_addr_or_name: "[::ffff:127.0.0.1]:domain",
    addr: &UDPAddr { ip: parse_ip("127.0.0.1"), port: 53 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp6",
    lit_addr_or_name: "[2001:db8::1]:domain",
    addr: &UDPAddr { ip: parse_ip("2001:db8::1"), port: 53 },
    err: nil,
}, ResolveUDPAddrTest {
    network: "udp4",
    lit_addr_or_name: "[2001:db8::1]:domain",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "2001:db8::1" },
}, ResolveUDPAddrTest {
    network: "udp6",
    lit_addr_or_name: "127.0.0.1:domain",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "127.0.0.1" },
}, ResolveUDPAddrTest {
    network: "udp6",
    lit_addr_or_name: "[::ffff:127.0.0.1]:domain",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "::ffff:127.0.0.1" },
}]

export function test_resolve_udp_addr(mutable t: &testing::T) {
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_localhost
    for tt in resolve_udp_addr_tests {
        let (mutable addr, err) = resolve_udp_addr(tt.network, tt.lit_addr_or_name)
        if not reflect::deep_equal(addr, tt.addr) or not reflect::deep_equal(err, tt.err) {
            t.common.errorf("ResolveUDPAddr(%q, %q) = %#v, %v, want %#v, %v", tt.network, tt.lit_addr_or_name, addr, err, tt.addr, tt.err)
            continue
        }
        if err == nil {
            let (addr2, err) = resolve_udp_addr(addr.network(), addr.string())
            if not reflect::deep_equal(addr2, tt.addr) or err != tt.err {
                t.common.errorf("(%q, %q): ResolveUDPAddr(%q, %q) = %#v, %v, want %#v, %v", tt.network, tt.lit_addr_or_name, addr.network(), addr.string(), addr2, err, tt.addr, tt.err)
            }
        }
    }
}

export function test_write_to_udp(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for network in ["udp4", "udp6"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("skipping: %s not supported", network)
            }
            let (c, err) = listen_packet(network, join_host_port(loopback_ip(network).string(), "0"))
            if err != nil {
                t.common.fatal(err)
            }
            defer c.close()
            test_write_to_conn(t, network, c.local_addr().string())
            test_write_to_packet_conn(t, network, c.local_addr().string())
        })
    }
}

function test_write_to_conn(mutable t: &testing::T, network: string, raddr: string) {
    let (c, mutable err) = dial(network, raddr)
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable ra: &UDPAddr = nil
    (ra, err) = resolve_udp_addr(network, raddr)
    if err != nil {
        t.common.fatal(err)
    }
    let rap = ra.addr_port()
    let assert_err_write_to_connected = function(mutable t: &testing::T, err: Error) {
        t.common.helper()
        {
            let (e, ok) = try_as<&OpError>(err)
            if not ok or e.err != err_write_to_connected {
                t.common.errorf("got %v; want ErrWriteToConnected", err)
            }
        }
    }
    let b = "CONNECTED-MODE SOCKET" as [byte]
    (_, err) = (assert_as<&UDPConn>(c)).write_to_udp_addr_port(b, rap)
    assert_err_write_to_connected(t, err)
    (_, err) = (assert_as<&UDPConn>(c)).write_to_udp(b, ra)
    assert_err_write_to_connected(t, err)
    (_, err) = (assert_as<&UDPConn>(c)).write_to(b, ra)
    assert_err_write_to_connected(t, err)
    (_, err) = c.write(b)
    if err != nil {
        t.common.errorf("c.Write(b) = %v; want nil", err)
    }
    (_, _, err) = (assert_as<&UDPConn>(c)).write_msg_udp(b, nil, ra)
    assert_err_write_to_connected(t, err)
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    (n, oobn, err) = (assert_as<&UDPConn>(c)).write_msg_udp(b, nil, nil)
    if err != nil {
        t.common.errorf("c.WriteMsgUDP(b, nil, nil) = %v; want nil", err)
    }
    if n != b.length() or oobn != 0 {
        t.common.errorf("c.WriteMsgUDP(b, nil, nil) = %d, %d; want %d, 0", n, oobn, b.length())
    }
    (_, _, err) = (assert_as<&UDPConn>(c)).write_msg_udp_addr_port(b, nil, rap)
    assert_err_write_to_connected(t, err)
    (n, oobn, err) = (assert_as<&UDPConn>(c)).write_msg_udp_addr_port(b, nil, netip::AddrPort {})
    if err != nil {
        t.common.errorf("c.WriteMsgUDPAddrPort(b, nil, netip.AddrPort{}) = %v; want nil", err)
    }
    if n != b.length() or oobn != 0 {
        t.common.errorf("c.WriteMsgUDPAddrPort(b, nil, netip.AddrPort{}) = %d, %d; want %d, 0", n, oobn, b.length())
    }
}

function test_write_to_packet_conn(mutable t: &testing::T, network: string, raddr: string) {
    let (c, mutable err) = listen_packet(network, join_host_port(loopback_ip(network).string(), "0"))
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable ra: &UDPAddr = nil
    (ra, err) = resolve_udp_addr(network, raddr)
    if err != nil {
        t.common.fatal(err)
    }
    let b = "UNCONNECTED-MODE SOCKET" as [byte]
    (_, err) = (assert_as<&UDPConn>(c)).write_to_udp(b, ra)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = c.write_to(b, ra)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = (assert_as<&UDPConn>(c)).conn.write(b)
    if err == nil {
        t.common.fatal("should fail")
    }
    (_, _, err) = (assert_as<&UDPConn>(c)).write_msg_udp(b, nil, nil)
    if err == nil {
        t.common.fatal("should fail")
    }
    if err != nil and (assert_as<&OpError>(err)).err != err_missing_address {
        t.common.fatalf("should fail as errMissingAddress: %v", err)
    }
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    (n, oobn, err) = (assert_as<&UDPConn>(c)).write_msg_udp(b, nil, ra)
    if err != nil {
        t.common.fatal(err)
    }
    if n != b.length() or oobn != 0 {
        t.common.errorf("c.WriteMsgUDP(b, nil, ra) = %d, %d; want %d, 0", n, oobn, b.length())
    }
    (n, oobn, err) = (assert_as<&UDPConn>(c)).write_msg_udp_addr_port(b, nil, ra.addr_port())
    if err != nil {
        t.common.fatal(err)
    }
    if n != b.length() or oobn != 0 {
        t.common.errorf("c.WriteMsgUDPAddrPort(b, nil, ra.AddrPort()) = %d, %d; want %d, 0", n, oobn, b.length())
    }
}

let udp_conn_local_name_tests: [struct { net: string, laddr: &UDPAddr }] = [struct { net: string, laddr: &UDPAddr } { net: "udp4", laddr: &UDPAddr { ip: i_pv4(127, 0, 0, 1) } }, struct { net: string, laddr: &UDPAddr } { net: "udp4", laddr: &UDPAddr {} }, struct { net: string, laddr: &UDPAddr } { net: "udp4", laddr: nil }]

export function test_udp_conn_local_name(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    for tt in udp_conn_local_name_tests {
        t.run(fmt::sprint(tt.laddr), function(mutable t: &testing::T) {
            if not testable_network(tt.net) {
                t.common.skipf("skipping: %s not available", tt.net)
            }
            let (mutable c, err) = listen_udp(tt.net, tt.laddr)
            if err != nil {
                t.common.fatal(err)
            }
            defer c.conn.close()
            let la = c.conn.local_addr()
            {
                let (a, ok) = try_as<&UDPAddr>(la)
                if not ok or a.port == 0 {
                    t.common.fatalf("got %v; expected a proper address with non-zero port number", la)
                }
            }
        })
    }
}

export function test_udp_conn_local_and_remote_names(mutable t: &testing::T) {
    if not testable_network("udp") {
        t.common.skipf("skipping: udp not available")
    }
    for laddr in ["", "127.0.0.1:0"] {
        let (c1, mutable err) = listen_packet("udp", "127.0.0.1:0")
        if err != nil {
            t.common.fatal(err)
        }
        defer c1.close()
        let mutable la: &UDPAddr = nil
        if laddr != "" {
            let mutable err: Error = nil
            {
                (la, err) = resolve_udp_addr("udp", laddr)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
        let mutable c2: &UDPConn = nil
        (c2, err) = dial_udp("udp", la, assert_as<&UDPAddr>(c1.local_addr()))
        if err != nil {
            t.common.fatal(err)
        }
        defer c2.conn.close()
        let conn_addrs: [struct { got: Addr, ok: boolean }; 4] = [struct { got: Addr, ok: boolean } { got: c1.local_addr(), ok: true }, struct { got: Addr, ok: boolean } { got: (assert_as<&UDPConn>(c1)).conn.remote_addr(), ok: false }, struct { got: Addr, ok: boolean } { got: c2.conn.local_addr(), ok: true }, struct { got: Addr, ok: boolean } { got: c2.conn.remote_addr(), ok: true }]
        for ca in conn_addrs {
            {
                let (a, ok) = try_as<&UDPAddr>(ca.got)
                if ok != ca.ok or (ok and a.port == 0) {
                    t.common.fatalf("got %v; expected a proper address with non-zero port number", ca.got)
                }
            }
        }
    }
}

export function test_i_pv6_link_local_unicast_udp(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    if not supports_i_pv6() {
        t.common.skip("IPv6 is not supported")
    }
    for (i, tt) in ipv6_link_local_unicast_udp_tests {
        let (c1, mutable err) = listen_packet(tt.network, tt.address)
        if err != nil {
            t.common.log(err)
            continue
        }
        let mutable ls = (&PacketListener { packet_conn: c1 }).new_local_server()
        defer ls.teardown()
        let ch = Channel<Error>::new(1)
        let handler = function(ls: &LocalPacketServer, c: PacketConn) {
            packet_transponder(c, ch)
        }
        {
            let err = ls.buildup(handler)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let (la, ok) = try_as<&UDPAddr>(c1.local_addr())
            if not ok or (not tt.name_lookup and la.zone == "") {
                t.common.fatalf("got %v; expected a proper address with zone identifier", la)
            }
        }
        let mutable c2: Conn = nil
        (c2, err) = dial(tt.network, ls.packet_conn.local_addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c2.close()
        {
            let (la, ok) = try_as<&UDPAddr>(c2.local_addr())
            if not ok or (not tt.name_lookup and la.zone == "") {
                t.common.fatalf("got %v; expected a proper address with zone identifier", la)
            }
        }
        {
            let (ra, ok) = try_as<&UDPAddr>(c2.remote_addr())
            if not ok or (not tt.name_lookup and ra.zone == "") {
                t.common.fatalf("got %v; expected a proper address with zone identifier", ra)
            }
        }
        {
            let (_, err) = c2.write("UDP OVER IPV6 LINKLOCAL TEST" as [byte])
            if err != nil {
                t.common.fatal(err)
            }
        }
        let b = ([byte])::with_length(32)
        {
            let (_, err) = c2.read(b)
            if err != nil {
                t.common.fatal(err)
            }
        }
        for err in ch {
            t.common.errorf("#%d: %v", i, err)
        }
    }
}

export function test_udp_zero_byte_payload(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
        "ios" => {
            testenv::skip_flaky(t, 29225)
        }
    }
    if not testable_network("udp") {
        t.common.skipf("skipping: udp not available")
    }
    let c = new_local_packet_listener(t, "udp")
    defer c.close()
    for generic_read in [false, true] {
        let (n, mutable err) = c.write_to(nil, c.local_addr())
        if err != nil {
            t.common.fatal(err)
        }
        if n != 0 {
            t.common.errorf("got %d; want 0", n)
        }
        c.set_read_deadline(time::now().add(30 * time::SECOND))
        let b: [byte; 1] = ([byte; 1])::zero()
        let mutable name: string = ""
        if generic_read {
            (_, err) = (assert_as<Conn>(c)).read(b[..])
            name = "Read"
        } else {
            (_, _, err) = c.read_from(b[..])
            name = "ReadFrom"
        }
        if err != nil {
            t.common.errorf("%s of zero byte packet failed: %v", name, err)
        }
    }
}

export function test_udp_zero_byte_buffer(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not testable_network("udp") {
        t.common.skipf("skipping: udp not available")
    }
    let c = new_local_packet_listener(t, "udp")
    defer c.close()
    let b = "UDP ZERO BYTE BUFFER TEST" as [byte]
    for generic_read in [false, true] {
        let (n, mutable err) = c.write_to(b, c.local_addr())
        if err != nil {
            t.common.fatal(err)
        }
        if n != b.length() {
            t.common.errorf("got %d; want %d", n, b.length())
        }
        c.set_read_deadline(time::now().add(100 * time::MILLISECOND))
        if generic_read {
            (_, err) = (assert_as<Conn>(c)).read(nil)
        } else {
            (_, _, err) = c.read_from(nil)
        }
        when err is {
            nil => {
            }
            _ => {
                {
                    let (nerr, ok) = try_as<ErrorValue>(err)
                    if (not ok or not nerr.timeout()) and runtime::GOOS != "windows" {
                        t.common.fatal(err)
                    }
                }
            }
        }
    }
}

export function test_udp_read_size_error(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not testable_network("udp") {
        t.common.skipf("skipping: udp not available")
    }
    let c1 = new_local_packet_listener(t, "udp")
    defer c1.close()
    let (c2, err) = dial("udp", c1.local_addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c2.close()
    let b1 = "READ SIZE ERROR TEST" as [byte]
    for generic_read in [false, true] {
        let (mutable n, mutable err) = c2.write(b1)
        if err != nil {
            t.common.fatal(err)
        }
        if n != b1.length() {
            t.common.errorf("got %d; want %d", n, b1.length())
        }
        let b2 = ([byte])::with_length(b1.length() - 1)
        if generic_read {
            (n, err) = (assert_as<Conn>(c1)).read(b2)
        } else {
            (n, _, err) = c1.read_from(b2)
        }
        if err != nil and runtime::GOOS != "windows" {
            t.common.fatal(err)
        }
        if n != b1.length() - 1 {
            t.common.fatalf("got %d; want %d", n, b1.length() - 1)
        }
    }
}

// test_udp_read_timeout verifies that ReadFromUDP with timeout returns an error
// without data or an address.
export function test_udp_read_timeout(mutable t: &testing::T) {
    if not testable_network("udp4") {
        t.common.skipf("skipping: udp4 not available")
    }
    let (la, mutable err) = resolve_udp_addr("udp4", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: &UDPConn = nil
    (c, err) = listen_udp("udp4", la)
    if err != nil {
        t.common.fatal(err)
    }
    defer c.conn.close()
    c.conn.set_deadline(time::now())
    let b = ([byte])::with_length(1)
    let mutable n: integer = 0
    let mutable addr: &UDPAddr = nil
    (n, addr, err) = c.read_from_udp(b)
    if not errors::is(err, os::err_deadline_exceeded) {
        t.common.errorf("ReadFromUDP got err %v want os.ErrDeadlineExceeded", err)
    }
    if n != 0 {
        t.common.errorf("ReadFromUDP got n %d want 0", n)
    }
    if addr != nil {
        t.common.errorf("ReadFromUDP got addr %+#v want nil", addr)
    }
}

export function test_allocs(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" | "js" | "wasip1" => {
            t.common.skipf("skipping on %v", runtime::GOOS)
        }
        "windows" => {
            if race::ENABLED {
                t.common.skip("skipping test in race")
            }
        }
    }
    if not testable_network("udp4") {
        t.common.skipf("skipping: udp4 not available")
    }
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan; see #70079")
    }
    testenv::skip_if_optimization_off(t)
    let (mutable conn, err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.conn.close()
    let addr = conn.conn.local_addr()
    let addr_port = (assert_as<&UDPAddr>(addr)).addr_port()
    let buf = ([byte])::with_length(8)
    let mutable allocs = testing::allocs_per_run(1000, function() {
        let (_, _, mutable err) = conn.write_msg_udp_addr_port(buf, nil, addr_port)
        if err != nil {
            t.common.fatal(err)
        }
        (_, _, _, _, err) = conn.read_msg_udp_addr_port(buf, nil)
        if err != nil {
            t.common.fatal(err)
        }
    })
    {
        let got = allocs as integer
        if got != 0 {
            t.common.errorf("WriteMsgUDPAddrPort/ReadMsgUDPAddrPort allocated %d objects", got)
        }
    }
    allocs = testing::allocs_per_run(1000, function() {
        let (_, mutable err) = conn.write_to_udp_addr_port(buf, addr_port)
        if err != nil {
            t.common.fatal(err)
        }
        (_, _, err) = conn.read_from_udp_addr_port(buf)
        if err != nil {
            t.common.fatal(err)
        }
    })
    {
        let got = allocs as integer
        if got != 0 {
            t.common.errorf("WriteToUDPAddrPort/ReadFromUDPAddrPort allocated %d objects", got)
        }
    }
    allocs = testing::allocs_per_run(1000, function() {
        let (_, mutable err) = conn.write_to(buf, addr)
        if err != nil {
            t.common.fatal(err)
        }
        (_, _, err) = conn.read_from_udp(buf)
        if err != nil {
            t.common.fatal(err)
        }
    })
    {
        let got = allocs as integer
        if got != 1 {
            t.common.errorf("WriteTo/ReadFromUDP allocated %d objects", got)
        }
    }
}

export function benchmark_read_write_msg_udp_addr_port(mutable b: &testing::B) {
    let (mutable conn, err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        b.common.fatal(err)
    }
    defer conn.conn.close()
    let addr = (assert_as<&UDPAddr>(conn.conn.local_addr())).addr_port()
    let buf = ([byte])::with_length(8)
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let (_, _, mutable err) = conn.write_msg_udp_addr_port(buf, nil, addr)
            if err != nil {
                b.common.fatal(err)
            }
            (_, _, _, _, err) = conn.read_msg_udp_addr_port(buf, nil)
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

export function benchmark_write_to_read_from_udp(mutable b: &testing::B) {
    let (mutable conn, err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        b.common.fatal(err)
    }
    defer conn.conn.close()
    let addr = conn.conn.local_addr()
    let buf = ([byte])::with_length(8)
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let (_, mutable err) = conn.write_to(buf, addr)
            if err != nil {
                b.common.fatal(err)
            }
            (_, _, err) = conn.read_from_udp(buf)
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

export function benchmark_write_to_read_from_udp_addr_port(mutable b: &testing::B) {
    let (mutable conn, err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        b.common.fatal(err)
    }
    defer conn.conn.close()
    let addr = (assert_as<&UDPAddr>(conn.conn.local_addr())).addr_port()
    let buf = ([byte])::with_length(8)
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let (_, mutable err) = conn.write_to_udp_addr_port(buf, addr)
            if err != nil {
                b.common.fatal(err)
            }
            (_, _, err) = conn.read_from_udp_addr_port(buf)
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

export function test_udpip_version_read_msg(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("skipping on %v", runtime::GOOS)
        }
    }
    if not testable_network("udp4") {
        t.common.skipf("skipping: udp4 not available")
    }
    let (mutable conn, mutable err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.conn.close()
    let daddr = (assert_as<&UDPAddr>(conn.conn.local_addr())).addr_port()
    let buf = ([byte])::with_length(8)
    (_, err) = conn.write_to_udp_addr_port(buf, daddr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable saddr = netip::AddrPort {}
    (_, _, _, saddr, err) = conn.read_msg_udp_addr_port(buf, nil)
    if err != nil {
        t.common.fatal(err)
    }
    if not saddr.addr().is4() {
        t.common.error("returned AddrPort is not IPv4")
    }
    (_, err) = conn.write_to_udp_addr_port(buf, daddr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable soldaddr: &UDPAddr = nil
    (_, _, _, soldaddr, err) = conn.read_msg_udp(buf, nil)
    if err != nil {
        t.common.fatal(err)
    }
    if soldaddr.ip.length() != 4 {
        t.common.error("returned UDPAddr is not IPv4")
    }
}

// test_i_pv6_write_msg_udp_addr_port_target_addr_ip_version verifies that
// WriteMsgUDPAddrPort accepts IPv4, IPv4-mapped IPv6, and IPv6 target addresses
// on a UDPConn listening on "::".
export function test_i_pv6_write_msg_udp_addr_port_target_addr_ip_version(mutable t: &testing::T) {
    if not testable_network("udp4") {
        t.common.skipf("skipping: udp4 not available")
    }
    if not testable_network("udp6") {
        t.common.skipf("skipping: udp6 not available")
    }
    when runtime::GOOS is {
        "dragonfly" | "openbsd" => {
            t.common.skipf("skipping on %v", runtime::GOOS)
        }
    }
    let (mutable conn, mutable err) = listen_udp("udp", nil)
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.conn.close()
    let daddr4 = netip::addr_port_from(netip::must_parse_addr("127.0.0.1"), 12345)
    let daddr4in6 = netip::addr_port_from(netip::must_parse_addr("::ffff:127.0.0.1"), 12345)
    let daddr6 = netip::addr_port_from(netip::must_parse_addr("::1"), 12345)
    let buf = ([byte])::with_length(8)
    (_, _, err) = conn.write_msg_udp_addr_port(buf, nil, daddr4)
    if err != nil {
        t.common.fatal(err)
    }
    (_, _, err) = conn.write_msg_udp_addr_port(buf, nil, daddr4in6)
    if err != nil {
        t.common.fatal(err)
    }
    (_, _, err) = conn.write_msg_udp_addr_port(buf, nil, daddr6)
    if err != nil {
        t.common.fatal(err)
    }
}

// test_i_pv4_write_msg_udp_addr_port_target_addr_ip_version verifies that
// WriteMsgUDPAddrPort accepts IPv4 and IPv4-mapped IPv6 destination addresses,
// and rejects IPv6 destination addresses on a "udp4" connection.
export function test_i_pv4_write_msg_udp_addr_port_target_addr_ip_version(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not testable_network("udp4") {
        t.common.skipf("skipping: udp4 not available")
    }
    let (mutable conn, mutable err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.conn.close()
    let daddr4 = netip::addr_port_from(netip::must_parse_addr("127.0.0.1"), 12345)
    let daddr4in6 = netip::addr_port_from(netip::must_parse_addr("::ffff:127.0.0.1"), 12345)
    let daddr6 = netip::addr_port_from(netip::must_parse_addr("::1"), 12345)
    let buf = ([byte])::with_length(8)
    {
        (_, _, err) = conn.write_msg_udp_addr_port(buf, nil, daddr4)
        if err != nil {
            t.common.errorf("conn.WriteMsgUDPAddrPort(buf, nil, daddr4) failed: %v", err)
        }
    }
    {
        (_, _, err) = conn.write_msg_udp_addr_port(buf, nil, daddr4in6)
        if err != nil {
            t.common.errorf("conn.WriteMsgUDPAddrPort(buf, nil, daddr4in6) failed: %v", err)
        }
    }
    {
        (_, _, err) = conn.write_msg_udp_addr_port(buf, nil, daddr6)
        if err == nil {
            t.common.errorf("conn.WriteMsgUDPAddrPort(buf, nil, daddr6) should have failed, but got no error")
        }
    }
}

// test_read_write_msg_udp_addr_port_empty_cmsg verifies that ReadMsgUDPAddrPort and
// WriteMsgUDPAddrPort won't fail when the cmsg buffer (the oob parameter) is
// non-nil but empty.
// This is a regression test for https://golang.org/issue/77875.
export function test_read_write_msg_udp_addr_port_empty_cmsg(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not testable_network("udp4") {
        t.common.skipf("skipping: udp4 not available")
    }
    let (mutable conn, mutable err) = listen_udp("udp4", &UDPAddr { ip: i_pv4(127, 0, 0, 1) })
    if err != nil {
        t.common.fatal(err)
    }
    defer conn.conn.close()
    let buf = ([byte])::with_length(8)
    let cmsg_buf = ([byte])::with_length(8)[..<0]
    let daddr = (assert_as<&UDPAddr>(conn.conn.local_addr())).addr_port()
    let mutable cmsgn: integer = 0
    (_, cmsgn, err) = conn.write_msg_udp_addr_port(buf, cmsg_buf, daddr)
    if err != nil {
        t.common.fatalf("WriteMsgUDPAddrPort failed: %v", err)
    }
    if cmsgn != 0 {
        t.common.errorf("WriteMsgUDPAddrPort wrote %d cmsg bytes; want 0", cmsgn)
    }
    (_, cmsgn, _, _, err) = conn.read_msg_udp_addr_port(buf, cmsg_buf)
    if err != nil {
        t.common.fatalf("ReadMsgUDPAddrPort failed: %v", err)
    }
    if cmsgn != 0 {
        t.common.errorf("ReadMsgUDPAddrPort read %d cmsg bytes; want 0", cmsgn)
    }
}

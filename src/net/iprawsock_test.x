// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/iprawsock_test.x
module net

import internal.testenv
import reflect
import testing

struct ResolveIPAddrTest {
    network: string,
    lit_addr_or_name: string,
    addr: &IPAddr,
    err: Error,
}

let mutable resolve_ip_addr_tests: [ResolveIPAddrTest] = [ResolveIPAddrTest { network: "ip", lit_addr_or_name: "127.0.0.1", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest { network: "ip4", lit_addr_or_name: "127.0.0.1", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest {
    network: "ip4:icmp",
    lit_addr_or_name: "127.0.0.1",
    addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) },
    err: nil,
}, ResolveIPAddrTest { network: "ip", lit_addr_or_name: "::1", addr: &IPAddr { ip: parse_ip("::1") }, err: nil }, ResolveIPAddrTest { network: "ip6", lit_addr_or_name: "::1", addr: &IPAddr { ip: parse_ip("::1") }, err: nil }, ResolveIPAddrTest { network: "ip6:ipv6-icmp", lit_addr_or_name: "::1", addr: &IPAddr { ip: parse_ip("::1") }, err: nil }, ResolveIPAddrTest { network: "ip6:IPv6-ICMP", lit_addr_or_name: "::1", addr: &IPAddr { ip: parse_ip("::1") }, err: nil }, ResolveIPAddrTest {
    network: "ip",
    lit_addr_or_name: "::1%en0",
    addr: &IPAddr { ip: parse_ip("::1"), zone: "en0" },
    err: nil,
}, ResolveIPAddrTest {
    network: "ip6",
    lit_addr_or_name: "::1%911",
    addr: &IPAddr { ip: parse_ip("::1"), zone: "911" },
    err: nil,
}, ResolveIPAddrTest { network: "", lit_addr_or_name: "127.0.0.1", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest { network: "", lit_addr_or_name: "::1", addr: &IPAddr { ip: parse_ip("::1") }, err: nil }, ResolveIPAddrTest { network: "ip4:icmp", lit_addr_or_name: "", addr: &IPAddr {}, err: nil }, ResolveIPAddrTest { network: "l2tp", lit_addr_or_name: "127.0.0.1", addr: nil, err: "l2tp" as UnknownNetworkError }, ResolveIPAddrTest {
    network: "l2tp:gre",
    lit_addr_or_name: "127.0.0.1",
    addr: nil,
    err: "l2tp:gre" as UnknownNetworkError,
}, ResolveIPAddrTest { network: "tcp", lit_addr_or_name: "1.2.3.4:123", addr: nil, err: "tcp" as UnknownNetworkError }, ResolveIPAddrTest {
    network: "ip4",
    lit_addr_or_name: "2001:db8::1",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "2001:db8::1" },
}, ResolveIPAddrTest {
    network: "ip4:icmp",
    lit_addr_or_name: "2001:db8::1",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "2001:db8::1" },
}, ResolveIPAddrTest {
    network: "ip6",
    lit_addr_or_name: "127.0.0.1",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "127.0.0.1" },
}, ResolveIPAddrTest {
    network: "ip6",
    lit_addr_or_name: "::ffff:127.0.0.1",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "::ffff:127.0.0.1" },
}, ResolveIPAddrTest {
    network: "ip6:ipv6-icmp",
    lit_addr_or_name: "127.0.0.1",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "127.0.0.1" },
}, ResolveIPAddrTest {
    network: "ip6:ipv6-icmp",
    lit_addr_or_name: "::ffff:127.0.0.1",
    addr: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "::ffff:127.0.0.1" },
}]

export function test_resolve_ip_addr(mutable t: &testing::T) {
    if not testable_network("ip+nopriv") {
        t.skip("ip+nopriv test")
    }
    let orig_test_hook_lookup_ip = test_hook_lookup_ip
    defer function() {
        test_hook_lookup_ip = orig_test_hook_lookup_ip
    }()
    test_hook_lookup_ip = lookup_localhost
    for tt in resolve_ip_addr_tests {
        let (mutable addr, err) = resolve_ip_addr(tt.network, tt.lit_addr_or_name)
        if not reflect::deep_equal(addr, tt.addr) or not reflect::deep_equal(err, tt.err) {
            t.errorf("ResolveIPAddr(%q, %q) = %#v, %v, want %#v, %v", tt.network, tt.lit_addr_or_name, addr, err, tt.addr, tt.err)
            continue
        }
        if err == nil {
            let (addr2, err) = resolve_ip_addr(addr.network(), addr.string())
            if not reflect::deep_equal(addr2, tt.addr) or err != tt.err {
                t.errorf("(%q, %q): ResolveIPAddr(%q, %q) = %#v, %v, want %#v, %v", tt.network, tt.lit_addr_or_name, addr.network(), addr.string(), addr2, err, tt.addr, tt.err)
            }
        }
    }
}

let ip_conn_local_name_tests: [struct { net: string, laddr: &IPAddr }] = [struct { net: string, laddr: &IPAddr } { net: "ip4:icmp", laddr: &IPAddr { ip: i_pv4(127, 0, 0, 1) } }, struct { net: string, laddr: &IPAddr } { net: "ip4:icmp", laddr: &IPAddr {} }, struct { net: string, laddr: &IPAddr } { net: "ip4:icmp", laddr: nil }]

export function test_ip_conn_local_name(mutable t: &testing::T) {
    for tt in ip_conn_local_name_tests {
        if not testable_network(tt.net) {
            t.logf("skipping %s test", tt.net)
            continue
        }
        let (mutable c, err) = listen_ip(tt.net, tt.laddr)
        if testenv::syscall_is_not_supported(err) {
            t.logf("skipping %s test: %v", tt.net, err)
            continue
        } else if err != nil {
            t.fatal(err)
        }
        defer c.conn.close()
        {
            let la = c.conn.local_addr()
            if la == nil {
                t.fatal("should not fail")
            }
        }
    }
}

export function test_ip_conn_remote_name(mutable t: &testing::T) {
    let network = "ip:tcp"
    if not testable_network(network) {
        t.skipf("skipping %s test", network)
    }
    let raddr = &IPAddr { ip: i_pv4(127, 0, 0, 1).to4() }
    let (mutable c, err) = dial_ip(network, &IPAddr { ip: i_pv4(127, 0, 0, 1) }, raddr)
    if testenv::syscall_is_not_supported(err) {
        t.skipf("skipping %s test: %v", network, err)
    } else if err != nil {
        t.fatal(err)
    }
    defer c.conn.close()
    if not reflect::deep_equal(raddr, c.conn.remote_addr()) {
        t.fatalf("got %#v; want %#v", c.conn.remote_addr(), raddr)
    }
}

export function test_dial_listen_ip_args(mutable t: &testing::T) {
    struct Test {
        arg_lists: [[string; 2]],
        should_fail: boolean,
    }
    let mutable tests: [Test] = [Test { arg_lists: [
        ([string; 2]) { "ip", "127.0.0.1" }, ([string; 2]) { "ip:", "127.0.0.1" },
        ([string; 2]) { "ip::", "127.0.0.1" }, ([string; 2]) { "ip", "::1" },
        ([string; 2]) { "ip:", "::1" }, ([string; 2]) { "ip::", "::1" },
        ([string; 2]) { "ip4", "127.0.0.1" }, ([string; 2]) { "ip4:", "127.0.0.1" },
        ([string; 2]) { "ip4::", "127.0.0.1" }, ([string; 2]) { "ip6", "::1" },
        ([string; 2]) { "ip6:", "::1" }, ([string; 2]) { "ip6::", "::1" }
    ], should_fail: true }]
    if testable_network("ip") {
        let mutable priv = Test { should_fail: false }
        for tt in (([struct { network: string, address: string, args: [string; 2] }]) { struct { network: string, address: string, args: [string; 2] } { network: "ip4:47", address: "127.0.0.1", args: ([string; 2]) { "ip4:47", "127.0.0.1" } }, struct { network: string, address: string, args: [string; 2] } { network: "ip6:47", address: "::1", args: ([string; 2]) { "ip6:47", "::1" } } }) {
            let (c, err) = listen_packet(tt.network, tt.address)
            if err != nil {
                continue
            }
            c.close()
            priv.arg_lists = priv.arg_lists.appending(tt.args)
        }
        if priv.arg_lists.length() > 0 {
            tests = tests.appending(priv)
        }
    }
    for tt in tests {
        for args in tt.arg_lists {
            let (_, mutable err) = dial(args[0], args[1])
            if tt.should_fail != (err != nil) {
                t.errorf("Dial(%q, %q) = %v; want (err != nil) is %t", args[0], args[1], err, tt.should_fail)
            }
            (_, err) = listen_packet(args[0], args[1])
            if tt.should_fail != (err != nil) {
                t.errorf("ListenPacket(%q, %q) = %v; want (err != nil) is %t", args[0], args[1], err, tt.should_fail)
            }
            let (a, _re_0_1) = resolve_ip_addr("ip", args[1])
            err = _re_0_1
            if err != nil {
                t.errorf("ResolveIPAddr(\"ip\", %q) = %v", args[1], err)
                continue
            }
            (_, err) = dial_ip(args[0], nil, a)
            if tt.should_fail != (err != nil) {
                t.errorf("DialIP(%q, %v) = %v; want (err != nil) is %t", args[0], a, err, tt.should_fail)
            }
            (_, err) = listen_ip(args[0], a)
            if tt.should_fail != (err != nil) {
                t.errorf("ListenIP(%q, %v) = %v; want (err != nil) is %t", args[0], a, err, tt.should_fail)
            }
        }
    }
}

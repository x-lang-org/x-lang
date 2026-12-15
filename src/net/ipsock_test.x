// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/ipsock_test.x
module net

import reflect
import runtime
import testing

let test_inetaddr = function(ip: IPAddr) -> Addr {
    return &TCPAddr { ip: ip.ip, port: 5682, zone: ip.zone }
}

let addr_list_tests: [struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error }] = [struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 } },
    fallbacks: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 } },
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv6loopback }, IPAddr { ip: i_pv4(127, 0, 0, 1) }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 } },
    fallbacks: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 } },
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv4(192, 168, 0, 1) }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 }, &TCPAddr { ip: i_pv4(192, 168, 0, 1), port: 5682 } },
    fallbacks: nil,
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv6loopback }, IPAddr { ip: parse_ip("fe80::1"), zone: "eth0" }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv6loopback, port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 }, &TCPAddr { ip: parse_ip("fe80::1"), port: 5682, zone: "eth0" } },
    fallbacks: nil,
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv4(192, 168, 0, 1) }, IPAddr { ip: i_pv6loopback }, IPAddr { ip: parse_ip("fe80::1"), zone: "eth0" }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 }, &TCPAddr { ip: i_pv4(192, 168, 0, 1), port: 5682 } },
    fallbacks: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 }, &TCPAddr { ip: parse_ip("fe80::1"), port: 5682, zone: "eth0" } },
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv6loopback }, IPAddr { ip: parse_ip("fe80::1"), zone: "eth0" }, IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv4(192, 168, 0, 1) }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 }, &TCPAddr { ip: parse_ip("fe80::1"), port: 5682, zone: "eth0" } },
    fallbacks: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 }, &TCPAddr { ip: i_pv4(192, 168, 0, 1), port: 5682 } },
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }, IPAddr { ip: i_pv4(192, 168, 0, 1) }, IPAddr { ip: parse_ip("fe80::1"), zone: "eth0" }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 }, &TCPAddr { ip: i_pv4(192, 168, 0, 1), port: 5682 } },
    fallbacks: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 }, &TCPAddr { ip: parse_ip("fe80::1"), port: 5682, zone: "eth0" } },
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: [IPAddr { ip: i_pv6loopback }, IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: parse_ip("fe80::1"), zone: "eth0" }, IPAddr { ip: i_pv4(192, 168, 0, 1) }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 }, &TCPAddr { ip: parse_ip("fe80::1"), port: 5682, zone: "eth0" } },
    fallbacks: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 }, &TCPAddr { ip: i_pv4(192, 168, 0, 1), port: 5682 } },
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv4only,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 } },
    fallbacks: nil,
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv4only,
    ips: [IPAddr { ip: i_pv6loopback }, IPAddr { ip: i_pv4(127, 0, 0, 1) }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 5682 } },
    fallbacks: nil,
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv6only,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }, IPAddr { ip: i_pv6loopback }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv6loopback, port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 } },
    fallbacks: nil,
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv6only,
    ips: [IPAddr { ip: i_pv6loopback }, IPAddr { ip: i_pv4(127, 0, 0, 1) }],
    inetaddr: test_inetaddr,
    first: &TCPAddr { ip: i_pv6loopback, port: 5682 },
    primaries: AddrList { &TCPAddr { ip: i_pv6loopback, port: 5682 } },
    fallbacks: nil,
    err: nil,
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: nil,
    ips: nil,
    inetaddr: test_inetaddr,
    first: nil,
    primaries: nil,
    fallbacks: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "ADDR" },
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv4only,
    ips: nil,
    inetaddr: test_inetaddr,
    first: nil,
    primaries: nil,
    fallbacks: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "ADDR" },
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv4only,
    ips: [IPAddr { ip: i_pv6loopback }],
    inetaddr: test_inetaddr,
    first: nil,
    primaries: nil,
    fallbacks: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "ADDR" },
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv6only,
    ips: nil,
    inetaddr: test_inetaddr,
    first: nil,
    primaries: nil,
    fallbacks: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "ADDR" },
}, struct { filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, first: Addr, primaries: AddrList, fallbacks: AddrList, err: Error } {
    filter: ipv6only,
    ips: [IPAddr { ip: i_pv4(127, 0, 0, 1) }],
    inetaddr: test_inetaddr,
    first: nil,
    primaries: nil,
    fallbacks: nil,
    err: &AddrError { err: err_no_suitable_address.error(), addr: "ADDR" },
}]

export function test_addr_list(mutable t: &testing::T) {
    if not supports_i_pv4() or not supports_i_pv6() {
        t.skip("both IPv4 and IPv6 are required")
    }
    for (i, tt) in addr_list_tests {
        let (addrs, err) = filter_addr_list(tt.filter, tt.ips, tt.inetaddr, "ADDR")
        if not reflect::deep_equal(err, tt.err) {
            t.errorf("#%v: got %v; want %v", i, err, tt.err)
        }
        if tt.err != nil {
            if addrs.length() != 0 {
                t.errorf("#%v: got %v; want 0", i, addrs.length())
            }
            continue
        }
        let first = addrs.first(is_i_pv4)
        if not reflect::deep_equal(first, tt.first) {
            t.errorf("#%v: got %v; want %v", i, first, tt.first)
        }
        let (primaries, fallbacks) = addrs.partition(is_i_pv4)
        if not reflect::deep_equal(primaries, tt.primaries) {
            t.errorf("#%v: got %v; want %v", i, primaries, tt.primaries)
        }
        if not reflect::deep_equal(fallbacks, tt.fallbacks) {
            t.errorf("#%v: got %v; want %v", i, fallbacks, tt.fallbacks)
        }
        let expected_len = primaries.length() + fallbacks.length()
        if addrs.length() != expected_len {
            t.errorf("#%v: got %v; want %v", i, addrs.length(), expected_len)
        }
    }
}

export function test_addr_list_partition(mutable t: &testing::T) {
    let addrs = AddrList { &IPAddr { ip: parse_ip("fe80::"), zone: "eth0" }, &IPAddr { ip: parse_ip("fe80::1"), zone: "eth0" }, &IPAddr { ip: parse_ip("fe80::2"), zone: "eth0" } }
    let cases: [struct { last_byte: byte, primaries: AddrList, fallbacks: AddrList }] = [struct { last_byte: byte, primaries: AddrList, fallbacks: AddrList } { last_byte: 0, primaries: AddrList { addrs[0] }, fallbacks: AddrList { addrs[1], addrs[2] } }, struct { last_byte: byte, primaries: AddrList, fallbacks: AddrList } { last_byte: 1, primaries: AddrList { addrs[0], addrs[2] }, fallbacks: AddrList { addrs[1] } }, struct { last_byte: byte, primaries: AddrList, fallbacks: AddrList } { last_byte: 2, primaries: AddrList { addrs[0], addrs[1] }, fallbacks: AddrList { addrs[2] } }, struct { last_byte: byte, primaries: AddrList, fallbacks: AddrList } { last_byte: 3, primaries: AddrList { addrs[0], addrs[1], addrs[2] }, fallbacks: nil }]
    for (i, tt) in cases {
        for invert in (([boolean]) { false, true }) {
            let (primaries, fallbacks) = addrs.partition(function(a: Addr) -> boolean {
                let ip = (assert_as<&IPAddr>(a)).ip
                return (ip[ip.length() - 1] == tt.last_byte) != invert
            })
            if not reflect::deep_equal(primaries, tt.primaries) {
                t.errorf("#%v: got %v; want %v", i, primaries, tt.primaries)
            }
            if not reflect::deep_equal(fallbacks, tt.fallbacks) {
                t.errorf("#%v: got %v; want %v", i, fallbacks, tt.fallbacks)
            }
        }
    }
}

export function test_listen_i_pv6_wildcard_addr(mutable t: &testing::T) {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.skip("fake networking does not implement [::] wildcard address assertions")
    }
    if not supports_i_pv6() {
        t.skip("IPv6 not supported")
    }
    if not supports_i_pv4map() {
        t.skip("dual-stack IPv6 sockets not supported")
    }
    let (ln, err) = listen("tcp", "[::]:0")
    if err != nil {
        t.fatal(err)
    }
    defer ln.close()
    let addr = assert_as<&TCPAddr>(ln.addr())
    if addr.ip.to4() != nil {
        t.errorf("Listen(\"tcp\", \"[::]:0\") bound to %v, want IPv6 address", addr)
    }
}

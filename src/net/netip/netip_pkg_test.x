// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/netip_pkg_test.go
module netip

import bytes
import encoding
import encoding.json
import strings
import testing

let must_prefix = must_parse_prefix

let must_ip = must_parse_addr

export function test_prefix_valid(mutable t: &testing::T) {
    let v4 = must_parse_addr("1.2.3.4")
    let v6 = must_parse_addr("::1")
    let tests: [struct { ipp: Prefix, want: boolean }] = [
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v4, -2), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v4, -1), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v4, 0), want: true },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v4, 32), want: true },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v4, 33), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v6, -2), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v6, -1), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v6, 0), want: true },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v6, 32), want: true },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v6, 128), want: true },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(v6, 129), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(Addr {}, -2), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(Addr {}, -1), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(Addr {}, 0), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(Addr {}, 32), want: false },
        struct { ipp: Prefix, want: boolean } { ipp: prefix_from(Addr {}, 128), want: false }
    ]
    for tt in tests {
        let got = tt.ipp.is_valid()
        if got != tt.want {
            t.common.errorf("(%v).IsValid() = %v want %v", tt.ipp, got, tt.want)
        }
        let invalid = prefix_from(tt.ipp.addr(), -1)
        if not got and tt.ipp != invalid {
            t.common.errorf("(%v == %v) = false, want true", tt.ipp, invalid)
        }
    }
}

let next_prev_tests: [struct { ip: Addr, next: Addr, prev: Addr }] = [
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("10.0.0.1"), next: must_ip("10.0.0.2"), prev: must_ip("10.0.0.0") },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("10.0.0.255"), next: must_ip("10.0.1.0"), prev: must_ip("10.0.0.254") },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("127.0.0.1"), next: must_ip("127.0.0.2"), prev: must_ip("127.0.0.0") },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("254.255.255.255"), next: must_ip("255.0.0.0"), prev: must_ip("254.255.255.254") },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("255.255.255.255"), next: Addr {}, prev: must_ip("255.255.255.254") },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("0.0.0.0"), next: must_ip("0.0.0.1"), prev: Addr {} },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("::"), next: must_ip("::1"), prev: Addr {} },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("::%x"), next: must_ip("::1%x"), prev: Addr {} },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("::1"), next: must_ip("::2"), prev: must_ip("::") },
    struct { ip: Addr, next: Addr, prev: Addr } { ip: must_ip("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff"), next: Addr {}, prev: must_ip("ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe") }
]

export function test_ip_next_prev(mutable t: &testing::T) {
    do_next_prev(t)
    for ip in [must_ip("0.0.0.0"), must_ip("::")] {
        let got = ip.prev()
        if not got.is_zero_inner() {
            t.common.errorf("IP(%v).Prev = %v; want zero", ip, got)
        }
    }
    let mutable all_ff: [byte; 16] = ([byte; 16])::zero()
    for i in 0..<all_ff.length() {
        all_ff[i] = 0xff
    }
    for ip in [must_ip("255.255.255.255"), addr_from16(all_ff)] {
        let got = ip.next()
        if not got.is_zero_inner() {
            t.common.errorf("IP(%v).Next = %v; want zero", ip, got)
        }
    }
}

export function benchmark_ip_next_prev(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            do_next_prev(b)
            i += 1
        }
    }
}

function do_next_prev(t: testing::TB) {
    for tt in next_prev_tests {
        let gnext = tt.ip.next()
        let gprev = tt.ip.prev()
        if gnext != tt.next {
            t.errorf("IP(%v).Next = %v; want %v", tt.ip, gnext, tt.next)
        }
        if gprev != tt.prev {
            t.errorf("IP(%v).Prev = %v; want %v", tt.ip, gprev, tt.prev)
        }
        if not tt.ip.next().is_zero_inner() and tt.ip.next().prev() != tt.ip {
            t.errorf("IP(%v).Next.Prev = %v; want %v", tt.ip, tt.ip.next().prev(), tt.ip)
        }
        if not tt.ip.prev().is_zero_inner() and tt.ip.prev().next() != tt.ip {
            t.errorf("IP(%v).Prev.Next = %v; want %v", tt.ip, tt.ip.prev().next(), tt.ip)
        }
    }
}

export function test_ip_bit_len(mutable t: &testing::T) {
    let tests: [struct { ip: Addr, want: integer }] = [
        struct { ip: Addr, want: integer } { ip: Addr {}, want: 0 },
        struct { ip: Addr, want: integer } { ip: must_ip("0.0.0.0"), want: 32 },
        struct { ip: Addr, want: integer } { ip: must_ip("10.0.0.1"), want: 32 },
        struct { ip: Addr, want: integer } { ip: must_ip("::"), want: 128 },
        struct { ip: Addr, want: integer } { ip: must_ip("fed0::1"), want: 128 },
        struct { ip: Addr, want: integer } { ip: must_ip("::ffff:10.0.0.1"), want: 128 }
    ]
    for tt in tests {
        let got = tt.ip.bit_len()
        if got != tt.want {
            t.common.errorf("BitLen(%v) = %d; want %d", tt.ip, got, tt.want)
        }
    }
}

export function test_prefix_contains(mutable t: &testing::T) {
    let tests: [struct { ipp: Prefix, ip: Addr, want: boolean }] = [
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/0"), ip: must_ip("9.8.7.6"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/16"), ip: must_ip("9.8.7.6"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/16"), ip: must_ip("9.8.6.4"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/16"), ip: must_ip("9.9.7.6"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/32"), ip: must_ip("9.8.7.6"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/32"), ip: must_ip("9.8.7.7"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("9.8.7.6/32"), ip: must_ip("9.8.7.7"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/0"), ip: must_ip("::1"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/0"), ip: must_ip("::2"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/127"), ip: must_ip("::1"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/127"), ip: must_ip("::2"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/128"), ip: must_ip("::1"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/127"), ip: must_ip("::2"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: Prefix { ip: must_ip("1.2.3.4").with_zone("a"), bits_plus_one: 32 }, ip: must_ip("1.2.3.4"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: Prefix { ip: must_ip("::1").with_zone("a"), bits_plus_one: 128 }, ip: must_ip("::1"), want: true },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/0"), ip: Addr {}, want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("1.2.3.4/0"), ip: Addr {}, want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: prefix_from(must_ip("::1"), 129), ip: must_ip("::1"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: prefix_from(must_ip("1.2.3.4"), 33), ip: must_ip("1.2.3.4"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: prefix_from(Addr {}, 0), ip: must_ip("1.2.3.4"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: prefix_from(Addr {}, 32), ip: must_ip("1.2.3.4"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: prefix_from(Addr {}, 128), ip: must_ip("::1"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("::1/0"), ip: must_ip("1.2.3.4"), want: false },
        struct { ipp: Prefix, ip: Addr, want: boolean } { ipp: must_prefix("1.2.3.4/0"), ip: must_ip("::1"), want: false }
    ]
    for tt in tests {
        let got = tt.ipp.contains(tt.ip)
        if got != tt.want {
            t.common.errorf("(%v).Contains(%v) = %v want %v", tt.ipp, tt.ip, got, tt.want)
        }
    }
}

export function test_parse_ip_error(mutable t: &testing::T) {
    let tests: [struct { ip: string, errstr: string }] = [
        struct { ip: string, errstr: string } { ip: "localhost" },
        struct { ip: string, errstr: string } { ip: "500.0.0.1", errstr: "field has value >255" },
        struct { ip: string, errstr: string } { ip: "::gggg%eth0", errstr: "must have at least one digit" },
        struct { ip: string, errstr: string } { ip: "fe80::1cc0:3e8c:119f:c2e1%", errstr: "zone must be a non-empty string" },
        struct { ip: string, errstr: string } { ip: "%eth0", errstr: "missing IPv6 address" }
    ]
    for test in tests {
        t.run(test.ip, function(mutable t: &testing::T) {
            let (_, err) = parse_addr(test.ip)
            if err == nil {
                t.common.fatal("no error")
            }
            {
                let (_, ok) = try_as<ParseAddrError>(err)
                if not ok {
                    t.common.errorf("error type is %T, want parseIPError", err)
                }
            }
            if test.errstr == "" {
                test.errstr = "unable to parse IP"
            }
            {
                let got = err.error()
                if not strings::contains(got, test.errstr) {
                    t.common.errorf("error is missing substring %q: %s", test.errstr, got)
                }
            }
        })
    }
}

export function test_parse_addr_port(mutable t: &testing::T) {
    let tests: [struct { in: string, want: AddrPort, want_err: boolean }] = [
        struct { in: string, want: AddrPort, want_err: boolean } { in: "1.2.3.4:1234", want: AddrPort { ip: must_ip("1.2.3.4"), port_field: 1234 } },
        struct { in: string, want: AddrPort, want_err: boolean } { in: "1.1.1.1:123456", want_err: true },
        struct { in: string, want: AddrPort, want_err: boolean } { in: "1.1.1.1:-123", want_err: true },
        struct { in: string, want: AddrPort, want_err: boolean } { in: "[::1]:1234", want: AddrPort { ip: must_ip("::1"), port_field: 1234 } },
        struct { in: string, want: AddrPort, want_err: boolean } { in: "[1.2.3.4]:1234", want_err: true },
        struct { in: string, want: AddrPort, want_err: boolean } { in: "fe80::1:1234", want_err: true },
        struct { in: string, want: AddrPort, want_err: boolean } { in: ":0", want_err: true }
    ]
    for test in tests {
        t.run(test.in, function(mutable t: &testing::T) {
            let (got, err) = parse_addr_port(test.in)
            if err != nil {
                if test.want_err {
                    return
                }
                t.common.fatal(err)
            }
            if got != test.want {
                t.common.errorf("got %v; want %v", got, test.want)
            }
            if got.string() != test.in {
                t.common.errorf("String = %q; want %q", got.string(), test.in)
            }
        })
        t.run(test.in + "/AppendTo", function(t: &testing::T) {
            let (got, err) = parse_addr_port(test.in)
            if err == nil {
                test_append_to_marshal_inner(t, got)
            }
        })
        t.run(test.in + "/Marshal", function(mutable t: &testing::T) {
            let mutable got = AddrPort {}
            let jsin = "\"" + test.in + "\""
            let mutable err = json::unmarshal(jsin as [byte], &got)
            if err != nil {
                if test.want_err {
                    return
                }
                t.common.fatal(err)
            }
            if got != test.want {
                t.common.errorf("got %v; want %v", got, test.want)
            }
            let mutable gotb: [byte] = nil
            (gotb, err) = json::marshal(got)
            if err != nil {
                t.common.fatal(err)
            }
            if gotb as string != jsin {
                t.common.errorf("Marshal = %q; want %q", gotb as string, jsin)
            }
        })
    }
}

export function test_addr_port_marshal_unmarshal(mutable t: &testing::T) {
    let tests: [struct { in: string, want: AddrPort }] = [struct { in: string, want: AddrPort } { in: "", want: AddrPort {} }]
    for test in tests {
        t.run(test.in, function(mutable t: &testing::T) {
            let orig = "\"" + test.in + "\""
            let mutable ipp = AddrPort {}
            {
                let err = json::unmarshal(orig as [byte], &ipp)
                if err != nil {
                    t.common.fatalf("failed to unmarshal: %v", err)
                }
            }
            let (ippb, err) = json::marshal(ipp)
            if err != nil {
                t.common.fatalf("failed to marshal: %v", err)
            }
            let back = ippb as string
            if orig != back {
                t.common.errorf("Marshal = %q; want %q", back, orig)
            }
            test_append_to_marshal_inner(t, ipp)
        })
    }
}

interface AppendMarshaler extends encoding::TextMarshaler {
    function append_to(_: [byte]) -> [byte]
}

// test_append_to_marshal_inner tests that x's AppendTo and MarshalText methods yield the same results.
// x's MarshalText method must not return an error.
function test_append_to_marshal_inner(mutable t: &testing::T, x: AppendMarshaler) {
    t.common.helper()
    let (m, err) = x.marshal_text()
    if err != nil {
        t.common.fatalf("(%v).MarshalText: %v", x, err)
    }
    let mutable a = ([byte])::with_capacity(m.length())
    a = x.append_to(a)
    if not bytes::equal(m, a) {
        t.common.errorf("(%v).MarshalText = %q, (%v).AppendTo = %q", x, m, x, a)
    }
}

export function test_i_pv6_accessor(mutable t: &testing::T) {
    let mutable a: [byte; 16] = ([byte; 16])::zero()
    for i in 0..<a.length() {
        a[i] = (i as uint8) + 1
    }
    let ip = addr_from16(a)
    for i in 0..<a.length() {
        {
            let got = ip.v6(i as uint8)
            let want = (i as uint8) + 1
            if got != want {
                t.common.errorf("v6(%v) = %v; want %v", i, got, want)
            }
        }
    }
}

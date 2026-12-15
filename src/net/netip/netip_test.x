// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/netip/netip_test.x
module netip_test

import bytes
import encoding.json
import flag
import fmt
import internal.asan
import internal.testenv
import net
import net.netip as .
import reflect
import slices
import strings
import testing
import unique
import net.netip as netip_pkg

let long = flag::bool_val("long", false, "run long tests")

alias Uint128_local = Uint128

let must_prefix = must_parse_prefix

let must_ip = must_parse_addr

let must_ip_port = must_parse_addr_port

export function test_parse_addr(mutable t: &testing::T) {
    let valid_i_ps: [struct { in: string, ip: Addr, str: string, want_err: string }] = [
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "0.0.0.0", ip: mk_addr(mk128(0, 0xffff00000000), z4) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "192.168.140.255", ip: mk_addr(mk128(0, 0xffffc0a88cff), z4) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "010.000.015.001", want_err: "ParseAddr(\"010.000.015.001\"): IPv4 field has octet with leading zero" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "000001.00000002.00000003.000000004", want_err: "ParseAddr(\"000001.00000002.00000003.000000004\"): IPv4 field has octet with leading zero" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "::ffff:1.2.03.4", want_err: "ParseAddr(\"::ffff:1.2.03.4\"): IPv4 field has octet with leading zero" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "::ffff:1.2.3.z", want_err: "ParseAddr(\"::ffff:1.2.3.z\"): unexpected character (at \"z\")" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "::", ip: mk_addr(mk128(0, 0), z6noz) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "::1", ip: mk_addr(mk128(0, 1), z6noz) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b", ip: mk_addr(mk128(0xfd7a115ca1e0ab12, 0x4843cd96626b430b), z6noz) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "fd7a:115c::626b:430b", ip: mk_addr(mk128(0xfd7a115c00000000, 0x00000000626b430b), z6noz) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "fd7a:115c:a1e0:ab12:4843:cd96::", ip: mk_addr(mk128(0xfd7a115ca1e0ab12, 0x4843cd9600000000), z6noz) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "fd7a:115c:a1e0:ab12:4843:cd96:626b::", ip: mk_addr(mk128(0xfd7a115ca1e0ab12, 0x4843cd96626b0000), z6noz), str: "fd7a:115c:a1e0:ab12:4843:cd96:626b:0" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "fd7a:115c:a1e0::4843:cd96:626b:430b", ip: mk_addr(mk128(0xfd7a115ca1e00000, 0x4843cd96626b430b), z6noz), str: "fd7a:115c:a1e0:0:4843:cd96:626b:430b" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "::ffff:192.168.140.255", ip: mk_addr(mk128(0, 0x0000ffffc0a88cff), z6noz), str: "::ffff:192.168.140.255" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b%eth0", ip: mk_addr(mk128(0xfd7a115ca1e0ab12, 0x4843cd96626b430b), unique::make(make_addr_detail(true, "eth0"))) },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "1:2::ffff:192.168.140.255%eth1", ip: mk_addr(mk128(0x0001000200000000, 0x0000ffffc0a88cff), unique::make(make_addr_detail(true, "eth1"))), str: "1:2::ffff:c0a8:8cff%eth1" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "::ffff:192.168.140.255%eth1", ip: mk_addr(mk128(0, 0x0000ffffc0a88cff), unique::make(make_addr_detail(true, "eth1"))), str: "::ffff:192.168.140.255%eth1" },
        struct { in: string, ip: netip_pkg::Addr, str: string, want_err: string } { in: "FD9E:1A04:F01D::1", ip: mk_addr(mk128(0xfd9e1a04f01d0000, 0x1), z6noz), str: "fd9e:1a04:f01d::1" }
    ]
    for test in valid_i_ps {
        t.run(test.in, function(mutable t: &testing::T) {
            let (got, mutable err) = parse_addr(test.in)
            if err != nil {
                if err.error() == test.want_err {
                    return
                }
                t.fatal(err)
            }
            if test.want_err != "" {
                t.fatalf("wanted error %q; got none", test.want_err)
            }
            if got != test.ip {
                t.errorf("got %#v, want %#v", got, test.ip)
            }
            let (got2, _re_0_1) = parse_addr(test.in)
            err = _re_0_1
            if err != nil {
                t.fatal(err)
            }
            if got != got2 {
                t.errorf("ParseAddr(%q) got 2 different results: %#v, %#v", test.in, got, got2)
            }
            let mutable s = got.string()
            let (got3, _re_1_1) = parse_addr(s)
            err = _re_1_1
            if err != nil {
                t.fatal(err)
            }
            if got != got3 {
                t.errorf("ParseAddr(%q) != ParseAddr(ParseIP(%q).String()). Got %#v, want %#v", test.in, test.in, got3, got)
            }
            let (slow, _re_2_1) = parse_ip_slow(test.in)
            err = _re_2_1
            if err != nil {
                t.fatal(err)
            }
            if got != slow {
                t.errorf("ParseAddr(%q) = %#v, parseIPSlow(%q) = %#v", test.in, got, test.in, slow)
            }
            s = got.string()
            let mutable wants = test.str
            if wants == "" {
                wants = test.in
            }
            if s != wants {
                t.errorf("ParseAddr(%q).String() got %q, want %q", test.in, s, wants)
            }
            test_append_to_marshal(t, got)
            let js = "\"" + test.in + "\""
            let mutable jsgot: Addr = netip_pkg::Addr {}
            {
                let err = json::unmarshal(js as [byte], &jsgot)
                if err != nil {
                    t.fatal(err)
                }
            }
            if jsgot != got {
                t.errorf("json.Unmarshal(%q) = %#v, want %#v", test.in, jsgot, got)
            }
            let (jsb, _re_3_1) = json::marshal(jsgot)
            err = _re_3_1
            if err != nil {
                t.fatal(err)
            }
            let jswant = "\"" + wants + "\""
            let jsback = jsb as string
            if jsback != jswant {
                t.errorf("Marshal(Unmarshal(%q)) = %s, want %s", test.in, jsback, jswant)
            }
        })
    }
    let invalid_i_ps = [
        "", "bad", "1234", "1.2.3.4%eth0", ".1.2.3", "1.2.3.", "1..2.3", "1.2.3.4.5",
        "0300.0250.0214.0377", "0xc0.0xa8.0x8c.0xff", "192.168.12345", "127.0.1", "192.1234567",
        "127.1", "192.168.300.1", "192.168.0.1.5.6", "1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8:9",
        "1:2:3:4::5:6:7:8", "fe801::1", "fe80:tail:scal:e::", "fe80::1%",
        "ffff:ffff:ffff:ffff:ffff:ffff:ffff:192.168.140.255",
        "ffff::ffff:ffff:ffff:ffff:ffff:ffff:192.168.140.255", "::ffff:192.168.140.bad",
        "fe80::1::1", "fe80:1?:1", "fe80:", "0:0:0:0:0:ffff:0:00000", "0:0:0:0:00000:ffff:127.1.2.3"
    ]
    for s in invalid_i_ps {
        t.run(s, function(mutable t: &testing::T) {
            let (got, mutable err) = parse_addr(s)
            if err == nil {
                t.errorf("ParseAddr(%q) = %#v, want error", s, got)
            }
            let (slow, _re_4_1) = parse_ip_slow(s)
            err = _re_4_1
            if err == nil {
                t.errorf("parseIPSlow(%q) = %#v, want error", s, slow)
            }
            let std = net::parse_ip(s)
            if std != nil {
                t.errorf("net.ParseIP(%q) = %#v, want error", s, std)
            }
            if s == "" {
                return
            }
            let mutable jsgot: Addr = netip_pkg::Addr {}
            let js = ("\"" + s + "\"") as [byte]
            {
                let err = json::unmarshal(js, &jsgot)
                if err == nil {
                    t.errorf("json.Unmarshal(%q) = %#v, want error", s, jsgot)
                }
            }
        })
    }
}

export function test_addr_from_slice(mutable t: &testing::T) {
    let tests: [struct { ip: [byte], want_addr: Addr, want_ok: boolean }] = [struct { ip: [byte], want_addr: netip_pkg::Addr, want_ok: boolean } { ip: [10, 0, 0, 1], want_addr: must_ip("10.0.0.1"), want_ok: true }, struct { ip: [byte], want_addr: netip_pkg::Addr, want_ok: boolean } { ip: [0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x01], want_addr: must_ip("fe80::01"), want_ok: true }, struct { ip: [byte], want_addr: netip_pkg::Addr, want_ok: boolean } { ip: [0, 1, 2], want_addr: Addr {}, want_ok: false }, struct { ip: [byte], want_addr: netip_pkg::Addr, want_ok: boolean } { ip: nil, want_addr: Addr {}, want_ok: false }]
    for tt in tests {
        let (addr, ok) = addr_from_slice(tt.ip)
        if ok != tt.want_ok or addr != tt.want_addr {
            t.errorf("AddrFromSlice(%#v) = %#v, %v, want %#v, %v", tt.ip, addr, ok, tt.want_addr, tt.want_ok)
        }
    }
}

export function test_i_pv4_constructors(mutable t: &testing::T) {
    if addr_from4(([byte; 4]) { 1, 2, 3, 4 }) != must_parse_addr("1.2.3.4") {
        t.errorf("don't match")
    }
}

export function test_addr_append_text(mutable t: &testing::T) {
    let tests: [struct { ip: Addr, want: string }] = [
        struct { ip: netip_pkg::Addr, want: string } { ip: Addr {}, want: "" },
        struct { ip: netip_pkg::Addr, want: string } { ip: must_ip("1.2.3.4"), want: "1.2.3.4" },
        struct { ip: netip_pkg::Addr, want: string } { ip: must_ip("fd7a:115c:a1e0:ab12:4843:cd96:626b:430b"), want: "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b" },
        struct { ip: netip_pkg::Addr, want: string } { ip: must_ip("::ffff:192.168.140.255"), want: "::ffff:192.168.140.255" },
        struct { ip: netip_pkg::Addr, want: string } { ip: must_ip("::ffff:192.168.140.255%en0"), want: "::ffff:192.168.140.255%en0" }
    ]
    for (i, tc) in tests {
        let ip = tc.ip
        let mutable mt_append = ([byte])::with_length_and_capacity(4, 32)
        let (_re_5_0, err) = ip.append_text(mt_append)
        mt_append = _re_5_0
        mt_append = mt_append[4..]
        if err != nil {
            t.fatal(err)
        }
        if mt_append as string != tc.want {
            t.errorf("%d. for (%v) AppendText = %q; want %q", i, ip, mt_append, tc.want)
        }
    }
}

export function test_addr_marshal_unmarshal_binary(mutable t: &testing::T) {
    let tests: [struct { ip: string, want_size: integer }] = [
        struct { ip: string, want_size: integer } { ip: "", want_size: 0 },
        struct { ip: string, want_size: integer } { ip: "1.2.3.4", want_size: 4 },
        struct { ip: string, want_size: integer } { ip: "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b", want_size: 16 },
        struct { ip: string, want_size: integer } { ip: "::ffff:c000:0280", want_size: 16 },
        struct { ip: string, want_size: integer } { ip: "::ffff:c000:0280%eth0", want_size: 20 }
    ]
    for tc in tests {
        let mutable ip: Addr = netip_pkg::Addr {}
        if tc.ip.length() > 0 {
            ip = must_ip(tc.ip)
        }
        let (b, mutable err) = ip.marshal_binary()
        if err != nil {
            t.fatal(err)
        }
        if b.length() != tc.want_size {
            t.fatalf("%q encoded to size %d; want %d", tc.ip, b.length(), tc.want_size)
        }
        let mutable ip2: Addr = netip_pkg::Addr {}
        {
            let err = ip2.unmarshal_binary(b)
            if err != nil {
                t.fatal(err)
            }
        }
        if ip != ip2 {
            t.fatalf("got %v; want %v", ip2, ip)
        }
        let mutable b_append = ([byte])::with_length_and_capacity(4, 32)
        (b_append, err) = ip.append_binary(b_append)
        b_append = b_append[4..]
        if err != nil {
            t.fatal(err)
        }
        if b_append.length() != tc.want_size {
            t.fatalf("%q encoded to size %d; want %d", tc.ip, b_append.length(), tc.want_size)
        }
        let mutable ip3: Addr = netip_pkg::Addr {}
        {
            let err = ip3.unmarshal_binary(b_append)
            if err != nil {
                t.fatal(err)
            }
        }
        if ip != ip3 {
            t.fatalf("got %v; want %v", ip3, ip)
        }
    }
    for n in (([integer]) { 3, 5 }) {
        let mutable ip2: Addr = netip_pkg::Addr {}
        {
            let err = ip2.unmarshal_binary(bytes::repeat([1], n))
            if err == nil {
                t.fatalf("unmarshaled from unexpected IP length %d", n)
            }
        }
    }
}

export function test_addr_port_marshal_text_string(mutable t: &testing::T) {
    let tests: [struct { in: AddrPort, want: string }] = [
        struct { in: netip_pkg::AddrPort, want: string } { in: must_ip_port("1.2.3.4:80"), want: "1.2.3.4:80" },
        struct { in: netip_pkg::AddrPort, want: string } { in: must_ip_port("[::]:80"), want: "[::]:80" },
        struct { in: netip_pkg::AddrPort, want: string } { in: must_ip_port("[1::CAFE]:80"), want: "[1::cafe]:80" },
        struct { in: netip_pkg::AddrPort, want: string } { in: must_ip_port("[1::CAFE%en0]:80"), want: "[1::cafe%en0]:80" },
        struct { in: netip_pkg::AddrPort, want: string } { in: must_ip_port("[::FFFF:192.168.140.255]:80"), want: "[::ffff:192.168.140.255]:80" },
        struct { in: netip_pkg::AddrPort, want: string } { in: must_ip_port("[::FFFF:192.168.140.255%en0]:80"), want: "[::ffff:192.168.140.255%en0]:80" }
    ]
    for (i, tt) in tests {
        {
            let got = tt.in.string()
            if got != tt.want {
                t.errorf("%d. for (%v, %v) String = %q; want %q", i, tt.in.addr(), tt.in.port(), got, tt.want)
            }
        }
        let (mt, mutable err) = tt.in.marshal_text()
        if err != nil {
            t.errorf("%d. for (%v, %v) MarshalText error: %v", i, tt.in.addr(), tt.in.port(), err)
            continue
        }
        if mt as string != tt.want {
            t.errorf("%d. for (%v, %v) MarshalText = %q; want %q", i, tt.in.addr(), tt.in.port(), mt, tt.want)
        }
        let mutable mt_append = ([byte])::with_length_and_capacity(4, 32)
        (mt_append, err) = tt.in.append_text(mt_append)
        mt_append = mt_append[4..]
        if err != nil {
            t.errorf("%d. for (%v, %v) AppendText error: %v", i, tt.in.addr(), tt.in.port(), err)
            continue
        }
        if mt_append as string != tt.want {
            t.errorf("%d. for (%v, %v) AppendText = %q; want %q", i, tt.in.addr(), tt.in.port(), mt_append, tt.want)
        }
    }
}

export function test_addr_port_marshal_unmarshal_binary(mutable t: &testing::T) {
    let tests: [struct { ipport: string, want_size: integer }] = [struct { ipport: string, want_size: integer } { ipport: "1.2.3.4:51820", want_size: 4 + 2 }, struct { ipport: string, want_size: integer } { ipport: "[fd7a:115c:a1e0:ab12:4843:cd96:626b:430b]:80", want_size: 16 + 2 }, struct { ipport: string, want_size: integer } { ipport: "[::ffff:c000:0280]:65535", want_size: 16 + 2 }, struct { ipport: string, want_size: integer } { ipport: "[::ffff:c000:0280%eth0]:1", want_size: 20 + 2 }]
    for tc in tests {
        let mutable ipport: AddrPort = netip_pkg::AddrPort {}
        if tc.ipport.length() > 0 {
            ipport = must_ip_port(tc.ipport)
        }
        let (b, mutable err) = ipport.marshal_binary()
        if err != nil {
            t.fatal(err)
        }
        if b.length() != tc.want_size {
            t.fatalf("%q encoded to size %d; want %d", tc.ipport, b.length(), tc.want_size)
        }
        let mutable ipport2: AddrPort = netip_pkg::AddrPort {}
        {
            let err = ipport2.unmarshal_binary(b)
            if err != nil {
                t.fatal(err)
            }
        }
        if ipport != ipport2 {
            t.fatalf("got %v; want %v", ipport2, ipport)
        }
        let mutable b_append = ([byte])::with_length_and_capacity(4, 32)
        (b_append, err) = ipport.append_binary(b_append)
        b_append = b_append[4..]
        if err != nil {
            t.fatal(err)
        }
        if b_append.length() != tc.want_size {
            t.fatalf("%q encoded to size %d; want %d", tc.ipport, b_append.length(), tc.want_size)
        }
        let mutable ipport3: AddrPort = netip_pkg::AddrPort {}
        {
            let err = ipport3.unmarshal_binary(b_append)
            if err != nil {
                t.fatal(err)
            }
        }
        if ipport != ipport3 {
            t.fatalf("got %v; want %v", ipport3, ipport)
        }
    }
    for n in (([integer]) { 3, 7 }) {
        let mutable ipport2: AddrPort = netip_pkg::AddrPort {}
        {
            let err = ipport2.unmarshal_binary(bytes::repeat([1], n))
            if err == nil {
                t.fatalf("unmarshaled from unexpected length %d", n)
            }
        }
    }
}

export function test_prefix_marshal_text_string(mutable t: &testing::T) {
    let tests: [struct { in: Prefix, want: string }] = [
        struct { in: netip_pkg::Prefix, want: string } { in: must_prefix("1.2.3.4/24"), want: "1.2.3.4/24" },
        struct { in: netip_pkg::Prefix, want: string } { in: must_prefix("fd7a:115c:a1e0:ab12:4843:cd96:626b:430b/118"), want: "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b/118" },
        struct { in: netip_pkg::Prefix, want: string } { in: must_prefix("::ffff:c000:0280/96"), want: "::ffff:192.0.2.128/96" },
        struct { in: netip_pkg::Prefix, want: string } { in: must_prefix("::ffff:192.168.140.255/8"), want: "::ffff:192.168.140.255/8" },
        struct { in: netip_pkg::Prefix, want: string } { in: prefix_from(must_ip("::ffff:c000:0280").with_zone("eth0"), 37), want: "::ffff:192.0.2.128/37" }
    ]
    for (i, tt) in tests {
        {
            let got = tt.in.string()
            if got != tt.want {
                t.errorf("%d. for %v String = %q; want %q", i, tt.in, got, tt.want)
            }
        }
        let (mt, mutable err) = tt.in.marshal_text()
        if err != nil {
            t.errorf("%d. for %v MarshalText error: %v", i, tt.in, err)
            continue
        }
        if mt as string != tt.want {
            t.errorf("%d. for %v MarshalText = %q; want %q", i, tt.in, mt, tt.want)
        }
        let mutable mt_append = ([byte])::with_length_and_capacity(4, 64)
        (mt_append, err) = tt.in.append_text(mt_append)
        mt_append = mt_append[4..]
        if err != nil {
            t.errorf("%d. for %v AppendText error: %v", i, tt.in, err)
            continue
        }
        if mt_append as string != tt.want {
            t.errorf("%d. for %v AppendText = %q; want %q", i, tt.in, mt_append, tt.want)
        }
    }
}

export function test_prefix_marshal_unmarshal_binary(mutable t: &testing::T) {
    struct TestCase {
        prefix: Prefix,
        want_size: integer,
    }
    let mutable tests: [TestCase] = [TestCase { prefix: must_prefix("1.2.3.4/24"), want_size: 4 + 1 }, TestCase { prefix: must_prefix("fd7a:115c:a1e0:ab12:4843:cd96:626b:430b/118"), want_size: 16 + 1 }, TestCase { prefix: must_prefix("::ffff:c000:0280/96"), want_size: 16 + 1 }, TestCase { prefix: prefix_from(must_ip("::ffff:c000:0280").with_zone("eth0"), 37), want_size: 16 + 1 }]
    tests = tests.appending_all([TestCase { prefix: prefix_from(tests[0].prefix.addr(), 33), want_size: tests[0].want_size }, TestCase { prefix: prefix_from(tests[1].prefix.addr(), 129), want_size: tests[1].want_size }])
    for tc in tests {
        let prefix = tc.prefix
        let (b, mutable err) = prefix.marshal_binary()
        if err != nil {
            t.fatal(err)
        }
        if b.length() != tc.want_size {
            t.fatalf("%q encoded to size %d; want %d", tc.prefix, b.length(), tc.want_size)
        }
        let mutable prefix2: Prefix = netip_pkg::Prefix {}
        {
            let err = prefix2.unmarshal_binary(b)
            if err != nil {
                t.fatal(err)
            }
        }
        if prefix != prefix2 {
            t.fatalf("got %v; want %v", prefix2, prefix)
        }
        let mutable b_append = ([byte])::with_length_and_capacity(4, 32)
        (b_append, err) = prefix.append_binary(b_append)
        b_append = b_append[4..]
        if err != nil {
            t.fatal(err)
        }
        if b_append.length() != tc.want_size {
            t.fatalf("%q encoded to size %d; want %d", tc.prefix, b_append.length(), tc.want_size)
        }
        let mutable prefix3: Prefix = netip_pkg::Prefix {}
        {
            let err = prefix3.unmarshal_binary(b_append)
            if err != nil {
                t.fatal(err)
            }
        }
        if prefix != prefix3 {
            t.fatalf("got %v; want %v", prefix3, prefix)
        }
    }
    for n in (([integer]) { 3, 6 }) {
        let mutable prefix2: Prefix = netip_pkg::Prefix {}
        {
            let err = prefix2.unmarshal_binary(bytes::repeat([1], n))
            if err == nil {
                t.fatalf("unmarshaled from unexpected length %d", n)
            }
        }
    }
}

export function test_addr_marshal_unmarshal(mutable t: &testing::T) {
    let orig = "\"\""
    let mutable ip: Addr = netip_pkg::Addr {}
    {
        let err = json::unmarshal(orig as [byte], &ip)
        if err != nil {
            t.fatalf("Unmarshal(%q) got error %v", orig, err)
        }
    }
    if ip != (Addr {}) {
        t.errorf("Unmarshal(%q) is not the zero Addr", orig)
    }
    let (jsb, err) = json::marshal(ip)
    if err != nil {
        t.fatalf("Marshal(%v) got error %v", ip, err)
    }
    let back = jsb as string
    if back != orig {
        t.errorf("Marshal(Unmarshal(%q)) got %q, want %q", orig, back, orig)
    }
}

export function test_addr_from16(mutable t: &testing::T) {
    let tests: [struct { name: string, in: [byte; 16], want: Addr }] = [struct { name: string, in: [byte; 16], want: netip_pkg::Addr } { name: "v6-raw", in: ([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 }, want: mk_addr(mk128(0, 1), z6noz) }, struct { name: string, in: [byte; 16], want: netip_pkg::Addr } { name: "v4-raw", in: ([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 1, 2, 3, 4 }, want: mk_addr(mk128(0, 0xffff01020304), z6noz) }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let got = addr_from16(tt.in)
            if got != tt.want {
                t.errorf("got %#v; want %#v", got, tt.want)
            }
        })
    }
}

export function test_ip_properties(mutable t: &testing::T) {
    let nil_ip: Addr = netip_pkg::Addr {}
    let unicast4 = must_ip("192.0.2.1")
    let unicast6 = must_ip("2001:db8::1")
    let unicast_zone6 = must_ip("2001:db8::1%eth0")
    let unicast6_unassigned = must_ip("4000::1")
    let multicast4 = must_ip("224.0.0.1")
    let multicast6 = must_ip("ff02::1")
    let multicast_zone6 = must_ip("ff02::1%eth0")
    let llu4 = must_ip("169.254.0.1")
    let llu6 = must_ip("fe80::1")
    let llu6_last = must_ip("febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff")
    let llu_zone6 = must_ip("fe80::1%eth0")
    let loopback4 = must_ip("127.0.0.1")
    let ilm6 = must_ip("ff01::1")
    let ilm_zone6 = must_ip("ff01::1%eth0")
    let private4a = must_ip("10.0.0.1")
    let private4b = must_ip("172.16.0.1")
    let private4c = must_ip("192.168.1.1")
    let private6 = must_ip("fd00::1")
    let private6mapped4a = must_ip("::ffff:10.0.0.1")
    let private6mapped4b = must_ip("::ffff:172.16.0.1")
    let private6mapped4c = must_ip("::ffff:192.168.1.1")
    let tests: [struct { name: string, ip: Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean }] = [struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "nil", ip: nil_ip }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unicast v4Addr", ip: unicast4, global_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unicast v6 mapped v4Addr", ip: addr_from16(unicast4.as16()), global_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unicast v6Addr", ip: unicast6, global_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unicast v6AddrZone", ip: unicast_zone6, global_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unicast v6Addr unassigned", ip: unicast6_unassigned, global_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "multicast v4Addr",
        ip: multicast4,
        link_local_multicast: true,
        multicast: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "multicast v6 mapped v4Addr",
        ip: addr_from16(multicast4.as16()),
        link_local_multicast: true,
        multicast: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "multicast v6Addr",
        ip: multicast6,
        link_local_multicast: true,
        multicast: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "multicast v6AddrZone",
        ip: multicast_zone6,
        link_local_multicast: true,
        multicast: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "link-local unicast v4Addr", ip: llu4, link_local_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "link-local unicast v6 mapped v4Addr", ip: addr_from16(llu4.as16()), link_local_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "link-local unicast v6Addr", ip: llu6, link_local_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "link-local unicast v6Addr upper bound", ip: llu6_last, link_local_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "link-local unicast v6AddrZone", ip: llu_zone6, link_local_unicast: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "loopback v4Addr", ip: loopback4, loopback: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "loopback v6Addr", ip: i_pv6_loopback(), loopback: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "loopback v6 mapped v4Addr", ip: addr_from16(i_pv6_loopback().as16()), loopback: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "interface-local multicast v6Addr",
        ip: ilm6,
        interface_local_multicast: true,
        multicast: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "interface-local multicast v6AddrZone",
        ip: ilm_zone6,
        interface_local_multicast: true,
        multicast: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v4Addr 10/8",
        ip: private4a,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v4Addr 172.16/12",
        ip: private4b,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v4Addr 192.168/16",
        ip: private4c,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v6Addr",
        ip: private6,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v6 mapped v4Addr 10/8",
        ip: private6mapped4a,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v6 mapped v4Addr 172.16/12",
        ip: private6mapped4b,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } {
        name: "private v6 mapped v4Addr 192.168/16",
        ip: private6mapped4c,
        global_unicast: true,
        private: true,
    }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unspecified v4Addr", ip: i_pv4_unspecified(), unspecified: true }, struct { name: string, ip: netip_pkg::Addr, global_unicast: boolean, interface_local_multicast: boolean, link_local_multicast: boolean, link_local_unicast: boolean, loopback: boolean, multicast: boolean, private: boolean, unspecified: boolean } { name: "unspecified v6Addr", ip: i_pv6_unspecified(), unspecified: true }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let gu = tt.ip.is_global_unicast()
            if gu != tt.global_unicast {
                t.errorf("IsGlobalUnicast(%v) = %v; want %v", tt.ip, gu, tt.global_unicast)
            }
            let ilm = tt.ip.is_interface_local_multicast()
            if ilm != tt.interface_local_multicast {
                t.errorf("IsInterfaceLocalMulticast(%v) = %v; want %v", tt.ip, ilm, tt.interface_local_multicast)
            }
            let llu = tt.ip.is_link_local_unicast()
            if llu != tt.link_local_unicast {
                t.errorf("IsLinkLocalUnicast(%v) = %v; want %v", tt.ip, llu, tt.link_local_unicast)
            }
            let llm = tt.ip.is_link_local_multicast()
            if llm != tt.link_local_multicast {
                t.errorf("IsLinkLocalMulticast(%v) = %v; want %v", tt.ip, llm, tt.link_local_multicast)
            }
            let lo = tt.ip.is_loopback()
            if lo != tt.loopback {
                t.errorf("IsLoopback(%v) = %v; want %v", tt.ip, lo, tt.loopback)
            }
            let multicast = tt.ip.is_multicast()
            if multicast != tt.multicast {
                t.errorf("IsMulticast(%v) = %v; want %v", tt.ip, multicast, tt.multicast)
            }
            let private = tt.ip.is_private()
            if private != tt.private {
                t.errorf("IsPrivate(%v) = %v; want %v", tt.ip, private, tt.private)
            }
            let unspecified = tt.ip.is_unspecified()
            if unspecified != tt.unspecified {
                t.errorf("IsUnspecified(%v) = %v; want %v", tt.ip, unspecified, tt.unspecified)
            }
        })
    }
}

export function test_addr_well_known(mutable t: &testing::T) {
    let tests: [struct { name: string, ip: Addr, std: net::IP }] = [
        struct { name: string, ip: netip_pkg::Addr, std: net::IP } { name: "IPv4 unspecified", ip: i_pv4_unspecified(), std: net::i_pv4zero },
        struct { name: string, ip: netip_pkg::Addr, std: net::IP } { name: "IPv6 link-local all nodes", ip: i_pv6_link_local_all_nodes(), std: net::i_pv6linklocalallnodes },
        struct { name: string, ip: netip_pkg::Addr, std: net::IP } { name: "IPv6 link-local all routers", ip: i_pv6_link_local_all_routers(), std: net::i_pv6linklocalallrouters },
        struct { name: string, ip: netip_pkg::Addr, std: net::IP } { name: "IPv6 loopback", ip: i_pv6_loopback(), std: net::i_pv6loopback },
        struct { name: string, ip: netip_pkg::Addr, std: net::IP } { name: "IPv6 unspecified", ip: i_pv6_unspecified(), std: net::i_pv6unspecified }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let want = tt.std.string()
            let got = tt.ip.string()
            if got != want {
                t.fatalf("got %s, want %s", got, want)
            }
        })
    }
}

export function test_addr_less_compare(mutable t: &testing::T) {
    let tests: [struct { a: Addr, b: Addr, want: boolean }] = [
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: Addr {}, b: Addr {}, want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: Addr {}, b: must_ip("1.2.3.4"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("1.2.3.4"), b: Addr {}, want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("1.2.3.4"), b: must_ip("0102:0304::0"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("0102:0304::0"), b: must_ip("1.2.3.4"), want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("1.2.3.4"), b: must_ip("1.2.3.4"), want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::1"), b: must_ip("::2"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::1"), b: must_ip("::1%foo"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::1%foo"), b: must_ip("::2"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::2"), b: must_ip("::3"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::"), b: must_ip("0.0.0.0"), want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("0.0.0.0"), b: must_ip("::"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::1%a"), b: must_ip("::1%b"), want: true },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::1%a"), b: must_ip("::1%a"), want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::1%b"), b: must_ip("::1%a"), want: false },
        struct { a: netip_pkg::Addr, b: netip_pkg::Addr, want: boolean } { a: must_ip("::ffff:11.1.1.12"), b: must_ip("11.1.1.12"), want: false }
    ]
    for tt in tests {
        let got = tt.a.less(tt.b)
        if got != tt.want {
            t.errorf("Less(%q, %q) = %v; want %v", tt.a, tt.b, got, tt.want)
        }
        let cmp = tt.a.compare(tt.b)
        if got and cmp != -1 {
            t.errorf("Less(%q, %q) = true, but Compare = %v (not -1)", tt.a, tt.b, cmp)
        }
        if cmp < -1 or cmp > 1 {
            t.errorf("bogus Compare return value %v", cmp)
        }
        if cmp == 0 and tt.a != tt.b {
            t.errorf("Compare(%q, %q) = 0; but not equal", tt.a, tt.b)
        }
        if cmp == 1 and not tt.b.less(tt.a) {
            t.errorf("Compare(%q, %q) = 1; but b.Less(a) isn't true", tt.a, tt.b)
        }
        if got == tt.want and got {
            let got2 = tt.b.less(tt.a)
            if got2 {
                t.errorf("Less(%q, %q) was correctly %v, but so was Less(%q, %q)", tt.a, tt.b, got, tt.b, tt.a)
            }
        }
        let deep_eq = reflect::deep_equal(tt.a, tt.b)
        if (cmp == 0) != deep_eq {
            t.errorf("%q and %q differ in == (%v) vs reflect.DeepEqual (%v)", tt.a, tt.b, cmp == 0, deep_eq)
        }
    }
    let values: [Addr] = [
        must_ip("::1"), must_ip("::2"), Addr {}, must_ip("1.2.3.4"), must_ip("8.8.8.8"),
        must_ip("::1%foo")
    ]
    slices::sort_func(values, Addr::compare)
    let got = fmt::sprintf("%s", values)
    let want = "[invalid IP 1.2.3.4 8.8.8.8 ::1 ::1%foo ::2]"
    if got != want {
        t.errorf("unexpected sort\n got: %s\nwant: %s\n", got, want)
    }
}

export function test_addr_port_compare(mutable t: &testing::T) {
    let tests: [struct { a: AddrPort, b: AddrPort, want: integer }] = [
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: AddrPort {}, b: AddrPort {}, want: 0 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: AddrPort {}, b: must_ip_port("1.2.3.4:80"), want: -1 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("1.2.3.4:80"), b: must_ip_port("1.2.3.4:80"), want: 0 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("[::1]:80"), b: must_ip_port("[::1]:80"), want: 0 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("1.2.3.4:80"), b: must_ip_port("2.3.4.5:22"), want: -1 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("[::1]:80"), b: must_ip_port("[::2]:22"), want: -1 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("1.2.3.4:80"), b: must_ip_port("1.2.3.4:443"), want: -1 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("[::1]:80"), b: must_ip_port("[::1]:443"), want: -1 },
        struct { a: netip_pkg::AddrPort, b: netip_pkg::AddrPort, want: integer } { a: must_ip_port("1.2.3.4:80"), b: must_ip_port("[0102:0304::0]:80"), want: -1 }
    ]
    for tt in tests {
        let got = tt.a.compare(tt.b)
        if got != tt.want {
            t.errorf("Compare(%q, %q) = %v; want %v", tt.a, tt.b, got, tt.want)
        }
        if got == tt.want {
            let got2 = tt.b.compare(tt.a)
            {
                let want2 = -1 * tt.want
                if got2 != want2 {
                    t.errorf("Compare(%q, %q) was correctly %v, but Compare(%q, %q) was %v", tt.a, tt.b, got, tt.b, tt.a, got2)
                }
            }
        }
    }
    let values: [AddrPort] = [
        must_ip_port("[::1]:80"), must_ip_port("[::2]:80"), AddrPort {},
        must_ip_port("1.2.3.4:443"), must_ip_port("8.8.8.8:8080"), must_ip_port("[::1%foo]:1024")
    ]
    slices::sort_func(values, AddrPort::compare)
    let got = fmt::sprintf("%s", values)
    let want = "[invalid AddrPort 1.2.3.4:443 8.8.8.8:8080 [::1]:80 [::1%foo]:1024 [::2]:80]"
    if got != want {
        t.errorf("unexpected sort\n got: %s\nwant: %s\n", got, want)
    }
}

export function test_prefix_compare(mutable t: &testing::T) {
    let tests: [struct { a: Prefix, b: Prefix, want: integer }] = [
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: Prefix {}, b: Prefix {}, want: 0 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: Prefix {}, b: must_prefix("1.2.3.0/24"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("1.2.3.0/24"), b: must_prefix("1.2.3.0/24"), want: 0 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("fe80::/64"), b: must_prefix("fe80::/64"), want: 0 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("1.2.3.0/24"), b: must_prefix("1.2.4.0/24"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("fe80::/64"), b: must_prefix("fe90::/64"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("1.2.0.0/16"), b: must_prefix("1.2.0.0/24"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("fe80::/48"), b: must_prefix("fe80::/64"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("1.2.3.0/24"), b: must_prefix("fe80::/8"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("1.2.3.0/24"), b: must_prefix("1.2.3.4/24"), want: -1 },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: integer } { a: must_prefix("1.2.3.0/24"), b: must_prefix("1.2.3.0/28"), want: -1 }
    ]
    for tt in tests {
        let got = tt.a.compare(tt.b)
        if got != tt.want {
            t.errorf("Compare(%q, %q) = %v; want %v", tt.a, tt.b, got, tt.want)
        }
        if got == tt.want {
            let got2 = tt.b.compare(tt.a)
            {
                let want2 = -1 * tt.want
                if got2 != want2 {
                    t.errorf("Compare(%q, %q) was correctly %v, but Compare(%q, %q) was %v", tt.a, tt.b, got, tt.b, tt.a, got2)
                }
            }
        }
    }
    let mutable values: [Prefix] = [
        must_prefix("1.2.3.0/24"), must_prefix("fe90::/64"), must_prefix("fe80::/64"),
        must_prefix("1.2.0.0/16"), Prefix {}, must_prefix("fe80::/48"), must_prefix("1.2.0.0/24"),
        must_prefix("1.2.3.4/24"), must_prefix("1.2.3.0/28")
    ]
    slices::sort_func(values, Prefix::compare)
    let mutable got = fmt::sprintf("%s", values)
    let mutable want = "[invalid Prefix 1.2.0.0/16 1.2.0.0/24 1.2.3.0/24 1.2.3.4/24 1.2.3.0/28 fe80::/48 fe80::/64 fe90::/64]"
    if got != want {
        t.errorf("unexpected sort\n got: %s\nwant: %s\n", got, want)
    }
    values = [
        must_prefix("0.0.0.0/8"), must_prefix("127.0.0.0/8"), must_prefix("10.0.0.0/8"),
        must_prefix("203.0.113.0/24"), must_prefix("169.254.0.0/16"), must_prefix("192.0.0.0/24"),
        must_prefix("240.0.0.0/4"), must_prefix("192.0.2.0/24"), must_prefix("192.0.0.170/32"),
        must_prefix("198.18.0.0/15"), must_prefix("192.0.0.8/32"), must_prefix("0.0.0.0/32"),
        must_prefix("192.0.0.9/32"), must_prefix("198.51.100.0/24"), must_prefix("192.168.0.0/16"),
        must_prefix("192.0.0.10/32"), must_prefix("192.175.48.0/24"),
        must_prefix("192.52.193.0/24"), must_prefix("100.64.0.0/10"),
        must_prefix("255.255.255.255/32"), must_prefix("192.31.196.0/24"),
        must_prefix("172.16.0.0/12"), must_prefix("192.0.0.0/29"), must_prefix("192.88.99.0/24"),
        must_prefix("fec0::/10"), must_prefix("6000::/3"), must_prefix("fe00::/9"),
        must_prefix("8000::/3"), must_prefix("0000::/8"), must_prefix("0400::/6"),
        must_prefix("f800::/6"), must_prefix("e000::/4"), must_prefix("ff00::/8"),
        must_prefix("a000::/3"), must_prefix("fc00::/7"), must_prefix("1000::/4"),
        must_prefix("0800::/5"), must_prefix("4000::/3"), must_prefix("0100::/8"),
        must_prefix("c000::/3"), must_prefix("fe80::/10"), must_prefix("0200::/7"),
        must_prefix("f000::/5"), must_prefix("2000::/3")
    ]
    slices::sort_func(values, function(a: Prefix, b: Prefix) -> integer {
        return a.compare(b)
    })
    got = fmt::sprintf("%s", values)
    want = "[0.0.0.0/8 0.0.0.0/32 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24 192.0.0.0/29 192.0.0.8/32 192.0.0.9/32 192.0.0.10/32 192.0.0.170/32 192.0.2.0/24 192.31.196.0/24 192.52.193.0/24 192.88.99.0/24 192.168.0.0/16 192.175.48.0/24 198.18.0.0/15 198.51.100.0/24 203.0.113.0/24 240.0.0.0/4 255.255.255.255/32 ::/8 100::/8 200::/7 400::/6 800::/5 1000::/4 2000::/3 4000::/3 6000::/3 8000::/3 a000::/3 c000::/3 e000::/4 f000::/5 f800::/6 fc00::/7 fe00::/9 fe80::/10 fec0::/10 ff00::/8]"
    if got != want {
        t.errorf("unexpected sort\n got: %s\nwant: %s\n", got, want)
    }
}

export function test_ip_string_expanded(mutable t: &testing::T) {
    let tests: [struct { ip: Addr, s: string }] = [
        struct { ip: netip_pkg::Addr, s: string } { ip: Addr {}, s: "invalid IP" },
        struct { ip: netip_pkg::Addr, s: string } { ip: must_ip("192.0.2.1"), s: "192.0.2.1" },
        struct { ip: netip_pkg::Addr, s: string } { ip: must_ip("::ffff:192.0.2.1"), s: "0000:0000:0000:0000:0000:ffff:c000:0201" },
        struct { ip: netip_pkg::Addr, s: string } { ip: must_ip("2001:db8::1"), s: "2001:0db8:0000:0000:0000:0000:0000:0001" },
        struct { ip: netip_pkg::Addr, s: string } { ip: must_ip("2001:db8::1%eth0"), s: "2001:0db8:0000:0000:0000:0000:0000:0001%eth0" }
    ]
    for tt in tests {
        t.run(tt.ip.string(), function(mutable t: &testing::T) {
            let want = tt.s
            let got = tt.ip.string_expanded()
            if got != want {
                t.fatalf("got %s, want %s", got, want)
            }
        })
    }
}

export function test_prefix_masking(mutable t: &testing::T) {
    struct Subtest {
        ip: Addr,
        bits: uint8,
        p: Prefix,
        ok: boolean,
    }
    let make_i_pv6 = function(mutable zone: string) -> [Subtest] {
        if zone != "" {
            zone = "%" + zone
        }
        return [Subtest { ip: must_ip(fmt::sprintf("2001:db8::1%s", zone)), bits: 255 }, Subtest { ip: must_ip(fmt::sprintf("2001:db8::1%s", zone)), bits: 32, p: must_prefix("2001:db8::/32"), ok: true }, Subtest {
            ip: must_ip(fmt::sprintf("fe80::dead:beef:dead:beef%s", zone)),
            bits: 96,
            p: must_prefix("fe80::dead:beef:0:0/96"),
            ok: true,
        }, Subtest { ip: must_ip(fmt::sprintf("aaaa::%s", zone)), bits: 4, p: must_prefix("a000::/4"), ok: true }, Subtest { ip: must_ip(fmt::sprintf("::%s", zone)), bits: 63, p: must_prefix("::/63"), ok: true }]
    }
    let tests: [struct { family: string, subtests: [Subtest] }] = [struct { family: string, subtests: [Subtest] } { family: "nil", subtests: [Subtest { bits: 255, ok: true }, Subtest { bits: 16, ok: true }] }, struct { family: string, subtests: [Subtest] } { family: "IPv4", subtests: [Subtest { ip: must_ip("192.0.2.0"), bits: 255 }, Subtest { ip: must_ip("192.0.2.0"), bits: 16, p: must_prefix("192.0.0.0/16"), ok: true }, Subtest { ip: must_ip("255.255.255.255"), bits: 20, p: must_prefix("255.255.240.0/20"), ok: true }, Subtest { ip: must_ip("100.98.156.66"), bits: 10, p: must_prefix("100.64.0.0/10"), ok: true }] }, struct { family: string, subtests: [Subtest] } { family: "IPv6", subtests: make_i_pv6("") }, struct { family: string, subtests: [Subtest] } { family: "IPv6 zone", subtests: make_i_pv6("eth0") }]
    for tt in tests {
        t.run(tt.family, function(mutable t: &testing::T) {
            for st in tt.subtests {
                t.run(st.p.string(), function(mutable t: &testing::T) {
                    let orig = st.ip.string()
                    let (p, err) = st.ip.prefix(st.bits as integer)
                    if st.ok and err != nil {
                        t.fatalf("failed to produce prefix: %v", err)
                    }
                    if not st.ok and err == nil {
                        t.fatal("expected an error, but none occurred")
                    }
                    if err != nil {
                        t.logf("err: %v", err)
                        return
                    }
                    if not reflect::deep_equal(p, st.p) {
                        t.errorf("prefix = %q, want %q", p, st.p)
                    }
                    {
                        let got = st.ip.string()
                        if got != orig {
                            t.errorf("IP was mutated: %q, want %q", got, orig)
                        }
                    }
                })
            }
        })
    }
}

export function test_prefix_marshal_unmarshal(mutable t: &testing::T) {
    let tests = ["", "1.2.3.4/32", "0.0.0.0/0", "::/0", "::1/128", "2001:db8::/32"]
    for s in tests {
        t.run(s, function(mutable t: &testing::T) {
            let orig = "\"" + s + "\""
            let mutable p: Prefix = netip_pkg::Prefix {}
            {
                let err = json::unmarshal(orig as [byte], &p)
                if err != nil {
                    t.fatalf("failed to unmarshal: %v", err)
                }
            }
            let (pb, err) = json::marshal(p)
            if err != nil {
                t.fatalf("failed to marshal: %v", err)
            }
            let back = pb as string
            if orig != back {
                t.errorf("Marshal = %q; want %q", back, orig)
            }
        })
    }
}

export function test_prefix_unmarshal_text_non_zero(mutable t: &testing::T) {
    let mutable ip = must_prefix("fe80::/64")
    {
        let err = ip.unmarshal_text("xxx" as [byte])
        if err == nil {
            t.fatal("unmarshaled into non-empty Prefix")
        }
    }
}

export function test_is4_and_is6(mutable t: &testing::T) {
    let tests: [struct { ip: Addr, is4: boolean, is6: boolean }] = [
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: Addr {}, is4: false, is6: false },
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: must_ip("1.2.3.4"), is4: true, is6: false },
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: must_ip("127.0.0.2"), is4: true, is6: false },
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: must_ip("::1"), is4: false, is6: true },
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: must_ip("::ffff:192.0.2.128"), is4: false, is6: true },
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: must_ip("::fffe:c000:0280"), is4: false, is6: true },
        struct { ip: netip_pkg::Addr, is4: boolean, is6: boolean } { ip: must_ip("::1%eth0"), is4: false, is6: true }
    ]
    for tt in tests {
        let got4 = tt.ip.is4()
        if got4 != tt.is4 {
            t.errorf("Is4(%q) = %v; want %v", tt.ip, got4, tt.is4)
        }
        let got6 = tt.ip.is6()
        if got6 != tt.is6 {
            t.errorf("Is6(%q) = %v; want %v", tt.ip, got6, tt.is6)
        }
    }
}

export function test_is4_in6(mutable t: &testing::T) {
    let tests: [struct { ip: Addr, want: boolean, want_unmap: Addr }] = [
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: Addr {}, want: false, want_unmap: Addr {} },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::ffff:c000:0280"), want: true, want_unmap: must_ip("192.0.2.128") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::ffff:192.0.2.128"), want: true, want_unmap: must_ip("192.0.2.128") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::ffff:192.0.2.128%eth0"), want: true, want_unmap: must_ip("192.0.2.128") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::fffe:c000:0280"), want: false, want_unmap: must_ip("::fffe:c000:0280") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::ffff:127.1.2.3"), want: true, want_unmap: must_ip("127.1.2.3") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::ffff:7f01:0203"), want: true, want_unmap: must_ip("127.1.2.3") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("0:0:0:0:0000:ffff:127.1.2.3"), want: true, want_unmap: must_ip("127.1.2.3") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("0:0:0:0::ffff:127.1.2.3"), want: true, want_unmap: must_ip("127.1.2.3") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("::1"), want: false, want_unmap: must_ip("::1") },
        struct { ip: netip_pkg::Addr, want: boolean, want_unmap: netip_pkg::Addr } { ip: must_ip("1.2.3.4"), want: false, want_unmap: must_ip("1.2.3.4") }
    ]
    for tt in tests {
        let got = tt.ip.is4_in6()
        if got != tt.want {
            t.errorf("Is4In6(%q) = %v; want %v", tt.ip, got, tt.want)
        }
        let u = tt.ip.unmap()
        if u != tt.want_unmap {
            t.errorf("Unmap(%q) = %v; want %v", tt.ip, u, tt.want_unmap)
        }
    }
}

export function test_prefix_masked(mutable t: &testing::T) {
    let tests: [struct { prefix: Prefix, masked: Prefix }] = [struct { prefix: netip_pkg::Prefix, masked: netip_pkg::Prefix } { prefix: must_prefix("192.168.0.255/24"), masked: must_prefix("192.168.0.0/24") }, struct { prefix: netip_pkg::Prefix, masked: netip_pkg::Prefix } { prefix: must_prefix("2100::/3"), masked: must_prefix("2000::/3") }, struct { prefix: netip_pkg::Prefix, masked: netip_pkg::Prefix } { prefix: prefix_from(must_ip("2000::"), 129), masked: Prefix {} }, struct { prefix: netip_pkg::Prefix, masked: netip_pkg::Prefix } { prefix: prefix_from(must_ip("1.2.3.4"), 33), masked: Prefix {} }]
    for test in tests {
        t.run(test.prefix.string(), function(mutable t: &testing::T) {
            let got = test.prefix.masked()
            if got != test.masked {
                t.errorf("Masked=%s, want %s", got, test.masked)
            }
        })
    }
}

export function test_prefix(mutable t: &testing::T) {
    let tests: [struct { prefix: string, ip: Addr, bits: integer, str: string, contains: [Addr], not_contains: [Addr] }] = [struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "192.168.0.0/24",
        ip: must_ip("192.168.0.0"),
        bits: 24,
        contains: must_i_ps("192.168.0.1", "192.168.0.55"),
        not_contains: must_i_ps("192.168.1.1", "1.1.1.1"),
    }, struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "192.168.1.1/32",
        ip: must_ip("192.168.1.1"),
        bits: 32,
        contains: must_i_ps("192.168.1.1"),
        not_contains: must_i_ps("192.168.1.2"),
    }, struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "100.64.0.0/10",
        ip: must_ip("100.64.0.0"),
        bits: 10,
        contains: must_i_ps("100.64.0.0", "100.64.0.1", "100.81.251.94", "100.100.100.100", "100.127.255.254", "100.127.255.255"),
        not_contains: must_i_ps("100.63.255.255", "100.128.0.0"),
    }, struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "2001:db8::/96",
        ip: must_ip("2001:db8::"),
        bits: 96,
        contains: must_i_ps("2001:db8::aaaa:bbbb", "2001:db8::1"),
        not_contains: must_i_ps("2001:db8::1:aaaa:bbbb", "2001:db9::"),
    }, struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "0.0.0.0/0",
        ip: must_ip("0.0.0.0"),
        bits: 0,
        contains: must_i_ps("192.168.0.1", "1.1.1.1"),
        not_contains: must_i_ps("2001:db8::1").appending(Addr {}),
    }, struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "::/0",
        ip: must_ip("::"),
        bits: 0,
        contains: must_i_ps("::1", "2001:db8::1"),
        not_contains: must_i_ps("192.0.2.1"),
    }, struct { prefix: string, ip: netip_pkg::Addr, bits: integer, str: string, contains: [netip_pkg::Addr], not_contains: [netip_pkg::Addr] } {
        prefix: "2000::/3",
        ip: must_ip("2000::"),
        bits: 3,
        contains: must_i_ps("2001:db8::1"),
        not_contains: must_i_ps("fe80::1"),
    }]
    for test in tests {
        t.run(test.prefix, function(mutable t: &testing::T) {
            let (prefix, err) = parse_prefix(test.prefix)
            if err != nil {
                t.fatal(err)
            }
            if prefix.addr() != test.ip {
                t.errorf("IP=%s, want %s", prefix.addr(), test.ip)
            }
            if prefix.bits() != test.bits {
                t.errorf("bits=%d, want %d", prefix.bits(), test.bits)
            }
            for ip in test.contains {
                if not prefix.contains(ip) {
                    t.errorf("does not contain %s", ip)
                }
            }
            for ip in test.not_contains {
                if prefix.contains(ip) {
                    t.errorf("contains %s", ip)
                }
            }
            let mutable want = test.str
            if want == "" {
                want = test.prefix
            }
            {
                let got = prefix.string()
                if got != want {
                    t.errorf("prefix.String()=%q, want %q", got, want)
                }
            }
            test_append_to_marshal(t, prefix)
        })
    }
}

export function test_prefix_from_invalid_bits(mutable t: &testing::T) {
    let v4 = must_parse_addr("1.2.3.4")
    let v6 = must_parse_addr("66::66")
    let tests: [struct { ip: Addr, in: integer, want: integer }] = [
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: 0, want: 0 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v6, in: 0, want: 0 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: 1, want: 1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: 33, want: -1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v6, in: 33, want: 33 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v6, in: 127, want: 127 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v6, in: 128, want: 128 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: 254, want: -1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: 255, want: -1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: -1, want: -1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v6, in: -1, want: -1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v4, in: -5, want: -1 },
        struct { ip: netip_pkg::Addr, in: integer, want: integer } { ip: v6, in: -5, want: -1 }
    ]
    for tt in tests {
        let p = prefix_from(tt.ip, tt.in)
        {
            let got = p.bits()
            if got != tt.want {
                t.errorf("for (%v, %v), Bits out = %v; want %v", tt.ip, tt.in, got, tt.want)
            }
        }
    }
}

export function test_parse_prefix_allocs(mutable t: &testing::T) {
    let tests: [struct { ip: string, slash: string }] = [struct { ip: string, slash: string } { ip: "192.168.1.0", slash: "/24" }, struct { ip: string, slash: string } { ip: "aaaa:bbbb:cccc::", slash: "/24" }]
    for test in tests {
        let prefix = test.ip + test.slash
        t.run(prefix, function(mutable t: &testing::T) {
            let ip_allocs = testing::allocs_per_run(5, function() {
                parse_addr(test.ip)
            }) as integer
            let prefix_allocs = testing::allocs_per_run(5, function() {
                parse_prefix(prefix)
            }) as integer
            {
                let got = prefix_allocs - ip_allocs
                if got != 0 {
                    t.errorf("allocs=%d, want 0", got)
                }
            }
        })
    }
}

export function test_parse_prefix_error(mutable t: &testing::T) {
    let tests: [struct { prefix: string, errstr: string }] = [
        struct { prefix: string, errstr: string } { prefix: "192.168.0.0", errstr: "no '/'" },
        struct { prefix: string, errstr: string } { prefix: "1.257.1.1/24", errstr: "value >255" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/q", errstr: "bad bits" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/-1", errstr: "bad bits" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/33", errstr: "out of range" },
        struct { prefix: string, errstr: string } { prefix: "2001::/129", errstr: "out of range" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0%a/24", errstr: "unexpected character" },
        struct { prefix: string, errstr: string } { prefix: "2001:db8::%a/32", errstr: "zones cannot be present" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/+32", errstr: "bad bits" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/-32", errstr: "bad bits" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/032", errstr: "bad bits" },
        struct { prefix: string, errstr: string } { prefix: "1.1.1.0/0032", errstr: "bad bits" }
    ]
    for test in tests {
        t.run(test.prefix, function(mutable t: &testing::T) {
            let (_, err) = parse_prefix(test.prefix)
            if err == nil {
                t.fatal("no error")
            }
            {
                let got = err.error()
                if not strings::contains(got, test.errstr) {
                    t.errorf("error is missing substring %q: %s", test.errstr, got)
                }
            }
        })
    }
}

export function test_prefix_is_single_ip(mutable t: &testing::T) {
    let tests: [struct { ipp: Prefix, want: boolean }] = [
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: must_prefix("127.0.0.1/32"), want: true },
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: must_prefix("127.0.0.1/31"), want: false },
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: must_prefix("127.0.0.1/0"), want: false },
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: must_prefix("::1/128"), want: true },
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: must_prefix("::1/127"), want: false },
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: must_prefix("::1/0"), want: false },
        struct { ipp: netip_pkg::Prefix, want: boolean } { ipp: Prefix {}, want: false }
    ]
    for tt in tests {
        let got = tt.ipp.is_single_ip()
        if got != tt.want {
            t.errorf("IsSingleIP(%v) = %v want %v", tt.ipp, got, tt.want)
        }
    }
}

function must_i_ps(strs: [string]...) -> [Addr] {
    let mutable res: [Addr] = nil
    for s in strs {
        res = res.appending(must_ip(s))
    }
    return res
}

export function benchmark_binary_marshal_round_trip(mutable b: &testing::B) {
    b.report_allocs()
    let tests: [struct { name: string, ip: string }] = [struct { name: string, ip: string } { name: "ipv4", ip: "1.2.3.4" }, struct { name: string, ip: string } { name: "ipv6", ip: "2001:db8::1" }, struct { name: string, ip: string } { name: "ipv6+zone", ip: "2001:db8::1%eth0" }]
    for tc in tests {
        b.run(tc.name, function(mutable b: &testing::B) {
            let ip = must_ip(tc.ip)
            {
                let mutable i = 0
                while i < b.n {
                    let (bt, err) = ip.marshal_binary()
                    if err != nil {
                        b.fatal(err)
                    }
                    let mutable ip2: Addr = netip_pkg::Addr {}
                    {
                        let err = ip2.unmarshal_binary(bt)
                        if err != nil {
                            b.fatal(err)
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export function benchmark_std_i_pv4(mutable b: &testing::B) {
    b.report_allocs()
    let mutable ips = ([net::IP])::with_length(0)
    {
        let mutable i = 0
        while i < b.n {
            let ip = net::i_pv4(8, 8, 8, 8)
            ips = ips[..<0]
            {
                let mutable i = 0
                while i < 100 {
                    ips = ips.appending(ip)
                    i += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_i_pv4(mutable b: &testing::B) {
    b.report_allocs()
    let mutable ips = ([Addr])::with_length(0)
    {
        let mutable i = 0
        while i < b.n {
            let ip = i_pv4(8, 8, 8, 8)
            ips = ips[..<0]
            {
                let mutable i = 0
                while i < 100 {
                    ips = ips.appending(ip)
                    i += 1
                }
            }
            i += 1
        }
    }
}

// Ip4i was one of the possible representations of IP that came up in
// discussions, inlining IPv4 addresses, but having an "overflow"
// interface for IPv6 or IPv6 + zone. This is here for benchmarking.
struct Ip4i {
    ip4: [byte; 4],
    flags1: byte,
    flags2: byte,
    flags3: byte,
    flags4: byte,
    ipv6: any,
}

function newip4i_v4(a: byte, b: byte, c: byte, d: byte) -> Ip4i {
    return Ip4i { ip4: ([byte; 4]) { a, b, c, d } }
}

// benchmark_i_pv4_inline benchmarks the candidate representation, ip4i.
export function benchmark_i_pv4_inline(mutable b: &testing::B) {
    b.report_allocs()
    let mutable ips = ([Ip4i])::with_length(0)
    {
        let mutable i = 0
        while i < b.n {
            let ip = newip4i_v4(8, 8, 8, 8)
            ips = ips[..<0]
            {
                let mutable i = 0
                while i < 100 {
                    ips = ips.appending(ip)
                    i += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_std_i_pv6(mutable b: &testing::B) {
    b.report_allocs()
    let mutable ips = ([net::IP])::with_length(0)
    {
        let mutable i = 0
        while i < b.n {
            let ip = net::parse_ip("2001:db8::1")
            ips = ips[..<0]
            {
                let mutable i = 0
                while i < 100 {
                    ips = ips.appending(ip)
                    i += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_i_pv6(mutable b: &testing::B) {
    b.report_allocs()
    let mutable ips = ([Addr])::with_length(0)
    {
        let mutable i = 0
        while i < b.n {
            let ip = must_ip("2001:db8::1")
            ips = ips[..<0]
            {
                let mutable i = 0
                while i < 100 {
                    ips = ips.appending(ip)
                    i += 1
                }
            }
            i += 1
        }
    }
}

export function benchmark_i_pv4_contains(mutable b: &testing::B) {
    b.report_allocs()
    let prefix = prefix_from(i_pv4(192, 168, 1, 0), 24)
    let ip = i_pv4(192, 168, 1, 1)
    {
        let mutable i = 0
        while i < b.n {
            prefix.contains(ip)
            i += 1
        }
    }
}

export function benchmark_i_pv6_contains(mutable b: &testing::B) {
    b.report_allocs()
    let prefix = must_parse_prefix("::1/128")
    let ip = must_parse_addr("::1")
    {
        let mutable i = 0
        while i < b.n {
            prefix.contains(ip)
            i += 1
        }
    }
}

let parse_bench_inputs: [struct { name: string, ip: string }] = [
    struct { name: string, ip: string } { name: "v4", ip: "192.168.1.1" },
    struct { name: string, ip: string } { name: "v6", ip: "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b" },
    struct { name: string, ip: string } { name: "v6_ellipsis", ip: "fd7a:115c::626b:430b" },
    struct { name: string, ip: string } { name: "v6_v4", ip: "::ffff:192.168.140.255" },
    struct { name: string, ip: string } { name: "v6_zone", ip: "1:2::ffff:192.168.140.255%eth1" }
]

export function benchmark_parse_addr(mutable b: &testing::B) {
    sink_intern_value = unique::make(make_addr_detail(true, "eth1"))
    for test in parse_bench_inputs {
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    (sink_ip, _) = parse_addr(test.ip)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_std_parse_ip(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    sink_std_ip = net::parse_ip(test.ip)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_addr_string(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        let ip = must_parse_addr(test.ip)
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    sink_string = ip.string()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_ip_string_expanded(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        let ip = must_parse_addr(test.ip)
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    sink_string = ip.string_expanded()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_addr_marshal_text(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        let ip = must_parse_addr(test.ip)
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    (sink_bytes, _) = ip.marshal_text()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_addr_port_string(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        let ip = must_parse_addr(test.ip)
        let ipp = addr_port_from(ip, 60000)
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    sink_string = ipp.string()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_addr_port_marshal_text(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        let ip = must_parse_addr(test.ip)
        let ipp = addr_port_from(ip, 60000)
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    (sink_bytes, _) = ipp.marshal_text()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_prefix_masking(mutable b: &testing::B) {
    let tests: [struct { name: string, ip: Addr, bits: integer }] = [
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv4 /32", ip: i_pv4(192, 0, 2, 0), bits: 32 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv4 /17", ip: i_pv4(192, 0, 2, 0), bits: 17 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv4 /0", ip: i_pv4(192, 0, 2, 0), bits: 0 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv6 /128", ip: must_ip("2001:db8::1"), bits: 128 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv6 /65", ip: must_ip("2001:db8::1"), bits: 65 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv6 /0", ip: must_ip("2001:db8::1"), bits: 0 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv6 zone /128", ip: must_ip("2001:db8::1%eth0"), bits: 128 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv6 zone /65", ip: must_ip("2001:db8::1%eth0"), bits: 65 },
        struct { name: string, ip: netip_pkg::Addr, bits: integer } { name: "IPv6 zone /0", ip: must_ip("2001:db8::1%eth0"), bits: 0 }
    ]
    for tt in tests {
        b.run(tt.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    (sink_prefix, _) = tt.ip.prefix(tt.bits)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_prefix_string(mutable b: &testing::B) {
    b.report_allocs()
    let ipp = must_parse_prefix("66.55.44.33/22")
    {
        let mutable i = 0
        while i < b.n {
            sink_string = ipp.string()
            i += 1
        }
    }
}

export function benchmark_prefix_marshal_text(mutable b: &testing::B) {
    b.report_allocs()
    let ipp = must_parse_prefix("66.55.44.33/22")
    {
        let mutable i = 0
        while i < b.n {
            (sink_bytes, _) = ipp.marshal_text()
            i += 1
        }
    }
}

export function benchmark_parse_addr_port(mutable b: &testing::B) {
    for test in parse_bench_inputs {
        let mutable ipp: string = ""
        if strings::has_prefix(test.name, "v6") {
            ipp = fmt::sprintf("[%s]:1234", test.ip)
        } else {
            ipp = fmt::sprintf("%s:1234", test.ip)
        }
        b.run(test.name, function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    (sink_addr_port, _) = parse_addr_port(ipp)
                    i += 1
                }
            }
        })
    }
}

export function test_as4(mutable t: &testing::T) {
    let tests: [struct { ip: Addr, want: [byte; 4], want_panic: boolean }] = [
        struct { ip: netip_pkg::Addr, want: [byte; 4], want_panic: boolean } { ip: must_ip("1.2.3.4"), want: ([byte; 4]) { 1, 2, 3, 4 } },
        struct { ip: netip_pkg::Addr, want: [byte; 4], want_panic: boolean } { ip: addr_from16(must_ip("1.2.3.4").as16()), want: ([byte; 4]) { 1, 2, 3, 4 } },
        struct { ip: netip_pkg::Addr, want: [byte; 4], want_panic: boolean } { ip: must_ip("0.0.0.0"), want: ([byte; 4]) { 0, 0, 0, 0 } },
        struct { ip: netip_pkg::Addr, want: [byte; 4], want_panic: boolean } { ip: Addr {}, want_panic: true },
        struct { ip: netip_pkg::Addr, want: [byte; 4], want_panic: boolean } { ip: must_ip("::1"), want_panic: true }
    ]
    let as4 = function(ip: Addr) -> (mutable v: [byte; 4], mutable got_panic: boolean) {
        defer function() {
            if recover() != nil {
                got_panic = true
                return
            }
        }()
        v = ip.as4()
        return
    }
    for (i, tt) in tests {
        let (got, got_panic) = as4(tt.ip)
        if got_panic != tt.want_panic {
            t.errorf("%d. panic on %v = %v; want %v", i, tt.ip, got_panic, tt.want_panic)
            continue
        }
        if got != tt.want {
            t.errorf("%d. %v = %v; want %v", i, tt.ip, got, tt.want)
        }
    }
}

export function test_prefix_overlaps(mutable t: &testing::T) {
    let pfx = must_prefix
    let tests: [struct { a: Prefix, b: Prefix, want: boolean }] = [
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: Prefix {}, b: pfx("1.2.0.0/16"), want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.0.0/16"), b: Prefix {}, want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("::0/3"), b: pfx("0.0.0.0/3"), want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.0.0/16"), b: pfx("1.2.0.0/16"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.0.0/16"), b: pfx("1.2.3.0/24"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.3.0/24"), b: pfx("1.2.0.0/16"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.0.0/16"), b: pfx("1.2.3.0/32"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.3.0/32"), b: pfx("1.2.0.0/16"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.3.0/32"), b: pfx("0.0.0.0/0"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("0.0.0.0/0"), b: pfx("1.2.3.0/32"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1.2.3.0/32"), b: pfx("5.5.5.5/0"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("5::1/128"), b: pfx("5::0/8"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("5::0/8"), b: pfx("5::1/128"), want: true },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("1::1/128"), b: pfx("2::2/128"), want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: pfx("0100::0/8"), b: pfx("::1/128"), want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: prefix_from(addr_from16(must_ip("1.2.0.0").as16()), 16), b: pfx("1.2.3.0/24"), want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: prefix_from(must_ip("1.2.3.4"), 33), b: pfx("1.2.3.0/24"), want: false },
        struct { a: netip_pkg::Prefix, b: netip_pkg::Prefix, want: boolean } { a: prefix_from(must_ip("2000::"), 129), b: pfx("2000::/64"), want: false }
    ]
    for (i, tt) in tests {
        {
            let got = tt.a.overlaps(tt.b)
            if got != tt.want {
                t.errorf("%d. (%v).Overlaps(%v) = %v; want %v", i, tt.a, tt.b, got, tt.want)
            }
        }
        {
            let got = tt.b.overlaps(tt.a)
            if got != tt.want {
                t.errorf("%d. (%v).Overlaps(%v) = %v; want %v", i, tt.b, tt.a, got, tt.want)
            }
        }
    }
}

let mutable sink_ip: Addr

let mutable sink_std_ip: net::IP

let mutable sink_addr_port: AddrPort

let mutable sink_prefix: Prefix

let mutable sink_prefix_slice: [Prefix]

let mutable sink_intern_value: unique::Handle<AddrDetail>

let mutable sink_ip16: [byte; 16]

let mutable sink_ip4: [byte; 4]

let mutable sink_bool: boolean

let mutable sink_string: string

let mutable sink_bytes: [byte]

let sink_udp_addr = &net::UDPAddr { ip: net::IP::with_capacity(16) }

export function test_no_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates more with -asan; see #70079")
    }
    let panic_ip = function(ip: Addr, err: Error) -> Addr {
        if err != nil {
            panic(err)
        }
        return ip
    }
    let panic_pfx = function(pfx: Prefix, err: Error) -> Prefix {
        if err != nil {
            panic(err)
        }
        return pfx
    }
    let panic_ipp = function(ipp: AddrPort, err: Error) -> AddrPort {
        if err != nil {
            panic(err)
        }
        return ipp
    }
    let test = function(name: string, f: () -> unit) {
        t.run(name, function(mutable t: &testing::T) {
            let n = testing::allocs_per_run(1000, f)
            if n != 0 {
                t.fatalf("allocs = %d; want 0", n as integer)
            }
        })
    }
    test("IPv4", function() {
        sink_ip = i_pv4(1, 2, 3, 4)
    })
    test("AddrFrom4", function() {
        sink_ip = addr_from4(([byte; 4]) { 1, 2, 3, 4 })
    })
    test("AddrFrom16", function() {
        sink_ip = addr_from16(([byte; 16])::zero())
    })
    test("ParseAddr/4", function() {
        sink_ip = panic_ip(parse_addr("1.2.3.4"))
    })
    test("ParseAddr/6", function() {
        sink_ip = panic_ip(parse_addr("::1"))
    })
    test("MustParseAddr", function() {
        sink_ip = must_parse_addr("1.2.3.4")
    })
    test("IPv6LinkLocalAllNodes", function() {
        sink_ip = i_pv6_link_local_all_nodes()
    })
    test("IPv6LinkLocalAllRouters", function() {
        sink_ip = i_pv6_link_local_all_routers()
    })
    test("IPv6Loopback", function() {
        sink_ip = i_pv6_loopback()
    })
    test("IPv6Unspecified", function() {
        sink_ip = i_pv6_unspecified()
    })
    test("Addr.IsZero", function() {
        sink_bool = must_parse_addr("1.2.3.4").is_zero()
    })
    test("Addr.BitLen", function() {
        sink_bool = must_parse_addr("1.2.3.4").bit_len() == 8
    })
    test("Addr.Zone/4", function() {
        sink_bool = must_parse_addr("1.2.3.4").zone() == ""
    })
    test("Addr.Zone/6", function() {
        sink_bool = must_parse_addr("fe80::1").zone() == ""
    })
    test("Addr.Zone/6zone", function() {
        sink_bool = must_parse_addr("fe80::1%zone").zone() == ""
    })
    test("Addr.Compare", function() {
        let a = must_parse_addr("1.2.3.4")
        let b = must_parse_addr("2.3.4.5")
        sink_bool = a.compare(b) == 0
    })
    test("Addr.Less", function() {
        let a = must_parse_addr("1.2.3.4")
        let b = must_parse_addr("2.3.4.5")
        sink_bool = a.less(b)
    })
    test("Addr.Is4", function() {
        sink_bool = must_parse_addr("1.2.3.4").is4()
    })
    test("Addr.Is6", function() {
        sink_bool = must_parse_addr("fe80::1").is6()
    })
    test("Addr.Is4In6", function() {
        sink_bool = must_parse_addr("fe80::1").is4_in6()
    })
    test("Addr.Unmap", function() {
        sink_ip = must_parse_addr("ffff::2.3.4.5").unmap()
    })
    test("Addr.WithZone", function() {
        sink_ip = must_parse_addr("fe80::1").with_zone("")
    })
    test("Addr.IsGlobalUnicast", function() {
        sink_bool = must_parse_addr("2001:db8::1").is_global_unicast()
    })
    test("Addr.IsInterfaceLocalMulticast", function() {
        sink_bool = must_parse_addr("fe80::1").is_interface_local_multicast()
    })
    test("Addr.IsLinkLocalMulticast", function() {
        sink_bool = must_parse_addr("fe80::1").is_link_local_multicast()
    })
    test("Addr.IsLinkLocalUnicast", function() {
        sink_bool = must_parse_addr("fe80::1").is_link_local_unicast()
    })
    test("Addr.IsLoopback", function() {
        sink_bool = must_parse_addr("fe80::1").is_loopback()
    })
    test("Addr.IsMulticast", function() {
        sink_bool = must_parse_addr("fe80::1").is_multicast()
    })
    test("Addr.IsPrivate", function() {
        sink_bool = must_parse_addr("fd00::1").is_private()
    })
    test("Addr.IsUnspecified", function() {
        sink_bool = i_pv6_unspecified().is_unspecified()
    })
    test("Addr.Prefix/4", function() {
        sink_prefix = panic_pfx(must_parse_addr("1.2.3.4").prefix(20))
    })
    test("Addr.Prefix/6", function() {
        sink_prefix = panic_pfx(must_parse_addr("fe80::1").prefix(64))
    })
    test("Addr.As16", function() {
        sink_ip16 = must_parse_addr("1.2.3.4").as16()
    })
    test("Addr.As4", function() {
        sink_ip4 = must_parse_addr("1.2.3.4").as4()
    })
    test("Addr.Next", function() {
        sink_ip = must_parse_addr("1.2.3.4").next()
    })
    test("Addr.Prev", function() {
        sink_ip = must_parse_addr("1.2.3.4").prev()
    })
    test("AddrPortFrom", function() {
        sink_addr_port = addr_port_from(i_pv4(1, 2, 3, 4), 22)
    })
    test("ParseAddrPort", function() {
        sink_addr_port = panic_ipp(parse_addr_port("[::1]:1234"))
    })
    test("MustParseAddrPort", function() {
        sink_addr_port = must_parse_addr_port("[::1]:1234")
    })
    test("PrefixFrom", function() {
        sink_prefix = prefix_from(i_pv4(1, 2, 3, 4), 32)
    })
    test("ParsePrefix/4", function() {
        sink_prefix = panic_pfx(parse_prefix("1.2.3.4/20"))
    })
    test("ParsePrefix/6", function() {
        sink_prefix = panic_pfx(parse_prefix("fe80::1/64"))
    })
    test("MustParsePrefix", function() {
        sink_prefix = must_parse_prefix("1.2.3.4/20")
    })
    test("Prefix.Contains", function() {
        sink_bool = must_parse_prefix("1.2.3.0/24").contains(must_parse_addr("1.2.3.4"))
    })
    test("Prefix.Overlaps", function() {
        let a = must_parse_prefix("1.2.3.0/24")
        let b = must_parse_prefix("1.2.0.0/16")
        sink_bool = a.overlaps(b)
    })
    test("Prefix.IsZero", function() {
        sink_bool = must_parse_prefix("1.2.0.0/16").is_zero()
    })
    test("Prefix.IsSingleIP", function() {
        sink_bool = must_parse_prefix("1.2.3.4/32").is_single_ip()
    })
    test("Prefix.Masked", function() {
        sink_prefix = must_parse_prefix("1.2.3.4/16").masked()
    })
}

export function test_addr_string_allocs(mutable t: &testing::T) {
    let tests: [struct { name: string, ip: Addr, want_allocs: integer }] = [
        struct { name: string, ip: netip_pkg::Addr, want_allocs: integer } { name: "zero", ip: Addr {}, want_allocs: 0 },
        struct { name: string, ip: netip_pkg::Addr, want_allocs: integer } { name: "ipv4", ip: must_parse_addr("192.168.1.1"), want_allocs: 1 },
        struct { name: string, ip: netip_pkg::Addr, want_allocs: integer } { name: "ipv6", ip: must_parse_addr("2001:db8::1"), want_allocs: 1 },
        struct { name: string, ip: netip_pkg::Addr, want_allocs: integer } { name: "ipv6+zone", ip: must_parse_addr("2001:db8::1%eth0"), want_allocs: 1 },
        struct { name: string, ip: netip_pkg::Addr, want_allocs: integer } { name: "ipv4-in-ipv6", ip: must_parse_addr("::ffff:192.168.1.1"), want_allocs: 1 },
        struct { name: string, ip: netip_pkg::Addr, want_allocs: integer } { name: "ipv4-in-ipv6+zone", ip: must_parse_addr("::ffff:192.168.1.1%eth0"), want_allocs: 1 }
    ]
    let optimization_off = testenv::optimization_off()
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            if optimization_off and strings::has_prefix(tc.name, "ipv4-in-ipv6") {
                t.skipf("skipping on %v", testenv::builder())
            }
            let allocs = testing::allocs_per_run(1000, function() {
                sink_string = tc.ip.string()
            }) as integer
            if allocs != tc.want_allocs {
                t.errorf("allocs=%d, want %d", allocs, tc.want_allocs)
            }
        })
    }
}

export function test_prefix_string(mutable t: &testing::T) {
    let tests: [struct { ipp: Prefix, want: string }] = [struct { ipp: netip_pkg::Prefix, want: string } { ipp: Prefix {}, want: "invalid Prefix" }, struct { ipp: netip_pkg::Prefix, want: string } { ipp: prefix_from(Addr {}, 8), want: "invalid Prefix" }, struct { ipp: netip_pkg::Prefix, want: string } { ipp: prefix_from(must_parse_addr("1.2.3.4"), 88), want: "invalid Prefix" }]
    for tt in tests {
        {
            let got = tt.ipp.string()
            if got != tt.want {
                t.errorf("(%#v).String() = %q want %q", tt.ipp, got, tt.want)
            }
        }
    }
}

export function test_addr_port_string(mutable t: &testing::T) {
    let tests: [struct { ipp: AddrPort, want: string }] = [
        struct { ipp: netip_pkg::AddrPort, want: string } { ipp: must_parse_addr_port("127.0.0.1:80"), want: "127.0.0.1:80" },
        struct { ipp: netip_pkg::AddrPort, want: string } { ipp: must_parse_addr_port("[0000::0]:8080"), want: "[::]:8080" },
        struct { ipp: netip_pkg::AddrPort, want: string } { ipp: must_parse_addr_port("[FFFF::1]:8080"), want: "[ffff::1]:8080" },
        struct { ipp: netip_pkg::AddrPort, want: string } { ipp: AddrPort {}, want: "invalid AddrPort" },
        struct { ipp: netip_pkg::AddrPort, want: string } { ipp: addr_port_from(Addr {}, 80), want: "invalid AddrPort" }
    ]
    for tt in tests {
        {
            let got = tt.ipp.string()
            if got != tt.want {
                t.errorf("(%#v).String() = %q want %q", tt.ipp, got, tt.want)
            }
        }
    }
}

export function test_as_slice(mutable t: &testing::T) {
    let tests: [struct { in: Addr, want: [byte] }] = [struct { in: netip_pkg::Addr, want: [byte] } { in: Addr {}, want: nil }, struct { in: netip_pkg::Addr, want: [byte] } { in: must_ip("1.2.3.4"), want: [1, 2, 3, 4] }, struct { in: netip_pkg::Addr, want: [byte] } { in: must_ip("ffff::1"), want: [0xff, 0xff, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1] }]
    for test in tests {
        let got = test.in.as_slice()
        if not bytes::equal(got, test.want) {
            t.errorf("%v.AsSlice() = %v want %v", test.in, got, test.want)
        }
    }
}

let mutable sink16: [byte; 16]

export function benchmark_as16(b: &testing::B) {
    let addr = must_parse_addr("1::10")
    {
        let mutable i = 0
        while i < b.n {
            sink16 = addr.as16()
            i += 1
        }
    }
}

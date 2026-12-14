// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/fuzz_test.go
module netip_test

import bytes
import encoding
import fmt
import net
import net.netip as .
import reflect
import strings
import testing

let corpus = [
    "0.0.0.0", "192.168.140.255", "010.000.015.001", "000001.00000002.00000003.000000004",
    "::ffff:1.2.03.4", "::", "::1", "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b",
    "fd7a:115c::626b:430b", "fd7a:115c:a1e0:ab12:4843:cd96::",
    "fd7a:115c:a1e0:ab12:4843:cd96:626b::", "fd7a:115c:a1e0:ab12:4843:cd96:626b:0",
    "fd7a:115c:a1e0::4843:cd96:626b:430b", "fd7a:115c:a1e0:0:4843:cd96:626b:430b",
    "::ffff:192.168.140.255", "::ffff:192.168.140.255",
    "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b%eth0", "1:2::ffff:192.168.140.255%eth1",
    "1:2::ffff:c0a8:8cff%eth1", "FD9E:1A04:F01D::1", "fd9e:1a04:f01d::1", "", "bad", "1234",
    "1.2.3.4%eth0", ".1.2.3", "1.2.3.", "1..2.3", "1.2.3.4.5", "0300.0250.0214.0377",
    "0xc0.0xa8.0x8c.0xff", "192.168.12345", "127.0.1", "192.1234567", "127.1", "192.168.300.1",
    "192.168.0.1.5.6", "1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8:9", "1:2:3:4::5:6:7:8", "fe801::1",
    "fe80:tail:scal:e::", "fe80::1%", "::ffff:0:0%0",
    "ffff:ffff:ffff:ffff:ffff:ffff:ffff:192.168.140.255",
    "ffff::ffff:ffff:ffff:ffff:ffff:ffff:192.168.140.255", "::ffff:192.168.140.bad",
    "fe80::1::1", "fe80:1?:1", "fe80:", "1.2.3.4:51820",
    "[fd7a:115c:a1e0:ab12:4843:cd96:626b:430b]:80", "[::ffff:c000:0280]:65535",
    "[::ffff:c000:0280%eth0]:1", "1.2.3.4/24", "fd7a:115c:a1e0:ab12:4843:cd96:626b:430b/118",
    "::ffff:c000:0280/96", "::ffff:c000:0280%eth0/37"
]

export function fuzz_parse(mutable f: &testing::F) {
    for seed in corpus {
        f.add(seed)
    }
    f.fuzz(function(mutable t: &testing::T, s: string) {
        let (ip, _) = parse_addr(s)
        check_string_parse_round_trip(t, ip, parse_addr)
        check_encoding(t, ip)
        if not strings::contains(s, "%") {
            let stdip = net::parse_ip(s)
            if not ip.is_valid() != (stdip == nil) {
                t.common.errorf("ParseAddr zero != net.ParseIP nil: ip=%q stdip=%q", ip, stdip)
            }
            if ip.is_valid() and not ip.is4_in6() {
                let (buf, mutable err) = ip.marshal_text()
                if err != nil {
                    t.common.fatal(err)
                }
                let mutable buf2: [byte] = nil
                (buf2, err) = stdip.marshal_text()
                if err != nil {
                    t.common.fatal(err)
                }
                if not bytes::equal(buf, buf2) {
                    t.common.errorf("Addr.MarshalText() != net.IP.MarshalText(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.string() != stdip.string() {
                    t.common.errorf("Addr.String() != net.IP.String(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_global_unicast() != stdip.is_global_unicast() {
                    t.common.errorf("Addr.IsGlobalUnicast() != net.IP.IsGlobalUnicast(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_interface_local_multicast() != stdip.is_interface_local_multicast() {
                    t.common.errorf("Addr.IsInterfaceLocalMulticast() != net.IP.IsInterfaceLocalMulticast(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_link_local_multicast() != stdip.is_link_local_multicast() {
                    t.common.errorf("Addr.IsLinkLocalMulticast() != net.IP.IsLinkLocalMulticast(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_link_local_unicast() != stdip.is_link_local_unicast() {
                    t.common.errorf("Addr.IsLinkLocalUnicast() != net.IP.IsLinkLocalUnicast(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_loopback() != stdip.is_loopback() {
                    t.common.errorf("Addr.IsLoopback() != net.IP.IsLoopback(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_multicast() != stdip.is_multicast() {
                    t.common.errorf("Addr.IsMulticast() != net.IP.IsMulticast(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_private() != stdip.is_private() {
                    t.common.errorf("Addr.IsPrivate() != net.IP.IsPrivate(): ip=%q stdip=%q", ip, stdip)
                }
                if ip.is_unspecified() != stdip.is_unspecified() {
                    t.common.errorf("Addr.IsUnspecified() != net.IP.IsUnspecified(): ip=%q stdip=%q", ip, stdip)
                }
            }
        }
        if ip.is_valid() and ip.next().is_valid() and ip.next().prev() != ip {
            t.common.errorf(".Next.Prev did not round trip: ip=%q .next=%q .next.prev=%q", ip, ip.next(), ip.next().prev())
        }
        if ip.is_valid() and ip.prev().is_valid() and ip.prev().next() != ip {
            t.common.errorf(".Prev.Next did not round trip: ip=%q .prev=%q .prev.next=%q", ip, ip.prev(), ip.prev().next())
        }
        let (mutable port, mutable err) = parse_addr_port(s)
        if err == nil {
            check_string_parse_round_trip(t, port, parse_addr_port)
            check_encoding(t, port)
        }
        port = addr_port_from(ip, 80)
        check_string_parse_round_trip(t, port, parse_addr_port)
        check_encoding(t, port)
        let mutable ipp = netip::Prefix {}
        (ipp, err) = parse_prefix(s)
        if err == nil {
            check_string_parse_round_trip(t, ipp, parse_prefix)
            check_encoding(t, ipp)
        }
        ipp = prefix_from(ip, 8)
        check_string_parse_round_trip(t, ipp, parse_prefix)
        check_encoding(t, ipp)
    })
}

// check_text_marshaler checks that x's MarshalText and UnmarshalText functions round trip correctly.
function check_text_marshaler(mutable t: &testing::T, x: encoding::TextMarshaler) {
    let (buf, mutable err) = x.marshal_text()
    if err != nil {
        t.common.fatal(err)
    }
    let y = assert_as<encoding::TextUnmarshaler>(reflect::new(reflect::type_of(x)).interface())
    err = y.unmarshal_text(buf)
    if err != nil {
        t.common.logf("(%v).MarshalText() = %q", x, buf)
        t.common.fatalf("(%T).UnmarshalText(%q) = %v", y, buf, err)
    }
    let e = reflect::value_of(y).elem().interface()
    if not reflect::deep_equal(x, e) {
        t.common.logf("(%v).MarshalText() = %q", x, buf)
        t.common.logf("(%T).UnmarshalText(%q) = %v", y, buf, y)
        t.common.fatalf("MarshalText/UnmarshalText failed to round trip: %#v != %#v", x, e)
    }
    let mutable buf2: [byte] = nil
    (buf2, err) = (assert_as<encoding::TextMarshaler>(y)).marshal_text()
    if err != nil {
        t.common.logf("(%v).MarshalText() = %q", x, buf)
        t.common.logf("(%T).UnmarshalText(%q) = %v", y, buf, y)
        t.common.fatalf("failed to MarshalText a second time: %v", err)
    }
    if not bytes::equal(buf, buf2) {
        t.common.logf("(%v).MarshalText() = %q", x, buf)
        t.common.logf("(%T).UnmarshalText(%q) = %v", y, buf, y)
        t.common.logf("(%v).MarshalText() = %q", y, buf2)
        t.common.fatalf("second MarshalText differs from first: %q != %q", buf, buf2)
    }
}

// check_binary_marshaler checks that x's MarshalText and UnmarshalText functions round trip correctly.
function check_binary_marshaler(mutable t: &testing::T, x: encoding::BinaryMarshaler) {
    let (buf, mutable err) = x.marshal_binary()
    if err != nil {
        t.common.fatal(err)
    }
    let y = assert_as<encoding::BinaryUnmarshaler>(reflect::new(reflect::type_of(x)).interface())
    err = y.unmarshal_binary(buf)
    if err != nil {
        t.common.logf("(%v).MarshalBinary() = %q", x, buf)
        t.common.fatalf("(%T).UnmarshalBinary(%q) = %v", y, buf, err)
    }
    let e = reflect::value_of(y).elem().interface()
    if not reflect::deep_equal(x, e) {
        t.common.logf("(%v).MarshalBinary() = %q", x, buf)
        t.common.logf("(%T).UnmarshalBinary(%q) = %v", y, buf, y)
        t.common.fatalf("MarshalBinary/UnmarshalBinary failed to round trip: %#v != %#v", x, e)
    }
    let mutable buf2: [byte] = nil
    (buf2, err) = (assert_as<encoding::BinaryMarshaler>(y)).marshal_binary()
    if err != nil {
        t.common.logf("(%v).MarshalBinary() = %q", x, buf)
        t.common.logf("(%T).UnmarshalBinary(%q) = %v", y, buf, y)
        t.common.fatalf("failed to MarshalBinary a second time: %v", err)
    }
    if not bytes::equal(buf, buf2) {
        t.common.logf("(%v).MarshalBinary() = %q", x, buf)
        t.common.logf("(%T).UnmarshalBinary(%q) = %v", y, buf, y)
        t.common.logf("(%v).MarshalBinary() = %q", y, buf2)
        t.common.fatalf("second MarshalBinary differs from first: %q != %q", buf, buf2)
    }
}

function check_text_marshal_matches_string(mutable t: &testing::T, x: NetipType) {
    let (buf, err) = x.marshal_text()
    if err != nil {
        t.common.fatal(err)
    }
    let str = x.string()
    if buf as string != str {
        t.common.fatalf("%v: MarshalText = %q, String = %q", x, buf, str)
    }
}

interface AppendMarshaler extends encoding::TextMarshaler {
    function append_to(_: [byte]) -> [byte]
}

// check_text_marshal_matches_append_to checks that x's MarshalText matches x's AppendTo.
function check_text_marshal_matches_append_to(mutable t: &testing::T, x: AppendMarshaler) {
    let (buf, err) = x.marshal_text()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf2 = ([byte])::with_capacity(buf.length())
    buf2 = x.append_to(buf2)
    if not bytes::equal(buf, buf2) {
        t.common.fatalf("%v: MarshalText = %q, AppendTo = %q", x, buf, buf2)
    }
}

interface NetipType extends encoding::BinaryMarshaler, encoding::TextMarshaler, fmt::Stringer {
    function is_valid() -> boolean
}

interface NetipTypeCmp extends Comparable, NetipType {}

// check_string_parse_round_trip checks that x's String method and the provided parse function can round trip correctly.
function check_string_parse_round_trip<P: NetipTypeCmp>(mutable t: &testing::T, x: P, parse: (string) -> (P, Error)) {
    if not x.is_valid() {
        return
    }
    let s = x.string()
    let (y, err) = parse(s)
    if err != nil {
        t.common.fatalf("s=%q err=%v", s, err)
    }
    if x != y {
        t.common.fatalf("%T round trip identity failure: s=%q x=%#v y=%#v", x, s, x, y)
    }
    let s2 = y.string()
    if s != s2 {
        t.common.fatalf("%T String round trip identity failure: s=%#v s2=%#v", x, s, s2)
    }
}

function check_encoding(t: &testing::T, x: NetipType) {
    if x.is_valid() {
        check_text_marshaler(t, x)
        check_binary_marshaler(t, x)
        check_text_marshal_matches_string(t, x)
    }
    {
        let (am, ok) = try_as<AppendMarshaler>(x)
        if ok {
            check_text_marshal_matches_append_to(t, am)
        }
    }
}

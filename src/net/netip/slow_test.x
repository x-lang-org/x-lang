// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/netip/slow_test.go
module netip_test

import fmt
import net.netip as .
import strconv
import strings

// zeros is a slice of eight stringified zeros. It's used in
// parseIPSlow to construct slices of specific amounts of zero fields,
// from 1 to 8.
let zeros = ["0", "0", "0", "0", "0", "0", "0", "0"]

// parse_ip_slow is like ParseIP, but aims for readability above
// speed. It's the reference implementation for correctness checking
// and against which we measure optimized parsers.
// parseIPSlow understands the following forms of IP addresses:
// - Regular IPv4: 1.2.3.4
// - IPv4 with many leading zeros: 0000001.0000002.0000003.0000004
// - Regular IPv6: 1111:2222:3333:4444:5555:6666:7777:8888
// - IPv6 with many leading zeros: 00000001:0000002:0000003:0000004:0000005:0000006:0000007:0000008
// - IPv6 with zero blocks elided: 1111:2222::7777:8888
// - IPv6 with trailing 32 bits expressed as IPv4: 1111:2222:3333:4444:5555:6666:77.77.88.88
// It does not process the following IP address forms, which have been
// varyingly accepted by some programs due to an under-specification
// of the shapes of IPv4 addresses:
// - IPv4 as a single 32-bit uint: 4660 (same as "1.2.3.4")
// - IPv4 with octal numbers: 0300.0250.0.01 (same as "192.168.0.1")
// - IPv4 with hex numbers: 0xc0.0xa8.0x0.0x1 (same as "192.168.0.1")
// - IPv4 in "class-B style": 1.2.52 (same as "1.2.3.4")
// - IPv4 in "class-A style": 1.564 (same as "1.2.3.4")
function parse_ip_slow(mutable s: string) -> (Addr, Error) {
    let mutable zone: string = ""
    let mutable fs = strings::split(s, "%")
    when fs.length() is {
        1 => {
        }
        2 => {
            (s, zone) = (fs[0], fs[1])
            if zone == "" {
                return (Addr {}, fmt::errorf("netaddr.ParseIP(%q): no zone after zone specifier", s))
            }
        }
        _ => {
            return (Addr {}, fmt::errorf("netaddr.ParseIP(%q): too many zone specifiers", s))
        }
    }
    if strings::count(s, ":") == 0 {
        if zone != "" {
            return (Addr {}, fmt::errorf("netaddr.ParseIP(%q): IPv4 addresses cannot have a zone", s))
        }
        return parse_i_pv4_slow(s)
    }
    let (normal, err) = normalize_i_pv6_slow(s)
    if err != nil {
        return (Addr {}, err)
    }
    fs = strings::split(normal, ":")
    if fs.length() != 8 {
        return (Addr {}, fmt::errorf("netaddr.ParseIP(%q): wrong size address", s))
    }
    let mutable ret: [byte; 16] = ([byte; 16])::zero()
    for (i, f) in fs {
        let (a, b, err) = parse_word(f)
        if err != nil {
            return (Addr {}, err)
        }
        ret[i * 2] = a
        ret[i * 2 + 1] = b
    }
    return (addr_from16(ret).with_zone(zone), nil)
}

// normalize_i_pv6_slow expands s, which is assumed to be an IPv6
// address, to its canonical text form.
// The canonical form of an IPv6 address is 8 colon-separated fields,
// where each field should be a hex value from 0 to ffff. This
// function does not verify the contents of each field.
// This function performs two transformations:
// - The last 32 bits of an IPv6 address may be represented in
// IPv4-style dotted quad form, as in 1:2:3:4:5:6:7.8.9.10. That
// address is transformed to its hex equivalent,
// e.g. 1:2:3:4:5:6:708:90a.
// - An address may contain one "::", which expands into as many
// 16-bit blocks of zeros as needed to make the address its correct
// full size. For example, fe80::1:2 expands to fe80:0:0:0:0:0:1:2.
// Both short forms may be present in a single address,
// e.g. fe80::1.2.3.4.
function normalize_i_pv6_slow(orig: string) -> (string, Error) {
    let mutable s = orig
    let i = strings::last_index(s, ":")
    if i == -1 {
        return ("", fmt::errorf("netaddr.ParseIP(%q): invalid IP address", orig))
    }
    if strings::contains(s[i + 1..], ".") {
        let (ip, err) = parse_i_pv4_slow(s[i + 1..])
        if err != nil {
            return ("", err)
        }
        let a4 = ip.as4()
        s = fmt::sprintf("%s:%02x%02x:%02x%02x", s[..<i], a4[0], a4[1], a4[2], a4[3])
    }
    let mutable fs = strings::split(s, "::")
    when fs.length() is {
        1 => {
        }
        2 => {
            let lhs = fs[0]
            let rhs = fs[1]
            let mutable nblocks = strings::count(lhs, ":") + strings::count(rhs, ":")
            if lhs != "" {
                nblocks += 1
            }
            if rhs != "" {
                nblocks += 1
            }
            if nblocks > 7 {
                return ("", fmt::errorf("netaddr.ParseIP(%q): address too long", orig))
            }
            fs = nil
            if lhs != "" {
                fs = fs.appending(lhs)
            }
            fs = fs.extend(zeros[..<8 - nblocks])
            if rhs != "" {
                fs = fs.appending(rhs)
            }
            s = strings::join(fs, ":")
        }
        _ => {
            return ("", fmt::errorf("netaddr.ParseIP(%q): invalid IP address", orig))
        }
    }
    return (s, nil)
}

// parse_i_pv4_slow parses and returns an IPv4 address in dotted quad
// form, e.g. "192.168.0.1". It is slow but easy to read, and the
// reference implementation against which we compare faster
// implementations for correctness.
function parse_i_pv4_slow(s: string) -> (Addr, Error) {
    let fs = strings::split(s, ".")
    if fs.length() != 4 {
        return (Addr {}, fmt::errorf("netaddr.ParseIP(%q): invalid IP address", s))
    }
    let mutable ret: [byte; 4] = ([byte; 4])::zero()
    for i in 0..<ret.length() {
        let (val, err) = strconv::parse_uint(fs[i], 10, 8)
        if err != nil {
            return (Addr {}, err)
        }
        ret[i] = val as uint8
    }
    return (addr_from4(([byte; 4]) { ret[0], ret[1], ret[2], ret[3] }), nil)
}

// parse_word converts a 16-bit hex string into its corresponding
// two-byte value.
function parse_word(s: string) -> (byte, byte, Error) {
    if s.length() > 4 {
        return (0, 0, fmt::errorf("parseWord(%q): invalid word", s))
    }
    let (ret, err) = strconv::parse_uint(s, 16, 16)
    if err != nil {
        return (0, 0, err)
    }
    return ((ret >> 8) as uint8, ret as uint8, nil)
}

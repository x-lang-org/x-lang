// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

// Translated from go1.27.5 src/net/addrselect_test.go
module net

import net.netip
import reflect
import testing

export function test_sort_by_rfc6724(mutable t: &testing::T) {
    let tests: [struct { in: [IPAddr], srcs: [netip::Addr], want: [IPAddr], reverse: boolean }] = [struct { in: [IPAddr], srcs: [netip::Addr], want: [IPAddr], reverse: boolean } {
        in: [IPAddr { ip: parse_ip("2001:db8:1::1") }, IPAddr { ip: parse_ip("198.51.100.121") }],
        srcs: [netip::must_parse_addr("2001:db8:1::2"), netip::must_parse_addr("169.254.13.78")],
        want: [IPAddr { ip: parse_ip("2001:db8:1::1") }, IPAddr { ip: parse_ip("198.51.100.121") }],
        reverse: true,
    }, struct { in: [IPAddr], srcs: [netip::Addr], want: [IPAddr], reverse: boolean } {
        in: [IPAddr { ip: parse_ip("2001:db8:1::1") }, IPAddr { ip: parse_ip("198.51.100.121") }],
        srcs: [netip::must_parse_addr("fe80::1"), netip::must_parse_addr("198.51.100.117")],
        want: [IPAddr { ip: parse_ip("198.51.100.121") }, IPAddr { ip: parse_ip("2001:db8:1::1") }],
        reverse: true,
    }, struct { in: [IPAddr], srcs: [netip::Addr], want: [IPAddr], reverse: boolean } {
        in: [IPAddr { ip: parse_ip("2001:db8:1::1") }, IPAddr { ip: parse_ip("10.1.2.3") }],
        srcs: [netip::must_parse_addr("2001:db8:1::2"), netip::must_parse_addr("10.1.2.4")],
        want: [IPAddr { ip: parse_ip("2001:db8:1::1") }, IPAddr { ip: parse_ip("10.1.2.3") }],
        reverse: true,
    }, struct { in: [IPAddr], srcs: [netip::Addr], want: [IPAddr], reverse: boolean } {
        in: [IPAddr { ip: parse_ip("2001:db8:1::1") }, IPAddr { ip: parse_ip("fe80::1") }],
        srcs: [netip::must_parse_addr("2001:db8:1::2"), netip::must_parse_addr("fe80::2")],
        want: [IPAddr { ip: parse_ip("fe80::1") }, IPAddr { ip: parse_ip("2001:db8:1::1") }],
        reverse: true,
    }, struct { in: [IPAddr], srcs: [netip::Addr], want: [IPAddr], reverse: boolean } {
        in: [
            IPAddr { ip: parse_ip("54.83.193.112") }, IPAddr { ip: parse_ip("184.72.238.214") },
            IPAddr { ip: parse_ip("23.23.172.185") }, IPAddr { ip: parse_ip("75.101.148.21") },
            IPAddr { ip: parse_ip("23.23.134.56") }, IPAddr { ip: parse_ip("23.21.50.150") }
        ],
        srcs: [
            netip::must_parse_addr("10.2.3.4"), netip::must_parse_addr("10.2.3.4"),
            netip::must_parse_addr("10.2.3.4"), netip::must_parse_addr("10.2.3.4"),
            netip::must_parse_addr("10.2.3.4"), netip::must_parse_addr("10.2.3.4")
        ],
        want: [
            IPAddr { ip: parse_ip("54.83.193.112") }, IPAddr { ip: parse_ip("184.72.238.214") },
            IPAddr { ip: parse_ip("23.23.172.185") }, IPAddr { ip: parse_ip("75.101.148.21") },
            IPAddr { ip: parse_ip("23.23.134.56") }, IPAddr { ip: parse_ip("23.21.50.150") }
        ],
        reverse: false,
    }]
    for (i, tt) in tests {
        let mutable in_copy = ([IPAddr])::with_length(tt.in.length())
        in_copy.copy_from(tt.in)
        let mutable src_copy = ([netip::Addr])::with_length(tt.in.length())
        src_copy.copy_from(tt.srcs)
        sort_by_rfc6724with_srcs(in_copy, src_copy)
        if not reflect::deep_equal(in_copy, tt.want) {
            t.errorf("test %d:\nin = %s\ngot: %s\nwant: %s\n", i, tt.in, in_copy, tt.want)
        }
        if tt.reverse {
            in_copy.copy_from(tt.in)
            src_copy.copy_from(tt.srcs)
            {
                let mutable j = 0
                while j < in_copy.length() / 2 {
                    let k = in_copy.length() - j - 1
                    (in_copy[j], in_copy[k]) = (in_copy[k], in_copy[j])
                    (src_copy[j], src_copy[k]) = (src_copy[k], src_copy[j])
                    j += 1
                }
            }
            sort_by_rfc6724with_srcs(in_copy, src_copy)
            if not reflect::deep_equal(in_copy, tt.want) {
                t.errorf("test %d, starting backwards:\nin = %s\ngot: %s\nwant: %s\n", i, tt.in, in_copy, tt.want)
            }
        }
    }
}

export function test_rfc6724_policy_table_order(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < rfc6724policy_table.length() - 1 {
            if not (rfc6724policy_table[i].prefix.bits() >= rfc6724policy_table[i + 1].prefix.bits()) {
                t.errorf("rfc6724policyTable item number %d sorted in wrong order = %d bits, next item = %d bits;", i, rfc6724policy_table[i].prefix.bits(), rfc6724policy_table[i + 1].prefix.bits())
            }
            i += 1
        }
    }
}

export function test_rfc6724_policy_table_content(mutable t: &testing::T) {
    let expected_rfc6724policy_table: PolicyTable = [
        PolicyTableEntry { prefix: netip::must_parse_prefix("::1/128"), precedence: 50, label: 0 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("::ffff:0:0/96"), precedence: 35, label: 4 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("::/96"), precedence: 1, label: 3 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("2001::/32"), precedence: 5, label: 5 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("2002::/16"), precedence: 30, label: 2 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("3ffe::/16"), precedence: 1, label: 12 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("fec0::/10"), precedence: 1, label: 11 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("fc00::/7"), precedence: 3, label: 13 },
        PolicyTableEntry { prefix: netip::must_parse_prefix("::/0"), precedence: 40, label: 1 }
    ]
    if not reflect::deep_equal(rfc6724policy_table, expected_rfc6724policy_table) {
        t.errorf("rfc6724policyTable has wrong contend = %v; want %v", rfc6724policy_table, expected_rfc6724policy_table)
    }
}

export function test_rfc6724_policy_table_classify(mutable t: &testing::T) {
    let tests: [struct { ip: netip::Addr, want: PolicyTableEntry }] = [struct { ip: netip::Addr, want: PolicyTableEntry } { ip: netip::must_parse_addr("127.0.0.1"), want: PolicyTableEntry { prefix: netip::must_parse_prefix("::ffff:0:0/96"), precedence: 35, label: 4 } }, struct { ip: netip::Addr, want: PolicyTableEntry } { ip: netip::must_parse_addr("2601:645:8002:a500:986f:1db8:c836:bd65"), want: PolicyTableEntry { prefix: netip::must_parse_prefix("::/0"), precedence: 40, label: 1 } }, struct { ip: netip::Addr, want: PolicyTableEntry } { ip: netip::must_parse_addr("::1"), want: PolicyTableEntry { prefix: netip::must_parse_prefix("::1/128"), precedence: 50, label: 0 } }, struct { ip: netip::Addr, want: PolicyTableEntry } { ip: netip::must_parse_addr("2002::ab12"), want: PolicyTableEntry { prefix: netip::must_parse_prefix("2002::/16"), precedence: 30, label: 2 } }]
    for (i, tt) in tests {
        let got = rfc6724policy_table.classify(tt.ip)
        if not reflect::deep_equal(got, tt.want) {
            t.errorf("%d. Classify(%s) = %v; want %v", i, tt.ip, got, tt.want)
        }
    }
}

export function test_rfc6724_classify_scope(mutable t: &testing::T) {
    let tests: [struct { ip: netip::Addr, want: Scope }] = [
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("127.0.0.1"), want: SCOPE_LINK_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("::1"), want: SCOPE_LINK_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("169.254.1.2"), want: SCOPE_LINK_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("fec0::1"), want: SCOPE_SITE_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("8.8.8.8"), want: SCOPE_GLOBAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("ff02::"), want: SCOPE_LINK_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("ff05::"), want: SCOPE_SITE_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("ff04::"), want: SCOPE_ADMIN_LOCAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::must_parse_addr("ff0e::"), want: SCOPE_GLOBAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::addr_from16(([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xe0, 0, 0, 0 }), want: SCOPE_GLOBAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::addr_from16(([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xe0, 2, 2, 2 }), want: SCOPE_GLOBAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::addr_from4(([byte; 4]) { 0xe0, 0, 0, 0 }), want: SCOPE_GLOBAL },
        struct { ip: netip::Addr, want: Scope } { ip: netip::addr_from4(([byte; 4]) { 0xe0, 2, 2, 2 }), want: SCOPE_GLOBAL }
    ]
    for (i, tt) in tests {
        let got = classify_scope(tt.ip)
        if got != tt.want {
            t.errorf("%d. classifyScope(%s) = %x; want %x", i, tt.ip, got, tt.want)
        }
    }
}

export function test_rfc6724_common_prefix_length(mutable t: &testing::T) {
    let tests: [struct { a: netip::Addr, b: IP, want: integer }] = [
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::must_parse_addr("fe80::1"), b: parse_ip("fe80::2"), want: 64 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::must_parse_addr("fe81::1"), b: parse_ip("fe80::2"), want: 15 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::must_parse_addr("127.0.0.1"), b: parse_ip("fe80::1"), want: 0 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 3, 4 }), b: [1, 2, 3, 4], want: 32 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 255, 255 }), b: [1, 2, 0, 0], want: 16 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 127, 255 }), b: [1, 2, 0, 0], want: 17 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 63, 255 }), b: [1, 2, 0, 0], want: 18 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 31, 255 }), b: [1, 2, 0, 0], want: 19 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 15, 255 }), b: [1, 2, 0, 0], want: 20 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 7, 255 }), b: [1, 2, 0, 0], want: 21 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 3, 255 }), b: [1, 2, 0, 0], want: 22 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 1, 255 }), b: [1, 2, 0, 0], want: 23 },
        struct { a: netip::Addr, b: IP, want: integer } { a: netip::addr_from4(([byte; 4]) { 1, 2, 0, 255 }), b: [1, 2, 0, 0], want: 24 }
    ]
    for (i, tt) in tests {
        let got = common_prefix_len(tt.a, tt.b)
        if got != tt.want {
            t.errorf("%d. commonPrefixLen(%s, %s) = %d; want %d", i, tt.a, tt.b, got, tt.want)
        }
    }
}

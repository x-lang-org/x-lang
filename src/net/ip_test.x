// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/ip_test.go
module net

import bytes
import math.rand
import reflect
import runtime
import testing

let parse_ip_tests: [struct { in: string, out: IP }] = [
    struct { in: string, out: IP } { in: "127.0.1.2", out: i_pv4(127, 0, 1, 2) },
    struct { in: string, out: IP } { in: "127.0.0.1", out: i_pv4(127, 0, 0, 1) },
    struct { in: string, out: IP } { in: "::ffff:127.1.2.3", out: i_pv4(127, 1, 2, 3) },
    struct { in: string, out: IP } { in: "::ffff:7f01:0203", out: i_pv4(127, 1, 2, 3) },
    struct { in: string, out: IP } { in: "0:0:0:0:0000:ffff:127.1.2.3", out: i_pv4(127, 1, 2, 3) },
    struct { in: string, out: IP } { in: "0:0:0:0::ffff:127.1.2.3", out: i_pv4(127, 1, 2, 3) },
    struct { in: string, out: IP } { in: "2001:4860:0:2001::68", out: [0x20, 0x01, 0x48, 0x60, 0, 0, 0x20, 0x01, 0, 0, 0, 0, 0, 0, 0x00, 0x68] },
    struct { in: string, out: IP } { in: "2001:4860:0000:2001:0000:0000:0000:0068", out: [0x20, 0x01, 0x48, 0x60, 0, 0, 0x20, 0x01, 0, 0, 0, 0, 0, 0, 0x00, 0x68] },
    struct { in: string, out: IP } { in: "-0.0.0.0", out: nil },
    struct { in: string, out: IP } { in: "0.-1.0.0", out: nil },
    struct { in: string, out: IP } { in: "0.0.-2.0", out: nil },
    struct { in: string, out: IP } { in: "0.0.0.-3", out: nil },
    struct { in: string, out: IP } { in: "127.0.0.256", out: nil },
    struct { in: string, out: IP } { in: "abc", out: nil },
    struct { in: string, out: IP } { in: "123:", out: nil },
    struct { in: string, out: IP } { in: "fe80::1%lo0", out: nil },
    struct { in: string, out: IP } { in: "fe80::1%911", out: nil },
    struct { in: string, out: IP } { in: "", out: nil },
    struct { in: string, out: IP } { in: "0:0:0:0:000000:ffff:127.1.2.3", out: nil },
    struct { in: string, out: IP } { in: "0:0:0:0:00000:ffff:127.1.2.3", out: nil },
    struct { in: string, out: IP } { in: "a1:a2:a3:a4::b1:b2:b3:b4", out: nil },
    struct { in: string, out: IP } { in: "127.001.002.003", out: nil },
    struct { in: string, out: IP } { in: "::ffff:127.001.002.003", out: nil },
    struct { in: string, out: IP } { in: "123.000.000.000", out: nil },
    struct { in: string, out: IP } { in: "1.2..4", out: nil },
    struct { in: string, out: IP } { in: "0123.0.0.1", out: nil }
]

export function test_parse_ip(mutable t: &testing::T) {
    for tt in parse_ip_tests {
        {
            let out = parse_ip(tt.in)
            if not reflect::deep_equal(out, tt.out) {
                t.errorf("ParseIP(%q) = %v, want %v", tt.in, out, tt.out)
            }
        }
        if tt.in == "" {
            continue
        }
        let mutable out: IP = nil
        {
            let err = out.unmarshal_text(tt.in as [byte])
            if not reflect::deep_equal(out, tt.out) or (tt.out == nil) != (err != nil) {
                t.errorf("IP.UnmarshalText(%q) = %v, %v, want %v", tt.in, out, err, tt.out)
            }
        }
    }
}

export function test_lookup_with_ip(mutable t: &testing::T) {
    let (_, mutable err) = lookup_ip("")
    if err == nil {
        t.errorf("LookupIP(\"\") succeeded, should fail")
    }
    (_, err) = lookup_host("")
    if err == nil {
        t.errorf("LookupIP(\"\") succeeded, should fail")
    }
    for tt in parse_ip_tests {
        if tt.out != nil {
            let (addrs, err) = lookup_host(tt.in)
            if addrs.length() != 1 or addrs[0] != tt.in or err != nil {
                t.errorf("LookupHost(%q) = %v, %v, want %v, nil", tt.in, addrs, err, ([string]) { tt.in })
            }
        } else if not testing::short() {
            let (addrs, err) = lookup_host(tt.in)
            if err == nil {
                t.logf("warning: LookupHost(%q) = %v, want error", tt.in, addrs)
            }
        }
        if tt.out != nil {
            let (ips, err) = lookup_ip(tt.in)
            if ips.length() != 1 or not reflect::deep_equal(ips[0], tt.out) or err != nil {
                t.errorf("LookupIP(%q) = %v, %v, want %v, nil", tt.in, ips, err, ([IP]) { tt.out })
            }
        } else if not testing::short() {
            let (ips, err) = lookup_ip(tt.in)
            if err == nil {
                t.logf("warning: LookupIP(%q) = %v, want error", tt.in, ips)
            }
        }
    }
}

export function benchmark_parse_ip(b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    {
        let mutable i = 0
        while i < b.n {
            for tt in parse_ip_tests {
                parse_ip(tt.in)
            }
            i += 1
        }
    }
}

export function benchmark_parse_ip_valid_i_pv4(b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    {
        let mutable i = 0
        while i < b.n {
            parse_ip("192.0.2.1")
            i += 1
        }
    }
}

export function benchmark_parse_ip_valid_i_pv6(b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    {
        let mutable i = 0
        while i < b.n {
            parse_ip("2001:DB8::1")
            i += 1
        }
    }
}

// Issue 6339
export function test_marshal_empty_ip(mutable t: &testing::T) {
    for in in [nil, "" as [byte]] {
        let mutable out: IP = [1, 2, 3, 4]
        {
            let err = out.unmarshal_text(in)
            if err != nil or out != nil {
                t.errorf("UnmarshalText(%v) = %v, %v; want nil, nil", in, out, err)
            }
        }
    }
    let ip: IP = nil
    let (mutable got, mutable err) = ip.marshal_text()
    if err != nil {
        t.fatal(err)
    }
    if not reflect::deep_equal(got, "" as [byte]) {
        t.errorf("got %#v, want []byte(\"\")", got)
    }
    let buf = ([byte])::with_length(4)
    (got, err) = ip.append_text(buf)
    if err != nil {
        t.fatal(err)
    }
    if not reflect::deep_equal(got, "\x00\x00\x00\x00" as [byte]) {
        t.errorf("got %#v, want []byte(\"\\x00\\x00\\x00\\x00\")", got)
    }
}

let ip_string_tests: [&struct { in: IP, str: string, byt: [byte], error: Error }] = [&struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [192, 0, 2, 1],
    str: "192.0.2.1",
    byt: "192.0.2.1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0, 0, 0, 0],
    str: "0.0.0.0",
    byt: "0.0.0.0" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 192, 0, 2, 1],
    str: "192.0.2.1",
    byt: "192.0.2.1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 0, 0, 0, 0],
    str: "0.0.0.0",
    byt: "0.0.0.0" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0, 0x1, 0x23, 0, 0x12, 0, 0x1],
    str: "2001:db8::123:12:1",
    byt: "2001:db8::123:12:1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x1],
    str: "2001:db8::1",
    byt: "2001:db8::1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0x1, 0, 0, 0, 0x1, 0, 0, 0, 0x1],
    str: "2001:db8:0:1:0:1:0:1",
    byt: "2001:db8:0:1:0:1:0:1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0x1, 0, 0, 0, 0x1, 0, 0, 0, 0x1, 0, 0],
    str: "2001:db8:1:0:1:0:1:0",
    byt: "2001:db8:1:0:1:0:1:0" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0, 0, 0, 0, 0, 0, 0, 0x1, 0, 0, 0, 0, 0, 0x1],
    str: "2001::1:0:0:1",
    byt: "2001::1:0:0:1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0x1, 0, 0, 0, 0, 0, 0],
    str: "2001:db8:0:0:1::",
    byt: "2001:db8:0:0:1::" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0x1, 0, 0, 0, 0, 0, 0x1],
    str: "2001:db8::1:0:0:1",
    byt: "2001:db8::1:0:0:1" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0xa, 0, 0xb, 0, 0xc, 0, 0xd],
    str: "2001:db8::a:b:c:d",
    byt: "2001:db8::a:b:c:d" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: i_pv6unspecified,
    str: "::",
    byt: "::" as [byte],
    error: nil,
}, &struct { in: IP, str: string, byt: [byte], error: Error } { in: nil, str: "<nil>", byt: nil, error: nil }, &struct { in: IP, str: string, byt: [byte], error: Error } {
    in: [0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef],
    str: "?0123456789abcdef",
    byt: nil,
    error: &AddrError { err: "invalid IP address", addr: "0123456789abcdef" },
}]

export function test_ip_string(mutable t: &testing::T) {
    for tt in ip_string_tests {
        {
            let out = tt.in.string()
            if out != tt.str {
                t.errorf("IP.String(%v) = %q, want %q", tt.in, out, tt.str)
            }
        }
        {
            let (out, err) = tt.in.marshal_text()
            if not bytes::equal(out, tt.byt) or not reflect::deep_equal(err, tt.error) {
                t.errorf("IP.MarshalText(%v) = %v, %v, want %v, %v", tt.in, out, err, tt.byt, tt.error)
            }
        }
        let buf = ([byte])::with_length_and_capacity(4, 32)
        {
            let (out, err) = tt.in.append_text(buf)
            if not bytes::equal(out[4..], tt.byt) or not reflect::deep_equal(err, tt.error) {
                t.errorf("IP.AppendText(%v) = %v, %v, want %v, %v", tt.in, out[4..], err, tt.byt, tt.error)
            }
        }
    }
}

export function test_ip_append_text_no_allocs(mutable t: &testing::T) {
    for tt in ip_string_tests[..<ip_string_tests.length() - 1] {
        let allocs = testing::allocs_per_run(1000, function() {
            let buf = ([byte])::with_capacity(64)
            (_, _) = tt.in.append_text(buf)
        }) as integer
        if allocs != 0 {
            t.errorf("IP(%q) AppendText allocs: %d times, want 0", tt.in, allocs)
        }
    }
}

export function benchmark_ip_marshal_text(mutable b: &testing::B) {
    b.run("IPv4", function(mutable b: &testing::B) {
        b.report_allocs()
        b.reset_timer()
        let ip: IP = [192, 0, 2, 1]
        for _ in 0..<b.n {
            (_, _) = ip.marshal_text()
        }
    })
    b.run("IPv6", function(mutable b: &testing::B) {
        b.report_allocs()
        b.reset_timer()
        let ip: IP = [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0xa, 0, 0xb, 0, 0xc, 0, 0xd]
        for _ in 0..<b.n {
            (_, _) = ip.marshal_text()
        }
    })
    b.run("IPv6_long", function(mutable b: &testing::B) {
        b.report_allocs()
        b.reset_timer()
        let ip: IP = [253, 122, 17, 92, 161, 224, 171, 18, 72, 67, 205, 150, 98, 107, 67, 11]
        for _ in 0..<b.n {
            (_, _) = ip.marshal_text()
        }
    })
}

let mutable sink: string

export function benchmark_ip_string(mutable b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    b.run("IPv4", function(b: &testing::B) {
        benchmark_ip_string_inner(b, I_PV4LEN)
    })
    b.run("IPv6", function(b: &testing::B) {
        benchmark_ip_string_inner(b, I_PV6LEN)
    })
}

function benchmark_ip_string_inner(mutable b: &testing::B, size: integer) {
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            for tt in ip_string_tests {
                if tt.in != nil and tt.in.length() == size {
                    sink = tt.in.string()
                }
            }
            i += 1
        }
    }
}

let ip_mask_tests: [struct { in: IP, mask: IPMask, out: IP }] = [
    struct { in: IP, mask: IPMask, out: IP } { in: i_pv4(192, 168, 1, 127), mask: i_pv4_mask(255, 255, 255, 128), out: i_pv4(192, 168, 1, 0) },
    struct { in: IP, mask: IPMask, out: IP } { in: i_pv4(192, 168, 1, 127), mask: parse_ip("255.255.255.192") as IPMask, out: i_pv4(192, 168, 1, 64) },
    struct { in: IP, mask: IPMask, out: IP } { in: i_pv4(192, 168, 1, 127), mask: parse_ip("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffe0") as IPMask, out: i_pv4(192, 168, 1, 96) },
    struct { in: IP, mask: IPMask, out: IP } { in: i_pv4(192, 168, 1, 127), mask: i_pv4_mask(255, 0, 255, 0), out: i_pv4(192, 0, 1, 0) },
    struct { in: IP, mask: IPMask, out: IP } { in: parse_ip("2001:db8::1"), mask: parse_ip("ffff:ff80::") as IPMask, out: parse_ip("2001:d80::") },
    struct { in: IP, mask: IPMask, out: IP } { in: parse_ip("2001:db8::1"), mask: parse_ip("f0f0:0f0f::") as IPMask, out: parse_ip("2000:d08::") }
]

export function test_ip_mask(mutable t: &testing::T) {
    for tt in ip_mask_tests {
        {
            let out = tt.in.mask(tt.mask)
            if out == nil or not tt.out.equal(out) {
                t.errorf("IP(%v).Mask(%v) = %v, want %v", tt.in, tt.mask, out, tt.out)
            }
        }
    }
}

let ip_mask_string_tests: [struct { in: IPMask, out: string }] = [
    struct { in: IPMask, out: string } { in: i_pv4_mask(255, 255, 255, 240), out: "fffffff0" },
    struct { in: IPMask, out: string } { in: i_pv4_mask(255, 0, 128, 0), out: "ff008000" },
    struct { in: IPMask, out: string } { in: parse_ip("ffff:ff80::") as IPMask, out: "ffffff80000000000000000000000000" },
    struct { in: IPMask, out: string } { in: parse_ip("ef00:ff80::cafe:0") as IPMask, out: "ef00ff800000000000000000cafe0000" },
    struct { in: IPMask, out: string } { in: nil, out: "<nil>" }
]

export function test_ip_mask_string(mutable t: &testing::T) {
    for tt in ip_mask_string_tests {
        {
            let out = tt.in.string()
            if out != tt.out {
                t.errorf("IPMask.String(%v) = %q, want %q", tt.in, out, tt.out)
            }
        }
    }
}

export function benchmark_ip_mask_string(b: &testing::B) {
    test_hook_uninstaller.do(uninstall_test_hooks)
    {
        let mutable i = 0
        while i < b.n {
            for tt in ip_mask_string_tests {
                sink = tt.in.string()
            }
            i += 1
        }
    }
}

let parse_cidr_tests: [struct { in: string, ip: IP, net: &IPNet, err: Error }] = [struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "135.104.0.0/32",
    ip: i_pv4(135, 104, 0, 0),
    net: &IPNet { ip: i_pv4(135, 104, 0, 0), mask: i_pv4_mask(255, 255, 255, 255) },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "0.0.0.0/24",
    ip: i_pv4(0, 0, 0, 0),
    net: &IPNet { ip: i_pv4(0, 0, 0, 0), mask: i_pv4_mask(255, 255, 255, 0) },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "135.104.0.0/24",
    ip: i_pv4(135, 104, 0, 0),
    net: &IPNet { ip: i_pv4(135, 104, 0, 0), mask: i_pv4_mask(255, 255, 255, 0) },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "135.104.0.1/32",
    ip: i_pv4(135, 104, 0, 1),
    net: &IPNet { ip: i_pv4(135, 104, 0, 1), mask: i_pv4_mask(255, 255, 255, 255) },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "135.104.0.1/24",
    ip: i_pv4(135, 104, 0, 1),
    net: &IPNet { ip: i_pv4(135, 104, 0, 0), mask: i_pv4_mask(255, 255, 255, 0) },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "::1/128",
    ip: parse_ip("::1"),
    net: &IPNet { ip: parse_ip("::1"), mask: parse_ip("ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/127",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2345::"), mask: parse_ip("ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffe") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/65",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2345::"), mask: parse_ip("ffff:ffff:ffff:ffff:8000::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/64",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2345::"), mask: parse_ip("ffff:ffff:ffff:ffff::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/63",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2345::"), mask: parse_ip("ffff:ffff:ffff:fffe::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/33",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2345::"), mask: parse_ip("ffff:ffff:8000::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/32",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2345::"), mask: parse_ip("ffff:ffff::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2344::/31",
    ip: parse_ip("abcd:2344::"),
    net: &IPNet { ip: parse_ip("abcd:2344::"), mask: parse_ip("ffff:fffe::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2300::/24",
    ip: parse_ip("abcd:2300::"),
    net: &IPNet { ip: parse_ip("abcd:2300::"), mask: parse_ip("ffff:ff00::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "abcd:2345::/24",
    ip: parse_ip("abcd:2345::"),
    net: &IPNet { ip: parse_ip("abcd:2300::"), mask: parse_ip("ffff:ff00::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "2001:DB8::/48",
    ip: parse_ip("2001:DB8::"),
    net: &IPNet { ip: parse_ip("2001:DB8::"), mask: parse_ip("ffff:ffff:ffff::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "2001:DB8::1/48",
    ip: parse_ip("2001:DB8::1"),
    net: &IPNet { ip: parse_ip("2001:DB8::"), mask: parse_ip("ffff:ffff:ffff::") as IPMask },
    err: nil,
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "192.168.1.1/255.255.255.0",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "192.168.1.1/255.255.255.0" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "192.168.1.1/35",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "192.168.1.1/35" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "2001:db8::1/-1",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "2001:db8::1/-1" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "2001:db8::1/-0",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "2001:db8::1/-0" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "-0.0.0.0/32",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "-0.0.0.0/32" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "0.-1.0.0/32",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "0.-1.0.0/32" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "0.0.-2.0/32",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "0.0.-2.0/32" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "0.0.0.-3/32",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "0.0.0.-3/32" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "0.0.0.0/-0",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "0.0.0.0/-0" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "127.000.000.001/32",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "127.000.000.001/32" },
}, struct { in: string, ip: IP, net: &IPNet, err: Error } {
    in: "",
    ip: nil,
    net: nil,
    err: &ParseError { type: "CIDR address", text: "" },
}]

export function test_parse_cidr(mutable t: &testing::T) {
    for tt in parse_cidr_tests {
        let (ip, net, err) = parse_cidr(tt.in)
        if not reflect::deep_equal(err, tt.err) {
            t.errorf("ParseCIDR(%q) = %v, %v; want %v, %v", tt.in, ip, net, tt.ip, tt.net)
        }
        if err == nil and (not tt.ip.equal(ip) or not tt.net.ip.equal(net.ip) or not reflect::deep_equal(net.mask, tt.net.mask)) {
            t.errorf("ParseCIDR(%q) = %v, {%v, %v}; want %v, {%v, %v}", tt.in, ip, net.ip, net.mask, tt.ip, tt.net.ip, tt.net.mask)
        }
    }
}

let ip_net_contains_tests: [struct { ip: IP, net: &IPNet, ok: boolean }] = [
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: i_pv4(172, 16, 1, 1), net: &IPNet { ip: i_pv4(172, 16, 0, 0), mask: cidr_mask(12, 32) }, ok: true },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: i_pv4(172, 24, 0, 1), net: &IPNet { ip: i_pv4(172, 16, 0, 0), mask: cidr_mask(13, 32) }, ok: false },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: i_pv4(192, 168, 0, 3), net: &IPNet { ip: i_pv4(192, 168, 0, 0), mask: i_pv4_mask(0, 0, 255, 252) }, ok: true },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: i_pv4(192, 168, 0, 4), net: &IPNet { ip: i_pv4(192, 168, 0, 0), mask: i_pv4_mask(0, 255, 0, 252) }, ok: false },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: parse_ip("2001:db8:1:2::1"), net: &IPNet { ip: parse_ip("2001:db8:1::"), mask: cidr_mask(47, 128) }, ok: true },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: parse_ip("2001:db8:1:2::1"), net: &IPNet { ip: parse_ip("2001:db8:2::"), mask: cidr_mask(47, 128) }, ok: false },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: parse_ip("2001:db8:1:2::1"), net: &IPNet { ip: parse_ip("2001:db8:1::"), mask: parse_ip("ffff:0:ffff::") as IPMask }, ok: true },
    struct { ip: IP, net: &IPNet, ok: boolean } { ip: parse_ip("2001:db8:1:2::1"), net: &IPNet { ip: parse_ip("2001:db8:1::"), mask: parse_ip("0:0:0:ffff::") as IPMask }, ok: false }
]

export function test_ip_net_contains(mutable t: &testing::T) {
    for tt in ip_net_contains_tests {
        {
            let ok = tt.net.contains(tt.ip)
            if ok != tt.ok {
                t.errorf("IPNet(%v).Contains(%v) = %v, want %v", tt.net, tt.ip, ok, tt.ok)
            }
        }
    }
}

let ip_net_string_tests: [struct { in: &IPNet, out: string }] = [
    struct { in: &IPNet, out: string } { in: &IPNet { ip: i_pv4(192, 168, 1, 0), mask: cidr_mask(26, 32) }, out: "192.168.1.0/26" },
    struct { in: &IPNet, out: string } { in: &IPNet { ip: i_pv4(192, 168, 1, 0), mask: i_pv4_mask(255, 0, 255, 0) }, out: "192.168.1.0/ff00ff00" },
    struct { in: &IPNet, out: string } { in: &IPNet { ip: parse_ip("2001:db8::"), mask: cidr_mask(55, 128) }, out: "2001:db8::/55" },
    struct { in: &IPNet, out: string } { in: &IPNet { ip: parse_ip("2001:db8::"), mask: parse_ip("8000:f123:0:cafe::") as IPMask }, out: "2001:db8::/8000f1230000cafe0000000000000000" },
    struct { in: &IPNet, out: string } { in: nil, out: "<nil>" }
]

export function test_ip_net_string(mutable t: &testing::T) {
    for tt in ip_net_string_tests {
        {
            let out = tt.in.string()
            if out != tt.out {
                t.errorf("IPNet.String(%v) = %q, want %q", tt.in, out, tt.out)
            }
        }
    }
}

let cidr_mask_tests: [struct { ones: integer, bits: integer, out: IPMask }] = [
    struct { ones: integer, bits: integer, out: IPMask } { ones: 0, bits: 32, out: i_pv4_mask(0, 0, 0, 0) },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 12, bits: 32, out: i_pv4_mask(255, 240, 0, 0) },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 24, bits: 32, out: i_pv4_mask(255, 255, 255, 0) },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 32, bits: 32, out: i_pv4_mask(255, 255, 255, 255) },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 0, bits: 128, out: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 4, bits: 128, out: [0xf0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 48, bits: 128, out: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 128, bits: 128, out: [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff] },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 33, bits: 32, out: nil },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 32, bits: 33, out: nil },
    struct { ones: integer, bits: integer, out: IPMask } { ones: -1, bits: 128, out: nil },
    struct { ones: integer, bits: integer, out: IPMask } { ones: 128, bits: -1, out: nil }
]

export function test_cidr_mask(mutable t: &testing::T) {
    for tt in cidr_mask_tests {
        {
            let out = cidr_mask(tt.ones, tt.bits)
            if not reflect::deep_equal(out, tt.out) {
                t.errorf("CIDRMask(%v, %v) = %v, want %v", tt.ones, tt.bits, out, tt.out)
            }
        }
    }
}

let v4addr: IP = [192, 168, 0, 1]

let v4mappedv6addr: IP = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 192, 168, 0, 1]

let v6addr: IP = [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0, 0x1, 0x23, 0, 0x12, 0, 0x1]

let v4mask: IPMask = [255, 255, 255, 0]

let v4mappedv6mask: IPMask = [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 255, 255, 255, 0]

let v6mask: IPMask = [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0, 0, 0, 0, 0]

let badaddr: IP = [192, 168, 0]

let badmask: IPMask = [255, 255, 0]

let v4maskzero: IPMask = [0, 0, 0, 0]

let network_number_and_mask_tests: [struct { in: IPNet, out: IPNet }] = [
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4addr, mask: v4mask }, out: IPNet { ip: v4addr, mask: v4mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4addr, mask: v4mappedv6mask }, out: IPNet { ip: v4addr, mask: v4mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4mappedv6addr, mask: v4mappedv6mask }, out: IPNet { ip: v4addr, mask: v4mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4mappedv6addr, mask: v6mask }, out: IPNet { ip: v4addr, mask: v4maskzero } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4addr, mask: v6mask }, out: IPNet { ip: v4addr, mask: v4maskzero } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v6addr, mask: v6mask }, out: IPNet { ip: v6addr, mask: v6mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v6addr, mask: v4mappedv6mask }, out: IPNet { ip: v6addr, mask: v4mappedv6mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v6addr, mask: v4mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4addr, mask: badmask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v4mappedv6addr, mask: badmask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: v6addr, mask: badmask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: badaddr, mask: v4mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: badaddr, mask: v4mappedv6mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: badaddr, mask: v6mask } },
    struct { in: IPNet, out: IPNet } { in: IPNet { ip: badaddr, mask: badmask } }
]

export function test_network_number_and_mask(mutable t: &testing::T) {
    for tt in network_number_and_mask_tests {
        let (ip, m) = network_number_and_mask(&tt.in)
        let out = &IPNet { ip: ip, mask: m }
        if not reflect::deep_equal(&tt.out, out) {
            t.errorf("networkNumberAndMask(%v) = %v, want %v", tt.in, out, &tt.out)
        }
    }
}

export function test_split_host_port(mutable t: &testing::T) {
    for tt in [
        struct { host_port: string, host: string, port: string } { host_port: "localhost:http", host: "localhost", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: "localhost:80", host: "localhost", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: "localhost%lo0:http", host: "localhost%lo0", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: "localhost%lo0:80", host: "localhost%lo0", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: "[localhost%lo0]:http", host: "localhost%lo0", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: "[localhost%lo0]:80", host: "localhost%lo0", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: "127.0.0.1:http", host: "127.0.0.1", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: "127.0.0.1:80", host: "127.0.0.1", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: "[::1]:http", host: "::1", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: "[::1]:80", host: "::1", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: "[::1%lo0]:http", host: "::1%lo0", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: "[::1%lo0]:80", host: "::1%lo0", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: ":http", host: "", port: "http" },
        struct { host_port: string, host: string, port: string } { host_port: ":80", host: "", port: "80" },
        struct { host_port: string, host: string, port: string } { host_port: "golang.org:", host: "golang.org", port: "" },
        struct { host_port: string, host: string, port: string } { host_port: "127.0.0.1:", host: "127.0.0.1", port: "" },
        struct { host_port: string, host: string, port: string } { host_port: "[::1]:", host: "::1", port: "" },
        struct { host_port: string, host: string, port: string } { host_port: "golang.org:https%foo", host: "golang.org", port: "https%foo" }
    ] {
        {
            let (host, port, err) = split_host_port(tt.host_port)
            if host != tt.host or port != tt.port or err != nil {
                t.errorf("SplitHostPort(%q) = %q, %q, %v; want %q, %q, nil", tt.host_port, host, port, err, tt.host, tt.port)
            }
        }
    }
    for tt in [
        struct { host_port: string, err: string } { host_port: "golang.org", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "127.0.0.1", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "[::1]", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "[fe80::1%lo0]", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "[localhost%lo0]", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "localhost%lo0", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "::1", err: "too many colons in address" },
        struct { host_port: string, err: string } { host_port: "fe80::1%lo0", err: "too many colons in address" },
        struct { host_port: string, err: string } { host_port: "fe80::1%lo0:80", err: "too many colons in address" },
        struct { host_port: string, err: string } { host_port: "[foo:bar]", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "[foo:bar]baz", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "[foo]bar:baz", err: "missing port in address" },
        struct { host_port: string, err: string } { host_port: "[foo]:[bar]:baz", err: "too many colons in address" },
        struct { host_port: string, err: string } { host_port: "[foo]:[bar]baz", err: "unexpected '[' in address" },
        struct { host_port: string, err: string } { host_port: "foo[bar]:baz", err: "unexpected '[' in address" },
        struct { host_port: string, err: string } { host_port: "foo]bar:baz", err: "unexpected ']' in address" }
    ] {
        {
            let (host, port, err) = split_host_port(tt.host_port)
            if err == nil {
                t.errorf("SplitHostPort(%q) should have failed", tt.host_port)
            } else {
                let e = assert_as<&AddrError>(err)
                if e.err != tt.err {
                    t.errorf("SplitHostPort(%q) = _, _, %q; want %q", tt.host_port, e.err, tt.err)
                }
                if host != "" or port != "" {
                    t.errorf("SplitHostPort(%q) = %q, %q, err; want %q, %q, err on failure", tt.host_port, host, port, "", "")
                }
            }
        }
    }
}

export function test_join_host_port(mutable t: &testing::T) {
    for tt in [
        struct { host: string, port: string, host_port: string } { host: "localhost", port: "http", host_port: "localhost:http" },
        struct { host: string, port: string, host_port: string } { host: "localhost", port: "80", host_port: "localhost:80" },
        struct { host: string, port: string, host_port: string } { host: "localhost%lo0", port: "http", host_port: "localhost%lo0:http" },
        struct { host: string, port: string, host_port: string } { host: "localhost%lo0", port: "80", host_port: "localhost%lo0:80" },
        struct { host: string, port: string, host_port: string } { host: "127.0.0.1", port: "http", host_port: "127.0.0.1:http" },
        struct { host: string, port: string, host_port: string } { host: "127.0.0.1", port: "80", host_port: "127.0.0.1:80" },
        struct { host: string, port: string, host_port: string } { host: "::1", port: "http", host_port: "[::1]:http" },
        struct { host: string, port: string, host_port: string } { host: "::1", port: "80", host_port: "[::1]:80" },
        struct { host: string, port: string, host_port: string } { host: "::1%lo0", port: "http", host_port: "[::1%lo0]:http" },
        struct { host: string, port: string, host_port: string } { host: "::1%lo0", port: "80", host_port: "[::1%lo0]:80" },
        struct { host: string, port: string, host_port: string } { host: "", port: "http", host_port: ":http" },
        struct { host: string, port: string, host_port: string } { host: "", port: "80", host_port: ":80" },
        struct { host: string, port: string, host_port: string } { host: "golang.org", port: "", host_port: "golang.org:" },
        struct { host: string, port: string, host_port: string } { host: "127.0.0.1", port: "", host_port: "127.0.0.1:" },
        struct { host: string, port: string, host_port: string } { host: "::1", port: "", host_port: "[::1]:" },
        struct { host: string, port: string, host_port: string } { host: "golang.org", port: "https%foo", host_port: "golang.org:https%foo" }
    ] {
        {
            let host_port = join_host_port(tt.host, tt.port)
            if host_port != tt.host_port {
                t.errorf("JoinHostPort(%q, %q) = %q; want %q", tt.host, tt.port, host_port, tt.host_port)
            }
        }
    }
}

let ip_addr_family_tests: [struct { in: IP, af4: boolean, af6: boolean }] = [
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4bcast, af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4allsys, af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4allrouter, af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4zero, af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4(224, 0, 0, 1), af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4(127, 0, 0, 1), af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv4(240, 0, 0, 1), af4: true, af6: false },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv6unspecified, af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv6loopback, af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv6interfacelocalallnodes, af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv6linklocalallnodes, af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: i_pv6linklocalallrouters, af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: parse_ip("ff05::a:b:c:d"), af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: parse_ip("fe80::1:2:3:4"), af4: false, af6: true },
    struct { in: IP, af4: boolean, af6: boolean } { in: parse_ip("2001:db8::123:12:1"), af4: false, af6: true }
]

export function test_ip_addr_family(mutable t: &testing::T) {
    for tt in ip_addr_family_tests {
        {
            let af = tt.in.to4() != nil
            if af != tt.af4 {
                t.errorf("verifying IPv4 address family for %q = %v, want %v", tt.in, af, tt.af4)
            }
        }
        {
            let af = tt.in.length() == I_PV6LEN and tt.in.to4() == nil
            if af != tt.af6 {
                t.errorf("verifying IPv6 address family for %q = %v, want %v", tt.in, af, tt.af6)
            }
        }
    }
}

let ip_addr_scope_tests: [struct { scope: (IP) -> boolean, in: IP, ok: boolean }] = [
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_unspecified, in: i_pv4zero, ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_unspecified, in: i_pv4(127, 0, 0, 1), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_unspecified, in: i_pv6unspecified, ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_unspecified, in: i_pv6interfacelocalallnodes, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_unspecified, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_loopback, in: i_pv4(127, 0, 0, 1), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_loopback, in: i_pv4(127, 255, 255, 254), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_loopback, in: i_pv4(128, 1, 2, 3), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_loopback, in: i_pv6loopback, ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_loopback, in: i_pv6linklocalallrouters, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_loopback, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: i_pv4(224, 0, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: i_pv4(239, 0, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: i_pv4(240, 0, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: i_pv6linklocalallnodes, ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: [0xff, 0x05, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: [0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_multicast, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_interface_local_multicast, in: i_pv4(224, 0, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_interface_local_multicast, in: i_pv4(0xff, 0x01, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_interface_local_multicast, in: i_pv6interfacelocalallnodes, ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_interface_local_multicast, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_multicast, in: i_pv4(224, 0, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_multicast, in: i_pv4(239, 0, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_multicast, in: i_pv4(0xff, 0x02, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_multicast, in: i_pv6linklocalallrouters, ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_multicast, in: [0xff, 0x05, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_multicast, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_unicast, in: i_pv4(169, 254, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_unicast, in: i_pv4(169, 255, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_unicast, in: i_pv4(0xfe, 0x80, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_unicast, in: [0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_unicast, in: [0xfe, 0xc0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_link_local_unicast, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: i_pv4(240, 0, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: i_pv4(232, 0, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: i_pv4(169, 254, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: i_pv4bcast, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: [0x20, 0x1, 0xd, 0xb8, 0, 0, 0, 0, 0, 0, 0x1, 0x23, 0, 0x12, 0, 0x1], ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: [0xfe, 0x80, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: [0xff, 0x05, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_global_unicast, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: nil, ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(1, 1, 1, 1), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(9, 255, 255, 255), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(10, 0, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(10, 255, 255, 255), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(11, 0, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 15, 255, 255), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 16, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 16, 255, 255), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 23, 18, 255), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 31, 255, 255), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 31, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(172, 32, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(192, 167, 255, 255), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(192, 168, 0, 0), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(192, 168, 255, 255), ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: i_pv4(192, 169, 0, 0), ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: [0xfb, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], ok: false },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: [0xfc, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: [0xfc, 0xff, 0x12, 0, 0, 0, 0, 0x44, 0, 0, 0, 0, 0, 0, 0, 0], ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: [0xfd, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], ok: true },
    struct { scope: (IP) -> boolean, in: IP, ok: boolean } { scope: IP::is_private, in: [0xfe, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], ok: false }
]

function name(f: any) -> string {
    return runtime::func_for_pc(reflect::value_of(f).pointer()).name()
}

export function test_ip_addr_scope(mutable t: &testing::T) {
    for tt in ip_addr_scope_tests {
        {
            let ok = tt.scope(tt.in)
            if ok != tt.ok {
                t.errorf("%s(%q) = %v, want %v", name(tt.scope), tt.in, ok, tt.ok)
            }
        }
        let ip = tt.in.to4()
        if ip == nil {
            continue
        }
        {
            let ok = tt.scope(ip)
            if ok != tt.ok {
                t.errorf("%s(%q) = %v, want %v", name(tt.scope), ip, ok, tt.ok)
            }
        }
    }
}

export function benchmark_ip_equal(mutable b: &testing::B) {
    b.run("IPv4", function(b: &testing::B) {
        benchmark_ip_equal_inner(b, I_PV4LEN)
    })
    b.run("IPv6", function(b: &testing::B) {
        benchmark_ip_equal_inner(b, I_PV6LEN)
    })
}

function benchmark_ip_equal_inner(b: &testing::B, size: integer) {
    let mutable ips = ([IP])::with_length(1000)
    for i in 0..<ips.length() {
        ips[i] = IP::with_length(size)
        rand::read(ips[i])
    }
    {
        let mutable i = 0
        while i < b.n / 2 {
            let x = ips[i % ips.length()]
            let y = ips[i % ips.length()]
            x.equal(y)
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < b.n / 2 {
            let x = ips[i % ips.length()]
            let y = ips[(i + 1) % ips.length()]
            x.equal(y)
            i += 1
        }
    }
}

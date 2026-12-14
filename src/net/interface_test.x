// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_test.go
module net

import fmt
import reflect
import runtime
import testing

// loopback_interface returns an available logical network interface
// for loopback tests. It returns nil if no suitable interface is
// found.
function loopback_interface() -> &Interface {
    let (ift, err) = interfaces()
    if err != nil {
        return nil
    }
    for ifi in ift {
        if ifi.flags & FLAG_LOOPBACK != 0 and ifi.flags & FLAG_UP != 0 {
            return &ifi
        }
    }
    return nil
}

// ipv6_link_local_unicast_addr returns an IPv6 link-local unicast address
// on the given network interface for tests. It returns "" if no
// suitable address is found.
function ipv6_link_local_unicast_addr(mutable ifi: &Interface) -> string {
    if ifi == nil {
        return ""
    }
    let (ifat, err) = ifi.addrs()
    if err != nil {
        return ""
    }
    for ifa in ifat {
        {
            let (ifa, ok) = try_as<&IPNet>(ifa)
            if ok {
                if ifa.ip.to4() == nil and ifa.ip.is_link_local_unicast() {
                    return ifa.ip.string()
                }
            }
        }
    }
    return ""
}

export function test_interfaces(mutable t: &testing::T) {
    let (ift, err) = interfaces()
    if err != nil {
        t.fatal(err)
    }
    for ifi in ift {
        let (ifxi, err) = interface_by_index(ifi.index)
        if err != nil {
            t.fatal(err)
        }
        when runtime::GOOS is {
            "solaris" | "illumos" => {
                if ifxi.index != ifi.index {
                    t.errorf("got %v; want %v", ifxi, ifi)
                }
            }
            _ => {
                if not reflect::deep_equal(ifxi, &ifi) {
                    t.errorf("got %v; want %v", ifxi, ifi)
                }
            }
        }
        if ifi.name != "" {
            let (ifxn, err) = interface_by_name(ifi.name)
            if err != nil {
                t.fatal(err)
            }
            if not reflect::deep_equal(ifxn, &ifi) {
                t.errorf("got %v; want %v", ifxn, ifi)
            }
        }
        t.logf("%s: flags=%v index=%d mtu=%d hwaddr=%v", ifi.name, ifi.flags, ifi.index, ifi.mtu, ifi.hardware_addr)
    }
}

export function test_interface_addrs(mutable t: &testing::T) {
    let (ift, mutable err) = interfaces()
    if err != nil {
        t.fatal(err)
    }
    let if_stats = interface_stats(ift)
    let mutable ifat: [Addr] = nil
    (ifat, err) = interface_addrs()
    if err != nil {
        t.fatal(err)
    }
    let mutable uni_stats: &RouteStats = nil
    (uni_stats, err) = validate_interface_unicast_addrs(ifat)
    if err != nil {
        t.fatal(err)
    }
    {
        let err = check_unicast_stats(if_stats, uni_stats)
        if err != nil {
            t.fatal(err)
        }
    }
}

export function test_interface_unicast_addrs(mutable t: &testing::T) {
    let (ift, err) = interfaces()
    if err != nil {
        t.fatal(err)
    }
    let if_stats = interface_stats(ift)
    if err != nil {
        t.fatal(err)
    }
    let mutable uni_stats = RouteStats {}
    for ifi in ift {
        let (ifat, mutable err) = ifi.addrs()
        if err != nil {
            t.fatal(ifi, err)
        }
        let mutable stats: &RouteStats = nil
        (stats, err) = validate_interface_unicast_addrs(ifat)
        if err != nil {
            t.fatal(ifi, err)
        }
        uni_stats.ipv4 += stats.ipv4
        uni_stats.ipv6 += stats.ipv6
    }
    {
        let err = check_unicast_stats(if_stats, &uni_stats)
        if err != nil {
            t.fatal(err)
        }
    }
}

export function test_interface_multicast_addrs(mutable t: &testing::T) {
    let (ift, mutable err) = interfaces()
    if err != nil {
        t.fatal(err)
    }
    let if_stats = interface_stats(ift)
    let mutable ifat: [Addr] = nil
    (ifat, err) = interface_addrs()
    if err != nil {
        t.fatal(err)
    }
    let mutable uni_stats: &RouteStats = nil
    (uni_stats, err) = validate_interface_unicast_addrs(ifat)
    if err != nil {
        t.fatal(err)
    }
    let mutable multi_stats = RouteStats {}
    for ifi in ift {
        let (ifmat, mutable err) = ifi.multicast_addrs()
        if err != nil {
            t.fatal(ifi, err)
        }
        let mutable stats: &RouteStats = nil
        (stats, err) = validate_interface_multicast_addrs(ifmat)
        if err != nil {
            t.fatal(ifi, err)
        }
        multi_stats.ipv4 += stats.ipv4
        multi_stats.ipv6 += stats.ipv6
    }
    {
        let err = check_multicast_stats(if_stats, uni_stats, &multi_stats)
        if err != nil {
            t.fatal(err)
        }
    }
}

struct IfStats {
    loop: integer,
    other: integer,
}

function interface_stats(ift: [Interface]) -> &IfStats {
    let mutable stats = IfStats {}
    for ifi in ift {
        if ifi.flags & FLAG_UP != 0 {
            if ifi.flags & FLAG_LOOPBACK != 0 {
                stats.loop += 1
            } else {
                stats.other += 1
            }
        }
    }
    return &stats
}

struct RouteStats {
    ipv4: integer,
    ipv6: integer,
}

function validate_interface_unicast_addrs(ifat: [Addr]) -> (&RouteStats, Error) {
    let mutable stats = &RouteStats {}
    for ifa in ifat {
        {
            let ifa = ifa
            when ifa is {
                &IPNet as ifa => {
                    if ifa == nil or ifa.ip == nil or ifa.ip.is_multicast() or ifa.mask == nil {
                        return (nil, fmt::errorf("unexpected value: %#v", ifa))
                    }
                    if ifa.ip.length() != I_PV6LEN {
                        return (nil, fmt::errorf("should be internal representation either IPv6 or IPv4-mapped IPv6 address: %#v", ifa))
                    }
                    let (prefix_len, max_prefix_len) = ifa.mask.size()
                    if ifa.ip.to4() != nil {
                        if 0 >= prefix_len or prefix_len > 8 * I_PV4LEN or max_prefix_len != 8 * I_PV4LEN {
                            return (nil, fmt::errorf("unexpected prefix length: %d/%d for %#v", prefix_len, max_prefix_len, ifa))
                        }
                        if ifa.ip.is_loopback() and prefix_len < 8 {
                            return (nil, fmt::errorf("unexpected prefix length: %d/%d for %#v", prefix_len, max_prefix_len, ifa))
                        }
                        stats.ipv4 += 1
                    }
                    if ifa.ip.to16() != nil and ifa.ip.to4() == nil {
                        if 0 >= prefix_len or prefix_len > 8 * I_PV6LEN or max_prefix_len != 8 * I_PV6LEN {
                            return (nil, fmt::errorf("unexpected prefix length: %d/%d for %#v", prefix_len, max_prefix_len, ifa))
                        }
                        if ifa.ip.is_loopback() and prefix_len != 8 * I_PV6LEN {
                            return (nil, fmt::errorf("unexpected prefix length: %d/%d for %#v", prefix_len, max_prefix_len, ifa))
                        }
                        stats.ipv6 += 1
                    }
                }
                &IPAddr as ifa => {
                    if ifa == nil or ifa.ip == nil or ifa.ip.is_multicast() {
                        return (nil, fmt::errorf("unexpected value: %#v", ifa))
                    }
                    if ifa.ip.length() != I_PV6LEN {
                        return (nil, fmt::errorf("should be internal representation either IPv6 or IPv4-mapped IPv6 address: %#v", ifa))
                    }
                    if ifa.ip.to4() != nil {
                        stats.ipv4 += 1
                    }
                    if ifa.ip.to16() != nil and ifa.ip.to4() == nil {
                        stats.ipv6 += 1
                    }
                }
                _ => {
                    return (nil, fmt::errorf("unexpected type: %T", ifa))
                }
            }
        }
    }
    return (stats, nil)
}

function validate_interface_multicast_addrs(ifat: [Addr]) -> (&RouteStats, Error) {
    let mutable stats = &RouteStats {}
    for ifa in ifat {
        {
            let ifa = ifa
            when ifa is {
                &IPAddr as ifa => {
                    if ifa == nil or ifa.ip == nil or ifa.ip.is_unspecified() or not ifa.ip.is_multicast() {
                        return (nil, fmt::errorf("unexpected value: %#v", ifa))
                    }
                    if ifa.ip.length() != I_PV6LEN {
                        return (nil, fmt::errorf("should be internal representation either IPv6 or IPv4-mapped IPv6 address: %#v", ifa))
                    }
                    if ifa.ip.to4() != nil {
                        stats.ipv4 += 1
                    }
                    if ifa.ip.to16() != nil and ifa.ip.to4() == nil {
                        stats.ipv6 += 1
                    }
                }
                _ => {
                    return (nil, fmt::errorf("unexpected type: %T", ifa))
                }
            }
        }
    }
    return (stats, nil)
}

function check_unicast_stats(if_stats: &IfStats, uni_stats: &RouteStats) -> Error {
    if supports_i_pv4() and if_stats.loop + if_stats.other > 0 and uni_stats.ipv4 == 0 {
        return fmt::errorf("num IPv4 unicast routes = 0; want >0; summary: %+v, %+v", if_stats, uni_stats)
    }
    if supports_i_pv6() and if_stats.loop > 0 and uni_stats.ipv6 == 0 {
        return fmt::errorf("num IPv6 unicast routes = 0; want >0; summary: %+v, %+v", if_stats, uni_stats)
    }
    return nil
}

function check_multicast_stats(if_stats: &IfStats, uni_stats: &RouteStats, multi_stats: &RouteStats) -> Error {
    when runtime::GOOS is {
        "aix" | "dragonfly" | "netbsd" | "openbsd" | "plan9" | "solaris" | "illumos" => {
        }
        _ => {
            if supports_i_pv6() and if_stats.loop > 0 and uni_stats.ipv6 > 1 and multi_stats.ipv6 == 0 {
                return fmt::errorf("num IPv6 multicast route clones = 0; want >0; summary: %+v, %+v, %+v", if_stats, uni_stats, multi_stats)
            }
        }
    }
    return nil
}

export function benchmark_interfaces(mutable b: &testing::B) {
    b.report_allocs()
    test_hook_uninstaller.do(uninstall_test_hooks)
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = interfaces()
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_interface_by_index(mutable b: &testing::B) {
    b.report_allocs()
    test_hook_uninstaller.do(uninstall_test_hooks)
    let ifi = loopback_interface()
    if ifi == nil {
        b.skip("loopback interface not found")
    }
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = interface_by_index(ifi.index)
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_interface_by_name(mutable b: &testing::B) {
    b.report_allocs()
    test_hook_uninstaller.do(uninstall_test_hooks)
    let ifi = loopback_interface()
    if ifi == nil {
        b.skip("loopback interface not found")
    }
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = interface_by_name(ifi.name)
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_interface_addrs(mutable b: &testing::B) {
    b.report_allocs()
    test_hook_uninstaller.do(uninstall_test_hooks)
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = interface_addrs()
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_interfaces_and_addrs(mutable b: &testing::B) {
    b.report_allocs()
    test_hook_uninstaller.do(uninstall_test_hooks)
    let mutable ifi = loopback_interface()
    if ifi == nil {
        b.skip("loopback interface not found")
    }
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = ifi.addrs()
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_interfaces_and_multicast_addrs(mutable b: &testing::B) {
    b.report_allocs()
    test_hook_uninstaller.do(uninstall_test_hooks)
    let mutable ifi = loopback_interface()
    if ifi == nil {
        b.skip("loopback interface not found")
    }
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = ifi.multicast_addrs()
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
}

// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for slices.

// X 0.0.1 — test/escape_slice.x
module escape

import os
import strings

let mutable sink: any

function slice0() {
    let mutable s: [&integer] = nil
    let mutable i = 0
    s = s.appending(&i)
    _ = s
}

function slice1() -> &integer {
    let mutable s: [&integer] = nil
    let mutable i = 0
    s = s.appending(&i)
    return s[0]
}

function slice2() -> [&integer] {
    let mutable s: [&integer] = nil
    let mutable i = 0
    s = s.appending(&i)
    return s
}

function slice3() -> &integer {
    let mutable s: [&integer] = nil
    let mutable i = 0
    s = s.appending(&i)
    for p in s {
        return p
    }
    return nil
}

function slice4(mutable s: [&integer]) {
    let mutable i = 0
    s[0] = &i
}

function slice5(mutable s: [&integer]) {
    if s != nil {
        s = ([&integer])::with_length(10)
    }
    let mutable i = 0
    s[0] = &i
}

function slice6() {
    let mutable s = ([&integer])::with_length(10)
    let mutable i = 0
    s[0] = &i
    _ = s
}

function slice7() -> &integer {
    let mutable s = ([&integer])::with_length(10)
    let mutable i = 0
    s[0] = &i
    return s[0]
}

function slice8() {
    let mutable i = 0
    let s: [&integer] = [&i]
    _ = s
}

function slice9() -> &integer {
    let mutable i = 0
    let s: [&integer] = [&i]
    return s[0]
}

function slice10() -> [&integer] {
    let mutable i = 0
    let s: [&integer] = [&i]
    return s
}

function slice11() {
    let i = 2
    let mutable s = ([integer])::with_length_and_capacity(2, 3)
    s = ([integer])::with_length_and_capacity(i, 3)
    s = ([integer])::with_length_and_capacity(i, 1)
    _ = s
}

function slice12(x: [integer]) -> &[integer; 1] {
    return x as &[integer; 1]
}

function slice13(x: [&integer]) -> [&integer; 1] {
    return x as [&integer; 1]
}

function env_for_dir(dir: string) -> [string] {
    let env = os::environ()
    return merge_env_lists(["PWD=" + dir], env)
}

function merge_env_lists(in: [string], mutable out: [string]) -> [string] {
    label 'next_var:
    for inkv in in {
        let k = strings::split_after_n(inkv, "=", 2)[0]
        for (i, outkv) in out {
            if strings::has_prefix(outkv, k) {
                out[i] = inkv
                continue 'next_var
            }
        }
        out = out.appending(inkv)
    }
    return out
}

export const I_PV4LEN = 4

export const I_PV6LEN = 16

let v4_in_v6_prefix: [byte] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff]

export function i_pv4(a: byte, b: byte, c: byte, d: byte) -> IP {
    let mutable p = IP::with_length(I_PV6LEN)
    p.copy_from(v4_in_v6_prefix)
    p[12] = a
    p[13] = b
    p[14] = c
    p[15] = d
    return p
}

export type IP = [byte]

export struct IPAddr {
    export ip: IP,
    export zone: string,
}

struct ResolveIPAddrTest {
    network: string,
    lit_addr_or_name: string,
    addr: &IPAddr,
    err: Error,
}

let resolve_ip_addr_tests: [ResolveIPAddrTest] = [ResolveIPAddrTest { network: "ip", lit_addr_or_name: "127.0.0.1", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest { network: "ip4", lit_addr_or_name: "127.0.0.1", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest {
    network: "ip4:icmp",
    lit_addr_or_name: "127.0.0.1",
    addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) },
    err: nil,
}]

function setup_test_data() {
    resolve_ip_addr_tests = resolve_ip_addr_tests.extend([ResolveIPAddrTest { network: "ip", lit_addr_or_name: "localhost", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest { network: "ip4", lit_addr_or_name: "localhost", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }])
}

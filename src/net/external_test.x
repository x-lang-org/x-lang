// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/external_test.go
module net

import fmt
import internal.testenv
import io
import strings
import testing

export function test_resolve_google(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    if not supports_i_pv4() or not supports_i_pv6() or not (*test_i_pv4) or not (*test_i_pv6) {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    for network in ["tcp", "tcp4", "tcp6"] {
        let (addr, err) = resolve_tcp_addr(network, "www.google.com:http")
        if err != nil {
            t.common.error(err)
            continue
        }
        when {
            network == "tcp" and addr.ip.to4() == nil => {
                t.common.errorf("got %v; want an IPv4 address on %s", addr, network)
            }
            network == "tcp4" and addr.ip.to4() == nil => {
                t.common.errorf("got %v; want an IPv4 address on %s", addr, network)
            }
            network == "tcp6" and (addr.ip.to16() == nil or addr.ip.to4() != nil) => {
                t.common.errorf("got %v; want an IPv6 address on %s", addr, network)
            }
        }
    }
}

let mutable dial_google_tests: [struct { dial: (string, string) -> (Conn, Error), unreachable_network: string, networks: [string], addrs: [string] }] = [struct { dial: (string, string) -> (Conn, Error), unreachable_network: string, networks: [string], addrs: [string] } { dial: (&Dialer { dual_stack: true }).dial, networks: ["tcp", "tcp4", "tcp6"], addrs: ["www.google.com:http"] }, struct { dial: (string, string) -> (Conn, Error), unreachable_network: string, networks: [string], addrs: [string] } { dial: dial, unreachable_network: "tcp6", networks: ["tcp", "tcp4"] }, struct { dial: (string, string) -> (Conn, Error), unreachable_network: string, networks: [string], addrs: [string] } { dial: dial, unreachable_network: "tcp4", networks: ["tcp", "tcp6"] }]

export function test_dial_google(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    if not supports_i_pv4() or not supports_i_pv6() or not (*test_i_pv4) or not (*test_i_pv6) {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    let mutable err: Error = nil
    (dial_google_tests[1].addrs, dial_google_tests[2].addrs, err) = google_literal_addrs()
    if err != nil {
        t.common.error(err)
    }
    for tt in dial_google_tests {
        for network in tt.networks {
            disable_socket_connect(tt.unreachable_network)
            for addr in tt.addrs {
                {
                    let err = fetch_google(tt.dial, network, addr)
                    if err != nil {
                        t.common.error(err)
                    }
                }
            }
            enable_socket_connect()
        }
    }
}

let mutable literal_addrs4: [string; 9] = [
    "%d.%d.%d.%d:80", "www.google.com:80", "%d.%d.%d.%d:http", "www.google.com:http",
    "[::ffff:%d.%d.%d.%d]:80", "[::ffff:%02x%02x:%02x%02x]:80",
    "[0:0:0:0:0000:ffff:%d.%d.%d.%d]:80", "[0:0:0:0:000000:ffff:%d.%d.%d.%d]:80",
    "[0:0:0:0::ffff:%d.%d.%d.%d]:80"
]

let mutable literal_addrs6: [string; 4] = ["[%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x]:80", "ipv6.google.com:80", "[%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x]:http", "ipv6.google.com:http"]

function google_literal_addrs() -> ([string], [string], Error) {
    let mutable lits4: [string] = nil
    let mutable lits6: [string] = nil
    let mutable err: Error = nil
    let mutable ips: [IP] = nil
    (ips, err) = lookup_ip("www.google.com")
    if err != nil {
        return (nil, nil, err)
    }
    if ips.length() == 0 {
        return (nil, nil, nil)
    }
    let mutable ip4: IP = nil
    let mutable ip6: IP = nil
    for ip in ips {
        if ip4 == nil and ip.to4() != nil {
            ip4 = ip.to4()
        }
        if ip6 == nil and ip.to16() != nil and ip.to4() == nil {
            ip6 = ip.to16()
        }
        if ip4 != nil and ip6 != nil {
            break
        }
    }
    if ip4 != nil {
        for (i, lit4) in literal_addrs4 {
            if strings::contains(lit4, "%") {
                literal_addrs4[i] = fmt::sprintf(lit4, ip4[0], ip4[1], ip4[2], ip4[3])
            }
        }
        lits4 = literal_addrs4[..]
    }
    if ip6 != nil {
        for (i, lit6) in literal_addrs6 {
            if strings::contains(lit6, "%") {
                literal_addrs6[i] = fmt::sprintf(lit6, ip6[0], ip6[1], ip6[2], ip6[3], ip6[4], ip6[5], ip6[6], ip6[7], ip6[8], ip6[9], ip6[10], ip6[11], ip6[12], ip6[13], ip6[14], ip6[15])
            }
        }
        lits6 = literal_addrs6[..]
    }
    return (lits4, lits6, err)
}

function fetch_google(dial: (string, string) -> (Conn, Error), network: string, address: string) -> Error {
    let (c, mutable err) = dial(network, address)
    if err != nil {
        return err
    }
    defer c.close()
    let req = "GET /robots.txt HTTP/1.0\r\nHost: www.google.com\r\n\r\n" as [byte]
    {
        let (_, err) = c.write(req)
        if err != nil {
            return err
        }
    }
    let b = ([byte])::with_length(1000)
    let mutable n: integer = 0
    (n, err) = io::read_full(c, b)
    if err != nil {
        return err
    }
    if n < 1000 {
        return fmt::errorf("short read from %s:%s->%s", network, c.remote_addr(), c.local_addr())
    }
    return nil
}

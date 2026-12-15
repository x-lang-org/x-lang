// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/main_test.x
module net

import flag
import fmt
import net.internal.socktest
import os
import runtime
import slices
import strings
import sync
import testing
import time

let mutable sw: socktest::Switch

// uninstallTestHooks runs just before a run of benchmarks.
let mutable test_hook_uninstaller: sync::Once

let test_tcp_big_inner = flag::bool_val("tcpbig", false, "whether to test massive size of data per read or write call on TCP connection")

let test_dns_flood_inner = flag::bool_val("dnsflood", false, "whether to test DNS query flooding")

// If external IPv4 connectivity exists, we can try dialing
// non-node/interface local scope IPv4 addresses.
// On Windows, Lookup APIs may not return IPv4-related
// resource records when a node has no external IPv4
// connectivity.
let test_i_pv4 = flag::bool_val("ipv4", true, "assume external IPv4 connectivity exists")

// If external IPv6 connectivity exists, we can try dialing
// non-node/interface local scope IPv6 addresses.
// On Windows, Lookup APIs may not return IPv6-related
// resource records when a node has no external IPv6
// connectivity.
let test_i_pv6 = flag::bool_val("ipv6", false, "assume external IPv6 connectivity exists")

export function test_main(mutable m: &testing::M) {
    setup_test_data()
    install_test_hooks()
    let st = m.run()
    test_hook_uninstaller.do(uninstall_test_hooks)
    if testing::verbose() {
        print_running_goroutines()
        print_inflight_sockets()
        print_socket_stats()
    }
    force_close_sockets()
    os::exit(st)
}

// must_set_deadline calls the bound method m to set a deadline on a Conn.
// If the call fails, mustSetDeadline skips t if the current GOOS is believed
// not to support deadlines, or fails the test otherwise.
function must_set_deadline(t: testing::TB, m: (time::Time) -> Error, d: time::Duration) {
    let err = m(time::now().add(d))
    if err != nil {
        t.helper()
        if runtime::GOOS == "plan9" {
            t.skipf("skipping: %s does not support deadlines", runtime::GOOS)
        }
        t.fatal(err)
    }
}

struct Ipv6LinkLocalUnicastTest {
    network: string,
    address: string,
    name_lookup: boolean,
}

let mutable ipv6_link_local_unicast_tcp_tests: [Ipv6LinkLocalUnicastTest]

let mutable ipv6_link_local_unicast_udp_tests: [Ipv6LinkLocalUnicastTest]

function setup_test_data() {
    if supports_i_pv4() {
        resolve_tcp_addr_tests = resolve_tcp_addr_tests.extend(([ResolveTCPAddrTest]) { ResolveTCPAddrTest {
            network: "tcp",
            lit_addr_or_name: "localhost:1",
            addr: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 1 },
            err: nil,
        }, ResolveTCPAddrTest {
            network: "tcp4",
            lit_addr_or_name: "localhost:2",
            addr: &TCPAddr { ip: i_pv4(127, 0, 0, 1), port: 2 },
            err: nil,
        } })
        resolve_udp_addr_tests = resolve_udp_addr_tests.extend(([ResolveUDPAddrTest]) { ResolveUDPAddrTest {
            network: "udp",
            lit_addr_or_name: "localhost:1",
            addr: &UDPAddr { ip: i_pv4(127, 0, 0, 1), port: 1 },
            err: nil,
        }, ResolveUDPAddrTest {
            network: "udp4",
            lit_addr_or_name: "localhost:2",
            addr: &UDPAddr { ip: i_pv4(127, 0, 0, 1), port: 2 },
            err: nil,
        } })
        resolve_ip_addr_tests = resolve_ip_addr_tests.extend(([ResolveIPAddrTest]) { ResolveIPAddrTest { network: "ip", lit_addr_or_name: "localhost", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil }, ResolveIPAddrTest { network: "ip4", lit_addr_or_name: "localhost", addr: &IPAddr { ip: i_pv4(127, 0, 0, 1) }, err: nil } })
    }
    if supports_i_pv6() {
        resolve_tcp_addr_tests = resolve_tcp_addr_tests.appending(ResolveTCPAddrTest {
            network: "tcp6",
            lit_addr_or_name: "localhost:3",
            addr: &TCPAddr { ip: i_pv6loopback, port: 3 },
            err: nil,
        })
        resolve_udp_addr_tests = resolve_udp_addr_tests.appending(ResolveUDPAddrTest {
            network: "udp6",
            lit_addr_or_name: "localhost:3",
            addr: &UDPAddr { ip: i_pv6loopback, port: 3 },
            err: nil,
        })
        resolve_ip_addr_tests = resolve_ip_addr_tests.appending(ResolveIPAddrTest { network: "ip6", lit_addr_or_name: "localhost", addr: &IPAddr { ip: i_pv6loopback }, err: nil })
        resolve_tcp_addr_tests = resolve_tcp_addr_tests.appending(ResolveTCPAddrTest {
            network: "tcp",
            lit_addr_or_name: "[::]:4",
            addr: &TCPAddr { ip: i_pv6unspecified, port: 4 },
            err: nil,
        })
        resolve_udp_addr_tests = resolve_udp_addr_tests.appending(ResolveUDPAddrTest {
            network: "udp",
            lit_addr_or_name: "[::]:4",
            addr: &UDPAddr { ip: i_pv6unspecified, port: 4 },
            err: nil,
        })
        resolve_ip_addr_tests = resolve_ip_addr_tests.appending(ResolveIPAddrTest { network: "ip", lit_addr_or_name: "::", addr: &IPAddr { ip: i_pv6unspecified }, err: nil })
    }
    let ifi = loopback_interface()
    if ifi != nil {
        let index = fmt::sprintf("%v", ifi.index)
        resolve_tcp_addr_tests = resolve_tcp_addr_tests.extend(([ResolveTCPAddrTest]) { ResolveTCPAddrTest {
            network: "tcp6",
            lit_addr_or_name: "[fe80::1%" + ifi.name + "]:1",
            addr: &TCPAddr { ip: parse_ip("fe80::1"), port: 1, zone: zone_cache.name(ifi.index) },
            err: nil,
        }, ResolveTCPAddrTest {
            network: "tcp6",
            lit_addr_or_name: "[fe80::1%" + index + "]:2",
            addr: &TCPAddr { ip: parse_ip("fe80::1"), port: 2, zone: index },
            err: nil,
        } })
        resolve_udp_addr_tests = resolve_udp_addr_tests.extend(([ResolveUDPAddrTest]) { ResolveUDPAddrTest {
            network: "udp6",
            lit_addr_or_name: "[fe80::1%" + ifi.name + "]:1",
            addr: &UDPAddr { ip: parse_ip("fe80::1"), port: 1, zone: zone_cache.name(ifi.index) },
            err: nil,
        }, ResolveUDPAddrTest {
            network: "udp6",
            lit_addr_or_name: "[fe80::1%" + index + "]:2",
            addr: &UDPAddr { ip: parse_ip("fe80::1"), port: 2, zone: index },
            err: nil,
        } })
        resolve_ip_addr_tests = resolve_ip_addr_tests.extend(([ResolveIPAddrTest]) { ResolveIPAddrTest {
            network: "ip6",
            lit_addr_or_name: "fe80::1%" + ifi.name,
            addr: &IPAddr { ip: parse_ip("fe80::1"), zone: zone_cache.name(ifi.index) },
            err: nil,
        }, ResolveIPAddrTest {
            network: "ip6",
            lit_addr_or_name: "fe80::1%" + index,
            addr: &IPAddr { ip: parse_ip("fe80::1"), zone: index },
            err: nil,
        } })
    }
    let addr = ipv6_link_local_unicast_addr(ifi)
    if addr != "" {
        if runtime::GOOS != "dragonfly" {
            ipv6_link_local_unicast_tcp_tests = ipv6_link_local_unicast_tcp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "tcp", address: "[" + addr + "%" + ifi.name + "]:0", name_lookup: false } })
            ipv6_link_local_unicast_udp_tests = ipv6_link_local_unicast_udp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "udp", address: "[" + addr + "%" + ifi.name + "]:0", name_lookup: false } })
        }
        ipv6_link_local_unicast_tcp_tests = ipv6_link_local_unicast_tcp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "tcp6", address: "[" + addr + "%" + ifi.name + "]:0", name_lookup: false } })
        ipv6_link_local_unicast_udp_tests = ipv6_link_local_unicast_udp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "udp6", address: "[" + addr + "%" + ifi.name + "]:0", name_lookup: false } })
        when runtime::GOOS is {
            "darwin" | "ios" | "dragonfly" | "freebsd" | "openbsd" | "netbsd" => {
                ipv6_link_local_unicast_tcp_tests = ipv6_link_local_unicast_tcp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "tcp", address: "[localhost%" + ifi.name + "]:0", name_lookup: true }, Ipv6LinkLocalUnicastTest { network: "tcp6", address: "[localhost%" + ifi.name + "]:0", name_lookup: true } })
                ipv6_link_local_unicast_udp_tests = ipv6_link_local_unicast_udp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "udp", address: "[localhost%" + ifi.name + "]:0", name_lookup: true }, Ipv6LinkLocalUnicastTest { network: "udp6", address: "[localhost%" + ifi.name + "]:0", name_lookup: true } })
            }
            "linux" => {
                ipv6_link_local_unicast_tcp_tests = ipv6_link_local_unicast_tcp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "tcp", address: "[ip6-localhost%" + ifi.name + "]:0", name_lookup: true }, Ipv6LinkLocalUnicastTest { network: "tcp6", address: "[ip6-localhost%" + ifi.name + "]:0", name_lookup: true } })
                ipv6_link_local_unicast_udp_tests = ipv6_link_local_unicast_udp_tests.extend(([Ipv6LinkLocalUnicastTest]) { Ipv6LinkLocalUnicastTest { network: "udp", address: "[ip6-localhost%" + ifi.name + "]:0", name_lookup: true }, Ipv6LinkLocalUnicastTest { network: "udp6", address: "[ip6-localhost%" + ifi.name + "]:0", name_lookup: true } })
            }
        }
    }
}

function print_running_goroutines() {
    let gss = running_goroutines()
    if gss.length() == 0 {
        return
    }
    fmt::fprintf(os::stderr, "Running goroutines:\n")
    for gs in gss {
        fmt::fprintf(os::stderr, "%v\n", gs)
    }
    fmt::fprintf(os::stderr, "\n")
}

// running_goroutines returns a list of remaining tasks.
function running_goroutines() -> [string] {
    let mutable gss: [string] = nil
    let mutable b = ([byte])::with_length(2 << 20)
    b = b[..<runtime::stack(b, true)]
    for s in strings::split_seq(b as string, "\n\n") {
        let (_, mutable stack, _) = strings::cut(s, "\n")
        stack = strings::trim_space(stack)
        if not strings::contains(stack, "created by net") {
            continue
        }
        gss = gss.appending(stack)
    }
    slices::sort(gss)
    return gss
}

function print_inflight_sockets() {
    let sos = sw.sockets()
    if sos.length() == 0 {
        return
    }
    fmt::fprintf(os::stderr, "Inflight sockets:\n")
    for (s, so) in sos {
        fmt::fprintf(os::stderr, "%v: %v\n", s, so)
    }
    fmt::fprintf(os::stderr, "\n")
}

function print_socket_stats() {
    let sts = sw.stats()
    if sts.length() == 0 {
        return
    }
    fmt::fprintf(os::stderr, "Socket statistical information:\n")
    for st in sts {
        fmt::fprintf(os::stderr, "%v\n", st)
    }
    fmt::fprintf(os::stderr, "\n")
}

// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/net/listen_test.go
module net

import fmt
import internal.testenv
import os
import runtime
import syscall
import testing
import time

function (mutable ln: &TCPListener).port() -> string {
    let (_, port, err) = split_host_port(ln.addr().string())
    if err != nil {
        return ""
    }
    return port
}

function (mutable c: &UDPConn).port() -> string {
    let (_, port, err) = split_host_port(c.conn.local_addr().string())
    if err != nil {
        return ""
    }
    return port
}

let tcp_listener_tests: [struct { network: string, address: string }] = [
    struct { network: string, address: string } { network: "tcp", address: "" },
    struct { network: string, address: string } { network: "tcp", address: "0.0.0.0" },
    struct { network: string, address: string } { network: "tcp", address: "::ffff:0.0.0.0" },
    struct { network: string, address: string } { network: "tcp", address: "::" },
    struct { network: string, address: string } { network: "tcp", address: "127.0.0.1" },
    struct { network: string, address: string } { network: "tcp", address: "::ffff:127.0.0.1" },
    struct { network: string, address: string } { network: "tcp", address: "::1" },
    struct { network: string, address: string } { network: "tcp4", address: "" },
    struct { network: string, address: string } { network: "tcp4", address: "0.0.0.0" },
    struct { network: string, address: string } { network: "tcp4", address: "::ffff:0.0.0.0" },
    struct { network: string, address: string } { network: "tcp4", address: "127.0.0.1" },
    struct { network: string, address: string } { network: "tcp4", address: "::ffff:127.0.0.1" },
    struct { network: string, address: string } { network: "tcp6", address: "" },
    struct { network: string, address: string } { network: "tcp6", address: "::" },
    struct { network: string, address: string } { network: "tcp6", address: "::1" }
]

// test_tcp_listener tests both single and double listen to a test
// listener with same address family, same listening address and
// same port.
export function test_tcp_listener(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for tt in tcp_listener_tests {
        if not testable_listen_args(tt.network, join_host_port(tt.address, "0"), "") {
            t.common.logf("skipping %s test", tt.network + " " + tt.address)
            continue
        }
        let (ln1, mutable err) = listen(tt.network, join_host_port(tt.address, "0"))
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = check_first_listener(tt.network, ln1)
            if err != nil {
                ln1.close()
                t.common.fatal(err)
            }
        }
        let mutable ln2: Listener = nil
        (ln2, err) = listen(tt.network, join_host_port(tt.address, (assert_as<&TCPListener>(ln1)).port()))
        if err == nil {
            ln2.close()
        }
        {
            let err = check_second_listener(tt.network, tt.address, err)
            if err != nil {
                ln1.close()
                t.common.fatal(err)
            }
        }
        ln1.close()
    }
}

let udp_listener_tests: [struct { network: string, address: string }] = [
    struct { network: string, address: string } { network: "udp", address: "" },
    struct { network: string, address: string } { network: "udp", address: "0.0.0.0" },
    struct { network: string, address: string } { network: "udp", address: "::ffff:0.0.0.0" },
    struct { network: string, address: string } { network: "udp", address: "::" },
    struct { network: string, address: string } { network: "udp", address: "127.0.0.1" },
    struct { network: string, address: string } { network: "udp", address: "::ffff:127.0.0.1" },
    struct { network: string, address: string } { network: "udp", address: "::1" },
    struct { network: string, address: string } { network: "udp4", address: "" },
    struct { network: string, address: string } { network: "udp4", address: "0.0.0.0" },
    struct { network: string, address: string } { network: "udp4", address: "::ffff:0.0.0.0" },
    struct { network: string, address: string } { network: "udp4", address: "127.0.0.1" },
    struct { network: string, address: string } { network: "udp4", address: "::ffff:127.0.0.1" },
    struct { network: string, address: string } { network: "udp6", address: "" },
    struct { network: string, address: string } { network: "udp6", address: "::" },
    struct { network: string, address: string } { network: "udp6", address: "::1" }
]

// test_udp_listener tests both single and double listen to a test
// listener with same address family, same listening address and
// same port.
export function test_udp_listener(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    for tt in udp_listener_tests {
        if not testable_listen_args(tt.network, join_host_port(tt.address, "0"), "") {
            t.common.logf("skipping %s test", tt.network + " " + tt.address)
            continue
        }
        let (c1, mutable err) = listen_packet(tt.network, join_host_port(tt.address, "0"))
        if err != nil {
            t.common.fatal(err)
        }
        {
            let err = check_first_listener(tt.network, c1)
            if err != nil {
                c1.close()
                t.common.fatal(err)
            }
        }
        let mutable c2: PacketConn = nil
        (c2, err) = listen_packet(tt.network, join_host_port(tt.address, (assert_as<&UDPConn>(c1)).port()))
        if err == nil {
            c2.close()
        }
        {
            let err = check_second_listener(tt.network, tt.address, err)
            if err != nil {
                c1.close()
                t.common.fatal(err)
            }
        }
        c1.close()
    }
}

let dual_stack_tcp_listener_tests: [struct { network1: string, address1: string, network2: string, address2: string, xerr: Error }] = [struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "",
    network2: "tcp",
    address2: "",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "",
    network2: "tcp",
    address2: "0.0.0.0",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "0.0.0.0",
    network2: "tcp",
    address2: "",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "",
    network2: "tcp",
    address2: "::",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "::",
    network2: "tcp",
    address2: "",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "0.0.0.0",
    network2: "tcp",
    address2: "::",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "::",
    network2: "tcp",
    address2: "0.0.0.0",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "::ffff:0.0.0.0",
    network2: "tcp",
    address2: "::",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "::",
    network2: "tcp",
    address2: "::ffff:0.0.0.0",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp4",
    address1: "",
    network2: "tcp6",
    address2: "",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp6",
    address1: "",
    network2: "tcp4",
    address2: "",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp4",
    address1: "0.0.0.0",
    network2: "tcp6",
    address2: "::",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp6",
    address1: "::",
    network2: "tcp4",
    address2: "0.0.0.0",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "127.0.0.1",
    network2: "tcp",
    address2: "::1",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp",
    address1: "::1",
    network2: "tcp",
    address2: "127.0.0.1",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp4",
    address1: "127.0.0.1",
    network2: "tcp6",
    address2: "::1",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "tcp6",
    address1: "::1",
    network2: "tcp4",
    address2: "127.0.0.1",
    xerr: nil,
}]

// test_dual_stack_tcp_listener tests both single and double listen
// to a test listener with various address families, different
// listening address and same port.
// On DragonFly BSD, we expect the kernel version of node under test
// to be greater than or equal to 4.4.
export function test_dual_stack_tcp_listener(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    for tt in dual_stack_tcp_listener_tests {
        if not testable_listen_args(tt.network1, join_host_port(tt.address1, "0"), "") {
            t.common.logf("skipping %s test", tt.network1 + " " + tt.address1)
            continue
        }
        if not supports_i_pv4map() and different_wildcard_addr(tt.address1, tt.address2) {
            tt.xerr = nil
        }
        let mutable first_err: Error = nil
        let mutable second_err: Error = nil
        {
            let mutable i = 0
            while i < 5 {
                let (mutable lns, mutable err) = new_dual_stack_listener()
                if err != nil {
                    t.common.fatal(err)
                }
                let port = lns[0].port()
                for ln in lns {
                    ln.close()
                }
                let mutable ln1: Listener = nil
                (ln1, first_err) = listen(tt.network1, join_host_port(tt.address1, port))
                if first_err != nil {
                    i += 1
                    continue
                }
                {
                    let err = check_first_listener(tt.network1, ln1)
                    if err != nil {
                        ln1.close()
                        t.common.fatal(err)
                    }
                }
                let mutable ln2: Listener = nil
                (ln2, err) = listen(tt.network2, join_host_port(tt.address2, (assert_as<&TCPListener>(ln1)).port()))
                if err == nil {
                    ln2.close()
                }
                {
                    second_err = check_dual_stack_second_listener(tt.network2, tt.address2, err, tt.xerr)
                    if second_err != nil {
                        ln1.close()
                        i += 1
                        continue
                    }
                }
                ln1.close()
                break
                i += 1
            }
        }
        if first_err != nil {
            t.common.error(first_err)
        }
        if second_err != nil {
            t.common.error(second_err)
        }
    }
}

let dual_stack_udp_listener_tests: [struct { network1: string, address1: string, network2: string, address2: string, xerr: Error }] = [struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "",
    network2: "udp",
    address2: "",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "",
    network2: "udp",
    address2: "0.0.0.0",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "0.0.0.0",
    network2: "udp",
    address2: "",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "",
    network2: "udp",
    address2: "::",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "::",
    network2: "udp",
    address2: "",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "0.0.0.0",
    network2: "udp",
    address2: "::",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "::",
    network2: "udp",
    address2: "0.0.0.0",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "::ffff:0.0.0.0",
    network2: "udp",
    address2: "::",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "::",
    network2: "udp",
    address2: "::ffff:0.0.0.0",
    xerr: syscall::EADDRINUSE,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp4",
    address1: "",
    network2: "udp6",
    address2: "",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp6",
    address1: "",
    network2: "udp4",
    address2: "",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp4",
    address1: "0.0.0.0",
    network2: "udp6",
    address2: "::",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp6",
    address1: "::",
    network2: "udp4",
    address2: "0.0.0.0",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "127.0.0.1",
    network2: "udp",
    address2: "::1",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp",
    address1: "::1",
    network2: "udp",
    address2: "127.0.0.1",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp4",
    address1: "127.0.0.1",
    network2: "udp6",
    address2: "::1",
    xerr: nil,
}, struct { network1: string, address1: string, network2: string, address2: string, xerr: Error } {
    network1: "udp6",
    address1: "::1",
    network2: "udp4",
    address2: "127.0.0.1",
    xerr: nil,
}]

// test_dual_stack_udp_listener tests both single and double listen
// to a test listener with various address families, different
// listening address and same port.
// On DragonFly BSD, we expect the kernel version of node under test
// to be greater than or equal to 4.4.
export function test_dual_stack_udp_listener(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not supports_i_pv4() or not supports_i_pv6() {
        t.common.skip("both IPv4 and IPv6 are required")
    }
    for tt in dual_stack_udp_listener_tests {
        if not testable_listen_args(tt.network1, join_host_port(tt.address1, "0"), "") {
            t.common.logf("skipping %s test", tt.network1 + " " + tt.address1)
            continue
        }
        if not supports_i_pv4map() and different_wildcard_addr(tt.address1, tt.address2) {
            tt.xerr = nil
        }
        let mutable first_err: Error = nil
        let mutable second_err: Error = nil
        {
            let mutable i = 0
            while i < 5 {
                let (mutable cs, mutable err) = new_dual_stack_packet_listener()
                if err != nil {
                    t.common.fatal(err)
                }
                let port = cs[0].port()
                for c in cs {
                    c.conn.close()
                }
                let mutable c1: PacketConn = nil
                (c1, first_err) = listen_packet(tt.network1, join_host_port(tt.address1, port))
                if first_err != nil {
                    i += 1
                    continue
                }
                {
                    let err = check_first_listener(tt.network1, c1)
                    if err != nil {
                        c1.close()
                        t.common.fatal(err)
                    }
                }
                let mutable c2: PacketConn = nil
                (c2, err) = listen_packet(tt.network2, join_host_port(tt.address2, (assert_as<&UDPConn>(c1)).port()))
                if err == nil {
                    c2.close()
                }
                {
                    second_err = check_dual_stack_second_listener(tt.network2, tt.address2, err, tt.xerr)
                    if second_err != nil {
                        c1.close()
                        i += 1
                        continue
                    }
                }
                c1.close()
                break
                i += 1
            }
        }
        if first_err != nil {
            t.common.error(first_err)
        }
        if second_err != nil {
            t.common.error(second_err)
        }
    }
}

function different_wildcard_addr(i: string, j: string) -> boolean {
    if (i == "" or i == "0.0.0.0" or i == "::ffff:0.0.0.0") and (j == "" or j == "0.0.0.0" or j == "::ffff:0.0.0.0") {
        return false
    }
    if i == "[::]" and j == "[::]" {
        return false
    }
    return true
}

function check_first_listener(network: string, ln: any) -> Error {
    when network is {
        "tcp" => {
            let fd = (assert_as<&TCPListener>(ln)).fd
            {
                let err = check_dual_stack_addr_family(fd)
                if err != nil {
                    return err
                }
            }
        }
        "tcp4" => {
            let fd = (assert_as<&TCPListener>(ln)).fd
            if fd.family != syscall::AF_INET {
                return fmt::errorf("%v got %v; want %v", fd.laddr, fd.family, syscall::AF_INET)
            }
        }
        "tcp6" => {
            let fd = (assert_as<&TCPListener>(ln)).fd
            if fd.family != syscall::AF_INET6 {
                return fmt::errorf("%v got %v; want %v", fd.laddr, fd.family, syscall::AF_INET6)
            }
        }
        "udp" => {
            let fd = (assert_as<&UDPConn>(ln)).conn.fd
            {
                let err = check_dual_stack_addr_family(fd)
                if err != nil {
                    return err
                }
            }
        }
        "udp4" => {
            let fd = (assert_as<&UDPConn>(ln)).conn.fd
            if fd.family != syscall::AF_INET {
                return fmt::errorf("%v got %v; want %v", fd.laddr, fd.family, syscall::AF_INET)
            }
        }
        "udp6" => {
            let fd = (assert_as<&UDPConn>(ln)).conn.fd
            if fd.family != syscall::AF_INET6 {
                return fmt::errorf("%v got %v; want %v", fd.laddr, fd.family, syscall::AF_INET6)
            }
        }
        _ => {
            return network as UnknownNetworkError
        }
    }
    return nil
}

function check_second_listener(network: string, address: string, err: Error) -> Error {
    when network is {
        "tcp" | "tcp4" | "tcp6" => {
            if err == nil {
                return fmt::errorf("%s should fail", network + " " + address)
            }
        }
        "udp" | "udp4" | "udp6" => {
            if err == nil {
                return fmt::errorf("%s should fail", network + " " + address)
            }
        }
        _ => {
            return network as UnknownNetworkError
        }
    }
    return nil
}

function check_dual_stack_second_listener(network: string, address: string, err: Error, xerr: Error) -> Error {
    when network is {
        "tcp" | "tcp4" | "tcp6" => {
            if (xerr == nil and err != nil) or (xerr != nil and err == nil) {
                return fmt::errorf("%s got %v; want %v", network + " " + address, err, xerr)
            }
        }
        "udp" | "udp4" | "udp6" => {
            if (xerr == nil and err != nil) or (xerr != nil and err == nil) {
                return fmt::errorf("%s got %v; want %v", network + " " + address, err, xerr)
            }
        }
        _ => {
            return network as UnknownNetworkError
        }
    }
    return nil
}

function check_dual_stack_addr_family(fd: &NetFD) -> Error {
    when fd.laddr is {
        &TCPAddr as a => {
            if supports_i_pv4map() and (assert_as<&TCPAddr>(fd.laddr)).is_wildcard() {
                if fd.family != syscall::AF_INET6 {
                    return fmt::errorf("Listen(%s, %v) returns %v; want %v", fd.net, fd.laddr, fd.family, syscall::AF_INET6)
                }
            } else {
                if fd.family != a.family() {
                    return fmt::errorf("Listen(%s, %v) returns %v; want %v", fd.net, fd.laddr, fd.family, a.family())
                }
            }
        }
        &UDPAddr as a => {
            if supports_i_pv4map() and (assert_as<&UDPAddr>(fd.laddr)).is_wildcard() {
                if fd.family != syscall::AF_INET6 {
                    return fmt::errorf("ListenPacket(%s, %v) returns %v; want %v", fd.net, fd.laddr, fd.family, syscall::AF_INET6)
                }
            } else {
                if fd.family != a.family() {
                    return fmt::errorf("ListenPacket(%s, %v) returns %v; want %v", fd.net, fd.laddr, fd.family, a.family())
                }
            }
        }
        _ => {
            return fmt::errorf("unexpected protocol address type: %T", a)
        }
    }
    return nil
}

export function test_wild_wildcard_listener(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    defer function() {
        {
            let p = recover()
            if p != nil {
                t.common.fatalf("panicked: %v", p)
            }
        }
    }()
    {
        let (ln, err) = listen("tcp", "")
        if err == nil {
            ln.close()
        }
    }
    {
        let (ln, err) = listen_packet("udp", "")
        if err == nil {
            ln.close()
        }
    }
    {
        let (mutable ln, err) = listen_tcp("tcp", nil)
        if err == nil {
            ln.close()
        }
    }
    {
        let (mutable ln, err) = listen_udp("udp", nil)
        if err == nil {
            ln.conn.close()
        }
    }
    {
        let (mutable ln, err) = listen_ip("ip:icmp", nil)
        if err == nil {
            ln.conn.close()
        }
    }
}

let ipv4_multicast_listener_tests: [struct { net: string, gaddr: &UDPAddr }] = [struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: i_pv4(224, 0, 0, 254), port: 12345 } }, struct { net: string, gaddr: &UDPAddr } { net: "udp4", gaddr: &UDPAddr { ip: i_pv4(224, 0, 0, 254), port: 12345 } }]

// test_i_pv4_multicast_listener tests both single and double listen to a
// test listener with same address family, same group address and same
// port.
export function test_i_pv4_multicast_listener(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    when runtime::GOOS is {
        "android" | "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not supports_i_pv4() {
        t.common.skip("IPv4 is not supported")
    }
    let closer = function(cs: [&UDPConn]) {
        for c in cs {
            if c != nil {
                c.conn.close()
            }
        }
    }
    for ifi in [loopback_interface(), nil] {
        if ifi == nil or not (*test_i_pv4) {
            continue
        }
        for tt in ipv4_multicast_listener_tests {
            let mutable err: Error = nil
            let mutable cs = ([&UDPConn])::with_length(2)
            {
                (cs[0], err) = listen_multicast_udp(tt.net, ifi, tt.gaddr)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            {
                let err = check_multicast_listener(cs[0], tt.gaddr.ip)
                if err != nil {
                    closer(cs)
                    t.common.fatal(err)
                }
            }
            {
                (cs[1], err) = listen_multicast_udp(tt.net, ifi, tt.gaddr)
                if err != nil {
                    closer(cs)
                    t.common.fatal(err)
                }
            }
            {
                let err = check_multicast_listener(cs[1], tt.gaddr.ip)
                if err != nil {
                    closer(cs)
                    t.common.fatal(err)
                }
            }
            closer(cs)
        }
    }
}

let ipv6_multicast_listener_tests: [struct { net: string, gaddr: &UDPAddr }] = [
    struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: parse_ip("ff01::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: parse_ip("ff02::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: parse_ip("ff04::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: parse_ip("ff05::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: parse_ip("ff08::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp", gaddr: &UDPAddr { ip: parse_ip("ff0e::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp6", gaddr: &UDPAddr { ip: parse_ip("ff01::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp6", gaddr: &UDPAddr { ip: parse_ip("ff02::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp6", gaddr: &UDPAddr { ip: parse_ip("ff04::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp6", gaddr: &UDPAddr { ip: parse_ip("ff05::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp6", gaddr: &UDPAddr { ip: parse_ip("ff08::114"), port: 12345 } },
    struct { net: string, gaddr: &UDPAddr } { net: "udp6", gaddr: &UDPAddr { ip: parse_ip("ff0e::114"), port: 12345 } }
]

// test_i_pv6_multicast_listener tests both single and double listen to a
// test listener with same address family, same group address and same
// port.
export function test_i_pv6_multicast_listener(mutable t: &testing::T) {
    testenv::must_have_external_network(t)
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    if not supports_i_pv6() {
        t.common.skip("IPv6 is not supported")
    }
    if runtime::GOOS != "windows" and os::getuid() != 0 {
        t.common.skip("must be root")
    }
    let closer = function(cs: [&UDPConn]) {
        for c in cs {
            if c != nil {
                c.conn.close()
            }
        }
    }
    for ifi in [loopback_interface(), nil] {
        if ifi == nil and not (*test_i_pv6) {
            continue
        }
        for tt in ipv6_multicast_listener_tests {
            let mutable err: Error = nil
            let mutable cs = ([&UDPConn])::with_length(2)
            {
                (cs[0], err) = listen_multicast_udp(tt.net, ifi, tt.gaddr)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            {
                let err = check_multicast_listener(cs[0], tt.gaddr.ip)
                if err != nil {
                    closer(cs)
                    t.common.fatal(err)
                }
            }
            {
                (cs[1], err) = listen_multicast_udp(tt.net, ifi, tt.gaddr)
                if err != nil {
                    closer(cs)
                    t.common.fatal(err)
                }
            }
            {
                let err = check_multicast_listener(cs[1], tt.gaddr.ip)
                if err != nil {
                    closer(cs)
                    t.common.fatal(err)
                }
            }
            closer(cs)
        }
    }
}

function check_multicast_listener(mutable c: &UDPConn, ip: IP) -> Error {
    {
        let (ok, err) = multicast_rib_contains(ip)
        if err != nil {
            return err
        } else if not ok {
            return fmt::errorf("%s not found in multicast rib", ip.string())
        }
    }
    let la = c.conn.local_addr()
    {
        let (la, ok) = try_as<&UDPAddr>(la)
        if not ok or la.port == 0 {
            return fmt::errorf("got %v; want a proper address with non-zero port number", la)
        }
    }
    return nil
}

function multicast_rib_contains(ip: IP) -> (boolean, Error) {
    when runtime::GOOS is {
        "aix" | "dragonfly" | "netbsd" | "openbsd" | "plan9" | "solaris" | "illumos" => {
            return (true, nil)
        }
        "linux" => {
            if runtime::GOARCH == "arm" or runtime::GOARCH == "alpha" {
                return (true, nil)
            }
        }
    }
    let (ift, err) = interfaces()
    if err != nil {
        return (false, err)
    }
    for ifi in ift {
        let (ifmat, err) = ifi.multicast_addrs()
        if err != nil {
            return (false, err)
        }
        for ifma in ifmat {
            if (assert_as<&IPAddr>(ifma)).ip.equal(ip) {
                return (true, nil)
            }
        }
    }
    return (false, nil)
}

// Issue 21856.
export function test_closing_listener(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    let addr = ln.addr()
    concurrently { function() {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                return
            }
            c.close()
        }
    }() }
    time::sleep(time::MILLISECOND)
    ln.close()
    let (ln2, err) = listen("tcp", addr.string())
    if err != nil {
        t.common.fatal(err)
    }
    ln2.close()
}

export function test_listen_config_control(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.run("StreamListen", function(t: &testing::T) {
        for network in ["tcp", "tcp4", "tcp6", "unix", "unixpacket"] {
            if not testable_network(network) {
                continue
            }
            let ln = new_local_listener(t, network, &ListenConfig { control: control_on_conn_setup })
            ln.close()
        }
    })
    t.run("PacketListen", function(t: &testing::T) {
        for network in ["udp", "udp4", "udp6", "unixgram"] {
            if not testable_network(network) {
                continue
            }
            let c = new_local_packet_listener(t, network, &ListenConfig { control: control_on_conn_setup })
            c.close()
        }
    })
}

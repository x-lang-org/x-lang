// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package nettest provides utilities for network testing.

// Translated from go1.27.5 src/vendor/golang.org/x/net/nettest/nettest.go
module nettest

import errors
import fmt
import net
import os
import os.exec
import runtime
import strconv
import strings
import sync
import time

let mutable stack_once = sync::Once {}

let mutable ipv4_enabled: boolean = false

let mutable can_listen_tcp4_on_loopback: boolean = false

let mutable ipv6_enabled: boolean = false

let mutable can_listen_tcp6_on_loopback: boolean = false

let mutable un_strm_dgram_enabled: boolean = false

let mutable raw_socket_sess: boolean = false

let a_long_time_ago = time::unix(233431200, 0)

let never_timeout = time::Time {}

let err_no_available_interface = errors::new("no available interface")

let err_no_available_address = errors::new("no available address")

function probe_stack() {
    {
        let (_, err) = routed_interface("ip4", net::FLAG_UP)
        if err == nil {
            ipv4_enabled = true
        }
    }
    {
        let (ln, err) = net::listen("tcp4", "127.0.0.1:0")
        if err == nil {
            ln.close()
            can_listen_tcp4_on_loopback = true
        }
    }
    {
        let (_, err) = routed_interface("ip6", net::FLAG_UP)
        if err == nil {
            ipv6_enabled = true
        }
    }
    {
        let (ln, err) = net::listen("tcp6", "[::1]:0")
        if err == nil {
            ln.close()
            can_listen_tcp6_on_loopback = true
        }
    }
    raw_socket_sess = supports_raw_socket_inner()
    when runtime::GOOS is {
        "aix" => {
            let (out, _) = exec::command("oslevel", "-s").output()
            if out.length() >= "7200-XX-ZZ-YYMM".length() {
                let ver = out[..<4] as string
                let (tl, _) = strconv::atoi(out[5..<7] as string)
                un_strm_dgram_enabled = ver > "7200" or (ver == "7200" and tl >= 2)
            }
        }
        _ => {
            un_strm_dgram_enabled = true
        }
    }
}

function unix_strm_dgram_enabled() -> boolean {
    stack_once.do(probe_stack)
    return un_strm_dgram_enabled
}

// supports_i_pv4 reports whether the platform supports IPv4 networking
// functionality.
export function supports_i_pv4() -> boolean {
    stack_once.do(probe_stack)
    return ipv4_enabled
}

// supports_i_pv6 reports whether the platform supports IPv6 networking
// functionality.
export function supports_i_pv6() -> boolean {
    stack_once.do(probe_stack)
    return ipv6_enabled
}

// supports_raw_socket reports whether the current session is available
// to use raw sockets.
export function supports_raw_socket() -> boolean {
    stack_once.do(probe_stack)
    return raw_socket_sess
}

// testable_network reports whether network is testable on the current
// platform configuration.
// See func Dial of the standard library for the supported networks.
export function testable_network(network: string) -> boolean {
    let ss = strings::split(network, ":")
    when ss[0] is {
        "ip+nopriv" => {
            when runtime::GOOS is {
                "android" | "fuchsia" | "hurd" | "ios" | "js" | "nacl" | "plan9" | "wasip1" | "windows" => {
                    return false
                }
            }
        }
        "ip" | "ip4" | "ip6" => {
            when runtime::GOOS is {
                "fuchsia" | "hurd" | "js" | "nacl" | "plan9" | "wasip1" => {
                    return false
                }
                _ => {
                    if os::getuid() != 0 {
                        return false
                    }
                }
            }
        }
        "unix" | "unixgram" => {
            when runtime::GOOS is {
                "android" | "fuchsia" | "hurd" | "ios" | "js" | "nacl" | "plan9" | "wasip1" | "windows" => {
                    return false
                }
                "aix" => {
                    return unix_strm_dgram_enabled()
                }
            }
        }
        "unixpacket" => {
            when runtime::GOOS is {
                "aix" | "android" | "fuchsia" | "hurd" | "darwin" | "ios" | "js" | "nacl" | "plan9" | "wasip1" | "windows" | "zos" => {
                    return false
                }
            }
        }
    }
    when ss[0] is {
        "tcp4" | "udp4" | "ip4" => {
            return supports_i_pv4()
        }
        "tcp6" | "udp6" | "ip6" => {
            return supports_i_pv6()
        }
    }
    return true
}

// testable_address reports whether address of network is testable on
// the current platform configuration.
export function testable_address(network: string, address: string) -> boolean {
    {
        let ss = strings::split(network, ":")
        when ss[0] is {
            "unix" | "unixgram" | "unixpacket" => {
                if address[0] == '@' and runtime::GOOS != "linux" {
                    return false
                }
            }
        }
    }
    return true
}

// new_local_listener returns a listener which listens to a loopback IP
// address or local file system path.
// The provided network must be "tcp", "tcp4", "tcp6", "unix" or
// "unixpacket".
export function new_local_listener(network: string) -> (net::Listener, Error) {
    stack_once.do(probe_stack)
    when network is {
        "tcp" => {
            if can_listen_tcp4_on_loopback {
                {
                    let (ln, err) = net::listen("tcp4", "127.0.0.1:0")
                    if err == nil {
                        return (ln, nil)
                    }
                }
            }
            if can_listen_tcp6_on_loopback {
                return net::listen("tcp6", "[::1]:0")
            }
        }
        "tcp4" => {
            if can_listen_tcp4_on_loopback {
                return net::listen("tcp4", "127.0.0.1:0")
            }
        }
        "tcp6" => {
            if can_listen_tcp6_on_loopback {
                return net::listen("tcp6", "[::1]:0")
            }
        }
        "unix" | "unixpacket" => {
            let (path, err) = local_path()
            if err != nil {
                return (nil, err)
            }
            return net::listen(network, path)
        }
    }
    return (nil, fmt::errorf("%s is not supported on %s/%s", network, runtime::GOOS, runtime::GOARCH))
}

// new_local_packet_listener returns a packet listener which listens to a
// loopback IP address or local file system path.
// The provided network must be "udp", "udp4", "udp6" or "unixgram".
export function new_local_packet_listener(network: string) -> (net::PacketConn, Error) {
    stack_once.do(probe_stack)
    when network is {
        "udp" => {
            if can_listen_tcp4_on_loopback {
                {
                    let (c, err) = net::listen_packet("udp4", "127.0.0.1:0")
                    if err == nil {
                        return (c, nil)
                    }
                }
            }
            if can_listen_tcp6_on_loopback {
                return net::listen_packet("udp6", "[::1]:0")
            }
        }
        "udp4" => {
            if can_listen_tcp4_on_loopback {
                return net::listen_packet("udp4", "127.0.0.1:0")
            }
        }
        "udp6" => {
            if can_listen_tcp6_on_loopback {
                return net::listen_packet("udp6", "[::1]:0")
            }
        }
        "unixgram" => {
            let (path, err) = local_path()
            if err != nil {
                return (nil, err)
            }
            return net::listen_packet(network, path)
        }
    }
    return (nil, fmt::errorf("%s is not supported on %s/%s", network, runtime::GOOS, runtime::GOARCH))
}

// local_path returns a local path that can be used for Unix-domain
// protocol testing.
export function local_path() -> (string, Error) {
    let mutable dir = ""
    if runtime::GOOS == "darwin" {
        dir = "/tmp"
    }
    let (mutable f, err) = os::create_temp(dir, "go-nettest")
    if err != nil {
        return ("", err)
    }
    let path = f.name()
    f.close()
    os::remove(path)
    return (path, nil)
}

// multicast_source returns a unicast IP address on ifi when ifi is an
// IP multicast-capable network interface.
// The provided network must be "ip", "ip4" or "ip6".
export function multicast_source(network: string, ifi: &net::Interface) -> (net::IP, Error) {
    when network is {
        "ip" | "ip4" | "ip6" => {
        }
        _ => {
            return (nil, err_no_available_address)
        }
    }
    if ifi == nil or ifi.flags & net::FLAG_UP == 0 or ifi.flags & net::FLAG_MULTICAST == 0 {
        return (nil, err_no_available_address)
    }
    let (ip, ok) = has_routable_ip(network, ifi)
    if not ok {
        return (nil, err_no_available_address)
    }
    return (ip, nil)
}

// loopback_interface returns an available logical network interface
// for loopback test.
export function loopback_interface() -> (&net::Interface, Error) {
    let (ift, err) = net::interfaces()
    if err != nil {
        return (nil, err_no_available_interface)
    }
    for ifi in ift {
        if ifi.flags & net::FLAG_LOOPBACK != 0 and ifi.flags & net::FLAG_UP != 0 {
            return (&ifi, nil)
        }
    }
    return (nil, err_no_available_interface)
}

// routed_interface returns a network interface that can route IP
// traffic and satisfies flags.
// The provided network must be "ip", "ip4" or "ip6".
export function routed_interface(network: string, flags: net::Flags) -> (&net::Interface, Error) {
    when network is {
        "ip" | "ip4" | "ip6" => {
        }
        _ => {
            return (nil, err_no_available_interface)
        }
    }
    let (ift, err) = net::interfaces()
    if err != nil {
        return (nil, err_no_available_interface)
    }
    for ifi in ift {
        if ifi.flags & flags != flags {
            continue
        }
        {
            let (_, ok) = has_routable_ip(network, &ifi)
            if not ok {
                continue
            }
        }
        return (&ifi, nil)
    }
    return (nil, err_no_available_interface)
}

function has_routable_ip(network: string, mutable ifi: &net::Interface) -> (net::IP, boolean) {
    let (ifat, err) = ifi.addrs()
    if err != nil {
        return (nil, false)
    }
    for ifa in ifat {
        when ifa is {
            &net::IPAddr as ifa => {
                {
                    let (ip, ok) = routable_ip(network, ifa.ip)
                    if ok {
                        return (ip, true)
                    }
                }
            }
            &net::IPNet as ifa => {
                {
                    let (ip, ok) = routable_ip(network, ifa.ip)
                    if ok {
                        return (ip, true)
                    }
                }
            }
        }
    }
    return (nil, false)
}

function routable_ip(network: string, ip: net::IP) -> (net::IP, boolean) {
    if not ip.is_loopback() and not ip.is_link_local_unicast() and not ip.is_global_unicast() {
        return (nil, false)
    }
    when network is {
        "ip4" => {
            {
                let ip = ip.to4()
                if ip != nil {
                    return (ip, true)
                }
            }
        }
        "ip6" => {
            if ip.is_loopback() {
                return (nil, false)
            }
            {
                let ip = ip.to16()
                if ip != nil and ip.to4() == nil {
                    return (ip, true)
                }
            }
        }
        _ => {
            {
                let ip = ip.to4()
                if ip != nil {
                    return (ip, true)
                }
            }
            {
                let ip = ip.to16()
                if ip != nil {
                    return (ip, true)
                }
            }
        }
    }
    return (nil, false)
}

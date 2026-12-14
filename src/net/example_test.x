// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/example_test.go
module net_test

import context
import fmt
import io
import log
import net
import time

export function example_listener() {
    let (l, err) = net::listen("tcp", ":2000")
    if err != nil {
        log::fatal(err)
    }
    defer l.close()
    loop {
        let (conn, err) = l.accept()
        if err != nil {
            log::fatal(err)
        }
        concurrently { function(c: net::Conn) {
            io::copy(c, c)
            c.close()
        }(conn) }
    }
}

export function example_dialer() {
    let mutable d = net::Dialer {}
    let (ctx, cancel) = context::with_timeout(context::background(), time::MINUTE)
    defer cancel()
    let (conn, err) = d.dial_context(ctx, "tcp", "localhost:12345")
    if err != nil {
        log::fatalf("Failed to dial: %v", err)
    }
    defer conn.close()
    {
        let (_, err) = conn.write("Hello, World!" as [byte])
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_dialer_unix() {
    let mutable d = net::Dialer {}
    let (ctx, cancel) = context::with_timeout(context::background(), time::MINUTE)
    defer cancel()
    d.local_addr = nil
    let mutable raddr = net::UnixAddr { name: "/path/to/unix.sock", net: "unix" }
    let (conn, err) = d.dial_context(ctx, "unix", raddr.string())
    if err != nil {
        log::fatalf("Failed to dial: %v", err)
    }
    defer conn.close()
    {
        let (_, err) = conn.write("Hello, socket!" as [byte])
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_i_pv4() {
    fmt::println(net::i_pv4(8, 8, 8, 8))
}

export function example_parse_cidr() {
    let (ipv4_addr, ipv4_net, mutable err) = net::parse_cidr("192.0.2.1/24")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(ipv4_addr)
    fmt::println(ipv4_net)
    let mutable ipv6_addr: net::IP = nil
    let mutable ipv6_net: &net::IPNet = nil
    (ipv6_addr, ipv6_net, err) = net::parse_cidr("2001:db8:a0b:12f0::1/32")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(ipv6_addr)
    fmt::println(ipv6_net)
}

export function example_parse_ip() {
    fmt::println(net::parse_ip("192.0.2.1"))
    fmt::println(net::parse_ip("2001:db8::68"))
    fmt::println(net::parse_ip("192.0.2"))
}

export function example_ip_default_mask() {
    let ip = net::parse_ip("192.0.2.1")
    fmt::println(ip.default_mask())
}

export function example_ip_equal() {
    let ipv4_dns = net::parse_ip("8.8.8.8")
    let ipv4_lo = net::parse_ip("127.0.0.1")
    let ipv6_dns = net::parse_ip("0:0:0:0:0:FFFF:0808:0808")
    fmt::println(ipv4_dns.equal(ipv4_dns))
    fmt::println(ipv4_dns.equal(ipv4_lo))
    fmt::println(ipv4_dns.equal(ipv6_dns))
}

export function example_ip_is_global_unicast() {
    let ipv6_global = net::parse_ip("2000::")
    let ipv6_uniq_local = net::parse_ip("2000::")
    let ipv6_multi = net::parse_ip("FF00::")
    let ipv4_private = net::parse_ip("10.255.0.0")
    let ipv4_public = net::parse_ip("8.8.8.8")
    let ipv4_broadcast = net::parse_ip("255.255.255.255")
    fmt::println(ipv6_global.is_global_unicast())
    fmt::println(ipv6_uniq_local.is_global_unicast())
    fmt::println(ipv6_multi.is_global_unicast())
    fmt::println(ipv4_private.is_global_unicast())
    fmt::println(ipv4_public.is_global_unicast())
    fmt::println(ipv4_broadcast.is_global_unicast())
}

export function example_ip_is_interface_local_multicast() {
    let ipv6_interface_local_multi = net::parse_ip("ff01::1")
    let ipv6_global = net::parse_ip("2000::")
    let ipv4 = net::parse_ip("255.0.0.0")
    fmt::println(ipv6_interface_local_multi.is_interface_local_multicast())
    fmt::println(ipv6_global.is_interface_local_multicast())
    fmt::println(ipv4.is_interface_local_multicast())
}

export function example_ip_is_link_local_multicast() {
    let ipv6_link_local_multi = net::parse_ip("ff02::2")
    let ipv6_link_local_uni = net::parse_ip("fe80::")
    let ipv4_link_local_multi = net::parse_ip("224.0.0.0")
    let ipv4_link_local_uni = net::parse_ip("169.254.0.0")
    fmt::println(ipv6_link_local_multi.is_link_local_multicast())
    fmt::println(ipv6_link_local_uni.is_link_local_multicast())
    fmt::println(ipv4_link_local_multi.is_link_local_multicast())
    fmt::println(ipv4_link_local_uni.is_link_local_multicast())
}

export function example_ip_is_link_local_unicast() {
    let ipv6_link_local_uni = net::parse_ip("fe80::")
    let ipv6_global = net::parse_ip("2000::")
    let ipv4_link_local_uni = net::parse_ip("169.254.0.0")
    let ipv4_link_local_multi = net::parse_ip("224.0.0.0")
    fmt::println(ipv6_link_local_uni.is_link_local_unicast())
    fmt::println(ipv6_global.is_link_local_unicast())
    fmt::println(ipv4_link_local_uni.is_link_local_unicast())
    fmt::println(ipv4_link_local_multi.is_link_local_unicast())
}

export function example_ip_is_loopback() {
    let ipv6_lo = net::parse_ip("::1")
    let ipv6 = net::parse_ip("ff02::1")
    let ipv4_lo = net::parse_ip("127.0.0.0")
    let ipv4 = net::parse_ip("128.0.0.0")
    fmt::println(ipv6_lo.is_loopback())
    fmt::println(ipv6.is_loopback())
    fmt::println(ipv4_lo.is_loopback())
    fmt::println(ipv4.is_loopback())
}

export function example_ip_is_multicast() {
    let ipv6_multi = net::parse_ip("FF00::")
    let ipv6_link_local_multi = net::parse_ip("ff02::1")
    let ipv6_lo = net::parse_ip("::1")
    let ipv4_multi = net::parse_ip("239.0.0.0")
    let ipv4_link_local_multi = net::parse_ip("224.0.0.0")
    let ipv4_lo = net::parse_ip("127.0.0.0")
    fmt::println(ipv6_multi.is_multicast())
    fmt::println(ipv6_link_local_multi.is_multicast())
    fmt::println(ipv6_lo.is_multicast())
    fmt::println(ipv4_multi.is_multicast())
    fmt::println(ipv4_link_local_multi.is_multicast())
    fmt::println(ipv4_lo.is_multicast())
}

export function example_ip_is_private() {
    let ipv6_private = net::parse_ip("fc00::")
    let ipv6_public = net::parse_ip("fe00::")
    let ipv4_private = net::parse_ip("10.255.0.0")
    let ipv4_public = net::parse_ip("11.0.0.0")
    fmt::println(ipv6_private.is_private())
    fmt::println(ipv6_public.is_private())
    fmt::println(ipv4_private.is_private())
    fmt::println(ipv4_public.is_private())
}

export function example_ip_is_unspecified() {
    let ipv6_unspecified = net::parse_ip("::")
    let ipv6_specified = net::parse_ip("fe00::")
    let ipv4_unspecified = net::parse_ip("0.0.0.0")
    let ipv4_specified = net::parse_ip("8.8.8.8")
    fmt::println(ipv6_unspecified.is_unspecified())
    fmt::println(ipv6_specified.is_unspecified())
    fmt::println(ipv4_unspecified.is_unspecified())
    fmt::println(ipv4_specified.is_unspecified())
}

export function example_ip_mask() {
    let ipv4_addr = net::parse_ip("192.0.2.1")
    let ipv4_mask = net::cidr_mask(24, 32)
    fmt::println(ipv4_addr.mask(ipv4_mask))
    let ipv6_addr = net::parse_ip("2001:db8:a0b:12f0::1")
    let ipv6_mask = net::cidr_mask(32, 128)
    fmt::println(ipv6_addr.mask(ipv6_mask))
}

export function example_ip_string() {
    let ipv6: net::IP = [0xfc, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let ipv4 = net::i_pv4(10, 255, 0, 0)
    fmt::println(ipv6.string())
    fmt::println(ipv4.string())
}

export function example_ip_to16() {
    let ipv6: net::IP = [0xfc, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let ipv4 = net::i_pv4(10, 255, 0, 0)
    fmt::println(ipv6.to16())
    fmt::println(ipv4.to16())
}

export function example_ip_to4() {
    let ipv6: net::IP = [0xfc, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let ipv4 = net::i_pv4(10, 255, 0, 0)
    fmt::println(ipv6.to4())
    fmt::println(ipv4.to4())
}

export function example_cidr_mask() {
    fmt::println(net::cidr_mask(31, 32))
    fmt::println(net::cidr_mask(64, 128))
}

export function example_i_pv4_mask() {
    fmt::println(net::i_pv4_mask(255, 255, 255, 0))
}

export function example_udp_conn_write_to() {
    let (conn, mutable err) = net::listen_packet("udp", ":0")
    if err != nil {
        log::fatal(err)
    }
    defer conn.close()
    let mutable dst: &net::UDPAddr = nil
    (dst, err) = net::resolve_udp_addr("udp", "192.0.2.1:2000")
    if err != nil {
        log::fatal(err)
    }
    (_, err) = conn.write_to("data" as [byte], dst)
    if err != nil {
        log::fatal(err)
    }
}

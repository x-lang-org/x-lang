// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/udpsock_plan9.go
module net

import context
import errors
import net.netip
import os
import syscall

function (mutable c: &UDPConn).read_from_inner(b: [byte], mutable addr: &UDPAddr) -> (integer, &UDPAddr, Error) {
    let mutable buf = ([byte])::with_length(UDP_HEADER_SIZE + b.length())
    let (m, err) = c.conn.fd.read(buf)
    if err != nil {
        return (0, nil, err)
    }
    if m < UDP_HEADER_SIZE {
        return (0, nil, errors::new("short read reading UDP header"))
    }
    buf = buf[..<m]
    let mutable h: &UdpHeader = nil
    (h, buf) = unmarshal_udp_header(buf)
    let n = b.copy_from(buf)
    *addr = UDPAddr { ip: h.raddr, port: h.rport as integer }
    return (n, addr, nil)
}

function (mutable c: &UDPConn).read_from_addr_port(b: [byte]) -> (integer, netip::AddrPort, Error) {
    let mutable buf = ([byte])::with_length(UDP_HEADER_SIZE + b.length())
    let (m, err) = c.conn.fd.read(buf)
    if err != nil {
        return (0, netip::AddrPort {}, err)
    }
    if m < UDP_HEADER_SIZE {
        return (0, netip::AddrPort {}, errors::new("short read reading UDP header"))
    }
    buf = buf[..<m]
    let mutable h: &UdpHeader = nil
    (h, buf) = unmarshal_udp_header(buf)
    let n = b.copy_from(buf)
    let (ip, _) = netip::addr_from_slice(h.raddr)
    let addr = netip::addr_port_from(ip, h.rport)
    return (n, addr, nil)
}

function (c: &UDPConn).read_msg(b: [byte], oob: [byte]) -> (integer, integer, integer, netip::AddrPort, Error) {
    return (0, 0, 0, netip::AddrPort {}, syscall::eplan9)
}

function (mutable c: &UDPConn).write_to_inner(b: [byte], addr: &UDPAddr) -> (integer, Error) {
    if addr == nil {
        return (0, err_missing_address)
    }
    let mutable h = &UdpHeader {}
    h.raddr = addr.ip.to16()
    h.laddr = (assert_as<&UDPAddr>(c.conn.fd.laddr)).ip.to16()
    h.ifcaddr = i_pv6zero
    h.rport = addr.port as uint16
    h.lport = (assert_as<&UDPAddr>(c.conn.fd.laddr)).port as uint16
    let buf = ([byte])::with_length(UDP_HEADER_SIZE + b.length())
    let i = buf.copy_from(h.bytes())
    buf[i..].copy_from(b)
    {
        let (_, err) = c.conn.fd.write(buf)
        if err != nil {
            return (0, err)
        }
    }
    return (b.length(), nil)
}

function (mutable c: &UDPConn).write_to_addr_port(b: [byte], addr: netip::AddrPort) -> (integer, Error) {
    return c.write_to_inner(b, udp_addr_from_addr_port(addr))
}

function (c: &UDPConn).write_msg(b: [byte], oob: [byte], addr: &UDPAddr) -> (integer, integer, Error) {
    return (0, 0, syscall::eplan9)
}

function (c: &UDPConn).write_msg_addr_port(b: [byte], oob: [byte], addr: netip::AddrPort) -> (integer, integer, Error) {
    return (0, 0, syscall::eplan9)
}

function (sd: &SysDialer).dial_udp(ctx: context::Context, laddr: &UDPAddr, raddr: &UDPAddr) -> (&UDPConn, Error) {
    let (fd, err) = dial_plan9(ctx, sd.network, laddr, raddr)
    if err != nil {
        return (nil, err)
    }
    return (new_udp_conn(fd), nil)
}

const UDP_HEADER_SIZE = 16 * 3 + 2 * 2

struct UdpHeader {
    raddr: IP,
    laddr: IP,
    ifcaddr: IP,
    rport: uint16,
    lport: uint16,
}

export function (h: &UdpHeader).bytes() -> [byte] {
    let mutable b = ([byte])::with_length(UDP_HEADER_SIZE)
    let mutable i = 0
    i += b[i..<i + 16].copy_from(h.raddr)
    i += b[i..<i + 16].copy_from(h.laddr)
    i += b[i..<i + 16].copy_from(h.ifcaddr)
    (b[i], b[i + 1], i) = ((h.rport >> 8) as byte, h.rport as byte, i + 2)
    (b[i], b[i + 1], i) = ((h.lport >> 8) as byte, h.lport as byte, i + 2)
    return b
}

function unmarshal_udp_header(mutable b: [byte]) -> (&UdpHeader, [byte]) {
    let mutable h = &UdpHeader {}
    (h.raddr, b) = (b[..<16] as IP, b[16..])
    (h.laddr, b) = (b[..<16] as IP, b[16..])
    (h.ifcaddr, b) = (b[..<16] as IP, b[16..])
    (h.rport, b) = (((b[0] as uint16) << 8) | (b[1] as uint16), b[2..])
    (h.lport, b) = (((b[0] as uint16) << 8) | (b[1] as uint16), b[2..])
    return (h, b)
}

function (sl: &SysListener).listen_udp(ctx: context::Context, laddr: &UDPAddr) -> (&UDPConn, Error) {
    let (mutable l, mutable err) = listen_plan9(ctx, sl.network, laddr)
    if err != nil {
        return (nil, err)
    }
    (_, err) = l.ctl.write_string("headers")
    if err != nil {
        return (nil, err)
    }
    (l.data, err) = os::open_file(l.dir + "/data", os::O_RDWR, 0)
    if err != nil {
        return (nil, err)
    }
    return (new_udp_conn(l.net_fd()), nil)
}

function (sl: &SysListener).listen_multicast_udp(ctx: context::Context, mutable ifi: &Interface, gaddr: &UDPAddr) -> (&UDPConn, Error) {
    let (mutable l, mutable err) = listen_plan9(ctx, sl.network, &UDPAddr { ip: nil, port: gaddr.port, zone: gaddr.zone })
    if err != nil {
        return (nil, err)
    }
    (_, err) = l.ctl.write_string("headers")
    if err != nil {
        return (nil, err)
    }
    let mutable addrs: [Addr] = nil
    if ifi != nil {
        (addrs, err) = ifi.addrs()
        if err != nil {
            return (nil, err)
        }
    } else {
        (addrs, err) = interface_addrs()
        if err != nil {
            return (nil, err)
        }
    }
    let have4 = gaddr.ip.to4() != nil
    for addr in addrs {
        {
            let (ipnet, ok) = try_as<&IPNet>(addr)
            if ok and (ipnet.ip.to4() != nil) == have4 {
                (_, err) = l.ctl.write_string("addmulti " + ipnet.ip.string() + " " + gaddr.ip.string())
                if err != nil {
                    return (nil, &OpError { op: "addmulti", net: "", source: nil, addr: ipnet, err: err })
                }
            }
        }
    }
    (l.data, err) = os::open_file(l.dir + "/data", os::O_RDWR, 0)
    if err != nil {
        return (nil, err)
    }
    return (new_udp_conn(l.net_fd()), nil)
}

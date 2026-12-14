// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/net/udpsock_posix.go
module net

import context
import net.netip
import syscall

function sockaddr_to_udp(sa: syscall::Sockaddr) -> Addr {
    when sa is {
        &syscall::SockaddrInet4 as sa => {
            return &UDPAddr { ip: sa.addr[0..], port: sa.port }
        }
        &syscall::SockaddrInet6 as sa => {
            return &UDPAddr { ip: sa.addr[0..], port: sa.port, zone: zone_cache.name(sa.zone_id as integer) }
        }
    }
    return nil
}

function (a: &UDPAddr).family() -> integer {
    if a == nil or a.ip.length() <= I_PV4LEN {
        return syscall::AF_INET
    }
    if a.ip.to4() != nil {
        return syscall::AF_INET
    }
    return syscall::AF_INET6
}

function (a: &UDPAddr).sockaddr(family: integer) -> (syscall::Sockaddr, Error) {
    if a == nil {
        return (nil, nil)
    }
    return ip_to_sockaddr(family, a.ip, a.port, a.zone)
}

function (a: &UDPAddr).to_local(net: string) -> Sockaddr {
    return &UDPAddr { ip: loopback_ip(net), port: a.port, zone: a.zone }
}

function (mutable c: &UDPConn).read_from_inner(b: [byte], mutable addr: &UDPAddr) -> (integer, &UDPAddr, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    when c.conn.fd.family is {
        syscall::AF_INET => {
            let mutable from = syscall::SockaddrInet4 {}
            (n, err) = c.conn.fd.fake_net_fd.read_from_inet4(b, &from)
            if err == nil {
                let ip = from.addr
                *addr = UDPAddr { ip: ip[..], port: from.port }
            }
        }
        syscall::AF_INET6 => {
            let mutable from = syscall::SockaddrInet6 {}
            (n, err) = c.conn.fd.fake_net_fd.read_from_inet6(b, &from)
            if err == nil {
                let ip = from.addr
                *addr = UDPAddr { ip: ip[..], port: from.port, zone: zone_cache.name(from.zone_id as integer) }
            }
        }
    }
    if err != nil {
        addr = nil
    }
    return (n, addr, err)
}

function (mutable c: &UDPConn).read_from_addr_port(b: [byte]) -> (integer, netip::AddrPort, Error) {
    let mutable n: integer = 0
    let mutable addr = netip::AddrPort {}
    let mutable err: Error = nil
    let mutable ip = netip::Addr {}
    let mutable port: integer = 0
    when c.conn.fd.family is {
        syscall::AF_INET => {
            let mutable from = syscall::SockaddrInet4 {}
            (n, err) = c.conn.fd.fake_net_fd.read_from_inet4(b, &from)
            if err == nil {
                ip = netip::addr_from4(from.addr)
                port = from.port
            }
        }
        syscall::AF_INET6 => {
            let mutable from = syscall::SockaddrInet6 {}
            (n, err) = c.conn.fd.fake_net_fd.read_from_inet6(b, &from)
            if err == nil {
                ip = netip::addr_from16(from.addr).with_zone(zone_cache.name(from.zone_id as integer))
                port = from.port
            }
        }
    }
    if err == nil {
        addr = netip::addr_port_from(ip, port as uint16)
    }
    return (n, addr, err)
}

function (mutable c: &UDPConn).read_msg(b: [byte], oob: [byte]) -> (integer, integer, integer, netip::AddrPort, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr = netip::AddrPort {}
    let mutable err: Error = nil
    when c.conn.fd.family is {
        syscall::AF_INET => {
            let mutable sa = syscall::SockaddrInet4 {}
            (n, oobn, flags, err) = c.conn.fd.fake_net_fd.read_msg_inet4(b, oob, 0, &sa)
            let ip = netip::addr_from4(sa.addr)
            addr = netip::addr_port_from(ip, sa.port as uint16)
        }
        syscall::AF_INET6 => {
            let mutable sa = syscall::SockaddrInet6 {}
            (n, oobn, flags, err) = c.conn.fd.fake_net_fd.read_msg_inet6(b, oob, 0, &sa)
            let ip = netip::addr_from16(sa.addr).with_zone(zone_cache.name(sa.zone_id as integer))
            addr = netip::addr_port_from(ip, sa.port as uint16)
        }
    }
    return (n, oobn, flags, addr, err)
}

function (mutable c: &UDPConn).write_to_inner(b: [byte], addr: &UDPAddr) -> (integer, Error) {
    if c.conn.fd.is_connected {
        return (0, err_write_to_connected)
    }
    if addr == nil {
        return (0, err_missing_address)
    }
    when c.conn.fd.family is {
        syscall::AF_INET => {
            let (mutable sa, err) = ip_to_sockaddr_inet4(addr.ip, addr.port)
            if err != nil {
                return (0, err)
            }
            return c.conn.fd.fake_net_fd.write_to_inet4(b, &sa)
        }
        syscall::AF_INET6 => {
            let (mutable sa, err) = ip_to_sockaddr_inet6(addr.ip, addr.port, addr.zone)
            if err != nil {
                return (0, err)
            }
            return c.conn.fd.fake_net_fd.write_to_inet6(b, &sa)
        }
        _ => {
            return (0, &AddrError { err: "invalid address family", addr: addr.ip.string() })
        }
    }
}

function (mutable c: &UDPConn).write_to_addr_port(b: [byte], addr: netip::AddrPort) -> (integer, Error) {
    if c.conn.fd.is_connected {
        return (0, err_write_to_connected)
    }
    if not addr.is_valid() {
        return (0, err_missing_address)
    }
    when c.conn.fd.family is {
        syscall::AF_INET => {
            let (mutable sa, err) = addr_port_to_sockaddr_inet4(addr)
            if err != nil {
                return (0, err)
            }
            return c.conn.fd.fake_net_fd.write_to_inet4(b, &sa)
        }
        syscall::AF_INET6 => {
            let (mutable sa, err) = addr_port_to_sockaddr_inet6(addr)
            if err != nil {
                return (0, err)
            }
            return c.conn.fd.fake_net_fd.write_to_inet6(b, &sa)
        }
        _ => {
            return (0, &AddrError { err: "invalid address family", addr: addr.addr().string() })
        }
    }
}

function (mutable c: &UDPConn).write_msg(b: [byte], oob: [byte], mutable addr: &UDPAddr) -> (integer, integer, Error) {
    let mutable err: Error = nil
    if c.conn.fd.is_connected and addr != nil {
        return (0, 0, err_write_to_connected)
    }
    if not c.conn.fd.is_connected and addr == nil {
        return (0, 0, err_missing_address)
    }
    let mutable sa: syscall::Sockaddr = nil
    (sa, err) = addr.sockaddr(c.conn.fd.family)
    if err != nil {
        return (0, 0, err)
    }
    return c.conn.fd.fake_net_fd.write_msg(b, oob, sa)
}

function (mutable c: &UDPConn).write_msg_addr_port(b: [byte], oob: [byte], addr: netip::AddrPort) -> (integer, integer, Error) {
    if c.conn.fd.is_connected and addr.is_valid() {
        return (0, 0, err_write_to_connected)
    }
    if not c.conn.fd.is_connected and not addr.is_valid() {
        return (0, 0, err_missing_address)
    }
    when c.conn.fd.family is {
        syscall::AF_INET => {
            let mutable sap: &syscall::SockaddrInet4 = nil
            if addr.is_valid() {
                let (mutable sa, err) = addr_port_to_sockaddr_inet4(addr)
                if err != nil {
                    return (0, 0, err)
                }
                sap = &sa
            }
            return c.conn.fd.fake_net_fd.write_msg_inet4(b, oob, sap)
        }
        syscall::AF_INET6 => {
            let mutable sap: &syscall::SockaddrInet6 = nil
            if addr.is_valid() {
                let (mutable sa, err) = addr_port_to_sockaddr_inet6(addr)
                if err != nil {
                    return (0, 0, err)
                }
                sap = &sa
            }
            return c.conn.fd.fake_net_fd.write_msg_inet6(b, oob, sap)
        }
        _ => {
            return (0, 0, &AddrError { err: "invalid address family", addr: addr.addr().string() })
        }
    }
}

function (sd: &SysDialer).dial_udp(ctx: context::Context, laddr: &UDPAddr, raddr: &UDPAddr) -> (&UDPConn, Error) {
    let mutable ctrl_ctx_fn = sd.dialer.control_context
    if ctrl_ctx_fn == nil and sd.dialer.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sd.dialer.control(network, address, c)
        }
    }
    let (fd, err) = internet_socket(ctx, sd.network, laddr, raddr, syscall::SOCK_DGRAM, 0, "dial", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (new_udp_conn(fd), nil)
}

function (sl: &SysListener).listen_udp(ctx: context::Context, laddr: &UDPAddr) -> (&UDPConn, Error) {
    let mutable ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error = nil
    if sl.listen_config.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sl.listen_config.control(network, address, c)
        }
    }
    let (fd, err) = internet_socket(ctx, sl.network, laddr, nil, syscall::SOCK_DGRAM, 0, "listen", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (new_udp_conn(fd), nil)
}

function (sl: &SysListener).listen_multicast_udp(ctx: context::Context, ifi: &Interface, gaddr: &UDPAddr) -> (&UDPConn, Error) {
    let mutable ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error = nil
    if sl.listen_config.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sl.listen_config.control(network, address, c)
        }
    }
    let (fd, err) = internet_socket(ctx, sl.network, gaddr, nil, syscall::SOCK_DGRAM, 0, "listen", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    let mutable c = new_udp_conn(fd)
    {
        let ip4 = gaddr.ip.to4()
        if ip4 != nil {
            {
                let err = listen_i_pv4_multicast_udp(c, ifi, ip4)
                if err != nil {
                    c.conn.close()
                    return (nil, err)
                }
            }
        } else {
            {
                let err = listen_i_pv6_multicast_udp(c, ifi, gaddr.ip)
                if err != nil {
                    c.conn.close()
                    return (nil, err)
                }
            }
        }
    }
    return (c, nil)
}

function listen_i_pv4_multicast_udp(c: &UDPConn, ifi: &Interface, ip: IP) -> Error {
    if ifi != nil {
        {
            let err = set_i_pv4_multicast_interface(c.conn.fd, ifi)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = set_i_pv4_multicast_loopback(c.conn.fd, false)
        if err != nil {
            return err
        }
    }
    {
        let err = join_i_pv4_group(c.conn.fd, ifi, ip)
        if err != nil {
            return err
        }
    }
    return nil
}

function listen_i_pv6_multicast_udp(c: &UDPConn, ifi: &Interface, ip: IP) -> Error {
    if ifi != nil {
        {
            let err = set_i_pv6_multicast_interface(c.conn.fd, ifi)
            if err != nil {
                return err
            }
        }
    }
    {
        let err = set_i_pv6_multicast_loopback(c.conn.fd, false)
        if err != nil {
            return err
        }
    }
    {
        let err = join_i_pv6_group(c.conn.fd, ifi, ip)
        if err != nil {
            return err
        }
    }
    return nil
}

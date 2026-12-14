// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/net/iprawsock_posix.go
module net

import context
import syscall

function sockaddr_to_ip(sa: syscall::Sockaddr) -> Addr {
    when sa is {
        &syscall::SockaddrInet4 as sa => {
            return &IPAddr { ip: sa.addr[0..] }
        }
        &syscall::SockaddrInet6 as sa => {
            return &IPAddr { ip: sa.addr[0..], zone: zone_cache.name(sa.zone_id as integer) }
        }
    }
    return nil
}

function (a: &IPAddr).family() -> integer {
    if a == nil or a.ip.length() <= I_PV4LEN {
        return syscall::AF_INET
    }
    if a.ip.to4() != nil {
        return syscall::AF_INET
    }
    return syscall::AF_INET6
}

function (a: &IPAddr).sockaddr(family: integer) -> (syscall::Sockaddr, Error) {
    if a == nil {
        return (nil, nil)
    }
    return ip_to_sockaddr(family, a.ip, 0, a.zone)
}

function (a: &IPAddr).to_local(net: string) -> Sockaddr {
    return &IPAddr { ip: loopback_ip(net), zone: a.zone }
}

function (mutable c: &IPConn).read_from_inner(b: [byte]) -> (integer, &IPAddr, Error) {
    let mutable addr: &IPAddr = nil
    let (mutable n, sa, err) = c.conn.fd.fake_net_fd.read_from(b)
    when sa is {
        &syscall::SockaddrInet4 as sa => {
            addr = &IPAddr { ip: sa.addr[0..] }
            n = strip_i_pv4_header(n, b)
        }
        &syscall::SockaddrInet6 as sa => {
            addr = &IPAddr { ip: sa.addr[0..], zone: zone_cache.name(sa.zone_id as integer) }
        }
    }
    return (n, addr, err)
}

function strip_i_pv4_header(n: integer, b: [byte]) -> integer {
    if b.length() < 20 {
        return n
    }
    let l = ((b[0] & 0x0f) as integer) << 2
    if 20 > l or l > b.length() {
        return n
    }
    if b[0] >> 4 != 4 {
        return n
    }
    b.copy_from(b[l..])
    return n - l
}

function (mutable c: &IPConn).read_msg(b: [byte], oob: [byte]) -> (integer, integer, integer, &IPAddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr: &IPAddr = nil
    let mutable err: Error = nil
    let mutable sa: syscall::Sockaddr = nil
    (n, oobn, flags, sa, err) = c.conn.fd.fake_net_fd.read_msg(b, oob, 0)
    when sa is {
        &syscall::SockaddrInet4 as sa => {
            addr = &IPAddr { ip: sa.addr[0..] }
        }
        &syscall::SockaddrInet6 as sa => {
            addr = &IPAddr { ip: sa.addr[0..], zone: zone_cache.name(sa.zone_id as integer) }
        }
    }
    return (n, oobn, flags, addr, err)
}

function (mutable c: &IPConn).write_to_inner(b: [byte], mutable addr: &IPAddr) -> (integer, Error) {
    if c.conn.fd.is_connected {
        return (0, err_write_to_connected)
    }
    if addr == nil {
        return (0, err_missing_address)
    }
    let (sa, err) = addr.sockaddr(c.conn.fd.family)
    if err != nil {
        return (0, err)
    }
    return c.conn.fd.fake_net_fd.write_to(b, sa)
}

function (mutable c: &IPConn).write_msg(b: [byte], oob: [byte], mutable addr: &IPAddr) -> (integer, integer, Error) {
    let mutable err: Error = nil
    if c.conn.fd.is_connected {
        return (0, 0, err_write_to_connected)
    }
    if addr == nil {
        return (0, 0, err_missing_address)
    }
    let mutable sa: syscall::Sockaddr = nil
    (sa, err) = addr.sockaddr(c.conn.fd.family)
    if err != nil {
        return (0, 0, err)
    }
    return c.conn.fd.fake_net_fd.write_msg(b, oob, sa)
}

function (sd: &SysDialer).dial_ip(ctx: context::Context, laddr: &IPAddr, raddr: &IPAddr) -> (&IPConn, Error) {
    let (network, proto, mutable err) = parse_network(ctx, sd.network, true)
    if err != nil {
        return (nil, err)
    }
    when network is {
        "ip" | "ip4" | "ip6" => {
        }
        _ => {
            return (nil, sd.network as UnknownNetworkError)
        }
    }
    let mutable ctrl_ctx_fn = sd.dialer.control_context
    if ctrl_ctx_fn == nil and sd.dialer.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sd.dialer.control(network, address, c)
        }
    }
    let mutable fd: &NetFD = nil
    (fd, err) = internet_socket(ctx, network, laddr, raddr, syscall::SOCK_RAW, proto, "dial", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (new_ip_conn(fd), nil)
}

function (sl: &SysListener).listen_ip(ctx: context::Context, laddr: &IPAddr) -> (&IPConn, Error) {
    let (network, proto, mutable err) = parse_network(ctx, sl.network, true)
    if err != nil {
        return (nil, err)
    }
    when network is {
        "ip" | "ip4" | "ip6" => {
        }
        _ => {
            return (nil, sl.network as UnknownNetworkError)
        }
    }
    let mutable ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error = nil
    if sl.listen_config.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sl.listen_config.control(network, address, c)
        }
    }
    let mutable fd: &NetFD = nil
    (fd, err) = internet_socket(ctx, network, laddr, nil, syscall::SOCK_RAW, proto, "listen", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (new_ip_conn(fd), nil)
}

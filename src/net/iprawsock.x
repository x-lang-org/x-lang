// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/iprawsock.go
module net

import context
import net.netip
import syscall
import os
import time

function ip_addr_from_addr(addr: netip::Addr) -> &IPAddr {
    return &IPAddr { ip: addr.as_slice(), zone: addr.zone() }
}

// IPAddr represents the address of an IP end point.
export struct IPAddr {
    export ip: IP,
    export zone: string,
}

// IPAddr.network returns the address's network name, "ip".
export function (a: &IPAddr).network() -> string {
    return "ip"
}

export function (a: &IPAddr).string() -> string {
    if a == nil {
        return "<nil>"
    }
    let ip = ip_empty_string(a.ip)
    if a.zone != "" {
        return ip + "%" + a.zone
    }
    return ip
}

function (a: &IPAddr).is_wildcard() -> boolean {
    if a == nil or a.ip == nil {
        return true
    }
    return a.ip.is_unspecified()
}

function (a: &IPAddr).op_addr() -> Addr {
    if a == nil {
        return nil
    }
    return a
}

// resolve_ip_addr returns an address of IP end point.
// The network must be an IP network name.
// If the host in the address parameter is not a literal IP address,
// ResolveIPAddr resolves the address to an address of IP end point.
// Otherwise, it parses the address as a literal IP address.
// The address parameter can use a host name, but this is not
// recommended, because it will return at most one of the host name's
// IP addresses.
// See func `dial` for a description of the network and address
// parameters.
export function resolve_ip_addr(mutable network: string, address: string) -> (&IPAddr, Error) {
    if network == "" {
        network = "ip"
    }
    let (afnet, _, mutable err) = parse_network(context::background(), network, false)
    if err != nil {
        return (nil, err)
    }
    when afnet is {
        "ip" | "ip4" | "ip6" => {
        }
        _ => {
            return (nil, network as UnknownNetworkError)
        }
    }
    let mutable addrs: AddrList = nil
    (addrs, err) = default_resolver.internet_addr_list(context::background(), afnet, address)
    if err != nil {
        return (nil, err)
    }
    return (assert_as<&IPAddr>(addrs.for_resolve(network, address)), nil)
}

// IPConn is the implementation of the `Conn` and `PacketConn` interfaces
// for IP network connections.
export struct IPConn {
    conn: Conn_inner,
}

export function (self_recv: &IPConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: &IPConn).file() -> (&os::File, Error) {
    return self_recv.conn.file()
}

export function (self_recv: &IPConn).local_addr() -> Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: &IPConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: &IPConn).remote_addr() -> Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: &IPConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: &IPConn).set_read_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_read_buffer(bytes)
}

export function (self_recv: &IPConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: &IPConn).set_write_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_write_buffer(bytes)
}

export function (self_recv: &IPConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: &IPConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

function (self_recv: &IPConn).ok() -> boolean {
    return self_recv.conn.ok()
}

function (self_recv: &IPConn).write_buffers(v: &Buffers) -> (int64, Error) {
    return self_recv.conn.write_buffers(v)
}

// IPConn.syscall_conn returns a raw network connection.
// This implements the `syscall::Conn` interface.
export function (mutable c: &IPConn).syscall_conn() -> (syscall::RawConn, Error) {
    if not c.conn.ok() {
        return (nil, syscall::EINVAL)
    }
    return (new_raw_conn(c.conn.fd), nil)
}

// IPConn.read_from_ip acts like ReadFrom but returns an IPAddr.
export function (mutable c: &IPConn).read_from_ip(b: [byte]) -> (integer, &IPAddr, Error) {
    if not c.conn.ok() {
        return (0, nil, syscall::EINVAL)
    }
    let (n, addr, mutable err) = c.read_from_inner(b)
    if err != nil {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, addr, err)
}

// IPConn.read_from implements the `PacketConn` ReadFrom method.
export function (mutable c: &IPConn).read_from(b: [byte]) -> (integer, Addr, Error) {
    if not c.conn.ok() {
        return (0, nil, syscall::EINVAL)
    }
    let (n, addr, mutable err) = c.read_from_inner(b)
    if err != nil {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    if addr == nil {
        return (n, nil, err)
    }
    return (n, addr, err)
}

// IPConn.read_msg_ip reads a message from c, copying the payload into b and
// the associated out-of-band data into oob. It returns the number of
// bytes copied into b, the number of bytes copied into oob, the flags
// that were set on the message and the source address of the message.
// The packages golang.org/x/net/ipv4 and golang.org/x/net/ipv6 can be
// used to manipulate IP-level socket options in oob.
export function (mutable c: &IPConn).read_msg_ip(b: [byte], oob: [byte]) -> (integer, integer, integer, &IPAddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr: &IPAddr = nil
    let mutable err: Error = nil
    if not c.conn.ok() {
        return (0, 0, 0, nil, syscall::EINVAL)
    }
    (n, oobn, flags, addr, err) = c.read_msg(b, oob)
    if err != nil {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, oobn, flags, addr, err)
}

// IPConn.write_to_ip acts like `IPConn.write_to` but takes an `IPAddr`.
export function (mutable c: &IPConn).write_to_ip(b: [byte], mutable addr: &IPAddr) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.write_to_inner(b, addr)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr.op_addr(), err: err }
    }
    return (n, err)
}

// IPConn.write_to implements the `PacketConn` WriteTo method.
export function (mutable c: &IPConn).write_to(b: [byte], addr: Addr) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (mutable a, ok) = try_as<&IPAddr>(addr)
    if not ok {
        return (0, &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr, err: syscall::EINVAL })
    }
    let (n, mutable err) = c.write_to_inner(b, a)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: a.op_addr(), err: err }
    }
    return (n, err)
}

// IPConn.write_msg_ip writes a message to addr via c, copying the payload from
// b and the associated out-of-band data from oob. It returns the
// number of payload and out-of-band bytes written.
// The packages golang.org/x/net/ipv4 and golang.org/x/net/ipv6 can be
// used to manipulate IP-level socket options in oob.
export function (mutable c: &IPConn).write_msg_ip(b: [byte], oob: [byte], mutable addr: &IPAddr) -> (integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable err: Error = nil
    if not c.conn.ok() {
        return (0, 0, syscall::EINVAL)
    }
    (n, oobn, err) = c.write_msg(b, oob, addr)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr.op_addr(), err: err }
    }
    return (n, oobn, err)
}

function new_ip_conn(fd: &NetFD) -> &IPConn {
    return &IPConn { conn: Conn_inner { fd: fd } }
}

// dial_ip acts like `dial` for IP networks.
// The network must be an IP network name; see func Dial for details.
// If laddr is nil, a local address is automatically chosen.
// If the IP field of raddr is nil or an unspecified IP address, the
// local system is assumed.
export function dial_ip(network: string, laddr: &IPAddr, raddr: &IPAddr) -> (&IPConn, Error) {
    return dial_ip_inner(context::background(), nil, network, laddr, raddr)
}

function dial_ip_inner(ctx: context::Context, dialer: &Dialer, network: string, mutable laddr: &IPAddr, mutable raddr: &IPAddr) -> (&IPConn, Error) {
    if raddr == nil {
        return (nil, &OpError { op: "dial", net: network, source: laddr.op_addr(), addr: nil, err: err_missing_address })
    }
    let mutable sd = &SysDialer { network: network, address: raddr.string() }
    if dialer != nil {
        sd.dialer = *dialer
    }
    let (c, err) = sd.dial_ip(ctx, laddr, raddr)
    if err != nil {
        return (nil, &OpError { op: "dial", net: network, source: laddr.op_addr(), addr: raddr.op_addr(), err: err })
    }
    return (c, nil)
}

// listen_ip acts like `listen_packet` for IP networks.
// The network must be an IP network name; see func Dial for details.
// If the IP field of laddr is nil or an unspecified IP address,
// ListenIP listens on all available IP addresses of the local system
// except multicast IP addresses.
export function listen_ip(network: string, mutable laddr: &IPAddr) -> (&IPConn, Error) {
    if laddr == nil {
        laddr = &IPAddr {}
    }
    let mutable sl = &SysListener { network: network, address: laddr.string() }
    let (c, err) = sl.listen_ip(context::background(), laddr)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: err })
    }
    return (c, nil)
}

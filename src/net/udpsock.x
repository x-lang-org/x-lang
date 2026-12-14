// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/udpsock.go
module net

import context
import internal.strconv
import net.netip
import syscall
import os
import time

// UDPAddr represents the address of a UDP end point.
export struct UDPAddr {
    export ip: IP,
    export port: integer,
    export zone: string,
}

// UDPAddr.addr_port returns the `UDPAddr` a as a `netip::AddrPort`.
// If a.Port does not fit in a uint16, it's silently truncated.
// If a is nil, a zero value is returned.
export function (a: &UDPAddr).addr_port() -> netip::AddrPort {
    if a == nil {
        return netip::AddrPort {}
    }
    let (mutable na, _) = netip::addr_from_slice(a.ip)
    na = na.with_zone(a.zone)
    return netip::addr_port_from(na, a.port as uint16)
}

// UDPAddr.network returns the address's network name, "udp".
export function (a: &UDPAddr).network() -> string {
    return "udp"
}

export function (a: &UDPAddr).string() -> string {
    if a == nil {
        return "<nil>"
    }
    let ip = ip_empty_string(a.ip)
    if a.zone != "" {
        return join_host_port(ip + "%" + a.zone, strconv::itoa(a.port))
    }
    return join_host_port(ip, strconv::itoa(a.port))
}

function (a: &UDPAddr).is_wildcard() -> boolean {
    if a == nil or a.ip == nil {
        return true
    }
    return a.ip.is_unspecified()
}

function (a: &UDPAddr).op_addr() -> Addr {
    if a == nil {
        return nil
    }
    return a
}

// resolve_udp_addr returns an address of UDP end point.
// The network must be a UDP network name.
// If the host in the address parameter is not a literal IP address or
// the port is not a literal port number, ResolveUDPAddr resolves the
// address to an address of UDP end point.
// Otherwise, it parses the address as a pair of literal IP address
// and port number.
// The address parameter can use a host name, but this is not
// recommended, because it will return at most one of the host name's
// IP addresses.
// See func `dial` for a description of the network and address
// parameters.
export function resolve_udp_addr(mutable network: string, address: string) -> (&UDPAddr, Error) {
    when network is {
        "udp" | "udp4" | "udp6" => {
        }
        "" => {
            network = "udp"
        }
        _ => {
            return (nil, network as UnknownNetworkError)
        }
    }
    let (addrs, err) = default_resolver.internet_addr_list(context::background(), network, address)
    if err != nil {
        return (nil, err)
    }
    return (assert_as<&UDPAddr>(addrs.for_resolve(network, address)), nil)
}

// udp_addr_from_addr_port returns addr as a `UDPAddr`. If addr.IsValid() is false,
// then the returned UDPAddr will contain a nil IP field, indicating an
// address family-agnostic unspecified address.
export function udp_addr_from_addr_port(addr: netip::AddrPort) -> &UDPAddr {
    return &UDPAddr { ip: addr.addr().as_slice(), zone: addr.addr().zone(), port: addr.port() as integer }
}

// An addrPortUDPAddr is a netip.AddrPort-based UDP address that satisfies the Addr interface.
struct AddrPortUDPAddr {
    export addr_port: netip::AddrPort,
}

export function (self_recv: AddrPortUDPAddr).addr() -> netip::Addr {
    return self_recv.addr_port.addr()
}

export function (self_recv: AddrPortUDPAddr).append_binary(b: [byte]) -> ([byte], Error) {
    return self_recv.addr_port.append_binary(b)
}

export function (self_recv: AddrPortUDPAddr).append_text(b: [byte]) -> ([byte], Error) {
    return self_recv.addr_port.append_text(b)
}

export function (self_recv: AddrPortUDPAddr).append_to(b: [byte]) -> [byte] {
    return self_recv.addr_port.append_to(b)
}

export function (self_recv: AddrPortUDPAddr).compare(p2: netip::AddrPort) -> integer {
    return self_recv.addr_port.compare(p2)
}

export function (self_recv: AddrPortUDPAddr).is_valid() -> boolean {
    return self_recv.addr_port.is_valid()
}

export function (self_recv: AddrPortUDPAddr).marshal_binary() -> ([byte], Error) {
    return self_recv.addr_port.marshal_binary()
}

export function (self_recv: AddrPortUDPAddr).marshal_text() -> ([byte], Error) {
    return self_recv.addr_port.marshal_text()
}

export function (self_recv: AddrPortUDPAddr).port() -> uint16 {
    return self_recv.addr_port.port()
}

export function (self_recv: AddrPortUDPAddr).string() -> string {
    return self_recv.addr_port.string()
}

export function (self_recv: &AddrPortUDPAddr).unmarshal_binary(b: [byte]) -> Error {
    return self_recv.addr_port.unmarshal_binary(b)
}

export function (self_recv: &AddrPortUDPAddr).unmarshal_text(text: [byte]) -> Error {
    return self_recv.addr_port.unmarshal_text(text)
}

export function (AddrPortUDPAddr).network() -> string {
    return "udp"
}

// UDPConn is the implementation of the `Conn` and `PacketConn` interfaces
// for UDP network connections.
export struct UDPConn {
    conn: Conn_inner,
}

export function (self_recv: &UDPConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: &UDPConn).file() -> (&os::File, Error) {
    return self_recv.conn.file()
}

export function (self_recv: &UDPConn).local_addr() -> Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: &UDPConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: &UDPConn).remote_addr() -> Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: &UDPConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: &UDPConn).set_read_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_read_buffer(bytes)
}

export function (self_recv: &UDPConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: &UDPConn).set_write_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_write_buffer(bytes)
}

export function (self_recv: &UDPConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: &UDPConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

function (self_recv: &UDPConn).ok() -> boolean {
    return self_recv.conn.ok()
}

function (self_recv: &UDPConn).write_buffers(v: &Buffers) -> (int64, Error) {
    return self_recv.conn.write_buffers(v)
}

// UDPConn.syscall_conn returns a raw network connection.
// This implements the `syscall::Conn` interface.
export function (mutable c: &UDPConn).syscall_conn() -> (syscall::RawConn, Error) {
    if not c.conn.ok() {
        return (nil, syscall::EINVAL)
    }
    return (new_raw_conn(c.conn.fd), nil)
}

// UDPConn.read_from_udp acts like `UDPConn.read_from` but returns a UDPAddr.
export function (mutable c: &UDPConn).read_from_udp(b: [byte]) -> (integer, &UDPAddr, Error) {
    return c.read_from_udp_inner(b, &UDPAddr {})
}

// UDPConn.read_from_udp_inner implements ReadFromUDP.
function (mutable c: &UDPConn).read_from_udp_inner(b: [byte], mutable addr: &UDPAddr) -> (integer, &UDPAddr, Error) {
    if not c.conn.ok() {
        return (0, nil, syscall::EINVAL)
    }
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, addr, err) = c.read_from_inner(b, addr)
    if err != nil {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, addr, err)
}

// UDPConn.read_from implements the `PacketConn` ReadFrom method.
export function (mutable c: &UDPConn).read_from(b: [byte]) -> (integer, Addr, Error) {
    let (n, addr, err) = c.read_from_udp_inner(b, &UDPAddr {})
    if addr == nil {
        return (n, nil, err)
    }
    return (n, addr, err)
}

// UDPConn.read_from_udp_addr_port acts like ReadFrom but returns a `netip::AddrPort`.
// If c is bound to an unspecified address, the returned
// netip.AddrPort's address might be an IPv4-mapped IPv6 address.
// Use [netip.Addr.Unmap] to get the address without the IPv6 prefix.
export function (mutable c: &UDPConn).read_from_udp_addr_port(b: [byte]) -> (integer, netip::AddrPort, Error) {
    let mutable n: integer = 0
    let mutable addr = netip::AddrPort {}
    let mutable err: Error = nil
    if not c.conn.ok() {
        return (0, netip::AddrPort {}, syscall::EINVAL)
    }
    (n, addr, err) = c.read_from_addr_port(b)
    if err != nil {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, addr, err)
}

// UDPConn.read_msg_udp reads a message from c, copying the payload into b and
// the associated out-of-band data into oob. It returns the number of
// bytes copied into b, the number of bytes copied into oob, the flags
// that were set on the message and the source address of the message.
// The packages [golang.org/x/net/ipv4] and [golang.org/x/net/ipv6] can be
// used to manipulate IP-level socket options in oob.
export function (mutable c: &UDPConn).read_msg_udp(b: [byte], oob: [byte]) -> (integer, integer, integer, &UDPAddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr: &UDPAddr = nil
    let mutable err: Error = nil
    let mutable ap = netip::AddrPort {}
    (n, oobn, flags, ap, err) = c.read_msg_udp_addr_port(b, oob)
    if ap.is_valid() {
        addr = udp_addr_from_addr_port(ap)
    }
    return (n, oobn, flags, addr, err)
}

// UDPConn.read_msg_udp_addr_port is like `UDPConn.read_msg_udp` but returns an `netip::AddrPort` instead of a `UDPAddr`.
export function (mutable c: &UDPConn).read_msg_udp_addr_port(b: [byte], oob: [byte]) -> (integer, integer, integer, netip::AddrPort, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr = netip::AddrPort {}
    let mutable err: Error = nil
    if not c.conn.ok() {
        return (0, 0, 0, netip::AddrPort {}, syscall::EINVAL)
    }
    (n, oobn, flags, addr, err) = c.read_msg(b, oob)
    if err != nil {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, oobn, flags, addr, err)
}

// UDPConn.write_to_udp acts like `UDPConn.write_to` but takes a `UDPAddr`.
export function (mutable c: &UDPConn).write_to_udp(b: [byte], mutable addr: &UDPAddr) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.write_to_inner(b, addr)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr.op_addr(), err: err }
    }
    return (n, err)
}

// UDPConn.write_to_udp_addr_port acts like `UDPConn.write_to` but takes a `netip::AddrPort`.
export function (mutable c: &UDPConn).write_to_udp_addr_port(b: [byte], addr: netip::AddrPort) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.write_to_addr_port(b, addr)
    if err != nil {
        err = &OpError {
            op: "write",
            net: c.conn.fd.net,
            source: c.conn.fd.laddr,
            addr: AddrPortUDPAddr { addr_port: addr },
            err: err,
        }
    }
    return (n, err)
}

// UDPConn.write_to implements the `PacketConn` WriteTo method.
export function (mutable c: &UDPConn).write_to(b: [byte], addr: Addr) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (mutable a, ok) = try_as<&UDPAddr>(addr)
    if not ok {
        return (0, &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr, err: syscall::EINVAL })
    }
    let (n, mutable err) = c.write_to_inner(b, a)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: a.op_addr(), err: err }
    }
    return (n, err)
}

// UDPConn.write_msg_udp writes a message to addr via c if c isn't connected, or
// to c's remote address if c is connected (in which case addr must be
// nil). The payload is copied from b and the associated out-of-band
// data is copied from oob. It returns the number of payload and
// out-of-band bytes written.
// The packages [golang.org/x/net/ipv4] and [golang.org/x/net/ipv6] can be
// used to manipulate IP-level socket options in oob.
export function (mutable c: &UDPConn).write_msg_udp(b: [byte], oob: [byte], mutable addr: &UDPAddr) -> (integer, integer, Error) {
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

// UDPConn.write_msg_udp_addr_port is like `UDPConn.write_msg_udp` but takes a `netip::AddrPort` instead of a `UDPAddr`.
export function (mutable c: &UDPConn).write_msg_udp_addr_port(b: [byte], oob: [byte], addr: netip::AddrPort) -> (integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable err: Error = nil
    if not c.conn.ok() {
        return (0, 0, syscall::EINVAL)
    }
    (n, oobn, err) = c.write_msg_addr_port(b, oob, addr)
    if err != nil {
        err = &OpError {
            op: "write",
            net: c.conn.fd.net,
            source: c.conn.fd.laddr,
            addr: AddrPortUDPAddr { addr_port: addr },
            err: err,
        }
    }
    return (n, oobn, err)
}

function new_udp_conn(fd: &NetFD) -> &UDPConn {
    return &UDPConn { conn: Conn_inner { fd: fd } }
}

// dial_udp acts like `dial` for UDP networks.
// The network must be a UDP network name; see func `dial` for details.
// If laddr is nil, a local address is automatically chosen.
// If the IP field of raddr is nil or an unspecified IP address, the
// local system is assumed.
export function dial_udp(network: string, laddr: &UDPAddr, raddr: &UDPAddr) -> (&UDPConn, Error) {
    return dial_udp_inner(context::background(), nil, network, laddr, raddr)
}

function dial_udp_inner(ctx: context::Context, dialer: &Dialer, network: string, mutable laddr: &UDPAddr, mutable raddr: &UDPAddr) -> (&UDPConn, Error) {
    when network is {
        "udp" | "udp4" | "udp6" => {
        }
        _ => {
            return (nil, &OpError {
                op: "dial",
                net: network,
                source: laddr.op_addr(),
                addr: raddr.op_addr(),
                err: network as UnknownNetworkError,
            })
        }
    }
    if raddr == nil {
        return (nil, &OpError { op: "dial", net: network, source: laddr.op_addr(), addr: nil, err: err_missing_address })
    }
    let mutable sd = &SysDialer { network: network, address: raddr.string() }
    if dialer != nil {
        sd.dialer = *dialer
    }
    let (c, err) = sd.dial_udp(ctx, laddr, raddr)
    if err != nil {
        return (nil, &OpError { op: "dial", net: network, source: laddr.op_addr(), addr: raddr.op_addr(), err: err })
    }
    return (c, nil)
}

// listen_udp acts like `listen_packet` for UDP networks.
// The network must be a UDP network name; see func `dial` for details.
// If the IP field of laddr is nil or an unspecified IP address,
// ListenUDP listens on all available IP addresses of the local system
// except multicast IP addresses.
// If the Port field of laddr is 0, a port number is automatically
// chosen.
export function listen_udp(network: string, mutable laddr: &UDPAddr) -> (&UDPConn, Error) {
    when network is {
        "udp" | "udp4" | "udp6" => {
        }
        _ => {
            return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: network as UnknownNetworkError })
        }
    }
    if laddr == nil {
        laddr = &UDPAddr {}
    }
    let mutable sl = &SysListener { network: network, address: laddr.string() }
    let (c, err) = sl.listen_udp(context::background(), laddr)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: err })
    }
    return (c, nil)
}

// listen_multicast_udp acts like `listen_packet` for UDP networks but
// takes a group address on a specific network interface.
// The network must be a UDP network name; see func `dial` for details.
// ListenMulticastUDP listens on all available IP addresses of the
// local system including the group, multicast IP address.
// If ifi is nil, ListenMulticastUDP uses the system-assigned
// multicast interface, although this is not recommended because the
// assignment depends on platforms and sometimes it might require
// routing configuration.
// If the Port field of gaddr is 0, a port number is automatically
// chosen.
// ListenMulticastUDP is just for convenience of simple, small
// applications. There are [golang.org/x/net/ipv4] and
// [golang.org/x/net/ipv6] packages for general purpose uses.
// Note that ListenMulticastUDP will set the IP_MULTICAST_LOOP socket option
// to 0 under IPPROTO_IP, to disable loopback of multicast packets.
export function listen_multicast_udp(network: string, ifi: &Interface, mutable gaddr: &UDPAddr) -> (&UDPConn, Error) {
    when network is {
        "udp" | "udp4" | "udp6" => {
        }
        _ => {
            return (nil, &OpError { op: "listen", net: network, source: nil, addr: gaddr.op_addr(), err: network as UnknownNetworkError })
        }
    }
    if gaddr == nil or gaddr.ip == nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: gaddr.op_addr(), err: err_missing_address })
    }
    let mutable sl = &SysListener { network: network, address: gaddr.string() }
    let (c, err) = sl.listen_multicast_udp(context::background(), ifi, gaddr)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: gaddr.op_addr(), err: err })
    }
    return (c, nil)
}

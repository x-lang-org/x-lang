// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/tcpsock.go
module net

import context
import internal.strconv
import io
import net.netip
import os
import syscall
import time

// TCPAddr represents the address of a TCP end point.
export struct TCPAddr {
    export ip: IP,
    export port: integer,
    export zone: string,
}

// TCPAddr.addr_port returns the `TCPAddr` a as a `netip::AddrPort`.
// If a.Port does not fit in a uint16, it's silently truncated.
// If a is nil, a zero value is returned.
export function (a: &TCPAddr).addr_port() -> netip::AddrPort {
    if a == nil {
        return netip::AddrPort {}
    }
    let (mutable na, _) = netip::addr_from_slice(a.ip)
    na = na.with_zone(a.zone)
    return netip::addr_port_from(na, a.port as uint16)
}

// TCPAddr.network returns the address's network name, "tcp".
export function (a: &TCPAddr).network() -> string {
    return "tcp"
}

export function (a: &TCPAddr).string() -> string {
    if a == nil {
        return "<nil>"
    }
    let ip = ip_empty_string(a.ip)
    if a.zone != "" {
        return join_host_port(ip + "%" + a.zone, strconv::itoa(a.port))
    }
    return join_host_port(ip, strconv::itoa(a.port))
}

function (a: &TCPAddr).is_wildcard() -> boolean {
    if a == nil or a.ip == nil {
        return true
    }
    return a.ip.is_unspecified()
}

function (a: &TCPAddr).op_addr() -> Addr {
    if a == nil {
        return nil
    }
    return a
}

// resolve_tcp_addr returns an address of TCP end point.
// The network must be a TCP network name.
// If the host in the address parameter is not a literal IP address or
// the port is not a literal port number, ResolveTCPAddr resolves the
// address to an address of TCP end point.
// Otherwise, it parses the address as a pair of literal IP address
// and port number.
// The address parameter can use a host name, but this is not
// recommended, because it will return at most one of the host name's
// IP addresses.
// See func `dial` for a description of the network and address
// parameters.
export function resolve_tcp_addr(mutable network: string, address: string) -> (&TCPAddr, Error) {
    when network is {
        "tcp" | "tcp4" | "tcp6" => {
        }
        "" => {
            network = "tcp"
        }
        _ => {
            return (nil, network as UnknownNetworkError)
        }
    }
    let (addrs, err) = default_resolver.internet_addr_list(context::background(), network, address)
    if err != nil {
        return (nil, err)
    }
    return (assert_as<&TCPAddr>(addrs.for_resolve(network, address)), nil)
}

// tcp_addr_from_addr_port returns addr as a `TCPAddr`. If addr.IsValid() is false,
// then the returned TCPAddr will contain a nil IP field, indicating an
// address family-agnostic unspecified address.
export function tcp_addr_from_addr_port(addr: netip::AddrPort) -> &TCPAddr {
    return &TCPAddr { ip: addr.addr().as_slice(), zone: addr.addr().zone(), port: addr.port() as integer }
}

// TCPConn is an implementation of the `Conn` interface for TCP network
// connections.
export struct TCPConn {
    conn: Conn_inner,
}

export function (self_recv: &TCPConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: &TCPConn).file() -> (&os::File, Error) {
    return self_recv.conn.file()
}

export function (self_recv: &TCPConn).local_addr() -> Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: &TCPConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: &TCPConn).remote_addr() -> Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: &TCPConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: &TCPConn).set_read_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_read_buffer(bytes)
}

export function (self_recv: &TCPConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: &TCPConn).set_write_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_write_buffer(bytes)
}

export function (self_recv: &TCPConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: &TCPConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

function (self_recv: &TCPConn).ok() -> boolean {
    return self_recv.conn.ok()
}

function (self_recv: &TCPConn).write_buffers(v: &Buffers) -> (int64, Error) {
    return self_recv.conn.write_buffers(v)
}

// KeepAliveConfig contains TCP keep-alive options.
// If the Idle, Interval, or Count fields are zero, a default value is chosen.
// If a field is negative, the corresponding socket-level option will be left unchanged.
// Note that prior to Windows 10 version 1709, neither setting Idle and Interval
// separately nor changing Count (which is usually 10) is supported.
// Therefore, it's recommended to set both Idle and Interval to non-negative values
// in conjunction with a -1 for Count on those old Windows if you intend to customize
// the TCP keep-alive settings.
// By contrast, if only one of Idle and Interval is set to a non-negative value,
// the other will be set to the system default value, and ultimately,
// set both Idle and Interval to negative values if you want to leave them unchanged.
// Note that Solaris and its derivatives do not support setting Interval to a non-negative value
// and Count to a negative value, or vice-versa.
export struct KeepAliveConfig {
    export enable: boolean,
    export idle: time::Duration,
    export interval: time::Duration,
    export count: integer,
}

// TCPConn.syscall_conn returns a raw network connection.
// This implements the `syscall::Conn` interface.
export function (mutable c: &TCPConn).syscall_conn() -> (syscall::RawConn, Error) {
    if not c.conn.ok() {
        return (nil, syscall::EINVAL)
    }
    return (new_raw_conn(c.conn.fd), nil)
}

// TCPConn.read_from implements the `io::ReaderFrom` ReadFrom method.
export function (mutable c: &TCPConn).read_from(r: io::Reader) -> (int64, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.read_from_inner(r)
    if err != nil and err != io::eof {
        err = &OpError { op: "readfrom", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, err)
}

// TCPConn.write_to implements the io.WriterTo WriteTo method.
export function (mutable c: &TCPConn).write_to(w: io::Writer) -> (int64, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.write_to_inner(w)
    if err != nil and err != io::eof {
        err = &OpError { op: "writeto", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, err)
}

// TCPConn.close_read shuts down the reading side of the TCP connection.
// Most callers should just use Close.
export function (mutable c: &TCPConn).close_read() -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = c.conn.fd.close_read()
        if err != nil {
            return &OpError { op: "close", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}

// TCPConn.close_write shuts down the writing side of the TCP connection.
// Most callers should just use Close.
export function (mutable c: &TCPConn).close_write() -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = c.conn.fd.close_write()
        if err != nil {
            return &OpError { op: "close", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}

// TCPConn.set_linger sets the behavior of Close on a connection which still
// has data waiting to be sent or to be acknowledged.
// If sec < 0 (the default), the operating system finishes sending the
// data in the background.
// If sec == 0, the operating system discards any unsent or
// unacknowledged data.
// If sec > 0, the data is sent in the background as with sec < 0.
// On some operating systems including Linux, this may cause Close to block
// until all data has been sent or discarded.
// On some operating systems after sec seconds have elapsed any remaining
// unsent data may be discarded.
export function (mutable c: &TCPConn).set_linger(sec: integer) -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_linger(c.conn.fd, sec)
        if err != nil {
            return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}

// TCPConn.set_keep_alive sets whether the operating system should send
// keep-alive messages on the connection.
export function (mutable c: &TCPConn).set_keep_alive(keepalive: boolean) -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_keep_alive(c.conn.fd, keepalive)
        if err != nil {
            return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}

// TCPConn.set_keep_alive_period sets the duration the connection needs to
// remain idle before TCP starts sending keepalive probes.
// Note that calling this method on Windows prior to Windows 10 version 1709
// will reset the KeepAliveInterval to the default system value, which is normally 1 second.
export function (mutable c: &TCPConn).set_keep_alive_period(d: time::Duration) -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_keep_alive_idle(c.conn.fd, d)
        if err != nil {
            return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}

// TCPConn.set_no_delay controls whether the operating system should delay
// packet transmission in hopes of sending fewer packets (Nagle's
// algorithm).  The default is true (no delay), meaning that data is
// sent as soon as possible after a Write.
export function (mutable c: &TCPConn).set_no_delay(no_delay: boolean) -> Error {
    if not c.conn.ok() {
        return syscall::EINVAL
    }
    {
        let err = set_no_delay(c.conn.fd, no_delay)
        if err != nil {
            return &OpError { op: "set", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
        }
    }
    return nil
}

// TCPConn.multipath_tcp reports whether the ongoing connection is using MPTCP.
// If Multipath TCP is not supported by the host, by the other peer or
// intentionally / accidentally filtered out by a device in between, a
// fallback to TCP will be done. This method does its best to check if
// MPTCP is still being used or not.
// On Linux, more conditions are verified on kernels >= v5.16, improving
// the results.
export function (mutable c: &TCPConn).multipath_tcp() -> (boolean, Error) {
    if not c.conn.ok() {
        return (false, syscall::EINVAL)
    }
    return (is_using_multipath_tcp(c.conn.fd), nil)
}

function new_tcp_conn(fd: &NetFD, keep_alive_idle: time::Duration, mutable keep_alive_cfg: KeepAliveConfig, pre_keep_alive_hook: (&NetFD) -> unit, keep_alive_hook: (KeepAliveConfig) -> unit) -> &TCPConn {
    set_no_delay(fd, true)
    if not keep_alive_cfg.enable and keep_alive_idle >= 0 {
        keep_alive_cfg = KeepAliveConfig { enable: true, idle: keep_alive_idle }
    }
    let mutable c = &TCPConn { conn: Conn_inner { fd: fd } }
    if keep_alive_cfg.enable {
        if pre_keep_alive_hook != nil {
            pre_keep_alive_hook(fd)
        }
        c.set_keep_alive_config(keep_alive_cfg)
        if keep_alive_hook != nil {
            keep_alive_hook(keep_alive_cfg)
        }
    }
    return c
}

// dial_tcp acts like `dial` for TCP networks.
// The network must be a TCP network name; see func Dial for details.
// If laddr is nil, a local address is automatically chosen.
// If the IP field of raddr is nil or an unspecified IP address, the
// local system is assumed.
export function dial_tcp(network: string, laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
    return dial_tcp_inner(context::background(), nil, network, laddr, raddr)
}

function dial_tcp_inner(ctx: context::Context, dialer: &Dialer, network: string, mutable laddr: &TCPAddr, mutable raddr: &TCPAddr) -> (&TCPConn, Error) {
    when network is {
        "tcp" | "tcp4" | "tcp6" => {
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
    let mutable c: &TCPConn = nil
    let mutable err: Error = nil
    if dialer != nil {
        sd.dialer = *dialer
    }
    if sd.dialer.multipath_tcp() {
        (c, err) = sd.dial_mptcp(ctx, laddr, raddr)
    } else {
        (c, err) = sd.dial_tcp(ctx, laddr, raddr)
    }
    if err != nil {
        return (nil, &OpError { op: "dial", net: network, source: laddr.op_addr(), addr: raddr.op_addr(), err: err })
    }
    return (c, nil)
}

// TCPListener is a TCP network listener. Clients should typically
// use variables of type `Listener` instead of assuming TCP.
export struct TCPListener {
    fd: &NetFD,
    lc: ListenConfig,
}

// TCPListener.syscall_conn returns a raw network connection.
// This implements the `syscall::Conn` interface.
// The returned RawConn only supports calling Control. Read and
// Write return an error.
export function (mutable l: &TCPListener).syscall_conn() -> (syscall::RawConn, Error) {
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    return (new_raw_listener(l.fd), nil)
}

// TCPListener.accept_tcp accepts the next incoming call and returns the new
// connection.
export function (mutable l: &TCPListener).accept_tcp() -> (&TCPConn, Error) {
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    let (c, err) = l.accept_inner()
    if err != nil {
        return (nil, &OpError { op: "accept", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err })
    }
    return (c, nil)
}

// TCPListener.accept implements the Accept method in the `Listener` interface; it
// waits for the next call and returns a generic `Conn`.
export function (mutable l: &TCPListener).accept() -> (Conn, Error) {
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    let (c, err) = l.accept_inner()
    if err != nil {
        return (nil, &OpError { op: "accept", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err })
    }
    return (c, nil)
}

// TCPListener.close stops listening on the TCP address.
// Already Accepted connections are not closed.
export function (mutable l: &TCPListener).close() -> Error {
    if not l.ok() {
        return syscall::EINVAL
    }
    {
        let err = l.close_inner()
        if err != nil {
            return &OpError { op: "close", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err }
        }
    }
    return nil
}

// TCPListener.addr returns the listener's network address, a `&TCPAddr`.
// The Addr returned is shared by all invocations of Addr, so
// do not modify it.
export function (l: &TCPListener).addr() -> Addr {
    return l.fd.laddr
}

// TCPListener.set_deadline sets the deadline associated with the listener.
// A zero time value disables the deadline.
export function (mutable l: &TCPListener).set_deadline(t: time::Time) -> Error {
    if not l.ok() {
        return syscall::EINVAL
    }
    return l.fd.set_deadline(t)
}

// TCPListener.file returns a copy of the underlying `os::File`.
// It is the caller's responsibility to close f when finished.
// Closing l does not affect f, and closing f does not affect l.
// The returned os.File's file descriptor is different from the
// connection's. Attempting to change properties of the original
// using this duplicate may or may not have the desired effect.
// On Windows, the returned os.File's file descriptor is not
// usable on other processes.
export function (mutable l: &TCPListener).file() -> (&os::File, Error) {
    let mutable f: &os::File = nil
    let mutable err: Error = nil
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    (f, err) = l.file_inner()
    if err != nil {
        return (nil, &OpError { op: "file", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err })
    }
    return (f, err)
}

// listen_tcp acts like `listen` for TCP networks.
// The network must be a TCP network name; see func Dial for details.
// If the IP field of laddr is nil or an unspecified IP address,
// ListenTCP listens on all available unicast and anycast IP addresses
// of the local system.
// If the Port field of laddr is 0, a port number is automatically
// chosen.
export function listen_tcp(network: string, mutable laddr: &TCPAddr) -> (&TCPListener, Error) {
    when network is {
        "tcp" | "tcp4" | "tcp6" => {
        }
        _ => {
            return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: network as UnknownNetworkError })
        }
    }
    if laddr == nil {
        laddr = &TCPAddr {}
    }
    let mutable sl = &SysListener { network: network, address: laddr.string() }
    let mutable ln: &TCPListener = nil
    let mutable err: Error = nil
    if sl.listen_config.multipath_tcp() {
        (ln, err) = sl.listen_mptcp(context::background(), laddr)
    } else {
        (ln, err) = sl.listen_tcp(context::background(), laddr)
    }
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: err })
    }
    return (ln, nil)
}

// round_duration_up rounds d to the next multiple of to.
function round_duration_up(d: time::Duration, to: time::Duration) -> time::Duration {
    return (d + to - 1) / to
}

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/unixsock.go
module net

import context
import io
import os
import sync
import syscall
import time

// UnixAddr represents the address of a Unix domain socket end point.
// On Linux, a Name beginning with "@" denotes an abstract socket address:
// the "@" is translated to a NUL byte when the address is passed to the
// kernel, placing the socket in the abstract namespace rather than the
// filesystem. Abstract sockets are a Linux-specific feature; on other
// platforms, a Name beginning with "@" is treated as a literal filesystem
// path.
export struct UnixAddr {
    export name: string,
    export net: string,
}

// UnixAddr.network returns the address's network name, "unix", "unixgram" or
// "unixpacket".
export function (a: &UnixAddr).network() -> string {
    return a.net
}

export function (a: &UnixAddr).string() -> string {
    if a == nil {
        return "<nil>"
    }
    return a.name
}

function (a: &UnixAddr).is_wildcard() -> boolean {
    return a == nil or a.name == ""
}

function (a: &UnixAddr).op_addr() -> Addr {
    if a == nil {
        return nil
    }
    return a
}

// resolve_unix_addr returns an address of Unix domain socket end point.
// The network must be a Unix network name.
// See func `dial` for a description of the network and address
// parameters.
export function resolve_unix_addr(network: string, address: string) -> (&UnixAddr, Error) {
    when network is {
        "unix" | "unixgram" | "unixpacket" => {
            return (&UnixAddr { name: address, net: network }, nil)
        }
        _ => {
            return (nil, network as UnknownNetworkError)
        }
    }
}

// UnixConn is an implementation of the `Conn` interface for connections
// to Unix domain sockets.
export struct UnixConn {
    conn: Conn_inner,
}

export function (self_recv: &UnixConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: &UnixConn).file() -> (&os::File, Error) {
    return self_recv.conn.file()
}

export function (self_recv: &UnixConn).local_addr() -> Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: &UnixConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: &UnixConn).remote_addr() -> Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: &UnixConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: &UnixConn).set_read_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_read_buffer(bytes)
}

export function (self_recv: &UnixConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: &UnixConn).set_write_buffer(bytes: integer) -> Error {
    return self_recv.conn.set_write_buffer(bytes)
}

export function (self_recv: &UnixConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: &UnixConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

function (self_recv: &UnixConn).ok() -> boolean {
    return self_recv.conn.ok()
}

function (self_recv: &UnixConn).write_buffers(v: &Buffers) -> (int64, Error) {
    return self_recv.conn.write_buffers(v)
}

// UnixConn.syscall_conn returns a raw network connection.
// This implements the `syscall::Conn` interface.
export function (mutable c: &UnixConn).syscall_conn() -> (syscall::RawConn, Error) {
    if not c.conn.ok() {
        return (nil, syscall::EINVAL)
    }
    return (new_raw_conn(c.conn.fd), nil)
}

// UnixConn.close_read shuts down the reading side of the Unix domain connection.
// Most callers should just use `UnixConn.close`.
export function (mutable c: &UnixConn).close_read() -> Error {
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

// UnixConn.close_write shuts down the writing side of the Unix domain connection.
// Most callers should just use `UnixConn.close`.
export function (mutable c: &UnixConn).close_write() -> Error {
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

// UnixConn.read_from_unix acts like `UnixConn.read_from` but returns a `UnixAddr`.
export function (mutable c: &UnixConn).read_from_unix(b: [byte]) -> (integer, &UnixAddr, Error) {
    if not c.conn.ok() {
        return (0, nil, syscall::EINVAL)
    }
    let (n, addr, mutable err) = c.read_from_inner(b)
    if err != nil and err != io::eof {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, addr, err)
}

// UnixConn.read_from implements the `PacketConn`.ReadFrom method.
export function (mutable c: &UnixConn).read_from(b: [byte]) -> (integer, Addr, Error) {
    if not c.conn.ok() {
        return (0, nil, syscall::EINVAL)
    }
    let (n, addr, mutable err) = c.read_from_inner(b)
    if err != nil and err != io::eof {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    if addr == nil {
        return (n, nil, err)
    }
    return (n, addr, err)
}

// UnixConn.read_msg_unix reads a message from c, copying the payload into b and
// the associated out-of-band data into oob. It returns the number of
// bytes copied into b, the number of bytes copied into oob, the flags
// that were set on the message and the source address of the message.
// Note that if b.length() == 0 and oob.length() > 0, this function will still
// read (and discard) 1 byte from the connection.
export function (mutable c: &UnixConn).read_msg_unix(b: [byte], oob: [byte]) -> (integer, integer, integer, &UnixAddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr: &UnixAddr = nil
    let mutable err: Error = nil
    if not c.conn.ok() {
        return (0, 0, 0, nil, syscall::EINVAL)
    }
    (n, oobn, flags, addr, err) = c.read_msg(b, oob)
    if err != nil and err != io::eof {
        err = &OpError { op: "read", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: c.conn.fd.raddr, err: err }
    }
    return (n, oobn, flags, addr, err)
}

// UnixConn.write_to_unix acts like `UnixConn.write_to` but takes a `UnixAddr`.
export function (mutable c: &UnixConn).write_to_unix(b: [byte], mutable addr: &UnixAddr) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (n, mutable err) = c.write_to_inner(b, addr)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr.op_addr(), err: err }
    }
    return (n, err)
}

// UnixConn.write_to implements the `PacketConn`.WriteTo method.
export function (mutable c: &UnixConn).write_to(b: [byte], addr: Addr) -> (integer, Error) {
    if not c.conn.ok() {
        return (0, syscall::EINVAL)
    }
    let (mutable a, ok) = try_as<&UnixAddr>(addr)
    if not ok {
        return (0, &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: addr, err: syscall::EINVAL })
    }
    let (n, mutable err) = c.write_to_inner(b, a)
    if err != nil {
        err = &OpError { op: "write", net: c.conn.fd.net, source: c.conn.fd.laddr, addr: a.op_addr(), err: err }
    }
    return (n, err)
}

// UnixConn.write_msg_unix writes a message to addr via c, copying the payload
// from b and the associated out-of-band data from oob. It returns the
// number of payload and out-of-band bytes written.
// Note that if b.length() == 0 and oob.length() > 0, this function will still
// write 1 byte to the connection.
export function (mutable c: &UnixConn).write_msg_unix(b: [byte], oob: [byte], mutable addr: &UnixAddr) -> (integer, integer, Error) {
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

function new_unix_conn(fd: &NetFD) -> &UnixConn {
    return &UnixConn { conn: Conn_inner { fd: fd } }
}

// dial_unix acts like `dial` for Unix networks.
// The network must be a Unix network name; see func `dial` for details.
// If laddr is non-nil, it is used as the local address for the
// connection.
export function dial_unix(network: string, laddr: &UnixAddr, raddr: &UnixAddr) -> (&UnixConn, Error) {
    return dial_unix_inner(context::background(), nil, network, laddr, raddr)
}

function dial_unix_inner(ctx: context::Context, dialer: &Dialer, network: string, mutable laddr: &UnixAddr, mutable raddr: &UnixAddr) -> (&UnixConn, Error) {
    when network is {
        "unix" | "unixgram" | "unixpacket" => {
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
    let mutable sd = &SysDialer { network: network, address: raddr.string() }
    if dialer != nil {
        sd.dialer = *dialer
    }
    let (c, err) = sd.dial_unix(ctx, laddr, raddr)
    if err != nil {
        return (nil, &OpError { op: "dial", net: network, source: laddr.op_addr(), addr: raddr.op_addr(), err: err })
    }
    return (c, nil)
}

// UnixListener is a Unix domain socket listener. Clients should
// typically use variables of type `Listener` instead of assuming Unix
// domain sockets.
export struct UnixListener {
    fd: &NetFD,
    path: string,
    unlink: boolean,
    unlink_once: sync::Once,
}

function (ln: &UnixListener).ok() -> boolean {
    return ln != nil and ln.fd != nil
}

// UnixListener.syscall_conn returns a raw network connection.
// This implements the `syscall::Conn` interface.
// The returned `syscall::RawConn` only supports calling Control. Read and
// Write return an error.
export function (mutable l: &UnixListener).syscall_conn() -> (syscall::RawConn, Error) {
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    return (new_raw_listener(l.fd), nil)
}

// UnixListener.accept_unix accepts the next incoming call and returns the new
// connection.
export function (mutable l: &UnixListener).accept_unix() -> (&UnixConn, Error) {
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    let (c, err) = l.accept_inner()
    if err != nil {
        return (nil, &OpError { op: "accept", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err })
    }
    return (c, nil)
}

// UnixListener.accept implements the Accept method in the `Listener` interface.
// Returned connections will be of type `&UnixConn`.
export function (mutable l: &UnixListener).accept() -> (Conn, Error) {
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    let (c, err) = l.accept_inner()
    if err != nil {
        return (nil, &OpError { op: "accept", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err })
    }
    return (c, nil)
}

// UnixListener.close stops listening on the Unix address. Already accepted
// connections are not closed.
export function (mutable l: &UnixListener).close() -> Error {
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

// UnixListener.addr returns the listener's network address.
// The `Addr` returned is shared by all invocations of Addr, so
// do not modify it.
export function (l: &UnixListener).addr() -> Addr {
    return l.fd.laddr
}

// UnixListener.set_deadline sets the deadline associated with the listener.
// A zero time value disables the deadline.
export function (mutable l: &UnixListener).set_deadline(t: time::Time) -> Error {
    if not l.ok() {
        return syscall::EINVAL
    }
    return l.fd.set_deadline(t)
}

// UnixListener.file returns a copy of the underlying `os::File`.
// It is the caller's responsibility to close f when finished.
// Closing l does not affect f, and closing f does not affect l.
// The returned `os::File`'s file descriptor is different from the
// connection's. Attempting to change properties of the original
// using this duplicate may or may not have the desired effect.
// On Windows, the returned os.File's file descriptor is not
// usable on other processes.
export function (mutable l: &UnixListener).file() -> (&os::File, Error) {
    let mutable f: &os::File = nil
    let mutable err: Error = nil
    if not l.ok() {
        return (nil, syscall::EINVAL)
    }
    (f, err) = l.file_inner()
    if err != nil {
        err = &OpError { op: "file", net: l.fd.net, source: nil, addr: l.fd.laddr, err: err }
    }
    return (f, err)
}

// listen_unix acts like `listen` for Unix networks.
// The network must be "unix" or "unixpacket".
export function listen_unix(network: string, mutable laddr: &UnixAddr) -> (&UnixListener, Error) {
    when network is {
        "unix" | "unixpacket" => {
        }
        _ => {
            return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: network as UnknownNetworkError })
        }
    }
    if laddr == nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: err_missing_address })
    }
    let mutable sl = &SysListener { network: network, address: laddr.string() }
    let (ln, err) = sl.listen_unix(context::background(), laddr)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: err })
    }
    return (ln, nil)
}

// listen_unixgram acts like `listen_packet` for Unix networks.
// The network must be "unixgram".
export function listen_unixgram(network: string, mutable laddr: &UnixAddr) -> (&UnixConn, Error) {
    when network is {
        "unixgram" => {
        }
        _ => {
            return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: network as UnknownNetworkError })
        }
    }
    if laddr == nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: nil, err: err_missing_address })
    }
    let mutable sl = &SysListener { network: network, address: laddr.string() }
    let (c, err) = sl.listen_unixgram(context::background(), laddr)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: laddr.op_addr(), err: err })
    }
    return (c, nil)
}

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/net/unixsock_posix.go
module net

import context
import errors
import os
import syscall

function unix_socket(ctx: context::Context, net: string, mutable laddr: Sockaddr, mutable raddr: Sockaddr, mode: string, ctx_ctrl_fn: (context::Context, string, string, syscall::RawConn) -> Error) -> (&NetFD, Error) {
    let mutable sotype: integer = 0
    when net is {
        "unix" => {
            sotype = syscall::SOCK_STREAM
        }
        "unixgram" => {
            sotype = syscall::SOCK_DGRAM
        }
        "unixpacket" => {
            sotype = syscall::SOCK_SEQPACKET
        }
        _ => {
            return (nil, net as UnknownNetworkError)
        }
    }
    when mode is {
        "dial" => {
            if laddr != nil and laddr.is_wildcard() {
                laddr = nil
            }
            if raddr != nil and raddr.is_wildcard() {
                raddr = nil
            }
            if raddr == nil and (sotype != syscall::SOCK_DGRAM or laddr == nil) {
                return (nil, err_missing_address)
            }
        }
        "listen" => {
        }
        _ => {
            return (nil, errors::new("unknown mode: " + mode))
        }
    }
    let (fd, err) = socket(ctx, net, syscall::AF_UNIX, sotype, 0, false, laddr, raddr, ctx_ctrl_fn)
    if err != nil {
        return (nil, err)
    }
    return (fd, nil)
}

function sockaddr_to_unix(sa: syscall::Sockaddr) -> Addr {
    {
        let (s, ok) = try_as<&syscall::SockaddrUnix>(sa)
        if ok {
            return &UnixAddr { name: s.name, net: "unix" }
        }
    }
    return nil
}

function sockaddr_to_unixgram(sa: syscall::Sockaddr) -> Addr {
    {
        let (s, ok) = try_as<&syscall::SockaddrUnix>(sa)
        if ok {
            return &UnixAddr { name: s.name, net: "unixgram" }
        }
    }
    return nil
}

function sockaddr_to_unixpacket(sa: syscall::Sockaddr) -> Addr {
    {
        let (s, ok) = try_as<&syscall::SockaddrUnix>(sa)
        if ok {
            return &UnixAddr { name: s.name, net: "unixpacket" }
        }
    }
    return nil
}

function sotype_to_net(sotype: integer) -> string {
    when sotype is {
        syscall::SOCK_STREAM => {
            return "unix"
        }
        syscall::SOCK_DGRAM => {
            return "unixgram"
        }
        syscall::SOCK_SEQPACKET => {
            return "unixpacket"
        }
        _ => {
            panic("sotypeToNet unknown socket type")
        }
    }
}

function (a: &UnixAddr).family() -> integer {
    return syscall::AF_UNIX
}

function (a: &UnixAddr).sockaddr(family: integer) -> (syscall::Sockaddr, Error) {
    if a == nil {
        return (nil, nil)
    }
    return (&syscall::SockaddrUnix { name: a.name }, nil)
}

function (a: &UnixAddr).to_local(net: string) -> Sockaddr {
    return a
}

function (mutable c: &UnixConn).read_from_inner(b: [byte]) -> (integer, &UnixAddr, Error) {
    let mutable addr: &UnixAddr = nil
    let (n, sa, err) = c.conn.fd.fake_net_fd.read_from(b)
    when sa is {
        &syscall::SockaddrUnix as sa => {
            if sa.name != "" {
                addr = &UnixAddr { name: sa.name, net: sotype_to_net(c.conn.fd.sotype) }
            }
        }
    }
    return (n, addr, err)
}

function (mutable c: &UnixConn).read_msg(b: [byte], oob: [byte]) -> (integer, integer, integer, &UnixAddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable flags: integer = 0
    let mutable addr: &UnixAddr = nil
    let mutable err: Error = nil
    let mutable sa: syscall::Sockaddr = nil
    (n, oobn, flags, sa, err) = c.conn.fd.fake_net_fd.read_msg(b, oob, READ_MSG_FLAGS)
    if READ_MSG_FLAGS == 0 and err == nil and oobn > 0 {
        set_read_msg_close_on_exec(oob[..<oobn])
    }
    when sa is {
        &syscall::SockaddrUnix as sa => {
            if sa.name != "" {
                addr = &UnixAddr { name: sa.name, net: sotype_to_net(c.conn.fd.sotype) }
            }
        }
    }
    return (n, oobn, flags, addr, err)
}

function (mutable c: &UnixConn).write_to_inner(b: [byte], addr: &UnixAddr) -> (integer, Error) {
    if c.conn.fd.is_connected {
        return (0, err_write_to_connected)
    }
    if addr == nil {
        return (0, err_missing_address)
    }
    if addr.net != sotype_to_net(c.conn.fd.sotype) {
        return (0, syscall::EAFNOSUPPORT)
    }
    let sa = &syscall::SockaddrUnix { name: addr.name }
    return c.conn.fd.fake_net_fd.write_to(b, sa)
}

function (mutable c: &UnixConn).write_msg(b: [byte], oob: [byte], addr: &UnixAddr) -> (integer, integer, Error) {
    if c.conn.fd.sotype == syscall::SOCK_DGRAM and c.conn.fd.is_connected {
        return (0, 0, err_write_to_connected)
    }
    let mutable sa: syscall::Sockaddr = nil
    if addr != nil {
        if addr.net != sotype_to_net(c.conn.fd.sotype) {
            return (0, 0, syscall::EAFNOSUPPORT)
        }
        sa = &syscall::SockaddrUnix { name: addr.name }
    }
    return c.conn.fd.fake_net_fd.write_msg(b, oob, sa)
}

function (sd: &SysDialer).dial_unix(ctx: context::Context, laddr: &UnixAddr, raddr: &UnixAddr) -> (&UnixConn, Error) {
    let mutable ctrl_ctx_fn = sd.dialer.control_context
    if ctrl_ctx_fn == nil and sd.dialer.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sd.dialer.control(network, address, c)
        }
    }
    let (fd, err) = unix_socket(ctx, sd.network, laddr, raddr, "dial", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (new_unix_conn(fd), nil)
}

function (mutable ln: &UnixListener).accept_inner() -> (&UnixConn, Error) {
    let (fd, err) = ln.fd.accept()
    if err != nil {
        return (nil, err)
    }
    return (new_unix_conn(fd), nil)
}

function (mutable ln: &UnixListener).close_inner() -> Error {
    ln.unlink_once.do(function() {
        if ln.path[0] != '@' and ln.unlink {
            syscall::unlink(ln.path)
        }
    })
    return ln.fd.close()
}

function (mutable ln: &UnixListener).file_inner() -> (&os::File, Error) {
    let (f, err) = ln.fd.fake_net_fd.dup()
    if err != nil {
        return (nil, err)
    }
    return (f, nil)
}

// UnixListener.set_unlink_on_close sets whether the underlying socket file should be removed
// from the file system when the listener is closed.
// The default behavior is to unlink the socket file only when package net created it.
// That is, when the listener and the underlying socket file were created by a call to
// Listen or ListenUnix, then by default closing the listener will remove the socket file.
// but if the listener was created by a call to FileListener to use an already existing
// socket file, then by default closing the listener will not remove the socket file.
export function (mutable l: &UnixListener).set_unlink_on_close(unlink: boolean) {
    l.unlink = unlink
}

function (sl: &SysListener).listen_unix(ctx: context::Context, laddr: &UnixAddr) -> (&UnixListener, Error) {
    let mutable ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error = nil
    if sl.listen_config.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sl.listen_config.control(network, address, c)
        }
    }
    let (fd, err) = unix_socket(ctx, sl.network, laddr, nil, "listen", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (&UnixListener { fd: fd, path: fd.laddr.string(), unlink: true }, nil)
}

function (sl: &SysListener).listen_unixgram(ctx: context::Context, laddr: &UnixAddr) -> (&UnixConn, Error) {
    let mutable ctrl_ctx_fn: (context::Context, string, string, syscall::RawConn) -> Error = nil
    if sl.listen_config.control != nil {
        ctrl_ctx_fn = function(ctx: context::Context, network: string, address: string, c: syscall::RawConn) -> Error {
            return sl.listen_config.control(network, address, c)
        }
    }
    let (fd, err) = unix_socket(ctx, sl.network, laddr, nil, "listen", ctrl_ctx_fn)
    if err != nil {
        return (nil, err)
    }
    return (new_unix_conn(fd), nil)
}

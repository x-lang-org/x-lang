// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js || wasip1

// Translated from go1.27.5 src/net/fd_fake.go
module net

import internal.poll
import runtime
import time
import os
import syscall

const READ_SYSCALL_NAME = "fd_read"

const WRITE_SYSCALL_NAME = "fd_write"

// Network file descriptor.
struct NetFD {
    pfd: poll::FD,
    family: integer,
    sotype: integer,
    is_connected: boolean,
    net: string,
    laddr: Addr,
    raddr: Addr,
    fake_net_fd: &FakeNetFD,
}

function (self_recv: NetFD).assign_fake_addr(addr: Sockaddr) -> Error {
    return self_recv.fake_net_fd.assign_fake_addr(addr)
}

function (self_recv: NetFD).dup() -> (&os::File, Error) {
    return self_recv.fake_net_fd.dup()
}

function (self_recv: NetFD).read_from(p: [byte]) -> (integer, syscall::Sockaddr, Error) {
    return self_recv.fake_net_fd.read_from(p)
}

function (self_recv: NetFD).read_from_inet4(p: [byte], sa: &syscall::SockaddrInet4) -> (integer, Error) {
    return self_recv.fake_net_fd.read_from_inet4(p, sa)
}

function (self_recv: NetFD).read_from_inet6(p: [byte], sa: &syscall::SockaddrInet6) -> (integer, Error) {
    return self_recv.fake_net_fd.read_from_inet6(p, sa)
}

function (self_recv: NetFD).read_msg(p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, syscall::Sockaddr, Error) {
    return self_recv.fake_net_fd.read_msg(p, oob, flags)
}

function (self_recv: NetFD).read_msg_inet4(p: [byte], oob: [byte], flags: integer, sa: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    return self_recv.fake_net_fd.read_msg_inet4(p, oob, flags, sa)
}

function (self_recv: NetFD).read_msg_inet6(p: [byte], oob: [byte], flags: integer, sa: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    return self_recv.fake_net_fd.read_msg_inet6(p, oob, flags, sa)
}

function (self_recv: NetFD).set_linger(sec: integer) -> Error {
    return self_recv.fake_net_fd.set_linger(sec)
}

function (self_recv: NetFD).set_read_buffer(bytes: integer) -> Error {
    return self_recv.fake_net_fd.set_read_buffer(bytes)
}

function (self_recv: NetFD).set_write_buffer(bytes: integer) -> Error {
    return self_recv.fake_net_fd.set_write_buffer(bytes)
}

function (self_recv: NetFD).write_msg(p: [byte], oob: [byte], sa: syscall::Sockaddr) -> (integer, integer, Error) {
    return self_recv.fake_net_fd.write_msg(p, oob, sa)
}

function (self_recv: NetFD).write_msg_inet4(p: [byte], oob: [byte], sa4: &syscall::SockaddrInet4) -> (integer, integer, Error) {
    return self_recv.fake_net_fd.write_msg_inet4(p, oob, sa4)
}

function (self_recv: NetFD).write_msg_inet6(p: [byte], oob: [byte], sa6: &syscall::SockaddrInet6) -> (integer, integer, Error) {
    return self_recv.fake_net_fd.write_msg_inet6(p, oob, sa6)
}

function (self_recv: NetFD).write_to(p: [byte], sa: syscall::Sockaddr) -> (integer, Error) {
    return self_recv.fake_net_fd.write_to(p, sa)
}

function (self_recv: NetFD).write_to_inet4(p: [byte], sa: &syscall::SockaddrInet4) -> (integer, Error) {
    return self_recv.fake_net_fd.write_to_inet4(p, sa)
}

function (self_recv: NetFD).write_to_inet6(p: [byte], sa: &syscall::SockaddrInet6) -> (integer, Error) {
    return self_recv.fake_net_fd.write_to_inet6(p, sa)
}

function new_fd(net: string, sysfd: integer) -> &NetFD {
    return new_poll_fd(net, poll::FD { sysfd: sysfd, is_stream: true, zero_read_is_eof: true })
}

function new_poll_fd(net: string, pfd: poll::FD) -> &NetFD {
    let mutable laddr: Addr = nil
    let mutable raddr: Addr = nil
    when net is {
        "tcp" => {
            laddr = &TCPAddr {}
            raddr = &TCPAddr {}
        }
        "udp" => {
            laddr = &UDPAddr {}
            raddr = &UDPAddr {}
        }
        _ => {
            laddr = UnknownAddr {}
            raddr = UnknownAddr {}
        }
    }
    return &NetFD { pfd: pfd, net: net, laddr: laddr, raddr: raddr }
}

function (mutable fd: &NetFD).init() -> Error {
    return fd.pfd.init(fd.net, true)
}

function (fd: &NetFD).name() -> string {
    return "unknown"
}

function (mutable fd: &NetFD).accept() -> (&NetFD, Error) {
    let mutable netfd: &NetFD = nil
    let mutable err: Error = nil
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.accept(fd.laddr)
    }
    let mutable d: integer = 0
    let mutable errcall: string = ""
    (d, _, errcall, err) = fd.pfd.accept()
    if err != nil {
        if errcall != "" {
            err = wrap_syscall_error(errcall, err)
        }
        return (nil, err)
    }
    netfd = new_fd("tcp", d)
    {
        err = netfd.init()
        if err != nil {
            netfd.close()
            return (nil, err)
        }
    }
    return (netfd, nil)
}

function (mutable fd: &NetFD).set_addr(laddr: Addr, raddr: Addr) {
    fd.laddr = laddr
    fd.raddr = raddr
    runtime::set_finalizer(fd, (&NetFD)::close)
}

export function (mutable fd: &NetFD).close() -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.close()
    }
    runtime::set_finalizer(fd, nil)
    return fd.pfd.close()
}

function (mutable fd: &NetFD).shutdown(how: integer) -> Error {
    if fd.fake_net_fd != nil {
        return nil
    }
    let err = fd.pfd.shutdown(how)
    runtime::keep_alive(fd)
    return wrap_syscall_error("shutdown", err)
}

export function (mutable fd: &NetFD).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.read(p)
    }
    (n, err) = fd.pfd.read(p)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(READ_SYSCALL_NAME, err))
}

export function (mutable fd: &NetFD).write(p: [byte]) -> (integer, Error) {
    let mutable nn: integer = 0
    let mutable err: Error = nil
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.write(p)
    }
    (nn, err) = fd.pfd.write(p)
    runtime::keep_alive(fd)
    return (nn, wrap_syscall_error(WRITE_SYSCALL_NAME, err))
}

export function (mutable fd: &NetFD).set_deadline(t: time::Time) -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.set_deadline(t)
    }
    return fd.pfd.set_deadline(t)
}

export function (mutable fd: &NetFD).set_read_deadline(t: time::Time) -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.set_read_deadline(t)
    }
    return fd.pfd.set_read_deadline(t)
}

export function (mutable fd: &NetFD).set_write_deadline(t: time::Time) -> Error {
    if fd.fake_net_fd != nil {
        return fd.fake_net_fd.set_write_deadline(t)
    }
    return fd.pfd.set_write_deadline(t)
}

struct UnknownAddr {}

export function (UnknownAddr).network() -> string {
    return "unknown"
}

export function (UnknownAddr).string() -> string {
    return "unknown"
}

// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/net/fd_posix.go
module net

import internal.poll
import runtime
import syscall
import time

// Network file descriptor.
struct NetFD {
    pfd: poll::FD,
    family: integer,
    sotype: integer,
    is_connected: boolean,
    net: string,
    laddr: Addr,
    raddr: Addr,
}

function (fd: &NetFD).name() -> string {
    let mutable ls: string = ""
    let mutable rs: string = ""
    if fd.laddr != nil {
        ls = fd.laddr.string()
    }
    if fd.raddr != nil {
        rs = fd.raddr.string()
    }
    return fd.net + ":" + ls + "->" + rs
}

function (mutable fd: &NetFD).set_addr(laddr: Addr, raddr: Addr) {
    fd.laddr = laddr
    fd.raddr = raddr
    runtime::set_finalizer(fd, (&NetFD)::close)
}

export function (mutable fd: &NetFD).close() -> Error {
    runtime::set_finalizer(fd, nil)
    return fd.pfd.close()
}

function (mutable fd: &NetFD).shutdown(how: integer) -> Error {
    let err = fd.pfd.shutdown(how)
    runtime::keep_alive(fd)
    return wrap_syscall_error("shutdown", err)
}

function (mutable fd: &NetFD).close_read() -> Error {
    return fd.shutdown(syscall::SHUT_RD)
}

function (mutable fd: &NetFD).close_write() -> Error {
    return fd.shutdown(syscall::SHUT_WR)
}

export function (mutable fd: &NetFD).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.read(p)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(READ_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).read_from(p: [byte]) -> (integer, syscall::Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable sa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    (n, sa, err) = fd.pfd.read_from(p)
    runtime::keep_alive(fd)
    return (n, sa, wrap_syscall_error(READ_FROM_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).read_from_inet4(p: [byte], from: &syscall::SockaddrInet4) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.read_from_inet4(p, from)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(READ_FROM_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).read_from_inet6(p: [byte], from: &syscall::SockaddrInet6) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.read_from_inet6(p, from)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(READ_FROM_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).read_msg(p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, syscall::Sockaddr, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable retflags: integer = 0
    let mutable sa: syscall::Sockaddr = nil
    let mutable err: Error = nil
    (n, oobn, retflags, sa, err) = fd.pfd.read_msg(p, oob, flags)
    runtime::keep_alive(fd)
    return (n, oobn, retflags, sa, wrap_syscall_error(READ_MSG_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).read_msg_inet4(p: [byte], oob: [byte], flags: integer, sa: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable retflags: integer = 0
    let mutable err: Error = nil
    (n, oobn, retflags, err) = fd.pfd.read_msg_inet4(p, oob, flags, sa)
    runtime::keep_alive(fd)
    return (n, oobn, retflags, wrap_syscall_error(READ_MSG_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).read_msg_inet6(p: [byte], oob: [byte], flags: integer, sa: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable retflags: integer = 0
    let mutable err: Error = nil
    (n, oobn, retflags, err) = fd.pfd.read_msg_inet6(p, oob, flags, sa)
    runtime::keep_alive(fd)
    return (n, oobn, retflags, wrap_syscall_error(READ_MSG_SYSCALL_NAME, err))
}

export function (mutable fd: &NetFD).write(p: [byte]) -> (integer, Error) {
    let mutable nn: integer = 0
    let mutable err: Error = nil
    (nn, err) = fd.pfd.write(p)
    runtime::keep_alive(fd)
    return (nn, wrap_syscall_error(WRITE_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).write_to(p: [byte], sa: syscall::Sockaddr) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.write_to(p, sa)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(WRITE_TO_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).write_to_inet4(p: [byte], sa: &syscall::SockaddrInet4) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.write_to_inet4(p, sa)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(WRITE_TO_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).write_to_inet6(p: [byte], sa: &syscall::SockaddrInet6) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fd.pfd.write_to_inet6(p, sa)
    runtime::keep_alive(fd)
    return (n, wrap_syscall_error(WRITE_TO_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).write_msg(p: [byte], oob: [byte], sa: syscall::Sockaddr) -> (integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable err: Error = nil
    (n, oobn, err) = fd.pfd.write_msg(p, oob, sa)
    runtime::keep_alive(fd)
    return (n, oobn, wrap_syscall_error(WRITE_MSG_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).write_msg_inet4(p: [byte], oob: [byte], sa: &syscall::SockaddrInet4) -> (integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable err: Error = nil
    (n, oobn, err) = fd.pfd.write_msg_inet4(p, oob, sa)
    runtime::keep_alive(fd)
    return (n, oobn, wrap_syscall_error(WRITE_MSG_SYSCALL_NAME, err))
}

function (mutable fd: &NetFD).write_msg_inet6(p: [byte], oob: [byte], sa: &syscall::SockaddrInet6) -> (integer, integer, Error) {
    let mutable n: integer = 0
    let mutable oobn: integer = 0
    let mutable err: Error = nil
    (n, oobn, err) = fd.pfd.write_msg_inet6(p, oob, sa)
    runtime::keep_alive(fd)
    return (n, oobn, wrap_syscall_error(WRITE_MSG_SYSCALL_NAME, err))
}

export function (mutable fd: &NetFD).set_deadline(t: time::Time) -> Error {
    return fd.pfd.set_deadline(t)
}

export function (mutable fd: &NetFD).set_read_deadline(t: time::Time) -> Error {
    return fd.pfd.set_read_deadline(t)
}

export function (mutable fd: &NetFD).set_write_deadline(t: time::Time) -> Error {
    return fd.pfd.set_write_deadline(t)
}

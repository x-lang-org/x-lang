// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rawconn.go
module net

import internal.poll
import runtime
import syscall

struct RawConn {
    fd: &NetFD,
}

function (c: &RawConn).ok() -> boolean {
    return c != nil and c.fd != nil
}

export function (mutable c: &RawConn).control(f: (uintptr) -> unit) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    let mutable err = c.fd.pfd.raw_control(f)
    runtime::keep_alive(c.fd)
    if err != nil {
        err = &OpError { op: "raw-control", net: c.fd.net, source: nil, addr: c.fd.laddr, err: err }
    }
    return err
}

export function (mutable c: &RawConn).read(f: (uintptr) -> boolean) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    let mutable err = c.fd.pfd.raw_read(f)
    runtime::keep_alive(c.fd)
    if err != nil {
        err = &OpError { op: "raw-read", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err }
    }
    return err
}

export function (mutable c: &RawConn).write(f: (uintptr) -> boolean) -> Error {
    if not c.ok() {
        return syscall::EINVAL
    }
    let mutable err = c.fd.pfd.raw_write(f)
    runtime::keep_alive(c.fd)
    if err != nil {
        err = &OpError { op: "raw-write", net: c.fd.net, source: c.fd.laddr, addr: c.fd.raddr, err: err }
    }
    return err
}

// RawConn.poll_fd returns the poll.FD of the underlying connection.
// Other packages in std that also import [internal/poll] (such as os)
// can use a type assertion to access this extension method so that
// they can pass the *poll.FD to functions like poll.Splice.
// PollFD is not intended for use outside the standard library.
export function (mutable c: &RawConn).poll_fd() -> &poll::FD {
    if not c.ok() {
        return nil
    }
    return &c.fd.pfd
}

function new_raw_conn(fd: &NetFD) -> &RawConn {
    return &RawConn { fd: fd }
}

// RawConn.network returns the network type of the underlying connection.
// Other packages in std that import internal/poll and are unable to
// import net (such as os) can use a type assertion to access this
// extension method so that they can distinguish different socket types.
// Network is not intended for use outside the standard library.
export function (c: &RawConn).network() -> poll::StringValue {
    return c.fd.net as poll::StringValue
}

struct RawListener {
    raw_conn: RawConn,
}

export function (self_recv: &RawListener).control(f: (uintptr) -> unit) -> Error {
    return self_recv.raw_conn.control(f)
}

export function (self_recv: &RawListener).network() -> poll::StringValue {
    return self_recv.raw_conn.network()
}

export function (self_recv: &RawListener).poll_fd() -> &poll::FD {
    return self_recv.raw_conn.poll_fd()
}

function (self_recv: &RawListener).ok() -> boolean {
    return self_recv.raw_conn.ok()
}

export function (l: &RawListener).read(_: (uintptr) -> boolean) -> Error {
    return syscall::EINVAL
}

export function (l: &RawListener).write(_: (uintptr) -> boolean) -> Error {
    return syscall::EINVAL
}

function new_raw_listener(fd: &NetFD) -> &RawListener {
    return &RawListener { raw_conn: RawConn { fd: fd } }
}

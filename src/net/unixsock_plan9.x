// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/unixsock_plan9.go
module net

import context
import os
import syscall

function (c: &UnixConn).read_from_inner(b: [byte]) -> (integer, &UnixAddr, Error) {
    return (0, nil, syscall::eplan9)
}

function (c: &UnixConn).read_msg(b: [byte], oob: [byte]) -> (integer, integer, integer, &UnixAddr, Error) {
    return (0, 0, 0, nil, syscall::eplan9)
}

function (c: &UnixConn).write_to_inner(b: [byte], addr: &UnixAddr) -> (integer, Error) {
    return (0, syscall::eplan9)
}

function (c: &UnixConn).write_msg(b: [byte], oob: [byte], addr: &UnixAddr) -> (integer, integer, Error) {
    return (0, 0, syscall::eplan9)
}

function (sd: &SysDialer).dial_unix(ctx: context::Context, laddr: &UnixAddr, raddr: &UnixAddr) -> (&UnixConn, Error) {
    return (nil, syscall::eplan9)
}

function (ln: &UnixListener).accept_inner() -> (&UnixConn, Error) {
    return (nil, syscall::eplan9)
}

function (ln: &UnixListener).close_inner() -> Error {
    return syscall::eplan9
}

function (ln: &UnixListener).file_inner() -> (&os::File, Error) {
    return (nil, syscall::eplan9)
}

function (sl: &SysListener).listen_unix(ctx: context::Context, laddr: &UnixAddr) -> (&UnixListener, Error) {
    return (nil, syscall::eplan9)
}

function (sl: &SysListener).listen_unixgram(ctx: context::Context, laddr: &UnixAddr) -> (&UnixConn, Error) {
    return (nil, syscall::eplan9)
}

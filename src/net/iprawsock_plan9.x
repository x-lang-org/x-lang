// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/iprawsock_plan9.go
module net

import context
import syscall

function (c: &IPConn).read_from_inner(b: [byte]) -> (integer, &IPAddr, Error) {
    return (0, nil, syscall::eplan9)
}

function (c: &IPConn).read_msg(b: [byte], oob: [byte]) -> (integer, integer, integer, &IPAddr, Error) {
    return (0, 0, 0, nil, syscall::eplan9)
}

function (c: &IPConn).write_to_inner(b: [byte], addr: &IPAddr) -> (integer, Error) {
    return (0, syscall::eplan9)
}

function (c: &IPConn).write_msg(b: [byte], oob: [byte], addr: &IPAddr) -> (integer, integer, Error) {
    return (0, 0, syscall::eplan9)
}

function (sd: &SysDialer).dial_ip(ctx: context::Context, laddr: &IPAddr, raddr: &IPAddr) -> (&IPConn, Error) {
    return (nil, syscall::eplan9)
}

function (sl: &SysListener).listen_ip(ctx: context::Context, laddr: &IPAddr) -> (&IPConn, Error) {
    return (nil, syscall::eplan9)
}

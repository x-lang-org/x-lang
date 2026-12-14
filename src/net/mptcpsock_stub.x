// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux

// Translated from go1.27.5 src/net/mptcpsock_stub.go
module net

import context

function (mutable sd: &SysDialer).dial_mptcp(ctx: context::Context, laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
    return sd.dial_tcp(ctx, laddr, raddr)
}

function (mutable sl: &SysListener).listen_mptcp(ctx: context::Context, laddr: &TCPAddr) -> (&TCPListener, Error) {
    return sl.listen_tcp(ctx, laddr)
}

function is_using_multipath_tcp(fd: &NetFD) -> boolean {
    return false
}

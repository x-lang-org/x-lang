// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/mptcpsock_linux.go
module net

import context
import errors
import internal.poll
import internal.syscall.unix
import sync
import syscall

let mutable mptcp_once = sync::Once {}

let mutable mptcp_available: boolean = false

let mutable has_solmptcp: boolean = false

const IPPROTO_MPTCP = 0x106

const SOL_MPTCP = 0x11c

const MPTCP_INFO = 0x1

function supports_multipath_tcp() -> boolean {
    mptcp_once.do(init_mptc_pavailable)
    return mptcp_available
}

// Check that MPTCP is supported by attempting to create an MPTCP socket and by
// looking at the returned error if any.
function init_mptc_pavailable() {
    let mutable family = syscall::AF_INET
    if not supports_i_pv4() {
        family = syscall::AF_INET6
    }
    let (s, err) = sys_socket(family, syscall::SOCK_STREAM, IPPROTO_MPTCP)
    when {
        errors::is(err, syscall::EPROTONOSUPPORT) => {
            return
        }
        errors::is(err, syscall::EINVAL) => {
            return
        }
        err == nil => {
            poll::close_func(s)
            {
                mptcp_available = true
            }
        }
        _ => {
            mptcp_available = true
        }
    }
    has_solmptcp = unix::kernel_version_ge(5, 16)
}

function (mutable sd: &SysDialer).dial_mptcp(ctx: context::Context, laddr: &TCPAddr, raddr: &TCPAddr) -> (&TCPConn, Error) {
    if supports_multipath_tcp() {
        {
            let (conn, err) = sd.do_dial_tcp_proto(ctx, laddr, raddr, IPPROTO_MPTCP)
            if err == nil {
                return (conn, nil)
            }
        }
    }
    return sd.dial_tcp(ctx, laddr, raddr)
}

function (mutable sl: &SysListener).listen_mptcp(ctx: context::Context, laddr: &TCPAddr) -> (&TCPListener, Error) {
    if supports_multipath_tcp() {
        {
            let (dial, err) = sl.listen_tcp_proto(ctx, laddr, IPPROTO_MPTCP)
            if err == nil {
                return (dial, nil)
            }
        }
    }
    return sl.listen_tcp(ctx, laddr)
}

// has_fallen_back reports whether the MPTCP connection has fallen back to "plain"
// TCP.
// A connection can fallback to TCP for different reasons, e.g. the other peer
// doesn't support it, a middle box "accidentally" drops the option, etc.
// If the MPTCP protocol has not been requested when creating the socket, this
// method will return true: MPTCP is not being used.
// Kernel >= 5.16 returns EOPNOTSUPP/ENOPROTOOPT in case of fallback.
// Older kernels will always return them even if MPTCP is used: not usable.
function has_fallen_back(mutable fd: &NetFD) -> boolean {
    let (_, err) = fd.pfd.getsockopt_int(SOL_MPTCP, MPTCP_INFO)
    return err == syscall::EOPNOTSUPP or err == syscall::ENOPROTOOPT
}

// is_using_mptcp_proto reports whether the socket protocol is MPTCP.
// Compared to hasFallenBack method, here only the socket protocol being used is
// checked: it can be MPTCP but it doesn't mean MPTCP is used on the wire, maybe
// a fallback to TCP has been done.
function is_using_mptcp_proto(mutable fd: &NetFD) -> boolean {
    let (proto, _) = fd.pfd.getsockopt_int(syscall::SOL_SOCKET, syscall::SO_PROTOCOL)
    return proto == IPPROTO_MPTCP
}

// is_using_multipath_tcp reports whether MPTCP is still being used.
// Please look at the description of hasFallenBack (kernel >=5.16) and
// isUsingMPTCPProto methods for more details about what is being checked here.
function is_using_multipath_tcp(fd: &NetFD) -> boolean {
    if not supports_multipath_tcp() {
        return false
    }
    if has_solmptcp {
        return not has_fallen_back(fd)
    }
    return is_using_mptcp_proto(fd)
}

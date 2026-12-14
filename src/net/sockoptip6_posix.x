// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/net/sockoptip6_posix.go
module net

import runtime
import syscall

function set_i_pv6_multicast_interface(mutable fd: &NetFD, ifi: &Interface) -> Error {
    let mutable v: integer = 0
    if ifi != nil {
        v = ifi.index
    }
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_IPV6, syscall::IPV6_MULTICAST_IF, v)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_i_pv6_multicast_loopback(mutable fd: &NetFD, v: boolean) -> Error {
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_IPV6, syscall::IPV6_MULTICAST_LOOP, boolint(v))
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function join_i_pv6_group(mutable fd: &NetFD, ifi: &Interface, ip: IP) -> Error {
    let mutable mreq = &syscall::IPv6Mreq {}
    mreq.multiaddr[..].copy_from(ip)
    if ifi != nil {
        mreq.interface = ifi.index as uint32
    }
    let err = fd.pfd.setsockopt_i_pv6_mreq(syscall::IPPROTO_IPV6, syscall::IPV6_JOIN_GROUP, mreq)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

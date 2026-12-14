// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sockoptip4_linux.go
module net

import runtime
import syscall

function join_i_pv4_group(mutable fd: &NetFD, ifi: &Interface, ip: IP) -> Error {
    let mutable mreq = &syscall::IPMreqn { multiaddr: ([byte; 4]) { ip[0], ip[1], ip[2], ip[3] } }
    if ifi != nil {
        mreq.ifindex = ifi.index as int32
    }
    let err = fd.pfd.setsockopt_ip_mreqn(syscall::IPPROTO_IP, syscall::IP_ADD_MEMBERSHIP, mreq)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_i_pv4_multicast_interface(mutable fd: &NetFD, ifi: &Interface) -> Error {
    let mutable v: int32 = 0
    if ifi != nil {
        v = ifi.index as int32
    }
    let mreq = &syscall::IPMreqn { ifindex: v }
    let err = fd.pfd.setsockopt_ip_mreqn(syscall::IPPROTO_IP, syscall::IP_MULTICAST_IF, mreq)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_i_pv4_multicast_loopback(mutable fd: &NetFD, v: boolean) -> Error {
    let err = fd.pfd.setsockopt_int(syscall::IPPROTO_IP, syscall::IP_MULTICAST_LOOP, boolint(v))
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || netbsd || openbsd || solaris

// Translated from go1.27.5 src/net/sockoptip4_bsdvar.go
module net

import runtime
import syscall

function set_i_pv4_multicast_interface(mutable fd: &NetFD, ifi: &Interface) -> Error {
    let (ip, mutable err) = interface_to_i_pv4_addr(ifi)
    if err != nil {
        return wrap_syscall_error("setsockopt", err)
    }
    let a: [byte; 4] = ([byte; 4])::zero()
    a[..].copy_from(ip.to4())
    err = fd.pfd.setsockopt_inet4_addr(syscall::IPPROTO_IP, syscall::IP_MULTICAST_IF, a)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

function set_i_pv4_multicast_loopback(mutable fd: &NetFD, v: boolean) -> Error {
    let err = fd.pfd.setsockopt_byte(syscall::IPPROTO_IP, syscall::IP_MULTICAST_LOOP, boolint(v) as byte)
    runtime::keep_alive(fd)
    return wrap_syscall_error("setsockopt", err)
}

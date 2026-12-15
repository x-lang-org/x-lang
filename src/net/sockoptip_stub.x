// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js || wasip1

// X 0.0.2 — src/net/sockoptip_stub.x
module net

import syscall

function set_i_pv4_multicast_interface(fd: &NetFD, ifi: &Interface) -> Error {
    return syscall::ENOPROTOOPT
}

function set_i_pv4_multicast_loopback(fd: &NetFD, v: boolean) -> Error {
    return syscall::ENOPROTOOPT
}

function join_i_pv4_group(fd: &NetFD, ifi: &Interface, ip: IP) -> Error {
    return syscall::ENOPROTOOPT
}

function set_i_pv6_multicast_interface(fd: &NetFD, ifi: &Interface) -> Error {
    return syscall::ENOPROTOOPT
}

function set_i_pv6_multicast_loopback(fd: &NetFD, v: boolean) -> Error {
    return syscall::ENOPROTOOPT
}

function join_i_pv6_group(fd: &NetFD, ifi: &Interface, ip: IP) -> Error {
    return syscall::ENOPROTOOPT
}

// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sockopt_windows.go
module net

import os
import syscall

function set_default_sockopts(s: syscall::Handle, family: integer, sotype: integer, ipv6only: boolean) -> Error {
    if family == syscall::AF_INET6 and sotype != syscall::SOCK_RAW {
        syscall::setsockopt_int(s, syscall::IPPROTO_IPV6, syscall::IPV6_V6_ONLY, boolint(ipv6only))
    }
    if (sotype == syscall::SOCK_DGRAM or sotype == syscall::SOCK_RAW) and family != syscall::AF_UNIX and family != syscall::AF_INET6 {
        return os::new_syscall_error("setsockopt", syscall::setsockopt_int(s, syscall::SOL_SOCKET, syscall::SO_BROADCAST, 1))
    }
    return nil
}

function set_default_listener_sockopts(s: syscall::Handle) -> Error {
    return nil
}

function set_default_multicast_sockopts(s: syscall::Handle) -> Error {
    return os::new_syscall_error("setsockopt", syscall::setsockopt_int(s, syscall::SOL_SOCKET, syscall::SO_REUSEADDR, 1))
}

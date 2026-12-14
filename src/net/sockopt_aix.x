// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/sockopt_aix.go
module net

import os
import syscall

function set_default_sockopts(s: integer, family: integer, sotype: integer, ipv6only: boolean) -> Error {
    if family == syscall::AF_INET6 and sotype != syscall::SOCK_RAW {
        syscall::setsockopt_int(s, syscall::IPPROTO_IPV6, syscall::IPV6_V6_ONLY, boolint(ipv6only))
    }
    if (sotype == syscall::SOCK_DGRAM or sotype == syscall::SOCK_RAW) and family != syscall::AF_UNIX {
        return os::new_syscall_error("setsockopt", syscall::setsockopt_int(s, syscall::SOL_SOCKET, syscall::SO_BROADCAST, 1))
    }
    return nil
}

function set_default_listener_sockopts(s: integer) -> Error {
    return os::new_syscall_error("setsockopt", syscall::setsockopt_int(s, syscall::SOL_SOCKET, syscall::SO_REUSEADDR, 1))
}

function set_default_multicast_sockopts(s: integer) -> Error {
    {
        let err = syscall::setsockopt_int(s, syscall::SOL_SOCKET, syscall::SO_REUSEADDR, 1)
        if err != nil {
            return os::new_syscall_error("setsockopt", err)
        }
    }
    return os::new_syscall_error("setsockopt", syscall::setsockopt_int(s, syscall::SOL_SOCKET, syscall::SO_REUSEPORT, 1))
}

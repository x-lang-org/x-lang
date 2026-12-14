// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !netgo && (aix || dragonfly || freebsd || netbsd || openbsd)

// Translated from go1.27.5 src/net/cgo_sockold.go
module net

import "C" as c
import syscall
import unsafe

function cgo_sockaddr_inet4(ip: IP) -> &c::Struct_sockaddr {
    let mutable sa = syscall::RawSockaddrInet4 { len: syscall::SIZEOF_SOCKADDR_INET4, family: syscall::AF_INET }
    sa.addr[..].copy_from(ip)
    return (*c::struct_sockaddr)((&sa) as unsafe::Pointer)
}

function cgo_sockaddr_inet6(ip: IP, zone: integer) -> &c::Struct_sockaddr {
    let mutable sa = syscall::RawSockaddrInet6 { len: syscall::SIZEOF_SOCKADDR_INET6, family: syscall::AF_INET6, scope_id: zone as uint32 }
    sa.addr[..].copy_from(ip)
    return (*c::struct_sockaddr)((&sa) as unsafe::Pointer)
}

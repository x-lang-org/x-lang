// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/internal/syscall/unix/net.x
module unix

import syscall
import unsafe as _

//x:linkname recvfrom_inet4 syscall.recvfromInet4
//x:noescape
export extern function recvfrom_inet4(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, Error)

//x:linkname recvfrom_inet6 syscall.recvfromInet6
//x:noescape
export extern function recvfrom_inet6(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, Error)

//x:linkname sendto_inet4 syscall.sendtoInet4
//x:noescape
export extern function sendto_inet4(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet4) -> Error

//x:linkname sendto_inet6 syscall.sendtoInet6
//x:noescape
export extern function sendto_inet6(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet6) -> Error

//x:linkname sendmsg_n_inet4 syscall.sendmsgNInet4
//x:noescape
export extern function sendmsg_n_inet4(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet4, flags: integer) -> (integer, Error)

//x:linkname sendmsg_n_inet6 syscall.sendmsgNInet6
//x:noescape
export extern function sendmsg_n_inet6(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet6, flags: integer) -> (integer, Error)

//x:linkname recvmsg_inet4 syscall.recvmsgInet4
//x:noescape
export extern function recvmsg_inet4(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, integer, integer, Error)

//x:linkname recvmsg_inet6 syscall.recvmsgInet6
//x:noescape
export extern function recvmsg_inet6(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, integer, integer, Error)

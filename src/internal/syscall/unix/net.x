// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/internal/syscall/unix/net.go
module unix

import syscall
import unsafe as _

//go:linkname recvfrom_inet4 syscall.recvfromInet4
//go:noescape
export extern function recvfrom_inet4(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, Error)

//go:linkname recvfrom_inet6 syscall.recvfromInet6
//go:noescape
export extern function recvfrom_inet6(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, Error)

//go:linkname sendto_inet4 syscall.sendtoInet4
//go:noescape
export extern function sendto_inet4(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet4) -> Error

//go:linkname sendto_inet6 syscall.sendtoInet6
//go:noescape
export extern function sendto_inet6(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet6) -> Error

//go:linkname sendmsg_n_inet4 syscall.sendmsgNInet4
//go:noescape
export extern function sendmsg_n_inet4(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet4, flags: integer) -> (integer, Error)

//go:linkname sendmsg_n_inet6 syscall.sendmsgNInet6
//go:noescape
export extern function sendmsg_n_inet6(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet6, flags: integer) -> (integer, Error)

//go:linkname recvmsg_inet4 syscall.recvmsgInet4
//go:noescape
export extern function recvmsg_inet4(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, integer, integer, Error)

//go:linkname recvmsg_inet6 syscall.recvmsgInet6
//go:noescape
export extern function recvmsg_inet6(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, integer, integer, Error)

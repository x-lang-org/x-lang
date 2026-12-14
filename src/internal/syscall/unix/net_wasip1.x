// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/internal/syscall/unix/net_wasip1.go
module unix

import syscall
import unsafe as _

//go:linkname recvfrom_inet4 internal/syscall/unix.RecvfromInet4
export function recvfrom_inet4(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

//go:linkname recvfrom_inet6 internal/syscall/unix.RecvfromInet6
export function recvfrom_inet6(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

//go:linkname sendto_inet4 internal/syscall/unix.SendtoInet4
export function sendto_inet4(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet4) -> Error {
    return syscall::ENOSYS
}

//go:linkname sendto_inet6 internal/syscall/unix.SendtoInet6
export function sendto_inet6(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet6) -> Error {
    return syscall::ENOSYS
}

//go:linkname sendmsg_n_inet4 internal/syscall/unix.SendmsgNInet4
export function sendmsg_n_inet4(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet4, flags: integer) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

//go:linkname sendmsg_n_inet6 internal/syscall/unix.SendmsgNInet6
export function sendmsg_n_inet6(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet6, flags: integer) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

//go:linkname recvmsg_inet4 internal/syscall/unix.RecvmsgInet4
export function recvmsg_inet4(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    return (0, 0, 0, syscall::ENOSYS)
}

//go:linkname recvmsg_inet6 internal/syscall/unix.RecvmsgInet6
export function recvmsg_inet6(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    return (0, 0, 0, syscall::ENOSYS)
}

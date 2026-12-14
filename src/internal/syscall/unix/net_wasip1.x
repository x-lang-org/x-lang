// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/internal/syscall/unix/net_wasip1.go
module unix

import syscall
import unsafe as _

export function recvfrom_inet4(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

export function recvfrom_inet6(fd: integer, p: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

export function sendto_inet4(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet4) -> Error {
    return syscall::ENOSYS
}

export function sendto_inet6(fd: integer, p: [byte], flags: integer, to: &syscall::SockaddrInet6) -> Error {
    return syscall::ENOSYS
}

export function sendmsg_n_inet4(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet4, flags: integer) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

export function sendmsg_n_inet6(fd: integer, p: [byte], oob: [byte], to: &syscall::SockaddrInet6, flags: integer) -> (integer, Error) {
    return (0, syscall::ENOSYS)
}

export function recvmsg_inet4(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    return (0, 0, 0, syscall::ENOSYS)
}

export function recvmsg_inet6(fd: integer, p: [byte], oob: [byte], flags: integer, from: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    return (0, 0, 0, syscall::ENOSYS)
}

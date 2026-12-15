// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.2 — src/syscall/net_wasip1.x
module syscall

import unsafe as _

export const SHUT_RD = 0x1

export const SHUT_WR = 0x2

export const SHUT_RDWR = SHUT_RD | SHUT_WR

alias Sdflags = uint32

//x:wasmimport wasi_snapshot_preview1 sock_accept
//x:noescape
extern function sock_accept(fd: int32, flags: Fdflags, newfd: &int32) -> Errno

//x:wasmimport wasi_snapshot_preview1 sock_shutdown
//x:noescape
extern function sock_shutdown(fd: int32, flags: Sdflags) -> Errno

//x:linkname socket syscall.Socket
export function socket(proto: integer, sotype: integer, unused: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//x:linkname bind syscall.Bind
export function bind(fd: integer, sa: Sockaddr) -> Error {
    return ENOSYS
}

//x:linkname stop_io syscall.StopIO
export function stop_io(fd: integer) -> Error {
    return ENOSYS
}

//x:linkname listen syscall.Listen
export function listen(fd: integer, backlog: integer) -> Error {
    return ENOSYS
}

//x:linkname accept syscall.Accept
export function accept(fd: integer) -> (integer, Sockaddr, Error) {
    let mutable newfd: int32 = 0
    let errno = sock_accept(fd as int32, 0, &newfd)
    return (newfd as integer, nil, errno_err(errno))
}

//x:linkname connect syscall.Connect
export function connect(fd: integer, sa: Sockaddr) -> Error {
    return ENOSYS
}

//x:linkname recvfrom syscall.Recvfrom
export function recvfrom(fd: integer, p: [byte], flags: integer) -> (integer, Sockaddr, Error) {
    return (0, nil, ENOSYS)
}

//x:linkname sendto syscall.Sendto
export function sendto(fd: integer, p: [byte], flags: integer, to: Sockaddr) -> Error {
    return ENOSYS
}

//x:linkname recvmsg syscall.Recvmsg
export function recvmsg(fd: integer, p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, Sockaddr, Error) {
    return (0, 0, 0, nil, ENOSYS)
}

//x:linkname sendmsg_n syscall.SendmsgN
export function sendmsg_n(fd: integer, p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//x:linkname getsockopt_int syscall.GetsockoptInt
export function getsockopt_int(fd: integer, level: integer, opt: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//x:linkname setsockopt_int syscall.SetsockoptInt
export function setsockopt_int(fd: integer, level: integer, opt: integer, value: integer) -> Error {
    return ENOSYS
}

//x:linkname set_read_deadline syscall.SetReadDeadline
export function set_read_deadline(fd: integer, t: int64) -> Error {
    return ENOSYS
}

//x:linkname set_write_deadline syscall.SetWriteDeadline
export function set_write_deadline(fd: integer, t: int64) -> Error {
    return ENOSYS
}

//x:linkname shutdown syscall.Shutdown
export function shutdown(fd: integer, how: integer) -> Error {
    let errno = sock_shutdown(fd as int32, how as Sdflags)
    return errno_err(errno)
}

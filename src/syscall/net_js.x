// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/net_js.go
module syscall

import unsafe as _

//go:linkname socket syscall.Socket
export function socket(proto: integer, sotype: integer, unused: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//go:linkname bind syscall.Bind
export function bind(fd: integer, sa: Sockaddr) -> Error {
    return ENOSYS
}

//go:linkname stop_io syscall.StopIO
export function stop_io(fd: integer) -> Error {
    return ENOSYS
}

//go:linkname listen syscall.Listen
export function listen(fd: integer, backlog: integer) -> Error {
    return ENOSYS
}

//go:linkname accept syscall.Accept
export function accept(fd: integer) -> (integer, Sockaddr, Error) {
    return (0, nil, ENOSYS)
}

//go:linkname connect syscall.Connect
export function connect(fd: integer, sa: Sockaddr) -> Error {
    return ENOSYS
}

//go:linkname recvfrom syscall.Recvfrom
export function recvfrom(fd: integer, p: [byte], flags: integer) -> (integer, Sockaddr, Error) {
    return (0, nil, ENOSYS)
}

//go:linkname sendto syscall.Sendto
export function sendto(fd: integer, p: [byte], flags: integer, to: Sockaddr) -> Error {
    return ENOSYS
}

//go:linkname recvmsg syscall.Recvmsg
export function recvmsg(fd: integer, p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, Sockaddr, Error) {
    return (0, 0, 0, nil, ENOSYS)
}

//go:linkname sendmsg_n syscall.SendmsgN
export function sendmsg_n(fd: integer, p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//go:linkname getsockopt_int syscall.GetsockoptInt
export function getsockopt_int(fd: integer, level: integer, opt: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

//go:linkname setsockopt_int syscall.SetsockoptInt
export function setsockopt_int(fd: integer, level: integer, opt: integer, value: integer) -> Error {
    return nil
}

//go:linkname set_read_deadline syscall.SetReadDeadline
export function set_read_deadline(fd: integer, t: int64) -> Error {
    return ENOSYS
}

//go:linkname set_write_deadline syscall.SetWriteDeadline
export function set_write_deadline(fd: integer, t: int64) -> Error {
    return ENOSYS
}

//go:linkname shutdown syscall.Shutdown
export function shutdown(fd: integer, how: integer) -> Error {
    return ENOSYS
}

//go:linkname set_nonblock syscall.SetNonblock
export function set_nonblock(fd: integer, nonblocking: boolean) -> Error {
    return nil
}

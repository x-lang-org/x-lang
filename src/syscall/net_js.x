// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/net_js.go
module syscall

export function socket(proto: integer, sotype: integer, unused: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

export function bind(fd: integer, sa: Sockaddr) -> Error {
    return ENOSYS
}

export function stop_io(fd: integer) -> Error {
    return ENOSYS
}

export function listen(fd: integer, backlog: integer) -> Error {
    return ENOSYS
}

export function accept(fd: integer) -> (integer, Sockaddr, Error) {
    return (0, nil, ENOSYS)
}

export function connect(fd: integer, sa: Sockaddr) -> Error {
    return ENOSYS
}

export function recvfrom(fd: integer, p: [byte], flags: integer) -> (integer, Sockaddr, Error) {
    return (0, nil, ENOSYS)
}

export function sendto(fd: integer, p: [byte], flags: integer, to: Sockaddr) -> Error {
    return ENOSYS
}

export function recvmsg(fd: integer, p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, Sockaddr, Error) {
    return (0, 0, 0, nil, ENOSYS)
}

export function sendmsg_n(fd: integer, p: [byte], oob: [byte], to: Sockaddr, flags: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

export function getsockopt_int(fd: integer, level: integer, opt: integer) -> (integer, Error) {
    return (0, ENOSYS)
}

export function setsockopt_int(fd: integer, level: integer, opt: integer, value: integer) -> Error {
    return nil
}

export function set_read_deadline(fd: integer, t: int64) -> Error {
    return ENOSYS
}

export function set_write_deadline(fd: integer, t: int64) -> Error {
    return ENOSYS
}

export function shutdown(fd: integer, how: integer) -> Error {
    return ENOSYS
}

export function set_nonblock(fd: integer, nonblocking: boolean) -> Error {
    return nil
}

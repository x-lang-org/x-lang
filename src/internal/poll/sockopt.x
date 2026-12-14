// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/internal/poll/sockopt.go
module poll

import syscall

// FD.setsockopt_int wraps the setsockopt network call with an int argument.
export function (mutable fd: &FD).setsockopt_int(level: integer, name: integer, arg: integer) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_int(fd.sysfd, level, name, arg)
}

// FD.setsockopt_inet4_addr wraps the setsockopt network call with an IPv4 address.
export function (mutable fd: &FD).setsockopt_inet4_addr(level: integer, name: integer, arg: [byte; 4]) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_inet4_addr(fd.sysfd, level, name, arg)
}

// FD.setsockopt_linger wraps the setsockopt network call with a Linger argument.
export function (mutable fd: &FD).setsockopt_linger(level: integer, name: integer, l: &syscall::Linger) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_linger(fd.sysfd, level, name, l)
}

// FD.getsockopt_int wraps the getsockopt network call with an int argument.
export function (mutable fd: &FD).getsockopt_int(level: integer, name: integer) -> (integer, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (-1, err)
        }
    }
    defer fd.decref()
    return syscall::getsockopt_int(fd.sysfd, level, name)
}

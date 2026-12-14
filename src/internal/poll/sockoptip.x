// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || windows

// Translated from go1.27.5 src/internal/poll/sockoptip.go
module poll

import syscall

// FD.setsockopt_ip_mreq wraps the setsockopt network call with an IPMreq argument.
export function (mutable fd: &FD).setsockopt_ip_mreq(level: integer, name: integer, mreq: &syscall::IPMreq) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_ip_mreq(fd.sysfd, level, name, mreq)
}

// FD.setsockopt_i_pv6_mreq wraps the setsockopt network call with an IPv6Mreq argument.
export function (mutable fd: &FD).setsockopt_i_pv6_mreq(level: integer, name: integer, mreq: &syscall::IPv6Mreq) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_i_pv6_mreq(fd.sysfd, level, name, mreq)
}

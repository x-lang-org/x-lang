// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd

// Translated from go1.27.5 src/internal/poll/fd_writev_unix.go
module poll

import syscall
import unsafe

function writev(fd: integer, mutable iovecs: [syscall::Iovec]) -> (uintptr, Error) {
    let mutable r: uintptr = 0
    let mutable e: syscall::Errno = 0
    loop {
        (r, _, e) = syscall::syscall(syscall::SYS_WRITEV, fd as uintptr, (&iovecs[0]) as unsafe::Pointer as uintptr, iovecs.length() as uintptr)
        if e != syscall::EINTR {
            break
        }
    }
    if e != 0 {
        return (r, e)
    }
    return (r, nil)
}

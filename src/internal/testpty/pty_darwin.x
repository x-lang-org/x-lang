// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/testpty/pty_darwin.go
module testpty

import internal.syscall.unix
import os
import syscall

function open_inner() -> (&os::File, string, Error) {
    let mutable process_tty: string = ""
    let mutable err: Error = nil
    let mutable m: integer = 0
    (m, err) = unix::posix_openpt(syscall::O_RDWR)
    if err != nil {
        return (nil, "", pty_error("posix_openpt", err))
    }
    {
        let err = unix::grantpt(m)
        if err != nil {
            syscall::close(m)
            return (nil, "", pty_error("grantpt", err))
        }
    }
    {
        let err = unix::unlockpt(m)
        if err != nil {
            syscall::close(m)
            return (nil, "", pty_error("unlockpt", err))
        }
    }
    (process_tty, err) = unix::ptsname(m)
    if err != nil {
        syscall::close(m)
        return (nil, "", pty_error("ptsname", err))
    }
    return (os::new_file(m as uintptr, "pty"), process_tty, nil)
}

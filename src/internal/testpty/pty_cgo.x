// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo && (aix || dragonfly || freebsd || (linux && !android) || netbsd || openbsd)

// X 0.0.1 — src/internal/testpty/pty_cgo.x
module testpty

import "C" as c
import os

function open() -> (&os::File, string, Error) {
    let mutable process_tty: string = ""
    let mutable err: Error = nil
    let mutable m: any = any::zero()
    (m, err) = c::posix_openpt(c::o_rdwr)
    if m < 0 {
        return (nil, "", pty_error("posix_openpt", err))
    }
    {
        let (res, err) = c::grantpt(m)
        if res < 0 {
            c::close(m)
            return (nil, "", pty_error("grantpt", err))
        }
    }
    {
        let (res, err) = c::unlockpt(m)
        if res < 0 {
            c::close(m)
            return (nil, "", pty_error("unlockpt", err))
        }
    }
    process_tty = c::go_string(c::ptsname(m))
    return (os::new_file(m as uintptr, "pty"), process_tty, nil)
}

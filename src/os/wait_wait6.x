// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || netbsd

// Translated from go1.27.5 src/os/wait_wait6.go
module os

import runtime
import syscall

// Process.block_until_waitable attempts to block until a call to p.Wait will
// succeed immediately, and reports whether it has done so.
// It does not actually call p.Wait.
function (p: &Process).block_until_waitable() -> (boolean, Error) {
    let err = ignoring_eintr(function() -> Error {
        let (_, errno) = wait6(P_PID, p.pid, syscall::WEXITED | syscall::WNOWAIT)
        if errno != 0 {
            return errno
        }
        return nil
    })
    runtime::keep_alive(p)
    if err == syscall::ENOSYS {
        return (false, nil)
    } else if err != nil {
        return (false, new_syscall_error("wait6", err))
    }
    return (true, nil)
}

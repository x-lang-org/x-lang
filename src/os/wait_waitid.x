// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// We used to use this code for Darwin, but according to issue #19314
// waitid returns if the process is stopped, even when using WEXITED.
//go:build linux

// Translated from go1.27.5 src/os/wait_waitid.go
module os

import internal.syscall.unix
import runtime
import syscall

// Process.block_until_waitable attempts to block until a call to p.Wait will
// succeed immediately, and reports whether it has done so.
// It does not actually call p.Wait.
function (p: &Process).block_until_waitable() -> (boolean, Error) {
    let mutable info = unix::SiginfoChild {}
    let err = ignoring_eintr(function() -> Error {
        return unix::waitid(unix::P_PID, p.pid, &info, syscall::WEXITED | syscall::WNOWAIT, nil)
    })
    runtime::keep_alive(p)
    if err != nil {
        if err == syscall::ENOSYS {
            return (false, nil)
        }
        return (false, new_syscall_error("waitid", err))
    }
    return (true, nil)
}

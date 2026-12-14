// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || dragonfly || freebsd || (js && wasm) || linux || netbsd || openbsd || solaris || wasip1

// Translated from go1.27.5 src/internal/poll/fd_fsync_posix.go
module poll

import syscall

// FD.fsync wraps syscall.Fsync.
export function (mutable fd: &FD).fsync() -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        return syscall::fsync(fd.sysfd)
    })
}

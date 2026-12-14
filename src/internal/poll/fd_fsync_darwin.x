// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_fsync_darwin.go
module poll

import errors
import internal.syscall.unix
import syscall

// FD.fsync invokes SYS_FCNTL with SYS_FULLFSYNC because
// on OS X, SYS_FSYNC doesn't fully flush contents to disk.
// See Issue #26650 as well as the man page for fsync on OS X.
export function (mutable fd: &FD).fsync() -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        let (_, mutable err) = unix::fcntl(fd.sysfd, syscall::F_FULLFSYNC, 0)
        if err != nil and errors::is(err, syscall::ENOTSUP) {
            err = syscall::fsync(fd.sysfd)
        }
        return err
    })
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || illumos || linux || netbsd || openbsd

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/internal/filelock/filelock_unix.go
module filelock

import io.fs
import syscall

type LockType = int16

const READ_LOCK: LockType = syscall::LOCK_SH

const WRITE_LOCK: LockType = syscall::LOCK_EX

function lock_inner(f: File, lt: LockType) -> Error {
    let mutable err: Error = nil
    loop {
        err = syscall::flock(f.fd() as integer, lt as integer)
        if err != syscall::EINTR {
            break
        }
    }
    if err != nil {
        return &fs::PathError { op: lt.string(), path: f.name(), err: err }
    }
    return nil
}

function unlock_inner(f: File) -> Error {
    return lock_inner(f, syscall::LOCK_UN)
}

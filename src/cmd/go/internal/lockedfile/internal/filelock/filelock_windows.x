// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/internal/filelock/filelock_windows.go
module filelock

import internal.syscall.windows
import io.fs
import syscall

type LockType = uint32

const READ_LOCK: LockType = 0

const WRITE_LOCK: LockType = windows::LOCKFILE_EXCLUSIVE_LOCK

const RESERVED = 0

const ALL_BYTES = ~(0 as uint32)

function lock_inner(f: File, lt: LockType) -> Error {
    let ol = &syscall::Overlapped {}
    let err = windows::lock_file_ex(f.fd() as syscall::Handle, lt as uint32, RESERVED, ALL_BYTES, ALL_BYTES, ol)
    if err != nil {
        return &fs::PathError { op: lt.string(), path: f.name(), err: err }
    }
    return nil
}

function unlock_inner(f: File) -> Error {
    let ol = &syscall::Overlapped {}
    let err = windows::unlock_file_ex(f.fd() as syscall::Handle, RESERVED, ALL_BYTES, ALL_BYTES, ol)
    if err != nil {
        return &fs::PathError { op: "Unlock", path: f.name(), err: err }
    }
    return nil
}

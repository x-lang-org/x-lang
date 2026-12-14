// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package filelock provides a platform-independent API for advisory file
// locking. Calls to functions in this package on platforms that do not support
// advisory locks will return errors for which IsNotSupported returns true.

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/internal/filelock/filelock.go
module filelock

import io.fs

// A File provides the minimal set of methods required to lock an open file.
// File implementations must be usable as map keys.
// The usual implementation is *os.File.
export interface File {
    function name() -> string
    function fd() -> uintptr
    function stat() -> (fs::FileInfo, Error)
}

// lock places an advisory write lock on the file, blocking until it can be
// locked.
// If Lock returns nil, no other process will be able to place a read or write
// lock on the file until this process exits, closes f, or calls Unlock on it.
// If f's descriptor is already read- or write-locked, the behavior of Lock is
// unspecified.
// Closing the file may or may not release the lock promptly. Callers should
// ensure that Unlock is always called when Lock succeeds.
export function lock(f: File) -> Error {
    return lock_inner(f, WRITE_LOCK)
}

// r_lock places an advisory read lock on the file, blocking until it can be locked.
// If RLock returns nil, no other process will be able to place a write lock on
// the file until this process exits, closes f, or calls Unlock on it.
// If f is already read- or write-locked, the behavior of RLock is unspecified.
// Closing the file may or may not release the lock promptly. Callers should
// ensure that Unlock is always called if RLock succeeds.
export function r_lock(f: File) -> Error {
    return lock_inner(f, READ_LOCK)
}

// unlock removes an advisory lock placed on f by this process.
// The caller must not attempt to unlock a file that is not locked.
export function unlock(f: File) -> Error {
    return unlock_inner(f)
}

// LockType.string returns the name of the function corresponding to lt
// (Lock, RLock, or Unlock).
export function (lt: LockType).string() -> string {
    when lt is {
        READ_LOCK => {
            return "RLock"
        }
        WRITE_LOCK => {
            return "Lock"
        }
        _ => {
            return "Unlock"
        }
    }
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !unix && !windows

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/internal/filelock/filelock_other.go
module filelock

import errors
import io.fs

type LockType = int8

const READ_LOCK = 1

const WRITE_LOCK = 2

function lock(f: File, lt: LockType) -> Error {
    return &fs::PathError { op: lt.string(), path: f.name(), err: errors::err_unsupported }
}

function unlock(f: File) -> Error {
    return &fs::PathError { op: "Unlock", path: f.name(), err: errors::err_unsupported }
}

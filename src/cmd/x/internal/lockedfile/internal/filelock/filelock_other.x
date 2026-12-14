// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix && !windows

// X 0.0.1 — src/cmd/go/internal/lockedfile/internal/filelock/filelock_other.x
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

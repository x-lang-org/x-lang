// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/file_plan9.go
module poll

// FDMutex is an exported fdMutex, only for Plan 9.
export struct FDMutex {
    fdmu: FdMutex,
}

export function (mutable fdmu: &FDMutex).incref() -> boolean {
    return fdmu.fdmu.incref()
}

export function (mutable fdmu: &FDMutex).decref() -> boolean {
    return fdmu.fdmu.decref()
}

export function (mutable fdmu: &FDMutex).incref_and_close() -> boolean {
    return fdmu.fdmu.incref_and_close()
}

export function (mutable fdmu: &FDMutex).read_lock() -> boolean {
    return fdmu.fdmu.rwlock(READLOCK, WAIT_LOCK)
}

export function (mutable fdmu: &FDMutex).read_unlock() -> boolean {
    return fdmu.fdmu.rwunlock(READLOCK)
}

export function (mutable fdmu: &FDMutex).write_lock() -> boolean {
    return fdmu.fdmu.rwlock(WRITE_LOCK, WAIT_LOCK)
}

export function (mutable fdmu: &FDMutex).write_unlock() -> boolean {
    return fdmu.fdmu.rwunlock(WRITE_LOCK)
}

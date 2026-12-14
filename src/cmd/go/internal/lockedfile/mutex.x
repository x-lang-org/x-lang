// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/lockedfile/mutex.go
module lockedfile

import fmt
import os
import sync

// A Mutex provides mutual exclusion within and across processes by locking a
// well-known file. Such a file generally guards some other part of the
// filesystem: for example, a Mutex file in a directory might guard access to
// the entire tree rooted in that directory.
// Mutex does not implement sync.Locker: unlike a sync.Mutex, a lockedfile.Mutex
// can fail to lock (e.g. if there is a permission error in the filesystem).
// Like a sync.Mutex, a Mutex may be included as a field of a larger struct but
// must not be copied after first use. The Path field must be set before first
// use and must not be change thereafter.
export struct Mutex {
    export path: string,
    mu: sync::Mutex,
}

// mutex_at returns a new Mutex with Path set to the given non-empty path.
export function mutex_at(path: string) -> &Mutex {
    if path == "" {
        panic("lockedfile.MutexAt: path must be non-empty")
    }
    return &Mutex { path: path }
}

export function (mu: &Mutex).string() -> string {
    return fmt::sprintf("lockedfile.Mutex(%s)", mu.path)
}

// Mutex.lock attempts to lock the Mutex.
// If successful, Lock returns a non-nil unlock function: it is provided as a
// return-value instead of a separate method to remind the caller to check the
// accompanying error. (See https://golang.org/issue/20803.)
export function (mutable mu: &Mutex).lock() -> (() -> unit, Error) {
    let mutable err: Error = nil
    if mu.path == "" {
        panic("lockedfile.Mutex: missing Path during Lock")
    }
    let mutable f: &File = nil
    (f, err) = open_file(mu.path, os::O_RDWR | os::O_CREATE, 0o666)
    if err != nil {
        return (nil, err)
    }
    mu.mu.lock()
    return (function() {
        mu.mu.unlock()
        f.close()
    }, nil)
}

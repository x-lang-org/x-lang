// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasip1

// Translated from go1.27.5 src/internal/poll/fstatat_unix.go
module poll

import internal.syscall.unix
import syscall

export function (mutable fd: &FD).fstatat(name: string, s: &syscall::Stat_t, flags: integer) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        return unix::fstatat(fd.sysfd, name, s, flags)
    })
}

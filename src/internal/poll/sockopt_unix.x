// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/internal/poll/sockopt_unix.go
module poll

import syscall

// FD.setsockopt_byte wraps the setsockopt network call with a byte argument.
export function (mutable fd: &FD).setsockopt_byte(level: integer, name: integer, arg: byte) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_byte(fd.sysfd, level, name, arg)
}

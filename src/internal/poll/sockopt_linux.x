// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/sockopt_linux.go
module poll

import syscall

// FD.setsockopt_ip_mreqn wraps the setsockopt network call with an IPMreqn argument.
export function (mutable fd: &FD).setsockopt_ip_mreqn(level: integer, name: integer, mreq: &syscall::IPMreqn) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::setsockopt_ip_mreqn(fd.sysfd, level, name, mreq)
}

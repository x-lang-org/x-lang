// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_opendir_darwin.go
module poll

import syscall
import unsafe as _

// FD.open_dir returns a pointer to a DIR structure suitable for
// ReadDir. In case of an error, the name of the failed
// syscall is returned along with a syscall.Errno.
export function (mutable fd: &FD).open_dir() -> (uintptr, string, Error) {
    let (fd2, call, mutable err) = fd.dup()
    if err != nil {
        return (0, call, err)
    }
    let mutable dir: uintptr = 0
    loop {
        (dir, err) = fdopendir(fd2)
        if err != syscall::EINTR {
            break
        }
    }
    if err != nil {
        syscall::close(fd2)
        return (0, "fdopendir", err)
    }
    return (dir, "", nil)
}

// Implemented in syscall/syscall_darwin.go.
//go:linkname fdopendir syscall.fdopendir
extern function fdopendir(fd: integer) -> (uintptr, Error)

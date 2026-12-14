// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/flock_aix.go
module syscall

import unsafe

//go:linkname fcntl_flock syscall.FcntlFlock
// fcntl_flock performs a fcntl syscall for the `F_GETLK`, `F_SETLK` or `F_SETLKW` command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let mutable err: Error = nil
    let (_, _, e1) = syscall6_inner((&libc_fcntl) as unsafe::Pointer as uintptr, 3, fd as uintptr, cmd as uintptr, lk as unsafe::Pointer as uintptr, 0, 0, 0)
    if e1 != 0 {
        err = errno_err(e1)
    }
    return err
}

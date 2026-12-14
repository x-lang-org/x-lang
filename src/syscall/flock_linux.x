// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/flock_linux.go
module syscall

import unsafe

//go:linkname fcntl64_syscall syscall.fcntl64Syscall
// fcntl64_syscall is usually SYS_FCNTL, but is overridden on 32-bit Linux
// systems by flock_linux_32bit.go to be SYS_FCNTL64.
let fcntl64_syscall: uintptr = SYS_FCNTL

//go:linkname fcntl_flock syscall.FcntlFlock
// fcntl_flock performs a fcntl syscall for the `F_GETLK`, `F_SETLK` or `F_SETLKW` command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, _, errno) = syscall(fcntl64_syscall, fd, cmd as uintptr, lk as unsafe::Pointer as uintptr)
    if errno == 0 {
        return nil
    }
    return errno
}

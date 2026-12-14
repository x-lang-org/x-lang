// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/waitid_linux.go
module unix

import syscall
import unsafe

export const P_PID = 1

export const P_PIDFD = 3

//go:linkname waitid internal/syscall/unix.Waitid
export function waitid(id_type: integer, id: integer, info: &SiginfoChild, options: integer, rusage: &syscall::Rusage) -> Error {
    let (_, _, errno) = syscall::syscall6(syscall::SYS_WAITID, id_type as uintptr, id as uintptr, info as unsafe::Pointer as uintptr, options as uintptr, rusage as unsafe::Pointer as uintptr, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

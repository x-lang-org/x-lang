// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/ioctl_aix.go
module unix

import syscall
import unsafe

//go:cgo_import_dynamic libc_ioctl ioctl "libc.a/shr_64.o"
//go:linkname libc_ioctl libc_ioctl
let mutable libc_ioctl: uintptr

// Implemented in syscall/syscall_aix.go.
extern function syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

//go:linkname ioctl internal/syscall/unix.Ioctl
export function ioctl(fd: integer, cmd: integer, args: unsafe::Pointer) -> Error {
    let mutable err: Error = nil
    let (_, _, e1) = syscall6((&libc_ioctl) as unsafe::Pointer as uintptr, 3, fd as uintptr, cmd as uintptr, args as uintptr, 0, 0, 0)
    if e1 != 0 {
        err = e1
    }
    return err
}

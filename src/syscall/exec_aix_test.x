// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix

// Translated from go1.27.5 src/syscall/exec_aix_test.go
module syscall

import unsafe

let mutable libc_getpgid: LibcFunc

let mutable libc_getpgrp: LibcFunc

//go:linkname getpgid syscall.Getpgid
export function getpgid(pid: integer) -> (integer, Error) {
    let mutable pgid: integer = 0
    let mutable err: Error = nil
    let (r0, _, e1) = syscall6_inner((&libc_getpgid) as unsafe::Pointer as uintptr, 1, pid as uintptr, 0, 0, 0, 0, 0)
    pgid = r0 as integer
    if e1 != 0 {
        err = e1
    }
    return (pgid, err)
}

//go:linkname getpgrp syscall.Getpgrp
export function getpgrp() -> integer {
    let mutable pgrp: integer = 0
    let (r0, _, _) = syscall6_inner((&libc_getpgrp) as unsafe::Pointer as uintptr, 0, 0, 0, 0, 0, 0, 0)
    pgrp = r0 as integer
    return pgrp
}

//go:linkname tcgetpgrp syscall.Tcgetpgrp
export function tcgetpgrp(fd: integer) -> (int32, Error) {
    let mutable pgid: int32 = 0
    {
        let errno = ioctl_ptr(fd as uintptr, TIOCGPGRP, (&pgid) as unsafe::Pointer)
        if errno != 0 {
            return (-1, errno)
        }
    }
    return (pgid, nil)
}

//go:linkname tcsetpgrp syscall.Tcsetpgrp
export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    return ioctl_ptr(fd as uintptr, TIOCSPGRP, (&pgid) as unsafe::Pointer)
}

//go:cgo_import_dynamic libc_Getpgid getpgid "libc.a/shr_64.o"
//go:cgo_import_dynamic libc_Getpgrp getpgrp "libc.a/shr_64.o"
//go:linkname libc_getpgid libc_Getpgid
//go:linkname libc_getpgrp libc_Getpgrp

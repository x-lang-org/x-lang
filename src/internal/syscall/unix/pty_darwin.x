// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/pty_darwin.go
module unix

import internal.abi
import unsafe

//go:cgo_import_dynamic libc_grantpt grantpt "/usr/lib/libSystem.B.dylib"
extern function libc_grantpt_trampoline()

//go:linkname grantpt internal/syscall/unix.Grantpt
export function grantpt(fd: integer) -> Error {
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_grantpt_trampoline), fd as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:cgo_import_dynamic libc_unlockpt unlockpt "/usr/lib/libSystem.B.dylib"
extern function libc_unlockpt_trampoline()

//go:linkname unlockpt internal/syscall/unix.Unlockpt
export function unlockpt(fd: integer) -> Error {
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_unlockpt_trampoline), fd as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:cgo_import_dynamic libc_ptsname_r ptsname_r "/usr/lib/libSystem.B.dylib"
extern function libc_ptsname_r_trampoline()

//go:linkname ptsname internal/syscall/unix.Ptsname
export function ptsname(fd: integer) -> (string, Error) {
    let mutable buf = ([byte])::with_length(256)
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_ptsname_r_trampoline), fd as uintptr, (&buf[0]) as unsafe::Pointer as uintptr, (buf.length() - 1) as uintptr, 0, 0, 0)
    if errno != 0 {
        return ("", errno)
    }
    for (i, c) in buf {
        if c == 0 {
            buf = buf[..<i]
            break
        }
    }
    return (buf as string, nil)
}

//go:cgo_import_dynamic libc_posix_openpt posix_openpt "/usr/lib/libSystem.B.dylib"
extern function libc_posix_openpt_trampoline()

//go:linkname posix_openpt internal/syscall/unix.PosixOpenpt
export function posix_openpt(flag: integer) -> (integer, Error) {
    let (ufd, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_posix_openpt_trampoline), flag as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return (-1, errno)
    }
    return (ufd as integer, nil)
}

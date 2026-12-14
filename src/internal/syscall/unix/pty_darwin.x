// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/syscall/unix/pty_darwin.x
module unix

import internal.abi
import unsafe

//x:cgo_import_dynamic libc_grantpt grantpt "/usr/lib/libSystem.B.dylib"
extern function libc_grantpt_trampoline()

//x:linkname grantpt internal/syscall/unix.Grantpt
export function grantpt(fd: integer) -> Error {
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_grantpt_trampoline), fd as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//x:cgo_import_dynamic libc_unlockpt unlockpt "/usr/lib/libSystem.B.dylib"
extern function libc_unlockpt_trampoline()

//x:linkname unlockpt internal/syscall/unix.Unlockpt
export function unlockpt(fd: integer) -> Error {
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_unlockpt_trampoline), fd as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//x:cgo_import_dynamic libc_ptsname_r ptsname_r "/usr/lib/libSystem.B.dylib"
extern function libc_ptsname_r_trampoline()

//x:linkname ptsname internal/syscall/unix.Ptsname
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

//x:cgo_import_dynamic libc_posix_openpt posix_openpt "/usr/lib/libSystem.B.dylib"
extern function libc_posix_openpt_trampoline()

//x:linkname posix_openpt internal/syscall/unix.PosixOpenpt
export function posix_openpt(flag: integer) -> (integer, Error) {
    let (ufd, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_posix_openpt_trampoline), flag as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return (-1, errno)
    }
    return (ufd as integer, nil)
}

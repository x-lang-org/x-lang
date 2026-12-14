// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || netbsd

// Translated from go1.27.5 src/internal/syscall/unix/faccessat_bsd.go
module unix

import syscall
import unsafe

function faccessat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(syscall::SYS_FACCESSAT, dirfd as uintptr, p as unsafe::Pointer as uintptr, mode as uintptr, flags as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

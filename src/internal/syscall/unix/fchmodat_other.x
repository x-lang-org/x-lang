// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || netbsd || (openbsd && mips64)

// Translated from go1.27.5 src/internal/syscall/unix/fchmodat_other.go
module unix

import syscall
import unsafe

//go:linkname fchmodat internal/syscall/unix.Fchmodat
export function fchmodat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(FCHMODAT_TRAP, dirfd as uintptr, p as unsafe::Pointer as uintptr, mode as uintptr, flags as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

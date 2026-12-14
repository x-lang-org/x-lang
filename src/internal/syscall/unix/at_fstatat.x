// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || (linux && !(loong64 || mips64 || mips64le)) || netbsd

// Translated from go1.27.5 src/internal/syscall/unix/at_fstatat.go
module unix

import syscall
import unsafe

//go:linkname fstatat internal/syscall/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error {
    let mutable p: &byte = nil
    let mutable err: Error = nil
    (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(FSTATAT_TRAP, dirfd as uintptr, p as unsafe::Pointer as uintptr, stat as unsafe::Pointer as uintptr, flags as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

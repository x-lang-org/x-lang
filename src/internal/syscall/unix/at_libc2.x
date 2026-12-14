// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || openbsd

// X 0.0.1 — src/internal/syscall/unix/at_libc2.x
module unix

import syscall
import unsafe as _

//x:linkname unlinkat internal/syscall/unix.Unlinkat
export function unlinkat(dirfd: integer, path: string, flags: integer) -> Error {
    return unlinkat_inner(dirfd, path, flags)
}

//x:linkname openat internal/syscall/unix.Openat
export function openat(dirfd: integer, path: string, flags: integer, perm: uint32) -> (integer, Error) {
    return openat_inner(dirfd, path, flags, perm)
}

//x:linkname fstatat internal/syscall/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error {
    return fstatat_inner(dirfd, path, stat, flags)
}

//x:linkname unlinkat_inner syscall.unlinkat
extern function unlinkat_inner(dirfd: integer, path: string, flags: integer) -> Error

//x:linkname openat_inner syscall.openat
extern function openat_inner(dirfd: integer, path: string, flags: integer, perm: uint32) -> (integer, Error)

//x:linkname fstatat_inner syscall.fstatat
extern function fstatat_inner(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error

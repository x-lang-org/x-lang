// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || openbsd

// Translated from go1.27.5 src/internal/syscall/unix/at_libc2.go
module unix

import syscall
import unsafe as _

export function unlinkat(dirfd: integer, path: string, flags: integer) -> Error {
    return unlinkat_inner(dirfd, path, flags)
}

export function openat(dirfd: integer, path: string, flags: integer, perm: uint32) -> (integer, Error) {
    return openat_inner(dirfd, path, flags, perm)
}

export function fstatat(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error {
    return fstatat_inner(dirfd, path, stat, flags)
}

//go:linkname unlinkat syscall.unlinkat
extern function unlinkat_inner(dirfd: integer, path: string, flags: integer) -> Error

//go:linkname openat syscall.openat
extern function openat_inner(dirfd: integer, path: string, flags: integer, perm: uint32) -> (integer, Error)

//go:linkname fstatat syscall.fstatat
extern function fstatat_inner(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error

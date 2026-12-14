// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd || (linux && (loong64 || mips64 || mips64le))

// Translated from go1.27.5 src/internal/syscall/unix/at_fstatat2.go
module unix

import syscall
import unsafe as _

//go:linkname fstatat internal/syscall/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error {
    return syscall::fstatat(dirfd, path, stat, flags)
}

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd || (linux && (loong64 || mips64 || mips64le))

// X 0.0.1 — src/internal/syscall/unix/at_fstatat2.x
module unix

import syscall
import unsafe as _

//x:linkname fstatat internal/syscall/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error {
    return syscall::fstatat(dirfd, path, stat, flags)
}

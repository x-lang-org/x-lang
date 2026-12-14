// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (freebsd || netbsd) && (amd64 || arm64 || riscv64)

// Translated from go1.27.5 src/internal/syscall/unix/fallocate_bsd_64bit.go
module unix

import syscall
import unsafe as _

//go:linkname posix_fallocate internal/syscall/unix.PosixFallocate
export function posix_fallocate(fd: integer, off: int64, size: int64) -> Error {
    let (r1, _, _) = syscall::syscall(POSIX_FALLOCATE_TRAP, fd as uintptr, off as uintptr, size as uintptr)
    if r1 != 0 {
        return r1 as syscall::Errno
    }
    return nil
}

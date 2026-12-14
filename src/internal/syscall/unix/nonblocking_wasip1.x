// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/internal/syscall/unix/nonblocking_wasip1.go
module unix

import syscall
import unsafe as _

//go:linkname is_nonblock internal/syscall/unix.IsNonblock
export function is_nonblock(fd: integer) -> (boolean, Error) {
    let (flags, e1) = fd_fdstat_get_flags(fd)
    if e1 != nil {
        return (false, e1)
    }
    return (flags & syscall::FDFLAG_NONBLOCK != 0, nil)
}

//go:linkname has_nonblock_flag internal/syscall/unix.HasNonblockFlag
export function has_nonblock_flag(flag: integer) -> boolean {
    return flag & syscall::FDFLAG_NONBLOCK != 0
}

// This helper is implemented in the syscall package. It means we don't have
// to redefine the fd_fdstat_get host import or the fdstat struct it
// populates.
//go:linkname fd_fdstat_get_flags syscall.fd_fdstat_get_flags
extern function fd_fdstat_get_flags(fd: integer) -> (uint32, Error)

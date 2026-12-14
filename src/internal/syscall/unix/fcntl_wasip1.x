// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/internal/syscall/unix/fcntl_wasip1.go
module unix

import syscall
import unsafe as _

//go:linkname fcntl internal/syscall/unix.Fcntl
export function fcntl(fd: integer, cmd: integer, arg: integer) -> (integer, Error) {
    if cmd == syscall::F_GETFL {
        let (flags, err) = fd_fdstat_get_flags(fd)
        return (flags as integer, err)
    }
    return (0, syscall::ENOSYS)
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/internal/syscall/unix/nonblocking_unix.go
module unix

import syscall
import unsafe as _

//go:linkname is_nonblock internal/syscall/unix.IsNonblock
export function is_nonblock(fd: integer) -> (boolean, Error) {
    let (flag, e1) = fcntl(fd, syscall::F_GETFL, 0)
    if e1 != nil {
        return (false, e1)
    }
    return (flag & syscall::O_NONBLOCK != 0, nil)
}

//go:linkname has_nonblock_flag internal/syscall/unix.HasNonblockFlag
export function has_nonblock_flag(flag: integer) -> boolean {
    return flag & syscall::O_NONBLOCK != 0
}

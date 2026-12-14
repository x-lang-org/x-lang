// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/internal/syscall/unix/fcntl_unix.x
module unix

import syscall
import unsafe as _

// Implemented in the runtime package.
//x:linkname fcntl_inner runtime.fcntl
extern function fcntl_inner(fd: int32, cmd: int32, arg: int32) -> (int32, int32)

//x:linkname fcntl internal/syscall/unix.Fcntl
export function fcntl(fd: integer, cmd: integer, arg: integer) -> (integer, Error) {
    let (val, errno) = fcntl_inner(fd as int32, cmd as int32, arg as int32)
    if val == -1 {
        return (val as integer, errno as syscall::Errno)
    }
    return (val as integer, nil)
}

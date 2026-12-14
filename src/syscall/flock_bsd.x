// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.1 — src/syscall/flock_bsd.x
module syscall

import unsafe

//x:linkname fcntl_flock syscall.FcntlFlock
// fcntl_flock performs a fcntl syscall for the `F_GETLK`, `F_SETLK` or `F_SETLKW` command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, err) = fcntl_ptr(fd as integer, cmd, lk as unsafe::Pointer)
    return err
}

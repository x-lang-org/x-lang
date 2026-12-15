// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9

// X 0.0.3 — src/os/exec/internal/fdtest/exists_plan9.x
module fdtest

import syscall

const ERR_BAD_FD = "fd out of range or not open" as syscall::ErrorString

// exists returns true if fd is a valid file descriptor.
export function exists(fd: uintptr) -> boolean {
    let buf: [byte; 1] = ([byte; 1])::zero()
    let (_, err) = syscall::fstat(fd as integer, buf[..])
    return err != ERR_BAD_FD
}

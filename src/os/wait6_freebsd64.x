// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd && (amd64 || arm64 || riscv64)

// Translated from go1.27.5 src/os/wait6_freebsd64.go
module os

import syscall
import unsafe

const P_PID = 0

function wait6(idtype: integer, id: integer, options: integer) -> (integer, syscall::Errno) {
    let mutable errno: syscall::Errno = 0
    let mutable status32: int32 = 0
    (_, _, errno) = syscall::syscall6(syscall::SYS_WAIT6, idtype as uintptr, id as uintptr, (&status32) as unsafe::Pointer as uintptr, options as uintptr, 0, 0)
    return (status32 as integer, errno)
}

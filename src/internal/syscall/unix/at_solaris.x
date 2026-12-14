// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/at_solaris.go
module unix

import syscall

// Implemented as sysvicall6 in runtime/syscall_solaris.go.
extern function syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

// Implemented as rawsysvicall6 in runtime/syscall_solaris.go.
extern function raw_syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

export const AT_EACCESS = 0x4

export const AT_FDCWD = 0xffd19553

export const AT_REMOVEDIR = 0x1

export const AT_SYMLINK_NOFOLLOW = 0x1000

export const UTIME_OMIT = -0x2

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/at_sysnum_openbsd.go
module unix

import syscall

const UNLINKAT_TRAP: uintptr = syscall::SYS_UNLINKAT

const OPENAT_TRAP: uintptr = syscall::SYS_OPENAT

const FSTATAT_TRAP: uintptr = syscall::SYS_FSTATAT

const READLINKAT_TRAP: uintptr = syscall::SYS_READLINKAT

const MKDIRAT_TRAP: uintptr = syscall::SYS_MKDIRAT

export const AT_EACCESS = 0x1

export const AT_FDCWD = -0x64

export const AT_REMOVEDIR = 0x08

export const AT_SYMLINK_NOFOLLOW = 0x02

export const UTIME_OMIT = -0x1

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/at_sysnum_netbsd.go
module unix

import syscall

const UNLINKAT_TRAP: uintptr = syscall::SYS_UNLINKAT

const OPENAT_TRAP: uintptr = syscall::SYS_OPENAT

const FSTATAT_TRAP: uintptr = syscall::SYS_FSTATAT

const READLINKAT_TRAP: uintptr = syscall::SYS_READLINKAT

const MKDIRAT_TRAP: uintptr = syscall::SYS_MKDIRAT

const FCHMODAT_TRAP: uintptr = syscall::SYS_FCHMODAT

const FCHOWNAT_TRAP: uintptr = syscall::SYS_FCHOWNAT

const RENAMEAT_TRAP: uintptr = syscall::SYS_RENAMEAT

const LINKAT_TRAP: uintptr = syscall::SYS_LINKAT

const SYMLINKAT_TRAP: uintptr = syscall::SYS_SYMLINKAT

const POSIX_FALLOCATE_TRAP: uintptr = 479

export const AT_EACCESS = 0x100

export const AT_FDCWD = -0x64

export const AT_REMOVEDIR = 0x800

export const AT_SYMLINK_NOFOLLOW = 0x200

export const UTIME_OMIT = (1 << 30) - 2

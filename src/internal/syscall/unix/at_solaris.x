// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/syscall/unix/at_solaris.x
module unix

import syscall
import unsafe as _

// Implemented as sysvicall6 in runtime/syscall_solaris.go.
extern function syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

//x:linkname raw_syscall6 internal/syscall/unix.rawSyscall6
// Implemented as rawsysvicall6 in runtime/syscall_solaris.go.
extern function raw_syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

export const AT_EACCESS = 0x4

export const AT_FDCWD = 0xffd19553

export const AT_REMOVEDIR = 0x1

export const AT_SYMLINK_NOFOLLOW = 0x1000

export const UTIME_OMIT = -0x2

//x:cgo_import_dynamic libc_faccessat faccessat "libc.so"
//x:cgo_import_dynamic libc_fchmodat fchmodat "libc.so"
//x:cgo_import_dynamic libc_fchownat fchownat "libc.so"
//x:cgo_import_dynamic libc_fstatat fstatat "libc.so"
//x:cgo_import_dynamic libc_linkat linkat "libc.so"
//x:cgo_import_dynamic libc_openat openat "libc.so"
//x:cgo_import_dynamic libc_renameat renameat "libc.so"
//x:cgo_import_dynamic libc_symlinkat symlinkat "libc.so"
//x:cgo_import_dynamic libc_unlinkat unlinkat "libc.so"
//x:cgo_import_dynamic libc_readlinkat readlinkat "libc.so"
//x:cgo_import_dynamic libc_mkdirat mkdirat "libc.so"
//x:cgo_import_dynamic libc_uname uname "libc.so"

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (darwin || dragonfly || freebsd || (linux && !ppc64 && !ppc64le) || netbsd || openbsd || solaris) && gc

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/syscall_unix_gc.x
module unix

import syscall as syscall_pkg
import unsafe as _

//x:linkname syscall cmd/vendor/golang.org/x/sys/unix.Syscall
export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

//x:linkname syscall6 cmd/vendor/golang.org/x/sys/unix.Syscall6
export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

//x:linkname raw_syscall cmd/vendor/golang.org/x/sys/unix.RawSyscall
export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

//x:linkname raw_syscall6 cmd/vendor/golang.org/x/sys/unix.RawSyscall6
export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

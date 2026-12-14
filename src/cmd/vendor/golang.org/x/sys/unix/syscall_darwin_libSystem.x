// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_darwin_libSystem.go
module unix

import unsafe as _

// Implemented in the runtime package (runtime/sys_darwin.go)
extern function syscall_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall_syscall6(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall_syscall6_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall_syscall9(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall_raw_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall_raw_syscall6(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall_syscall_ptr(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall_syscall syscall.syscall
//go:linkname syscall_syscall6 syscall.syscall6
//go:linkname syscall_syscall6_x syscall.syscall6X
//go:linkname syscall_syscall9 syscall.syscall9
//go:linkname syscall_raw_syscall syscall.rawSyscall
//go:linkname syscall_raw_syscall6 syscall.rawSyscall6
//go:linkname syscall_syscall_ptr syscall.syscallPtr

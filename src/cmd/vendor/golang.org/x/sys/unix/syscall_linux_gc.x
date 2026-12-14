// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && gc

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_gc.go
module unix

import unsafe as _

//go:linkname syscall_no_error golang.org/x/sys/unix.SyscallNoError
// syscall_no_error may be used instead of Syscall for syscalls that don't fail.
export extern function syscall_no_error(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr)

//go:linkname raw_syscall_no_error golang.org/x/sys/unix.RawSyscallNoError
// raw_syscall_no_error may be used instead of RawSyscall for syscalls that don't
// fail.
export extern function raw_syscall_no_error(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr)

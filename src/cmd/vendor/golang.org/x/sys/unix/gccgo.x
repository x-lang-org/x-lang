// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gccgo && !aix && !hurd

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/gccgo.go
module unix

import syscall as syscall_pkg
import unsafe as _

//go:linkname real_syscall_no_error golang.org/x/sys/unix.realSyscallNoError
extern function real_syscall_no_error(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> uintptr

//go:linkname real_syscall golang.org/x/sys/unix.realSyscall
extern function real_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr)

//go:linkname syscall_no_error golang.org/x/sys/unix.SyscallNoError
export function syscall_no_error(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr) {
    syscall_pkg::entersyscall()
    let r = real_syscall_no_error(trap, a1, a2, a3, 0, 0, 0, 0, 0, 0)
    syscall_pkg::exitsyscall()
    return (r, 0)
}

//go:linkname syscall golang.org/x/sys/unix.Syscall
export function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    syscall_pkg::entersyscall()
    let (r, errno) = real_syscall(trap, a1, a2, a3, 0, 0, 0, 0, 0, 0)
    syscall_pkg::exitsyscall()
    return (r, 0, errno as syscall_pkg::Errno)
}

//go:linkname syscall6 golang.org/x/sys/unix.Syscall6
export function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    syscall_pkg::entersyscall()
    let (r, errno) = real_syscall(trap, a1, a2, a3, a4, a5, a6, 0, 0, 0)
    syscall_pkg::exitsyscall()
    return (r, 0, errno as syscall_pkg::Errno)
}

//go:linkname syscall9 golang.org/x/sys/unix.Syscall9
export function syscall9(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    syscall_pkg::entersyscall()
    let (r, errno) = real_syscall(trap, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    syscall_pkg::exitsyscall()
    return (r, 0, errno as syscall_pkg::Errno)
}

//go:linkname raw_syscall_no_error golang.org/x/sys/unix.RawSyscallNoError
export function raw_syscall_no_error(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr) {
    let r = real_syscall_no_error(trap, a1, a2, a3, 0, 0, 0, 0, 0, 0)
    return (r, 0)
}

//go:linkname raw_syscall golang.org/x/sys/unix.RawSyscall
export function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    let (r, errno) = real_syscall(trap, a1, a2, a3, 0, 0, 0, 0, 0, 0)
    return (r, 0, errno as syscall_pkg::Errno)
}

//go:linkname raw_syscall6 golang.org/x/sys/unix.RawSyscall6
export function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    let (r, errno) = real_syscall(trap, a1, a2, a3, a4, a5, a6, 0, 0, 0)
    return (r, 0, errno as syscall_pkg::Errno)
}

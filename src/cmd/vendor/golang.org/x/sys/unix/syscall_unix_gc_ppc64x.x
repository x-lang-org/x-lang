// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (ppc64le || ppc64) && gc

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/syscall_unix_gc_ppc64x.x
module unix

import syscall as syscall_pkg
import unsafe as _

//x:linkname syscall cmd/vendor/golang.org/x/sys/unix.Syscall
export function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    return syscall_pkg::syscall(trap, a1, a2, a3)
}

//x:linkname syscall6 cmd/vendor/golang.org/x/sys/unix.Syscall6
export function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    return syscall_pkg::syscall6(trap, a1, a2, a3, a4, a5, a6)
}

//x:linkname raw_syscall cmd/vendor/golang.org/x/sys/unix.RawSyscall
export function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    return syscall_pkg::raw_syscall(trap, a1, a2, a3)
}

//x:linkname raw_syscall6 cmd/vendor/golang.org/x/sys/unix.RawSyscall6
export function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno) {
    return syscall_pkg::raw_syscall6(trap, a1, a2, a3, a4, a5, a6)
}

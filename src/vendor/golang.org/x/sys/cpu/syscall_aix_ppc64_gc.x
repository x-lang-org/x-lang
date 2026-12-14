// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Minimal copy of x/sys/unix so the cpu package can make a
// system call on AIX without depending on x/sys/unix.
// (See golang.org/issue/32102)
//go:build aix && ppc64 && gc

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/syscall_aix_ppc64_gc.go
module cpu

import syscall
import unsafe

type SyscallFunc = uintptr

let mutable libc_getsystemcfg: SyscallFunc

alias Errno = syscall::Errno

//go:linkname raw_syscall6 golang.org/x/sys/cpu.rawSyscall6
// Implemented in runtime/syscall_aix.go.
extern function raw_syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

function callgetsystemcfg(label: integer) -> (uintptr, Errno) {
    let mutable r1: uintptr = 0
    let mutable e1: Errno = 0
    (r1, _, e1) = syscall6((&libc_getsystemcfg) as unsafe::Pointer as uintptr, 1, label as uintptr, 0, 0, 0, 0, 0)
    return (r1, e1)
}

//go:cgo_import_dynamic libc_getsystemcfg getsystemcfg "libc.a/shr_64.o"
//go:linkname libc_getsystemcfg libc_getsystemcfg

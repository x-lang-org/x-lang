// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_openbsd_arm64.go
module cpu

import syscall
import unsafe

// From OpenBSD's sys/sysctl.h.
const CTL_MACHDEP = 7

// From OpenBSD's machine/cpu.h.
const CPU_ID_AA64_ISAR0 = 2

const CPU_ID_AA64_ISAR1 = 3

// Implemented in the runtime package (runtime/sys_openbsd3.go)
extern function syscall_syscall6(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

function sysctl(mutable mib: [uint32], old: &byte, oldlen: &uintptr, new: &byte, newlen: uintptr) -> Error {
    let (_, _, errno) = syscall_syscall6(libc_sysctl_trampoline_addr, (&mib[0]) as unsafe::Pointer as uintptr, mib.length() as uintptr, old as unsafe::Pointer as uintptr, oldlen as unsafe::Pointer as uintptr, new as unsafe::Pointer as uintptr, newlen as uintptr)
    if errno != 0 {
        return errno
    }
    return nil
}

let mutable libc_sysctl_trampoline_addr: uintptr

//go:linkname sysctl_uint64 golang.org/x/sys/cpu.sysctlUint64
function sysctl_uint64(mib: [uint32]) -> (uint64, boolean) {
    let mutable out: uint64 = 0
    let mutable nout = unsafe::sizeof(out)
    {
        let err = sysctl(mib, (&out) as unsafe::Pointer as &byte, &nout, nil, 0)
        if err != nil {
            return (0, false)
        }
    }
    return (out, true)
}

function doinit() {
    set_minimal_features()
    let (isar0, mutable ok) = sysctl_uint64([CTL_MACHDEP, CPU_ID_AA64_ISAR0])
    if not ok {
        return
    }
    let mutable isar1: uint64 = 0
    (isar1, ok) = sysctl_uint64([CTL_MACHDEP, CPU_ID_AA64_ISAR1])
    if not ok {
        return
    }
    parse_arm64_system_registers(isar0, isar1, 0)
    initialized = true
}

//go:linkname syscall_syscall6 syscall.syscall6
//go:cgo_import_dynamic libc_sysctl sysctl "libc.so"

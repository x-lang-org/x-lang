// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/vendor/golang.org/x/sys/cpu/cpu_netbsd_arm64.x
module cpu

import syscall
import unsafe

const CTL_QUERY = -2

const SYSCTL_VERS_1 = 0x1000000

//x:linkname zero vendor/golang.org/x/sys/cpu._zero
let mutable zero: uintptr

function sysctl(mutable mib: [int32], old: &byte, oldlen: &uintptr, new: &byte, newlen: uintptr) -> Error {
    let mutable p0: unsafe::Pointer = nil
    if mib.length() > 0 {
        p0 = (&mib[0]) as unsafe::Pointer
    } else {
        p0 = (&zero) as unsafe::Pointer
    }
    let (_, _, errno) = syscall::syscall6(syscall::SYS_SYSCTL, p0 as uintptr, mib.length() as uintptr, old as unsafe::Pointer as uintptr, oldlen as unsafe::Pointer as uintptr, new as unsafe::Pointer as uintptr, newlen as uintptr)
    if errno != 0 {
        return errno
    }
    return nil
}

struct SysctlNode {
    export flags: uint32,
    export num: int32,
    export name: [int8; 32],
    export ver: uint32,
    rsvd: uint32,
    export un: [byte; 16],
    sysctl_size: [byte; 8],
    sysctl_func: [byte; 8],
    sysctl_parent: [byte; 8],
    sysctl_desc: [byte; 8],
}

//x:linkname sysctl_nodes vendor/golang.org/x/sys/cpu.sysctlNodes
function sysctl_nodes(mutable mib: [int32]) -> ([SysctlNode], Error) {
    let mutable olen: uintptr = 0
    mib = mib.appending(CTL_QUERY)
    let mutable qnode = SysctlNode { flags: SYSCTL_VERS_1 }
    let qp = (&qnode) as unsafe::Pointer as &byte
    let sz = unsafe::sizeof(qnode)
    {
        let err = sysctl(mib, nil, &olen, qp, sz)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable nodes = ([SysctlNode])::with_length(olen / sz)
    let np = (&nodes[0]) as unsafe::Pointer as &byte
    {
        let err = sysctl(mib, np, &olen, qp, sz)
        if err != nil {
            return (nil, err)
        }
    }
    return (nodes, nil)
}

function nametomib(name: string) -> ([int32], Error) {
    let mutable parts: [string] = nil
    let mutable last = 0
    {
        let mutable i = 0
        while i < name.length() {
            if name[i] == '.' {
                parts = parts.appending(name[last..<i])
                last = i + 1
            }
            i += 1
        }
    }
    parts = parts.appending(name[last..])
    let mutable mib = ([int32])::with_length(0)
    for (partno, part) in parts {
        let (nodes, err) = sysctl_nodes(mib)
        if err != nil {
            return (nil, err)
        }
        for node in nodes {
            let mutable n = ([byte])::with_length(0)
            for i in 0..<node.name.length() {
                if node.name[i] != 0 {
                    n = n.appending(node.name[i] as byte)
                }
            }
            if n as string == part {
                mib = mib.appending(node.num as int32)
                break
            }
        }
        if mib.length() != partno + 1 {
            return (nil, err)
        }
    }
    return (mib, nil)
}

// Aarch64SysctlCPUID is struct aarch64_sysctl_cpu_id from NetBSD's <aarch64/armreg.h>
struct Aarch64SysctlCPUID {
    midr: uint64,
    revidr: uint64,
    mpidr: uint64,
    aa64dfr0: uint64,
    aa64dfr1: uint64,
    aa64isar0: uint64,
    aa64isar1: uint64,
    aa64mmfr0: uint64,
    aa64mmfr1: uint64,
    aa64mmfr2: uint64,
    aa64pfr0: uint64,
    aa64pfr1: uint64,
    aa64zfr0: uint64,
    mvfr0: uint32,
    mvfr1: uint32,
    mvfr2: uint32,
    pad: uint32,
    clidr: uint64,
    ctr: uint64,
}

//x:linkname sysctl_cpuid vendor/golang.org/x/sys/cpu.sysctlCPUID
function sysctl_cpuid(name: string) -> (&Aarch64SysctlCPUID, Error) {
    let (mutable mib, err) = nametomib(name)
    if err != nil {
        return (nil, err)
    }
    let mutable out = Aarch64SysctlCPUID {}
    let mutable n = unsafe::sizeof(out)
    let (_, _, errno) = syscall::syscall6(syscall::SYS_SYSCTL, (&mib[0]) as unsafe::Pointer as uintptr, mib.length() as uintptr, (&out) as unsafe::Pointer as uintptr, (&n) as unsafe::Pointer as uintptr, 0 as uintptr, 0 as uintptr)
    if errno != 0 {
        return (nil, errno)
    }
    return (&out, nil)
}

function doinit() {
    let (cpuid, err) = sysctl_cpuid("machdep.cpu0.cpu_id")
    if err != nil {
        set_minimal_features()
        return
    }
    parse_arm64_system_registers(cpuid.aa64isar0, cpuid.aa64isar1, cpuid.aa64pfr0)
    initialized = true
}

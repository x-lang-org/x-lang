// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64

// Translated from go1.27.5 src/internal/cpu/cpu_arm64_openbsd.go
module cpu

import unsafe as _

// From OpenBSD's sys/sysctl.h.
const CTL_MACHDEP = 7

// From OpenBSD's machine/cpu.h.
const CPU_ID_AA64_ISAR0 = 2

const CPU_ID_AA64_ISAR1 = 3

const CPU_ID_AA64_PFR0 = 8

//go:linkname sysctl_uint64 internal/cpu.sysctlUint64
//go:noescape
extern function sysctl_uint64(mib: [uint32]) -> (uint64, boolean)

//go:linkname os_init internal/cpu.osInit
function os_init() {
    let (isar0, mutable ok) = sysctl_uint64([CTL_MACHDEP, CPU_ID_AA64_ISAR0])
    if not ok {
        return
    }
    let mutable isar1: uint64 = 0
    (isar1, ok) = sysctl_uint64([CTL_MACHDEP, CPU_ID_AA64_ISAR1])
    if not ok {
        return
    }
    let mutable pfr0: uint64 = 0
    (pfr0, ok) = sysctl_uint64([CTL_MACHDEP, CPU_ID_AA64_PFR0])
    if not ok {
        return
    }
    parse_arm64_system_registers(isar0, isar1, pfr0)
}

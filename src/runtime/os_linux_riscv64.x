// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_linux_riscv64.go
module runtime

import internal.runtime.syscall.linux
import unsafe

alias RiscvHWProbePairs = struct { key: int64, value: uint64 }

//go:linkname internal_cpu_riscv_hw_probe internal/cpu.riscvHWProbe
function internal_cpu_riscv_hw_probe(mutable pairs: [RiscvHWProbePairs], flags: uint) -> boolean {
    // SYS_RISCV_HWPROBE is copied from golang.org/x/sys/unix/zsysnum_linux_riscv64.go.
    const SYS_RISCV_HWPROBE: uintptr = 258
    if pairs.length() == 0 {
        return false
    }
    let (_, _, e1) = linux::syscall6(SYS_RISCV_HWPROBE, (&pairs[0]) as unsafe::Pointer as uintptr, pairs.length() as uintptr, 0 as uintptr, nil as unsafe::Pointer as uintptr, flags as uintptr, 0)
    return e1 == 0
}

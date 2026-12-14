// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build riscv64 && linux

// Translated from go1.27.5 src/internal/cpu/cpu_riscv64_linux.go
module cpu

import unsafe as _

// Copied from golang.org/x/sys/unix/ztypes_linux_riscv64.go.
const RISCV_HWPROBE_KEY_IMA_EXT_0 = 0x4

const RISCV_HWPROBE_IMA_V = 0x4

const RISCV_HWPROBE_EXT_ZBB = 0x10

const RISCV_HWPROBE_EXT_ZBC = 0x80

const RISCV_HWPROBE_EXT_ZVBB = 0x20000

const RISCV_HWPROBE_EXT_ZVBC = 0x40000

const RISCV_HWPROBE_EXT_ZVKB = 0x80000

const RISCV_HWPROBE_EXT_ZVKG = 0x100000

const RISCV_HWPROBE_EXT_ZVKNED = 0x200000

const RISCV_HWPROBE_EXT_ZVKNHA = 0x400000

const RISCV_HWPROBE_EXT_ZVKNHB = 0x800000

const RISCV_HWPROBE_EXT_ZVKSED = 0x1000000

const RISCV_HWPROBE_EXT_ZVKSH = 0x2000000

const RISCV_HWPROBE_EXT_ZVKT = 0x4000000

const RISCV_HWPROBE_KEY_CPUPERF_0 = 0x5

const RISCV_HWPROBE_MISALIGNED_FAST = 0x3

const RISCV_HWPROBE_MISALIGNED_MASK = 0x7

// RiscvHWProbePairs is copied from golang.org/x/sys/unix/ztypes_linux_riscv64.go.
struct RiscvHWProbePairs {
    key: int64,
    value: uint64,
}

//go:linkname riscv_hw_probe internal/cpu.riscvHWProbe
extern function riscv_hw_probe(pairs: [RiscvHWProbePairs], flags: uint) -> boolean

//go:linkname os_init internal/cpu.osInit
function os_init() {
    let pairs: [RiscvHWProbePairs] = [RiscvHWProbePairs { key: RISCV_HWPROBE_KEY_IMA_EXT_0, value: 0 }, RiscvHWProbePairs { key: RISCV_HWPROBE_KEY_CPUPERF_0, value: 0 }]
    if not riscv_hw_probe(pairs, 0) {
        return
    }
    if pairs[0].key != -1 {
        let v = pairs[0].value as uint
        riscv64.has_v = is_set(v, RISCV_HWPROBE_IMA_V)
        riscv64.has_zbb = is_set(v, RISCV_HWPROBE_EXT_ZBB)
        riscv64.has_zbc = is_set(v, RISCV_HWPROBE_EXT_ZBC)
        riscv64.has_zvbb = is_set(v, RISCV_HWPROBE_EXT_ZVBB)
        riscv64.has_zvbc = is_set(v, RISCV_HWPROBE_EXT_ZVBC)
        riscv64.has_zvkg = is_set(v, RISCV_HWPROBE_EXT_ZVKG)
        riscv64.has_zvkned = is_set(v, RISCV_HWPROBE_EXT_ZVKNED)
        riscv64.has_zvknha = is_set(v, RISCV_HWPROBE_EXT_ZVKNHA)
        riscv64.has_zvknhb = is_set(v, RISCV_HWPROBE_EXT_ZVKNHB)
        riscv64.has_zvksed = is_set(v, RISCV_HWPROBE_EXT_ZVKSED)
        riscv64.has_zvksh = is_set(v, RISCV_HWPROBE_EXT_ZVKSH)
        riscv64.has_zvkt = is_set(v, RISCV_HWPROBE_EXT_ZVKT)
    }
    if pairs[1].key != -1 {
        let v = pairs[1].value & RISCV_HWPROBE_MISALIGNED_MASK
        riscv64.has_fast_misaligned = v == RISCV_HWPROBE_MISALIGNED_FAST
    }
}

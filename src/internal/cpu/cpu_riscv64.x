// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_riscv64.go
module cpu

import unsafe as _

export const CACHE_LINE_PAD_SIZE = 64

function doinit() {
    options = [
        Option { name: "fastmisaligned", feature: &riscv64.has_fast_misaligned },
        Option { name: "v", feature: &riscv64.has_v },
        Option { name: "zbb", feature: &riscv64.has_zbb },
        Option { name: "zbc", feature: &riscv64.has_zbc },
        Option { name: "zvbb", feature: &riscv64.has_zvbb },
        Option { name: "zvbc", feature: &riscv64.has_zvbc },
        Option { name: "zvkg", feature: &riscv64.has_zvkg },
        Option { name: "zvkned", feature: &riscv64.has_zvkned },
        Option { name: "zvknha", feature: &riscv64.has_zvknha },
        Option { name: "zvknhb", feature: &riscv64.has_zvknhb },
        Option { name: "zvksed", feature: &riscv64.has_zvksed },
        Option { name: "zvksh", feature: &riscv64.has_zvksh },
        Option { name: "zvkt", feature: &riscv64.has_zvkt }
    ]
    os_init()
}

//go:linkname is_set internal/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (ppc64 || ppc64le)

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_linux_ppc64x.x
module cpu

import unsafe as _

// ISA Level
const PPC_FEATURE2_ARCH_2_07 = 0x80000000

const PPC_FEATURE2_ARCH_3_00 = 0x00800000

// CPU features
const PPC_FEATURE2_DARN = 0x00200000

const PPC_FEATURE2_SCV = 0x00100000

function doinit() {
    ppc64.is_power8 = is_set(hw_cap2, PPC_FEATURE2_ARCH_2_07)
    ppc64.is_power9 = is_set(hw_cap2, PPC_FEATURE2_ARCH_3_00)
    ppc64.has_darn = is_set(hw_cap2, PPC_FEATURE2_DARN)
    ppc64.has_scv = is_set(hw_cap2, PPC_FEATURE2_SCV)
}

//x:linkname is_set vendor/golang.org/x/sys/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}

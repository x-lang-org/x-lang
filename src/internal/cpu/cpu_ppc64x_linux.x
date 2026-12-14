// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ppc64 || ppc64le

// Translated from go1.27.5 src/internal/cpu/cpu_ppc64x_linux.go
module cpu

import unsafe as _

//go:linkname hw_cap internal/cpu.HWCap
// ppc64 doesn't have a 'cpuid' equivalent, so we rely on HWCAP/HWCAP2.
// These are initialized by archauxv and should not be changed after they are
// initialized.
export let mutable hw_cap: uint

//go:linkname hw_cap2 internal/cpu.HWCap2
export let mutable hw_cap2: uint

// ISA Level
const HWCAP2_ARCH_2_07 = 0x80000000

const HWCAP2_ARCH_3_00 = 0x00800000

const HWCAP2_ARCH_3_1 = 0x00040000

// CPU features
const HWCAP2_DARN = 0x00200000

const HWCAP2_SCV = 0x00100000

function osinit() {
    ppc64.is_power8 = is_set(hw_cap2, HWCAP2_ARCH_2_07)
    ppc64.is_power9 = is_set(hw_cap2, HWCAP2_ARCH_3_00)
    ppc64.is_power10 = is_set(hw_cap2, HWCAP2_ARCH_3_1)
    ppc64.has_darn = is_set(hw_cap2, HWCAP2_DARN)
    ppc64.has_scv = is_set(hw_cap2, HWCAP2_SCV)
}

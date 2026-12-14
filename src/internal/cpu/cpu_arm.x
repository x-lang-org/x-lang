// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_arm.go
module cpu

import unsafe as _

export const CACHE_LINE_PAD_SIZE = 32

//go:linkname hw_cap internal/cpu.HWCap
// arm doesn't have a 'cpuid' equivalent, so we rely on HWCAP/HWCAP2.
// These are initialized by archauxv() and should not be changed after they are
// initialized.
export let mutable hw_cap: uint

//go:linkname hw_cap2 internal/cpu.HWCap2
export let mutable hw_cap2: uint

//go:linkname platform internal/cpu.Platform
export let mutable platform: string

const HWCAP_VF_PV4 = 1 << 16

const HWCAP_IDIVA = 1 << 17

const HWCAP_LPAE = 1 << 20

function doinit() {
    options = [Option { name: "vfpv4", feature: &arm.has_vf_pv4 }, Option { name: "idiva", feature: &arm.has_idiva }, Option { name: "v7atomics", feature: &arm.has_v7_atomics }]
    arm.has_vf_pv4 = is_set(hw_cap, HWCAP_VF_PV4)
    arm.has_idiva = is_set(hw_cap, HWCAP_IDIVA)
    arm.has_v7_atomics = is_set(hw_cap, HWCAP_LPAE) and is_v7(platform)
}

//go:linkname is_set internal/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}

//go:linkname is_v7 internal/cpu.isV7
function is_v7(s: string) -> boolean {
    if s == "aarch64" {
        return true
    }
    return s >= "v7"
}

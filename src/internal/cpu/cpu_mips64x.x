// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build mips64 || mips64le

// Translated from go1.27.5 src/internal/cpu/cpu_mips64x.go
module cpu

import unsafe as _

export const CACHE_LINE_PAD_SIZE = 32

//go:linkname hw_cap internal/cpu.HWCap
// This is initialized by archauxv and should not be changed after it is
// initialized.
export let mutable hw_cap: uint

// CPU features
const HWCAP_MIPS_MSA = 1 << 1

function doinit() {
    options = [Option { name: "msa", feature: &mips64_x.has_msa }]
    mips64_x.has_msa = is_set(hw_cap, HWCAP_MIPS_MSA)
}

//go:linkname is_set internal/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}

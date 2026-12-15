// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (mips64 || mips64le)

// X 0.0.3 — src/vendor/golang.org/x/sys/cpu/cpu_linux_mips64x.x
module cpu

import unsafe as _

// CPU features
const HWCAP_MIPS_MSA = 1 << 1

function doinit() {
    mips64_x.has_msa = is_set(hw_cap, HWCAP_MIPS_MSA)
}

//x:linkname is_set vendor/golang.org/x/sys/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}

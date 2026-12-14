// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_linux_loong64.go
module cpu

import unsafe as _

const HWCAP_LOONGARCH_LSX = 1 << 4

const HWCAP_LOONGARCH_LASX = 1 << 5

function doinit() {
    loong64.has_lsx = hwc_is_set(hw_cap, HWCAP_LOONGARCH_LSX)
    loong64.has_lasx = hwc_is_set(hw_cap, HWCAP_LOONGARCH_LASX)
}

//go:linkname hwc_is_set golang.org/x/sys/cpu.hwcIsSet
function hwc_is_set(hwc: uint, val: uint) -> boolean {
    return hwc & val != 0
}

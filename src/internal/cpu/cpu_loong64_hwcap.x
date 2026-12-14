// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build loong64 && linux

// Translated from go1.27.5 src/internal/cpu/cpu_loong64_hwcap.go
module cpu

// This is initialized by archauxv and should not be changed after it is
// initialized.
export let mutable hw_cap: uint = 0

const HWCAP_LOONGARCH_LSX = 1 << 4

const HWCAP_LOONGARCH_LASX = 1 << 5

function hwcap_init() {
    loong64.has_lsx = hwc_is_set(hw_cap, HWCAP_LOONGARCH_LSX)
    loong64.has_lasx = hwc_is_set(hw_cap, HWCAP_LOONGARCH_LASX)
}

function hwc_is_set(hwc: uint, val: uint) -> boolean {
    return hwc & val != 0
}

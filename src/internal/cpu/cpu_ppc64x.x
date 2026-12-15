// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64 || ppc64le

// X 0.0.3 — src/internal/cpu/cpu_ppc64x.x
module cpu

import unsafe as _

export const CACHE_LINE_PAD_SIZE = 128

function doinit() {
    options_inner = [Option { name: "darn", feature: &ppc64.has_darn }, Option { name: "scv", feature: &ppc64.has_scv }, Option { name: "power9", feature: &ppc64.is_power9 }]
    osinit()
}

//x:linkname is_set internal/cpu.isSet
function is_set(hwc: uint, value: uint) -> boolean {
    return hwc & value != 0
}

//x:linkname name internal/cpu.Name
export function name() -> string {
    when {
        ppc64.is_power10 => {
            return "POWER10"
        }
        ppc64.is_power9 => {
            return "POWER9"
        }
        ppc64.is_power8 => {
            return "POWER8"
        }
    }
    return ""
}

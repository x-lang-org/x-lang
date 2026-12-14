// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cpuflags_arm64.go
module runtime

import internal.cpu
import unsafe as _

//go:linkname arm64_use_aligned_loads runtime.arm64UseAlignedLoads
let mutable arm64_use_aligned_loads: boolean

function init() {
    if cpu::arm64.is_neoverse {
        arm64_use_aligned_loads = true
    }
}

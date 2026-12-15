// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/cpuflags_arm64.x
module runtime

import internal.cpu
import unsafe as _

//x:linkname arm64_use_aligned_loads runtime.arm64UseAlignedLoads
let mutable arm64_use_aligned_loads: boolean

function init() {
    if cpu::arm64.is_neoverse {
        arm64_use_aligned_loads = true
    }
}

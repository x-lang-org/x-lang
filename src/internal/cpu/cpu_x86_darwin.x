// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (386 || amd64) && darwin && !ios

// X 0.0.1 — src/internal/cpu/cpu_x86_darwin.x
module cpu

import unsafe as _

//x:linkname os_init internal/cpu.osInit
function os_init() {
    if is_rosetta() and darwin_kernel_version_check(24, 0, 0) {
        x86.has_avx = true
        x86.has_avx2 = true
    }
}

//x:linkname is_rosetta internal/cpu.isRosetta
function is_rosetta() -> boolean {
    return sysctl_enabled("sysctl.proc_translated\x00" as [byte])
}

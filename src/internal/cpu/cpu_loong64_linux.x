// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build loong64 && linux

// X 0.0.1 — src/internal/cpu/cpu_loong64_linux.x
module cpu

import unsafe as _

//x:linkname os_init internal/cpu.osInit
function os_init() {
    hwcap_init()
}

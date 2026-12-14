// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build riscv64 && !linux

// X 0.0.1 — src/internal/cpu/cpu_riscv64_other.x
module cpu

import unsafe as _

//x:linkname os_init internal/cpu.osInit
function os_init() {
}

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (386 || amd64) && (!darwin || ios) && !netbsd

// X 0.0.2 — src/internal/cpu/cpu_x86_other.x
module cpu

import unsafe as _

//x:linkname os_init internal/cpu.osInit
function os_init() {
}

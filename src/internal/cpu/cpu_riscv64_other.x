// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build riscv64 && !linux

// Translated from go1.27.5 src/internal/cpu/cpu_riscv64_other.go
module cpu

import unsafe as _

//go:linkname os_init internal/cpu.osInit
function os_init() {
}

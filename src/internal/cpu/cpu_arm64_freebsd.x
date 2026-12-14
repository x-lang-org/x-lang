// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64

// Translated from go1.27.5 src/internal/cpu/cpu_arm64_freebsd.go
module cpu

import unsafe as _

//go:linkname os_init internal/cpu.osInit
function os_init() {
    let isar0 = getisar0()
    let isar1 = getisar1()
    let prf0 = getpfr0()
    parse_arm64_system_registers(isar0, isar1, prf0)
}

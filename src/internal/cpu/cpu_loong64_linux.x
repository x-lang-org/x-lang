// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build loong64 && linux

// Translated from go1.27.5 src/internal/cpu/cpu_loong64_linux.go
module cpu

import unsafe as _

//go:linkname os_init internal/cpu.osInit
function os_init() {
    hwcap_init()
}

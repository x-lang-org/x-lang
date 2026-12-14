// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_zos.go
module cpu

import unsafe as _

//go:linkname arch_init golang.org/x/sys/cpu.archInit
function arch_init() {
    doinit()
    initialized = true
}

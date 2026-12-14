// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux && (mips64 || mips64le)

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_other_mips64x.go
module cpu

import unsafe as _

//go:linkname arch_init golang.org/x/sys/cpu.archInit
function arch_init() {
    initialized = true
}

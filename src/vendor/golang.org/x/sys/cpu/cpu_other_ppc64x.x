// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !aix && !linux && (ppc64 || ppc64le)

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_other_ppc64x.go
module cpu

import unsafe as _

//go:linkname arch_init golang.org/x/sys/cpu.archInit
function arch_init() {
    ppc64.is_power8 = true
    initialized = true
}

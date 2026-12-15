// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !aix && !linux && (ppc64 || ppc64le)

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_other_ppc64x.x
module cpu

import unsafe as _

//x:linkname arch_init vendor/golang.org/x/sys/cpu.archInit
function arch_init() {
    ppc64.is_power8 = true
    initialized = true
}

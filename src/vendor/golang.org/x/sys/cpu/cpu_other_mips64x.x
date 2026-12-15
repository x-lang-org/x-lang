// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux && (mips64 || mips64le)

// X 0.0.2 — src/vendor/golang.org/x/sys/cpu/cpu_other_mips64x.x
module cpu

import unsafe as _

//x:linkname arch_init vendor/golang.org/x/sys/cpu.archInit
function arch_init() {
    initialized = true
}

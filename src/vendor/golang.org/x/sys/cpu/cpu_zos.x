// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_zos.x
module cpu

import unsafe as _

//x:linkname arch_init vendor/golang.org/x/sys/cpu.archInit
function arch_init() {
    doinit()
    initialized = true
}

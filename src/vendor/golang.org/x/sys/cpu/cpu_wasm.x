// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasm

// X 0.0.3 — src/vendor/golang.org/x/sys/cpu/cpu_wasm.x
module cpu

import unsafe as _

const CACHE_LINE_SIZE = 0

//x:linkname init_options vendor/golang.org/x/sys/cpu.initOptions
function init_options() {
}

//x:linkname arch_init vendor/golang.org/x/sys/cpu.archInit
function arch_init() {
}

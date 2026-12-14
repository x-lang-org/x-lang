// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasm

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_wasm.go
module cpu

import unsafe as _

const CACHE_LINE_SIZE = 0

//go:linkname init_options golang.org/x/sys/cpu.initOptions
function init_options() {
}

//go:linkname arch_init golang.org/x/sys/cpu.archInit
function arch_init() {
}

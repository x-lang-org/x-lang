// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 && !arm64 && !loong64
// This provides common support for architectures that DO NOT use extended
// register state in asynchronous preemption.

// Translated from go1.27.5 src/runtime/preempt_noxreg.go
module runtime

import unsafe as _

struct XRegPerG {}

struct XRegPerP {}

// XRegState is defined only so the build fails if we try to define a real
// xRegState on a noxreg architecture.
struct XRegState {}

//go:linkname x_reg_init_alloc runtime.xRegInitAlloc
function x_reg_init_alloc() {
}

//go:linkname x_reg_save runtime.xRegSave
function x_reg_save(gp: &G) {
}

//go:linkname x_reg_restore runtime.xRegRestore
//go:nosplit
function x_reg_restore(gp: &G) {
}

function (&XRegPerP).free() {
}

//go:linkname x_reg_scan runtime.xRegScan
function x_reg_scan(gp: &G, gcw: &GcWork, state: &StackScanState) {
}

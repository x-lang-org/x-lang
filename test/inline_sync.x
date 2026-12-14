// errorcheck -0 -m
//x:build !nacl && !386 && !wasm && !arm && !gcflags_noopt
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that inlining of functions
// imported from the sync package is working.
// Compiles but does not run.
// FIXME: This test is disabled on architectures where atomic operations
// are function calls rather than intrinsics, since this prevents inlining
// of the sync fast paths. This test should be re-enabled once the problem
// is solved.

// X 0.0.1 — test/inline_sync.x
module foo

import sync

let mutable mutex: &sync::Mutex

function small5() {
    mutex.unlock()
}

function small6() {
    mutex.lock()
}

let mutable once: &sync::Once

function small7() {
    once.do(small5)
}

let mutable rwmutex: &sync::RWMutex

function small8() {
    rwmutex.r_unlock()
}

function small9() {
    rwmutex.r_lock()
}

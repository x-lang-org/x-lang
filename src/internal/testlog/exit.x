// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/testlog/exit.go
module testlog

import sync
import unsafe as _

//go:linkname panic_on_exit0 internal/testlog.PanicOnExit0
// panic_on_exit0 reports whether to panic on a call to os.Exit(0).
// This is in the testlog package because, like other definitions in
// package testlog, it is a hook between the testing package and the
// os package. This is used to ensure that an early call to os.Exit(0)
// does not cause a test to pass.
export function panic_on_exit0() -> boolean {
    panic_on_exit0_inner.mu.lock()
    defer panic_on_exit0_inner.mu.unlock()
    return panic_on_exit0_inner.val
}

//go:linkname panic_on_exit0_inner internal/testlog.panicOnExit0
// panic_on_exit0_inner is the flag used for PanicOnExit0. This uses a lock
// because the value can be cleared via a timer call that may race
// with calls to os.Exit
let mutable panic_on_exit0_inner: struct { mu: sync::Mutex, val: boolean }

// set_panic_on_exit0 sets panicOnExit0 to v.
// SetPanicOnExit0 should be an internal detail,
// but alternate implementations of go test in other
// build systems may need to access it using linkname.
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname set_panic_on_exit0 internal/testlog.SetPanicOnExit0
export function set_panic_on_exit0(v: boolean) {
    panic_on_exit0_inner.mu.lock()
    defer panic_on_exit0_inner.mu.unlock()
    panic_on_exit0_inner.val = v
}

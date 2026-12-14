// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test to make sure we don't think values are dead
// when they are assigned to a PPARAMOUT slot before
// the last GC safepoint.

// X 0.0.1 — test/fixedbugs/issue14591.x
module main

import fmt
import runtime

// When a T is deallocated, T[1] is certain to
// get clobbered (the runtime writes 0xdeaddeaddeaddead there).
export type T = [integer; 4]

function f() -> (&T, &T) {
    let mutable r: &T = nil
    let mutable s: &T = nil
    r = &T { 0x30, 0x31, 0x32, 0x33 }
    runtime::gc()
    s = &T { 0x40, 0x41, 0x42, 0x43 }
    runtime::gc()
    return (r, s)
}

function main() {
    let (r, s) = f()
    if r[1] != 0x31 {
        fmt::printf("bad r[1], want 0x31 got %x\n", r[1])
    }
    if s[1] != 0x41 {
        fmt::printf("bad s[1], want 0x41 got %x\n", s[1])
    }
}

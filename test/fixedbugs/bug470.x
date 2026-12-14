// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Converting constants between types must introduce rounding.

// X 0.0.1 — test/fixedbugs/bug470.x
module main

import fmt

export const F32 = 0.00999999977648258209228515625

export const F64 = 0.01000000000000000020816681711721685132943093776702880859375

export let f = 0.01 as float32 as float

function main() {
    if f != F32 {
        panic(fmt::sprintf("F=%.1000g, want %.1000g", f, F32))
    }
}

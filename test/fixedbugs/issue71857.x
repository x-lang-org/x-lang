// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71857.x
module main

import sync.atomic

//x:noinline
function f(mutable p0: &uint64, mutable p1: &uint64, mutable p2: &uint64, mutable p3: &uint64, mutable p4: &uint64, mutable p5: &uint64, mutable p6: &uint64, mutable p7: &uint64, mutable a: &atomic::Uint64) {
    let old = a.or(0xaaa)
    *p0 = old
    *p1 = old
    *p2 = old
    *p3 = old
    *p4 = old
    *p5 = old
    *p6 = old
    *p7 = old
}

function main() {
    let a = &atomic::Uint64 {}
    let p = &uint64::zero()
    f(p, p, p, p, p, p, p, p, a)
}

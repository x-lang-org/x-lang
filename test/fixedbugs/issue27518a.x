// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27518a.x
module main

import runtime

let mutable nilp: &integer

let mutable force_heap: any

function main() {
    let x = &([&integer; 32])::zero()
    force_heap = x
    force_heap = nil
    defer function() {
        recover()
        runtime::gc()
    }()
    runtime::keep_alive(x)
    runtime::gc()
    *nilp = 0
}

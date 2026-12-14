// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 30476: KeepAlive didn't keep stack object alive.

// X 0.0.1 — test/fixedbugs/issue30476.x
module main

import runtime

function main() {
    let x = &([integer; 10])::zero()
    runtime::set_finalizer(x, function(_: &[integer; 10]) {
        panic("FAIL: finalizer runs")
    })
    let p = &T { x: x, y: 0 }
    use(p)
    runtime::gc()
    runtime::gc()
    runtime::gc()
    runtime::keep_alive(p)
}

export struct T {
    x: &[integer; 10],
    y: integer,
}

//x:noinline
function use(_: &T) {
}

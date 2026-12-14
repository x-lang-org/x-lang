// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73748b.x
module main

import context
import io
import runtime.trace

export struct T {
    a: [integer; 16],
}

//x:noinline
function f(mutable x: &T, y: &T) {
    *x = *y
}

function main() {
    trace::start(io::discard)
    defer function() {
        recover()
        trace::log(context::background(), "a", "b")
    }()
    f(nil, nil)
}

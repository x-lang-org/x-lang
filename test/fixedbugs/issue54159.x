// errorcheck -0 -m=2
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54159.x
module main

//x:noinline
function run() {
    let f = function() {
        g()
    }
    f()
    _ = f
    run()
}

function g() {
}

function main() {
    run()
}

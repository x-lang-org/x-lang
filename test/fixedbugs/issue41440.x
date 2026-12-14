// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41440.x
module p

function f(_: [integer]...) {
}

function g() {
    let x: [integer] = nil
    f(x, x...)
}

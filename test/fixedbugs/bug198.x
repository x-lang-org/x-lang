// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug198.x
module main

function f(a: T) -> T {
    return a
}

function main() {
    let x = f(0)
    _ = x
}

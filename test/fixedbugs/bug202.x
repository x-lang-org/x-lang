// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug202.x
module main

function f() {
    let v = ([string; 2]) { "a", "b" }
    _ = v
}

function main() {
    f()
}

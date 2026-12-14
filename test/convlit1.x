// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that illegal uses of composite literals are detected.
// Does not compile.

// X 0.0.1 — test/convlit1.x
module main

let a = ["a"]

let b = integer { 1 }

extern function f() -> integer

function main() {
    if f < 1 {
    }
}

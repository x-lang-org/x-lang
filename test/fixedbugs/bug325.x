// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug325.x
module main

import unsafe

function main() {
    let x: unsafe::Pointer = nil
    println(*x)
    (nil as unsafe::Pointer).foo
}

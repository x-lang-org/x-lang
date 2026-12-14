// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug240.x
module main

import unsafe as .

function main() {
    let x: integer = 0
    println(unsafe.sizeof(x))
}

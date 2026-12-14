// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2231

// X 0.0.1 — test/fixedbugs/bug388a.x
module main

import runtime

function bar(i: integer) {
    runtime::uint_type = i
    println(runtime::uint_type)
}

function baz() {
    main.i = 1
    println(main.i)
}

function main() {
}

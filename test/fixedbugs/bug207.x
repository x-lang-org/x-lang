// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// used to panic because 6g didn't generate
// the code to fill in the ... argument to fmt.Sprint.

// X 0.0.1 — test/fixedbugs/bug207.x
module main

import fmt

export struct T {
    a: [integer],
    b: [integer],
    c: [integer],
    d: [integer],
    e: [integer],
}

let mutable t: T

function main() {
    if fmt::sprint("xxx", t) != "yyy" {
    }
}

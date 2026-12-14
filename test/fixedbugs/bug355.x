// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug355.x
module main

let f = function() -> integer {
    type S = integer
    return 42
}

function main() {
    if f() != 42 {
        panic("BUG: bug355")
    }
}

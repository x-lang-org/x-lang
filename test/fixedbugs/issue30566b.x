// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30566b.x
module main

import bytes
import fmt

function main() {
    (_, _) = (false or g(1), g(2))
    if not bytes::equal(x, [1, 2]) {
        panic(fmt::sprintf("wanted [1,2], got %v", x))
    }
}

let mutable x: [byte]

//x:noinline
function g(b: byte) -> boolean {
    x = x.appending(b)
    return false
}

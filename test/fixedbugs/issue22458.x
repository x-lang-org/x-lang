// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure KeepAlive introduces a use of the spilled variable.

// X 0.0.1 — test/fixedbugs/issue22458.x
module main

import runtime

struct Node {
    next: &Node,
}

let mutable x: boolean

function main() {
    let mutable head: &Node = nil
    while x {
        head = &Node { next: head }
    }
    runtime::keep_alive(head)
}

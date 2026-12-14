// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/843

// X 0.0.1 — test/fixedbugs/bug292.x
module main

import unsafe

export struct T {
    export x: uint8,
    export y: uint8,
}

function main() {
    let t = T {}
    if unsafe::offsetof(t.x) != 0 or unsafe::offsetof(t.y) != 1 {
        println("BUG", unsafe::offsetof(t.x), unsafe::offsetof(t.y))
    }
}

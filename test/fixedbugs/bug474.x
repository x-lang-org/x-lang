// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Bug in method values: escape analysis was off.

// X 0.0.1 — test/fixedbugs/bug474.x
module main

import sync

let called = false

export struct T {
    once: sync::Once,
}

export function (t: &T).m() {
    called = true
}

function main() {
    let mutable t = T {}
    t.once.do(t.m)
    if not called {
        panic("not called")
    }
}

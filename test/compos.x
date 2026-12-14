// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that returning &T{} from a function causes an allocation.

// X 0.0.1 — test/compos.x
module main

export struct T {
    int: integer,
}

function f() -> &T {
    return &T { int: 1 }
}

function main() {
    let x = f()
    let y = f()
    if x == y {
        panic("not allocating & composite literals")
    }
}

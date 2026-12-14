// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash generating hash and == functions for struct
// with leading _ field.  Issue 3607.

// X 0.0.1 — test/fixedbugs/bug442.x
module main

export struct T {
    _integer: integer,
    export x: any,
    _string_1: string,
    export y: float,
}

function main() {
    let mutable m = ({T: integer})::new()
    m[T { x: 1, y: 2 }] = 1
    m[T { x: 2, y: 3 }] = 2
    m[T { x: 1, y: 2 }] = 3
    if m.length() != 2 {
        println("BUG")
    }
}

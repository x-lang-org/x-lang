// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug026.x
module main

export interface Element {}

export struct Vector {}

export function (v: &Vector).insert(i: integer, e: Element) {
}

function main() {
    struct I {
        val: integer,
    }
    let mutable v = &Vector {}
    v.insert(0, &I {})
}

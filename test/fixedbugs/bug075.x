// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug075.x
module main

export struct T {
    m: {integer: integer},
}

function main() {
    let mutable t = &T {}
    t.m = ({integer: integer})::new()
    let mutable x: integer = 0
    let mutable ok: boolean = false
    (x, ok) = t.m[0]
    (_, _) = (x, ok)
}

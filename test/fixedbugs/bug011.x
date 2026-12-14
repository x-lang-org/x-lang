// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug011.x
module main

export struct T {
    x: integer,
    y: integer,
}

function (t: &T).m(a: integer, b: float) -> integer {
    return (t.x + a) * (t.y + (b as integer))
}

function main() {
    let mutable t: &T = &T {}
    t.x = 1
    t.y = 2
    let r10 = t.m(1, 3.0)
    _ = r10
}

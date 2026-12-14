// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug069.x
module main

function main() {
    let c = Channel<integer>::new()
    let mutable ok = false
    let mutable i: integer = 0
    (i, ok) = c.receive()
    (_, _) = (i, ok)
    let ca = &([Channel<integer>; 2])::zero()
    (i, ok) = ca[0].receive()
    (_, _) = (i, ok)
}

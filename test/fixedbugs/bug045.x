// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug045.x
module main

export struct T {
    i: integer,
}

function main() {
    let mutable ta: [&T] = nil
    ta = (&([&T; 1])::zero())[0..]
    ta[0] = nil
}

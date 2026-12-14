// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug088.dir/bug1.x
module main

import "./bug0" as p

function main() {
    let a0 = p::v0()
    let a1 = p::v1()
    let (a2, b2) = p::v2()
    (_, _, _, _) = (a0, a1, a2, b2)
}

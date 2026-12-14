// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug021.x
module main

function main() {
    let mutable s1 = "hi"
    let s2 = "ho"
    s1 += s2
}

// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug057.x
module main

export struct T {
    s: string,
}

function main() {
    let s = ""
    let l1 = s.length()
    let t = T {}
    let l2 = t.s.length()
    (_, _) = (l1, l2)
}

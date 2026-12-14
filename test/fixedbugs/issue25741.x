// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue25741.x
module main

let mutable s: [integer]

function main() {
    let i = -1
    s[i] = 0
}
